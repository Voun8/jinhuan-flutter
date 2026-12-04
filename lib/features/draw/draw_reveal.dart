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
    backgroundColor: const Color(0xff10101e),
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
        color: const Color(0xff10101e),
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
              final content = Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          '${_index + 1} / ${widget.cards.length}',
                          style: const TextStyle(color: Colors.white60),
                        ),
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
                      child: ClipRect(
                        child: CustomPaint(
                          painter: DrawCeremonyPainter(
                            clock: _clock,
                            ceremony: ceremony,
                          ),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final width = math.min(
                                280.0,
                                math.min(
                                  constraints.maxWidth - 60,
                                  constraints.maxHeight * .78 - 30,
                                ),
                              );
                              final flip = Curves.easeInOutCubic.transform(
                                drawInterval(
                                  time,
                                  ceremony.revealAt,
                                  ceremony.flipDuration,
                                ),
                              );
                              final front = flip >= .5;
                              final settle = Curves.easeOutBack.transform(
                                drawInterval(
                                  time,
                                  ceremony.revealAt,
                                  ceremony.flipDuration + .4,
                                ),
                              );
                              final splashStart = ceremony == DrawCeremony.ultra
                                  ? 2.0
                                  : .38;
                              final splash =
                                  drawInterval(time, splashStart, .4) *
                                  (1 -
                                      drawInterval(
                                        time,
                                        ceremony.revealAt - .35,
                                        .65,
                                      ));
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  for (
                                    var i = math.min(
                                      2,
                                      widget.cards.length - _index - 1,
                                    );
                                    i > 0;
                                    i--
                                  )
                                    Transform.translate(
                                      offset: Offset(i * 7, i * 9),
                                      child: Transform.rotate(
                                        angle: i * .045,
                                        child: SizedBox(
                                          width: width,
                                          child: const _CardBack(),
                                        ),
                                      ),
                                    ),
                                  Transform.translate(
                                    offset: Offset(0, (1 - settle) * 22),
                                    child: Transform(
                                      alignment: Alignment.center,
                                      transform: Matrix4.identity()
                                        ..setEntry(3, 2, .0016)
                                        ..rotateY(
                                          front
                                              ? math.pi * (1 - flip)
                                              : -math.pi * flip,
                                        )
                                        ..scaleByDouble(
                                          .9 + settle * .1,
                                          .9 + settle * .1,
                                          1,
                                          1,
                                        ),
                                      child: SizedBox(
                                        width: width,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: ceremony.color
                                                    .withValues(
                                                      alpha: landed ? .3 : .12,
                                                    ),
                                                blurRadius: landed ? 38 : 20,
                                                spreadRadius: 1,
                                              ),
                                            ],
                                          ),
                                          child: front
                                              ? CustomPaint(
                                                  foregroundPainter:
                                                      ceremony ==
                                                          DrawCeremony.ultra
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
                                  if (ceremony.index >= 3 && splash > 0)
                                    IgnorePointer(
                                      child: Opacity(
                                        opacity: splash,
                                        child: Transform.scale(
                                          scale:
                                              1.12 -
                                              .12 *
                                                  drawInterval(
                                                    time,
                                                    splashStart,
                                                    1,
                                                  ),
                                          child: ShaderMask(
                                            shaderCallback: (bounds) =>
                                                LinearGradient(
                                                  colors:
                                                      ceremony ==
                                                          DrawCeremony.ultra
                                                      ? drawHoloColors
                                                      : [
                                                          const Color(
                                                            0xfffff4d3,
                                                          ),
                                                          ceremony.color,
                                                          const Color(
                                                            0xffffaa45,
                                                          ),
                                                        ],
                                                ).createShader(bounds),
                                            child: Text(
                                              ceremony.label,
                                              key: const ValueKey(
                                                'draw-rarity-splash',
                                              ),
                                              style: const TextStyle(
                                                fontSize: 88,
                                                height: 1,
                                                letterSpacing: 9,
                                                fontWeight: FontWeight.w900,
                                                color: Colors.white,
                                                shadows: [
                                                  Shadow(
                                                    color: Colors.white38,
                                                    blurRadius: 32,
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
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          landed && card.json['is_new'] == true
                              ? '首次获得'
                              : ceremony.phase(time),
                          style: TextStyle(
                            color: ceremony.color,
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 4),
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
                                    ? () =>
                                          DrawCardScreen.open(context, card.id)
                                    : null,
                                child: const Text('收藏或晒卡'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: landed
                                    ? () {
                                        if (_index == widget.cards.length - 1) {
                                          Navigator.pop(context);
                                        } else {
                                          _move(_index + 1);
                                        }
                                      }
                                    : null,
                                child: Text(
                                  _index == widget.cards.length - 1
                                      ? '完成'
                                      : '下一张',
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
              return LayoutBuilder(
                builder: (context, constraints) {
                  final minimumHeight =
                      540 +
                      (MediaQuery.textScalerOf(context).scale(14) - 14) * 6;
                  if (constraints.maxHeight >= minimumHeight) return content;
                  return SingleChildScrollView(
                    child: SizedBox(height: minimumHeight, child: content),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CardBack extends StatelessWidget {
  const _CardBack();

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: .78,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xffb8a175), width: 1.4),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff30344d), Color(0xff111423), Color(0xff35314b)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xff756950)),
          ),
          child: Center(
            child: Transform.rotate(
              angle: math.pi / 4,
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xffb8a175)),
                ),
                child: Transform.rotate(
                  angle: -math.pi / 4,
                  child: const Center(
                    child: Text(
                      '尽欢',
                      style: TextStyle(
                        fontSize: 24,
                        letterSpacing: 4,
                        color: Color(0xffe5d5b4),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
