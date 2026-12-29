import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../profile/auth_sheet.dart';
import 'draw_data.dart';
import 'draw_dialog.dart';

class DrawRemote extends StatelessWidget {
  const DrawRemote({
    super.key,
    required this.value,
    required this.retry,
    required this.builder,
  });

  final AsyncValue<DrawJson> value;
  final VoidCallback retry;
  final Widget Function(DrawJson) builder;

  @override
  Widget build(BuildContext context) => value.when(
    data: builder,
    loading: () => const Center(child: CircularProgressIndicator.adaptive()),
    error: (error, _) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(drawError(error), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            if (error is JinhuanApiException && error.isUnauthorized)
              FilledButton(
                onPressed: () => showJinhuanAuthSheet(context),
                child: const Text('重新登录'),
              )
            else
              FilledButton(onPressed: retry, child: const Text('重试')),
          ],
        ),
      ),
    ),
  );
}

const _rarityChipGradients = {
  'N': [Color(0xffd9d1c1), Color(0xfff3ede1), Color(0xffd9d1c1)],
  'R': [Color(0xff1d4590), Color(0xff4a86e6), Color(0xff1d4590)],
  'SR': [Color(0xff4f2796), Color(0xff9c6cf0), Color(0xff4f2796)],
  'SSR': [Color(0xffa86c0d), Color(0xfff6d470), Color(0xffa86c0d)],
  'UR': [
    Color(0xffff3d7f),
    Color(0xffff9f0a),
    Color(0xfff5c400),
    Color(0xff18c98f),
    Color(0xff2f9bff),
    Color(0xffa855f7),
  ],
};

const _rarityChipInks = {
  'N': Color(0xff5a5248),
  'R': Color(0xffeef6ff),
  'SR': Color(0xfff8efff),
  'SSR': Color(0xff3a2500),
  'UR': Color(0xffffffff),
};

const _rarityScoreColors = {
  'N': Color(0xff5b5048),
  'R': Color(0xff2459b8),
  'SR': Color(0xff6a3cc9),
  'SSR': Color(0xffa66b06),
  'UR': Color(0xffd6338a),
};

const _slabGradients = {
  'N': [Color(0xffe4dccb), Color(0xffcfc5b0)],
  'R': [Color(0xff4b82dc), Color(0xff2a56a8)],
  'SR': [Color(0xff8d62e0), Color(0xff5631a6)],
  'SSR': [
    Color(0xffa8720e),
    Color(0xfff3cf68),
    Color(0xfffff3c2),
    Color(0xffd99f2a),
    Color(0xffa8720e),
  ],
  'UR': [
    Color(0xffff5fa2),
    Color(0xffffb74d),
    Color(0xffffe76a),
    Color(0xff5fe3b0),
    Color(0xff56a8ff),
    Color(0xffb07bff),
  ],
};

Color drawFoilColor(List<String> palette, int index, Color fallback) {
  if (index >= palette.length) return fallback;
  final text = palette[index];
  if (!RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(text)) return fallback;
  return Color(0xff000000 | int.parse(text.substring(1), radix: 16));
}

List<Color> _packOrbPalette(DrawPack pack) {
  final tier = pack.json.text('tier');
  if (tier == 'gold') {
    return const [
      Color(0xff6e450a),
      Color(0xffd99e26),
      Color(0xffffe999),
      Color(0xffffffff),
    ];
  }
  if (tier == 'legend') {
    return const [
      Color(0xff381254),
      Color(0xffd6459e),
      Color(0xff5fffe0),
      Color(0xffffe680),
    ];
  }
  return switch (pack.json.text('theme')) {
    'jinhuan' => const [
      Color(0xff0d5c45),
      Color(0xff2ab88a),
      Color(0xfff2cf78),
      Color(0xfffff8de),
    ],
    'china' => const [
      Color(0xff6e1318),
      Color(0xffc73a32),
      Color(0xfff7cf6e),
      Color(0xffffecc2),
    ],
    'world' => const [
      Color(0xff163b70),
      Color(0xff3d7cc9),
      Color(0xffebd28a),
      Color(0xffffffff),
    ],
    'tech' => const [
      Color(0xff0a2e3d),
      Color(0xff198ea1),
      Color(0xff66ffe0),
      Color(0xffd4fff8),
    ],
    'anime' => const [
      Color(0xff4f1b61),
      Color(0xffc74ba0),
      Color(0xffffc2ec),
      Color(0xfffff0fa),
    ],
    'game' => const [
      Color(0xff232069),
      Color(0xff5e65e0),
      Color(0xff9ee6ff),
      Color(0xffffffff),
    ],
    'myth' => const [
      Color(0xff592b0c),
      Color(0xffc77220),
      Color(0xffffe078),
      Color(0xfffff8d6),
    ],
    _ => const [
      Color(0xff1853b8),
      Color(0xff48a8ff),
      Color(0xff5fd98c),
      Color(0xfffff3c4),
    ],
  };
}

