import 'dart:math' as math;

import 'package:flutter/material.dart';

// Match the web `100bcards` / `52dmeme.com/draw` ceremony beats; all times use
// one disposable animation clock so tests and reduced-motion stay deterministic.
enum DrawCeremony {
  normal('N', Color(0xffb5c9df), .8, 0, .6, .6),
  rare('R', Color(0xff4a86e6), 2.6, 0, .9, .9),
  superRare('SR', Color(0xff9c6cf0), 5.4, .7, 1.3, 2),
  legendary('SSR', Color(0xffffb830), 8.4, 2.6, 1.5, 4.1),
  ultra('UR', Color(0xffff5fa2), 10.2, 4, 1.1, 6.4);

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

  static DrawCeremony forRarity(String rarity) {
    final normalized = rarity.trim().toUpperCase();
    return values.firstWhere(
      (value) => value.label == normalized,
      orElse: () => normal,
    );
  }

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
  Color(0xffff3d7f),
  Color(0xffff9f0a),
  Color(0xffffd60a),
  Color(0xff22d39a),
  Color(0xff2f9bff),
  Color(0xffa855f7),
  Color(0xffff3d7f),
];

const _ssrGoldWave = [
  Color(0xfffff1cc),
  Color(0xffffd36b),
  Color(0xfff5a623),
  Color(0xffff7a1a),
  Color(0xffffd36b),
  Color(0xfffff1cc),
];

const _srVioletWave = [
  Color(0xff8b4dff),
  Color(0xffb98cff),
  Color(0xffff6fd0),
  Color(0xff6a35e0),
];

double drawInterval(double time, double start, double duration) =>
    ((time - start) / duration).clamp(0.0, 1.0);

double _easeInOutCubic(double t) =>
    t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

/// Full-screen background & particle FX engine ported from `draw-fx.js`
/// (`fx.band` aurora curtains, `fx.bubble` rising orbs, `dr-ur-rays` spinning
/// conic beams, `dr-beat` heartbeat flashes, and `fx.ripples` + star burst).
class DrawCeremonyPainter extends CustomPainter {
  DrawCeremonyPainter({required this.clock, required this.ceremony})
    : super(repaint: clock);

  final Animation<double> clock;
  final DrawCeremony ceremony;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final time = clock.value * ceremony.seconds;
    final center = Offset(size.width / 2, size.height * .46);
    final radius = math.max(size.width, size.height) * .72;
    final bounds = Offset.zero & size;
    final color = ceremony.color;
    final isUr = ceremony == DrawCeremony.ultra;
    final isSsr = ceremony == DrawCeremony.legendary;
    final isSr = ceremony == DrawCeremony.superRare;
    final high = ceremony.index >= 3;
    final finish = 1 - drawInterval(time, ceremony.seconds - 1.4, 1.4);

