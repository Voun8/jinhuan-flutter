import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/chat_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../draw/draw_screen.dart';
import '../profile/auth_sheet.dart';
import 'chat_formatters.dart';
import 'abyss_join_sheet.dart';
import 'chat_room_screen.dart';
import 'dm_room_screen.dart';
import 'red_packet_widgets.dart';

class ChatHubScreen extends ConsumerStatefulWidget {
  const ChatHubScreen({super.key});

  @override
  ConsumerState<ChatHubScreen> createState() => _ChatHubScreenState();
}

class _ChatHubScreenState extends ConsumerState<ChatHubScreen> {
  int _tabIndex = 0;

  Future<void> _openAbyss() async {
    final id = await showAbyssJoinSheet(context);
    if (!mounted || id == null) return;
    final group = ref
        .read(chatProvider)
        .groups
        .where((g) => g.id == id)
        .firstOrNull;
    if (group?.abyss != null) {
      _openGroup(group!);
    } else {
      JinhuanToast.show(context, '群列表同步中，请下拉刷新');
    }
  }

  void _openGroup(ChatGroup group) {
    Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute<void>(
        builder: (_) => ChatRoomScreen(groupId: group.id),
      ),
    );
  }

  void _openDm(DmThread thread) {
    Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute<void>(
        builder: (_) => DmRoomScreen(threadId: thread.id),
      ),
    );
  }

  void _showGroupActionMenu(ChatGroup group) {
    showCupertinoModalPopup<void>(
      context: context,
      useRootNavigator: true,
      builder: (sheetCtx) => CupertinoActionSheet(
        title: Text(group.name),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              ref.read(chatProvider.notifier).togglePinGroup(group.id);
            },
            child: Text(group.pinned ? '取消置顶' : '置顶群聊'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              ref.read(chatProvider.notifier).toggleMuteGroup(group.id);
            },
            child: Text(group.muted ? '恢复消息提醒' : '免打扰'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              showModalBottomSheet<void>(
                context: context,
                useRootNavigator: true,
                isScrollControlled: true,
                builder: (_) => RedPacketBagSheet(groupId: group.id),
              );
            },
            child: const Text('查看群红包袋'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(sheetCtx).pop(),
          child: const Text('取消'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
    final chat = ref.watch(chatProvider);
    final groups = chat.sortedGroups;
    final dms = chat.dmThreads;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 96;

    return Scaffold(
      backgroundColor: p.bg,
      body: RefreshIndicator(
        color: p.primary,
        edgeOffset: MediaQuery.paddingOf(context).top + 56,
        onRefresh: () => ref.read(chatProvider.notifier).refreshAll(),
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverAppBar(
              pinned: true,
              backgroundColor: p.bg,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              toolbarHeight: 56,
              titleSpacing: 20,
              title: Text(
                '群聊',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: p.text,
                ),
              ),
              actions: [
                if (session.isLoggedIn)
                  TextButton(onPressed: _openAbyss, child: const Text('地狱修罗')),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: TextButton(
                    onPressed: () => DrawScreen.open(context),
                    child: const Text('抽一下'),
                  ),
                ),
              ],
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: LiquidGlassSegmentedControl<int>(
                  selected: _tabIndex,
                  onChanged: (v) => setState(() => _tabIndex = v),
                  segments: [
                    LiquidGlassSegment(
                      value: 0,
                      label: '群聊',
                      badgeCount: chat.totalGroupUnread,
                    ),
                    LiquidGlassSegment(
                      value: 1,
                      label: '私信',
                      badgeCount: chat.totalDmUnread,
                    ),
                  ],
                ),
              ),
            ),

            if (!session.isLoggedIn)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _SignInPrompt(
                  icon: CupertinoIcons.chat_bubble_2,
                  title: '登录尽欢加入群聊',
                  subtitle: '登录后同步你的 52dmeme.com 群组、私信与红包',
                  onSignIn: () => showJinhuanAuthSheet(context),
                ),
              )
            else if (chat.isLoading && groups.isEmpty && dms.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CupertinoActivityIndicator(radius: 13)),
              )
            else if (_tabIndex == 0)
              groups.isEmpty
                  ? SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          '暂无已加入的群聊，下拉刷新',
                          style: TextStyle(color: p.text2, fontSize: 15),
                        ),
                      ),
                    )
                  : SliverPadding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPad),
                      sliver: SliverToBoxAdapter(
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (var i = 0; i < groups.length; i++) ...[
                                _GroupRow(
                                  group: groups[i],
                                  onTap: () => _openGroup(groups[i]),
                                  onLongPress: () =>
                                      _showGroupActionMenu(groups[i]),
                                ),
                                if (i < groups.length - 1)
                                  Divider(
                                    indent: 76,
                                    height: 0.5,
                                    thickness: 0.5,
                                    color: p.line,
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    )
            else
              dms.isEmpty
                  ? SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          '暂无私信对话',
                          style: TextStyle(color: p.text2, fontSize: 15),
                        ),
                      ),
                    )
                  : SliverPadding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPad),
                      sliver: SliverToBoxAdapter(
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (var i = 0; i < dms.length; i++) ...[
                                _DmRow(
                                  thread: dms[i],
                                  onTap: () => _openDm(dms[i]),
                                ),
                                if (i < dms.length - 1)
                                  Divider(
                                    indent: 76,
                                    height: 0.5,
                                    thickness: 0.5,
                                    color: p.line,
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
          ],
        ),
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.group,
    required this.onTap,
    required this.onLongPress,
  });

  final ChatGroup group;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final preview = ChatFormatters.groupPreview(group);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            JinhuanAvatar(
              name: group.name,
              imageUrl: group.avatar,
              size: 48,
              tier: group.pinned ? 3 : 0,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          group.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                      ),
                      if (group.abyss != null)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: p.err.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: p.err.withValues(alpha: 0.32),
                            ),
                          ),
                          child: Text(
                            '修罗',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: p.err,
                            ),
                          ),
                        ),
                      if (group.latestAt != null)
                        Text(
                          _shortTime(group.latestAt!),
                          style: TextStyle(fontSize: 12, color: p.text3),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, color: p.text2),
                        ),
                      ),
                      if (group.muted)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(
                            LucideIcons.bellOff,
                            size: 14,
                            color: p.text3,
                          ),
                        ),
                      if (group.unread > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: group.muted ? p.text3 : p.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            group.unread > 99 ? '99+' : '${group.unread}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DmRow extends StatelessWidget {
  const _DmRow({required this.thread, required this.onTap});

  final DmThread thread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            JinhuanAvatar(
              name: thread.peer.displayName,
              imageUrl: thread.peer.avatar,
              size: 48,
              tier: 0,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          thread.peer.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                      ),
                      Text(
                        _shortTime(thread.lastAt),
                        style: TextStyle(fontSize: 12, color: p.text3),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          thread.lastBody.isNotEmpty
                              ? ChatFormatters.messagePreview(thread.lastBody)
                              : '点击开始对话',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, color: p.text2),
                        ),
                      ),
                      if (thread.unread > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: p.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${thread.unread}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _shortTime(DateTime t) {
  final now = DateTime.now();
  if (now.year == t.year && now.month == t.month && now.day == t.day) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
  return '${t.month}/${t.day}';
}

class _SignInPrompt extends StatelessWidget {
  const _SignInPrompt({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onSignIn,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 46, color: p.text3),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: p.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: p.text2, height: 1.45),
            ),
            const SizedBox(height: 20),
            CupertinoButton.filled(
              borderRadius: BorderRadius.circular(999),
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
              onPressed: onSignIn,
              child: const Text(
                '账号密码登录',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