/// Kept for compatibility with any callers using [DrawFoil].
class DrawFoil extends StatelessWidget {
  const DrawFoil({
    super.key,
    required this.palette,
    required this.highlight,
    required this.child,
    this.imageUrl,
    this.radius = 16,
  });

  final List<String> palette;
  final Color highlight;
  final Widget child;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final rim = BorderRadius.circular(radius);
    final top = drawFoilColor(palette, 0, const Color(0xff263b47));
    final bottom = drawFoilColor(palette, 1, const Color(0xff151a2a));
    return ClipRRect(
      borderRadius: rim,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [top, bottom],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Interactive 3D Pillow Foil Pack Pouch ported directly from `draw-pack3d.js`:
/// - Cylindrical pillow shading + theme radial orb + planetary ring + 5 rarity badges
/// - Gentle floating hover + breathing desk shadow (`dr-float` + `dr-pack-shadow`)
/// - Swipe-right tear seam (`dr-hint` comet + blazing inner tear glow) OR tap to open!
class DrawPackCover extends StatefulWidget {
  const DrawPackCover({super.key, required this.pack, this.onTap});

  final DrawPack pack;
  final VoidCallback? onTap;

  @override
  State<DrawPackCover> createState() => _DrawPackCoverState();
}

class _DrawPackCoverState extends State<DrawPackCover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4800),
  );
  double _tear = 0.0;
  bool _draggingTear = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final loop =
        !drawReduceMotion(context) &&
        WidgetsBinding.instance is WidgetsFlutterBinding;
    if (!loop) {
      _ambient.stop();
      _ambient.value = 0.25;
    } else if (!_ambient.isAnimating) {
      _ambient.repeat();
    }
  }

  @override
  void dispose() {
    _ambient.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) {
    if (widget.onTap == null) return;
    setState(() => _draggingTear = true);
  }

  void _onDragUpdate(DragUpdateDetails details, double width) {
    if (widget.onTap == null || width <= 0) return;
    final next = (_tear + details.delta.dx / (width * 0.78)).clamp(0.0, 1.0);
    if ((next >= 0.72 && _tear < 0.72) || (next >= 0.35 && _tear < 0.35)) {
      HapticFeedback.selectionClick();
    }
    setState(() => _tear = next);
  }

  void _onDragEnd(DragEndDetails _) {
    if (widget.onTap == null) return;
    final completed = _tear >= 0.62;
    setState(() {
      _draggingTear = false;
      _tear = 0;
    });
    if (completed) {
      HapticFeedback.mediumImpact();
      widget.onTap?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pack = widget.pack;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 300.0;
        final pouchH = (maxH - 22).clamp(180.0, 310.0);
        final pouchW = pouchH * (104 / 150);

        return AnimatedBuilder(
          animation: _ambient,
          builder: (context, _) {
            final wave = math.sin(_ambient.value * math.pi * 2);
            final floatY = _draggingTear ? 0.0 : wave * 6.0;
            final shadowScale = 0.92 - wave * 0.08;
            final hintProgress = (_ambient.value * 2) % 1.0;

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.translate(
                  offset: Offset(0, floatY),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onTap,
                    onHorizontalDragStart: _onDragStart,
                    onHorizontalDragUpdate: (d) => _onDragUpdate(d, pouchW),
                    onHorizontalDragEnd: _onDragEnd,
                    onHorizontalDragCancel: () => setState(() {
                      _draggingTear = false;
                      _tear = 0;
                    }),
                    child: SizedBox(
                      width: pouchW,
                      height: pouchH,
                      child: CustomPaint(
                        painter: _WebPackPouchPainter(
                          pack: pack,
                          tearProgress: _tear,
                          hintProgress: widget.onTap != null && !_draggingTear
                              ? hintProgress
                              : -1,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Transform.scale(
                  scaleX: shadowScale,
                  child: Container(
                    width: pouchW * 0.62,
                    height: 12,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: RadialGradient(
                        colors: [
                          (context.jinhuan.isDark
                                  ? Colors.black
                                  : const Color(0xff3a2a1a))
                              .withValues(
                                alpha:
                                    ((context.jinhuan.isDark ? 0.52 : 0.26) -
                                            wave * 0.06)
                                        .clamp(0.12, 0.60),
                              ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Mini 3D pack thumbnail for the recessed stoneware tray shelf (`.dr-tray-art`).
class DrawMiniPackArt extends StatelessWidget {
  const DrawMiniPackArt({super.key, required this.pack});

  final DrawPack pack;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(48, 66),
      painter: _WebPackPouchPainter(
        pack: pack,
        tearProgress: 0,
        hintProgress: -1,
        mini: true,
      ),
    );
  }
}

class _WebPackPouchPainter extends CustomPainter {
  const _WebPackPouchPainter({
    required this.pack,
    required this.tearProgress,
    required this.hintProgress,
    this.mini = false,
  });

  final DrawPack pack;
  final double tearProgress;
  final double hintProgress;
  final bool mini;

  static int _seed(String s) {
    var h = 2166136261;
    for (final u in s.codeUnits) {
      h = ((h ^ u) * 16777619) & 0x7fffffff;
    }
    return h;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cTop = drawFoilColor(pack.colors, 0, const Color(0xff263973));
    final cBot = drawFoilColor(pack.colors, 1, const Color(0xff161b3e));
    final cFoil = drawFoilColor(pack.colors, 2, const Color(0xff6cb4ff));
    final orbPal = _packOrbPalette(pack);

    // Zig-zag serrated foil top & bottom silhouette (`zz = 0.011 * tri(uv.x * 26)`)
    final pouchPath = Path();
    final teeth = mini ? 10 : 18;
    final toothH = mini ? 2.2 : 3.8;
    pouchPath.moveTo(0, toothH);
    for (var i = 0; i < teeth; i++) {
      final xMid = w * (i + 0.5) / teeth;
      final xEnd = w * (i + 1) / teeth;
      pouchPath.lineTo(xMid, 0);
      pouchPath.lineTo(xEnd, toothH);
    }
    pouchPath.lineTo(w, h - toothH);
    for (var i = teeth; i > 0; i--) {
      final xMid = w * (i - 0.5) / teeth;
      final xEnd = w * (i - 1) / teeth;
      pouchPath.lineTo(xMid, h);
      pouchPath.lineTo(xEnd, h - toothH);
    }
    pouchPath.close();

    // Soft drop shadow
    canvas.drawShadow(pouchPath, const Color(0x66221620), mini ? 4 : 12, true);

    canvas.save();
    canvas.clipPath(pouchPath);
    final rect = Offset.zero & size;

    // 1. Radial foil base (`renderPackArtwork` lines 119-121)
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.08),
          radius: 0.85,
          colors: [cTop, cBot, const Color(0xff090914)],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(rect),
    );

    // 2. 3D Cylindrical Pillow Shading (`renderPackArtwork` lines 123-132)
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.black.withValues(alpha: .40),
            Colors.white.withValues(alpha: .26),
            Colors.white.withValues(alpha: .05),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: .16),
            Colors.white.withValues(alpha: .18),
            Colors.black.withValues(alpha: .44),
          ],
          stops: const [0.0, 0.06, 0.15, 0.32, 0.68, 0.86, 0.94, 1.0],
        ).createShader(rect),
    );

    // 3. Deterministic starlight flecks
    final rng = math.Random(_seed(pack.id));
    final fleckPaint = Paint();
    final fleckCount = mini ? 10 : 34;
    for (var i = 0; i < fleckCount; i++) {
      final sx = rng.nextDouble() * w;
      final sy = h * (0.14 + rng.nextDouble() * 0.72);
      final sr = (mini ? 0.5 : 0.7) + rng.nextDouble() * (mini ? 0.7 : 1.3);
      fleckPaint.color = (rng.nextDouble() > 0.65 ? cFoil : Colors.white)
          .withValues(alpha: 0.22 + rng.nextDouble() * 0.5);
      canvas.drawCircle(Offset(sx, sy), sr, fleckPaint);
    }

    // 4. Top & bottom embossed metallic crimp seals
    void drawCrimp(double y0, double ch, {required bool isTop}) {
      final cRect = Rect.fromLTWH(0, y0, w, ch);
      canvas.drawRect(
        cRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: .22),
              Colors.black.withValues(alpha: .18),
              Colors.white.withValues(alpha: .14),
            ],
          ).createShader(cRect),
      );
      final step = mini ? 3.5 : 5.5;
      for (double x = 2; x < w; x += step) {
        canvas.drawRect(
          Rect.fromLTWH(x, y0 + 1, 1.4, ch - 2),
          Paint()..color = Colors.white.withValues(alpha: .16),
        );
        canvas.drawRect(
          Rect.fromLTWH(x + 1.4, y0 + 1, 1.4, ch - 2),
          Paint()..color = Colors.black.withValues(alpha: .24),
        );
      }
      final seamY = isTop ? y0 + ch - 1.2 : y0;
      canvas.drawLine(
        Offset(0, seamY),
        Offset(w, seamY),
        Paint()
          ..color = Colors.white.withValues(alpha: .32)
          ..strokeWidth = 1.1,
      );
    }

    drawCrimp(0, h * 0.11, isTop: true);
    drawCrimp(h * 0.915, h * 0.085, isTop: false);

    // 5. Center 3D Glowing Theme Orb + Planetary Ring (`renderPackArtwork` lines 172-214)
    final cx = w * 0.5;
    final cy = h * 0.455;
    final orbR = w * 0.225;

    // Outer orb aura
    final auraRect = Rect.fromCircle(center: Offset(cx, cy), radius: orbR * 1.55);
    canvas.drawRect(
      auraRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            cFoil.withValues(alpha: .55),
            cFoil.withValues(alpha: .16),
            Colors.transparent,
          ],
          stops: const [0.25, 0.62, 1.0],
        ).createShader(auraRect),
    );

    // Sphere body
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: orbR)));
    final sphereRect = Rect.fromCircle(center: Offset(cx, cy), radius: orbR);
    canvas.drawRect(
      sphereRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.35),
          radius: 1.12,
          colors: [orbPal[1], orbPal[0], const Color(0xff070812)],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(sphereRect),
    );
    // Specular highlight on sphere
    canvas.drawCircle(
      Offset(cx - orbR * 0.34, cy - orbR * 0.34),
      orbR * 0.42,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: .88),
            Colors.white.withValues(alpha: .18),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(cx - orbR * 0.34, cy - orbR * 0.34),
            radius: orbR * 0.42,
          ),
        ),
    );
    // Inner glowing rim
    canvas.drawCircle(
      Offset(cx, cy),
      orbR - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = mini ? 1.2 : 2.2
        ..color = orbPal[2].withValues(alpha: .72),
    );
    canvas.restore();

    // Tilted planetary ring around orb
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-0.28);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: orbR * 2.52,
        height: orbR * 0.68,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = mini ? 1.0 : 1.6
        ..color = Colors.white.withValues(alpha: .38),
    );
    canvas.restore();

    if (!mini) {
      // 6. Top-right white card-count badge (`${pack.count}张`)
      final qtyBadge = RRect.fromRectAndRadius(
        Rect.fromLTWH(w - 50, h * 0.142, 38, 19),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        qtyBadge,
        Paint()..color = Colors.white.withValues(alpha: .94),
      );
      _paintText(
        canvas,
        '${pack.count}张',
        Offset(w - 31, h * 0.142 + 9.5),
        const TextStyle(
          color: Color(0xff1b1929),
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      );

      // 7. Frosted dark pack nameplate (`pack.name`)
      final plateRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * 0.725),
          width: w * 0.80,
          height: 30,
        ),
        const Radius.circular(8),
      );
      canvas.drawRRect(
        plateRect,
        Paint()..color = const Color(0x780c0c1c),
      );
      canvas.drawRRect(
        plateRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: .24),
      );
      _paintText(
        canvas,
        pack.name,
        Offset(cx, h * 0.725),
        const TextStyle(
          color: Colors.white,
          fontSize: 14.5,
          fontWeight: FontWeight.w900,
          shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
        ),
        maxWidth: w * 0.74,
      );

      // 8. Bottom 5 mini rarity chips (`N | R | SR | SSR | UR`)
      const rarities = [
        ('N', Color(0xff7d8b99)),
        ('R', Color(0xff3584e4)),
        ('SR', Color(0xff8f46db)),
        ('SSR', Color(0xffde4b8d)),
        ('UR', Color(0xffe59d18)),
      ];
      const chipW = 24.0;
      const chipGap = 4.5;
      final totalW = rarities.length * chipW + (rarities.length - 1) * chipGap;
      var bx = (w - totalW) / 2;
      final by = h * 0.818;
      for (final (label, bg) in rarities) {
        final cRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, chipW, 14.5),
          const Radius.circular(4),
        );
        if (label == 'UR') {
          canvas.drawRRect(
            cRect,
            Paint()
              ..shader = const LinearGradient(
                colors: [
                  Color(0xfff2b830),
                  Color(0xffe54c9b),
                  Color(0xff44a8e5),
                ],
              ).createShader(cRect.outerRect),
          );
        } else {
          canvas.drawRRect(cRect, Paint()..color = bg.withValues(alpha: .94));
        }
        _paintText(
          canvas,
          label,
          Offset(bx + chipW / 2, by + 7.2),
          const TextStyle(
            color: Colors.white,
            fontSize: 8.2,
            fontWeight: FontWeight.w900,
          ),
        );
        bx += chipW + chipGap;
      }

      // 9. Tear-line comet hint (`dr-hint`) or active blazing tear mouth (`dr-mouth`)
      final tearY = h * 0.118;
      if (tearProgress > 0.01) {
        final tearX = w * tearProgress;
        final mouthRect = Rect.fromLTWH(0, tearY - 16, tearX + 18, 32);
        canvas.drawOval(
          mouthRect,
          Paint()
            ..shader = RadialGradient(
              colors: [
                Colors.white,
                orbPal[2].withValues(alpha: .85),
                Colors.transparent,
              ],
            ).createShader(mouthRect),
        );
        canvas.drawLine(
          Offset(0, tearY),
          Offset(tearX, tearY),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 2.4,
        );
      } else if (hintProgress >= 0) {
        final hx = w * (0.08 + 0.84 * Curves.easeInOutCubic.transform(hintProgress));
        final tailW = 42.0 * math.sin(hintProgress * math.pi);
        if (tailW > 1) {
          final tailRect = Rect.fromLTWH(hx - tailW, tearY - 1, tailW, 2);
          canvas.drawRect(
            tailRect,
            Paint()
              ..shader = const LinearGradient(
                colors: [Colors.transparent, Color(0xffe5b869)],
              ).createShader(tailRect),
          );
        }
        canvas.drawCircle(
          Offset(hx, tearY),
          4.5,
          Paint()..color = const Color(0x88e5b869),
        );
        canvas.drawCircle(
          Offset(hx, tearY),
          2.8,
          Paint()..color = Colors.white,
        );
      }
    }

    canvas.restore();
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset center,
    TextStyle style, {
    double? maxWidth,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_WebPackPouchPainter old) =>
      old.pack.id != pack.id ||
      old.tearProgress != tearProgress ||
      old.hintProgress != hintProgress ||
      old.mini != mini;
}

