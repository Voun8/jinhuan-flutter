import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'chat_skin_art.dart';
import 'chat_skin_border_image.dart';
import 'chat_skin_css.dart';
import 'chat_skin_values.dart';

typedef SkinArtLookup = ChatSkinArt? Function(String source);

class SkinPaint {
  SkinPaint(this.css, this.units, this.ink, this.art);

  final Map<String, String> css;
  final SkinUnits units;
  final Color ink;
  final SkinArtLookup art;

  late final _border = _SkinBorder(css, units, ink);
  EdgeInsets get border => _border.width;

  Widget draw(Widget child, {required Color color, bool decorate = true}) {
    if (css.isEmpty && !decorate) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  _decoration(constraints.biggest, color),
            ),
          ),
        ),
        child,
      ],
    );
  }

  Widget _decoration(Size size, Color fallback) {
    if (size.isEmpty) return const SizedBox.shrink();
    final rect = Offset.zero & size;
    final shape = skinRadius(css['border-radius'], units, size).toRRect(rect);
    final background = _SkinBackground(css, units, ink, fallback);
    final borderImage = SkinBorderImage.read(css, units, border, size);
    final image = borderImage == null
        ? null
        : art(borderImage.source)?.borderImage;
    final shadows = _shadows(css['box-shadow'], units, ink);
    var paintBounds = rect;
    for (final shadow in shadows) {
      if (shadow.inset || shadow.color.a == 0) continue;
      paintBounds = paintBounds.expandToInclude(
        rect.inflate(shadow.spread + 1.5 * shadow.blur).shift(shadow.offset),
      );
    }
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: paintBounds,
          child: ClipRect(
            child: CustomPaint(
              painter: _BoxPainter(
                shape.shift(-paintBounds.topLeft),
                paper: background.color,
                shadows: shadows,
              ),
            ),
          ),
        ),
        if (background.layers.isNotEmpty)
          ClipRRect(
            borderRadius: skinRadius(css['border-radius'], units, size),
            child: _layers(background, size, units, ink, art, shape, border),
          ),
        if (image != null)
          SkinBorderArt(image: image, border: borderImage!, units: units),
        if (image == null || shadows.any((shadow) => shadow.inset))
          ClipRect(
            child: CustomPaint(
              painter: _BoxPainter(
                shape,
                border: image == null ? _border : null,
                shadows: shadows,
              ),
            ),
          ),
      ],
    );
  }

  Widget effects(Widget child, Size size, {double? perspective}) {
    final transform = skinTransform(css['transform'], units, size);
    // The transformed plane is back-facing when its projected x/y basis reverses.
    // This keeps opposite faces of a flipping badge from painting over each other.
    if (transform != null &&
        css['backface-visibility'] == 'hidden' &&
        transform.entry(0, 0) * transform.entry(1, 1) -
                transform.entry(1, 0) * transform.entry(0, 1) <=
            0) {
      return const SizedBox.shrink();
    }
    final shape = css['clip-path'];
    if (shape != null && shape != 'none') {
      child = ClipPath(clipper: _SkinClip(shape, units), child: child);
    }
    final mask = _SkinBackground(
      {
        for (final entry in css.entries)
          if (entry.key.startsWith('mask') ||
              entry.key.startsWith('-webkit-mask'))
            entry.key
                    .replaceFirst('-webkit-', '')
                    .replaceFirst('mask', 'background'):
                entry.value,
      },
      units,
      ink,
      Colors.transparent,
    );
    final gradients = mask.layers
        .where((layer) => isSkinGradient(layer.source))
        .toList();
    for (final layer in gradients) {
      child = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) {
          final fit = layer.rect(bounds.size, units);
          return skinGradient(layer.source, fit, units, ink) ??
              ui.Gradient.linear(
                bounds.topLeft,
                bounds.bottomRight + const Offset(1, 1),
                [Colors.white, Colors.white],
              );
        },
        child: child,
      );
    }
    final brightness = RegExp(r'brightness\(([^)]+)\)')
        .firstMatch(css['filter'] ?? '')?[1];
    final amount = units.read(brightness);
    if (amount != null && amount != 1) {
      child = ColorFiltered(
        colorFilter: ColorFilter.matrix([
          amount,
          0,
          0,
          0,
          0,
          0,
          amount,
          0,
          0,
          0,
          0,
          0,
          amount,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: child,
      );
    }
    final opacity = (units.read(css['opacity']) ?? 1).clamp(0.0, 1.0);
    if (opacity != 1) child = Opacity(opacity: opacity, child: child);
    final blendMode = _parseBlendMode(css['mix-blend-mode']);
    if (blendMode != null) {
      child = _SkinBlendLayer(blendMode: blendMode, child: child);
    }
    if (transform != null) {
      final origin = skinPositionPair(
        css['transform-origin'] ?? 'center',
        size,
        Size.zero,
        units,
      );
      final projected = perspective != null && perspective > 0
          ? (Matrix4.identity()
              ..setEntry(3, 2, -1 / perspective)
              ..multiply(transform))
          : transform;
      child = Transform(transform: projected, origin: origin, child: child);
    }
    final translate = skinCssWords(css['translate'] ?? '');
    final dx = units.read(translate.firstOrNull, basis: size.width) ?? 0;
    final dy =
        units.read(translate.elementAtOrNull(1), basis: size.height) ?? 0;
    return dx == 0 && dy == 0
        ? child
        : Transform.translate(offset: Offset(dx, dy), child: child);
  }
}

