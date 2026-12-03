import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'chat_skin_css.dart';

final _token = RegExp(
  r'\s*((?:\d+(?:\.\d*)?|\.\d+)(?:%|px|rem|em|vw|vh|deg|turn|rad)?|[a-z-]+(?=\()|[a-z]+|[()+*/,-])',
);
final _dimension = RegExp(
  r'^((?:\d+(?:\.\d*)?|\.\d+))(%|px|rem|em|vw|vh|deg|turn|rad)?$',
);

class SkinUnits {
  const SkinUnits(this.viewport, this.fontSize);
  final Size viewport;
  final double fontSize;

  double? read(String? value, {double basis = 1}) {
    if (value == null) return null;
    final expression = value.trimRight();
    final tokens = <String>[];
    var offset = 0;
    while (offset < expression.length) {
      final match = _token.matchAsPrefix(expression, offset);
      if (match == null) return null;
      tokens.add(match[1]!);
      offset = match.end;
    }
    return _Expression(tokens, this, basis).read();
  }

  EdgeInsets edges(String? value, {double basis = 1}) {
    final terms = skinCssWords(value ?? '');
    final top = read(terms.firstOrNull, basis: basis) ?? 0;
    final right = read(terms.elementAtOrNull(1), basis: basis) ?? top;
    final bottom = read(terms.elementAtOrNull(2), basis: basis) ?? top;
    final left = read(terms.elementAtOrNull(3), basis: basis) ?? right;
    return EdgeInsets.fromLTRB(left, top, right, bottom);
  }
}

class _Expression {
  _Expression(this.tokens, this.units, this.basis);
  final List<String> tokens;
  final SkinUnits units;
  final double basis;
  int _index = 0;
  String? get _next => tokens.elementAtOrNull(_index);

  double? read() {
    final value = _sum();
    return _next == null && value.isFinite ? value : null;
  }

  bool _accept(String symbol) {
    if (_next != symbol) return false;
    _index++;
    return true;
  }

  double _sum() {
    var value = _product();
    while (_next == '+' || _next == '-') {
      final add = _accept('+');
      if (!add) _index++;
      final rhs = _product();
      value = add ? value + rhs : value - rhs;
    }
    return value;
  }

  double _product() {
    var value = _atom();
    while (_next == '*' || _next == '/') {
      final multiply = _accept('*');
      if (!multiply) _index++;
      final rhs = _atom();
      value = multiply ? value * rhs : value / rhs;
    }
    return value;
  }

  double _atom() {
    if (_accept('-')) return -_atom();
    if (_accept('+')) return _atom();
    if (_accept('(')) {
      final value = _sum();
      return _accept(')') ? value : double.nan;
    }
    final term = _next;
    if (term == null) return double.nan;
    _index++;
    final match = _dimension.firstMatch(term);
    if (match != null) {
      final value = double.parse(match[1]!);
      return value *
          switch (match[2]) {
            '%' => basis / 100,
            'em' => units.fontSize,
            'rem' => 16,
            'vw' => units.viewport.width / 100,
            'vh' => units.viewport.height / 100,
            'turn' => 360,
            'rad' => 180 / math.pi,
            _ => 1,
          };
    }
    if (!_accept('(')) return double.nan;
    if (term == 'round' && _next == 'nearest') {
      _index++;
      _accept(',');
    }
    final argumentStart = _index;
    final values = <double>[_sum()];
    while (_accept(',')) {
      values.add(_sum());
    }
    final hasAngle =
        (term == 'sin' || term == 'cos') &&
        tokens
            .getRange(argumentStart, _index)
            .any(
              (part) =>
                  part.endsWith('deg') ||
                  part.endsWith('rad') ||
                  part.endsWith('turn'),
            );
    if (!_accept(')') || values.any((value) => !value.isFinite)) {
      return double.nan;
    }
    return switch ((term, values)) {
      ('calc', [final value]) => value,
      ('abs', [final value]) => value.abs(),
      ('sin', [final value]) => math.sin(
        hasAngle ? value * math.pi / 180 : value,
      ),
      ('cos', [final value]) => math.cos(
        hasAngle ? value * math.pi / 180 : value,
      ),
      ('min', _) => values.reduce(math.min),
      ('max', _) => values.reduce(math.max),
      ('clamp', [final min, final value, final max]) => math.max(
        min,
        math.min(value, max),
      ),
      ('round', [final value, final step]) when step != 0 =>
        (value / step).roundToDouble() * step,
      _ => double.nan,
    };
  }
}

