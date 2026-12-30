import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/update/app_update_dialog.dart';
import '../../core/update/app_update_service.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_motion.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/session_repository.dart';
import '../bili/bili_downloader_screen.dart';
import '../chat/chat_favorites_sheet.dart';
import '../draw/draw_screen.dart';
import '../skins/skins_studio_screen.dart';
import 'auth_sheet.dart';
import 'login_password_sheet.dart';

/// Pure Apple iOS Settings (`insetGrouped`) Profile screen.
///
/// Connects seamlessly to `https://52dmeme.com` with zero Demo/Mock clutter or
/// server URL configuration forms.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
    final user = session.currentUser;
    final themeMode = ref.watch(themeModeProvider);
    final skinMeta = BubbleSkinCatalog.resolve(user.deco.bubbleSkin);
    final communityBubbleName = user.deco.communityBubble?.isNotEmpty == true
        ? session.skinsCatalog
                  .where((item) => item.id == user.deco.communityBubble)
                  .firstOrNull
                  ?.name ??
              user.deco.communityBubble!
        : skinMeta.displayName;
    final runtimeInfo = ref.watch(appRuntimeInfoProvider).asData?.value;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 96;

    return Scaffold(
      backgroundColor: p.bg,
      body: RefreshIndicator(
        color: p.primary,
        edgeOffset: MediaQuery.paddingOf(context).top + 56,
        onRefresh: () => ref.read(sessionProvider.notifier).refreshSession(),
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
                '我的',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: p.text,
                ),
              ),
              actions: [
                if (session.isLoggedIn)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: LiquidGlassIconButton(
                      icon: CupertinoIcons.pencil,
                      size: 36,
                      iconSize: 17,
                      onPressed: () => _showEditProfileSheet(context, ref),
                    ),
                  ),
              ],
            ),

            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
              sliver: SliverList.list(
                children: [
                  // 1. Clean Apple Identity Card
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: session.isLoggedIn
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  JinhuanAvatar(
                                    name: user.displayName,
                                    imageUrl: user.avatar,
                                    size: 62,
                                    tier: user.deco.badgeTier,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          user.displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w700,
                                            color: p.text,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '@${user.username} · Lv${user.trustLevel}',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            color: p.text2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (user.bio.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(
                                  user.bio,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: p.text2,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [p.primarySoft, p.goldSoft],
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                  ),
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(color: p.line),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      'D币余额',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                        color: p.text2,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerRight,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerRight,
                                          child: Text(
                                            '${_formatCoins(user.coins)} D币',
                                            maxLines: 1,
                                            style: JinhuanTheme.tabular(
                                              TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w700,
                                                color: p.primary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  _StatCell(
                                    value: '${user.postsCount}',
                                    label: '发图',
                                  ),
                                  _StatCell(
                                    value: '${user.repliesCount}',
                                    label: '回应',
                                  ),
                                  _StatCell(
                                    value: '${user.commentsCount}',
                                    label: '评论',
                                  ),
                                ],
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              const SizedBox(height: 6),
                              Icon(
                                CupertinoIcons.person_crop_circle,
                                size: 54,
                                color: p.text3,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '登录尽欢',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: p.text,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '同步 52dmeme.com 图廊、群聊、装扮与 D币钱包',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: p.text2,
                                ),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                child: CupertinoButton.filled(
                                  borderRadius: BorderRadius.circular(14),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  onPressed: () =>
                                      showJinhuanAuthSheet(context),
                                  child: const Text(
                                    '账号密码登录',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),

                  const SizedBox(height: 14),

                  // 2. 高频 2×2 宫格入口（猜词 / 社区装扮工坊 / 抽一下 / 消息收藏）
                  Row(
                    children: [
                      Expanded(
                        child: _ProfileQuickTile(
                          title: '猜词',
                          subtitle: '实时猜词 / 卧底画板',
                          icon: CupertinoIcons.sparkles,
                          featured: true,
                          onTap: () => context.push(JinhuanRoutes.guess),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ProfileQuickTile(
                          title: '社区装扮工坊',
                          subtitle: communityBubbleName,
                          icon: CupertinoIcons.paintbrush_fill,
                          onTap: () =>
                              Navigator.of(context, rootNavigator: true).push(
                                CupertinoPageRoute<void>(
                                  builder: (_) => const SkinsStudioScreen(),
                                ),
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _ProfileQuickTile(
                          title: '抽一下 · 典藏抽卡',
                          subtitle: '开包 / 图鉴',
                          icon: CupertinoIcons.collections_solid,
                          onTap: () => DrawScreen.open(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ProfileQuickTile(
                          title: '消息收藏',
                          subtitle: session.isLoggedIn ? '群聊书签' : '登录后同步',
                          icon: CupertinoIcons.bookmark_fill,
                          onTap: () {
                            if (session.isLoggedIn) {
                              showChatFavoritesSheet(context);
                            } else {
                              showJinhuanAuthSheet(context);
                            }
                          },
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // 3. 社区新板块与工具入口
                  _SettingsGroup(
                    children: [
                      if (!user.newbie) ...[
                        _SettingsRow(
                          icon: CupertinoIcons.paperplane_fill,
                          iconBg: const Color(0xFF2F80ED),
                          title: '漂流瓶',
                          trailingText: '扔瓶子 / 捞瓶子',
                          onTap: () => context.push('/bottles'),
                        ),
                        _SettingsRow(
                          icon: CupertinoIcons.hammer_fill,
                          iconBg: const Color(0xFF5856D6),
                          title: '社区共建',
                          trailingText: '路线图 / 展厅 / 宣传',
                          onTap: () => context.push('/road'),
                        ),
                      ],
                      if (user.autumnAccess)
                        _SettingsRow(
                          icon: CupertinoIcons.wind,
                          iconBg: const Color(0xFFB7791F),
                          title: '死如秋叶',
                          trailingText: user.missGifts > 0
                              ? '未读礼物 ${user.missGifts}'
                              : '好久不见 / 跃进',
                          onTap: () => context.push('/autumn'),
                        ),
                      _SettingsRow(
                        icon: CupertinoIcons.play_rectangle_fill,
                        iconBg: const Color(0xFFFB7299),
                        title: 'B站视频下载',
                        trailingText: 'BV / 课程解析',
                        onTap: () => BiliDownloaderScreen.open(context),
                      ),
                      if (session.isLoggedIn)
                        _SettingsRow(
                          icon: CupertinoIcons.lock_shield_fill,
                          iconBg: const Color(0xFF0A84FF),
                          title: '登录名与密码设置',
                          trailingText: '客户端直连登录',
                          onTap: () => showLoginPasswordSheet(context),
                        ),
                      _SettingsRow(
                        icon: CupertinoIcons.person_badge_plus,
                        iconBg: const Color(0xFF007AFF),
                        title: session.isLoggedIn ? '切换账号' : '账号密码 / Cookie 登录',
                        onTap: () => showJinhuanAuthSheet(context),
                      ),
                      _SettingsRow(
                        icon: CupertinoIcons.arrow_2_circlepath_circle_fill,
                        iconBg: const Color(0xFF34C759),
                        title: '检查更新',
                        trailingText:
                            runtimeInfo?.displayLabel ?? 'v0.2.23 (25)',
                        onTap: () => runManualUpdateCheck(context, ref),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // 3. Appearance (Theme)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '外观',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: p.text2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        LiquidGlassSegmentedControl<ThemeMode>(
                          selected: themeMode,
                          onChanged: (m) => ref
                              .read(themeModeProvider.notifier)
                              .setThemeMode(m),
                          segments: const [
                            LiquidGlassSegment(
                              value: ThemeMode.light,
                              label: '浅色',
                            ),
                            LiquidGlassSegment(
                              value: ThemeMode.dark,
                              label: '深色',
                            ),
                            LiquidGlassSegment(
                              value: ThemeMode.system,
                              label: '跟随系统',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  if (session.isLoggedIn) ...[
                    const SizedBox(height: 20),
                    _SettingsGroup(
                      children: [
                        _SettingsRow(
                          icon: CupertinoIcons.square_arrow_right,
                          iconBg: const Color(0xFFFF3B30),
                          title: '退出登录',
                          destructive: true,
                          showChevron: false,
                          onTap: () =>
                              ref.read(sessionProvider.notifier).logout(),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      '尽欢 · 52dmeme.com',
                      style: TextStyle(fontSize: 12.5, color: p.text3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatCoins(int coins) {
    final s = coins.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      if (i > 0 && posFromEnd % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  void _showEditProfileSheet(BuildContext context, WidgetRef ref) {
    final user = ref.read(sessionProvider).currentUser;
    final nickCtrl = TextEditingController(text: user.name);
    final bioCtrl = TextEditingController(text: user.bio);
    showJinhuanSheet<void>(
      context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) {
        final p = ctx.jinhuan;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '编辑资料',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nickCtrl,
                decoration: const InputDecoration(hintText: '昵称'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bioCtrl,
                maxLines: 2,
                decoration: const InputDecoration(hintText: '个人简介'),
              ),
              const SizedBox(height: 18),
              CupertinoButton.filled(
                borderRadius: BorderRadius.circular(14),
                onPressed: () {
                  ref
                      .read(sessionProvider.notifier)
                      .updateProfile(nick: nickCtrl.text, bio: bioCtrl.text);
                  Navigator.of(ctx).pop();
                },
                child: const Text('保存'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: JinhuanTheme.tabular(
              TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.text,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11.5, color: p.text3)),
        ],
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(indent: 56, height: 0.5, thickness: 0.5, color: p.line),
          ],
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.iconBg,
    required this.title,
    this.trailingText,
    this.destructive = false,
    this.showChevron = true,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final String title;
  final String? trailingText;
  final bool destructive;
  final bool showChevron;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 17, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  color: destructive ? const Color(0xFFFF3B30) : p.text,
                ),
              ),
            ),
            if (trailingText != null)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  trailingText!,
                  style: TextStyle(fontSize: 14, color: p.text3),
                ),
              ),
            if (showChevron)
              Icon(CupertinoIcons.chevron_forward, size: 16, color: p.text3),
          ],
        ),
      ),
    );
  }
}

/// 个人中心高频 2×2 宫格入口卡片（猜词 / 装扮工坊 / 抽一下 / 收藏）。
class _ProfileQuickTile extends StatelessWidget {
  const _ProfileQuickTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.featured = false,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool featured;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final radius = BorderRadius.circular(16);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            gradient: featured
                ? LinearGradient(
                    colors: [p.primarySoft, p.surface],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: featured ? null : p.surface,
            borderRadius: radius,
            border: Border.all(
              color: featured ? p.primary.withValues(alpha: 0.28) : p.line,
            ),
            boxShadow: [p.cardShadow],
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: featured ? p.primary : p.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 17,
                  color: featured ? p.primaryInk : p.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: p.text3,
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