BorderRadius skinRadius(String? raw, SkinUnits units, Size size) {
  final parts = splitSkinCss(raw ?? '', '/');
  final x = units.edges(parts.firstOrNull, basis: size.width);
  final y = units.edges(
    parts.elementAtOrNull(1) ?? parts.firstOrNull,
    basis: size.height,
  );
  Radius corner(double x, double y) =>
      Radius.elliptical(math.max(0, x), math.max(0, y));
  return BorderRadius.only(
    topLeft: corner(x.top, y.top),
    topRight: corner(x.right, y.right),
    bottomRight: corner(x.bottom, y.bottom),
    bottomLeft: corner(x.left, y.left),
  );
}

class _SkinBackground {
  _SkinBackground(
    Map<String, String> css,
    SkinUnits units,
    Color ink,
    this.color,
  ) {
    var sources = const <String>[];
    var sizes = const <String>[];
    var positions = const <String>[];
    var repeats = const <String>[];
    var clips = const <String>[];
    for (final MapEntry(:key, :value) in css.entries) {
      switch (key) {
        case 'background':
          final layers = splitSkinCss(value, ',').map(_shorthand).toList();
          sources = layers.map((layer) => layer.source).toList();
          sizes = layers.map((layer) => layer.size).toList();
          positions = layers.map((layer) => layer.position).toList();
          repeats = layers.map((layer) => layer.repeat).toList();
          clips = layers.map((layer) => layer.clip).toList();
          // 仅从 background 简写顶层独立词项提取背景色，忽略 gradient(...) / url(...) 函数体内的色词。
          color =
              layers
                  .expand((layer) => skinCssWords(layer.raw))
                  .where(
                    (word) =>
                        !word.startsWith('url(') && !isSkinGradient(word),
                  )
                  .map((word) => skinColor(word, units, ink))
                  .whereType<Color>()
                  .lastOrNull ??
              Colors.transparent;
        case 'background-color':
          color = skinColor(value, units, ink) ?? color;
        case 'background-image':
          sources = splitSkinCss(value, ',');
        case 'background-size':
          sizes = splitSkinCss(value, ',');
        case 'background-position':
          positions = splitSkinCss(value, ',');
        case 'background-repeat':
          repeats = splitSkinCss(value, ',');
        case 'background-clip':
          clips = splitSkinCss(value, ',');
      }
    }
    String at(List<String> values, int index, String fallback) =>
        values.isEmpty ? fallback : values[index % values.length];
    layers = [
      for (final (index, source) in sources.indexed)
        if (source != 'none' && source.isNotEmpty)
          _BackgroundLayer(
            source,
            at(sizes, index, 'auto'),
            at(positions, index, '0 0'),
            at(repeats, index, 'repeat'),
            clip: at(clips, index, 'border-box'),
          ),
    ];
  }

