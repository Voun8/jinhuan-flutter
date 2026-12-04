import 'dart:math' as math;

import 'package:flutter/material.dart';

// Match the web ceremony beats; all times use one disposable animation clock.
enum DrawCeremony {
  normal('N', Color(0xffb5c9df), .8, 0, .6, .6),
  rare('R', Color(0xff80d5aa), 2.6, 0, .9, .9),
  superRare('SR', Color(0xffc2a8ff), 5.4, .7, 1.3, 2),
  legendary('SSR', Color(0xffffd36b), 8.4, 2.6, 1.5, 4.1),
  ultra('UR', Color(0xffffa2da), 10.2, 4, 1.1, 6.4);

  const DrawCeremony(
    this.label,
    this.color,
    this.seconds,
    this.revealAt,
    this.flipDuration,
    this.landedAt,
  );

  final String label;
  final Color color;
  final double seconds;
  final double revealAt;
  final double flipDuration;
  final double landedAt;

  static DrawCeremony forRarity(String rarity) =>
      values.firstWhere((value) => value.label == rarity, orElse: () => normal);

  String phase(double time) {
    if (time >= landedAt) return '左右滑动查看卡牌';
    if (this == ultra) {
      if (time < 2) return '棱镜共鸣';
      if (time < 4) return '虹彩降临';
      return '全息光膜碎裂';
    }
    if (this == legendary && time < revealAt) return '星光汇聚';
    if (this == superRare && time < revealAt) return '紫晶涟漪';
    return '卡牌揭晓';
  }
}

const drawHoloColors = [
  Color(0xffef659b),
  Color(0xffffbb6a),
  Color(0xffffe596),
  Color(0xff75e5c2),
  Color(0xff78baff),
  Color(0xffbd91ff),
  Color(0xffef659b),
];

double drawInterval(double time, double start, double duration) =>
    ((time - start) / duration).clamp(0.0, 1.0);

class DrawCeremonyPainter extends CustomPainter {
  DrawCeremonyPainter({required this.clock, required this.ceremony})
    : super(repaint: clock);

  final Animation<double> clock;
  final DrawCeremony ceremony;

