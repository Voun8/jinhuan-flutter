import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/meme_artwork_card.dart';
import '../../data/models/gallery_model.dart';

/// Curated emoji palette for Gallery reactions (max 5 per user per post).
const List<String> kGalleryReactionEmojis = [
  '😂',
  '🤣',
  '🔥',
  '🐱',
  '🐟',
  '💀',
  '🫡',
  '☕',
  '🎉',
  '🌈',
  '🙏',
  '⚡',
  '💰',
  '🧧',
  '😭',
  '💎',
  '🚀',
  '👀',
  '❤️',
  '👍',
  '✨',
  '🤯',
  '🫠',
  '🫶',
];

/// Popular meme tag suggestions for publishing.
const List<String> kSuggestedMemeTags = [
  '打工人',
  '猫猫',
  '鱼鱼谷',
  'Linux.DO',
  'AI',
  '热梗',
  '日常',
  '深夜',
];

/// Popular series suggestions for publishing.
const List<String> kSuggestedSeries = [
  '猫猫宇宙',
  '深夜改Bug实录',
  '鱼鱼谷日常',
  '摸鱼图鉴',
];

/// Descriptor for each of the 7 procedural [MemeArtStyle] presets.
class MemeArtPreset {
  const MemeArtPreset({
    required this.style,
    required this.artworkKey,
    required this.label,
    required this.subtitle,
    required this.emoji,
    required this.previewTint,
  });

  final MemeArtStyle style;
  final String artworkKey;
  final String label;
  final String subtitle;
  final String emoji;
  final Color previewTint;
}

/// All 7 procedural [MemeArtStyle] presets matching [MemeArtworkBox].
const List<MemeArtPreset> kMemeArtPresets = [
  MemeArtPreset(
    style: MemeArtStyle.terminal,
    artworkKey: 'terminal_coder',
    label: '终端码农',
    subtitle: 'Linux.DO 命令行',
    emoji: '💻',
    previewTint: Color(0xFF1A3127),
  ),
  MemeArtPreset(
    style: MemeArtStyle.catMascot,
    artworkKey: 'cat_mascot',
    label: '吸猫办',
    subtitle: '橘猫对话框插画',
    emoji: '🐱',
    previewTint: Color(0xFFFFE1B8),
  ),
  MemeArtPreset(
    style: MemeArtStyle.fishMascot,
    artworkKey: 'fish_valley',
    label: '鱼鱼谷',
    subtitle: '皇冠胖鱼摸鱼风',
    emoji: '🐟',
    previewTint: Color(0xFFAADDF5),
  ),
  MemeArtPreset(
    style: MemeArtStyle.pixelComic,
    artworkKey: 'pixel_comic',
    label: '复古二格漫',
    subtitle: '打工人对比漫画',
    emoji: '🎞️',
    previewTint: Color(0xFFFDE68A),
  ),
  MemeArtPreset(
    style: MemeArtStyle.moodMeter,
    artworkKey: 'mood_meter',
    label: '精神电量',
    subtitle: '低电量状态监测',
    emoji: '🪫',
    previewTint: Color(0xFFE5ECDD),
  ),
  MemeArtPreset(
    style: MemeArtStyle.quotePoster,
    artworkKey: 'quote_poster',
    label: '精选语录',
    subtitle: '宣纸宋体金句海报',
    emoji: '📜',
    previewTint: Color(0xFFF7F4EA),
  ),
  MemeArtPreset(
    style: MemeArtStyle.stickerBadge,
    artworkKey: 'sticker_badge',
    label: '贴纸热梗',
    subtitle: '渐变贴纸徽章',
    emoji: '✨',
    previewTint: Color(0xFFD6ECD9),
  ),
];

/// Formats a [DateTime] into crisp Chinese relative time.
String formatRelativeTime(DateTime time) {
  final now = DateTime.now();
  final diff = now.difference(time);
  if (diff.inSeconds < 45) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
  if (diff.inHours < 24) return '${diff.inHours}小时前';
  if (diff.inDays == 1) return '昨天';
  if (diff.inDays < 7) return '${diff.inDays}天前';
  return '${time.month}月${time.day}日';
}

/// Computes a balanced card aspect ratio from post dimensions.
double resolvePostAspectRatio(MemePost post, {required bool compact}) {
  if (post.width > 0 && post.height > 0) {
    final raw = post.width / post.height;
    return compact ? raw.clamp(0.85, 1.35) : raw.clamp(0.95, 1.55);
  }
  return compact ? 1.08 : 4 / 3;
}

/// Returns the highest-voted one-line reply for a post, if any.
OneLineReply? topOneLineReply(MemePost post) {
  if (post.oneLineReplies.isEmpty) return null;
  final sorted = [...post.oneLineReplies]
    ..sort((a, b) => b.count.compareTo(a.count));
  return sorted.first;
}