    // 1. Deep velvet radial stage glow (`dr-dim` + ambient aura)
    final glow =
        .16 + .16 * math.sin(math.min(time, ceremony.landedAt) * 1.8).abs();
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.08),
          colors: [
            color.withValues(alpha: glow),
            const Color(0xff1d1840).withValues(alpha: high ? .65 : .35),
            Colors.transparent,
          ],
          stops: const [0, .52, 1],
          radius: .88,
        ).createShader(bounds),
    );

    // 2. UR Spinning Rainbow Conic Rays (`dr-ur-rays`)
    if (isUr && clock.value < 1) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(time * .24);
      const rayCount = 18;
      for (var i = 0; i < rayCount; i++) {
        final angle = i * math.pi * 2 / rayCount;
        final rayColor = drawHoloColors[i % 6];
        final ray = Path()
          ..moveTo(0, 0)
          ..lineTo(math.cos(angle) * radius, math.sin(angle) * radius)
          ..lineTo(
            math.cos(angle + .09) * radius,
            math.sin(angle + .09) * radius,
          )
          ..close();
        canvas.drawPath(
          ray,
          Paint()
            ..shader = RadialGradient(
              colors: [
                Colors.white.withValues(alpha: .16 * finish),
                rayColor.withValues(alpha: .28 * finish),
                Colors.transparent,
              ],
              stops: const [0, .28, 1],
            ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius)),
        );
      }
      canvas.restore();
    } else if (isSsr && clock.value < 1) {
      // SSR golden sunbeams
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(time * .15);
      for (var i = 0; i < 14; i++) {
        final angle = i * math.pi * 2 / 14;
        final ray = Path()
          ..moveTo(0, 0)
          ..lineTo(math.cos(angle) * radius, math.sin(angle) * radius)
          ..lineTo(
            math.cos(angle + .075) * radius,
            math.sin(angle + .075) * radius,
          )
          ..close();
        canvas.drawPath(
          ray,
          Paint()
            ..shader = RadialGradient(
              colors: [
                const Color(0xfffff1cc).withValues(alpha: .26 * finish),
                color.withValues(alpha: .20 * finish),
                Colors.transparent,
              ],
              stops: const [0, .3, 1],
            ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius)),
        );
      }
      canvas.restore();
    }

    // 3. UR Rhythmic Heartbeat Pulses (`dr-beat` at 0.45s, 1.2s, 1.8s, 2.25s)
    if (isUr && time < 4.0) {
      for (final (idx, beat) in [0.45, 1.20, 1.80, 2.25].indexed) {
        final elapsed = time - beat;
        if (elapsed >= 0 && elapsed < 0.9) {
          final p = (elapsed / 0.45).clamp(0.0, 1.0);
          if (p < 1) {
            canvas.drawRect(
              bounds,
              Paint()
                ..shader = RadialGradient(
                  center: const Alignment(0, -0.08),
                  radius: 0.72 + p * 0.16,
                  colors: [
                    const Color(0xffff6fd0).withValues(alpha: (1 - p) * .34),
                    const Color(0xff6fb0ff).withValues(alpha: (1 - p) * .20),
                    Colors.transparent,
                  ],
                ).createShader(bounds),
            );
          }
          _rings(
            canvas,
            center,
            radius * (.38 + idx * .10),
            elapsed,
            1,
            1.0,
            overrideColor: drawHoloColors[idx % 6],
            span: 0.9,
          );
        }
      }
    }

    // 4. Upward-Sweeping Aurora Wave Curtains (`fx.band` in draw-fx.js!)
    if (isSsr && clock.value < 1) {
      _drawWaveBand(
        canvas,
        size,
        time: time,
        start: 0.0,
        duration: 2.7,
        thickFactor: 1.15,
        amp: 24,
        alpha: 0.76,
        phase: 0.4,
        colors: _ssrGoldWave,
      );
      _drawWaveBand(
        canvas,
        size,
        time: time,
        start: 0.25,
        duration: 2.9,
        thickFactor: 0.55,
        amp: 16,
        alpha: 0.42,
        phase: 2.1,
        colors: _ssrGoldWave.reversed.toList(),
      );
    } else if (isUr && clock.value < 1) {
      _drawWaveBand(
        canvas,
        size,
        time: time,
        start: 2.0,
        duration: 3.0,
        thickFactor: 1.25,
        amp: 26,
        alpha: 0.82,
        phase: 0.7,
        colors: drawHoloColors,
      );
      _drawWaveBand(
        canvas,
        size,
        time: time,
        start: 2.3,
        duration: 3.2,
        thickFactor: 0.65,
        amp: 18,
        alpha: 0.48,
        phase: 2.5,
        colors: drawHoloColors.reversed.toList(),
      );
    } else if (isSr && clock.value < 1) {
      _drawWaveBand(
        canvas,
        size,
        time: time,
        start: 0.0,
        duration: 1.9,
        thickFactor: 0.45,
        amp: 14,
        alpha: 0.45,
        phase: 1.1,
        colors: _srVioletWave,
      );
    }

    // 5. Rising Luminous Bubbles & 4-Point Stars (`fx.bubble` in draw-fx.js)
    final paint = Paint();
    final bubbleCount = high ? 46 : (isSr ? 28 : 16);
    for (var i = 0; i < bubbleCount; i++) {
      final seed = (i * 0.61803398875) % 1.0;
      final speed = 110.0 + (i % 7) * 28.0;
      final startDelay = (i % 11) * 0.16 + (isUr ? 1.6 : 0.0);
      final age = time - startDelay;
      final life = 2.2 + (i % 5) * 0.28;
      if (age > 0 && age < life && clock.value < 1) {
        final q = age / life;
        final x =
            size.width * (0.08 + seed * 0.84) +
            math.sin(age * (1.2 + (i % 4) * 0.3) * math.pi + i) * 11;
        final y = size.height + 12 - speed * age;
        final pop = q > 0.85 ? (q - 0.85) / 0.15 : 0.0;
        final alpha = (q < 0.14 ? q / 0.14 : 1.0) * (1.0 - pop) * 0.85;
        final r = (2.2 + (i % 5) * 1.3) * (1 + pop * 0.4);
        final c = isUr
            ? drawHoloColors[i % 6]
            : isSsr
            ? _ssrGoldWave[i % _ssrGoldWave.length]
            : color;
        paint.color = c.withValues(alpha: alpha.clamp(0.0, 1.0));
        if (i % 3 == 0) {
          _star(canvas, Offset(x, y), r * 1.7, paint);
        } else {
          canvas.drawCircle(Offset(x, y), r, paint);
        }
      }
    }

    // Ambient starfield (freezes cleanly when clock == 1 or reduced motion)
    for (var i = 0; i < 42; i++) {
      final x = ((i * .61803398875) % 1) * size.width;
      final y = ((i * .381966 + (1 - clock.value) * .14) % 1) * size.height;
      final alpha = .14 + .24 * (math.sin(i * 1.7 + time * 1.4) * .5 + .5);
      final c = isUr ? drawHoloColors[i % 6] : color;
      paint.color = c.withValues(alpha: alpha);
      if (i % 6 == 0) {
        _star(canvas, Offset(x, y), 2.8, paint);
      } else {
        canvas.drawCircle(Offset(x, y), i % 4 == 0 ? 1.4 : .8, paint);
      }
    }
    if (clock.value >= 1) return;

    // 6. Pre-reveal Starlight Convergence Spiral (`SSR` / `UR`)
    if (time < ceremony.revealAt && high) {
      final charge = drawInterval(time, 0, ceremony.revealAt);
      for (var i = 0; i < 38; i++) {
        final angle = i * 2.39996 + time * .85;
        final distance = radius * (1 - charge * .82) * (.32 + (i % 7) / 10);
        final p = center + Offset(math.cos(angle), math.sin(angle)) * distance;
        paint.color = (isUr ? drawHoloColors[i % 6] : const Color(0xffffe59a))
            .withValues(alpha: .82);
        _star(canvas, p, i % 3 == 0 ? 5.2 : 2.6, paint);
      }
    }

    // 7. Landed Shockwave Rings + Starlight Burst (`at(landedAt)`)
    final burst = time - ceremony.landedAt;
    if (burst >= 0) {
      final length = high ? 3.2 : 1.6;
      final progress = drawInterval(burst, 0, length);
      final strength = 1 - progress;
      for (var i = 0; i < (high ? 72 : 26); i++) {
        final angle = i * 2.39996;
        final speed = .28 + (i % 9) * .048;
        final distance =
            38 + radius * speed * Curves.easeOutCubic.transform(progress);
        final p =
            center +
            Offset(
              math.cos(angle) * distance,
              math.sin(angle) * distance +
                  burst * burst * (i % 3 == 0 ? 10 : -6),
            );
        paint.color = (isUr ? drawHoloColors[i % 6] : color).withValues(
          alpha: (strength * .9).clamp(0.0, 1.0),
        );
        _star(canvas, p, (2.2 + i % 4) * strength, paint);
      }
      _rings(canvas, center, radius, burst, high ? 6 : 3, finish);
    }
  }

  void _drawWaveBand(
    Canvas canvas,
    Size size, {
    required double time,
    required double start,
    required double duration,
    required double thickFactor,
    required double amp,
    required double alpha,
    required double phase,
    required List<Color> colors,
  }) {
    final age = time - start;
    if (age <= 0 || age >= duration) return;
    final u = _easeInOutCubic(age / duration);
    final th = thickFactor * size.height;
    final lead = size.height + amp * 2 - u * (size.height + th + amp * 4);

    double leadY(double x) =>
        lead +
        amp * math.sin(x * 0.012 + time * 2.2 + phase) +
        amp * 0.45 * math.sin(x * 0.031 - time * 3.1 + phase * 2);
    double trailY(double x) =>
        lead +
        th +
        amp * math.sin(x * 0.014 - time * 2.0 + phase + 1.3) +
        amp * 0.40 * math.sin(x * 0.027 + time * 2.6);

    final path = Path()..moveTo(0, leadY(0));
    for (double x = 12; x <= size.width + 12; x += 12) {
      path.lineTo(x, leadY(x));
    }
    for (double x = ((size.width + 12) / 12).ceil() * 12.0; x >= 0; x -= 12) {
      path.lineTo(x, trailY(x));
    }
    path.close();

    final stops = <double>[
      0.0,
      for (var i = 0; i < colors.length; i++)
        0.18 + 0.64 * i / math.max(1, colors.length - 1),
      1.0,
    ];
    final shaderColors = <Color>[
      colors.first.withValues(alpha: 0),
      for (final c in colors) c.withValues(alpha: alpha),
      colors.last.withValues(alpha: 0),
    ];
    final rect = Rect.fromLTWH(0, lead - amp * 2, size.width, th + amp * 4);
    if (rect.isEmpty) return;
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: shaderColors,
          stops: stops,
        ).createShader(rect),
    );
  }

  void _rings(
    Canvas canvas,
    Offset center,
    double radius,
    double elapsed,
    int count,
    double strength, {
    Color? overrideColor,
    double span = 1.8,
  }) {
    for (var i = 0; i < count; i++) {
      final progress = drawInterval(elapsed, i * .24, span);
      if (progress <= 0 || progress >= 1) continue;
      final c =
          overrideColor ??
          (ceremony == DrawCeremony.ultra
              ? drawHoloColors[i % 6]
              : ceremony.color);
      final eased = 1 - math.pow(1 - progress, 4).toDouble();
      canvas.drawCircle(
        center,
        radius * eased,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = c.withValues(
            alpha: (math.pow(1 - progress, 1.4) * .62 * strength)
                .toDouble()
                .clamp(0.0, 1.0),
          ),
      );
    }
  }

  void _star(Canvas canvas, Offset p, double size, Paint paint) {
    if (size <= 0.1) return;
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

/// UR Foil Veil + Top-to-Bottom Dissolve Wipe (`dr-foil-skin` + `dissolve`
/// from `4.0s -> 6.4s` in `draw.js`, plus persistent subtle holo sheen after).
class DrawHologramPainter extends CustomPainter {
  const DrawHologramPainter(this.time);

  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(14));

    // Phase A (4.0s .. 6.4s): Full glittering rainbow foil skin that wipes/shatters
    // downward from 5.1s .. 6.4s (`--dr-wipe: 0% -> 100%`)!
    if (time >= 4.0 && time < 6.4) {
      final wipe = drawInterval(time, 5.1, 1.3);
      final cutY = size.height * wipe;
      canvas.save();
      canvas.clipRRect(rrect);
      if (wipe > 0) {
        canvas.clipRect(
          Rect.fromLTRB(0, cutY, size.width, size.height),
        );
      }

      // Animated rainbow prism foil skin
      final flow = (time * 0.65) % 1.0;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment(-1.2 + flow * 2.4, -1.0),
            end: Alignment(0.8 + flow * 2.4, 1.0),
            colors: drawHoloColors,
            tileMode: TileMode.mirror,
          ).createShader(rect),
      );

      //Diagonal specular sheen bar across the foil skin
      final sheenX = ((time * 0.9) % 1.0) * 2.4 - 1.2;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment(sheenX - 0.35, -0.3),
            end: Alignment(sheenX + 0.35, 0.3),
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: .72),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );

      // Glitter sparkles on the foil skin
      final dotPaint = Paint();
      for (var i = 0; i < 28; i++) {
        final gx = ((i * 0.618034) % 1.0) * size.width;
        final gy = ((i * 0.381966) % 1.0) * size.height;
        if (gy < cutY) continue;
        final blink = (math.sin(time * 9 + i * 2.1) * 0.5 + 0.5);
        dotPaint.color = Colors.white.withValues(alpha: 0.35 + blink * 0.55);
        canvas.drawCircle(Offset(gx, gy), 1.3 + (i % 2) * 0.8, dotPaint);
      }
      canvas.restore();

      // Blazing rainbow spark seam right along `cutY` while wiping!
      if (wipe > 0 && wipe < 1) {
        canvas.save();
        final seamRect = Rect.fromLTWH(0, cutY - 8, size.width, 16);
        canvas.drawRect(
          seamRect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: .95),
                const Color(0xffff6fd0).withValues(alpha: .75),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(seamRect),
        );
        for (var s = 0; s < 14; s++) {
          final sx = ((s * 0.75487 + time * 1.7) % 1.0) * size.width;
          final sy = cutY - ((time * 28 + s * 7) % 18);
          canvas.drawCircle(
            Offset(sx, sy),
            2.1,
            Paint()..color = drawHoloColors[s % 6],
          );
        }
        canvas.restore();
      }
      return;
    }

    // Phase B (after 6.4s): Subtle translucent holographic surface sheen
    canvas.save();
    canvas.clipRRect(rrect);
    final sweep = math.sin(time * 1.2) * 0.8;
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = LinearGradient(
          begin: Alignment(sweep - 0.6, -0.8),
          end: Alignment(sweep + 0.6, 0.8),
          colors: [
            Colors.transparent,
            const Color(0xffff7ab8).withValues(alpha: .16),
            const Color(0xffffd36e).withValues(alpha: .18),
            const Color(0xff7ff0c4).withValues(alpha: .18),
            const Color(0xff7ab8ff).withValues(alpha: .16),
            Colors.transparent,
          ],
          stops: const [0.15, 0.34, 0.44, 0.54, 0.64, 0.85],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(DrawHologramPainter oldDelegate) =>
      oldDelegate.time != time;
}