const _namedColors = {
  'transparent': Colors.transparent,
  'white': Colors.white,
  'black': Colors.black,
  'red': Color(0xffff0000),
  'blue': Color(0xff0000ff),
  'gold': Color(0xffffd700),
  'pink': Color(0xffffc0cb),
  'yellow': Color(0xffffff00),
};

Color? skinColor(String? raw, SkinUnits units, [Color? current]) {
  if (raw == null) return null;
  final value = raw.trim().toLowerCase();
  if (value == 'currentcolor') return current;
  if (_namedColors[value] case final Color color) return color;
  if (value.startsWith('#')) {
    var hex = value.substring(1);
    if (hex.length == 3 || hex.length == 4) {
      hex = hex.split('').map((x) => x + x).join();
    }
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed == null) return null;
    return switch (hex.length) {
      6 => Color(0xff000000 | parsed),
      8 => Color(((parsed & 0xff) << 24) | (parsed >> 8)),
      _ => null,
    };
  }
  if (!value.endsWith(')')) return null;
  final open = value.indexOf('(');
  if (open < 0) return null;
  final name = value.substring(0, open);
  final args = value.substring(open + 1, value.length - 1);
  if (name == 'rgb' || name == 'rgba' || name == 'hsl' || name == 'hsla') {
    final terms = splitSkinCss(args, ', /');
    if (terms.length < 3) return null;
    final alpha = (units.read(terms.elementAtOrNull(3)) ?? 1).clamp(0.0, 1.0);
    if (name.startsWith('hs')) {
      return HSLColor.fromAHSL(
        alpha,
        (units.read(terms[0]) ?? 0) % 360,
        (units.read(terms[1]) ?? 0).clamp(0, 1),
        (units.read(terms[2]) ?? 0).clamp(0, 1),
      ).toColor();
    }
    int channel(int index) =>
        (units.read(terms[index], basis: 255) ?? 0).clamp(0, 255).round();
    return Color.fromARGB(
      (alpha * 255).round(),
      channel(0),
      channel(1),
      channel(2),
    );
  }
  if (name == 'color-mix') {
    final terms = splitSkinCss(args, ',');
    if (terms.length != 3) return null;
    final left = skinCssWords(terms[1]);
    final right = skinCssWords(terms[2]);
    final a = skinColor(left.firstOrNull, units, current);
    final b = skinColor(right.firstOrNull, units, current);
    if (a == null || b == null) return null;
    final x = units.read(left.elementAtOrNull(1));
    final y = units.read(right.elementAtOrNull(1));
    final wa = (x ?? (y == null ? .5 : 1 - y)).clamp(0.0, 1.0);
    final wb = (y ?? (x == null ? .5 : 1 - x)).clamp(0.0, 1.0);
    final alpha = a.a * wa + b.a * wb;
    if (alpha == 0) return Colors.transparent;
    double blend(double aChannel, double bChannel) =>
        (aChannel * a.a * wa + bChannel * b.a * wb) / alpha;
    return Color.from(
      alpha: (alpha / math.max(1, wa + wb)).clamp(0, 1),
      red: blend(a.r, b.r),
      green: blend(a.g, b.g),
      blue: blend(a.b, b.b),
    );
  }
  return null;
}

String? skinContent(String? value) {
  if (value == null || value.isEmpty || value == 'none' || value == 'normal') {
    return null;
  }
  final quote = value[0];
  if ((quote != '"' && quote != "'") || !value.endsWith(quote)) return null;
  return value.substring(1, value.length - 1).replaceAllMapped(
    RegExp(r'\\([0-9a-fA-F]{1,6})\s?|\\(.)'),
    (m) {
      final code = int.tryParse(m[1] ?? '', radix: 16);
      return code == null || code > 0x10ffff
          ? (m[2] ?? '')
          : String.fromCharCode(code);
    },
  );
}