  Color color;
  late final List<_BackgroundLayer> layers;

  static _BackgroundLayer _shorthand(String raw) {
    final terms = skinCssWords(raw);
    // A slash inside an image or color function belongs to that function.
    final parts = splitSkinCss(raw, '/');
    final first = skinCssWords(parts.first);
    final last = parts.length > 1 ? skinCssWords(parts.last) : const <String>[];
    final source =
        [...first, ...last]
            .where((word) => word.startsWith('url(') || isSkinGradient(word))
            .firstOrNull ??
        'none';
    const repeats = {
      'no-repeat',
      'repeat',
      'repeat-x',
      'repeat-y',
      'round',
      'space',
    };
    final size = last
        .where(
          (word) =>
              isSkinCssLength(word) ||
              const {'auto', 'cover', 'contain'}.contains(word),
        )
        .join(' ');
    final repeat =
        [...terms, ...last].where(repeats.contains).firstOrNull ?? 'repeat';
    return _BackgroundLayer(
      source,
      size.isEmpty ? 'auto' : size,
      skinBackgroundPosition(first),
      repeat,
      raw: raw,
      clip:
          terms
              .where(
                const {'border-box', 'padding-box', 'content-box'}.contains,
              )
              .lastOrNull ??
          'border-box',
    );
  }
}

class _BackgroundLayer {
  const _BackgroundLayer(
    this.source,
    this.size,
    this.position,
    this.repeat, {
    this.raw = '',
    this.clip = 'border-box',
  });
  final String source;
  final String size;
  final String position;
  final String repeat;
  final String raw;
  final String clip;

  Rect rect(Size bounds, SkinUnits units) {
    final words = skinCssWords(size);
    final width =
        units.read(words.firstOrNull, basis: bounds.width) ?? bounds.width;
    final height =
        units.read(words.elementAtOrNull(1), basis: bounds.height) ??
        bounds.height;
    final box = Size(math.max(0, width), math.max(0, height));
    return skinPositionPair(position, bounds, box, units) & box;
  }
}

