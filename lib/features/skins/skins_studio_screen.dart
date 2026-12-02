import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/skin_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/session_repository.dart';

/// Community Skins & Accessories Studio (社区装扮工坊).
///
/// Features:
/// - Pinned live interactive 2-message chat preview stage with Light/Dark toggle
/// - Tab 1: 气泡皮肤 (all 28 built-in skins + community manifest v1 skins w/ D币 unlock)
/// - Tab 2: 头衔与彩虹名 (custom title editor, fancy rainbow toggle, 5-tier badge preview)
/// - Tab 3: 通用饰件 (community accessories toggle & unlock)
class SkinsStudioScreen extends ConsumerStatefulWidget {
  const SkinsStudioScreen({super.key});

  @override
  ConsumerState<SkinsStudioScreen> createState() => _SkinsStudioScreenState();
}

class _SkinsStudioScreenState extends ConsumerState<SkinsStudioScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _titleController;

  bool _previewDark = false;
  String _selectedCategory = '全部';
  int? _previewBadgeTier;
  bool _titleInitialized = false;

  static const List<String> _titlePresets = [
    '摸鱼圣体',
    '梗图收藏家',
    '鱼谷首富',
    '画猜战神',
    '熬夜冠军',
    'Linux.DO',
  ];

  static const Map<String, String> _skinAliases = {
    'sakura': 'petal',
    'pixel': 'bit',
    'neon': 'cyber',
    'cat': 'paw',
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _titleController = TextEditingController();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  String _canonicalSkinId(String id) {
    final lower = id.trim().toLowerCase();
    return _skinAliases[lower] ?? lower;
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

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
    final user = session.currentUser;

    if (!_titleInitialized) {
      _titleController.text = user.deco.title;
      _titleInitialized = true;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('社区装扮工坊'),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: p.goldSoft,
              borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
              border: Border.all(color: p.gold.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.coins, size: 14, color: p.gold),
                const SizedBox(width: 5),
                Text(
                  '${_formatCoins(user.coins)} D币',
                  style: JinhuanTheme.tabular(
                    TextStyle(
                      color: p.gold,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Pinned live interactive chat preview stage
          _buildLivePreviewStage(context, session, user),

          // Category tabs
          Container(
            color: p.surface,
            child: TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: '气泡皮肤'),
                Tab(text: '头衔与彩虹名'),
                Tab(text: '通用饰件'),
              ],
            ),
          ),

          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildBubbleSkinsTab(context, session, user),
                _buildTitleAndFancyTab(context, user),
                _buildAccessoriesTab(context, session, user),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Pinned Live Interactive Chat Preview Stage
  // ---------------------------------------------------------------------------
  Widget _buildLivePreviewStage(
    BuildContext context,
    SessionState session,
    JinhuanUser user,
  ) {
    final outerP = context.jinhuan;
    final previewTheme =
        _previewDark ? JinhuanTheme.deepForest : JinhuanTheme.warmPaper;
    final equippedId = user.deco.bubbleSkin;
    final matchedCommunity = session.skinsCatalog
        .where((s) => s.category == 'community' && s.id == equippedId)
        .firstOrNull;
    final equippedTitle = matchedCommunity?.name ??
        BubbleSkinCatalog.resolve(equippedId).displayName;

    final equippedAccItems = session.skinsCatalog
        .where(
          (s) =>
              s.category == 'accessory' &&
              user.deco.accessories.contains(s.id),
        )
        .toList();
    final cornerBadgeEmoji =
        equippedAccItems.isNotEmpty ? equippedAccItems.first.iconEmoji : null;
    final effectiveTier = _previewBadgeTier ?? user.deco.badgeTier;

    return Container(
      decoration: BoxDecoration(
        color: outerP.bg,
        border: Border(bottom: BorderSide(color: outerP.line, width: 1)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Theme(
        data: previewTheme,
        child: Builder(
          builder: (stageContext) {
            final sp = stageContext.jinhuan;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              decoration: BoxDecoration(
                color: sp.bg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: sp.line, width: 1.2),
                boxShadow: [sp.cardShadow],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Stage header bar
                  Row(
                    children: [
                      Icon(LucideIcons.sparkles, size: 14, color: sp.primary),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '实时群聊预览 · $equippedTitle',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: sp.text2,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () =>
                            setState(() => _previewDark = !_previewDark),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: sp.surface2,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: sp.line),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _previewDark
                                    ? LucideIcons.moon
                                    : LucideIcons.sun,
                                size: 12,
                                color: sp.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _previewDark ? '深林预览' : '宣纸预览',
                                style: TextStyle(
                                  color: sp.text2,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Message 1: AI Huanhuan
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const JinhuanAvatar(
                        name: '欢欢AI',
                        size: 30,
                        tier: 3,
                        badgeEmoji: '🤖',
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const FancyNameText(
                              name: '欢欢AI',
                              title: 'AI 助手',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            const SizedBox(height: 3),
                            const BubbleSkinBox(
                              skinId: 'mint',
                              isMe: false,
                              padding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Text(
                                '换上新皮肤，群里一眼就能认出你！',
                                style: TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Message 2: Current user with live equipped decorations
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (equippedAccItems.isNotEmpty) ...[
                                  for (final acc in equippedAccItems.take(2))
                                    Padding(
                                      padding: const EdgeInsets.only(right: 4),
                                      child: Text(
                                        acc.iconEmoji,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                ],
                                Flexible(
                                  child: FancyNameText(
                                    name: user.displayName,
                                    title: user.deco.title,
                                    fancyName: user.deco.fancyName,
                                    isAdmin: user.isAdmin,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            if (matchedCommunity != null)
                              _CommunitySkinBubblePreview(
                                item: matchedCommunity,
                                text: '摸鱼片刻，尽欢就好 ✨',
                                isMe: true,
                              )
                            else
                              BubbleSkinBox(
                                skinId: equippedId,
                                isMe: true,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 7,
                                ),
                                child: const Text(
                                  '摸鱼片刻，尽欢就好 ✨',
                                  style: TextStyle(fontSize: 12.5),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      JinhuanAvatar(
                        name: user.displayName,
                        imageUrl: user.avatar,
                        size: 34,
                        tier: effectiveTier,
                        isOnline: true,
                        badgeEmoji: cornerBadgeEmoji,
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 1: Bubble Skins (28 Built-in + Community Manifest v1)
  // ---------------------------------------------------------------------------
  Widget _buildBubbleSkinsTab(
    BuildContext context,
    SessionState session,
    JinhuanUser user,
  ) {
    final p = context.jinhuan;
    final catalogByCanonical = <String, CommunitySkinItem>{};
    final communityItems = <CommunitySkinItem>[];

    for (final item in session.skinsCatalog) {
      if (item.category == 'community') {
        communityItems.add(item);
      } else if (item.category == 'builtin') {
        catalogByCanonical[_canonicalSkinId(item.id)] = item;
      }
    }

    final entries = <_StudioSkinEntry>[];

    // Community manifest v1 skins first when viewing 全部 or 社区投稿
    for (final c in communityItems) {
      entries.add(
        _StudioSkinEntry(
          id: c.id,
          displayName: c.name,
          category: '社区投稿',
          description: c.description,
          author: c.author,
          unlocked: c.unlocked,
          priceCoins: c.priceCoins,
          communityItem: c,
        ),
      );
    }

    // All 28 built-in skins from BubbleSkinCatalog
    for (final meta in BubbleSkinCatalog.all) {
      final serverMeta = catalogByCanonical[_canonicalSkinId(meta.id)];
      entries.add(
        _StudioSkinEntry(
          id: serverMeta?.id ?? meta.id,
          canonicalId: meta.id,
          displayName: meta.displayName,
          category: meta.category,
          description: meta.description,
          author: serverMeta?.author ?? '尽欢官方',
          unlocked: serverMeta?.unlocked ?? true,
          priceCoins: serverMeta?.priceCoins ?? 0,
          builtinMeta: meta,
        ),
      );
    }

    final filterCategories = [
      '全部',
      '社区投稿',
      ...BubbleSkinCatalog.categories.where((c) => c != '全部'),
    ];

    final filtered = _selectedCategory == '全部'
        ? entries
        : entries.where((e) => e.category == _selectedCategory).toList();

    final equippedCanonical = _canonicalSkinId(user.deco.bubbleSkin);

    return Column(
      children: [
        // Filter chip bar
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            itemCount: filterCategories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final cat = filterCategories[index];
              final count = cat == '全部'
                  ? entries.length
                  : entries.where((e) => e.category == cat).length;
              return JinhuanTagChip(
                label: cat,
                count: count,
                selected: _selectedCategory == cat,
                compact: true,
                onTap: () => setState(() => _selectedCategory = cat),
              );
            },
          ),
        ),

        // 2-column skin grid
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.9,
            ),
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final entry = filtered[index];
              final isEquipped =
                  _canonicalSkinId(entry.id) == equippedCanonical ||
                  (entry.canonicalId != null &&
                      entry.canonicalId == equippedCanonical);

              return _SkinGridCard(
                entry: entry,
                isEquipped: isEquipped,
                palette: p,
                formatCoins: _formatCoins,
                onAction: () => _handleSkinAction(context, entry, isEquipped),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _handleSkinAction(
    BuildContext context,
    _StudioSkinEntry entry,
    bool isEquipped,
  ) async {
    if (isEquipped) {
      JinhuanToast.show(context, '当前已装备「${entry.displayName}」');
      return;
    }

    final notifier = ref.read(sessionProvider.notifier);
    if (!entry.unlocked) {
      final ok = await notifier.unlockSkin(entry.id);
      if (!context.mounted) return;
      if (!ok) {
        JinhuanToast.show(
          context,
          'D币不足，先去群里抢红包或鱼鱼谷收菜吧！',
          type: JinhuanToastType.warning,
        );
        return;
      }
      await notifier.equipSkin(entry.id);
      if (context.mounted) {
        JinhuanToast.show(
          context,
          '已解锁并装备「${entry.displayName}」✨',
          type: JinhuanToastType.success,
        );
      }
      return;
    }

    await notifier.equipSkin(entry.id);
    if (context.mounted) {
      JinhuanToast.show(
        context,
        '已切换气泡皮肤：${entry.displayName}',
        type: JinhuanToastType.success,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Custom Title, Fancy Rainbow Name & Badge Tier Showcase
  // ---------------------------------------------------------------------------
  Widget _buildTitleAndFancyTab(BuildContext context, JinhuanUser user) {
    final p = context.jinhuan;
    final selectedTier = _previewBadgeTier ?? user.deco.badgeTier;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        // Custom Title card
        JinhuanSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.tag, size: 16, color: p.primary),
                  const SizedBox(width: 7),
                  Text(
                    '自定义称号（最多 8 字）',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _titleController,
                      maxLength: 8,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '输入你的个性称号',
                        suffixIcon: _titleController.text.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _titleController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(LucideIcons.x, size: 15),
                              ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      await ref
                          .read(sessionProvider.notifier)
                          .updateCustomTitle(_titleController.text);
                      if (context.mounted) {
                        JinhuanToast.show(
                          context,
                          _titleController.text.trim().isEmpty
                              ? '已清空称号'
                              : '称号已更新为「${_titleController.text.trim()}」',
                          type: JinhuanToastType.success,
                        );
                      }
                    },
                    child: const Text('保存'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final preset in _titlePresets)
                    JinhuanTagChip(
                      label: preset,
                      compact: true,
                      selected: user.deco.title == preset,
                      onTap: () async {
                        _titleController.text = preset;
                        setState(() {});
                        await ref
                            .read(sessionProvider.notifier)
                            .updateCustomTitle(preset);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Rainbow Fancy Name toggle card
        JinhuanSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: const LinearGradient(
                        colors: JinhuanColors.fancyRainbowLight,
                      ),
                    ),
                    child: const Icon(
                      LucideIcons.sparkles,
                      size: 17,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '炫彩流光昵称',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          'Linux.DO Lv3+ 专享，自动适配浅色与深林对比度',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: p.text3),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: user.deco.fancyName,
                    onChanged: (v) {
                      ref.read(sessionProvider.notifier).toggleFancyName(v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Text(
                      '当前效果：',
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(color: p.text3),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FancyNameText(
                        name: user.displayName,
                        title: user.deco.title,
                        fancyName: user.deco.fancyName,
                        isAdmin: user.isAdmin,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 5-Tier Badge Ring Preview
        JinhuanSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.award, size: 16, color: p.gold),
                  const SizedBox(width: 7),
                  Text(
                    '五阶徽章外圈预览',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const Spacer(),
                  Text(
                    '点击切换上方预览',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: p.text3),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final (tier, label) in const [
                    (1, 'Lv1 铜'),
                    (2, 'Lv2 银'),
                    (3, 'Lv3 金'),
                    (4, 'Lv4 彩'),
                    (5, 'Lv5 传说'),
                  ])
                    GestureDetector(
                      onTap: () => setState(() => _previewBadgeTier = tier),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selectedTier == tier
                              ? p.primarySoft
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selectedTier == tier
                                ? p.primary.withValues(alpha: 0.45)
                                : Colors.transparent,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            JinhuanAvatar(
                              name: user.displayName,
                              size: 40,
                              tier: tier,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: selectedTier == tier
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selectedTier == tier
                                    ? p.primary
                                    : p.text2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 12),
              Text(
                '徽章墙收藏展示',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  JinhuanBadgePill(
                    label: '摸鱼传说',
                    emoji: '👑',
                    rarity: JinhuanBadgeRarity.legend,
                    tier: 5,
                  ),
                  JinhuanBadgePill(
                    label: '猜词神探',
                    emoji: '🎨',
                    rarity: JinhuanBadgeRarity.epic,
                    tier: 4,
                  ),
                  JinhuanBadgePill(
                    label: '鱼谷岛主',
                    emoji: '🐟',
                    rarity: JinhuanBadgeRarity.rare,
                    tier: 3,
                  ),
                  JinhuanBadgePill(
                    label: '热梗达人',
                    emoji: '🔥',
                    rarity: JinhuanBadgeRarity.fun,
                    tier: 2,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Community Accessories
  // ---------------------------------------------------------------------------
  Widget _buildAccessoriesTab(
    BuildContext context,
    SessionState session,
    JinhuanUser user,
  ) {
    final p = context.jinhuan;
    final accessories = session.skinsCatalog
        .where((s) => s.category == 'accessory')
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        for (final item in accessories) ...[
          _buildAccessoryCard(context, item, user),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        JinhuanSurfaceCard(
          color: p.primarySoft.withValues(alpha: 0.45),
          borderColor: p.primary.withValues(alpha: 0.25),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.packageOpen, size: 18, color: p.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '支持社区皮肤包规范 (skins/ Manifest v1)',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: p.primary,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '连接自建或线上尽欢主站后，可自动拉取 /api/community-skins 社区投稿皮肤，支持九宫格 9-Slice 边框与通用挂件槽位。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: p.text2,
                            height: 1.5,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccessoryCard(
    BuildContext context,
    CommunitySkinItem item,
    JinhuanUser user,
  ) {
    final p = context.jinhuan;
    final isEquipped = user.deco.accessories.contains(item.id);
    final colors = item.previewColors.isNotEmpty
        ? item.previewColors.map((c) => Color(c)).toList()
        : [p.primary, p.brandAccent];

    return JinhuanSurfaceCard(
      borderColor: isEquipped ? p.primary.withValues(alpha: 0.55) : p.line,
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors.length >= 2 ? colors : [colors.first, colors.first],
              ),
            ),
            alignment: Alignment.center,
            child: Text(item.iconEmoji, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'by ${item.author}',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: p.text3),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  item.description,
                  maxLines: 2,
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
          if (!item.unlocked)
            FilledButton.tonal(
              onPressed: () async {
                final notifier = ref.read(sessionProvider.notifier);
                final ok = await notifier.unlockSkin(item.id);
                if (!context.mounted) return;
                if (ok) {
                  await notifier.toggleAccessory(item.id);
                  if (context.mounted) {
                    JinhuanToast.show(
                      context,
                      '已解锁并佩戴「${item.name}」',
                      type: JinhuanToastType.success,
                    );
                  }
                } else {
                  JinhuanToast.show(
                    context,
                    'D币不足，需要 ${_formatCoins(item.priceCoins)} D币',
                    type: JinhuanToastType.warning,
                  );
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: p.goldSoft,
                foregroundColor: p.gold,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
              child: Text(
                '${_formatCoins(item.priceCoins)} D',
                style: JinhuanTheme.tabular(
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            )
          else
            FilledButton(
              onPressed: () {
                ref.read(sessionProvider.notifier).toggleAccessory(item.id);
                JinhuanToast.show(
                  context,
                  isEquipped ? '已卸下「${item.name}」' : '已佩戴「${item.name}」',
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: isEquipped ? p.primarySoft : p.primary,
                foregroundColor: isEquipped ? p.primary : p.primaryInk,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(
                isEquipped ? '已佩戴' : '佩戴',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _StudioSkinEntry {
  const _StudioSkinEntry({
    required this.id,
    required this.displayName,
    required this.category,
    required this.description,
    required this.author,
    required this.unlocked,
    required this.priceCoins,
    this.canonicalId,
    this.builtinMeta,
    this.communityItem,
  });

  final String id;
  final String? canonicalId;
  final String displayName;
  final String category;
  final String description;
  final String author;
  final bool unlocked;
  final int priceCoins;
  final BubbleSkinMeta? builtinMeta;
  final CommunitySkinItem? communityItem;
}

class _SkinGridCard extends StatelessWidget {
  const _SkinGridCard({
    required this.entry,
    required this.isEquipped,
    required this.palette,
    required this.formatCoins,
    required this.onAction,
  });

  final _StudioSkinEntry entry;
  final bool isEquipped;
  final JinhuanPalette palette;
  final String Function(int) formatCoins;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return JinhuanSurfaceCard(
      padding: const EdgeInsets.all(11),
      borderColor: isEquipped ? p.primary : p.line,
      onTap: onAction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Category badge + equipped indicator
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: entry.communityItem != null ? p.goldSoft : p.surface2,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  entry.communityItem != null ? '社区 9-Slice' : entry.category,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: entry.communityItem != null ? p.gold : p.text3,
                  ),
                ),
              ),
              const Spacer(),
              if (isEquipped)
                Icon(LucideIcons.circleCheck, size: 16, color: p.primary)
              else if (!entry.unlocked)
                Icon(LucideIcons.lock, size: 14, color: p.gold),
            ],
          ),

          // Mini bubble preview area
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: entry.communityItem != null
                    ? _CommunitySkinBubblePreview(
                        item: entry.communityItem!,
                        text: '尽欢你好!',
                        isMe: false,
                        compact: true,
                      )
                    : BubbleSkinBox(
                        skinId: entry.canonicalId ?? entry.id,
                        isMe: false,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        child: const Text(
                          '尽欢你好!',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ),
            ),
          ),

          // Skin name & description
          Text(
            entry.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 2),
          Text(
            entry.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: p.text3,
                ),
          ),
          const SizedBox(height: 8),

          // Action button
          SizedBox(
            height: 31,
            child: isEquipped
                ? Container(
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius:
                          BorderRadius.circular(JinhuanColors.radiusPill),
                      border: Border.all(
                        color: p.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '已装备 ✓',
                      style: TextStyle(
                        color: p.primary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                : !entry.unlocked
                    ? FilledButton(
                        onPressed: onAction,
                        style: FilledButton.styleFrom(
                          backgroundColor: p.goldSoft,
                          foregroundColor: p.gold,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(
                          '解锁 · ${formatCoins(entry.priceCoins)} D',
                          style: JinhuanTheme.tabular(
                            const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      )
                    : OutlinedButton(
                        onPressed: onAction,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          side: BorderSide(color: p.line),
                        ),
                        child: Text(
                          '使用',
                          style: TextStyle(
                            color: p.text,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

/// Custom renderer for Manifest v1 community bubble skins (`skins/`).
class _CommunitySkinBubblePreview extends StatelessWidget {
  const _CommunitySkinBubblePreview({
    required this.item,
    required this.text,
    required this.isMe,
    this.compact = false,
  });

  final CommunitySkinItem item;
  final String text;
  final bool isMe;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = item.previewColors.isNotEmpty
        ? item.previewColors.map((c) => Color(c)).toList()
        : const [Color(0xFFF3F8EC), Color(0xFFDCEBC8)];
    final border = Color(item.borderColor ?? 0xFF4D8B5F);
    final ink = Color(item.textColor);
    final isWood = item.id.contains('wood');

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 11 : 12,
            vertical: compact ? 7 : 8,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors.length >= 2 ? colors : [colors.first, colors.first],
            ),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(isMe ? 14 : 4),
              topRight: Radius.circular(isMe ? 4 : 14),
              bottomLeft: const Radius.circular(14),
              bottomRight: const Radius.circular(14),
            ),
            border: Border.all(color: border, width: isWood ? 2.2 : 1.6),
            boxShadow: isWood
                ? [BoxShadow(color: border, offset: const Offset(2, 2.5))]
                : [
                    BoxShadow(
                      color: border.withValues(alpha: 0.2),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Text(
            text,
            style: TextStyle(
              color: ink,
              fontSize: compact ? 12 : 12.5,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
        Positioned(
          top: -7,
          right: isMe ? null : -7,
          left: isMe ? -7 : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: colors.first,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: border, width: 1),
            ),
            child: Text(
              item.iconEmoji,
              style: const TextStyle(fontSize: 10.5, height: 1.1),
            ),
          ),
        ),
      ],
    );
  }
}