double skinPosition(
  String? value,
  double span,
  double remaining,
  SkinUnits units,
) => switch (value) {
  'left' || 'top' => 0,
  'center' => remaining / 2,
  'right' || 'bottom' => remaining,
  _ =>
    units.read(value, basis: value?.contains('%') == true ? remaining : span) ??
        0,
};

Offset skinPositionPair(String raw, Size box, Size layer, SkinUnits units) {
  final words = skinCssWords(raw);
  final x = words.firstOrNull;
  final y = words.elementAtOrNull(1);
  if (words.length >= 3) {
    double? horizontal;
    double? vertical;
    for (var i = 0; i < words.length; i++) {
      final edge = words[i];
      if (!const {'left', 'right', 'top', 'bottom'}.contains(edge)) continue;
      final isX = edge == 'left' || edge == 'right';
      final span = isX ? box.width : box.height;
      final remaining = isX ? span - layer.width : span - layer.height;
      final offset = units.read(words.elementAtOrNull(i + 1), basis: remaining);
      if (offset != null) i++;
      final position = edge == 'left' || edge == 'top'
          ? offset ?? 0
          : remaining - (offset ?? 0);
      if (isX) {
        horizontal = position;
      } else {
        vertical = position;
      }
    }
    return Offset(
      horizontal ?? (box.width - layer.width) / 2,
      vertical ?? (box.height - layer.height) / 2,
    );
  }
  if (x == 'top' || x == 'bottom') {
    return Offset(
      skinPosition(y ?? 'center', box.width, box.width - layer.width, units),
      skinPosition(x, box.height, box.height - layer.height, units),
    );
  }
  return Offset(
    skinPosition(x, box.width, box.width - layer.width, units),
    skinPosition(y ?? 'center', box.height, box.height - layer.height, units),
  );
}

Matrix4? skinTransform(String? value, SkinUnits units, Size size) {
  if (value == null || value == 'none') return null;
  final matrix = Matrix4.identity();
  for (final term in skinCssWords(value)) {
    final open = term.indexOf('(');
    if (open < 0 || !term.endsWith(')')) continue;
    final args = splitSkinCss(term.substring(open + 1, term.length - 1), ',');
    double? get(int index, [double basis = 1]) =>
        units.read(args.elementAtOrNull(index), basis: basis);
    final first = get(0);
    final angle = (first ?? 0) * math.pi / 180;
    switch (term.substring(0, open)) {
      case 'translate' || 'translate3d':
        matrix.translateByDouble(
          get(0, size.width) ?? 0,
          get(1, size.height) ?? 0,
          get(2) ?? 0,
          1,
        );
      case 'translateX':
        matrix.translateByDouble(get(0, size.width) ?? 0, 0, 0, 1);
      case 'translateY':
        matrix.translateByDouble(0, get(0, size.height) ?? 0, 0, 1);
      case 'scale' || 'scale3d':
        matrix.scaleByDouble(first ?? 1, get(1) ?? first ?? 1, get(2) ?? 1, 1);
      case 'scaleX':
        matrix.scaleByDouble(first ?? 1, 1, 1, 1);
      case 'scaleY':
        matrix.scaleByDouble(1, first ?? 1, 1, 1);
      case 'rotate' || 'rotateZ':
        matrix.rotateZ(angle);
      case 'rotateX':
        matrix.rotateX(angle);
      case 'rotateY':
        matrix.rotateY(angle);
      case 'skewX':
        matrix.multiply(Matrix4.identity()..setEntry(0, 1, math.tan(angle)));
      case 'skewY':
        matrix.multiply(Matrix4.identity()..setEntry(1, 0, math.tan(angle)));
      case 'perspective' when first != null && first > 0:
        matrix.multiply(Matrix4.identity()..setEntry(3, 2, -1 / first));
    }
  }
  return matrix;
}

bool isSkinGradient(String value) => value.contains('gradient(');

