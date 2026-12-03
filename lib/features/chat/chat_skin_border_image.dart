import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'chat_skin_css.dart';
import 'chat_skin_values.dart';

class SkinBorderImage {
  const SkinBorderImage(
    this.source,
    this.slice,
    this.width, {
    this.fill = false,
    this.outset = EdgeInsets.zero,
  });

  final String source;
  final String slice;
  final EdgeInsets width;
  final bool fill;
  final EdgeInsets outset;

  static SkinBorderImage? read(
    Map<String, String> css,
    SkinUnits units,
    EdgeInsets border,
    Size size,
  ) {
    String? source;
    String? slice;
    String? width;
    String? outset;
    for (final MapEntry(:key, :value) in css.entries) {
      switch (key) {
        case 'border-image':
          final parts = splitSkinCss(value, '/');
          final words = skinCssWords(parts.first);
          source = words.firstOrNull;
          slice = words.skip(1).join(' ');
          width = parts.elementAtOrNull(1);
          outset = parts.elementAtOrNull(2);
        case 'border-image-source':
          source = value;
        case 'border-image-slice':
          slice = value;
        case 'border-image-width':
          width = value;
        case 'border-image-outset':
          outset = value;
      }
    }
    if (source == null || !source.startsWith('url(')) return null;

    EdgeInsets dimensions(String? value, EdgeInsets initial) {
      final values = skinCssWords(value ?? '');
      double side(int index, double basis, double factor) {
        final word =
            values.elementAtOrNull(index) ??
            values.elementAtOrNull(index == 3 ? 1 : 0) ??
            values.firstOrNull;
        if (word == null || word == 'auto') return factor;
        final multiple = double.tryParse(word);
        return math.max(
          0,
          multiple == null
              ? units.read(word, basis: basis) ?? factor
              : multiple * factor,
        );
      }

      return EdgeInsets.fromLTRB(
        side(3, size.width, initial.left),
        side(0, size.height, initial.top),
        side(1, size.width, initial.right),
        side(2, size.height, initial.bottom),
      );
    }

    final slices = skinCssWords(slice ?? '100%');
    return SkinBorderImage(
      source,
      slices.where((word) => word != 'fill').join(' '),
      dimensions(width, border),
      fill: slices.contains('fill'),
      outset: outset == null ? EdgeInsets.zero : dimensions(outset, border),
    );
  }
}

class SkinBorderArt extends StatefulWidget {
  const SkinBorderArt({
    super.key,
    required this.image,
    required this.border,
    required this.units,
  });

  final ImageProvider image;
  final SkinBorderImage border;
  final SkinUnits units;

  @override
  State<SkinBorderArt> createState() => _SkinBorderArtState();
}

class _SkinBorderArtState extends State<SkinBorderArt> {
  ImageStream? _stream;
  ImageInfo? _image;
  late final _listener = ImageStreamListener((image, _) {
    _image?.dispose();
    setState(() => _image = image);
  }, onError: (Object error, StackTrace? stack) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(SkinBorderArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _resolve();
  }

  void _resolve() {
    final stream = widget.image.resolve(createLocalImageConfiguration(context));
    if (_stream?.key == stream.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image?.image;
    return image == null
        ? const SizedBox.expand()
        : CustomPaint(
            painter: _BorderArtPainter(image, widget.border, widget.units),
          );
  }
}

class _BorderArtPainter extends CustomPainter {
  const _BorderArtPainter(this.image, this.border, this.units);
  final ui.Image image;
  final SkinBorderImage border;
  final SkinUnits units;

  List<double> _grid(double start, double size, double a, double b) {
    final scale = a + b > size ? size / (a + b) : 1.0;
    return [start, start + a * scale, start + size - b * scale, start + size];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sourceWidth = image.width.toDouble();
    final sourceHeight = image.height.toDouble();
    final x = units.edges(border.slice, basis: sourceWidth);
    final y = units.edges(border.slice, basis: sourceHeight);
    final sourceX = _grid(
      0,
      sourceWidth,
      x.left.clamp(0, sourceWidth),
      x.right.clamp(0, sourceWidth),
    );
    final sourceY = _grid(
      0,
      sourceHeight,
      y.top.clamp(0, sourceHeight),
      y.bottom.clamp(0, sourceHeight),
    );
    final targetX = _grid(
      -border.outset.left,
      size.width + border.outset.horizontal,
      border.width.left,
      border.width.right,
    );
    final targetY = _grid(
      -border.outset.top,
      size.height + border.outset.vertical,
      border.width.top,
      border.width.bottom,
    );
    final paint = Paint()..filterQuality = FilterQuality.low;
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 3; column++) {
        if (!border.fill && row == 1 && column == 1) continue;
        final source = Rect.fromLTRB(
          sourceX[column],
          sourceY[row],
          sourceX[column + 1],
          sourceY[row + 1],
        );
        final target = Rect.fromLTRB(
          targetX[column],
          targetY[row],
          targetX[column + 1],
          targetY[row + 1],
        );
        if (!source.isEmpty && !target.isEmpty) {
          canvas.drawImageRect(image, source, target, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BorderArtPainter old) =>
      old.image != image || old.border != border || old.units != units;
}