Widget _layers(
  _SkinBackground background,
  Size size,
  SkinUnits units,
  Color ink,
  SkinArtLookup art,
  RRect shape,
  EdgeInsets border,
) {
  Widget? layerWidget(_BackgroundLayer layer) {
    final clip = layer.clip == 'padding-box'
        ? _insetShape(shape, border)
        : shape;
    final area = clip.outerRect;
    if (area.isEmpty) return null;
    final Widget child;
    if (isSkinGradient(layer.source)) {
      child = CustomPaint(painter: _GradientLayer(layer, units, ink));
    } else if (art(layer.source) case final ChatSkinArt picture) {
      final imageRepeat = switch (layer.repeat) {
        'repeat' => ImageRepeat.repeat,
        'repeat-x' => ImageRepeat.repeatX,
        'repeat-y' => ImageRepeat.repeatY,
        _ => ImageRepeat.noRepeat,
      };
      if (imageRepeat != ImageRepeat.noRepeat) {
        final tileRect = layer.rect(area.size, units);
        // 平铺模式：按 background-size 切分或铺满整个背景区域。
        final hasExplicitSize =
            layer.size != 'auto' &&
            layer.size != 'contain' &&
            layer.size != 'cover';
        if (hasExplicitSize &&
            tileRect.width > 0 &&
            tileRect.height > 0 &&
            (tileRect.width < area.width || tileRect.height < area.height)) {
          final repeatX =
              imageRepeat == ImageRepeat.repeat ||
              imageRepeat == ImageRepeat.repeatX;
          final repeatY =
              imageRepeat == ImageRepeat.repeat ||
              imageRepeat == ImageRepeat.repeatY;
          final startX = repeatX
              ? (tileRect.left % tileRect.width) - tileRect.width
              : tileRect.left;
          final startY = repeatY
              ? (tileRect.top % tileRect.height) - tileRect.height
              : tileRect.top;
          final cols = repeatX
              ? ((area.width - startX) / tileRect.width).ceil().clamp(1, 32)
              : 1;
          final rows = repeatY
              ? ((area.height - startY) / tileRect.height).ceil().clamp(1, 32)
              : 1;
          child = Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              for (var ry = 0; ry < rows; ry++)
                for (var cx = 0; cx < cols; cx++)
                  Positioned(
                    left: startX + cx * tileRect.width,
                    top: startY + ry * tileRect.height,
                    width: tileRect.width,
                    height: tileRect.height,
                    child: picture.paint(BoxFit.fill),
                  ),
            ],
          );
        } else {
          child = SizedBox.expand(
            child: picture.paint(BoxFit.none, repeat: imageRepeat),
          );
        }
      } else {
        child = Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fromRect(
              rect: layer.rect(area.size, units),
              child: picture.paint(
                switch (layer.size) {
                  'contain' => BoxFit.contain,
                  'cover' => BoxFit.cover,
                  'auto' => BoxFit.scaleDown,
                  _ =>
                    skinCssWords(layer.size).contains('auto') ||
                            skinCssWords(layer.size).length == 1
                        ? BoxFit.contain
                        : BoxFit.fill,
                },
                repeat: imageRepeat,
              ),
            ),
          ],
        );
      }
    } else {
      return null;
    }
    return area.size == size
        ? child
        : Positioned.fromRect(
            rect: area,
            child: ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: clip.tlRadius,
                topRight: clip.trRadius,
                bottomLeft: clip.blRadius,
                bottomRight: clip.brRadius,
              ),
              child: child,
            ),
          );
  }

  return Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      for (final layer in background.layers.reversed)
        if (layerWidget(layer) case final Widget widget) widget,
    ],
  );
}

RRect _insetShape(RRect shape, EdgeInsets insets) {
  Radius radius(Radius corner, double x, double y) =>
      Radius.elliptical(math.max(0, corner.x - x), math.max(0, corner.y - y));
  return RRect.fromRectAndCorners(
    insets.deflateRect(shape.outerRect),
    topLeft: radius(shape.tlRadius, insets.left, insets.top),
    topRight: radius(shape.trRadius, insets.right, insets.top),
    bottomRight: radius(shape.brRadius, insets.right, insets.bottom),
    bottomLeft: radius(shape.blRadius, insets.left, insets.bottom),
  );
}

class _GradientLayer extends CustomPainter {
  const _GradientLayer(this.layer, this.units, this.ink);
  final _BackgroundLayer layer;
  final SkinUnits units;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = layer.rect(size, units);
    if (rect.isEmpty) return;
    final repeatX = layer.repeat == 'repeat' || layer.repeat == 'repeat-x';
    final repeatY = layer.repeat == 'repeat' || layer.repeat == 'repeat-y';
    final startX = repeatX ? rect.left % rect.width - rect.width : rect.left;
    final startY = repeatY ? rect.top % rect.height - rect.height : rect.top;
    final columns = repeatX
        ? ((size.width - startX) / rect.width).ceil().clamp(0, 128)
        : 1;
    final rows = repeatY
        ? ((size.height - startY) / rect.height).ceil().clamp(0, 128)
        : 1;
    final tile = Offset.zero & rect.size;
    final shader = skinGradient(layer.source, tile, units, ink);
    if (shader == null) return;
    final paint = Paint()..shader = shader;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < columns; x++) {
        canvas.save();
        canvas.translate(startX + x * rect.width, startY + y * rect.height);
        canvas.drawRect(tile, paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_GradientLayer old) =>
      old.layer != layer || old.ink != ink || old.units != units;
}