Shader? skinGradient(String expression, Rect rect, SkinUnits units, Color ink) {
  final open = expression.indexOf('(');
  if (open <= 0 || rect.isEmpty) return null;
  final end = skinCssFunctionEnd(expression, open);
  if (end < 0) return null;
  final name = expression.substring(0, open);
  final terms = splitSkinCss(expression.substring(open + 1, end), ',');
  if (terms.isEmpty) return null;
  final first = skinCssWords(terms.first).firstOrNull;
  final settings = skinColor(first, units, ink) == null
      ? terms.removeAt(0)
      : '';
  final radial = name.contains('radial');
  final conic = name.contains('conic');
  final repeated = name.startsWith('repeating-');
  final position = settings.contains(' at ')
      ? settings.substring(settings.indexOf(' at ') + 4)
      : settings.startsWith('at ')
      ? settings.substring(3)
      : 'center';
  final center =
      rect.topLeft + skinPositionPair(position, rect.size, Size.zero, units);
  final rotation = settings.startsWith('from ')
      ? settings.substring(5).split(' at ').first
      : '0deg';
  final double angle =
      (units.read(conic ? rotation : settings) ??
          switch (settings) {
            'to top' => 0,
            'to right' => 90,
            'to left' => 270,
            'to bottom right' || 'to right bottom' => 135,
            'to top right' || 'to right top' => 45,
            'to top left' || 'to left top' => 315,
            'to bottom left' || 'to left bottom' => 225,
            _ => 180,
          }) *
      math.pi /
      180;
  final vector = Offset(math.sin(angle), -math.cos(angle));
  final line =
      (vector.dx.abs() * rect.width + vector.dy.abs() * rect.height) / 2;
  final near = [
    center.dx - rect.left,
    rect.right - center.dx,
    center.dy - rect.top,
    rect.bottom - center.dy,
  ].reduce(math.min);
  final far = [
    rect.topLeft,
    rect.topRight,
    rect.bottomLeft,
    rect.bottomRight,
  ].map((corner) => (center - corner).distance).reduce(math.max);
  final explicit = skinCssWords(settings.split(' at ').first)
      .map((value) => units.read(value, basis: rect.shortestSide / 2))
      .whereType<double>()
      .firstOrNull;
  final radius = math.max(
    .01,
    explicit ?? (settings.contains('closest-side') ? near : far),
  );
  final base = conic
      ? 360.0
      : radial
      ? radius
      : line * 2;
  if (base < .01) return null;

  final colors = <Color>[];
  final stops = <double?>[];
  for (final term in terms) {
    final words = skinCssWords(term);
    final color = skinColor(words.firstOrNull, units, ink);
    if (color == null) continue;
    final offsets = words
        .skip(1)
        .map((value) => units.read(value, basis: base))
        .whereType<double>()
        .toList();
    for (final offset in offsets.isEmpty ? <double?>[null] : offsets) {
      colors.add(color);
      stops.add(offset == null ? null : offset / base);
    }
  }
  if (colors.length < 2) return null;
  stops[0] ??= 0;
  stops[stops.length - 1] ??= 1;
  var previous = 0;
  for (var i = 1; i < stops.length; i++) {
    if (stops[i] == null) continue;
    stops[i] = math.max(stops[previous]!, stops[i]!);
    for (var j = previous + 1; j < i; j++) {
      stops[j] = ui.lerpDouble(
        stops[previous],
        stops[i],
        (j - previous) / (i - previous),
      );
    }
    previous = i;
  }
  final start = repeated ? stops.first! : 0.0;
  final finish = repeated ? math.max(start + .001, stops.last!) : 1.0;
  final positions = stops
      .map((value) => ((value! - start) / (finish - start)).clamp(0.0, 1.0))
      .toList();
  final tile = repeated ? TileMode.repeated : TileMode.clamp;
  if (conic) {
    final origin = angle - math.pi / 2;
    return ui.Gradient.sweep(
      center,
      colors,
      positions,
      tile,
      start * 2 * math.pi,
      finish * 2 * math.pi,
      GradientRotation(origin).transform(rect).storage,
    );
  }
  if (radial) {
    return ui.Gradient.radial(center, radius * finish, colors, positions, tile);
  }
  return ui.Gradient.linear(
    rect.center + vector * (line * (2 * start - 1)),
    rect.center + vector * (line * (2 * finish - 1)),
    colors,
    positions,
    tile,
  );
}
