import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/chat_model.dart';
import '../../data/repositories/chat_repository.dart';
import 'chat_formatters.dart';
import 'chat_room_screen.dart';
import 'dm_room_screen.dart';
import 'red_packet_widgets.dart';

/// Main Chat Hub tab (`聊一聊`) switching between Group Chats (`群聊`) and DMs (`私信`).
class ChatHubScreen extends ConsumerStatefulWidget {
  const ChatHubScreen({super.key});

  @override
  ConsumerState<ChatHubScreen> createState() => _ChatHubScreenState();
}

class _ChatHubScreenState extends ConsumerState<ChatHubScreen> {
  int _segmentIndex = 0; // 0: 群聊, 1: 私信

  int _openablePacketsForGroup(ChatState state, int groupId) {
    return state
        .messagesForGroup(groupId)
        .where((m) => m.redPacket != null && m.redPacket!.isOpenable)
        .length;
  }

  int _totalOpenablePackets(ChatState state) {
    var total = 0;
    for (final g in state.groups) {
      total += _openablePacketsForGroup(state, g.id);
    }
    return total;
  }

  void _openGroup(ChatGroup group) {
    ref.read(chatProvider.notifier).selectGroup(group.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatRoomScreen(groupId: group.id),
      ),
    );
  }

  void _openDm(DmThread thread) {
    ref.read(chatProvider.notifier).markDmRead(thread.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DmRoomScreen(threadId: thread.id),
      ),
    );
  }

  void _showGroupOptionsSheet(ChatGroup group) {
    final p = context.jinhuan;
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Text(
                  group.name,
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
              ),
              Divider(height: 1, color: p.line),
              ListTile(
                leading: Icon(
                  group.pinned ? LucideIcons.pinOff : LucideIcons.pin,
                  size: 19,
                  color: p.primary,
                ),
                title: Text(group.pinned ? '取消置顶群聊' : '置顶群聊'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  ref.read(chatProvider.notifier).togglePin(group.id);
                  JinhuanToast.show(
                    context,
                    group.pinned ? '已取消置顶「${group.name}」' : '已置顶「${group.name}」',
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  group.muted ? LucideIcons.bell : LucideIcons.bellOff,
                  size: 19,
                  color: p.text2,
                ),
                title: Text(group.muted ? '恢复消息提醒' : '消息免打扰'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  ref.read(chatProvider.notifier).toggleMute(group.id);
                  JinhuanToast.show(
                    context,
                    group.muted ? '已恢复「${group.name}」提醒' : '已开启「${group.name}」免打扰',
                  );
                },
              ),
              ListTile(
                leading: const Text('🧧', style: TextStyle(fontSize: 18)),
                title: const Text('查看本群红包袋'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  RedPacketBagSheet.show(
                    context,
                    groupId: group.id,
                    groupName: group.name,
                    onSendRedPacket: () => SendRedPacketSheet.show(
                      context,
                      groupId: group.id,
                      groupName: group.name,
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final chatState = ref.watch(chatProvider);

    final sortedGroups = chatState.sortedGroups;
    final dmThreads = [...chatState.dmThreads]
      ..sort((a, b) => b.lastAt.compareTo(a.lastAt));

    final totalOnline =
        chatState.groups.fold<int>(0, (sum, g) => sum + g.online);
    final totalClaimablePackets = _totalOpenablePackets(chatState);
    final groupUnread = chatState.groups
        .where((g) => !g.muted)
        .fold<int>(0, (sum, g) => sum + g.unread);
    final dmUnread =
        chatState.dmThreads.fold<int>(0, (sum, t) => sum + t.unread);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Editorial Top Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        '聊一聊',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(width: 8),
                      // Online pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8.5,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.okSoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: p.ok.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6.5,
                              height: 6.5,
                              decoration: BoxDecoration(
                                color: p.ok,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$totalOnline 在线',
                              style: JinhuanTheme.tabular(
                                TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: p.ok,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      // Quick Red Packet Bag summary pill
                      GestureDetector(
                        onTap: () => RedPacketBagSheet.show(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5.5,
                          ),
                          decoration: BoxDecoration(
                            gradient: totalClaimablePackets > 0
                                ? const LinearGradient(
                                    colors: [
                                      JinhuanColors.redPacketCoral,
                                      JinhuanColors.redPacketCoralDeep,
                                    ],
                                  )
                                : null,
                            color: totalClaimablePackets > 0
                                ? null
                                : p.surface2,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: totalClaimablePackets > 0
                                  ? JinhuanColors.redPacketShadow
                                  : p.line,
                              width: totalClaimablePackets > 0 ? 1.6 : 1,
                            ),
                            boxShadow: totalClaimablePackets > 0
                                ? const [
                                    BoxShadow(
                                      color: JinhuanColors.redPacketShadow,
                                      offset: Offset(1.5, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('🧧', style: TextStyle(fontSize: 13)),
                              const SizedBox(width: 5),
                              Text(
                                totalClaimablePackets > 0
                                    ? '$totalClaimablePackets 个可拆红包'
                                    : '红包袋',
                                style: JinhuanTheme.tabular(
                                  TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: totalClaimablePackets > 0
                                        ? JinhuanColors.redPacketInk
                                        : p.text2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Segmented Switcher (群聊 / 私信)
                  Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: BoxDecoration(
                      color: p.surface2,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.line, width: 1),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SegmentButton(
                            label: '群聊',
                            icon: LucideIcons.messagesSquare,
                            badgeCount: groupUnread,
                            selected: _segmentIndex == 0,
                            onTap: () => setState(() => _segmentIndex = 0),
                          ),
                        ),
                        Expanded(
                          child: _SegmentButton(
                            label: '私信',
                            icon: LucideIcons.mail,
                            badgeCount: dmUnread,
                            selected: _segmentIndex == 1,
                            onTap: () => setState(() => _segmentIndex = 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Body Content
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _segmentIndex == 0
                    ? _buildGroupList(context, chatState, sortedGroups)
                    : _buildDmList(context, dmThreads),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupList(
    BuildContext context,
    ChatState chatState,
    List<ChatGroup> groups,
  ) {
    final p = context.jinhuan;
    if (groups.isEmpty) {
      return const JinhuanEmptyState(
        key: ValueKey('groups-empty'),
        icon: LucideIcons.messagesSquare,
        title: '还没有加入任何群聊',
      );
    }

    return ListView.separated(
      key: const ValueKey('groups-list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: groups.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == groups.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Center(
              child: Text(
                '左滑静音 · 右滑置顶 · 长按查看更多操作',
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: p.text3),
              ),
            ),
          );
        }

        final group = groups[index];
        final activePackets = _openablePacketsForGroup(chatState, group.id);

        return Dismissible(
          key: ValueKey('group_${group.id}'),
          background: _SwipeActionBg(
            alignment: Alignment.centerLeft,
            color: p.primary,
            icon: group.pinned ? LucideIcons.pinOff : LucideIcons.pin,
            label: group.pinned ? '取消置顶' : '置顶群聊',
          ),
          secondaryBackground: _SwipeActionBg(
            alignment: Alignment.centerRight,
            color: p.text2,
            icon: group.muted ? LucideIcons.bell : LucideIcons.bellOff,
            label: group.muted ? '恢复提醒' : '免打扰',
          ),
          confirmDismiss: (direction) async {
            HapticFeedback.selectionClick();
            if (direction == DismissDirection.startToEnd) {
              ref.read(chatProvider.notifier).togglePin(group.id);
              JinhuanToast.show(
                context,
                group.pinned ? '已取消置顶「${group.name}」' : '已置顶「${group.name}」',
              );
            } else {
              ref.read(chatProvider.notifier).toggleMute(group.id);
              JinhuanToast.show(
                context,
                group.muted ? '已恢复「${group.name}」提醒' : '已静音「${group.name}」',
              );
            }
            return false;
          },
          child: _GroupCardTile(
            group: group,
            activePacketCount: activePackets,
            onTap: () => _openGroup(group),
            onLongPress: () => _showGroupOptionsSheet(group),
            onMoreTap: () => _showGroupOptionsSheet(group),
          ),
        );
      },
    );
  }

  Widget _buildDmList(BuildContext context, List<DmThread> threads) {
    if (threads.isEmpty) {
      return const JinhuanEmptyState(
        key: ValueKey('dms-empty'),
        icon: LucideIcons.mailOpen,
        title: '暂无私信会话',
        subtitle: '去群聊里认识几位同频迷友吧~',
      );
    }

    return ListView.separated(
      key: const ValueKey('dms-list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: threads.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final thread = threads[index];
        return _DmThreadTile(
          thread: thread,
          onTap: () => _openDm(thread),
        );
      },
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.icon,
    required this.badgeCount,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int badgeCount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 8.5),
        decoration: BoxDecoration(
          color: selected ? p.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10.5),
          boxShadow: selected ? [p.cardShadow] : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15.5,
              color: selected ? p.primary : p.text3,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? p.primary : p.text2,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: p.like,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badgeCount > 99 ? '99+' : '$badgeCount',
                  style: JinhuanTheme.tabular(
                    const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SwipeActionBg extends StatelessWidget {
  const _SwipeActionBg({
    required this.alignment,
    required this.color,
    required this.icon,
    required this.label,
  });

  final Alignment alignment;
  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupCardTile extends StatelessWidget {
  const _GroupCardTile({
    required this.group,
    required this.activePacketCount,
    required this.onTap,
    required this.onLongPress,
    required this.onMoreTap,
  });

  final ChatGroup group;
  final int activePacketCount;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMoreTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final isMainPinned = group.isDefault || group.pinned;

    final (List<Color> avatarGrad, String avatarEmoji) = switch (group.id) {
      1 => (const [Color(0xFF1F6B4F), Color(0xFF3E8E6E)], '🌲'),
      2 => (const [Color(0xFF347C67), Color(0xFF68B69A)], '🎨'),
      3 => (const [Color(0xFF3D6E8F), Color(0xFF69A2C4)], '🐟'),
      _ => group.isAnonymous
          ? (const [Color(0xFF52525B), Color(0xFF71717A)], '🎭')
          : (const [Color(0xFF4F6D45), Color(0xFF8AA860)], '💬'),
    };

    return Container(
      decoration: BoxDecoration(
        color: isMainPinned
            ? p.primarySoft.withValues(alpha: p.isDark ? 0.32 : 0.42)
            : p.surface,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
        border: Border.all(
          color: isMainPinned
              ? p.primary.withValues(alpha: p.isDark ? 0.45 : 0.3)
              : p.line,
          width: 1,
        ),
        boxShadow: [p.cardShadow],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Group avatar with online badge
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: avatarGrad,
                        ),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        avatarEmoji,
                        style: const TextStyle(fontSize: 23),
                      ),
                    ),
                    if (activePacketCount > 0)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: JinhuanColors.redPacketCoral,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: JinhuanColors.redPacketShadow,
                              width: 1.2,
                            ),
                          ),
                          child: Text(
                            '🧧$activePacketCount',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: JinhuanColors.redPacketInk,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),

                // Main info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              group.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (group.isDefault) ...[
                            const SizedBox(width: 6),
                            _MiniBadge(
                              label: '🌲 置顶主群',
                              bg: p.primary,
                              fg: p.primaryInk,
                            ),
                          ] else if (group.pinned) ...[
                            const SizedBox(width: 6),
                            _MiniBadge(
                              label: '置顶',
                              bg: p.primarySoft,
                              fg: p.primary,
                            ),
                          ],
                          if (group.isAnonymous) ...[
                            const SizedBox(width: 6),
                            _MiniBadge(
                              label: '匿名',
                              bg: p.infoSoft,
                              fg: p.info,
                            ),
                          ],
                          if (group.muted) ...[
                            const SizedBox(width: 5),
                            Icon(
                              LucideIcons.bellOff,
                              size: 13.5,
                              color: p.text3,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (group.atMe > 0) ...[
                            Container(
                              margin: const EdgeInsets.only(right: 5),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5.5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: p.likeSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '@我',
                                style: TextStyle(
                                  color: p.like,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                          Expanded(
                            child: Text(
                              group.latestText != null
                                  ? '${group.latestBy != null ? '${group.latestBy}: ' : ''}${group.latestText}'
                                  : group.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: p.text2),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Trailing timestamp + unread + menu
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      ChatFormatters.formatRelativeTime(group.latestAt),
                      style: JinhuanTheme.tabular(
                        Theme.of(context)
                            .textTheme
                            .labelSmall!
                            .copyWith(color: p.text3),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (group.unread > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: group.muted ? p.surface3 : p.like,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              group.unread > 99 ? '99+' : '${group.unread}',
                              style: JinhuanTheme.tabular(
                                TextStyle(
                                  color: group.muted ? p.text3 : Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  height: 1.1,
                                ),
                              ),
                            ),
                          )
                        else
                          Text(
                            '${group.online}在线',
                            style: JinhuanTheme.tabular(
                              Theme.of(context)
                                  .textTheme
                                  .labelSmall!
                                  .copyWith(color: p.text3, fontSize: 10.5),
                            ),
                          ),
                        const SizedBox(width: 2),
                        InkWell(
                          onTap: onMoreTap,
                          borderRadius: BorderRadius.circular(999),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              LucideIcons.ellipsisVertical,
                              size: 15,
                              color: p.text3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DmThreadTile extends StatelessWidget {
  const _DmThreadTile({
    required this.thread,
    required this.onTap,
  });

  final DmThread thread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final peer = thread.peer;

    return JinhuanSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      child: Row(
        children: [
          JinhuanAvatar(
            name: peer.displayName,
            imageUrl: peer.avatar,
            size: 48,
            tier: peer.deco.badgeTier,
            isOnline: true,
            badgeEmoji: peer.isBot ? '🤖' : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FancyNameText(
                  name: peer.displayName,
                  deco: peer.deco.toJson(),
                  isAdmin: peer.isAdmin,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  thread.lastBody,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: p.text2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                ChatFormatters.formatRelativeTime(thread.lastAt),
                style: JinhuanTheme.tabular(
                  Theme.of(context)
                      .textTheme
                      .labelSmall!
                      .copyWith(color: p.text3),
                ),
              ),
              const SizedBox(height: 7),
              if (thread.unread > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.like,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    thread.unread > 99 ? '99+' : '${thread.unread}',
                    style: JinhuanTheme.tabular(
                      const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ),
                )
              else
                Icon(LucideIcons.chevronRight, size: 15, color: p.text3),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          height: 1.15,
        ),
      ),
    );
  }
}
