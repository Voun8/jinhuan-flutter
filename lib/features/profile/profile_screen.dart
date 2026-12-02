import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_brand.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/session_repository.dart';
import '../skins/skins_studio_screen.dart';
import 'auth_sheet.dart';

/// Profile, Server/Auth Connector, Appearance & Open-Source Settings screen (我的).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _mainUrlCtrl = TextEditingController();
  final _guessUrlCtrl = TextEditingController();
  bool _urlsHydrated = false;
  String? _urlError;

  @override
  void dispose() {
    _mainUrlCtrl.dispose();
    _guessUrlCtrl.dispose();
    super.dispose();
  }

  String _formatCoins(int coins) {
    final s = coins.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final remaining = s.length - i;
      buf.write(s[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buf.write(',');
      }
    }
    return buf.toString();
  }

  bool _isValidServerUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final withScheme =
        (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
            ? trimmed
            : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  Future<void> _saveServerUrls() async {
    final mainRaw = _mainUrlCtrl.text.trim();
    final guessRaw = _guessUrlCtrl.text.trim();

    if (!_isValidServerUrl(mainRaw)) {
      setState(() => _urlError = '主站地址格式无效，请输入如 https://52dmeme.com 或 http://127.0.0.1:8787');
      return;
    }
    if (!_isValidServerUrl(guessRaw)) {
      setState(() => _urlError = '猜词服务地址格式无效，请输入如 http://127.0.0.1:8799');
      return;
    }

    setState(() => _urlError = null);
    await ref.read(sessionProvider.notifier).updateServerUrls(
          mainServerUrl: mainRaw,
          guessServerUrl: guessRaw,
        );
    if (mounted) {
      JinhuanToast.show(
        context,
        '服务器地址已保存',
        type: JinhuanToastType.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
    final user = session.currentUser;
    final themeMode = ref.watch(themeModeProvider);
    final bossKeyActive = ref.watch(bossKeyProvider);

    if (!_urlsHydrated) {
      _mainUrlCtrl.text = session.mainServerUrl;
      _guessUrlCtrl.text = session.guessServerUrl;
      _urlsHydrated = true;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
          IconButton(
            tooltip: '老板键 · 飞书伪装',
            onPressed: () => ref.read(bossKeyProvider.notifier).toggle(),
            icon: Icon(
              LucideIcons.briefcase,
              size: 20,
              color: bossKeyActive ? p.primary : p.text2,
            ),
          ),
          IconButton(
            tooltip: '编辑资料',
            onPressed: () => _showEditProfileSheet(context, user),
            icon: const Icon(LucideIcons.pencilLine, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // 1. Hero Identity Card
          _buildHeroIdentityCard(context, session, user),
          const SizedBox(height: 14),

          // 2. Prominent Skins Studio Entry Card
          _buildSkinsStudioBanner(context, session, user),
          const SizedBox(height: 18),

          // 3. Connection Mode & Server Connector
          const JinhuanSectionHeader(
            title: '连接模式与站点配置',
            subtitle: '开箱即玩离线演示，或一键直连自建 / 线上尽欢实例',
            icon: LucideIcons.server,
            padding: EdgeInsets.fromLTRB(2, 0, 2, 10),
          ),
          _buildServerConnectorCard(context, session),
          const SizedBox(height: 18),

          // 4. Appearance & Comfort Settings
          const JinhuanSectionHeader(
            title: '外观与摸鱼护盾',
            subtitle: '宣纸浅色、深林暗色与一键飞书文档伪装',
            icon: LucideIcons.palette,
            padding: EdgeInsets.fromLTRB(2, 0, 2, 10),
          ),
          _buildAppearanceCard(context, themeMode, bossKeyActive),
          const SizedBox(height: 18),

          // 5. About Open-Source Repos
          const JinhuanSectionHeader(
            title: '关于尽欢开源生态',
            icon: LucideIcons.codeXml,
            padding: EdgeInsets.fromLTRB(2, 0, 2, 10),
          ),
          _buildAboutCard(context),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Hero Identity Card
  // ---------------------------------------------------------------------------
  Widget _buildHeroIdentityCard(
    BuildContext context,
    SessionState session,
    JinhuanUser user,
  ) {
    final p = context.jinhuan;
    final equippedSkinId = user.deco.bubbleSkin;
    final skinName = session.skinsCatalog
            .where((s) => s.id == equippedSkinId)
            .firstOrNull
            ?.name ??
        BubbleSkinCatalog.resolve(equippedSkinId).displayName;

    final equippedAccEmojis = session.skinsCatalog
        .where(
          (s) =>
              s.category == 'accessory' &&
              user.deco.accessories.contains(s.id),
        )
        .map((s) => s.iconEmoji)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line, width: 1),
        boxShadow: [p.cardShadow],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Soft pine-paper tinted identity header
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: p.isDark
                    ? [
                        JinhuanColors.darkPrimarySoft,
                        p.surface,
                      ]
                    : [
                        JinhuanColors.lightPrimarySoft.withValues(alpha: 0.72),
                        p.surface,
                      ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    JinhuanAvatar(
                      name: user.displayName,
                      imageUrl: user.avatar,
                      size: 64,
                      tier: user.deco.badgeTier,
                      isOnline: true,
                      badgeEmoji: equippedAccEmojis.isNotEmpty
                          ? equippedAccEmojis.first
                          : null,
                      onTap: () => _openSkinsStudio(context),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FancyNameText(
                            name: user.displayName,
                            title: user.deco.title,
                            fancyName: user.deco.fancyName,
                            isAdmin: user.isAdmin,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '@${user.username}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: p.text3),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: p.primarySoft,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: p.primary.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  'Linux.DO Lv${user.trustLevel}',
                                  style: TextStyle(
                                    color: p.primary,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: session.isDemoMode
                                      ? p.surface2
                                      : p.okSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  session.isDemoMode ? '离线演示' : '已连站点',
                                  style: TextStyle(
                                    color: session.isDemoMode ? p.text3 : p.ok,
                                    fontSize: 10.5,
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
                const SizedBox(height: 12),
                Text(
                  user.bio.isEmpty ? '摸鱼片刻，尽欢就好。' : user.bio,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: p.text2,
                      ),
                ),
                const SizedBox(height: 12),
                // D-Coin Wallet + Community Stats Strip
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.goldSoft,
                          borderRadius:
                              BorderRadius.circular(JinhuanColors.radiusPill),
                          border: Border.all(
                            color: p.gold.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.coins, size: 15, color: p.gold),
                            const SizedBox(width: 6),
                            Text(
                              '${_formatCoins(user.coins)} D币',
                              style: JinhuanTheme.tabular(
                                TextStyle(
                                  color: p.gold,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _miniStat(context, '发图', user.postsCount),
                          const SizedBox(width: 14),
                          _miniStat(context, '回应', user.repliesCount),
                          const SizedBox(width: 14),
                          _miniStat(context, '评论', user.commentsCount),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Live Equipped Chat Bubble Preview Strip
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(
              color: p.bg.withValues(alpha: 0.55),
              border: Border(top: BorderSide(color: p.line, width: 1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.messageCircleHeart,
                        size: 14, color: p.primary),
                    const SizedBox(width: 6),
                    Text(
                      '当前装备气泡 · $skinName',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: p.text2,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const Spacer(),
                    if (equippedAccEmojis.isNotEmpty)
                      Text(
                        '饰件 ${equippedAccEmojis.join(' ')}',
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: p.text3),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: BubbleSkinBox(
                    skinId: equippedSkinId,
                    isMe: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    child: const Text(
                      '把有趣的图，留给有趣的人 ✨',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(BuildContext context, String label, int value) {
    final p = context.jinhuan;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$value',
          style: JinhuanTheme.tabular(
            TextStyle(
              color: p.text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          label,
          style: TextStyle(color: p.text3, fontSize: 10.5),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Prominent Community Skins Studio Entry Card
  // ---------------------------------------------------------------------------
  Widget _buildSkinsStudioBanner(
    BuildContext context,
    SessionState session,
    JinhuanUser user,
  ) {
    final p = context.jinhuan;
    final swatchSkins = const ['pine', 'jelly', 'galaxy', 'aurora'];

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openSkinsStudio(context),
        borderRadius: BorderRadius.circular(18),
        child: Ink(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: p.isDark
                ? const [Color(0xFF214234), Color(0xFF1A2F26)]
                : const [Color(0xFF1F6B4F), Color(0xFF2D8664)],
          ),
          border: Border.all(
            color: JinhuanColors.brandAccent.withValues(alpha: 0.4),
            width: 1.2,
          ),
          boxShadow: [p.cardShadow],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: JinhuanColors.brandAccent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '28+ 皮肤',
                          style: TextStyle(
                            color: JinhuanColors.lightText,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Flexible(
                        child: Text(
                          '社区装扮工坊',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '自由切换内置气泡、社区 9-Slice 皮肤、个性称号、炫彩昵称与通用饰件，实时同步群聊！',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final sid in swatchSkins) ...[
                        _skinSwatchDot(sid),
                        const SizedBox(width: 6),
                      ],
                      const SizedBox(width: 4),
                      Text(
                        '立即定制 →',
                        style: TextStyle(
                          color: JinhuanColors.brandAccent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.22),
                ),
              ),
              child: const Icon(
                LucideIcons.sparkles,
                color: JinhuanColors.brandAccent,
                size: 22,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _skinSwatchDot(String skinId) {
    final meta = BubbleSkinCatalog.resolve(skinId);
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: meta.previewColors),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.8),
          width: 1.4,
        ),
      ),
    );
  }

  void _openSkinsStudio(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SkinsStudioScreen(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Connection Mode & Server Connector Card
  // ---------------------------------------------------------------------------
  Widget _buildServerConnectorCard(
    BuildContext context,
    SessionState session,
  ) {
    final p = context.jinhuan;

    return JinhuanSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Segmented Demo / Live toggle
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: p.surface2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _modeSegment(
                    context: context,
                    label: '演示模式 (Demo)',
                    icon: LucideIcons.sparkles,
                    selected: session.isDemoMode,
                    onTap: () => ref
                        .read(sessionProvider.notifier)
                        .switchConnectionMode(ConnectionMode.demo),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _modeSegment(
                    context: context,
                    label: '连接自建/线上站点',
                    icon: LucideIcons.globe,
                    selected: !session.isDemoMode,
                    onTap: () => ref
                        .read(sessionProvider.notifier)
                        .switchConnectionMode(ConnectionMode.live),
                  ),
                ),
              ],
            ),
          ),

          if (session.errorMessage != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: p.errSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                session.errorMessage!,
                style: TextStyle(
                  color: p.err,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ] else if (session.statusMessage != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: p.primarySoft.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                session.statusMessage!,
                style: TextStyle(
                  color: p.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],

          const SizedBox(height: 12),
          // Quick presets
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                JinhuanTagChip(
                  label: '官方主站 52dmeme.com',
                  compact: true,
                  icon: LucideIcons.globe,
                  onTap: () {
                    _mainUrlCtrl.text = AppPreferencesState.defaultMainServerUrl;
                    setState(() => _urlError = null);
                  },
                ),
                const SizedBox(width: 6),
                JinhuanTagChip(
                  label: '本地主站 :8787',
                  compact: true,
                  icon: LucideIcons.laptop,
                  onTap: () {
                    _mainUrlCtrl.text = AppPreferencesState.localMainServerUrl;
                    _guessUrlCtrl.text =
                        AppPreferencesState.defaultGuessServerUrl;
                    setState(() => _urlError = null);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _mainUrlCtrl,
            keyboardType: TextInputType.url,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
            decoration: const InputDecoration(
              labelText: '尽欢主站 URL (jinhuan)',
              hintText: 'https://52dmeme.com',
              prefixIcon: Icon(LucideIcons.house, size: 16),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _guessUrlCtrl,
            keyboardType: TextInputType.url,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
            decoration: const InputDecoration(
              labelText: '画猜服务 URL (jinhuan-guess)',
              hintText: 'http://127.0.0.1:8799',
              prefixIcon: Icon(LucideIcons.gamepad2, size: 16),
            ),
          ),
          if (_urlError != null) ...[
            const SizedBox(height: 6),
            Text(
              _urlError!,
              style: TextStyle(color: p.err, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saveServerUrls,
                  icon: const Icon(LucideIcons.save, size: 15),
                  label: const Text('保存地址'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showJinhuanAuthSheet(context),
                  icon: const Icon(LucideIcons.keyRound, size: 15),
                  label: const Text('登录与认证'),
                ),
              ),
            ],
          ),

          if (!session.isDemoMode) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: session.isBusy
                        ? null
                        : () =>
                            ref.read(sessionProvider.notifier).probeLiveServer(),
                    icon: session.isBusy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.refreshCw, size: 14),
                    label: const Text('探测服务器连通性'),
                  ),
                ),
                if (session.isLoggedIn)
                  TextButton.icon(
                    onPressed: () =>
                        ref.read(sessionProvider.notifier).logout(),
                    style: TextButton.styleFrom(foregroundColor: p.err),
                    icon: const Icon(LucideIcons.logOut, size: 14),
                    label: const Text('退出登录'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _modeSegment({
    required BuildContext context,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? p.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: selected ? Border.all(color: p.line) : null,
          boxShadow: selected ? [p.cardShadow] : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? p.primary : p.text3,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? p.primary : p.text2,
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Appearance & Boss Key Settings Card
  // ---------------------------------------------------------------------------
  Widget _buildAppearanceCard(
    BuildContext context,
    ThemeMode themeMode,
    bool bossKeyActive,
  ) {
    final p = context.jinhuan;

    return JinhuanSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('主题色板', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _themeOption(
                  context: context,
                  label: '浅色宣纸',
                  icon: LucideIcons.sun,
                  selected: themeMode == ThemeMode.light,
                  onTap: () => ref
                      .read(themeModeProvider.notifier)
                      .setThemeMode(ThemeMode.light),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _themeOption(
                  context: context,
                  label: '深林暗色',
                  icon: LucideIcons.moon,
                  selected: themeMode == ThemeMode.dark,
                  onTap: () => ref
                      .read(themeModeProvider.notifier)
                      .setThemeMode(ThemeMode.dark),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _themeOption(
                  context: context,
                  label: '跟随系统',
                  icon: LucideIcons.smartphone,
                  selected: themeMode == ThemeMode.system,
                  onTap: () => ref
                      .read(themeModeProvider.notifier)
                      .setThemeMode(ThemeMode.system),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 12),

          // Boss Key toggle
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF3370FF).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.fileSpreadsheet,
                  size: 19,
                  color: Color(0xFF3370FF),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '老板键 · 飞书项目周报伪装',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '开启后秒切仿飞书 Q4 工作周报页面，双击屏幕或点击右上角 v2.4 即可无痕回到尽欢。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: p.text3,
                            height: 1.4,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Switch.adaptive(
                value: bossKeyActive,
                onChanged: (v) =>
                    ref.read(bossKeyProvider.notifier).setEnabled(v),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _themeOption({
    required BuildContext context,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final p = context.jinhuan;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? p.primarySoft : p.surface2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? p.primary.withValues(alpha: 0.55) : p.line,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: selected ? p.primary : p.text2),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? p.primary : p.text2,
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 5. About Open-Source Repos Card
  // ---------------------------------------------------------------------------
  Widget _buildAboutCard(BuildContext context) {
    final p = context.jinhuan;
    return JinhuanSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const JinhuanBrandLockup(
            logoSize: 28,
            wordmarkHeight: 22,
            showSlogan: true,
          ),
          const SizedBox(height: 12),
          Text(
            '尽欢移动客户端基于 Flutter 构建，完整兼容社区开源主站与实时猜画服务，欢迎部署自建实例或投稿社区气泡皮肤。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: p.text2,
                  height: 1.55,
                ),
          ),
          const SizedBox(height: 12),
          _repoRow(
            context,
            repo: 'kourou25/jinhuan',
            desc: '主站图廊 · 群聊红包 · 鱼鱼谷 · 社区皮肤',
            url: 'https://github.com/kourou25/jinhuan',
          ),
          const SizedBox(height: 8),
          _repoRow(
            context,
            repo: 'kourou25/jinhuan-guess',
            desc: '普通猜词 · 卧底画家 · WebSocket 实时协作',
            url: 'https://github.com/kourou25/jinhuan-guess',
          ),
        ],
      ),
    );
  }

  Widget _repoRow(
    BuildContext context, {
    required String repo,
    required String desc,
    required String url,
  }) {
    final p = context.jinhuan;
    return InkWell(
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: url));
        if (context.mounted) {
          JinhuanToast.show(
            context,
            '已复制仓库地址：$repo',
            type: JinhuanToastType.success,
          );
        }
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: p.surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.line),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.gitBranch, size: 15, color: p.primary),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    repo,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                    ),
                  ),
                  Text(
                    desc,
                    style: TextStyle(color: p.text3, fontSize: 11),
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.copy, size: 14, color: p.text3),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Edit Profile Bottom Sheet
  // ---------------------------------------------------------------------------
  Future<void> _showEditProfileSheet(
    BuildContext context,
    JinhuanUser user,
  ) async {
    final nickCtrl = TextEditingController(text: user.name);
    final bioCtrl = TextEditingController(text: user.bio);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            6,
            20,
            MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '编辑个人资料',
                style: Theme.of(sheetCtx).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nickCtrl,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: '展示昵称',
                  prefixIcon: Icon(LucideIcons.user, size: 16),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: bioCtrl,
                maxLength: 80,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '个人签名',
                  hintText: '摸鱼片刻，尽欢就好。',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: () async {
                  await ref.read(sessionProvider.notifier).updateProfile(
                        name: nickCtrl.text.trim(),
                        bio: bioCtrl.text.trim(),
                      );
                  if (sheetCtx.mounted) {
                    Navigator.of(sheetCtx).pop();
                  }
                  if (context.mounted) {
                    JinhuanToast.show(
                      context,
                      '个人资料已保存',
                      type: JinhuanToastType.success,
                    );
                  }
                },
                child: const Text('保存修改'),
              ),
            ],
          ),
        );
      },
    );
    nickCtrl.dispose();
    bioCtrl.dispose();
  }
}