/// Authentic `100bcards` / `52dmeme.com/draw` Printed Collector Cardstock (`DrawCardFace`):
/// - Rarity slab frame (`N` stone, `R` cobalt, `SR` violet, `SSR` gold + stars, `UR` rainbow prism)
/// - Framed dark `.dr-portrait` window with theme backdrop + circular gold-rimmed avatar + serial
/// - Cream archival paper `.dr-record` sheet with flowing rarity pill, bold ink name, dotted score,
///   3-column `.dr-life` strip, score bar, 6-axis hexagon `.dr-radar`, and `.dr-ability-tag` chips!
class DrawCardFace extends ConsumerWidget {
  const DrawCardFace({super.key, required this.card, this.compact = false});

  final DrawCard card;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(jinhuanApiClientProvider);
    final json = card.json;
    final rarity = card.rarity.trim().toUpperCase();
    final theme = json.text('bg_theme').isNotEmpty
        ? json.text('bg_theme')
        : json.text('theme');
    final background =
        resolveJinhuanMediaUrl(
          json.text('custom_bg'),
          baseUrl: api.serverOrigin,
        ) ??
        (const {
              'jinhuan',
              'china',
              'world',
              'tech',
              'anime',
              'game',
              'myth',
            }.contains(theme)
            ? resolveJinhuanMediaUrl(
                '/draw-bg/$theme.webp',
                baseUrl: api.serverOrigin,
              )
            : null);
    final avatar = resolveJinhuanMediaUrl(
      json.text('avatar'),
      baseUrl: api.serverOrigin,
    );
    final backgroundHeaders = kIsWeb || background == null
        ? null
        : jinhuanMediaHeadersFor(
            background,
            serverOrigin: api.serverOrigin,
            sessionCookie: api.sessionCookie,
          );
    final avatarHeaders = kIsWeb || avatar == null
        ? null
        : jinhuanMediaHeadersFor(
            avatar,
            serverOrigin: api.serverOrigin,
            sessionCookie: api.sessionCookie,
          );
    final slabColors = _slabGradients[rarity] ?? _slabGradients['N']!;
    final chipColors =
        _rarityChipGradients[rarity] ?? _rarityChipGradients['N']!;
    final chipInk = _rarityChipInks[rarity] ?? const Color(0xff3a2500);
    final scoreColor = _rarityScoreColors[rarity] ?? const Color(0xff221b25);

