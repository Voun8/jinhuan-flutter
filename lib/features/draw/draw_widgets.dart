import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../profile/auth_sheet.dart';
import 'draw_data.dart';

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
    loading: () => const Center(child: CircularProgressIndicator()),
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

const _rarityColors = {
  'N': Color(0xff9caec1),
  'R': Color(0xff80d5aa),
  'SR': Color(0xffc2a8ff),
  'SSR': Color(0xffffcf7c),
  'UR': Color(0xffffa2da),
};

Color _foilColor(List<String> palette, int index, Color fallback) {
  if (index >= palette.length) return fallback;
  final text = palette[index];
  if (!RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(text)) return fallback;
  return Color(0xff000000 | int.parse(text.substring(1), radix: 16));
}

class DrawFoil extends StatelessWidget {
  const DrawFoil({
    super.key,
    required this.palette,
    required this.highlight,
    required this.child,
    this.imageUrl,
    this.radius = 18,
  });

  final List<String> palette;
  final Color highlight;
  final Widget child;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final rim = BorderRadius.circular(radius);
    final top = _foilColor(palette, 0, const Color(0xff263b47));
    final bottom = _foilColor(palette, 1, const Color(0xff151a2a));
    final accent = _foilColor(palette, 2, highlight);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: rim,
        boxShadow: [
          BoxShadow(
            color: bottom.withValues(alpha: .22),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: rim,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [top, Color.lerp(top, accent, .24)!, bottom, top],
                    stops: const [0, .31, .67, 1],
                  ),
                ),
              ),
            ),
            if (imageUrl case final url?)
              Positioned.fill(
                child: Opacity(
                  opacity: .44,
                  child: Image(
                    image: jinhuanCachedImage(context, url, 320),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: rim,
                  border: Border.all(
                    color: accent.withValues(alpha: .85),
                    width: 1.5,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: .35),
                      Colors.transparent,
                      Colors.black.withValues(alpha: .72),
                    ],
                    stops: const [0, .44, 1],
                  ),
                ),
              ),
            ),
            DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

class DrawPackCover extends StatelessWidget {
  const DrawPackCover({super.key, required this.pack});

  final DrawPack pack;

  @override
  Widget build(BuildContext context) {
    final accent = _foilColor(pack.colors, 2, const Color(0xffebd07e));
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 210),
      child: AspectRatio(
        aspectRatio: .86,
        child: DrawFoil(
          palette: pack.colors,
          highlight: accent,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(height: 3, color: accent.withValues(alpha: .55)),
                Column(
                  children: [
                    Text(
                      pack.name,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: accent,
                        fontSize: 23,
                        height: 1.22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${pack.count} 张卡牌',
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (pack.guarantee.isNotEmpty)
                      Text(
                        '保底 ${pack.guarantee}+',
                        style: const TextStyle(fontSize: 12),
                      ),
                  ],
                ),
                Container(height: 3, color: accent.withValues(alpha: .55)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DrawCardFace extends StatelessWidget {
  const DrawCardFace({super.key, required this.card, this.compact = false});

  final DrawCard card;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final json = card.json;
    final theme = json.text('bg_theme');
    final background =
        resolveJinhuanMediaUrl(json.text('custom_bg')) ??
        (const {
              'jinhuan',
              'china',
              'world',
              'tech',
              'anime',
              'game',
              'myth',
            }.contains(theme)
            ? resolveJinhuanMediaUrl('/draw-bg/$theme.webp')
            : null);
    final avatar = resolveJinhuanMediaUrl(json.text('avatar'));
    final highlight = _rarityColors[card.rarity] ?? const Color(0xffebd07e);
    final title = json.text('title');
    final fontSize = compact ? 15.0 : 23.0;
    return AspectRatio(
      aspectRatio: .78,
      child: DrawFoil(
        palette: drawStrings(json['palette']),
        highlight: highlight,
        imageUrl: background,
        radius: compact ? 12 : 18,
        child: Padding(
          padding: EdgeInsets.all(compact ? 9 : 17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    card.rarity,
                    style: TextStyle(
                      fontSize: fontSize - 2,
                      color: highlight,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${card.score} 分',
                    style: TextStyle(fontSize: compact ? 10 : 13),
                  ),
                ],
              ),
              Expanded(
                child: Center(
                  child: avatar == null
                      ? Text(
                          json.text('theme_name'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: highlight.withValues(alpha: .88),
                            fontSize: fontSize,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      : FractionallySizedBox(
                          widthFactor: .72,
                          heightFactor: .86,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image(
                              image: jinhuanCachedImage(
                                context,
                                avatar,
                                compact ? 120 : 245,
                              ),
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                ),
              ),
              Text(
                card.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (title.isNotEmpty)
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: highlight,
                    fontSize: compact ? 11 : 14,
                  ),
                ),
              if (!compact)
                Text(
                  json.text('era'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

void drawMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmDrawSpend(
  BuildContext context,
  String title,
  String message,
) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
}

class DrawHeading extends StatelessWidget {
  const DrawHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Text(
      text,
      style: TextStyle(
        color: context.jinhuan.text,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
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
    return Text(
      '${widget.label} ${hours > 0 ? '$hours 小时 ' : ''}$minutes:$seconds',
    );
  }
}
