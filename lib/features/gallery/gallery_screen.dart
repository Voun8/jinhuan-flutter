import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/jinhuan_brand.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/gallery_model.dart';
import '../../data/repositories/gallery_repository.dart';
import 'folders_sheet.dart';
import 'gallery_helpers.dart';
import 'meme_detail_screen.dart';
import 'publish_meme_sheet.dart';

/// Main Gallery (图廊) feed screen for Jinhuan (尽欢).
///
/// Features Warm Paper & Pine Green aesthetics, 2-column masonry grid vs
/// spacious editorial card feed, Daily Timeline pill strip, Tag & Sort
/// filters, inline reactions & 一句回应 +1同感, Folders manager, Boss Key,
/// theme toggle, and PublishMemeSheet FAB.
class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  bool _searchVisible = false;
  bool _isMasonryLayout = true;
  int? _activeFolderFilterId;

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    HapticFeedback.selectionClick();
    setState(() {
      _searchVisible = !_searchVisible;
      if (_searchVisible) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocusNode.requestFocus();
        });
      } else {
        _searchController.clear();
        ref.read(galleryProvider.notifier).setSearchQuery('');
      }
    });
  }

  void _openPostDetail(MemePost post) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemeDetailScreen(
          postId: post.id,
          initialPost: post,
          onTapTag: (tag) {
            ref.read(galleryProvider.notifier).setTag(tag);
          },
        ),
      ),
    );
  }

  void _openFoldersManager() {
    HapticFeedback.selectionClick();
    FoldersSheet.showManager(
      context,
      activeFilterFolderId: _activeFolderFilterId,
      onFilterByFolder: (folderId) {
        setState(() => _activeFolderFilterId = folderId);
      },
      onOpenPost: _openPostDetail,
    );
  }

  Future<void> _handleRefresh() async {
    await ref.read(galleryProvider.notifier).refreshFromServer();
    if (!mounted) return;
    final err = ref.read(galleryProvider).errorMessage;
    if (err != null) {
      JinhuanToast.show(context, err, type: JinhuanToastType.warning);
    } else {
      JinhuanToast.show(context, '图廊已刷新，尽欢一下！', type: JinhuanToastType.info);
    }
  }

  void _resetAllFilters() {
    HapticFeedback.selectionClick();
    final notifier = ref.read(galleryProvider.notifier);
    notifier.setDay(null);
    notifier.setTag(null);
    notifier.setSearchQuery('');
    notifier.setSortBy('new');
    final st = ref.read(galleryProvider);
    if (st.onlyFeatured) notifier.toggleFeaturedOnly();
    if (st.onlyUnseen) notifier.toggleUnseenOnly();
    _searchController.clear();
    setState(() {
      _activeFolderFilterId = null;
      _searchVisible = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final gallery = ref.watch(galleryProvider);
    final bossKeyOn = ref.watch(bossKeyProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Apply optional local folder filter on top of GalleryState.filteredPosts.
    final baseFiltered = gallery.filteredPosts;
    final activeFolder = _activeFolderFilterId == null
        ? null
        : gallery.folders
              .where((f) => f.id == _activeFolderFilterId)
              .firstOrNull;
    final visiblePosts = activeFolder == null
        ? baseFiltered
        : baseFiltered
              .where((post) => post.favFolderIds.contains(activeFolder.id))
              .toList();

    final tagCounts = <String, int>{};
    for (final post in gallery.posts) {
      for (final tag in post.tags) {
        tagCounts[tag] = (tagCounts[tag] ?? 0) + 1;
      }
    }

    final savedPostCount = gallery.posts
        .where((post) => post.isFavorited)
        .length;

    return Scaffold(
      body: RefreshIndicator(
        color: p.primary,
        backgroundColor: p.surface,
        onRefresh: _handleRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Polished Compact SliverAppBar
            SliverAppBar(
              floating: true,
              snap: true,
              pinned: false,
              toolbarHeight: 54,
              backgroundColor: p.bg.withValues(alpha: 0.96),
              surfaceTintColor: Colors.transparent,
              titleSpacing: 14,
              title: const JinhuanBrandLockup(logoSize: 22, wordmarkHeight: 18),
              actions: [
                _TopBarActionButton(
                  tooltip: _searchVisible ? '关闭搜索' : '搜索梗图 / #编号',
                  icon: _searchVisible ? LucideIcons.searchX : LucideIcons.search,
                  active: _searchVisible || gallery.searchQuery.isNotEmpty,
                  onTap: _toggleSearch,
                ),
                _TopBarActionButton(
                  tooltip: _isMasonryLayout ? '切换单列杂志视图' : '切换双列瀑布流',
                  icon: _isMasonryLayout
                      ? LucideIcons.rows2
                      : LucideIcons.layoutGrid,
                  active: !_isMasonryLayout,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _isMasonryLayout = !_isMasonryLayout);
                  },
                ),
                _TopBarActionButton(
                  tooltip: '梗图收藏夹',
                  icon: LucideIcons.folderHeart,
                  active: activeFolder != null,
                  badgeCount: savedPostCount > 0 ? savedPostCount : null,
                  onTap: _openFoldersManager,
                ),
                _TopBarActionButton(
                  tooltip: '老板键 · 飞书伪装模式',
                  icon: LucideIcons.briefcase,
                  active: bossKeyOn,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    ref.read(bossKeyProvider.notifier).toggle();
                  },
                ),
                _TopBarActionButton(
                  tooltip: isDark ? '切回浅色宣纸' : '切换深林暗色',
                  icon: isDark ? LucideIcons.sun : LucideIcons.moon,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(themeModeProvider.notifier)
                        .toggleLightDark(context);
                  },
                ),
                const SizedBox(width: 8),
              ],
            ),

            // Animated Search Bar
            SliverToBoxAdapter(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: (_searchVisible || gallery.searchQuery.isNotEmpty)
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          onChanged: (value) => ref
                              .read(galleryProvider.notifier)
                              .setSearchQuery(value),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: '搜索标题、标签、作者或输入 #6901 直达...',
                            prefixIcon: Icon(
                              LucideIcons.search,
                              size: 17,
                              color: p.text3,
                            ),
                            suffixIcon: gallery.searchQuery.isNotEmpty
                                ? IconButton(
                                    onPressed: () {
                                      _searchController.clear();
                                      ref
                                          .read(galleryProvider.notifier)
                                          .setSearchQuery('');
                                    },
                                    icon: Icon(
                                      LucideIcons.x,
                                      size: 16,
                                      color: p.text3,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),

            // Active Folder Filter Banner
            if (activeFolder != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: p.primary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.folderOpen,
                          size: 16,
                          color: p.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '正在查看收藏夹「${activeFolder.name}」(${visiblePosts.length})',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: p.primary,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () =>
                              setState(() => _activeFolderFilterId = null),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(
                                JinhuanColors.radiusPill,
                              ),
                            ),
                            child: Text(
                              '退出筛选',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Daily Timeline Pill Strip
            SliverToBoxAdapter(
              child: SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  children: [
                    _DayTimelinePill(
                      label: '全部',
                      count: gallery.posts.length,
                      selected: gallery.selectedDay == null,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(galleryProvider.notifier).setDay(null);
                      },
                    ),
                    ...gallery.days.map((day) {
                      final liveCount = gallery.posts
                          .where((post) => post.day == day.day)
                          .length;
                      final displayCount = liveCount > 0
                          ? liveCount
                          : day.count;
                      return Padding(
                        padding: const EdgeInsets.only(left: 7),
                        child: _DayTimelinePill(
                          label: day.label,
                          count: displayCount,
                          unseenCount: day.unseen,
                          selected: gallery.selectedDay == day.day,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref.read(galleryProvider.notifier).setDay(day.day);
                          },
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),

            // Sort (最新 / 最热 / 精选) + Tag Filter Strip
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                child: Row(
                  children: [
                    // Latest / Hot segmented pill
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: p.surface2,
                        borderRadius: BorderRadius.circular(
                          JinhuanColors.radiusPill,
                        ),
                        border: Border.all(color: p.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SortToggleChip(
                            label: '最新',
                            icon: LucideIcons.clock3,
                            selected: gallery.sortBy == 'new',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref.read(galleryProvider.notifier).setSortBy('new');
                            },
                          ),
                          _SortToggleChip(
                            label: '最热',
                            icon: LucideIcons.flame,
                            selected: gallery.sortBy == 'hot',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref.read(galleryProvider.notifier).setSortBy('hot');
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Featured filter toggle
                    JinhuanTagChip(
                      label: '精选',
                      icon: LucideIcons.sparkles,
                      selected: gallery.onlyFeatured,
                      color: p.gold,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(galleryProvider.notifier).toggleFeaturedOnly();
                      },
                    ),
                    const SizedBox(width: 6),
                    // Unseen filter toggle
                    JinhuanTagChip(
                      label: '未看',
                      icon: LucideIcons.eye,
                      selected: gallery.onlyUnseen,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(galleryProvider.notifier).toggleUnseenOnly();
                      },
                    ),
                    const Spacer(),
                    Text(
                      '${visiblePosts.length} 条',
                      style: JinhuanTheme.tabular(
                        TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.text3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Horizontal Tag Filter Chips
            SliverToBoxAdapter(
              child: SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 5,
                  ),
                  children: [
                    JinhuanTagChip(
                      label: '全部标签',
                      compact: true,
                      selected: gallery.selectedTag == null,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(galleryProvider.notifier).setTag(null);
                      },
                    ),
                    ...gallery.availableTags.map(
                      (tag) => Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: JinhuanTagChip(
                          label: tag,
                          showHash: true,
                          compact: true,
                          count: tagCounts[tag],
                          selected: gallery.selectedTag == tag,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref.read(galleryProvider.notifier).setTag(tag);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Subtle loading bar when syncing live server
            if (gallery.isLoading)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 2.5,
                      color: p.primary,
                      backgroundColor: p.primarySoft,
                    ),
                  ),
                ),
              ),

            // Main Feed: Empty State / 2-Column Masonry Grid / Spacious Single-Column Feed
            if (visiblePosts.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: JinhuanEmptyState(
                  icon: LucideIcons.imageOff,
                  title: '暂时没有匹配的梗图',
                  subtitle: '换个筛选条件，或者点击右下角「发梗图」贡献第一张快乐！',
                  actionLabel: '重置全部筛选',
                  onAction: _resetAllFilters,
                ),
              )
            else if (_isMasonryLayout)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 92),
                sliver: SliverToBoxAdapter(
                  child: _MasonryPostGrid(
                    posts: visiblePosts,
                    revealedSpoilerIds: gallery.revealedSpoilerIds,
                    onTapCard: _openPostDetail,
                    onRevealSpoiler: (id) =>
                        ref.read(galleryProvider.notifier).revealSpoiler(id),
                    onToggleLike: (id) =>
                        ref.read(galleryProvider.notifier).toggleLike(id),
                    onToggleReaction: (id, emoji) => ref
                        .read(galleryProvider.notifier)
                        .toggleReaction(id, emoji),
                    onOpenReactionPicker: (post) => showReactionPickerSheet(
                      context,
                      existingReactions: post.reactions,
                      onSelectEmoji: (emoji) => ref
                          .read(galleryProvider.notifier)
                          .toggleReaction(post.id, emoji),
                    ),
                    onAgreeOneLine: (id, text) => ref
                        .read(galleryProvider.notifier)
                        .agreeOneLineReply(id, text),
                    onOpenFolders: (id) =>
                        FoldersSheet.showForPost(context, id),
                    onTapTag: (tag) =>
                        ref.read(galleryProvider.notifier).setTag(tag),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 92),
                sliver: SliverList.separated(
                  itemCount: visiblePosts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (ctx, index) {
                    final post = visiblePosts[index];
                    return MemePostCard(
                      post: post,
                      compact: false,
                      isSpoilerRevealed:
                          gallery.revealedSpoilerIds.contains(post.id),
                      onTapCard: () => _openPostDetail(post),
                      onRevealSpoiler: () => ref
                          .read(galleryProvider.notifier)
                          .revealSpoiler(post.id),
                      onToggleLike: () =>
                          ref.read(galleryProvider.notifier).toggleLike(post.id),
                      onToggleReaction: (emoji) => ref
                          .read(galleryProvider.notifier)
                          .toggleReaction(post.id, emoji),
                      onOpenReactionPicker: () => showReactionPickerSheet(
                        context,
                        existingReactions: post.reactions,
                        onSelectEmoji: (emoji) => ref
                            .read(galleryProvider.notifier)
                            .toggleReaction(post.id, emoji),
                      ),
                      onAgreeOneLine: (text) => ref
                          .read(galleryProvider.notifier)
                          .agreeOneLineReply(post.id, text),
                      onOpenFolders: () =>
                          FoldersSheet.showForPost(context, post.id),
                      onTapTag: (tag) =>
                          ref.read(galleryProvider.notifier).setTag(tag),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'gallery_publish_fab',
        onPressed: () {
          HapticFeedback.lightImpact();
          PublishMemeSheet.show(context);
        },
        icon: const Icon(LucideIcons.imagePlus, size: 19),
        label: const Text(
          '发梗图',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
    );
  }
}

class _TopBarActionButton extends StatelessWidget {
  const _TopBarActionButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.badgeCount,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: active ? p.primarySoft : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 34,
              height: 34,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    icon,
                    size: 18.5,
                    color: active ? p.primary : p.text2,
                  ),
                  if (badgeCount != null && badgeCount! > 0)
                    Positioned(
                      right: 1,
                      top: 2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3.5,
                          vertical: 0.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badgeCount! > 99 ? '99+' : '$badgeCount',
                          style: JinhuanTheme.tabular(
                            TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              color: p.primaryInk,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ),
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

class _DayTimelinePill extends StatelessWidget {
  const _DayTimelinePill({
    required this.label,
    required this.count,
    this.unseenCount = 0,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final int unseenCount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? p.primary : p.surface,
            borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
            border: Border.all(
              color: selected ? p.primary : p.line,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (unseenCount > 0 && !selected) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: p.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? p.primaryInk : p.text,
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? p.primaryInk.withValues(alpha: 0.2)
                      : p.surface2,
                  borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
                ),
                child: Text(
                  '$count',
                  style: JinhuanTheme.tabular(
                    TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? p.primaryInk : p.text2,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SortToggleChip extends StatelessWidget {
  const _SortToggleChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? p.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          boxShadow: selected ? [p.cardShadow] : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: selected ? p.primary : p.text3),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? p.primary : p.text2,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Balanced 2-column masonry layout distributing posts by estimated height.
class _MasonryPostGrid extends StatelessWidget {
  const _MasonryPostGrid({
    required this.posts,
    required this.revealedSpoilerIds,
    required this.onTapCard,
    required this.onRevealSpoiler,
    required this.onToggleLike,
    required this.onToggleReaction,
    required this.onOpenReactionPicker,
    required this.onAgreeOneLine,
    required this.onOpenFolders,
    required this.onTapTag,
  });

  final List<MemePost> posts;
  final Set<int> revealedSpoilerIds;
  final ValueChanged<MemePost> onTapCard;
  final ValueChanged<int> onRevealSpoiler;
  final ValueChanged<int> onToggleLike;
  final void Function(int postId, String emoji) onToggleReaction;
  final ValueChanged<MemePost> onOpenReactionPicker;
  final void Function(int postId, String text) onAgreeOneLine;
  final ValueChanged<int> onOpenFolders;
  final ValueChanged<String> onTapTag;

  double _estimateWeight(MemePost post) {
    var weight = post.isTextOnly
        ? 1.15
        : (1.0 / resolvePostAspectRatio(post, compact: true));
    if (post.oneLineReplies.isNotEmpty) weight += 0.28;
    if (post.tags.isNotEmpty) weight += 0.16;
    if (post.title.length > 14) weight += 0.14;
    return weight;
  }

  @override
  Widget build(BuildContext context) {
    final leftPosts = <MemePost>[];
    final rightPosts = <MemePost>[];
    var leftHeight = 0.0;
    var rightHeight = 0.0;

    for (final post in posts) {
      final w = _estimateWeight(post);
      if (leftHeight <= rightHeight) {
        leftPosts.add(post);
        leftHeight += w;
      } else {
        rightPosts.add(post);
        rightHeight += w;
      }
    }

    Widget buildColumn(List<MemePost> columnPosts) {
      return Column(
        children: [
          for (var i = 0; i < columnPosts.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            MemePostCard(
              post: columnPosts[i],
              compact: true,
              isSpoilerRevealed: revealedSpoilerIds.contains(columnPosts[i].id),
              onTapCard: () => onTapCard(columnPosts[i]),
              onRevealSpoiler: () => onRevealSpoiler(columnPosts[i].id),
              onToggleLike: () => onToggleLike(columnPosts[i].id),
              onToggleReaction: (emoji) =>
                  onToggleReaction(columnPosts[i].id, emoji),
              onOpenReactionPicker: () => onOpenReactionPicker(columnPosts[i]),
              onAgreeOneLine: (text) =>
                  onAgreeOneLine(columnPosts[i].id, text),
              onOpenFolders: () => onOpenFolders(columnPosts[i].id),
              onTapTag: onTapTag,
            ),
          ],
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: buildColumn(leftPosts)),
        const SizedBox(width: 10),
        Expanded(child: buildColumn(rightPosts)),
      ],
    );
  }
}
