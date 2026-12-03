import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/gallery_model.dart';
import '../../data/repositories/gallery_repository.dart';
import '../../data/repositories/session_repository.dart';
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

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 420) {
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
    final result = await showModalBottomSheet<GalleryFilters>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => GalleryFilterSheet(
        tags: state.selectedTag?.split(',').toSet() ?? {},
        onlyUnseen: state.onlyUnseen,
        text: state.textFilter,
      ),
    );
    if (result == null || !mounted) return;
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    await ref
        .read(galleryProvider.notifier)
        .applyFilters(
          tags: result.tags,
          onlyUnseen: result.onlyUnseen,
          text: result.text,
          contentMode: result.contentMode,
        );
  }

  void _openPublish() {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const PublishMemeSheet(),
    );
  }

  void _openQuickComments(MemePost post) {
    ref.read(galleryProvider.notifier).loadComments(post.id);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (_) => _QuickCommentsSheet(postId: post.id),
    );
  }

  void _openQuickOneLineReply(MemePost post, {int initialPanel = 0}) {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _QuickOneLineReplySheet(postId: post.id, initialPanel: initialPanel),
    );
  }

  void _openReactionPicker(MemePost post) {
    if (!ref.read(sessionProvider).isLoggedIn) {
      showJinhuanAuthSheet(context);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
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

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final state = ref.watch(galleryProvider);
    final notifier = ref.read(galleryProvider.notifier);
    final contentMode = ref.watch(
      appPreferencesProvider.select((prefs) => prefs.galleryContentMode),
    );
    final posts = state.filteredPosts.where(contentMode.includes).toList();
    final bottomPad = MediaQuery.paddingOf(context).bottom + 94;

    return Scaffold(
      backgroundColor: p.bg,
      body: RefreshIndicator(
        color: p.primary,
        edgeOffset: MediaQuery.paddingOf(context).top + 56,
        onRefresh: notifier.refresh,
        child: CustomScrollView(
          controller: _scrollCtrl,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            // Clean Apple iOS 26 Header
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
                  onPressed: () => setState(() => _compactGrid = !_compactGrid),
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

            // Single clean horizontal filter strip
            SliverToBoxAdapter(
              child: SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _MinimalFilterPill(
                      label: '最新',
                      selected:
                          state.sortMode == GallerySortMode.newest &&
                          state.selectedDay == null,
                      onTap: () => notifier.setSortMode(GallerySortMode.newest),
                    ),
                    _MinimalFilterPill(
                      label: '最热',
                      selected: state.sortMode == GallerySortMode.hot,
                      onTap: () => notifier.setSortMode(GallerySortMode.hot),
                    ),
                    _MinimalFilterPill(
                      label: '精选',
                      selected: state.sortMode == GallerySortMode.featured,
                      onTap: () =>
                          notifier.setSortMode(GallerySortMode.featured),
                    ),
                    _MinimalFilterPill(
                      label: '筛选',
                      selected:
                          state.selectedTag != null ||
                          state.onlyUnseen ||
                          state.textFilter != null,
                      onTap: () => _openFilters(state),
                    ),
                    for (final d in state.days.take(7))
                      _MinimalFilterPill(
                        label: '${d.label} · ${d.count}',
                        selected: state.selectedDay == d.day,
                        onTap: () => notifier.selectDay(d.day),
                      ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 8)),

            if (state.isLoading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CupertinoActivityIndicator(radius: 13)),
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
                          state.errorMessage ?? '暂无梗图内容',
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
                sliver: SliverToBoxAdapter(
                  child: _CleanMasonryGrid(
                    posts: posts,
                    revealedIds: state.revealedSpoilerIds,
                    blurSensitive: contentMode != GalleryContentMode.show,
                    onTapPost: _openDetail,
                    onRevealSpoiler: notifier.revealSpoiler,
                    onToggleLike: _handleLike,
                    onOpenFavorite: _openFavorite,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(14, 0, 14, bottomPad),
                sliver: SliverList.separated(
                  itemCount: posts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (ctx, i) {
                    final post = posts[i];
                    return _SingleColumnMemeCard(
                      post: post,
                      isBlurred:
                          contentMode != GalleryContentMode.show &&
                          post.isSensitive &&
                          !state.revealedSpoilerIds.contains(post.id),
                      onRevealSpoiler: () => notifier.revealSpoiler(post.id),
                      onTapImage: () => _openLightbox(post),
                      onTapDetail: () => _openDetail(post),
                      onLike: () => _handleLike(post),
                      onOpenComments: () => _openQuickComments(post),
                      onOpenFavorite: () => _openFavorite(post),
                      onOpenReactionPicker: () => _openReactionPicker(post),
                      onToggleReaction: (emojiKey) {
                        if (!ref.read(sessionProvider).isLoggedIn) {
                          showJinhuanAuthSheet(context);
                          return;
                        }
                        notifier.toggleReaction(post.id, emojiKey);
                      },
                      onOpenQuickReply: (panel) =>
                          _openQuickOneLineReply(post, initialPanel: panel),
                      onAgreeOneLine: (replyId) {
                        if (!ref.read(sessionProvider).isLoggedIn) {
                          showJinhuanAuthSheet(context);
                          return;
                        }
                        HapticFeedback.selectionClick();
                        notifier.toggleOneLineAgree(post.id, replyId);
                      },
                    );
                  },
                ),
              ),

            if (state.isLoadingMore)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(bottom: bottomPad),
                  child: const Center(child: CupertinoActivityIndicator()),
                ),
              ),
          ],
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
    required this.onOpenReactionPicker,
    required this.onToggleReaction,
    required this.onOpenQuickReply,
    required this.onAgreeOneLine,
  });

  final MemePost post;
  final bool isBlurred;
  final VoidCallback onRevealSpoiler;
  final VoidCallback onTapImage;
  final VoidCallback onTapDetail;
  final VoidCallback onLike;
  final VoidCallback onOpenComments;
  final VoidCallback onOpenFavorite;
  final VoidCallback onOpenReactionPicker;
  final ValueChanged<String> onToggleReaction;
  final ValueChanged<int> onOpenQuickReply;
  final ValueChanged<String> onAgreeOneLine;

  @override
  State<_SingleColumnMemeCard> createState() => _SingleColumnMemeCardState();
}

