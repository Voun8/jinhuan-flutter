import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../data/models/bottles_model.dart';

/// 漂流瓶中统一显示的头像（支持匿名像素头像 `/assets/anon/...` 与实名用户头像）。
class BottleAvatar extends ConsumerWidget {
  const BottleAvatar({
    super.key,
    required this.avatarUrl,
    required this.fallbackText,
    this.size = 38,
    this.isPixel = false,
  });

  final String? avatarUrl;
  final String fallbackText;
  final double size;
  final bool isPixel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;
    final api = ref.watch(jinhuanApiClientProvider);
    final resolved = resolveJinhuanMediaUrl(
      avatarUrl,
      baseUrl: api.serverOrigin,
    );
    final initial = fallbackText.trim().isNotEmpty
        ? fallbackText.trim().characters.first
        : '瓶';

    return ClipRRect(
      borderRadius: BorderRadius.circular(isPixel ? 10 : size / 2),
      child: Container(
        width: size,
        height: size,
        color: p.surface2,
        alignment: Alignment.center,
        child: resolved == null
            ? Text(
                initial,
                style: TextStyle(
                  fontSize: size * 0.42,
                  fontWeight: FontWeight.w700,
                  color: p.primary,
                ),
              )
            : Image.network(
                resolved,
                width: size,
                height: size,
                fit: BoxFit.cover,
                filterQuality: isPixel ? FilterQuality.none : FilterQuality.low,
                headers: jinhuanMediaHeadersFor(
                  resolved,
                  serverOrigin: api.serverOrigin,
                  sessionCookie: api.sessionCookie,
                ),
                errorBuilder: (_, _, _) => Text(
                  initial,
                  style: TextStyle(
                    fontSize: size * 0.42,
                    fontWeight: FontWeight.w700,
                    color: p.primary,
                  ),
                ),
              ),
      ),
    );
  }
}

/// 漂流瓶附件网格（图片 / GIF / 视频 / 实况），点击直接打开原生全屏查看器。
class BottleMediaGrid extends StatelessWidget {
  const BottleMediaGrid({
    super.key,
    required this.media,
    required this.heroPrefix,
  });

  final List<BottleMediaItem> media;
  final String heroPrefix;