/// Shows a quick bottom-sheet emoji reaction picker.
Future<void> showReactionPickerSheet(
  BuildContext context, {
  required List<MemeReaction> existingReactions,
  required ValueChanged<String> onSelectEmoji,
}) async {
  final p = context.jinhuan;
  final myEmojis = existingReactions
      .where((r) => r.mine)
      .map((r) => r.emoji)
      .toSet();
  final reachedLimit = myEmojis.length >= 5;

  await showModalBottomSheet<void>(
    context: context,
      useRootNavigator: true,
    backgroundColor: p.surface,
    builder: (sheetCtx) {
      final sp = sheetCtx.jinhuan;
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '贴一个表情回应',
                    style: Theme.of(sheetCtx).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: reachedLimit ? sp.warnSoft : sp.primarySoft,
                      borderRadius: BorderRadius.circular(
                        JinhuanColors.radiusPill,
                      ),
                    ),
                    child: Text(
                      '已选 ${myEmojis.length}/5',
                      style: JinhuanTheme.tabular(
                        TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: reachedLimit ? sp.warn : sp.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (reachedLimit) ...[
                const SizedBox(height: 6),
                Text(
                  '每张图最多添加 5 个表情，点击已选表情可取消。',
                  style: Theme.of(
                    sheetCtx,
                  ).textTheme.bodySmall?.copyWith(color: sp.warn),
                ),
              ],
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.05,
                ),
                itemCount: kGalleryReactionEmojis.length,
                itemBuilder: (ctx, index) {
                  final emoji = kGalleryReactionEmojis[index];
                  final selected = myEmojis.contains(emoji);
                  final disabled = reachedLimit && !selected;
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: disabled
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onSelectEmoji(emoji);
                              Navigator.of(sheetCtx).pop();
                            },
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        decoration: BoxDecoration(
                          color: selected ? sp.primarySoft : sp.surface2,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected ? sp.primary : sp.line,
                            width: selected ? 1.5 : 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Opacity(
                          opacity: disabled ? 0.35 : 1,
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Editorial / Masonry card for a [MemePost] in the Gallery feed.
class MemePostCard extends StatelessWidget {
  const MemePostCard({
    super.key,
    required this.post,
    required this.isSpoilerRevealed,
    this.compact = false,
    required this.onTapCard,
    required this.onRevealSpoiler,
    required this.onToggleLike,
    required this.onToggleReaction,
    required this.onOpenReactionPicker,
    required this.onAgreeOneLine,
    required this.onOpenFolders,
    this.onTapTag,
  });

  final MemePost post;
  final bool isSpoilerRevealed;
  final bool compact;
  final VoidCallback onTapCard;
  final VoidCallback onRevealSpoiler;
  final VoidCallback onToggleLike;
  final ValueChanged<String> onToggleReaction;
  final VoidCallback onOpenReactionPicker;
  final ValueChanged<String> onAgreeOneLine;
  final VoidCallback onOpenFolders;
  final ValueChanged<String>? onTapTag;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;
    final topReply = topOneLineReply(post);
    final showBlur = post.spoiler && !isSpoilerRevealed;
    final visibleReactions = post.reactions.take(5).toList();

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(
          compact ? 14 : JinhuanColors.radiusCard,
        ),
        border: Border.all(color: p.line, width: 1),
        boxShadow: [p.cardShadow],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTapCard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Visual media or text-only editorial card header
              if (!post.isTextOnly)
                Stack(
                  children: [
                    MemeArtworkBox(
                      imageUrl: post.imageUrl,
                      artworkKey: post.artworkKey ?? 'meme_${post.id}',
                      title: post.title,
                      subtitle: post.text,
                      tags: post.tags,
                      aspectRatio: resolvePostAspectRatio(
                        post,
                        compact: compact,
                      ),
                      borderRadius: BorderRadius.zero,
                      blurred: showBlur,
                      blurLabel: compact ? '防剧透 · 点击揭开' : '防剧透遮罩 · 点击揭开',
                      onRevealBlur: () {
                        HapticFeedback.lightImpact();
                        onRevealSpoiler();
                      },
                    ),
                    // Bookmark quick-save corner button
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onOpenFolders();
                        },
                        child: Container(
                          width: compact ? 28 : 32,
                          height: compact ? 28 : 32,
                          decoration: BoxDecoration(
                            color: post.isFavorited
                                ? p.primary
                                : Colors.black.withValues(alpha: 0.52),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                              width: 1,
                            ),
                          ),
                          child: Icon(
                            post.isFavorited
                                ? LucideIcons.bookmarkCheck
                                : LucideIcons.bookmark,
                            size: compact ? 14 : 15.5,
                            color: post.isFavorited
                                ? p.primaryInk
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else
                _TextOnlyBanner(
                  post: post,
                  compact: compact,
                  onOpenFolders: onOpenFolders,
                ),

              // Body content
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 10 : 14,
                  compact ? 9 : 12,
                  compact ? 10 : 14,
                  compact ? 10 : 13,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Author row
                    Row(
                      children: [
                        JinhuanAvatar(
                          name: post.authorName,
                          imageUrl: post.authorAvatar,
                          size: compact ? 22 : 28,
                          tier: post.authorDeco.badgeTier,
                        ),
                        SizedBox(width: compact ? 6 : 8),
                        Expanded(
                          child: FancyNameText(
                            name: post.authorName,
                            deco: compact ? null : post.authorDeco.toJson(),
                            fancyName: post.authorDeco.fancyName,
                            style: textTheme.labelMedium?.copyWith(
                              fontSize: compact ? 11.5 : 13,
                              fontWeight: FontWeight.w600,
                              color: p.text,
                            ),
                          ),
                        ),
                        if (compact && post.featured) ...[
                          const SizedBox(width: 4),
                          _CardOverlayPill(
                            icon: LucideIcons.sparkles,
                            label: '精选',
                            bgColor: p.goldSoft,
                            fgColor: p.gold,
                          ),
                        ] else if (!compact)
                          Text(
                            formatRelativeTime(post.createdAt),
                            style: textTheme.labelSmall?.copyWith(
                              color: p.text3,
                            ),
                          ),
                      ],
                    ),
                    if (!compact &&
                        (post.featured ||
                            (post.series != null &&
                                post.series!.isNotEmpty))) ...[
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (post.featured)
                            _CardOverlayPill(
                              icon: LucideIcons.sparkles,
                              label: '精选',
                              bgColor: p.goldSoft,
                              fgColor: p.gold,
                            ),
                          if (post.series != null && post.series!.isNotEmpty)
                            _CardOverlayPill(
                              icon: LucideIcons.layers,
                              label: post.series!,
                              bgColor: p.primarySoft,
                              fgColor: p.primary,
                            ),
                        ],
                      ),
                    ],
                    SizedBox(height: compact ? 6 : 8),

                    // Title
                    Text(
                      post.title,
                      maxLines: compact ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style:
                          (compact
                                  ? textTheme.titleSmall
                                  : textTheme.titleMedium)
                              ?.copyWith(
                                fontSize: compact ? 13 : 15.5,
                                height: 1.32,
                                color: p.text,
                              ),
                    ),

                    // Caption (editorial mode or text-only)
                    if (!compact && post.text.isNotEmpty && !post.isTextOnly) ...[
                      const SizedBox(height: 5),
                      Text(
                        post.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: p.text2,
                          height: 1.48,
                        ),
                      ),
                    ],

                    // Tags strip
                    if (post.tags.isNotEmpty) ...[
                      SizedBox(height: compact ? 6 : 8),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: post.tags
                            .take(compact ? 2 : 4)
                            .map(
                              (tag) => JinhuanTagChip(
                                label: tag,
                                showHash: true,
                                compact: true,
                                onTap: onTapTag == null
                                    ? null
                                    : () => onTapTag!(tag),
                              ),
                            )
                            .toList(),
                      ),
                    ],

                    // Featured top 一句回应 preview pill with +1同感 toggle
                    if (topReply != null) ...[
                      SizedBox(height: compact ? 7 : 10),
                      _OneLinePreviewPill(
                        reply: topReply,
                        compact: compact,
                        onAgree: () {
                          HapticFeedback.selectionClick();
                          onAgreeOneLine(topReply.text);
                        },
                      ),
                    ],

                    // Divider before action bar in editorial mode
                    if (!compact) ...[
                      const SizedBox(height: 10),
                      Divider(
                        height: 1,
                        color: p.line.withValues(alpha: 0.65),
                      ),
                      const SizedBox(height: 9),
                    ] else
                      const SizedBox(height: 8),

                    // Like + Emoji Reactions + Comment counter
                    Wrap(
                      spacing: compact ? 4 : 6,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _LikePillButton(
                          liked: post.liked,
                          count: post.likeCount,
                          compact: compact,
                          onTap: () {
                            HapticFeedback.lightImpact();
                            onToggleLike();
                          },
                        ),
                        ...visibleReactions.map(
                          (reaction) => _ReactionPillChip(
                            reaction: reaction,
                            compact: compact,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onToggleReaction(reaction.emoji);
                            },
                          ),
                        ),
                        _AddReactionButton(
                          compact: compact,
                          onTap: onOpenReactionPicker,
                        ),
                        if (!compact)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: p.surface2,
                              borderRadius: BorderRadius.circular(
                                JinhuanColors.radiusPill,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.messageCircle,
                                  size: 13,
                                  color: p.text3,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${post.commentCount}',
                                  style: JinhuanTheme.tabular(
                                    TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: p.text2,
                                    ),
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
        ),
      ),
    );
  }
}