class _SkinBorder {
  _SkinBorder(Map<String, String> css, SkinUnits units, Color ink) {
    final sizes = List.filled(4, 0.0);
    final styles = List.filled(4, 'none');
    colors = List.filled(4, ink);
    const names = ['top', 'right', 'bottom', 'left'];
    const supportedStyles = {
      'solid',
      'none',
      'hidden',
      'double',
      'dashed',
      'dotted',
    };

    void setSide(int side, String value, [String? property]) {
      final words = skinCssWords(value);
      if (property == null || property == 'width') {
        sizes[side] =
            words.map(units.read).whereType<double>().firstOrNull ??
            (property == null ? 3 : sizes[side]);
      }
      if (property == null || property == 'style') {
        styles[side] =
            words.where(supportedStyles.contains).firstOrNull ??
            (property == null ? 'none' : styles[side]);
      }
      if (property == null || property == 'color') {
        colors[side] =
            words
                .map((word) => skinColor(word, units, ink))
                .whereType<Color>()
                .firstOrNull ??
            (property == null ? ink : colors[side]);
      }
    }

    for (final MapEntry(:key, :value) in css.entries) {
      if (key == 'border') {
        for (var side = 0; side < 4; side++) {
          setSide(side, value);
        }
      } else if (key == 'border-width' ||
          key == 'border-style' ||
          key == 'border-color') {
        final words = skinCssWords(value);
        for (var side = 0; side < 4; side++) {
          final word =
              words.elementAtOrNull(side) ??
              words.elementAtOrNull(side == 3 ? 1 : 0) ??
              words.firstOrNull;
          if (word != null) setSide(side, word, key.substring(7));
        }
      } else {
        for (final (side, name) in names.indexed) {
          final prefix = 'border-$name';
          if (key == prefix) setSide(side, value);
          if (key.startsWith('$prefix-')) {
            setSide(side, value, key.substring(prefix.length + 1));
          }
        }
        const logicalSides = {
          'border-block-start': 0,
          'border-inline-end': 1,
          'border-block-end': 2,
          'border-inline-start': 3,
        };
        for (final MapEntry(key: prefix, value: side) in logicalSides.entries) {
          if (key == prefix) setSide(side, value);
          if (key.startsWith('$prefix-')) {
            setSide(side, value, key.substring(prefix.length + 1));
          }
        }
      }
    }
    for (var side = 0; side < 4; side++) {
      if (styles[side] == 'none' || styles[side] == 'hidden') sizes[side] = 0;
      sizes[side] = math.max(0, sizes[side]);
    }
    width = EdgeInsets.fromLTRB(sizes[3], sizes[0], sizes[1], sizes[2]);
  }

  late final EdgeInsets width;
  late final List<Color> colors;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _SkinBorder &&
          other.width == width &&
          listEquals(other.colors, colors);

  @override
  int get hashCode => Object.hash(width, Object.hashAll(colors));
}

typedef _SkinShadow = ({
  bool inset,
  Offset offset,
  double blur,
  double spread,
  Color color,
});

List<_SkinShadow> _shadows(String? value, SkinUnits units, Color ink) => [
  for (final raw in splitSkinCss(value ?? '', ','))
    if (_shadow(raw, units, ink) case final _SkinShadow shadow) shadow,
];

_SkinShadow? _shadow(String value, SkinUnits units, Color ink) {
  final terms = skinCssWords(value);
  final sizes = terms.map(units.read).whereType<double>().toList();
  if (sizes.length < 2) return null;
  return (
    inset: terms.contains('inset'),
    offset: Offset(sizes[0], sizes[1]),
    blur: math.max(0, sizes.elementAtOrNull(2) ?? 0),
    spread: sizes.elementAtOrNull(3) ?? 0,
    color:
        terms
            .map((word) => skinColor(word, units, ink))
            .whereType<Color>()
            .firstOrNull ??
        ink,
  );
}