  @override
  Widget build(BuildContext context) {
    if (media.isEmpty) return const SizedBox.shrink();
    final viewerItems = media.map((m) => m.toMemeMediaItem()).toList();
    final heroTags = List<String>.generate(
      media.length,
      (i) => '$heroPrefix:$i',
    );
    final crossCount = media.length == 1
        ? 1
        : media.length == 2
        ? 2
        : 3;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: media.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossCount,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: media.length == 1 ? 1.45 : 1,
      ),
      itemBuilder: (context, index) {
        final item = media[index];
        final tag = heroTags[index];
        return GestureDetector(
          onTap: () {
            showJinhuanImageViewer(
              context,
              images: viewerItems,
              initialIndex: index,
              heroTags: heroTags,
              isHeroVisible: (t) =>
                  JinhuanMediaHero.isVisibleInViewport(context, t),
            );
          },
          child: JinhuanMediaHero(
            tag: tag,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  JinhuanMediaImage(
                    sources: [item.t, item.u],
                    fit: BoxFit.cover,
                    decodeWidth: media.length == 1 ? 360 : 180,
                  ),
                  if (item.isVideo)
                    Center(
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.56),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.play,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  if (item.isGif || item.isLivePhoto || item.isVideo)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.isLivePhoto
                              ? '实况'
                              : item.isVideo
                              ? '视频'
                              : 'GIF',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 单个漂流瓶卡片（列表与详情通用）。
class BottleCard extends StatelessWidget {
  const BottleCard({
    super.key,
    required this.bottle,
    this.isDetail = false,
    this.onTap,
    this.onToggleLike,
    this.onTogglePoop,
    this.onToggleKeep,
    this.onDelete,
    this.onReport,
    this.onToggleBadge,
  });

  final BottleItem bottle;
  final bool isDetail;
  final VoidCallback? onTap;
  final VoidCallback? onToggleLike;
  final VoidCallback? onTogglePoop;
  final VoidCallback? onToggleKeep;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;
  final VoidCallback? onToggleBadge;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final notes = <String>[
      if (bottle.expired) '已过有效期',
      if (bottle.state == 'hidden') '被举报，等待处理',
      if (bottle.state == 'removed') '已被移除',
      if (bottle.mine && bottle.mini == false) '仅限站内漂流',
      if (bottle.mine && !bottle.expired && bottle.state == 'ok')
        bottle.sunk == true
            ? '已沉底，不再被捞到'
            : (bottle.expiresDay != null ? '漂到 ${bottle.expiresDay}' : ''),
    ].where((e) => e.isNotEmpty).toList();

    final cardContent = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
        border: Border.all(color: p.line, width: 1),
        boxShadow: [p.cardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BottleAvatar(
                avatarUrl: bottle.displayAvatar,
                fallbackText: bottle.displayName,
                size: 38,
                isPixel: bottle.anon,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          bottle.displayName,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: p.text,
                          ),
                        ),
                        if (bottle.badge != null)
                          Tooltip(
                            message: bottle.badge!.from,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.goldSoft,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: p.gold.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                bottle.badge!.name,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: p.gold,
                                ),
                              ),
                            ),
                          ),
                        if (bottle.mine)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: p.primarySoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '我',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        bottle.day,
                        if (bottle.mood.isNotEmpty) bottle.mood,
                        bottle.anon ? '匿名' : '实名',
                      ].join(' · '),
                      style: TextStyle(fontSize: 12, color: p.text3),
                    ),
                  ],
                ),
              ),
              if (!isDetail)
                Icon(LucideIcons.chevronRight, size: 16, color: p.text3),
            ],
          ),
          if (bottle.body.isNotEmpty) ...[
            const SizedBox(height: 12),
            JinhuanReplyText(
              text: bottle.body,
              maxLines: isDetail ? null : 6,
              stickerSize: 22,
              stylePresets: false,
              style: TextStyle(
                fontSize: 15,
                height: 1.55,
                color: p.text,
              ),
            ),
          ],
          if (bottle.media.isNotEmpty) ...[
            const SizedBox(height: 10),
            BottleMediaGrid(
              media: bottle.media,
              heroPrefix: 'bottle-${isDetail ? 'detail' : 'list'}-${bottle.id}',
            ),
          ],
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              notes.join(' · '),
              style: TextStyle(fontSize: 12, color: p.text3),
            ),
          ],
          const SizedBox(height: 10),
          Divider(height: 1, color: p.line.withValues(alpha: 0.7)),
          const SizedBox(height: 8),
          Row(
            children: [
              _ActionPill(
                icon: LucideIcons.heart,
                label: bottle.likes > 0 ? '${bottle.likes}' : '喜欢',
                active: bottle.liked,
                activeColor: p.like,
                onTap: bottle.mine ? null : onToggleLike,
              ),
              const SizedBox(width: 8),
              _ActionPill(
                icon: LucideIcons.thumbsDown,
                label: bottle.mine && (bottle.poops ?? 0) > 0
                    ? '${bottle.poops}'
                    : (bottle.pooped ? '已踩' : '踩'),
                active: bottle.pooped,
                activeColor: p.warn,
                onTap: bottle.mine ? null : onTogglePoop,
              ),
              const SizedBox(width: 8),
              _ActionPill(
                icon: LucideIcons.messageCircle,
                label: bottle.replies > 0 ? '${bottle.replies}' : '回信',
                active: false,
                activeColor: p.primary,
                onTap: isDetail ? null : onTap,
              ),
              if (!bottle.mine) ...[
                const SizedBox(width: 8),
                _ActionPill(
                  icon: LucideIcons.bookmark,
                  label: bottle.kept ? '已留' : '留着',
                  active: bottle.kept,
                  activeColor: p.primary,
                  onTap: onToggleKeep,
                ),
              ],
              const Spacer(),
              if (isDetail &&
                  bottle.mine &&
                  bottle.anon &&
                  bottle.badge != null &&
                  onToggleBadge != null)
                TextButton(
                  onPressed: onToggleBadge,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    bottle.showBadge == true ? '隐藏徽章' : '显示徽章',
                    style: TextStyle(fontSize: 12, color: p.text3),
                  ),
                ),
              if (!bottle.mine && onReport != null)
                TextButton(
                  onPressed: onReport,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    '举报',
                    style: TextStyle(fontSize: 12, color: p.text3),
                  ),
                ),
              if (onDelete != null && bottle.state != 'removed')
                TextButton(
                  onPressed: onDelete,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    '删除',
                    style: TextStyle(fontSize: 12, color: p.err),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    if (onTap == null || isDetail) return cardContent;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
        child: cardContent,
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final color = active ? activeColor : p.text2;
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: active ? activeColor.withValues(alpha: 0.14) : p.surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }
}

/// 30 天新手门控提示视图（供漂流瓶及需要新人门槛的板块复用）。
class NewbieGateNotice extends StatelessWidget {
  const NewbieGateNotice({
    super.key,
    required this.moduleName,
    this.serverMessage,
    this.onRetry,
  });

  final String moduleName;
  final String? serverMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
            border: Border.all(color: p.line),
            boxShadow: [p.cardShadow],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: p.warnSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(LucideIcons.hourglass, color: p.warn, size: 26),
              ),
              const SizedBox(height: 14),
              Text(
                '$moduleName暂未向新账号开放',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                serverMessage?.isNotEmpty == true
                    ? serverMessage!
                    : '根据尽欢站点规则，新注册账号需满 30 天（或加入信任群）后自动开放「$moduleName」功能。你目前可以继续畅玩图廊与群聊。',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.text2, height: 1.5),
                textAlign: TextAlign.center,
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                OutlinedButton(onPressed: onRetry, child: const Text('重新检查')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