class _TextOnlyBanner extends StatelessWidget {
  const _TextOnlyBanner({
    required this.post,
    required this.compact,
    required this.onOpenFolders,
  });

  final MemePost post;
  final bool compact;
  final VoidCallback onOpenFolders;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        compact ? 11 : 16,
        compact ? 11 : 15,
        compact ? 11 : 16,
        compact ? 11 : 14,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: p.isDark
              ? const [Color(0xFF213A2F), Color(0xFF1A2D25)]
              : const [Color(0xFFF3F6EC), Color(0xFFE9F0DE)],
        ),
        border: Border(bottom: BorderSide(color: p.line, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: p.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.quote, size: 10.5, color: p.primary),
                    const SizedBox(width: 4),
                    Text(
                      '纯文字段子',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: p.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onOpenFolders();
                },
                child: Icon(
                  post.isFavorited
                      ? LucideIcons.bookmarkCheck
                      : LucideIcons.bookmark,
                  size: 16,
                  color: post.isFavorited ? p.primary : p.text3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            post.text.isNotEmpty ? post.text : post.title,
            maxLines: compact ? 4 : 5,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 12.5 : 14,
              height: 1.55,
              color: p.text,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardOverlayPill extends StatelessWidget {
  const _CardOverlayPill({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.fgColor,
  });

  final IconData icon;
  final String label;
  final Color bgColor;
  final Color fgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: fgColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: fgColor,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OneLinePreviewPill extends StatelessWidget {
  const _OneLinePreviewPill({
    required this.reply,
    required this.compact,
    required this.onAgree,
  });

  final OneLineReply reply;
  final bool compact;
  final VoidCallback onAgree;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final agreed = reply.isAgreed;

    return GestureDetector(
      onTap: onAgree,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 5 : 6.5,
        ),
        decoration: BoxDecoration(
          color: agreed ? p.primarySoft : p.surface2,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: agreed ? p.primary.withValues(alpha: 0.45) : p.line,
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.messageSquareQuote,
              size: compact ? 12 : 13.5,
              color: agreed ? p.primary : p.text3,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                reply.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 11 : 12.2,
                  fontWeight: FontWeight.w600,
                  color: agreed ? p.primary : p.text,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 5.5 : 7,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: agreed ? p.primary : p.surface,
                borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
                border: Border.all(
                  color: agreed ? p.primary : p.line,
                  width: 0.9,
                ),
              ),
              child: Text(
                compact ? '+1 · ${reply.count}' : '+1同感 · ${reply.count}',
                style: JinhuanTheme.tabular(
                  TextStyle(
                    fontSize: compact ? 9.5 : 10.5,
                    fontWeight: FontWeight.w700,
                    color: agreed ? p.primaryInk : p.text2,
                    height: 1.1,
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

class _LikePillButton extends StatelessWidget {
  const _LikePillButton({
    required this.liked,
    required this.count,
    required this.compact,
    required this.onTap,
  });

  final bool liked;
  final int count;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 9,
          vertical: compact ? 3.5 : 4.5,
        ),
        decoration: BoxDecoration(
          color: liked ? p.likeSoft : p.surface2,
          borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          border: Border.all(
            color: liked ? p.like.withValues(alpha: 0.45) : p.line,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.heart,
              size: compact ? 12 : 13.5,
              color: liked ? p.like : p.text3,
            ),
            const SizedBox(width: 4),
            Text(
              '$count',
              style: JinhuanTheme.tabular(
                TextStyle(
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w700,
                  color: liked ? p.like : p.text2,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReactionPillChip extends StatelessWidget {
  const _ReactionPillChip({
    required this.reaction,
    required this.compact,
    required this.onTap,
  });

  final MemeReaction reaction;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final active = reaction.mine;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 3 : 4,
        ),
        decoration: BoxDecoration(
          color: active ? p.primarySoft : p.surface2,
          borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          border: Border.all(
            color: active ? p.primary.withValues(alpha: 0.5) : p.line,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(reaction.emoji, style: TextStyle(fontSize: compact ? 11 : 12)),
            const SizedBox(width: 3),
            Text(
              '${reaction.count}',
              style: JinhuanTheme.tabular(
                TextStyle(
                  fontSize: compact ? 10.5 : 11.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? p.primary : p.text2,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddReactionButton extends StatelessWidget {
  const _AddReactionButton({required this.compact, required this.onTap});

  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 7.5,
          vertical: compact ? 3.5 : 4.5,
        ),
        decoration: BoxDecoration(
          color: p.surface2,
          borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          border: Border.all(color: p.line, width: 1),
        ),
        child: Icon(
          LucideIcons.smilePlus,
          size: compact ? 12 : 13.5,
          color: p.text3,
        ),
      ),
    );
  }
}