class _BoxPainter extends CustomPainter {
  const _BoxPainter(
    this.shape, {
    this.paper,
    this.border,
    required this.shadows,
  });
  final RRect shape;
  final Color? paper;
  final _SkinBorder? border;
  final List<_SkinShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final isBackground = paper != null;
    for (final shadow in shadows.reversed) {
      if (shadow.inset == isBackground) continue;
      _drawShadow(canvas, shadow);
    }
    if (paper case final Color color when color.a > 0) {
      canvas.drawRRect(shape, Paint()..color = color);
    }
    if (border case final _SkinBorder edge when edge.width != EdgeInsets.zero) {
      final outer = shape.outerRect;
      final hole = _insetShape(shape, edge.width);
      final inner = hole.outerRect;
      final corners = [
        outer.topLeft,
        outer.topRight,
        outer.bottomRight,
        outer.bottomLeft,
      ];
      final interior = [
        inner.topLeft,
        inner.topRight,
        inner.bottomRight,
        inner.bottomLeft,
      ];
      canvas.save();
      if (edge.colors.every((color) => color == edge.colors.first)) {
        canvas.drawDRRect(shape, hole, Paint()..color = edge.colors.first);
      } else {
        canvas.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRRect(shape)
            ..addRRect(hole),
        );
        for (var side = 0; side < 4; side++) {
          final next = (side + 1) % 4;
          final path = Path()
            ..addPolygon([
              corners[side],
              corners[next],
              interior[next],
              interior[side],
            ], true);
          canvas.drawPath(path, Paint()..color = edge.colors[side]);
        }
      }
      canvas.restore();
    }
  }

  void _drawShadow(Canvas canvas, _SkinShadow shadow) {
    if (shadow.color.a == 0) return;
    final spread = shadow.inset ? -shadow.spread : shadow.spread;
    final translated = shape.inflate(spread).shift(shadow.offset);
    final paint = Paint()..style = PaintingStyle.fill;

    // Pure hardware `drawDRRect` concentric bands: zero `Path.combine`,
    // zero `clipPath`, and zero `MaskFilter.blur` offscreen FBO allocation
    // on both Android Skia OpenGL and iOS Metal Impeller!
    if (shadow.inset) {
      canvas.save();
      canvas.clipRRect(shape);
      final outer = shape.inflate(
        shadow.blur * 2 + shadow.spread.abs() + shadow.offset.distance + 8,
      );
      if (shadow.blur <= 0.5) {
        paint.color = shadow.color;
        canvas.drawDRRect(outer, translated, paint);
      } else {
        const steps = [
          (0.0, 0.34),
          (0.35, 0.28),
          (0.75, 0.22),
          (1.25, 0.16),
        ];
        for (final (factor, weight) in steps) {
          final hole = translated.deflate(shadow.blur * factor);
          paint.color = shadow.color.withValues(alpha: shadow.color.a * weight);
          canvas.drawDRRect(outer, hole, paint);
        }
      }
      canvas.restore();
      return;
    }

    if (translated.isEmpty) return;
    if (shadow.blur <= 0.5) {
      // Crisp hard shadow: clip out interior with simple RRect difference if overlapping
      paint.color = shadow.color;
      if (shadow.offset == Offset.zero && spread > 0) {
        canvas.drawDRRect(translated, shape, paint);
      } else {
        canvas.save();
        canvas.clipRRect(shape, doAntiAlias: false);
        // Clip inverse is not available on all backends without Path, so only draw outside:
        canvas.restore();
        final outerBound = translated.outerRect
            .expandToInclude(shape.outerRect)
            .inflate(4);
        canvas.save();
        canvas.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(outerBound)
            ..addRRect(shape),
          doAntiAlias: false,
        );
        canvas.drawRRect(translated, paint);
        canvas.restore();
      }
      return;
    }

    // Soft blurred drop shadow using 4 fast concentric `drawDRRect` rings:
    const rings = [
      (0.18, 0.36),
      (0.45, 0.26),
      (0.82, 0.18),
      (1.28, 0.09),
    ];
    if (shadow.offset == Offset.zero) {
      for (final (expand, weight) in rings) {
        final ringOuter = translated.inflate(shadow.blur * expand);
        paint.color = shadow.color.withValues(alpha: shadow.color.a * weight);
        canvas.drawDRRect(ringOuter, shape, paint);
      }
    } else {
      final outerBound = translated
          .inflate(shadow.blur * 1.4)
          .outerRect
          .expandToInclude(shape.outerRect)
          .inflate(2);
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(outerBound)
          ..addRRect(shape),
        doAntiAlias: false,
      );
      for (final (expand, weight) in rings) {
        final ringOuter = translated.inflate(shadow.blur * expand);
        paint.color = shadow.color.withValues(alpha: shadow.color.a * weight);
        canvas.drawRRect(ringOuter, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BoxPainter old) =>
      old.shape != shape ||
      old.paper != paper ||
      old.border != border ||
      !listEquals(old.shadows, shadows);
}

