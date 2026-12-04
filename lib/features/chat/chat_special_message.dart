import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../draw/draw_data.dart';
import '../draw/draw_widgets.dart';
import 'chat_share_data.dart';

export 'chat_share_data.dart';

class ChatReleaseNotice extends StatelessWidget {
  const ChatReleaseNotice({
    super.key,
    required this.body,
    required this.deleted,
  });

  final String body;
  final bool deleted;

  @override
  Widget build(BuildContext context) {
    final colors = context.jinhuan;
    final edge = Color.lerp(
      const Color(0xffe9937d),
      colors.surface,
      colors.isDark ? .25 : 0,
    )!;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 10),
          decoration: BoxDecoration(
            color: Color.lerp(colors.surface, const Color(0xffffd88e), .14),
            border: Border.all(color: edge, width: 2),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(22),
              topRight: Radius.circular(12),
              bottomLeft: Radius.circular(12),
              bottomRight: Radius.circular(22),
            ),
            boxShadow: [
              BoxShadow(
                color: edge.withValues(alpha: .45),
                offset: const Offset(4, 4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.bell, size: 18, color: colors.text),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deleted ? '更新提醒已撤回' : body.trim(),
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 13,
                        height: 1.55,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (!deleted)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('系统更新'),
                              content: SelectableText(body.trim()),
                              scrollable: true,
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('关闭'),
                                ),
                              ],
                            ),
                          ),
                          child: const Text('查看更新'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatDrawCard extends ConsumerWidget {
  const ChatDrawCard({
    super.key,
    required this.card,
    required this.onInspect,
    required this.onOpenDraw,
  });

  final ChatDrawShare card;
  final VoidCallback onInspect;
  final VoidCallback onOpenDraw;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.jinhuan.isDark;
    final paper = dark ? const Color(0xff182422) : const Color(0xfffffdf7);
    final ink = dark ? const Color(0xffedf2ec) : const Color(0xff1f2a2e);
    final muted = dark ? const Color(0xff9eb0aa) : const Color(0xff6b7874);
    const rainbow = LinearGradient(
      colors: [
        Color(0xffff6b9e),
        Color(0xffffd659),
        Color(0xff5fffe0),
        Color(0xff75aaff),
        Color(0xffc975ff),
      ],
    );
    final (Color edge, List<Color>? background) = switch (card.rarity) {
      'R' => (const Color(0xff4d94e0), null),
      'SR' => (
        const Color(0xff9b56db),
        [dark ? const Color(0xff251b33) : const Color(0xfffaf5ff), paper],
      ),
      'SSR' => (
        const Color(0xffe25c97),
        dark
            ? const [Color(0xff331a29), Color(0xff262118)]
            : const [Color(0xfffff3f8), Color(0xfffffaf0)],
      ),
      _ => (dark ? const Color(0xff2f423e) : const Color(0xffd9ceb6), null),
    };
    final isUr = card.rarity == 'UR';
    const buttonColor = Color(0xff1b6d55);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 310),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isUr ? null : edge,
          gradient: isUr ? rainbow : null,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1f10201c),
              blurRadius: 22,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(isUr ? 2 : 1.5),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(
              color: paper,
              gradient: background == null
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: background,
                    ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: DefaultTextStyle(
              style: TextStyle(color: ink, fontSize: 12, height: 1.35),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isUr
                              ? null
                              : Color.lerp(edge, Colors.black, .23),
                          gradient: isUr ? rainbow : null,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          card.rarity,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '抽一下 · 晒卡',
                          style: TextStyle(
                            color: muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${card.score} 分',
                        style: const TextStyle(
                          color: Color(0xffc98a1e),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 88,
                        height: 113,
                        child: ref
                            .watch(drawCardProvider(card.id))
                            .when(
                              data: (data) => GestureDetector(
                                onTap: onInspect,
                                child: FittedBox(
                                  child: SizedBox(
                                    width: 156,
                                    child: DrawCardFace(
                                      card: DrawCard(data.object('card')),
                                      compact: true,
                                    ),
                                  ),
                                ),
                              ),
                              loading: () => DecoratedBox(
                                decoration: BoxDecoration(
                                  color: edge.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Center(child: Text('卡面加载中')),
                              ),
                              error: (_, _) => TextButton(
                                onPressed: () =>
                                    ref.invalidate(drawCardProvider(card.id)),
                                child: const Text(
                                  '卡面未加载\n点击重试',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              card.headline,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              card.metadata,
                              style: TextStyle(color: muted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (card.talents.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 5,
                        horizontal: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x19808080),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        card.talents,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  if (card.note.isNotEmpty)
                    Text(
                      '「${card.note}」',
                      style: const TextStyle(fontStyle: FontStyle.italic),
                    ),
                  Divider(color: muted.withValues(alpha: .25), height: 7),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: buttonColor,
                          foregroundColor: const Color(0xfffff8e6),
                        ),
                        onPressed: onInspect,
                        child: const Text('查看卡面'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: dark
                              ? const Color(0xff5ad0aa)
                              : buttonColor,
                        ),
                        onPressed: onOpenDraw,
                        child: const Text('去抽一下'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
