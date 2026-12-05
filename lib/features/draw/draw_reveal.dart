import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'draw_cards.dart';
import 'draw_data.dart';
import 'draw_dialog.dart';
import 'draw_effects.dart';
import 'draw_widgets.dart';

class DrawRevealDialog extends StatefulWidget {
  const DrawRevealDialog({super.key, required this.cards, required this.title})
    : assert(cards.length > 0);

  final List<DrawCard> cards;
  final String title;

  static Future<void> open(
    BuildContext context, {
    required List<DrawCard> cards,
    required String title,
  }) => showDrawDialog<void>(
    context,
    label: '开包结果',
    backgroundColor: const Color(0xff0b0918),
    fullScreen: true,
    builder: (_) => DrawRevealDialog(cards: cards, title: title),
  );

  @override
  State<DrawRevealDialog> createState() => _DrawRevealDialogState();
}

class _DrawRevealDialogState extends State<DrawRevealDialog>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock = AnimationController(vsync: this);
  final _seen = <int>{};
  int _index = 0;
  bool? _reduceMotion;
  double _drag = 0;

  DrawCard get _card => widget.cards[_index];
  DrawCeremony get _ceremony => DrawCeremony.forRarity(_card.rarity);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAccessibilityFeatures() {
    final reduceMotion = drawReduceMotion(context);
    setState(() => _reduceMotion = reduceMotion);
    if (reduceMotion) _clock.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = drawReduceMotion(context);
    if (_reduceMotion == null) {
      _reduceMotion = reduceMotion;
      _play();
    } else if (_reduceMotion != reduceMotion) {
      _reduceMotion = reduceMotion;
      if (reduceMotion) _clock.value = 1;
    }
  }

  void _play({bool replay = false}) {
    _clock.duration = Duration(
      milliseconds: (_ceremony.seconds * 1000).round(),
    );
    if (_reduceMotion! || (!replay && _seen.contains(_index))) {
      _clock.value = 1;
    } else {
      _clock.forward(from: 0);
    }
  }

  void _move(int index) {
    if (index < 0 || index >= widget.cards.length || index == _index) return;
    if (_clock.value * _ceremony.seconds >= _ceremony.landedAt) {
      _seen.add(_index);
    }
    setState(() => _index = index);
    _play();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ceremony = _ceremony;
    final card = _card;
    final darkTheme = ThemeData.dark(useMaterial3: true).copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: ceremony.color,
        brightness: Brightness.dark,
      ),
    );
    return Theme(
      data: darkTheme,
      child: Material(
        color: const Color(0xff0b0918),
        child: DefaultTextStyle(
          style: darkTheme.textTheme.bodyMedium!.copyWith(
            color: Colors.white,
            fontSize: 14,
          ),
          child: AnimatedBuilder(
            animation: _clock,
            child: RepaintBoundary(child: DrawCardFace(card: card)),
            builder: (context, face) {
              final time = _clock.value * ceremony.seconds;
              final landed = time >= ceremony.landedAt;
              final animating = _clock.value < 1;
              final isUr = ceremony == DrawCeremony.ultra;
              final isSsr = ceremony == DrawCeremony.legendary;
              final isSr = ceremony == DrawCeremony.superRare;

              // Soft radial flash bloom at reveal moment (`dr-flash`)
              final flashProgress = drawInterval(
                time,
                ceremony.revealAt,
                1.05,
              );
              final flashAlpha = flashProgress > 0 && flashProgress < 1
                  ? math.sin(flashProgress * math.pi) *
                        (ceremony.index >= 3 ? .44 : .26)
                  : 0.0;

              Widget buildForegroundChrome() {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 10, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                            child: Text(
                              '${_index + 1} / ${widget.cards.length}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('关闭'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        key: const ValueKey('draw-reveal-stage'),
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (_) => _drag = 0,
                        onHorizontalDragUpdate: (event) =>
                            _drag += event.delta.dx,
                        onHorizontalDragEnd: (event) {
                          final velocity = event.primaryVelocity ?? 0;
                          if (_drag < -48 || velocity < -350) _move(_index + 1);
                          if (_drag > 48 || velocity > 350) _move(_index - 1);
                        },
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            // Card aspect ratio matches printed collector card (0.56)
                            final maxCardH = constraints.maxHeight * .88;
                            final width = math.min(
                              304.0,
                              math.min(
                                constraints.maxWidth - 40,
                                maxCardH * 0.56,
                              ),
                            ).clamp(150.0, 304.0);

                            // Hold card invisible during SSR/UR/SR pre-reveal charge
                            final cardVisible =
                                ceremony.revealAt <= 0 ||
                                time >= ceremony.revealAt - 0.02;

                            final flip = Curves.easeInOutCubic.transform(
                              drawInterval(
                                time,
                                ceremony.revealAt,
                                ceremony.flipDuration,
                              ),
                            );
                            final front = isUr
                                ? time >= ceremony.revealAt
                                : flip >= .5;
                            final settle = Curves.easeOutCubic.transform(
                              drawInterval(
                                time,
                                ceremony.revealAt,
                                ceremony.flipDuration + .35,
                              ),
                            );

                            final extraTurns = isSsr
                                ? 1.0
                                : isSr
                                ? 0.5
                                : 0.0;
                            final spinAngle = isUr
                                ? 0.0
                                : (front
                                          ? math.pi * (1 - flip)
                                          : -math.pi * flip) -
                                      math.pi * 2 * extraTurns * (1 - flip);
                            final tiltX = isUr ? (1 - settle) * 0.31 : 0.0;
                            final riseY = isSr
                                ? (1 - settle) * 100
                                : isSsr
                                ? (1 - settle) * 60
                                : (1 - settle) * 38;
                            final baseScale = isUr
                                ? 0.55 + settle * 0.45
                                : isSsr
                                ? 0.44 + settle * 0.56
                                : isSr
                                ? 0.62 + settle * 0.38
                                : 0.84 + settle * 0.16;

                            // Giant SSR / UR Liquid Emblem (`dr-ur-splash`)
                            final splashStart = isUr ? 2.0 : .38;
                            final splashT = drawInterval(
                              time,
                              splashStart,
                              2.05,
                            );
                            final splashOpacity =
                                (ceremony.index >= 3 &&
                                    splashT > 0 &&
                                    splashT < 1)
                                ? (splashT < 0.24
                                      ? splashT / 0.24
                                      : (splashT > 0.76
                                            ? (1 - splashT) / 0.24
                                            : 1.0))
                                : 0.0;
                            final splashScale = splashT < 0.26
                                ? 1.48 - 0.48 * (splashT / 0.26)
                                : (1.0 +
                                      0.05 *
                                          math.sin(
                                            (splashT - 0.26) * math.pi,
                                          ));

                            // UR expanding shockwave ring (`dr-ur-ring`)
                            final urRingT = isUr
                                ? drawInterval(time, 2.32, 1.3)
                                : 0.0;
                            final ringBase = math.min(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            ) * 0.54;

                            return Stack(
                              alignment: Alignment.center,
                              clipBehavior: Clip.none,
                              children: [
                                // Force Stack to always span 100% of stage width & height
                                const SizedBox.expand(),

                                // Underlying card stack when opening multi-card packs
                                if (cardVisible)
                                  for (
                                    var i = math.min(
                                      2,
                                      widget.cards.length - _index - 1,
                                    );
                                    i > 0;
                                    i--
                                  )
                                    Transform.translate(
                                      offset: Offset(i * 7.0, i * 8.0),
                                      child: Transform.rotate(
                                        angle: i * .035,
                                        child: SizedBox(
                                          width: width,
                                          child: const _CardBack(),
                                        ),
                                      ),
                                    ),

                                // Main 3D Collector Card
                                if (cardVisible)
                                  Opacity(
                                    opacity: isUr
                                        ? drawInterval(
                                            time,
                                            ceremony.revealAt,
                                            0.55,
                                          )
                                        : 1.0,
                                    child: Transform.translate(
                                      offset: Offset(0, riseY),
                                      child: Transform(
                                        alignment: Alignment.center,
                                        transform: Matrix4.identity()
                                          ..setEntry(3, 2, .0016)
                                          ..rotateX(tiltX)
                                          ..rotateY(spinAngle)
                                          ..scaleByDouble(
                                            baseScale,
                                            baseScale,
                                            1,
                                            1,
                                          ),
                                        child: SizedBox(
                                          width: width,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: ceremony.color
                                                      .withValues(
                                                        alpha: landed
                                                            ? .46
                                                            : .24,
                                                      ),
                                                  blurRadius: landed ? 48 : 26,
                                                  spreadRadius: 3,
                                                ),
                                              ],
                                            ),
                                            child: front
                                                ? CustomPaint(
                                                    foregroundPainter: isUr
                                                        ? DrawHologramPainter(
                                                            time,
                                                          )
                                                        : null,
                                                    child: face,
                                                  )
                                                : const _CardBack(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                // UR Expanding Neon Shockwave Ring (`dr-ur-ring`)
                                if (urRingT > 0 && urRingT < 1)
                                  IgnorePointer(
                                    child: Opacity(
                                      opacity: urRingT < 0.15
                                          ? urRingT / 0.15
                                          : (1 - urRingT),
                                      child: Transform.scale(
                                        scale: 0.25 + urRingT * 2.8,
                                        child: Container(
                                          width: ringBase,
                                          height: ringBase,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 4.5,
                                            ),
                                            boxShadow: const [
                                              BoxShadow(
                                                color: Color(0xffff6fd0),
                                                blurRadius: 28,
                                              ),
                                              BoxShadow(
                                                color: Color(0xff6fb0ff),
                                                blurRadius: 20,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                // Giant SSR / UR Liquid Emblem (`dr-ur-splash`)
                                if (ceremony.index >= 3 && splashOpacity > 0)
                                  IgnorePointer(
                                    child: Opacity(
                                      opacity: splashOpacity.clamp(0.0, 1.0),
                                      child: Transform.scale(
                                        scale: splashScale,
                                        child: ShaderMask(
                                          shaderCallback: (bounds) =>
                                              LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: isUr
                                                    ? drawHoloColors
                                                    : const [
                                                        Color(0xffffffeb),
                                                        Color(0xffffd873),
                                                        Color(0xffff9f0a),
                                                      ],
                                              ).createShader(bounds),
                                          child: Text(
                                            ceremony.label,
                                            key: const ValueKey(
                                              'draw-rarity-splash',
                                            ),
                                            style: TextStyle(
                                              fontSize: isUr ? 118 : 96,
                                              height: 1,
                                              letterSpacing: isUr ? 8 : 6,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              shadows: [
                                                Shadow(
                                                  color: isUr
                                                      ? const Color(0xffff4f9a)
                                                      : const Color(0xffff9f0a),
                                                  blurRadius: 28,
                                                ),
                                                const Shadow(
                                                  color: Colors.white54,
                                                  blurRadius: 12,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            landed && card.json['is_new'] == true
                                ? '✦ 首次获得'
                                : ceremony.phase(time),
                            style: TextStyle(
                              color: ceremony.color,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (widget.cards.length > 1)
                                TextButton(
                                  onPressed: _index > 0
                                      ? () => _move(_index - 1)
                                      : null,
                                  child: const Text('上一张'),
                                ),
                              TextButton(
                                onPressed: _reduceMotion!
                                    ? null
                                    : () {
                                        if (animating) {
                                          _clock.value = 1;
                                        } else {
                                          _play(replay: true);
                                        }
                                      },
                                child: Text(animating ? '跳过动画' : '重播演出'),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: landed
                                      ? () => DrawCardScreen.open(
                                          context,
                                          card.id,
                                        )
                                      : null,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xfff8f1e1),
                                    side: const BorderSide(
                                      color: Color(0x66d9b97a),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                  ),
                                  child: const Text('收藏或晒卡'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton(
                                  onPressed: landed
                                      ? () {
                                          if (_index ==
                                              widget.cards.length - 1) {
                                            Navigator.pop(context);
                                          } else {
                                            _move(_index + 1);
                                          }
                                        }
                                      : null,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xffa7772f),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                  ),
                                  child: Text(
                                    _index == widget.cards.length - 1
                                        ? '完成'
                                        : '下一张',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }

              // Root Stack fills 100% physical screen edge-to-edge (including
              // behind status bar / Dynamic Island & home indicator) so rays,
              // aurora wave curtains, starlight, and flash bloom are truly fullscreen!
              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        key: const ValueKey('draw-ceremony-canvas'),
                        painter: DrawCeremonyPainter(
                          clock: _clock,
                          ceremony: ceremony,
                        ),
                      ),
                    ),
                  ),
                  if (flashAlpha > 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(0, -0.06),
                              radius: 1.05,
                              colors: [
                                Colors.white.withValues(alpha: flashAlpha),
                                ceremony.color.withValues(
                                  alpha: flashAlpha * .72,
                                ),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  SafeArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final minimumHeight =
                            540 +
                            (MediaQuery.textScalerOf(context).scale(14) - 14) *
                                6;
                        if (constraints.maxHeight >= minimumHeight) {
                          return buildForegroundChrome();
                        }
                        return SingleChildScrollView(
                          child: SizedBox(
                            width: constraints.maxWidth,
                            height: minimumHeight,
                            child: buildForegroundChrome(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Star-chart + hot-stamped gold frame card back (`getCardBackArt` in `draw.js`).
class _CardBack extends StatelessWidget {
  const _CardBack();

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 0.56,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xffe5c684), width: 2),
        gradient: const RadialGradient(
          center: Alignment(0, -0.15),
          radius: 1.1,
          colors: [Color(0xff2a2450), Color(0xff171334), Color(0xff0a0918)],
          stops: [0.0, 0.6, 1.0],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: const Color(0x88f6e6bd),
              width: 1.1,
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xffd9b46a),
                      width: 1.4,
                    ),
                    color: const Color(0x22d9b46a),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    '✦',
                    style: TextStyle(
                      color: Color(0xfff6e6bd),
                      fontSize: 22,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  '尽 欢 典 藏',
                  style: TextStyle(
                    color: Color(0xffe5c684),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
