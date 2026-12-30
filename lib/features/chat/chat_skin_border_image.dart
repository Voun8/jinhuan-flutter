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
    this.repeatX = 'stretch',
    this.repeatY = 'stretch',
    this.autoSides = const [false, false, false, false],
  });

  final String source;
  final String slice;
  final EdgeInsets width;
  final bool fill;
  final EdgeInsets outset;

  /// `border-image-repeat` 水平与垂直重复模式（`stretch` | `repeat` | `round` | `space`）。
  final String repeatX;
  final String repeatY;

  /// 标记各边（上、右、下、左）的 `border-image-width` 是否为 `auto`（按 CSS 规范取对应 slice 像素值）。
  final List<bool> autoSides;

  static const _repeatModes = {'stretch', 'repeat', 'round', 'space'};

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
    String? repeat;
    for (final MapEntry(:key, :value) in css.entries) {
      switch (key) {
        case 'border-image':
          final parts = splitSkinCss(value, '/');
          final words = skinCssWords(parts.first);
          source = words.firstOrNull;
          final tailWords = <String>[];
          final sliceWords = <String>[];
          for (final word in words.skip(1)) {
            if (_repeatModes.contains(word)) {
              tailWords.add(word);
            } else {
              sliceWords.add(word);
            }
          }
          slice = sliceWords.join(' ');
          width = parts.elementAtOrNull(1);
          final rawOutset = parts.elementAtOrNull(2);
          if (rawOutset != null) {
            final outsetTokens = skinCssWords(rawOutset);
            final outsetLengths = <String>[];
            for (final word in outsetTokens) {
              if (_repeatModes.contains(word)) {
                tailWords.add(word);
              } else {
                outsetLengths.add(word);
              }
            }
            outset = outsetLengths.isEmpty ? null : outsetLengths.join(' ');
          }
          if (width != null) {
            final widthTokens = skinCssWords(width);
            final widthLengths = <String>[];
            for (final word in widthTokens) {
              if (_repeatModes.contains(word)) {
                tailWords.add(word);
              } else {
                widthLengths.add(word);
              }
            }
            width = widthLengths.isEmpty ? null : widthLengths.join(' ');
          }
          if (tailWords.isNotEmpty) {
            repeat = tailWords.join(' ');
          }
        case 'border-image-source':
          source = value;
        case 'border-image-slice':
          slice = value;
        case 'border-image-width':
          width = value;
        case 'border-image-outset':
          outset = value;
        case 'border-image-repeat':
          repeat = value;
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

    final repeatWords = skinCssWords(repeat ?? '')
        .where(_repeatModes.contains)
        .toList();
    final repeatX = repeatWords.firstOrNull ?? 'stretch';
    final repeatY = repeatWords.elementAtOrNull(1) ?? repeatX;

    final widthWords = skinCssWords(width ?? '');
    bool isAutoSide(int index) {
      final word =
          widthWords.elementAtOrNull(index) ??
          widthWords.elementAtOrNull(index == 3 ? 1 : 0) ??
          widthWords.firstOrNull;
      return word == 'auto';
    }

    final slices = skinCssWords(slice ?? '100%');
    return SkinBorderImage(
      source,
      slices.where((word) => word != 'fill').join(' '),
      dimensions(width, border),
      fill: slices.contains('fill'),
      outset: outset == null ? EdgeInsets.zero : dimensions(outset, border),
      repeatX: repeatX,
      repeatY: repeatY,
      autoSides: [
        isAutoSide(0),
        isAutoSide(1),
        isAutoSide(2),
        isAutoSide(3),
      ],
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
      border.autoSides[3] ? x.left.clamp(0, sourceWidth) : border.width.left,
      border.autoSides[1] ? x.right.clamp(0, sourceWidth) : border.width.right,
    );
    final targetY = _grid(
      -border.outset.top,
      size.height + border.outset.vertical,
      border.autoSides[0] ? y.top.clamp(0, sourceHeight) : border.width.top,
      border.autoSides[2] ? y.bottom.clamp(0, sourceHeight) : border.width.bottom,
    );
    // 关闭抗锯齿并提升采样质量，避免九宫格拉伸接缝出现细微透底竖线（如「黑猫守瓶」）。
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..isAntiAlias = false;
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
          _drawSlice(
            canvas,
            source,
            target,
            paint,
            row: row,
            column: column,
          );
        }
      }
    }
  }

  /// 按 `border-image-repeat` 绘制九宫格边/中心区域（支持 `stretch`、`repeat`、`round`）。
  void _drawSlice(
    Canvas canvas,
    Rect source,
    Rect target,
    Paint paint, {
    required int row,
    required int column,
  }) {
    final isCorner = row != 1 && column != 1;
    if (isCorner || (border.repeatX == 'stretch' && border.repeatY == 'stretch')) {
      canvas.drawImageRect(image, source, target, paint);
      return;
    }

    final modeX = column == 1 ? border.repeatX : 'stretch';
    final modeY = row == 1 ? border.repeatY : 'stretch';
    if (modeX == 'stretch' && modeY == 'stretch') {
      canvas.drawImageRect(image, source, target, paint);
      return;
    }

    // 边块平铺时保持另一维缩放后的纵横比，符合 CSS Border Image Level 3 规范。
    final baseTileW = modeX == 'stretch'
        ? target.width
        : math.max(1.0, source.width * (target.height / source.height));
    final baseTileH = modeY == 'stretch'
        ? target.height
        : math.max(1.0, source.height * (target.width / source.width));

    final countX = modeX == 'stretch'
        ? 1
        : modeX == 'round'
        ? math.max(1, (target.width / baseTileW).round())
        : (target.width / baseTileW).ceil().clamp(1, 128);
    final countY = modeY == 'stretch'
        ? 1
        : modeY == 'round'
        ? math.max(1, (target.height / baseTileH).round())
        : (target.height / baseTileH).ceil().clamp(1, 128);

    final tileW = modeX == 'round' ? target.width / countX : baseTileW;
    final tileH = modeY == 'round' ? target.height / countY : baseTileH;

    canvas.save();
    canvas.clipRect(target);
    for (var iy = 0; iy < countY; iy++) {
      for (var ix = 0; ix < countX; ix++) {
        final tileRect = Rect.fromLTWH(
          target.left + ix * tileW,
          target.top + iy * tileH,
          tileW,
          tileH,
        );
        canvas.drawImageRect(image, source, tileRect, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BorderArtPainter old) =>
      old.image != image || old.border != border || old.units != units;
}
