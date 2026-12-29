import 'dart:math' as math;

import 'package:flutter/material.dart';

class DuelLandscape extends CustomPainter {
  const DuelLandscape();
  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final paint = Paint();
    canvas.drawRect(
      area,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff071417),
            Color(0xff25484e),
            Color(0xff548681),
            Color(0xff082123),
          ],
          stops: [0, .38, .62, 1],
        ).createShader(area),
    );
    final random = math.Random(22);
    final w = size.width, h = size.height;
    const ranges = [
      Color(0xff274b56),
      Color(0xff1a5869),
      Color(0xff157071),
      Color(0xff126253),
      Color(0xff114038),
      Color(0xff0b2829),
    ];
    for (final (layer, color) in ranges.indexed) {
      final ridge = Path();
      final base = .30 + layer * .092;
      double elevation(double x) =>
          h *
          (base +
              .11 * math.sin(math.pi * x) +
              .046 * math.sin(19 * x + layer * 4) +
              .026 * math.cos(38 * x - layer) +
              .009 * math.sin(x * 105 + layer));
      ridge.moveTo(0, elevation(0));
      for (double x = 0; x < w; x += 4) {
        ridge.lineTo(x, elevation(x / w) + random.nextDouble() * 2);
      }
      ridge.lineTo(w, elevation(1));
      final shape = Path.from(ridge)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      final bounds = Rect.fromLTWH(0, h * (base - .05), w, h * .31);
      canvas.drawPath(
        shape,
        paint
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, const Color(0xff081f24)],
          ).createShader(bounds),
      );
      canvas.drawPath(
        ridge,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x6bc7b780)
          ..strokeWidth = .85,
      );
      canvas.save();
      canvas.clipPath(shape);
      final vein = Paint()
        ..color = const Color(0x0ef3e1b3)
        ..strokeWidth = .55;
      for (int i = 0; i < 280; i++) {
        final x = random.nextDouble(), y = elevation(x);
        canvas.drawLine(Offset(x * w, y), Offset(x * w + 5, h * .13 + y), vein);
      }
      canvas.restore();
      if (layer == 1 || layer == 3) {
        final mist = Rect.fromCenter(
          center: Offset(w * .5, h * (base + .13)),
          width: w,
          height: h * .20,
        );
        canvas.drawRect(
          mist,
          paint
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Color(0x56d7e9d5),
                Colors.transparent,
              ],
            ).createShader(mist),
        );
      }
    }
    canvas.drawRect(
      area,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xe6081719), Color(0xff0a181b)],
          stops: [.52, .85, 1],
        ).createShader(area),
    );
  }

  @override
  bool shouldRepaint(DuelLandscape oldDelegate) => false;
}