  @override
  void paint(Canvas canvas, Size size) {
    final time = clock.value * ceremony.seconds;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.max(size.width, size.height) * .65;
    final bounds = Offset.zero & size;
    final color = ceremony.color;
    final high = ceremony.index >= 3;
    final finish = 1 - drawInterval(time, ceremony.seconds - 1.4, 1.4);
    final glow =
        .12 + .13 * math.sin(math.min(time, ceremony.landedAt) * 1.6).abs();
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: glow),
            Colors.transparent,
          ],
          radius: .75,
        ).createShader(bounds),
    );

    // Stable seeds avoid allocating a particle simulation or changing positions
    // unpredictably on rebuild. The field freezes when reduced motion is on.
    final paint = Paint();
    for (var i = 0; i < 48; i++) {
      final x = ((i * .61803398875) % 1) * size.width;
      final y = ((i * .381966 + (1 - clock.value) * .14) % 1) * size.height;
      final alpha = .14 + .22 * (math.sin(i * 1.7 + time) * .5 + .5);
      paint.color = color.withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y), i % 5 == 0 ? 1.4 : .7, paint);
    }
    if (clock.value >= 1) return;

    if (high) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(time * .12);
      for (var i = 0; i < 14; i++) {
        final angle = i * math.pi * 2 / 14;
        final rayColor = ceremony == DrawCeremony.ultra
            ? drawHoloColors[i % 6]
            : color;
        final ray = Path()
          ..moveTo(0, 0)
          ..lineTo(math.cos(angle) * radius, math.sin(angle) * radius)
          ..lineTo(
            math.cos(angle + .045) * radius,
            math.sin(angle + .045) * radius,
          )
          ..close();
        canvas.drawPath(
          ray,
          Paint()
            ..shader =
                RadialGradient(
                  colors: [
                    rayColor.withValues(alpha: .23 * finish),
                    Colors.transparent,
                  ],
                ).createShader(
                  Rect.fromCircle(center: Offset.zero, radius: radius),
                ),
        );
      }
      canvas.restore();
    }

    if (ceremony.index >= 2) {
      for (var band = 0; band < 3; band++) {
        final y = size.height * (.42 + band * .08);
        final wave = math.sin(time * 1.8 + band) * 45;
        final path = Path()
          ..moveTo(-40, y + wave)
          ..cubicTo(
            size.width * .25,
            y - 90 - wave,
            size.width * .72,
            y + 90 + wave,
            size.width + 40,
            y - wave,
          );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (high ? 19.0 : 9.0) - band * 2
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12)
            ..shader = LinearGradient(
              colors: ceremony == DrawCeremony.ultra
                  ? drawHoloColors
                        .map((c) => c.withValues(alpha: .43 * finish))
                        .toList()
                  : [
                      Colors.transparent,
                      color.withValues(alpha: .62 * finish),
                      Colors.transparent,
                    ],
            ).createShader(bounds),
        );
      }
    }

    if (time < ceremony.revealAt && high) {
      final charge = drawInterval(time, 0, ceremony.revealAt);
      for (var i = 0; i < 36; i++) {
        final angle = i * 2.39996 + time * .6;
        final distance = radius * (1 - charge * .8) * (.35 + (i % 7) / 10);
        final p = center + Offset(math.cos(angle), math.sin(angle)) * distance;
        paint.color =
            (ceremony == DrawCeremony.ultra ? drawHoloColors[i % 6] : color)
                .withValues(alpha: .7);
        _star(canvas, p, i % 3 == 0 ? 4 : 2, paint);
      }
    }

    final burst = time - ceremony.landedAt;
    if (burst >= 0) {
      final length = high ? 3.2 : 1.6;
      final progress = drawInterval(burst, 0, length);
      final strength = 1 - progress;
      for (var i = 0; i < (high ? 70 : 24); i++) {
        final angle = i * 2.39996;
        final speed = .28 + (i % 9) * .045;
        final distance =
            38 + radius * speed * Curves.easeOutCubic.transform(progress);
        final p =
            center +
            Offset(
              math.cos(angle) * distance,
              math.sin(angle) * distance +
                  burst * burst * (i % 3 == 0 ? 10 : -6),
            );
        paint.color =
            (ceremony == DrawCeremony.ultra ? drawHoloColors[i % 6] : color)
                .withValues(alpha: strength * .85);
        _star(canvas, p, (1.8 + i % 4) * strength, paint);
      }
      _rings(canvas, center, radius, burst, high ? 6 : 2, finish);
    }
    if (ceremony == DrawCeremony.ultra && time < 4) {
      for (final beat in [.45, 1.2, 1.8, 2.25]) {
        final elapsed = time - beat;
        if (elapsed >= 0 && elapsed < 1.1) {
          _rings(canvas, center, radius * .8, elapsed, 1, 1);
        }
      }
    }
  }

  void _rings(
    Canvas canvas,
    Offset center,
    double radius,
    double elapsed,
    int count,
    double strength,
  ) {
    for (var i = 0; i < count; i++) {
      final progress = drawInterval(elapsed, i * .23, 1.6);
      if (progress <= 0 || progress >= 1) continue;
      final color = ceremony == DrawCeremony.ultra
          ? drawHoloColors[i % 6]
          : ceremony.color;
      canvas.drawCircle(
        center,
        radius * Curves.easeOutCubic.transform(progress),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color.withValues(alpha: (1 - progress) * .48 * strength),
      );
    }
  }

  void _star(Canvas canvas, Offset p, double size, Paint paint) {
    final path = Path()
      ..moveTo(p.dx, p.dy - size)
      ..lineTo(p.dx + size * .24, p.dy - size * .24)
      ..lineTo(p.dx + size, p.dy)
      ..lineTo(p.dx + size * .24, p.dy + size * .24)
      ..lineTo(p.dx, p.dy + size)
      ..lineTo(p.dx - size * .24, p.dy + size * .24)
      ..lineTo(p.dx - size, p.dy)
      ..lineTo(p.dx - size * .24, p.dy - size * .24)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(DrawCeremonyPainter oldDelegate) =>
      oldDelegate.clock != clock || oldDelegate.ceremony != ceremony;
}

class DrawHologramPainter extends CustomPainter {
  const DrawHologramPainter(this.time);

  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    if (time < 4 || time >= 6.4) return;
    final rect = Offset.zero & size;
    final dissolve = drawInterval(time, 5.1, 1.3);
    final edge = size.height * dissolve;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)));
    canvas.clipRect(Rect.fromLTRB(0, edge, size.width, size.height));
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-1 + math.sin(time) * .4, -1),
          end: const Alignment(1, 1),
          colors: drawHoloColors.map((c) => c.withValues(alpha: .88)).toList(),
        ).createShader(rect),
    );
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: .32)
      ..strokeWidth = .8;
    for (var i = -12; i < 28; i++) {
      final x = i * 22.0 + time * 15 % 22;
      canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), grid);
      canvas.drawLine(Offset(x, 0), Offset(x - size.height, size.height), grid);
    }
    canvas.restore();
    if (dissolve > 0) {
      canvas.drawLine(
        Offset(0, edge),
        Offset(size.width, edge),
        Paint()
          ..color = Colors.white.withValues(alpha: .9)
          ..strokeWidth = 2,
      );
      for (var i = 0; i < 22; i++) {
        final drift = ((time * .8 + i * .618) % 1);
        final p = Offset(size.width * ((i * .618) % 1), edge - drift * 55);
        canvas.drawCircle(
          p,
          1.8 * (1 - drift),
          Paint()..color = drawHoloColors[i % 6].withValues(alpha: 1 - drift),
        );
      }
    }
  }

  @override
  bool shouldRepaint(DrawHologramPainter oldDelegate) =>
      oldDelegate.time != time;
}