class _SkinClip extends CustomClipper<Path> {
  const _SkinClip(this.value, this.units);
  final String value;
  final SkinUnits units;

  @override
  Path getClip(Size size) {
    final rect = Offset.zero & size;
    if (value.startsWith('inset(')) {
      final terms = value.substring(6, value.length - 1).split(' round ');
      final x = units.edges(terms.first, basis: size.width);
      final y = units.edges(terms.first, basis: size.height);
      final inner = EdgeInsets.fromLTRB(
        x.left,
        y.top,
        x.right,
        y.bottom,
      ).deflateRect(rect);
      return Path()..addRRect(
        skinRadius(terms.elementAtOrNull(1), units, inner.size).toRRect(inner),
      );
    }
    if (value.startsWith('polygon(')) {
      final terms = splitSkinCss(value.substring(8, value.length - 1), ',');
      final path = Path();
      if (terms.firstOrNull == 'evenodd') {
        path.fillType = PathFillType.evenOdd;
        terms.removeAt(0);
      }
      final points = [
        for (final term in terms)
          skinPositionPair(term, size, Size.zero, units),
      ];
      if (points.length >= 3) return path..addPolygon(points, true);
    }
    return Path()..addRect(rect);
  }

  @override
  bool shouldReclip(_SkinClip oldClipper) =>
      oldClipper.value != value || oldClipper.units != units;
}

/// 将 CSS `mix-blend-mode` 映射为 Flutter [BlendMode]。
BlendMode? _parseBlendMode(String? raw) {
  return switch (raw?.trim().toLowerCase()) {
    'multiply' => BlendMode.multiply,
    'screen' => BlendMode.screen,
    'overlay' => BlendMode.overlay,
    'darken' => BlendMode.darken,
    'lighten' => BlendMode.lighten,
    'color-dodge' => BlendMode.colorDodge,
    'color-burn' => BlendMode.colorBurn,
    'hard-light' => BlendMode.hardLight,
    'soft-light' => BlendMode.softLight,
    'difference' => BlendMode.difference,
    'exclusion' => BlendMode.exclusion,
    'hue' => BlendMode.hue,
    'saturation' => BlendMode.saturation,
    'color' => BlendMode.color,
    'luminosity' => BlendMode.luminosity,
    'plus-lighter' => BlendMode.plus,
    _ => null,
  };
}

/// 使用 `saveLayer(Paint()..blendMode = ...)` 实现 CSS `mix-blend-mode` 图层混合渲染。
class _SkinBlendLayer extends SingleChildRenderObjectWidget {
  const _SkinBlendLayer({required this.blendMode, required super.child});

  final BlendMode blendMode;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSkinBlendLayer(blendMode);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSkinBlendLayer renderObject,
  ) {
    renderObject.blendMode = blendMode;
  }
}

class _RenderSkinBlendLayer extends RenderProxyBox {
  _RenderSkinBlendLayer(this._blendMode);

  BlendMode _blendMode;

  set blendMode(BlendMode value) {
    if (_blendMode == value) return;
    _blendMode = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    context.canvas.saveLayer(
      offset & size,
      Paint()..blendMode = _blendMode,
    );
    super.paint(context, offset);
    context.canvas.restore();
  }
}
