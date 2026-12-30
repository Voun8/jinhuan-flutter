import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_motion.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/models/gallery_model.dart';
import '../../data/repositories/gallery_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../chat/chat_message_skin.dart';
import '../profile/auth_sheet.dart';
import 'folders_sheet.dart';
import 'gallery_filter_sheet.dart';
import 'gallery_seen_region.dart';
import 'meme_detail_screen.dart';
import 'publish_meme_sheet.dart';

/// Redesigned Apple iOS 26 Single-Column Meme Feed (default) + optional Masonry view.
///
/// Every meme displays at 100% uncropped natural aspect ratio with instant inline
/// access to: ❤️ Like (or double-tap), 😊 52dmeme.com Sticker/Emoji Reactions,
/// 💬 Comments drawer, 🔖 Folders/Favorite, and 🚀 一句回应 (+1同感 & 13 art-text presets).
class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  bool _compactGrid =
      false; // Default: full-width uncropped single-column feed!
  bool _showSearch = false;
  bool _blurAll = false;
  final _collapsedDays = <String>{};

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  void _onScroll() {
    final position = _scrollCtrl.position;
    if (position.hasContentDimensions &&
        position.extentAfter < position.viewportDimension * 2) {
      ref.read(galleryProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openDetail(MemePost post) {
    ref.read(galleryProvider.notifier).markSeen(post.id);
    Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute<void>(
        builder: (_) => MemeDetailScreen(
          postId: post.id,
          initialPost: post,
          onTapTag: (tag) {
            if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
            ref.read(galleryProvider.notifier).selectTag(tag);
          },
        ),
      ),
    );
  }

  void _openLightbox(MemePost post) {
    final images = post.viewableImages;
    final api = ref.read(jinhuanApiClientProvider);
    ref.read(galleryProvider.notifier).markSeen(post.id);
    showJinhuanImageViewer(
      context,
      images: images,
      allowOriginal: !post.autumnViewOnly,
      loadMore: post.imageCount > images.length
          ? () async =>
                (await api.getPostDetail(post.id))?.viewableImages ?? images
          : null,
    );
  }

  Future<void> _openFilters(GalleryState state) async {
    final notifier = ref.read(galleryProvider.notifier);
    final result = await showJinhuanSheet<GalleryFilters>(
      context,
      builder: (_) => GalleryFilterSheet(
        tags: state.selectedTag?.split(',').toSet() ?? {},
        onlyUnseen: state.onlyUnseen,
        text: state.textFilter,
        sortMode: state.sortMode,
        compactGrid: _compactGrid,
        blurAll: _blurAll,
        author: state.selectedAuthor,
        authorNames: state.authorNames,
      ),
    );
    if (result == null || !mounted) return;
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    setState(() {
      _compactGrid = result.compactGrid;
      _blurAll = result.blurAll;
    });
    if (state.sortMode != result.sortMode) {
      notifier.setSortMode(result.sortMode);
    }
    await ref
        .read(galleryProvider.notifier)
        .applyFilters(
          tags: result.tags,
          onlyUnseen: result.onlyUnseen,
          text: result.text,
          contentMode: result.contentMode,
          author: result.author,
          authorNames: result.authorNames,
        );
  }

  Future<void> _openAuthorPicker(GalleryState state) async {
    final result =
        await showJinhuanSheet<({List<String> authors, Map<String, String> names})>(
          context,
          builder: (_) => _GalleryAuthorPickerSheet(
            initialAuthors: state.selectedAuthors,
            initialNames: state.authorNames,
            nsfw: ref.read(appPreferencesProvider).galleryContentMode.nsfw,
          ),
        );
    if (result == null || !mounted) return;
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    ref
        .read(galleryProvider.notifier)
        .setAuthors(result.authors, names: result.names);
  }

  void _openPublish() {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    showJinhuanSheet<void>(context, builder: (_) => const PublishMemeSheet());
  }

  void _openQuickComments(MemePost post) {
    ref.read(galleryProvider.notifier).loadComments(post.id);
    showJinhuanSheet<void>(
      context,
      builder: (_) => _QuickCommentsSheet(postId: post.id),
    );
  }

  void _openQuickOneLineReply(MemePost post, {int initialPanel = 0}) {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    showJinhuanSheet<void>(
      context,
      builder: (_) =>
          _QuickOneLineReplySheet(postId: post.id, initialPanel: initialPanel),
    );
  }

  void _openReactionPicker(MemePost post) {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    showJinhuanSheet<void>(
      context,
      builder: (ctx) {
        final p = ctx.jinhuan;
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: p.text3.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '贴一个表情回应',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 10),
                JinhuanEmojiPickerBoard(
                  height: 300,
                  onPick: (token) {
                    // Reactions API uses raw `pack:name` (without brackets) or Unicode
                    final key = token.startsWith('[') && token.endsWith(']')
                        ? token.substring(1, token.length - 1)
                        : token;
                    ref
                        .read(galleryProvider.notifier)
                        .toggleReaction(post.id, key);
                    Navigator.of(ctx).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _dayLabel(String day) {
    final parsed = DateTime.tryParse(day);
    if (parsed == null) return day;
    return '${parsed.month}月${parsed.day}日';
  }

  void _openOneLinePeople(OneLineReply reply) {
    showJinhuanSheet<void>(
      context,
      builder: (sheetContext) {
        final p = sheetContext.jinhuan;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      '谁也这么说',
                      style: TextStyle(
                        color: p.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(CupertinoIcons.xmark_circle_fill),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    JinhuanAvatar(
                      name: reply.name,
                      imageUrl: reply.avatar,
                      size: 42,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reply.name,
                            style: TextStyle(
                              color: p.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          JinhuanReplyText(
                            compactPresets: true,
                            text: reply.text,
                            style: TextStyle(color: p.text2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '${reply.count} 人附和了这句回应',
                  style: TextStyle(color: p.text3, fontSize: 13),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openFavorite(MemePost post) {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    FoldersSheet.showForPost(context, post.id);
  }

  void _handleLike(MemePost post) {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    HapticFeedback.lightImpact();
    ref.read(galleryProvider.notifier).toggleLike(post.id);
  }

  Future<void> _copyPostLink(MemePost post) async {
    await Clipboard.setData(
      ClipboardData(text: 'https://52dmeme.com/gallery/${post.id}'),
    );
    if (mounted) JinhuanToast.show(context, '帖子链接已复制');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final state = ref.watch(galleryProvider);
    final notifier = ref.read(galleryProvider.notifier);
    final contentMode = ref.watch(
      appPreferencesProvider.select((prefs) => prefs.galleryContentMode),
    );
    final posts = state.filteredPosts.where(contentMode.includes).toList();
    final groupedPosts = <String, List<MemePost>>{};
    for (final post in posts) {
      (groupedPosts[post.day] ??= <MemePost>[]).add(post);
    }
    final bottomPad = MediaQuery.paddingOf(context).bottom + 94;

    return Scaffold(
      backgroundColor: p.bg,
      body: CustomPaint(
        foregroundPainter: _GalleryPaperTexturePainter(isDark: p.isDark),
        child: RefreshIndicator(
          color: p.primary,
          edgeOffset: MediaQuery.paddingOf(context).top + 56,
          onRefresh: notifier.refresh,
          child: CustomScrollView(
            controller: _scrollCtrl,
            // Build nearby tiles early so their thumbnail streams can start
            // before they enter the viewport, without loading the whole feed.
            scrollCacheExtent: const ScrollCacheExtent.viewport(1.5),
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
                  '尽欢',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: p.text,
                  ),
                ),
                actions: [
                  LiquidGlassIconButton(
                    icon: _compactGrid
                        ? CupertinoIcons.rectangle_stack
                        : CupertinoIcons.square_grid_2x2,
                    size: 36,
                    iconSize: 17,
                    tooltip: _compactGrid ? '切换大图流' : '切换瀑布流',
                    onPressed: () =>
                        setState(() => _compactGrid = !_compactGrid),
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassIconButton(
                    icon: _showSearch
                        ? CupertinoIcons.xmark
                        : CupertinoIcons.search,
                    size: 36,
                    iconSize: 17,
                    onPressed: () {
                      setState(() {
                        _showSearch = !_showSearch;
                        if (!_showSearch && _searchCtrl.text.isNotEmpty) {
                          _searchCtrl.clear();
                          notifier.setSearchQuery('');
                        }
                      });
                    },
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassIconButton(
                    icon: CupertinoIcons.plus,
                    size: 36,
                    iconSize: 18,
                    iconColor: p.primary,
                    onPressed: _openPublish,
                  ),
                  const SizedBox(width: 16),
                ],
              ),

              if (_showSearch)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                    child: CupertinoSearchTextField(
                      controller: _searchCtrl,
                      placeholder: '搜索梗图、标签或 #ID',
                      style: TextStyle(color: p.text, fontSize: 15),
                      onSubmitted: notifier.setSearchQuery,
                      onSuffixTap: () {
                        _searchCtrl.clear();
                        notifier.setSearchQuery('');
                      },
                    ),
                  ),
                ),

              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Text(
                        '摸鱼片刻，尽欢就好。',
                        style: TextStyle(fontSize: 13.5, color: p.text2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                      child: Row(
                        children: [
                          Container(
                            height: 34,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: p.surface2,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _SegmentItem(
                                  label: '最新',
                                  selected:
                                      state.sortMode == GallerySortMode.newest,
                                  onTap: () => notifier.setSortMode(
                                    GallerySortMode.newest,
                                  ),
                                ),
                                _SegmentItem(
                                  label: '热门',
                                  selected:
                                      state.sortMode == GallerySortMode.hot,
                                  onTap: () =>
                                      notifier.setSortMode(GallerySortMode.hot),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: notifier.toggleOnlyUnseen,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: state.onlyUnseen
                                        ? p.primary
                                        : Colors.transparent,
                                    border: Border.all(
                                      color: state.onlyUnseen
                                          ? p.primary
                                          : p.text3,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: state.onlyUnseen
                                      ? Icon(
                                          Icons.check,
                                          size: 12,
                                          color: p.primaryInk,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '只看未看',
                                  style: TextStyle(
                                    color: p.text2,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          _ToolbarButton(
                            icon: Icons.people_alt_outlined,
                            label: state.selectedAuthors.isEmpty
                                ? '发图人'
                                : '发图人 ${state.selectedAuthors.length}',
                            onTap: () => _openAuthorPicker(state),
                          ),
                          const SizedBox(width: 6),
                          _ToolbarButton(
                            icon: Icons.tune_rounded,
                            label: '筛选',
                            onTap: () => _openFilters(state),
                          ),
                        ],
                      ),
                    ),
                    if (state.onlyUnseen ||
                        state.selectedAuthors.isNotEmpty ||
                        contentMode != GalleryContentMode.hide ||
                        _blurAll)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (state.onlyUnseen)
                              _ConditionPill(
                                text: '只看未看 ×',
                                onTap: notifier.toggleOnlyUnseen,
                              ),
                            for (final username in state.selectedAuthors)
                              _ConditionPill(
                                text:
                                    '发图人: ${state.authorNames[username] ?? username} ×',
                                onTap: () => notifier.removeAuthor(username),
                              ),
                            if (contentMode != GalleryContentMode.hide)
                              _ConditionPill(text: contentMode.label),
                            if (_blurAll) const _ConditionPill(text: '一键模糊'),
                          ],
                        ),
                      ),
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
                        children: [
                          _MinimalFilterPill(
                            label: '全部',
                            selected: state.selectedTag == null,
                            onTap: () => notifier.selectTag(null),
                          ),
                          for (final tag in state.availableTags)
                            _MinimalFilterPill(
                              label: tag,
                              selected:
                                  state.selectedTag?.split(',').contains(tag) ==
                                  true,
                              onTap: () => notifier.selectTag(tag),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 8)),

              if (state.isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: JinhuanLoading(size: JinhuanLoadingSize.md),
                  ),
                )
              else if (posts.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.photo_on_rectangle,
                            size: 44,
                            color: p.text3,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            state.errorMessage ??
                                (state.onlyUnseen ? '没有未看的帖子' : '暂无梗图内容'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 15, color: p.text2),
                          ),
                          const SizedBox(height: 16),
                          CupertinoButton.filled(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 10,
                            ),
                            borderRadius: BorderRadius.circular(999),
                            onPressed: notifier.refresh,
                            child: const Text('重新加载'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (_compactGrid)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(14, 0, 14, bottomPad),
                  sliver: SliverMasonryGrid.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childCount: posts.length,
                    itemBuilder: (context, index) {
                      final post = posts[index];
                      return _CompactGridCard(
                        key: ValueKey(post.id),
                        post: post,
                        isBlurred:
                            _blurAll ||
                            (contentMode != GalleryContentMode.show &&
                                post.isSensitive &&
                                !state.revealedSpoilerIds.contains(post.id)),
                        onTap: () => _openDetail(post),
                        onRevealSpoiler: () => notifier.revealSpoiler(post.id),
                        onToggleLike: () => _handleLike(post),
                        onOpenFavorite: () => _openFavorite(post),
                      );
                    },
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(14, 0, 14, bottomPad),
                  sliver: SliverList.builder(
                    itemCount: groupedPosts.length,
                    itemBuilder: (ctx, groupIndex) {
                      final entry = groupedPosts.entries.elementAt(groupIndex);
                      final dayPosts = entry.value;
                      final collapsed = _collapsedDays.contains(entry.key);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _GalleryDayHeader(
                            label: _dayLabel(entry.key),
                            count: dayPosts.length,
                            unseenCount: dayPosts
                                .where((post) => !post.seen)
                                .length,
                            isToday: (() {
                              final day = DateTime.tryParse(entry.key);
                              final now = DateTime.now();
                              return day != null &&
                                  day.year == now.year &&
                                  day.month == now.month &&
                                  day.day == now.day;
                            })(),
                            collapsed: collapsed,
                            onTap: () => setState(() {
                              if (collapsed) {
                                _collapsedDays.remove(entry.key);
                              } else {
                                _collapsedDays.add(entry.key);
                              }
                            }),
                          ),
                          if (!collapsed)
                            for (final post in dayPosts) ...[
                              _SingleColumnMemeCard(
                                post: post,
                                isBlurred:
                                    _blurAll ||
                                    (contentMode != GalleryContentMode.show &&
                                        post.isSensitive &&
                                        !state.revealedSpoilerIds.contains(
                                          post.id,
                                        )),
                                onRevealSpoiler: () =>
                                    notifier.revealSpoiler(post.id),
                                onTapImage: () => _openLightbox(post),
                                onTapDetail: () => _openDetail(post),
                                onLike: () => _handleLike(post),
                                onOpenComments: () => _openQuickComments(post),
                                onOpenFavorite: () => _openFavorite(post),
                                onShare: () => _copyPostLink(post),
                                onOpenReactionPicker: () =>
                                    _openReactionPicker(post),
                                onToggleReaction: (emojiKey) {
                                  if (!ref.read(sessionProvider).isLoggedIn) {
                                    showJinhuanAuthSheet(context);
                                    return;
                                  }
                                  notifier.toggleReaction(post.id, emojiKey);
                                },
                                onOpenQuickReply: (panel) =>
                                    _openQuickOneLineReply(
                                      post,
                                      initialPanel: panel,
                                    ),
                                onAgreeOneLine: (replyId) {
                                  if (!ref.read(sessionProvider).isLoggedIn) {
                                    showJinhuanAuthSheet(context);
                                    return;
                                  }
                                  HapticFeedback.selectionClick();
                                  notifier.toggleOneLineAgree(post.id, replyId);
                                },
                                onOpenOneLinePeople: (reply) =>
                                    _openOneLinePeople(reply),
                                onSendQuickReply: (text) {
                                  if (!ref.read(sessionProvider).isLoggedIn) {
                                    showJinhuanAuthSheet(context);
                                    return;
                                  }
                                  notifier.addOneLineReply(post.id, text);
                                },
                                replyFrame: (child) =>
                                    ChatMessageSkin.replyFrame(
                                      ref,
                                      ref
                                          .read(sessionProvider)
                                          .currentUser
                                          .deco,
                                      compact: false,
                                      child: child,
                                      fallback: (child) => DecoratedBox(
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color:
                                                ref
                                                        .read(sessionProvider)
                                                        .currentUser
                                                        .deco
                                                        .communityReply ==
                                                    null
                                                ? Colors.transparent
                                                : p.primary.withValues(
                                                    alpha: 0.42,
                                                  ),
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: child,
                                      ),
                                    ),
                              ),
                              const SizedBox(height: 14),
                            ],
                        ],
                      );
                    },
                  ),
                ),

              if (state.isLoadingMore)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: bottomPad),
                    child: const Center(
                      child: JinhuanLoading(size: JinhuanLoadingSize.sm),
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

// =============================================================================
// Full-Width Uncropped Single-Column Meme Card (Instagram × 尽欢原站)
// =============================================================================

class _SingleColumnMemeCard extends StatefulWidget {
  const _SingleColumnMemeCard({
    required this.post,
    required this.isBlurred,
    required this.onRevealSpoiler,
    required this.onTapImage,
    required this.onTapDetail,
    required this.onLike,
    required this.onOpenComments,
    required this.onOpenFavorite,
    required this.onShare,
    required this.onOpenReactionPicker,
    required this.onToggleReaction,
    required this.onOpenQuickReply,
    required this.onAgreeOneLine,
    required this.onOpenOneLinePeople,
    required this.onSendQuickReply,
    required this.replyFrame,
  });

  final MemePost post;
  final bool isBlurred;
  final VoidCallback onRevealSpoiler;
  final VoidCallback onTapImage;
  final VoidCallback onTapDetail;
  final VoidCallback onLike;
  final VoidCallback onOpenComments;
  final VoidCallback onOpenFavorite;
  final VoidCallback onShare;
  final VoidCallback onOpenReactionPicker;
  final ValueChanged<String> onToggleReaction;
  final ValueChanged<int> onOpenQuickReply;
  final ValueChanged<String> onAgreeOneLine;
  final ValueChanged<OneLineReply> onOpenOneLinePeople;
  final ValueChanged<String> onSendQuickReply;
  final Widget Function(Widget child) replyFrame;

  @override
  State<_SingleColumnMemeCard> createState() => _SingleColumnMemeCardState();
}

class _SingleColumnMemeCardState extends State<_SingleColumnMemeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _heartCtrl;
  late final TextEditingController _replyCtrl;

  @override
  void initState() {
    super.initState();
    _heartCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _replyCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _heartCtrl.dispose();
    _replyCtrl.dispose();
    super.dispose();
  }

  void _onDoubleTap() {
    if (!widget.post.liked) {
      widget.onLike();
    } else {
      HapticFeedback.lightImpact();
    }
    _heartCtrl.forward(from: 0);
  }

  String _relativeTime(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    return '${t.month}月${t.day}日';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final post = widget.post;
    final image = post.viewableImages.firstOrNull;
    final isBlurred = widget.isBlurred;
    final isSaved = post.favFolderIds.isNotEmpty;

    final title = post.title.trim();
    final bodyText = post.text.trim();

    // Preserve true natural aspect ratio without cropping; only guard extreme
    // long screenshots so a single post doesn't take 5 screen heights.
    final naturalRatio = (post.width > 0 && post.height > 0)
        ? (post.width / post.height)
        : 4 / 3;
    final displayRatio = naturalRatio.clamp(0.56, 3.6);

    Widget buildCard(Key? imageKey, VoidCallback? onLoaded) => Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.25 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Author Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 10),
            child: Row(
              children: [
                JinhuanAvatar(
                  name: post.authorName,
                  imageUrl: post.authorAvatar,
                  size: 36,
                  tier: post.authorDeco.badgeTier,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Row(
                        spacing: 5,
                        children: [
                          if (!post.seen) const GalleryUnseenDot(),
                          Text(
                            _relativeTime(post.createdAt),
                            style: TextStyle(fontSize: 12, color: p.text3),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (post.tags.isNotEmpty)
                  Text(
                    post.tags.take(2).map((t) => '#$t').join(' '),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: p.primary,
                    ),
                  ),
              ],
            ),
          ),

          // Optional caption above media (compact 3-line clamp so image + actions stay crisp)
          if (title.isNotEmpty || (bodyText.isNotEmpty && image != null))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: GestureDetector(
                onTap: widget.onTapDetail,
                child: Text(
                  title.isNotEmpty ? title : bodyText,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    height: 1.42,
                    color: p.text,
                  ),
                ),
              ),
            ),

          // 2. 100% Uncropped Full-Width Media (tap for pinch-zoom lightbox, double-tap to Like)
          if (image != null)
            GestureDetector(
              onTap: isBlurred ? widget.onRevealSpoiler : widget.onTapImage,
              onDoubleTap: isBlurred ? null : _onDoubleTap,
              child: Container(
                color: p.isDark
                    ? const Color(0xFF111315)
                    : const Color(0xFFF6F6F8),
                child: AspectRatio(
                  key: imageKey,
                  aspectRatio: displayRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    alignment: Alignment.center,
                    children: [
                      ImageFiltered(
                        enabled: isBlurred,
                        imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                        child: JinhuanMediaImage(
                          sources: [
                            image.thumbnail,
                            post.thumbnail,
                            image.url,
                            post.imageUrl,
                          ],
                          decodeWidth: MediaQuery.sizeOf(context).width,
                          allowHtml: !isBlurred,
                          onLoaded: onLoaded,
                        ),
                      ),
                      if (isBlurred)
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.62),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.eye_slash,
                                  color: Colors.white,
                                  size: 16,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  '剧透遮罩 · 点击查看',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Double-tap heart burst
                      IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _heartCtrl,
                          builder: (_, _) {
                            final v = _heartCtrl.value;
                            if (v == 0 || v == 1) {
                              return const SizedBox.shrink();
                            }
                            final scale = v < 0.35
                                ? 0.5 + (v / 0.35) * 0.7
                                : 1.2 - ((v - 0.35) / 0.65) * 0.2;
                            final opacity = v < 0.7
                                ? 1.0
                                : (1.0 - (v - 0.7) / 0.3);
                            return Opacity(
                              opacity: opacity.clamp(0.0, 1.0),
                              child: Transform.scale(
                                scale: scale,
                                child: const Icon(
                                  CupertinoIcons.heart_fill,
                                  size: 76,
                                  color: Color(0xFFFF375F),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            GestureDetector(
              onDoubleTap: _onDoubleTap,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: p.surface2.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  bodyText.isNotEmpty ? bodyText : title,
                  style: TextStyle(fontSize: 15.5, height: 1.55, color: p.text),
                ),
              ),
            ),

          // 3. Clean Action Row: ❤️ 喜欢 · 💬 评论 · 🔖 收藏 · 😊 表情回应
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: Row(
              children: [
                _CardActionBtn(
                  icon: post.liked
                      ? CupertinoIcons.heart_fill
                      : CupertinoIcons.heart,
                  color: post.liked ? const Color(0xFFFF375F) : p.text2,
                  label: post.likeCount > 0 ? '${post.likeCount}' : '喜欢',
                  onTap: widget.onLike,
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onOpenReactionPicker,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.surface2.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(CupertinoIcons.smiley, size: 15, color: p.text2),
                        const SizedBox(width: 4),
                        Text(
                          '贴表情',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: p.text2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                _CardActionBtn(
                  icon: CupertinoIcons.chat_bubble,
                  color: p.text2,
                  label: post.comments.isNotEmpty
                      ? '${post.comments.length}'
                      : '评论',
                  onTap: widget.onOpenComments,
                ),
                const SizedBox(width: 10),
                _CardActionBtn(
                  icon: isSaved
                      ? CupertinoIcons.bookmark_fill
                      : CupertinoIcons.bookmark,
                  color: isSaved ? p.gold : p.text2,
                  label: '收藏',
                  onTap: widget.onOpenFavorite,
                ),
                const SizedBox(width: 10),
                _CardActionBtn(
                  icon: CupertinoIcons.arrowshape_turn_up_right,
                  color: p.text2,
                  label: '转发',
                  onTap: widget.onShare,
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: _DashedDivider(),
          ),

          // 4. Existing Emoji/Sticker Reactions Row (renders real 52dmeme.com stickers!)
          if (post.reactions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in post.reactions.take(8))
                    GestureDetector(
                      onTap: () => widget.onToggleReaction(r.emoji),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: r.mine ? p.primarySoft : p.surface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            JinhuanEmojiGlyph(
                              emojiKey: r.emoji,
                              size: 18,
                              thumb: false,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${r.count}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: r.mine ? p.primary : p.text2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

          // 5. Existing「一句回应」Pills with 1-tap +1 同感 (styled art text + stickers!)
          if (post.oneLineReplies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
              child: Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final r in post.oneLineReplies.take(4))
                    GestureDetector(
                      onTap: () => widget.onAgreeOneLine(r.id),
                      onLongPress: () => widget.onOpenOneLinePeople(r),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: r.isAgreed ? p.primarySoft : p.surface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: JinhuanReplyText(
                                compactPresets: true,
                                text: r.text,
                                maxLines: 1,
                                stickerSize: 19,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.1,
                                  color: p.text,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '+${r.count}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: p.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

          // 6. Signature 52dmeme.com inline「😊 🚀 一句回应，12 字以内」bar right on the card!
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
            child: widget.replyFrame(
              Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: p.surface2.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.primary.withValues(alpha: 0.42)),
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          widget.onOpenQuickReply(1), // 😊 Emoji/Sticker packs
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          CupertinoIcons.smiley,
                          size: 19,
                          color: p.text2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          widget.onOpenQuickReply(0), // 🚀 13 Art-Text presets
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          CupertinoIcons.rocket_fill,
                          size: 18,
                          color: p.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _replyCtrl,
                        maxLength: 12,
                        maxLines: 1,
                        textInputAction: TextInputAction.send,
                        decoration: const InputDecoration(
                          hintText: '一句回应，12 字以内',
                          counterText: '',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        onSubmitted: (value) {
                          widget.onSendQuickReply(value);
                          _replyCtrl.clear();
                        },
                      ),
                    ),
                    const SizedBox(width: 4),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _replyCtrl,
                      builder: (context, value, child) => IconButton(
                        tooltip: '发送',
                        onPressed: value.text.trim().isEmpty
                            ? null
                            : () {
                                widget.onSendQuickReply(value.text);
                                _replyCtrl.clear();
                              },
                        icon: Icon(
                          CupertinoIcons.paperplane_fill,
                          size: 17,
                          color: value.text.trim().isEmpty
                              ? p.text3
                              : p.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return GallerySeenRegion(
      key: ValueKey(post.id),
      postId: post.id,
      unseen: !post.seen && !isBlurred,
      waitForImage: image != null,
      builder: buildCard,
    );
  }
}

class _CardActionBtn extends StatelessWidget {
  const _CardActionBtn({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Interactive Full-Screen Pinch-to-Zoom Lightbox
// =============================================================================

// =============================================================================
// Quick One-Line Reply Sheet (😊 52dmeme.com Sticker Packs + 🚀 13 Art Presets)
// =============================================================================

class _QuickOneLineReplySheet extends ConsumerStatefulWidget {
  const _QuickOneLineReplySheet({required this.postId, this.initialPanel = 0});

  final int postId;
  final int initialPanel;

  @override
  ConsumerState<_QuickOneLineReplySheet> createState() =>
      _QuickOneLineReplySheetState();
}

class _QuickOneLineReplySheetState
    extends ConsumerState<_QuickOneLineReplySheet> {
  final _ctrl = TextEditingController();
  late int _panelMode; // 0 = 🚀 Art presets, 1 = 😊 Emoji & Sticker packs

  @override
  void initState() {
    super.initState();
    _panelMode = widget.initialPanel;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _send(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    ref.read(galleryProvider.notifier).addOneLineReply(widget.postId, clean);
    Navigator.of(context).pop();
    JinhuanToast.show(context, '一句回应已发送');
  }

  void _insertToken(String token) {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final next = text.replaceRange(start, end, token);
    _ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final post = ref.watch(galleryProvider).postById(widget.postId);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, bottomInset + 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4.5,
                decoration: BoxDecoration(
                  color: p.text3.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                GestureDetector(
                  onTap: () => setState(() => _panelMode = 1),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _panelMode == 1 ? p.primarySoft : p.surface2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      CupertinoIcons.smiley,
                      size: 20,
                      color: _panelMode == 1 ? p.primary : p.text2,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => setState(() => _panelMode = 0),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _panelMode == 0 ? p.primarySoft : p.surface2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      CupertinoIcons.rocket_fill,
                      size: 19,
                      color: _panelMode == 0 ? p.primary : p.text2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    decoration: const InputDecoration(hintText: '一句回应，12 字以内'),
                    onSubmitted: _send,
                  ),
                ),
                const SizedBox(width: 8),
                CupertinoButton.filled(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 10,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () => _send(_ctrl.text),
                  child: const Text('发送', style: TextStyle(fontSize: 14)),
                ),
              ],
            ),

            if (post != null && post.oneLineReplies.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in post.oneLineReplies.take(6))
                    GestureDetector(
                      onTap: () => ref
                          .read(galleryProvider.notifier)
                          .toggleOneLineAgree(widget.postId, r.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: r.isAgreed ? p.primarySoft : p.surface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            JinhuanReplyText(
                              compactPresets: true,
                              text: r.text,
                              stickerSize: 18,
                              style: TextStyle(fontSize: 13, color: p.text),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '+${r.count}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: p.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],

            const SizedBox(height: 14),

            if (_panelMode == 0)
              Wrap(
                spacing: 8,
                runSpacing: 9,
                children: [
                  for (var i = 0; i < kJinhuanBoostPresets.length; i++)
                    GestureDetector(
                      onTap: () => _send(kJinhuanBoostPresets[i]),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.isDark
                              ? const Color(0xFF1D2E26)
                              : const Color(0xFF172D25),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: JinhuanBoostArtText(
                          text: kJinhuanBoostPresets[i],
                          presetIndex: i,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                ],
              )
            else
              JinhuanEmojiPickerBoard(height: 280, onPick: _insertToken),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Quick Comments Drawer with 52dmeme.com Emoji & Sticker Pack Picker
// =============================================================================

class _QuickCommentsSheet extends ConsumerStatefulWidget {
  const _QuickCommentsSheet({required this.postId});

  final int postId;

  @override
  ConsumerState<_QuickCommentsSheet> createState() =>
      _QuickCommentsSheetState();
}

class _QuickCommentsSheetState extends ConsumerState<_QuickCommentsSheet> {
  final _commentCtrl = TextEditingController();
  bool _showEmojiBoard = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  void _insertEmoji(String token) {
    final text = _commentCtrl.text;
    final sel = _commentCtrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final next = text.replaceRange(start, end, token);
    _commentCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
  }

  void _sendComment() {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    ref.read(galleryProvider.notifier).addComment(widget.postId, text);
    _commentCtrl.clear();
    setState(() => _showEmojiBoard = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final post = ref.watch(galleryProvider).postById(widget.postId);
    final comments = post?.comments ?? const [];
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.68,
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4.5,
              decoration: BoxDecoration(
                color: p.text3.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 10),
              child: Row(
                children: [
                  Text(
                    '评论区 (${comments.length})',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                    ),
                  ),
                  const Spacer(),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(32, 32),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Icon(
                      CupertinoIcons.xmark_circle_fill,
                      size: 24,
                      color: p.text3.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 0.5, thickness: 0.5, color: p.line),
            Expanded(
              child: comments.isEmpty
                  ? Center(
                      child: Text(
                        '还没有评论，快来抢沙发',
                        style: TextStyle(fontSize: 14, color: p.text3),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      itemCount: comments.length,
                      itemBuilder: (_, i) {
                        final c = comments[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              JinhuanAvatar(
                                name: c.name,
                                imageUrl: c.avatar,
                                size: 32,
                                tier: c.deco.badgeTier,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.name,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: p.text2,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    JinhuanReplyText(
                                      compactPresets: true,
                                      text: c.body,
                                      stickerSize: 22,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        height: 1.45,
                                        color: p.text,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Divider(height: 0.5, thickness: 0.5, color: p.line),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => setState(
                            () => _showEmojiBoard = !_showEmojiBoard,
                          ),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: _showEmojiBoard
                                  ? p.primarySoft
                                  : p.surface2,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              CupertinoIcons.smiley,
                              size: 20,
                              color: _showEmojiBoard ? p.primary : p.text2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _commentCtrl,
                            decoration: const InputDecoration(
                              hintText: '发表一条评论…',
                            ),
                            onSubmitted: (_) => _sendComment(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        CupertinoButton.filled(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          onPressed: _sendComment,
                          child: const Text(
                            '发送',
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                    if (_showEmojiBoard) ...[
                      const SizedBox(height: 10),
                      JinhuanEmojiPickerBoard(
                        height: 240,
                        onPick: _insertEmoji,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Filter Pill & Optional Compact 2-Column Grid
// =============================================================================

class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) {
    final color = context.jinhuan.line.withValues(alpha: 0.72);
    return SizedBox(
      height: 10,
      child: CustomPaint(painter: _DashedDividerPainter(color)),
    );
  }
}

class _DashedDividerPainter extends CustomPainter {
  _DashedDividerPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 0.7;
    for (double x = 0; x < size.width; x += 5) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + 2.5, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashedDividerPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ConditionPill extends StatelessWidget {
  const _ConditionPill({required this.text, this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.primarySoft,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          child: Text(
            text,
            style: TextStyle(
              color: p.primary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _GalleryDayHeader extends StatelessWidget {
  const _GalleryDayHeader({
    required this.label,
    required this.count,
    required this.unseenCount,
    required this.isToday,
    required this.collapsed,
    required this.onTap,
  });

  final String label;
  final int count;
  final int unseenCount;
  final bool isToday;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: p.text,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (isToday) ...[
              const SizedBox(width: 6),
              Text('今天', style: TextStyle(color: p.text3, fontSize: 12.5)),
            ],
            const SizedBox(width: 8),
            Text(
              '本次 $count 张',
              style: TextStyle(color: p.text3, fontSize: 12.5),
            ),
            if (unseenCount > 0) ...[
              const SizedBox(width: 6),
              Text(
                '$unseenCount 未看',
                style: TextStyle(
                  color: p.primary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const Spacer(),
            Text(
              collapsed ? '展开' : '收起',
              style: TextStyle(color: p.text3, fontSize: 12.5),
            ),
            const SizedBox(width: 3),
            Icon(
              collapsed
                  ? CupertinoIcons.chevron_down
                  : CupertinoIcons.chevron_up,
              size: 15,
              color: p.text3,
            ),
          ],
        ),
      ),
    );
  }
}

class _GalleryPaperTexturePainter extends CustomPainter {
  const _GalleryPaperTexturePainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = (isDark ? const Color(0xffb7ce78) : const Color(0xff1f6b4f))
          .withValues(alpha: isDark ? 0.024 : 0.025)
      ..strokeWidth = 0.7;
    for (double offset = -size.height; offset < size.width; offset += 14) {
      canvas.drawLine(
        Offset(offset, 0),
        Offset(offset + size.height, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GalleryPaperTexturePainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _MinimalFilterPill extends StatelessWidget {
  const _MinimalFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? p.primary : p.surface,
            borderRadius: BorderRadius.circular(999),
            border: selected ? null : Border.all(color: p.line),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.1,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? p.primaryInk : p.text2,
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentItem extends StatelessWidget {
  const _SegmentItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? p.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected
              ? [const BoxShadow(color: Color(0x16000000), blurRadius: 4)]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? p.text : p.text2,
          ),
        ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: p.surface2,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: p.text2),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12, color: p.text2)),
          ],
        ),
      ),
    );
  }
}

class _CompactGridCard extends StatelessWidget {
  const _CompactGridCard({
    super.key,
    required this.post,
    required this.isBlurred,
    required this.onTap,
    required this.onRevealSpoiler,
    required this.onToggleLike,
    required this.onOpenFavorite,
  });

  final MemePost post;
  final bool isBlurred;
  final VoidCallback onTap;
  final VoidCallback onRevealSpoiler;
  final VoidCallback onToggleLike;
  final VoidCallback onOpenFavorite;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final image = post.viewableImages.firstOrNull;
    final rawRatio = (post.width > 0 && post.height > 0)
        ? post.width / post.height
        : 4 / 3;
    final caption = post.title.trim().isNotEmpty
        ? post.title.trim()
        : post.text.trim();
    final isSaved = post.favFolderIds.isNotEmpty;

    Widget buildCard(Key? imageKey, VoidCallback? onLoaded) => GestureDetector(
      onTap: isBlurred ? onRevealSpoiler : onTap,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (image != null)
              AspectRatio(
                key: imageKey,
                aspectRatio: rawRatio.clamp(0.65, 1.55),
                child: ImageFiltered(
                  enabled: isBlurred,
                  imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: JinhuanMediaImage(
                    sources: [
                      image.thumbnail,
                      post.thumbnail,
                      image.url,
                      post.imageUrl,
                    ],
                    decodeWidth: MediaQuery.sizeOf(context).width * 0.5,
                    fit: BoxFit.cover,
                    allowHtml: !isBlurred,
                    onLoaded: onLoaded,
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                color: p.surface2.withValues(alpha: 0.45),
                child: Text(
                  caption.isNotEmpty ? caption : '文字梗图',
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, height: 1.5, color: p.text),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
              child: Row(
                children: [
                  JinhuanAvatar(
                    name: post.authorName,
                    imageUrl: post.authorAvatar,
                    size: 20,
                    tier: 0,
                  ),
                  const SizedBox(width: 6),
                  if (!post.seen) ...[
                    const GalleryUnseenDot(),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      post.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.text2),
                    ),
                  ),
                  GestureDetector(
                    onTap: onToggleLike,
                    child: Icon(
                      post.liked
                          ? CupertinoIcons.heart_fill
                          : CupertinoIcons.heart,
                      size: 15,
                      color: post.liked ? p.like : p.text3,
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: onOpenFavorite,
                    child: Icon(
                      isSaved
                          ? CupertinoIcons.bookmark_fill
                          : CupertinoIcons.bookmark,
                      size: 15,
                      color: isSaved ? p.gold : p.text3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return GallerySeenRegion(
      key: ValueKey(post.id),
      postId: post.id,
      unseen: !post.seen && !isBlurred,
      waitForImage: image != null,
      builder: buildCard,
    );
  }
}

/// 独立的发图人多选底部弹窗（最多 20 位，对齐网页端 `/api/authors`）。
class _GalleryAuthorPickerSheet extends ConsumerStatefulWidget {
  const _GalleryAuthorPickerSheet({
    required this.initialAuthors,
    required this.initialNames,
    this.nsfw,
  });

  final List<String> initialAuthors;
  final Map<String, String> initialNames;
  final String? nsfw;

  @override
  ConsumerState<_GalleryAuthorPickerSheet> createState() =>
      _GalleryAuthorPickerSheetState();
}

class _GalleryAuthorPickerSheetState
    extends ConsumerState<_GalleryAuthorPickerSheet> {
  final _searchCtrl = TextEditingController();
  late final Set<String> _selected = {...widget.initialAuthors};
  late final Map<String, String> _names = {...widget.initialNames};
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => _load(''));
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load(String query) async {
    final seq = ++_seq;
    setState(() => _loading = true);
    try {
      final list = await ref
          .read(jinhuanApiClientProvider)
          .getGalleryAuthors(query: query.trim(), nsfw: widget.nsfw);
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = const [];
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
              child: Row(
                children: [
                  Text(
                    '按发图人筛选',
                    style: TextStyle(
                      color: p.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_selected.isNotEmpty)
                    Text(
                      '${_selected.length}/20',
                      style: TextStyle(fontSize: 12.5, color: p.primary),
                    ),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      CupertinoIcons.xmark_circle_fill,
                      color: p.text3.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: CupertinoSearchTextField(
                controller: _searchCtrl,
                placeholder: '搜索昵称或用户名',
                style: TextStyle(color: p.text, fontSize: 14.5),
                onChanged: _load,
              ),
            ),
            if (_selected.isNotEmpty)
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final username in _selected)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InputChip(
                          label: Text(
                            _names[username] ?? username,
                            style: const TextStyle(fontSize: 12),
                          ),
                          visualDensity: VisualDensity.compact,
                          onDeleted: () =>
                              setState(() => _selected.remove(username)),
                        ),
                      ),
                  ],
                ),
              ),
            Divider(height: 1, color: p.line),
            Expanded(
              child: _loading
                  ? const Center(
                      child: JinhuanLoading(size: JinhuanLoadingSize.sm),
                    )
                  : _items.isEmpty
                  ? Center(
                      child: Text(
                        '没有找到匹配的发图人',
                        style: TextStyle(color: p.text3),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _items.length,
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        final username = item['username']?.toString() ?? '';
                        final name = item['name']?.toString() ?? username;
                        final postsCount = (item['posts'] as num?)?.toInt();
                        final checked = _selected.contains(username);
                        return ListTile(
                          leading: JinhuanAvatar(
                            name: name,
                            imageUrl: item['avatar']?.toString(),
                            size: 34,
                          ),
                          title: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            postsCount == null
                                ? '@$username'
                                : '@$username · $postsCount 张',
                            style: TextStyle(color: p.text3, fontSize: 12),
                          ),
                          trailing: Icon(
                            checked
                                ? CupertinoIcons.checkmark_circle_fill
                                : CupertinoIcons.circle,
                            color: checked ? p.primary : p.text3,
                            size: 20,
                          ),
                          onTap: username.isEmpty
                              ? null
                              : () => setState(() {
                                  if (checked) {
                                    _selected.remove(username);
                                  } else if (_selected.length < 20) {
                                    _selected.add(username);
                                    _names[username] = name;
                                  }
                                }),
                        );
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _selected.clear()),
                        child: const Text('清空'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).pop((
                          authors: _selected.toList(),
                          names: _names,
                        )),
                        child: const Text('应用'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
