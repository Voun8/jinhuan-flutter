import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/skin_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/session_repository.dart';
import '../chat/chat_message_skin.dart';

const _communityPartMeta = <(String kind, String label)>[
  ('bubble', '气泡'),
  ('frame', '头像框'),
  ('title', '头衔'),
  ('badge', '徽章'),
  ('reply', '回应'),
];

/// 社区装扮工坊：支持内置气泡、社区 5 类远程装扮独立装备/卸下与增量热更新、头衔与炫彩昵称。
class SkinsStudioScreen extends ConsumerStatefulWidget {
  const SkinsStudioScreen({super.key});

  @override
  ConsumerState<SkinsStudioScreen> createState() => _SkinsStudioScreenState();
}

class _SkinsStudioScreenState extends ConsumerState<SkinsStudioScreen> {
  final _titleController = TextEditingController();
  bool _previewDark = false;
  int _activeTab = 0;
  String _selectedCategory = '全部';
  String _selectedCommunityPart = 'all';
  bool _titleInitialized = false;
  bool _syncingSkins = false;

  static const _titlePresets = [
    '摸鱼圣体',
    '梗图收藏家',
    '画猜战神',
    '熬夜冠军',
    'Linux.DO',
  ];

  @override
  void initState() {
    super.initState();
    // 进入工坊时自动对比 `/api/community-skins/status` 增量检查社区装扮目录热更新。
    Future<void>.microtask(_checkCommunitySkinsUpdate);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _checkCommunitySkinsUpdate({bool force = false}) async {
    if (_syncingSkins) return;
    setState(() => _syncingSkins = true);
    try {
      final changed = await ref
          .read(sessionProvider.notifier)
          .syncCommunitySkins(force: force);
      if (mounted && force) {
        JinhuanToast.show(context, changed ? '社区装扮目录已更新' : '社区装扮已是最新');
      }
    } finally {
      if (mounted) setState(() => _syncingSkins = false);
    }
  }

  Future<void> _toggleCommunityPart(
    CommunitySkinItem item,
    String kind,
    String label,
    bool currentlyEquipped,
  ) async {
    final ok = await ref
        .read(sessionProvider.notifier)
        .setCommunitySkinPart(
          kind: kind,
          skinId: currentlyEquipped ? null : item.id,
        );
    if (!mounted) return;
    if (ok) {
      JinhuanToast.show(
        context,
        currentlyEquipped ? '已卸下「${item.name} · $label」' : '已装备「${item.name} · $label」',
      );
    } else {
      final err = ref.read(sessionProvider).errorMessage;
      JinhuanToast.show(context, err ?? '装扮保存失败');
    }
  }

  Future<void> _toggleCommunityPack(
    CommunitySkinItem item,
    bool allEquipped,
  ) async {
    final ok = await ref
        .read(sessionProvider.notifier)
        .toggleCommunitySkinPack(item, equip: !allEquipped);
    if (!mounted) return;
    if (ok) {
      JinhuanToast.show(
        context,
        allEquipped ? '已卸下「${item.name}」' : '已应用「${item.name}」',
      );
    } else {
      final err = ref.read(sessionProvider).errorMessage;
      JinhuanToast.show(context, err ?? '装扮保存失败');
    }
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
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          '社区装扮工坊',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: p.text,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              onPressed: () => setState(() => _previewDark = !_previewDark),
              child: Text(
                _previewDark ? '预览：深色' : '预览：浅色',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: p.primary,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: _LiveChatPreviewCard(
              user: user,
              previewDark: _previewDark,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: LiquidGlassSegmentedControl<int>(
              selected: _activeTab,
              onChanged: (v) => setState(() => _activeTab = v),
              segments: const [
                LiquidGlassSegment(value: 0, label: '气泡皮肤'),
                LiquidGlassSegment(value: 1, label: '社区投稿'),
                LiquidGlassSegment(value: 2, label: '头衔昵称'),
              ],
            ),
          ),
          Expanded(
            child: switch (_activeTab) {
              0 => _buildBuiltinSkinsTab(context, user),
              1 => _buildCommunityPacksTab(context, session, user),
              _ => _buildTitleTab(context, user),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBuiltinSkinsTab(BuildContext context, JinhuanUser user) {
    final p = context.jinhuan;
    final categories = <String>{
      '全部',
      for (final s in BubbleSkinCatalog.all) s.category,
    }.toList();

    final filtered = _selectedCategory == '全部'
        ? BubbleSkinCatalog.all
        : BubbleSkinCatalog.all
            .where((s) => s.category == _selectedCategory)
            .toList();

    final hasCommunityBubble = user.deco.communityBubble?.isNotEmpty == true;
    final equipped = BubbleSkinCatalog.resolve(user.deco.bubbleSkin).id;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final cat = categories[i];
                final active = cat == _selectedCategory;
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = cat),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: active ? p.primary : p.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      cat,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active ? p.primaryInk : p.text2,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            MediaQuery.paddingOf(context).bottom + 24,
          ),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.05,
            ),
            delegate: SliverChildBuilderDelegate(
              (ctx, i) {
                final skin = filtered[i];
                final isEquipped = !hasCommunityBubble && skin.id == equipped;
                return _BuiltinSkinTile(
                  skin: skin,
                  isEquipped: isEquipped,
                  onTap: () {
                    ref.read(sessionProvider.notifier).equipSkin(skin.id);
                    JinhuanToast.show(context, '已装备「${skin.displayName}」');
                  },
                );
              },
              childCount: filtered.length,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCommunityPacksTab(
    BuildContext context,
    SessionState session,
    JinhuanUser user,
  ) {
    final p = context.jinhuan;
    final api = ref.watch(jinhuanApiClientProvider);
    final allItems = session.skinsCatalog;

    if (allItems.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.sparkles, size: 42, color: p.text3),
              const SizedBox(height: 12),
              Text(
                _syncingSkins ? '正在同步社区投稿装扮…' : '暂无已加载的社区投稿装扮',
                style: TextStyle(fontSize: 15, color: p.text2),
              ),
              const SizedBox(height: 14),
              CupertinoButton.filled(
                borderRadius: BorderRadius.circular(999),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 10,
                ),
                onPressed: _syncingSkins
                    ? null
                    : () => _checkCommunitySkinsUpdate(force: true),
                child: const Text('刷新社区装扮'),
              ),
            ],
          ),
        ),
      );
    }

    final filteredItems = _selectedCommunityPart == 'all'
        ? allItems
        : allItems
            .where((item) => item.components.containsKey(_selectedCommunityPart))
            .toList();

    final equippedSlots = <(String kind, String label, String id)>[
      for (final (kind, label) in _communityPartMeta)
        if (user.deco.communityPart(kind) case final String id
            when id.isNotEmpty)
          (kind, label, id),
    ];
    final catalogMap = ref.watch(communitySkinsByIdProvider);

    return RefreshIndicator(
      color: p.primary,
      onRefresh: () => _checkCommunitySkinsUpdate(force: true),
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final (key, label) in [
                    ('all', '全部 (${allItems.length})'),
                    for (final (kind, name) in _communityPartMeta)
                      (kind, name),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () =>
                            setState(() => _selectedCommunityPart = key),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedCommunityPart == key
                                ? p.primary
                                : p.surface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: _selectedCommunityPart == key
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: _selectedCommunityPart == key
                                  ? p.primaryInk
                                  : p.text2,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (equippedSlots.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '已装备的社区装扮槽位（点按可卸下）',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.text2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final (kind, label, id) in equippedSlots)
                            ActionChip(
                              label: Text(
                                '$label：${catalogMap[id]?.name ?? id} ×',
                                style: TextStyle(fontSize: 12, color: p.text),
                              ),
                              backgroundColor: p.surface2,
                              side: BorderSide.none,
                              onPressed: () {
                                ref
                                    .read(sessionProvider.notifier)
                                    .setCommunitySkinPart(
                                      kind: kind,
                                      skinId: null,
                                    );
                                JinhuanToast.show(context, '已卸下社区$label');
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              10,
              16,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            sliver: SliverList.separated(
              itemCount: filteredItems.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final item = filteredItems[i];
                final itemParts = [
                  for (final (kind, label) in _communityPartMeta)
                    if (item.components.containsKey(kind)) (kind, label),
                ];
                final equippedCount = itemParts
                    .where((part) => user.deco.communityPart(part.$1) == item.id)
                    .length;
                final allEquipped =
                    itemParts.isNotEmpty && equippedCount == itemParts.length;
                final previewUrl =
                    item.components['frame']?.imageUrlFor(api.serverOrigin) ??
                    item.components['badge']?.imageUrlFor(api.serverOrigin) ??
                    item.components['bubble']?.imageUrlFor(api.serverOrigin) ??
                    item.components['title']?.imageUrlFor(api.serverOrigin);

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: equippedCount > 0
                        ? Border.all(
                            color: p.primary.withValues(alpha: 0.45),
                            width: 1.2,
                          )
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: p.surface2,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: previewUrl != null
                                ? Image(
                                    image: jinhuanCachedImage(
                                      context,
                                      previewUrl,
                                      52,
                                      headers: jinhuanMediaHeadersFor(
                                        previewUrl,
                                        serverOrigin: api.serverOrigin,
                                        sessionCookie: api.sessionCookie,
                                      ),
                                    ),
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, _, _) => Center(
                                      child: Icon(
                                        CupertinoIcons.sparkles,
                                        color: p.primary,
                                      ),
                                    ),
                                  )
                                : Center(
                                    child: Icon(
                                      CupertinoIcons.sparkles,
                                      color: p.primary,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: p.text,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '作者 ${item.author}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.text2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            minimumSize: Size.zero,
                            borderRadius: BorderRadius.circular(999),
                            color: allEquipped ? p.surface2 : p.primary,
                            onPressed: itemParts.isEmpty
                                ? null
                                : () =>
                                      _toggleCommunityPack(item, allEquipped),
                            child: Text(
                              allEquipped ? '卸下全套' : '一键穿戴',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: allEquipped ? p.text2 : p.primaryInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (itemParts.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final (kind, label) in itemParts)
                              Builder(
                                builder: (_) {
                                  final active =
                                      user.deco.communityPart(kind) == item.id;
                                  return GestureDetector(
                                    onTap: () => _toggleCommunityPart(
                                      item,
                                      kind,
                                      label,
                                      active,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: active
                                            ? p.primary.withValues(alpha: 0.16)
                                            : p.surface2,
                                        borderRadius: BorderRadius.circular(999),
                                        border: active
                                            ? Border.all(
                                                color: p.primary,
                                                width: 1,
                                              )
                                            : null,
                                      ),
                                      child: Text(
                                        active ? '$label ✓' : label,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: active
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: active ? p.primary : p.text2,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitleTab(BuildContext context, JinhuanUser user) {
    final p = context.jinhuan;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '自定义头衔',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _titleController,
                      maxLength: 8,
                      decoration: const InputDecoration(
                        hintText: '输入最多 8 字个性头衔',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  CupertinoButton.filled(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    onPressed: () {
                      ref
                          .read(sessionProvider.notifier)
                          .updateCustomTitle(_titleController.text);
                      JinhuanToast.show(context, '头衔已更新');
                    },
                    child: const Text('保存', style: TextStyle(fontSize: 14)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in _titlePresets)
                    GestureDetector(
                      onTap: () {
                        _titleController.text = preset;
                        ref
                            .read(sessionProvider.notifier)
                            .updateCustomTitle(preset);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.surface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          preset,
                          style: TextStyle(fontSize: 13, color: p.text2),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '炫彩渐变昵称',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '在图廊与群聊中以流光渐变显示你的名字',
                      style: TextStyle(fontSize: 12.5, color: p.text2),
                    ),
                  ],
                ),
              ),
              CupertinoSwitch(
                activeTrackColor: p.primary,
                value: user.deco.fancyName,
                onChanged: (v) =>
                    ref.read(sessionProvider.notifier).toggleFancyName(v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LiveChatPreviewCard extends ConsumerWidget {
  const _LiveChatPreviewCard({
    required this.user,
    required this.previewDark,
  });

  final JinhuanUser user;
  final bool previewDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final previewTheme =
        previewDark ? JinhuanTheme.deepForest : JinhuanTheme.warmPaper;
    final skinMeta = BubbleSkinCatalog.resolve(user.deco.bubbleSkin);
    final liveSkin = ChatMessageSkin.resolve(ref, user);
    final catalogMap = ref.watch(communitySkinsByIdProvider);

    final communityBubbleId = user.deco.communityBubble;
    final hasCommunityBubble = communityBubbleId?.isNotEmpty == true;
    final communityBubbleName = hasCommunityBubble
        ? (catalogMap[communityBubbleId]?.name ??
              (communityBubbleId == 'aurora-preset' ? '极光流转' : communityBubbleId!))
        : null;
    final equippedLabel = hasCommunityBubble
        ? '社区装扮 · $communityBubbleName'
        : '当前装备 · ${skinMeta.displayName}';

    return Theme(
      data: previewTheme,
      child: Builder(
        builder: (stageCtx) {
          final sp = stageCtx.jinhuan;
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: sp.bg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: sp.line, width: 0.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        equippedLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: sp.text2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      hasCommunityBubble ? '远程自适应' : skinMeta.category,
                      style: TextStyle(fontSize: 11.5, color: sp.text3),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          liveSkin.identity(stageCtx, user),
                          const SizedBox(height: 5),
                          liveSkin.messageBubble(
                            mine: true,
                            width: 240,
                            child: const Text(
                              '这套气泡装扮已直接按远程样式实时渲染！',
                              style: TextStyle(fontSize: 14, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    liveSkin.avatar(user, showBotBadge: false),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BuiltinSkinTile extends StatelessWidget {
  const _BuiltinSkinTile({
    required this.skin,
    required this.isEquipped,
    required this.onTap,
  });

  final BubbleSkinMeta skin;
  final bool isEquipped;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(16),
          border: isEquipped
              ? Border.all(color: p.primary, width: 1.8)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: BubbleSkinBox(
                    skinId: skin.id,
                    isMe: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: const Text(
                      '摸鱼片刻，尽欢就好',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    skin.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                ),
                if (isEquipped)
                  Icon(
                    CupertinoIcons.checkmark_circle_fill,
                    size: 16,
                    color: p.primary,
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              skin.category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: p.text3),
            ),
          ],
        ),
      ),
    );
  }
}
