import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../data/models/chat_model.dart';

class ChatGroupNotice extends StatelessWidget {
  const ChatGroupNotice({
    super.key,
    required this.message,
    required this.anonymous,
    this.onDuel,
  });
  final ChatMessage message;
  final bool anonymous;
  final VoidCallback? onDuel;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final sender = message.sender;
    final alias = sender.anon?['name']?.toString().trim() ?? '';
    final hidden = anonymous || sender.anon != null;
    final name = alias.isNotEmpty
        ? alias
        : hidden
        ? '群友'
        : sender.displayName;
    final kind = message.systemKind;
    final joined = kind == 'join';
    final open = kind == 'duel_open';
    final duel = open || kind == 'duel_result';
    final (icon, accent) = switch (kind) {
      'rank_award' ||
      'guess_level' ||
      'luck_level' => (LucideIcons.award, p.gold),
      'redpack_due' ||
      'redpack_draw' ||
      'redpack_result' => (LucideIcons.gift, p.err),
      'sleep_reminder' => (LucideIcons.moon, p.info),
      'join' => (LucideIcons.partyPopper, p.primary),
      'duel_open' => (LucideIcons.spade, p.primary),
      'duel_result' => (LucideIcons.trophy, p.gold),
      _ => (LucideIcons.bell, p.text2),
    };
    if (message.deleted) {
      return Center(
        child: Text(
          joined
              ? '入群提醒已撤回'
              : message.isSystem
              ? '通知已撤回'
              : '$name 撤回了一条消息',
          style: TextStyle(color: p.text2, fontSize: 12),
        ),
      );
    }
    final body = joined ? '$name 加入了群聊' : message.body;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Material(
          color: Color.alphaBlend(accent.withValues(alpha: .08), p.surface),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(duel || joined ? 16 : 12),
            side: BorderSide(
              color: duel
                  ? p.gold.withValues(alpha: .55)
                  : accent.withValues(alpha: .19),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (joined)
                  JinhuanAvatar(
                    name: name,
                    imageUrl: hidden ? null : sender.avatar,
                    size: 36,
                  )
                else if (duel)
                  Container(
                    width: 42,
                    height: 50,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xff275751), Color(0xff102425)],
                      ),
                      border: Border.all(color: p.gold),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(icon, color: const Color(0xfff1d79a), size: 23),
                  )
                else
                  Icon(icon, color: accent, size: 16),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (joined || duel)
                        Text(
                          joined
                              ? '欢迎新伙伴！'
                              : open
                              ? '牌局邀请'
                              : '牌局战报',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: p.primary,
                            fontSize: 13,
                          ),
                        ),
                      Text(
                        body,
                        style: TextStyle(
                          color: p.text,
                          fontSize: 13,
                          height: 1.5,
                          fontWeight: joined
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                      if (duel && onDuel != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: FilledButton.icon(
                            onPressed: onDuel,
                            icon: const Icon(LucideIcons.arrowRight, size: 16),
                            label: Text(open ? '加入牌局' : '斗D主大厅'),
                          ),
                        ),
                    ],
                  ),
                ),
                if (joined)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Icon(icon, color: p.gold, size: 20),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
