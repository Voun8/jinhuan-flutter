import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/meme_artwork_card.dart';
import '../../data/models/gallery_model.dart';
import '../../data/repositories/gallery_repository.dart';
import 'folders_sheet.dart';
import 'gallery_helpers.dart';

/// Full detail screen for a [MemePost] including full artwork viewer,
/// spoiler reveal, emoji reaction bar, 一句回应 (One-Line Replies) with +1同感,
/// and live 评论区 (Comments) composer.
class MemeDetailScreen extends ConsumerStatefulWidget {
  const MemeDetailScreen({
    super.key,
    required this.postId,
    this.initialPost,
    this.onTapTag,
  });

  final int postId;
  final MemePost? initialPost;
  final ValueChanged<String>? onTapTag;

  @override
  ConsumerState<MemeDetailScreen> createState() => _MemeDetailScreenState();
}

class _MemeDetailScreenState extends ConsumerState<MemeDetailScreen> {
  final TextEditingController _oneLineController = TextEditingController();
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  MemeComment? _replyingTo;

  static const List<String> _quickOneLiners = [
    '过于真实',
    '已存图发群',
    '这就是现在的我',
    '请把工位监控撤走',
    '摸鱼人集合',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(galleryProvider.notifier).markSeen(widget.postId);
      }
    });
  }

  @override
  void dispose() {
    _oneLineController.dispose();
    _commentController.dispose();
    _commentFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _submitOneLine(int postId, [String? presetText]) async {
    final text = (presetText ?? _oneLineController.text).trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    await ref.read(galleryProvider.notifier).submitOneLineReply(postId, text);
    if (presetText == null) {
      _oneLineController.clear();
    }
    if (!mounted) return;
    JinhuanToast.show(
      context,
      '已贴上一句回应：「$text」',
      type: JinhuanToastType.success,
    );
  }

  Future<void> _submitComment(int postId) async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    final replyTarget = _replyingTo;
    await ref
        .read(galleryProvider.notifier)
        .addComment(postId, text, replyTo: replyTarget);
    _commentController.clear();
    setState(() => _replyingTo = null);
    if (!mounted) return;
    JinhuanToast.show(context, '评论已发送', type: JinhuanToastType.success);
    // Scroll gently to bottom so user sees their freshly posted comment.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _openLightbox(BuildContext context, MemePost post) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.9),
      builder: (dialogCtx) {
        return GestureDetector(
          onTap: () => Navigator.of(dialogCtx).pop(),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              elevation: 0,
              title: Text(
                post.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
              leading: IconButton(
                icon: const Icon(LucideIcons.x, color: Colors.white),
                onPressed: () => Navigator.of(dialogCtx).pop(),
              ),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 3.5,
                  child: MemeArtworkBox(
                    imageUrl: post.imageUrl,
                    artworkKey: post.artworkKey ?? 'meme_${post.id}',
                    title: post.title,
                    subtitle: post.text,
                    tags: post.tags,
                    aspectRatio: resolvePostAspectRatio(post, compact: false),
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;
    final gallery = ref.watch(galleryProvider);
    final post = gallery.posts
            .where((e) => e.id == widget.postId)
            .firstOrNull ??
        widget.initialPost;

    if (post == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('梗图详情')),
        body: const JinhuanEmptyState(
          icon: LucideIcons.imageOff,
          title: '找不到这条梗图',
          subtitle: '可能已被作者收回，回图廊看看别的快乐吧',
        ),
      );
    }

    final isRevealed = gallery.revealedSpoilerIds.contains(post.id);
    final showBlur = post.spoiler && !isRevealed;
    final sortedReplies = [...post.oneLineReplies]
      ..sort((a, b) => b.count.compareTo(a.count));

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: p.surface2,
                borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
                border: Border.all(color: p.line),
              ),
              child: Text(
                '#${post.id}',
                style: JinhuanTheme.tabular(
                  TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.text2,
                  ),
                ),
              ),
            ),
            if (post.series != null && post.series!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(
                      JinhuanColors.radiusPill,
                    ),
                    border: Border.all(
                      color: p.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.layers, size: 12, color: p.primary),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          post.series!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: p.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          LiquidGlassIconButton(
            size: 36,
            iconSize: 17.5,
            tooltip: post.isFavorited ? '已收藏到文件夹' : '收藏到文件夹',
            onPressed: () => FoldersSheet.showForPost(context, post.id),
            icon: post.isFavorited
                ? LucideIcons.bookmarkCheck
                : LucideIcons.bookmark,
            iconColor: post.isFavorited ? p.primary : p.text,
            tintColor: post.isFavorited ? p.primary : null,
          ),
          const SizedBox(width: 6),
          LiquidGlassIconButton(
            size: 36,
            iconSize: 17.5,
            tooltip: '复制梗图编号',
            onPressed: () {
              Clipboard.setData(
                ClipboardData(text: '尽欢图廊 #${post.id} · ${post.title}'),
              );
              JinhuanToast.show(
                context,
                '已复制梗图编号 #${post.id}',
                type: JinhuanToastType.info,
              );
            },
            icon: LucideIcons.share2,
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                // Author header card
                Row(
                  children: [
                    JinhuanAvatar(
                      name: post.authorName,
                      imageUrl: post.authorAvatar,
                      size: 42,
                      tier: post.authorDeco.badgeTier,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FancyNameText(
                            name: post.authorName,
                            deco: post.authorDeco.toJson(),
                            style: textTheme.titleSmall?.copyWith(fontSize: 14.5),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '@${post.authorUsername} · ${formatRelativeTime(post.createdAt)} · ${post.day}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: p.text3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (post.featured)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.goldSoft,
                          borderRadius: BorderRadius.circular(
                            JinhuanColors.radiusPill,
                          ),
                          border: Border.all(
                            color: p.gold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.sparkles, size: 12, color: p.gold),
                            const SizedBox(width: 4),
                            Text(
                              '精选',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                // Full Artwork Viewer or Editorial Text Post Card
                if (!post.isTextOnly)
                  GestureDetector(
                    onTap: showBlur
                        ? () {
                            HapticFeedback.lightImpact();
                            ref
                                .read(galleryProvider.notifier)
                                .revealSpoiler(post.id);
                          }
                        : () => _openLightbox(context, post),
                    child: Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              JinhuanColors.radiusCard,
                            ),
                            border: Border.all(color: p.line),
                            boxShadow: [p.cardShadow],
                          ),
                          child: MemeArtworkBox(
                            imageUrl: post.imageUrl,
                            artworkKey: post.artworkKey ?? 'meme_${post.id}',
                            title: post.title,
                            subtitle: post.text,
                            tags: post.tags,
                            aspectRatio: resolvePostAspectRatio(
                              post,
                              compact: false,
                            ),
                            borderRadius: BorderRadius.circular(
                              JinhuanColors.radiusCard - 1,
                            ),
                            blurred: showBlur,
                            blurLabel: '高能防剧透遮罩 · 点击揭开原图',
                            onRevealBlur: () {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(galleryProvider.notifier)
                                  .revealSpoiler(post.id);
                            },
                          ),
                        ),
                        if (!showBlur)
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.56),
                                borderRadius: BorderRadius.circular(
                                  JinhuanColors.radiusPill,
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.maximize2,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    '全屏查看',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  JinhuanSurfaceCard(
                    padding: const EdgeInsets.all(18),
                    color: p.isDark
                        ? const Color(0xFF213A2F)
                        : const Color(0xFFF3F6EC),
                    borderColor: p.primary.withValues(alpha: 0.25),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.quote, size: 18, color: p.primary),
                            const SizedBox(width: 6),
                            Text(
                              '纯文字段子',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: p.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          post.text,
                          style: textTheme.bodyLarge?.copyWith(height: 1.7),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 14),

                // Title & Caption
                Text(post.title, style: textTheme.headlineSmall),
                if (post.text.isNotEmpty && !post.isTextOnly) ...[
                  const SizedBox(height: 8),
                  Text(
                    post.text,
                    style: textTheme.bodyMedium?.copyWith(
                      color: p.text2,
                      height: 1.6,
                    ),
                  ),
                ],

                // Tags
                if (post.tags.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: post.tags
                        .map(
                          (tag) => JinhuanTagChip(
                            label: tag,
                            showHash: true,
                            onTap: widget.onTapTag == null
                                ? null
                                : () {
                                    widget.onTapTag!(tag);
                                    Navigator.of(context).pop();
                                  },
                          ),
                        )
                        .toList(),
                  ),
                ],

                const SizedBox(height: 16),

                // Like, Save-to-Folder & Full Emoji Reactions Panel
                JinhuanSurfaceCard(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          // Like button
                          Expanded(
                            child: _DetailActionButton(
                              active: post.liked,
                              activeColor: p.like,
                              activeBg: p.likeSoft,
                              icon: LucideIcons.heart,
                              label: post.liked
                                  ? '已点赞 · ${post.likeCount}'
                                  : '赞一个 · ${post.likeCount}',
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(galleryProvider.notifier)
                                    .toggleLike(post.id);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Save to folder button
                          Expanded(
                            child: _DetailActionButton(
                              active: post.isFavorited,
                              activeColor: p.primary,
                              activeBg: p.primarySoft,
                              icon: post.isFavorited
                                  ? LucideIcons.bookmarkCheck
                                  : LucideIcons.bookmarkPlus,
                              label: post.isFavorited
                                  ? '已收藏 (${post.favFolderIds.length})'
                                  : '收入收藏夹',
                              onTap: () =>
                                  FoldersSheet.showForPost(context, post.id),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),
                      Divider(height: 1, color: p.line.withValues(alpha: 0.7)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ...post.reactions.map((reaction) {
                            final active = reaction.mine;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(galleryProvider.notifier)
                                    .toggleReaction(post.id, reaction.emoji);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5.5,
                                ),
                                decoration: BoxDecoration(
                                  color: active ? p.primarySoft : p.surface2,
                                  borderRadius: BorderRadius.circular(
                                    JinhuanColors.radiusPill,
                                  ),
                                  border: Border.all(
                                    color: active
                                        ? p.primary.withValues(alpha: 0.55)
                                        : p.line,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      reaction.emoji,
                                      style: const TextStyle(fontSize: 15),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${reaction.count}',
                                      style: JinhuanTheme.tabular(
                                        TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: active ? p.primary : p.text,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                          // Full Emoji Picker trigger
                          GestureDetector(
                            onTap: () => showReactionPickerSheet(
                              context,
                              existingReactions: post.reactions,
                              onSelectEmoji: (emoji) => ref
                                  .read(galleryProvider.notifier)
                                  .toggleReaction(post.id, emoji),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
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
                                  Icon(
                                    LucideIcons.smilePlus,
                                    size: 14,
                                    color: p.primary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '贴表情',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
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
                  ),
                ),

                const SizedBox(height: 18),

                // Dedicated 一句回应 (One-Line Replies) section
                JinhuanSectionHeader(
                  padding: const EdgeInsets.only(bottom: 10),
                  icon: LucideIcons.messageSquareQuote,
                  title: '一句回应',
                  subtitle: '点击胶囊 +1同感，或留一句你的神补刀',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(
                        JinhuanColors.radiusPill,
                      ),
                    ),
                    child: Text(
                      '${post.replyTotal} 人同感',
                      style: JinhuanTheme.tabular(
                        TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: p.primary,
                        ),
                      ),
                    ),
                  ),
                ),

                JinhuanSurfaceCard(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (sortedReplies.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            '还没有人留一句回应，抢个沙发神吐槽吧！',
                            style: textTheme.bodySmall?.copyWith(
                              color: p.text3,
                            ),
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: sortedReplies.map((reply) {
                            final agreed = reply.isAgreed;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(galleryProvider.notifier)
                                    .agreeOneLineReply(post.id, reply.text);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  7,
                                  8,
                                  7,
                                ),
                                decoration: BoxDecoration(
                                  color: agreed ? p.primarySoft : p.surface2,
                                  borderRadius: BorderRadius.circular(
                                    JinhuanColors.radiusPill,
                                  ),
                                  border: Border.all(
                                    color: agreed
                                        ? p.primary.withValues(alpha: 0.6)
                                        : p.line,
                                    width: agreed ? 1.3 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        reply.text,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: agreed ? p.primary : p.text,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: agreed ? p.primary : p.surface,
                                        borderRadius: BorderRadius.circular(
                                          JinhuanColors.radiusPill,
                                        ),
                                        border: Border.all(
                                          color: agreed ? p.primary : p.line,
                                        ),
                                      ),
                                      child: Text(
                                        '+1同感 ${reply.count}',
                                        style: JinhuanTheme.tabular(
                                          TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: agreed
                                                ? p.primaryInk
                                                : p.text2,
                                            height: 1.1,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      const SizedBox(height: 12),

                      // Inline One-Line Reply composer
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _oneLineController,
                              maxLength: 24,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _submitOneLine(post.id),
                              decoration: const InputDecoration(
                                hintText: '写一句神回应（最多24字）...',
                                counterText: '',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () => _submitOneLine(post.id),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                            ),
                            child: const Text('回应'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Quick witty presets
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _quickOneLiners
                              .map(
                                (preset) => Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: JinhuanTagChip(
                                    label: preset,
                                    compact: true,
                                    onTap: () =>
                                        _submitOneLine(post.id, preset),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Comments (评论区) section
                JinhuanSectionHeader(
                  padding: const EdgeInsets.only(bottom: 10),
                  icon: LucideIcons.messageCircle,
                  title: '评论区',
                  trailing: Text(
                    '共 ${post.comments.length} 条',
                    style: JinhuanTheme.tabular(
                      textTheme.labelMedium?.copyWith(color: p.text3) ??
                          TextStyle(fontSize: 12, color: p.text3),
                    ),
                  ),
                ),

                if (post.comments.isEmpty)
                  const JinhuanEmptyState(
                    compact: true,
                    icon: LucideIcons.messageSquareDashed,
                    title: '还没有评论',
                    subtitle: '在底部发一条评论，和迷友们一起尽欢吧',
                  )
                else
                  ...post.comments.map(
                    (comment) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CommentCard(
                        comment: comment,
                        onReply: () {
                          setState(() => _replyingTo = comment);
                          _commentFocusNode.requestFocus();
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Sticky Bottom Comment Composer
          JinhuanGlassBar(
            showTopBorder: true,
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyingTo != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: p.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.cornerDownRight,
                            size: 13,
                            color: p.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '回复 @${_replyingTo!.name}：${_replyingTo!.body}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: p.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _replyingTo = null),
                            child: Icon(
                              LucideIcons.x,
                              size: 14,
                              color: p.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _commentController,
                          focusNode: _commentFocusNode,
                          minLines: 1,
                          maxLines: 3,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _submitComment(post.id),
                          decoration: InputDecoration(
                            hintText: _replyingTo != null
                                ? '回复 ${_replyingTo!.name}...'
                                : '发表友善评论，一起摸鱼尽欢...',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => _submitComment(post.id),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 11,
                          ),
                        ),
                        child: const Icon(LucideIcons.send, size: 17),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailActionButton extends StatelessWidget {
  const _DetailActionButton({
    required this.active,
    required this.activeColor,
    required this.activeBg,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool active;
  final Color activeColor;
  final Color activeBg;
  final IconData icon;
  final String label;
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: active ? activeBg : p.surface2,
            borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
            border: Border.all(
              color: active ? activeColor.withValues(alpha: 0.5) : p.line,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15.5, color: active ? activeColor : p.text2),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: JinhuanTheme.tabular(
                    TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: active ? activeColor : p.text,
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

class _CommentCard extends StatelessWidget {
  const _CommentCard({required this.comment, required this.onReply});

  final MemeComment comment;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;

    return JinhuanSurfaceCard(
      padding: const EdgeInsets.all(13),
      borderRadius: 14,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          JinhuanAvatar(
            name: comment.name,
            imageUrl: comment.avatar,
            size: 34,
            tier: comment.deco.badgeTier,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FancyNameText(
                        name: comment.name,
                        deco: comment.deco.toJson(),
                        style: textTheme.titleSmall?.copyWith(fontSize: 13.5),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface2,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.line),
                      ),
                      child: Text(
                        'Lv${comment.trustLevel}',
                        style: JinhuanTheme.tabular(
                          TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: p.text3,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (comment.replyToName != null &&
                    comment.replyToName!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.surface2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(color: p.primary, width: 2.5),
                      ),
                    ),
                    child: Text(
                      '回复 ${comment.replyToName}：${comment.replyToText ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: p.text3,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  comment.body,
                  style: textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Text(
                      formatRelativeTime(comment.createdAt),
                      style: textTheme.labelSmall?.copyWith(color: p.text3),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: onReply,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.reply, size: 12.5, color: p.text3),
                          const SizedBox(width: 4),
                          Text(
                            '回复',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: p.text2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