    if (compact) {
      return _buildCompactCard(
        context,
        rarity: rarity,
        slabColors: slabColors,
        chipColors: chipColors,
        chipInk: chipInk,
        scoreColor: scoreColor,
        background: background,
        backgroundHeaders: backgroundHeaders,
        avatar: avatar,
        avatarHeaders: avatarHeaders,
      );
    }

    final themeName = json.text('theme_name').isNotEmpty
        ? json.text('theme_name')
        : (theme.isNotEmpty ? theme : '尽欢典藏');
    final formLabel = json.text('form_label').isNotEmpty
        ? json.text('form_label')
        : (json.text('title').isNotEmpty ? json.text('title') : '典藏形态');
    final era = json.text('era');
    final serial = json.number('serial');
    final isNew = json['is_new'] == true;
    final stats = drawInts(json['stats']);
    final talents = json.rows('talents');
    final estRank = math.max(
      1,
      ((100 - card.score.clamp(1, 100) * 0.995) * 100000).round(),
    );

    final recordGradient = switch (rarity) {
      'SSR' => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xfffff8de), Color(0xfff7e6b6)],
      ),
      'UR' => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xffffe3ef),
          Color(0xfffff5d2),
          Color(0xffdcf8ea),
          Color(0xffdce8ff),
          Color(0xffeedfff),
        ],
      ),
      _ => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xfffbf6ea), Color(0xfff1e7d3)],
      ),
    };

    return AspectRatio(
      aspectRatio: 0.56,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: slabColors,
          ),
          border: Border.all(color: const Color(0xfff6f3ec), width: 1.6),
          boxShadow: const [
            BoxShadow(
              color: Color(0x552a1c10),
              blurRadius: 20,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12.5),
          child: Padding(
            padding: const EdgeInsets.all(8.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Upper Framed Portrait Window (`.dr-portrait`)
                Expanded(
                  flex: 42,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xff2a2740),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xff1c161f),
                        width: 1.8,
                      ),
                      boxShadow: const [
                        BoxShadow(color: Colors.white60, spreadRadius: 1),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6.5),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (background != null)
                            Image(
                              image: jinhuanCachedImage(
                                context,
                                background,
                                320,
                                headers: backgroundHeaders,
                              ),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          // Subtle vignette
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                radius: 0.95,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: .42),
                                ],
                              ),
                            ),
                          ),
                          // Centered circular gold-rimmed character avatar
                          Center(
                            child: FractionallySizedBox(
                              heightFactor: 0.66,
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xfff7eed6),
                                      width: 2.4,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black54,
                                        blurRadius: 12,
                                        offset: Offset(0, 4),
                                      ),
                                    ],
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xff2a7860),
                                        Color(0xff143d30),
                                      ],
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(2.4),
                                    child: ClipOval(
                                      child: avatar != null
                                          ? Image(
                                              image: jinhuanCachedImage(
                                                context,
                                                avatar,
                                                220,
                                                headers: avatarHeaders,
                                              ),
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => Center(
                                                child: Text(
                                                  card.name.characters
                                                          .firstOrNull ??
                                                      '欢',
                                                  style: const TextStyle(
                                                    color: Color(0xfffff7de),
                                                    fontSize: 24,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                            )
                                          : Center(
                                              child: Text(
                                                card.name.characters
                                                        .firstOrNull ??
                                                    '欢',
                                                style: const TextStyle(
                                                  color: Color(0xfffff7de),
                                                  fontSize: 24,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (isNew)
                            Positioned(
                              right: 7,
                              top: 7,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xffffe9a6),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'NEW',
                                  style: TextStyle(
                                    color: Color(0xff5e3a00),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ),
                          Positioned(
                            left: 8,
                            bottom: 6,
                            child: Text(
                              'NO. ${serial.toString().padLeft(9, '0')}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                                shadows: [
                                  Shadow(color: Colors.black87, blurRadius: 3),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 7),

                // 2. Lower Cream Archival Paper Record Sheet (`.dr-record`)
                Expanded(
                  flex: 58,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: recordGradient,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xff1c161f),
                        width: 1.6,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Name Row (`.dr-name-row`)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: chipColors),
                                  borderRadius: BorderRadius.circular(4.5),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black26,
                                      blurRadius: 2,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  rarity,
                                  style: TextStyle(
                                    color: chipInk,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    height: 1.05,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  card.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xff221b25),
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                    height: 1.15,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${card.score}',
                                style: JinhuanTheme.tabular(
                                  TextStyle(
                                    color: scoreColor,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    decoration: TextDecoration.underline,
                                    decorationStyle: TextDecorationStyle.dotted,
                                    decorationColor: const Color(0x66221b25),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            era.isNotEmpty ? '$formLabel · $era' : formLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xff6b5f68),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),

                          // 3-Column `.dr-life` Data Strip
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 4.5),
                            decoration: const BoxDecoration(
                              border: Border.symmetric(
                                horizontal: BorderSide(
                                  color: Color(0x28221b25),
                                  width: 0.8,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                _LifeCell(label: '主题', value: themeName),
                                Container(
                                  width: 0.8,
                                  height: 20,
                                  color: const Color(0x22221b25),
                                ),
                                _LifeCell(label: '形态', value: formLabel),
                                Container(
                                  width: 0.8,
                                  height: 20,
                                  color: const Color(0x22221b25),
                                ),
                                _LifeCell(label: '估算排名', value: '#$estRank'),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),

                          // Score bar (`.dr-life-line`)
                          SizedBox(
                            height: 6,
                            child: LayoutBuilder(
                              builder: (context, barBox) {
                                final pct = (card.score / 100).clamp(0.05, 1.0);
                                return Stack(
                                  alignment: Alignment.centerLeft,
                                  children: [
                                    Container(
                                      height: 3,
                                      decoration: BoxDecoration(
                                        color: const Color(0x22221b25),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    Container(
                                      width: barBox.maxWidth * pct,
                                      height: 3,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: rarity == 'UR'
                                              ? chipColors
                                              : [
                                                  const Color(0xff221b25),
                                                  scoreColor,
                                                ],
                                        ),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),

                          // 6-Axis Hexagon Radar (`.dr-radar`)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: CustomPaint(
                                painter: _CardRadarPainter(
                                  stats: stats.length >= 6
                                      ? stats
                                      : const [72, 76, 70, 78, 74, 75],
                                  accent: scoreColor,
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),

                          // Talent / Ability Pills (`.dr-ability-tag`)
                          if (talents.isNotEmpty)
                            Wrap(
                              spacing: 4,
                              runSpacing: 3,
                              children: [
                                for (final t in talents.take(3))
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors:
                                            _rarityChipGradients[t
                                                .text('rarity')
                                                .toUpperCase()] ??
                                            chipColors,
                                      ),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      '${t.text('rarity')} ${t.text('name')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color:
                                            _rarityChipInks[t
                                                .text('rarity')
                                                .toUpperCase()] ??
                                            chipInk,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactCard(
    BuildContext context, {
    required String rarity,
    required List<Color> slabColors,
    required List<Color> chipColors,
    required Color chipInk,
    required Color scoreColor,
    required String? background,
    required Map<String, String>? backgroundHeaders,
    required String? avatar,
    required Map<String, String>? avatarHeaders,
  }) {
    final title = card.json.text('title');
    return AspectRatio(
      aspectRatio: 0.72,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: slabColors,
          ),
          border: Border.all(color: const Color(0xfff6f3ec), width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x282a1c10),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 52,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: ColoredBox(
                    color: const Color(0xff2a2740),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (background != null)
                          Image(
                            image: jinhuanCachedImage(
                              context,
                              background,
                              140,
                              headers: backgroundHeaders,
                            ),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        Center(
                          child: FractionallySizedBox(
                            heightFactor: 0.68,
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: ClipOval(
                                child: avatar != null
                                    ? Image(
                                        image: jinhuanCachedImage(
                                          context,
                                          avatar,
                                          96,
                                          headers: avatarHeaders,
                                        ),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            const SizedBox.shrink(),
                                      )
                                    : ColoredBox(
                                        color: const Color(0xff1b4d3e),
                                        child: Center(
                                          child: Text(
                                            card.name.characters.firstOrNull ??
                                                '欢',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 4,
                          top: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4.5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: chipColors),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              rarity,
                              style: TextStyle(
                                color: chipInk,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                flex: 48,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xfffbf6ea),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              card.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xff221b25),
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            '${card.score} 分',
                            style: TextStyle(
                              color: scoreColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      if (title.isNotEmpty)
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xff7b7384),
                            fontSize: 9.5,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LifeCell extends StatelessWidget {
  const _LifeCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Color(0xff7b7384),
                fontSize: 8.2,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xff221b25),
                fontSize: 9.8,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardRadarPainter extends CustomPainter {
  const _CardRadarPainter({required this.stats, required this.accent});

  final List<int> stats;
  final Color accent;

  static const _dirs = [
    Offset(0, -1),
    Offset(0.866025, -0.5),
    Offset(0.866025, 0.5),
    Offset(0, 1),
    Offset(-0.866025, 0.5),
    Offset(-0.866025, -0.5),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 24) return;
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width * 0.34, size.height * 0.44);
    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0x22221b25);

    // 3 concentric hexagon rings + 3 axis lines
    for (final ring in [0.35, 0.68, 1.0]) {
      final p = Path();
      for (var i = 0; i < 6; i++) {
        final pt = center + _dirs[i] * (maxR * ring);
        if (i == 0) {
          p.moveTo(pt.dx, pt.dy);
        } else {
          p.lineTo(pt.dx, pt.dy);
        }
      }
      p.close();
      canvas.drawPath(p, gridPaint);
    }
    for (var i = 0; i < 3; i++) {
      canvas.drawLine(
        center + _dirs[i] * maxR,
        center + _dirs[i + 3] * maxR,
        gridPaint,
      );
    }

    // Stat polygon
    final shape = Path();
    for (var i = 0; i < 6; i++) {
      final v = (stats[i].clamp(10, 100)) / 100.0;
      final pt = center + _dirs[i] * (maxR * v);
      if (i == 0) {
        shape.moveTo(pt.dx, pt.dy);
      } else {
        shape.lineTo(pt.dx, pt.dy);
      }
    }
    shape.close();
    canvas.drawPath(shape, Paint()..color = accent.withValues(alpha: .20));
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = accent,
    );
    for (var i = 0; i < 6; i++) {
      final v = (stats[i].clamp(10, 100)) / 100.0;
      final pt = center + _dirs[i] * (maxR * v);
      canvas.drawCircle(pt, 2.0, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(_CardRadarPainter old) =>
      old.accent != accent || old.stats != stats;
}

void drawMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(message),
      ),
    );
}

/// Web `.dr-dialog` warm cream-gold confirmation sheet (`draw.css:528-545`).
Future<bool> confirmDrawSpend(
  BuildContext context,
  String title,
  String message, {
  String confirmLabel = '确认',
  String cancelLabel = '取消',
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x731a141f),
    builder: (sheetCtx) {
      final p = sheetCtx.jinhuan;
      final isDark = p.isDark;
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? [p.surface2, p.surface]
                          : const [Color(0xffffffff), Color(0xfff6f3ec)],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isDark ? p.line : const Color(0x1f221b25),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x55000000),
                        blurRadius: 40,
                        offset: Offset(0, 16),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isDark ? p.text : const Color(0xff221b25),
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              height: 1,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0x66a7772f),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        message,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.65,
                          color: isDark ? p.text2 : const Color(0xff4a4050),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(sheetCtx, false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: isDark
                                    ? p.text
                                    : const Color(0xff3a3140),
                                side: BorderSide(
                                  color: isDark
                                      ? p.line
                                      : const Color(0xffd8cdb8),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(22),
                                ),
                              ),
                              child: Text(
                                cancelLabel,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(22),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xffb98e4c),
                                    Color(0xfff6e6bd),
                                    Color(0xffdcbd84),
                                    Color(0xffb98e4c),
                                  ],
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0xff8a6428),
                                    offset: Offset(0, 2.5),
                                  ),
                                ],
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(22),
                                  onTap: () => Navigator.pop(sheetCtx, true),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Center(
                                      child: Text(
                                        confirmLabel,
                                        style: const TextStyle(
                                          color: Color(0xff2a1c05),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  return result ?? false;
}

/// Web `.dr-dialog` gift code sheet (`draw.css:653-662`).
Future<String?> promptDrawInputSheet(
  BuildContext context, {
  required String title,
  required String hintText,
  String submitLabel = '兑换',
  int maxLength = 64,
}) {
  var value = '';
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x731a141f),
    builder: (sheetCtx) {
      final p = sheetCtx.jinhuan;
      final isDark = p.isDark;
      final inset = MediaQuery.viewInsetsOf(sheetCtx).bottom;
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, inset + 12),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? [p.surface2, p.surface]
                          : const [Color(0xffffffff), Color(0xfff6f3ec)],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isDark ? p.line : const Color(0x1f221b25),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isDark ? p.text : const Color(0xff221b25),
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: Icon(
                              LucideIcons.x,
                              size: 18,
                              color: p.text2,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        autofocus: true,
                        maxLength: maxLength,
                        style: TextStyle(
                          color: isDark ? p.text : const Color(0xff221b25),
                          letterSpacing: 1.2,
                        ),
                        decoration: InputDecoration(
                          hintText: hintText,
                          counterText: '',
                          filled: true,
                          fillColor: isDark ? p.bg : Colors.white,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: isDark ? p.line : const Color(0xffd8cdb8),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: isDark ? p.gold : const Color(0xffa7772f),
                              width: 1.5,
                            ),
                          ),
                        ),
                        onChanged: (v) => value = v.trim(),
                        onSubmitted: (_) => Navigator.pop(sheetCtx, value),
                      ),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: () => Navigator.pop(sheetCtx, value),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xffa7772f),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                        child: Text(
                          submitLabel,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class DrawHeading extends StatelessWidget {
  const DrawHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          color: p.isDark ? p.text : const Color(0xff221b25),
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class DrawCountdown extends StatefulWidget {
  const DrawCountdown({
    super.key,
    required this.seconds,
    required this.label,
    required this.onEnd,
  });

  final int seconds;
  final String label;
  final VoidCallback onEnd;

  @override
  State<DrawCountdown> createState() => _DrawCountdownState();
}

class _DrawCountdownState extends State<DrawCountdown> {
  Timer? _timer;
  late int _remaining;

  @override
  void initState() {
    super.initState();
    _remaining = widget.seconds;
    if (_remaining <= 0) return;
    final deadline = DateTime.now().add(Duration(seconds: _remaining));
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final milliseconds = deadline.difference(DateTime.now()).inMilliseconds;
      setState(() => _remaining = (milliseconds / 1000).ceil());
      if (_remaining <= 0) {
        timer.cancel();
        widget.onEnd();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_remaining <= 0) return const SizedBox.shrink();
    final hours = _remaining ~/ 3600;
    final minutes = (_remaining % 3600) ~/ 60;
    final seconds = (_remaining % 60).toString().padLeft(2, '0');
    final p = context.jinhuan;
    return Text(
      '${widget.label} ${hours > 0 ? '$hours:' : ''}${minutes.toString().padLeft(2, '0')}:$seconds',
      style: TextStyle(
        fontSize: 11,
        color: p.isDark ? p.text2 : const Color(0xff7b7384),
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
