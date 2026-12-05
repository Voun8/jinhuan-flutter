import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/session_repository.dart';

/// Redesigned Apple iOS 26 Community Skins & Accessories Studio (社区装扮工坊).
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
  bool _titleInitialized = false;

  static const _titlePresets = [
    '摸鱼圣体',
    '梗图收藏家',
    '画猜战神',
    '熬夜冠军',
    'Linux.DO',
  ];

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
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
          // 1. Clean solid-canvas live preview stage (never obscured by nested glass)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: _LiveChatPreviewCard(
              user: user,
              previewDark: _previewDark,
            ),
          ),

          // 2. Native iOS 26 Liquid Glass segmented control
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

          // 3. Active tab body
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
                final isEquipped = skin.id == equipped;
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
    final items = session.skinsCatalog;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.sparkles, size: 42, color: p.text3),
              const SizedBox(height: 12),
              Text(
                '暂无已加载的社区投稿装扮',
                style: TextStyle(fontSize: 15, color: p.text2),
              ),
              const SizedBox(height: 14),
              CupertinoButton.filled(
                borderRadius: BorderRadius.circular(999),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 10,
                ),
                onPressed: () =>
                    ref.read(sessionProvider.notifier).refreshSession(),
                child: const Text('刷新社区装扮'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final item = items[i];
        final isEquipped = user.deco.bubbleSkin == item.id;
        final frameUrl = item.components['frame']?.imageUrl;
        final badgeUrl = item.components['badge']?.imageUrl;
        final parts = item.components.keys.map((k) {
          return switch (k) {
            'bubble' => '气泡',
            'frame' => '头像框',
            'badge' => '徽章',
            'title' => '头衔',
            'reply' => '回应',
            _ => k,
          };
        }).toList();

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: (frameUrl ?? badgeUrl) != null
                    ? Image(
                        image: jinhuanCachedImage(
                          context,
                          (frameUrl ?? badgeUrl)!,
                          54,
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
                        child: Icon(CupertinoIcons.sparkles, color: p.primary),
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
                      '作者 ${item.author}${parts.isNotEmpty ? ' · ${parts.join(' / ')}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: p.text2),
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
                color: isEquipped ? p.surface2 : p.primary,
                onPressed: () {
                  ref.read(sessionProvider.notifier).equipSkin(item.id);
                  JinhuanToast.show(context, '已应用「${item.name}」');
                },
                child: Text(
                  isEquipped ? '已装备' : '使用',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isEquipped ? p.text2 : p.primaryInk,
                  ),
                ),
              ),
            ],
          ),
        );
      },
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

class _LiveChatPreviewCard extends StatelessWidget {
  const _LiveChatPreviewCard({
    required this.user,
    required this.previewDark,
  });

  final JinhuanUser user;
  final bool previewDark;

  @override
  Widget build(BuildContext context) {
    final previewTheme =
        previewDark ? JinhuanTheme.deepForest : JinhuanTheme.warmPaper;
    final skinMeta = BubbleSkinCatalog.resolve(user.deco.bubbleSkin);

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
                    Text(
                      '当前装备 · ${skinMeta.displayName}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: sp.text2,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      skinMeta.category,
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
                          FancyNameText(
                            name: user.displayName,
                            title: user.deco.title.isEmpty
                                ? null
                                : user.deco.title,
                            fancyName: user.deco.fancyName,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: sp.text,
                            ),
                          ),
                          const SizedBox(height: 5),
                          BubbleSkinBox(
                            skinId: user.deco.bubbleSkin,
                            isMe: true,
                            child: const Text(
                              '这套气泡皮肤在群聊里超好看！',
                              style: TextStyle(fontSize: 14, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    JinhuanAvatar(
                      name: user.displayName,
                      imageUrl: user.avatar,
                      size: 36,
                      tier: user.deco.badgeTier,
                    ),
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