class _SingleColumnMemeCardState extends State<_SingleColumnMemeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _heartCtrl;

  @override
  void initState() {
    super.initState();
    _heartCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
  }

  @override
  void dispose() {
    _heartCtrl.dispose();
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

    Widget buildCard(VoidCallback? onLoaded) => Container(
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
                  aspectRatio: displayRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    alignment: Alignment.center,
                    children: [
                      ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: isBlurred ? 26 : 0,
                          sigmaY: isBlurred ? 26 : 0,
                        ),
                        child: JinhuanMediaImage(
                          sources: [
                            image.thumbnail,
                            post.thumbnail,
                            image.url,
                            post.imageUrl,
                          ],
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
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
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
                const SizedBox(width: 16),
                _CardActionBtn(
                  icon: CupertinoIcons.chat_bubble,
                  color: p.text2,
                  label: post.comments.isNotEmpty
                      ? '${post.comments.length}'
                      : '评论',
                  onTap: widget.onOpenComments,
                ),
                const SizedBox(width: 16),
                _CardActionBtn(
                  icon: isSaved
                      ? CupertinoIcons.bookmark_fill
                      : CupertinoIcons.bookmark,
                  color: isSaved ? p.gold : p.text2,
                  label: isSaved ? '已藏' : '收藏',
                  onTap: widget.onOpenFavorite,
                ),
                const Spacer(),
                // Quick add emoji/sticker reaction button
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onOpenReactionPicker,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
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
              ],
            ),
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
                                text: r.text,
                                maxLines: 1,
                                stickerSize: 19,
                                style: TextStyle(
                                  fontSize: 13,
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
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: p.surface2.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(999),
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
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onOpenQuickReply(0),
                      child: Text(
                        '一句回应，12 字以内',
                        style: TextStyle(fontSize: 13.5, color: p.text3),
                      ),
                    ),
                  ),
                ],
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
      padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? p.primary : p.surface,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? p.primaryInk : p.text2,
            ),
          ),
        ),
      ),
    );
  }
}

class _CleanMasonryGrid extends StatelessWidget {
  const _CleanMasonryGrid({
    required this.posts,
    required this.revealedIds,
    required this.blurSensitive,
    required this.onTapPost,
    required this.onRevealSpoiler,
    required this.onToggleLike,
    required this.onOpenFavorite,
  });

  final List<MemePost> posts;
  final Set<int> revealedIds;
  final bool blurSensitive;
  final ValueChanged<MemePost> onTapPost;
  final ValueChanged<int> onRevealSpoiler;
  final ValueChanged<MemePost> onToggleLike;
  final ValueChanged<MemePost> onOpenFavorite;

  @override
  Widget build(BuildContext context) {
    final left = <MemePost>[];
    final right = <MemePost>[];
    double leftH = 0;
    double rightH = 0;

    for (final post in posts) {
      final rawRatio = (post.width > 0 && post.height > 0)
          ? post.width / post.height
          : 4 / 3;
      final ratio = rawRatio.clamp(0.62, 1.55);
      final estH = (1 / ratio) + (post.title.isNotEmpty ? 0.35 : 0.2);
      if (leftH <= rightH) {
        left.add(post);
        leftH += estH;
      } else {
        right.add(post);
        rightH += estH;
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            children: [
              for (final post in left) ...[
                _CompactGridCard(
                  post: post,
                  isBlurred:
                      blurSensitive &&
                      post.isSensitive &&
                      !revealedIds.contains(post.id),
                  onTap: () => onTapPost(post),
                  onRevealSpoiler: () => onRevealSpoiler(post.id),
                  onToggleLike: () => onToggleLike(post),
                  onOpenFavorite: () => onOpenFavorite(post),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            children: [
              for (final post in right) ...[
                _CompactGridCard(
                  post: post,
                  isBlurred:
                      blurSensitive &&
                      post.isSensitive &&
                      !revealedIds.contains(post.id),
                  onTap: () => onTapPost(post),
                  onRevealSpoiler: () => onRevealSpoiler(post.id),
                  onToggleLike: () => onToggleLike(post),
                  onOpenFavorite: () => onOpenFavorite(post),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CompactGridCard extends StatelessWidget {
  const _CompactGridCard({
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

    Widget buildCard(VoidCallback? onLoaded) => GestureDetector(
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
                aspectRatio: rawRatio.clamp(0.65, 1.55),
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: isBlurred ? 18 : 0,
                    sigmaY: isBlurred ? 18 : 0,
                  ),
                  child: JinhuanMediaImage(
                    sources: [
                      image.thumbnail,
                      post.thumbnail,
                      image.url,
                      post.imageUrl,
                    ],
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
