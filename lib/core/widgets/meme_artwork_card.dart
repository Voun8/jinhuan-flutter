import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../network/jinhuan_api_client.dart';
import '../storage/app_preferences.dart';
import '../theme/jinhuan_colors.dart';
import '../theme/jinhuan_theme.dart';
import 'jinhuan_cached_image.dart';
import 'jinhuan_motion.dart';

/// Procedural meme illustration style presets for offline Demo Mode.
enum MemeArtStyle {
  terminal,
  catMascot,
  fishMascot,
  pixelComic,
  quotePoster,
  stickerBadge,
  moodMeter,
}

/// High-craft procedural vector/illustrated meme artwork renderer.
///
/// - When [imageUrl] starts with `http://` or `https://`, displays the real
///   network image with a themed loading placeholder and automatic fallback.
/// - Otherwise (offline Demo Mode or local asset keys), renders an artistic,
///   witty vector illustration keyed by [artworkKey] / [title] so the Gallery
///   always looks vibrant with zero broken images.
class MemeArtworkBox extends ConsumerWidget {
  const MemeArtworkBox({
    super.key,
    this.imageUrl,
    this.artworkKey,
    this.title,
    this.subtitle,
    this.tags = const [],
    this.aspectRatio = 4 / 3,
    this.borderRadius,
    this.blurred = false,
    this.blurLabel = '防剧透遮罩 · 点击揭开',
    this.onRevealBlur,
  });

  final String? imageUrl;
  final String? artworkKey;
  final String? title;
  final String? subtitle;
  final List<String> tags;
  final double aspectRatio;
  final BorderRadius? borderRadius;
  final bool blurred;
  final String blurLabel;
  final VoidCallback? onRevealBlur;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(jinhuanApiClientProvider);
    final resolvedUrl = resolveJinhuanMediaUrl(
      imageUrl,
      baseUrl: api.serverOrigin,
    );
    final radius = borderRadius ?? BorderRadius.circular(12);
    final rawProcedural = _ProceduralMemeArtwork(
      artworkKey: artworkKey ?? title ?? 'jinhuan',
      title: title,
      subtitle: subtitle,
      tags: tags,
    );
    // 在窄双列瀑布流卡片中按参考画布等比缩放程序插画，防止溢出。
    final procedural = LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        if (w.isFinite && h.isFinite && w > 0 && h > 0 && (w < 300 || h < 215)) {
          final scaleW = w < 300 ? 300 / w : 1.0;
          final scaleH = h < 215 ? 215 / h : 1.0;
          final scale = math.max(scaleW, scaleH);
          return FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: w * scale,
              height: h * scale,
              child: rawProcedural,
            ),
          );
        }
        return rawProcedural;
      },
    );

    Widget visual;
    if (resolvedUrl != null) {
      final headers = kIsWeb
          ? null
          : jinhuanMediaHeadersFor(
              resolvedUrl,
              serverOrigin: api.serverOrigin,
              sessionCookie: api.sessionCookie,
            );
      visual = Image(
        image: NetworkImage(resolvedUrl, headers: headers),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) {
          debugPrint('加载卡片网络图失败 ($resolvedUrl): $error');
          return ColoredBox(
            color: context.jinhuan.surface2,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.imageOff,
                    size: 20,
                    color: context.jinhuan.text3,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '图片加载失败',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.jinhuan.text3,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return ColoredBox(
            color: context.jinhuan.surface2,
            child: const Center(
              child: JinhuanImageDotsLoading(
                showBackdrop: false,
              ),
            ),
          );
        },
      );
    } else {
      visual = procedural;
    }

    if (blurred) {
      visual = Stack(
        fit: StackFit.expand,
        children: [
          visual,
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              color: Colors.black.withValues(alpha: 0.28),
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: GestureDetector(
                  onTap: onRevealBlur,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.58),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.eyeOff,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            blurLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: visual,
      ),
    );
  }
}

class _ProceduralMemeArtwork extends StatelessWidget {
  const _ProceduralMemeArtwork({
    required this.artworkKey,
    this.title,
    this.subtitle,
    this.tags = const [],
  });

  final String artworkKey;
  final String? title;
  final String? subtitle;
  final List<String> tags;

  int get _seed {
    var h = 17;
    for (final c in artworkKey.codeUnits) {
      h = (h * 37 + c) & 0x7fffffff;
    }
    return h;
  }

  MemeArtStyle get _style {
    final k = '${artworkKey.toLowerCase()} ${(title ?? '').toLowerCase()} ${tags.join(' ').toLowerCase()}';
    if (k.contains('terminal') ||
        k.contains('linux') ||
        k.contains('code') ||
        k.contains('git') ||
        k.contains('bug') ||
        k.contains('prod') ||
        k.contains('代码') ||
        k.contains('程序员') ||
        k.contains('deploy')) {
      return MemeArtStyle.terminal;
    }
    if (k.contains('cat') || k.contains('meow') || k.contains('猫')) {
      return MemeArtStyle.catMascot;
    }
    if (k.contains('fish') || k.contains('valley') || k.contains('鱼') || k.contains('摸鱼')) {
      return MemeArtStyle.fishMascot;
    }
    if (k.contains('pixel') || k.contains('comic') || k.contains('retro') || k.contains('像素') || k.contains('漫画')) {
      return MemeArtStyle.pixelComic;
    }
    if (k.contains('monday') || k.contains('mood') || k.contains('battery') || k.contains('周一') || k.contains('电量') || k.contains('打工人')) {
      return MemeArtStyle.moodMeter;
    }
    if (k.contains('quote') || k.contains('poster') || k.contains('语录') || k.contains('哲学') || k.contains('深夜')) {
      return MemeArtStyle.quotePoster;
    }
    if (k.contains('sticker') || k.contains('badge') || k.contains('ai') || k.contains('热梗')) {
      return MemeArtStyle.stickerBadge;
    }
    return MemeArtStyle.values[_seed % MemeArtStyle.values.length];
  }

  @override
  Widget build(BuildContext context) {
    return switch (_style) {
      MemeArtStyle.terminal => _TerminalCoderArt(
          seed: _seed,
          title: title,
          subtitle: subtitle,
        ),
      MemeArtStyle.catMascot => _MascotArt(
          isFish: false,
          seed: _seed,
          title: title,
          subtitle: subtitle,
        ),
      MemeArtStyle.fishMascot => _MascotArt(
          isFish: true,
          seed: _seed,
          title: title,
          subtitle: subtitle,
        ),
      MemeArtStyle.pixelComic => _PixelComicArt(
          seed: _seed,
          title: title,
          subtitle: subtitle,
        ),
      MemeArtStyle.quotePoster => _QuotePosterArt(
          seed: _seed,
          title: title,
          subtitle: subtitle,
        ),
      MemeArtStyle.stickerBadge => _StickerBadgeArt(
          seed: _seed,
          title: title,
          subtitle: subtitle,
        ),
      MemeArtStyle.moodMeter => _MoodMeterArt(
          seed: _seed,
          title: title,
          subtitle: subtitle,
        ),
    };
  }
}

// -----------------------------------------------------------------------------
// 1. Terminal / Linux.DO Coder Joke Art
// -----------------------------------------------------------------------------
class _TerminalCoderArt extends StatelessWidget {
  const _TerminalCoderArt({
    required this.seed,
    this.title,
    this.subtitle,
  });

  final int seed;
  final String? title;
  final String? subtitle;

  static const _snippets = [
    (
      cmd: 'git commit -m "fix: 这次真的修好了"',
      out1: '✓ 0 errors, 42 warnings (ignored)',
      out2: '→ 部署周五 17:59 生产环境... 祝你好运',
      badge: 'LINUX.DO · LV3',
    ),
    (
      cmd: 'sudo rm -rf ./monday_anxiety',
      out1: '[OK] 正在切换至摸鱼省电模式',
      out2: '→ 已为您打开 52dmeme.com 续命',
      badge: 'EXIT 0 · 尽欢',
    ),
    (
      cmd: 'curl -s https://52dmeme.com/coffee',
      out1: 'HTTP/2 418 I\'m a teapot (需要冰美式)',
      out2: '→ 咖啡因浓度 12% · 建议立即补给',
      badge: 'MOYU_OS 2.6',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final pick = _snippets[seed % _snippets.length];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF102019), Color(0xFF1A3127)],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _SubtleGridPainter(color: Colors.white.withValues(alpha: 0.04))),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Window chrome
                Row(
                  children: [
                    _dot(const Color(0xFFFF5F56)),
                    const SizedBox(width: 6),
                    _dot(const Color(0xFFFFBD2E)),
                    const SizedBox(width: 6),
                    _dot(const Color(0xFF27C93F)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: JinhuanColors.brandAccent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: JinhuanColors.brandAccent.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        pick.badge,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: JinhuanColors.brandAccent,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  'moyu@linux.do:~\$ ${pick.cmd}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: JinhuanColors.brandAccent,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  pick.out1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Color(0xFF86EFAC),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle?.isNotEmpty == true ? '→ $subtitle' : pick.out2,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                const Spacer(),
                if (title != null && title!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '# $title',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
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
    );
  }

  Widget _dot(Color c) => Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      );
}

// -----------------------------------------------------------------------------
// 2. Illustrated Cat / Fish Mascot Art
// -----------------------------------------------------------------------------
class _MascotArt extends StatelessWidget {
  const _MascotArt({
    required this.isFish,
    required this.seed,
    this.title,
    this.subtitle,
  });

  final bool isFish;
  final int seed;
  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final bgColors = isFish
        ? const [Color(0xFFD9F2FF), Color(0xFFAADDF5)]
        : const [Color(0xFFFFF3DF), Color(0xFFFFE1B8)];
    final ink = isFish ? const Color(0xFF164E63) : const Color(0xFF5C2E14);
    final defaultCaption = isFish ? '今天也是努力摸鱼的一天' : '猫猫只是想在键盘上睡一会';

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: bgColors,
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _MascotPainter(isFish: isFish, seed: seed),
            ),
          ),
          // Speech bubble in top-left
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Align(
              alignment: Alignment.topLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 230),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: ink, width: 1.8),
                  boxShadow: [
                    BoxShadow(color: ink, offset: const Offset(2, 2.5)),
                  ],
                ),
                child: Text(
                  (title?.isNotEmpty == true ? title! : defaultCaption),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
              ),
            ),
          ),
          // Corner stamp
          Positioned(
            right: 12,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                isFish ? '🐟 鱼鱼谷特供' : '🐱 尽欢吸猫办',
                style: TextStyle(
                  color: ink,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  const _MascotPainter({required this.isFish, required this.seed});

  final bool isFish;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.56;
    final cy = size.height * 0.62;
    final unit = math.min(size.width, size.height);

    if (isFish) {
      // Soft underwater bubbles
      final bubblePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(Offset(size.width * 0.18, size.height * 0.52), 8, bubblePaint);
      canvas.drawCircle(Offset(size.width * 0.24, size.height * 0.38), 5, bubblePaint);
      canvas.drawCircle(Offset(size.width * 0.84, size.height * 0.34), 7, bubblePaint);

      final outline = Paint()
        ..color = const Color(0xFF164E63)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round;

      // Tail fin
      final tail = Path()
        ..moveTo(cx + unit * 0.22, cy)
        ..lineTo(cx + unit * 0.4, cy - unit * 0.15)
        ..lineTo(cx + unit * 0.36, cy)
        ..lineTo(cx + unit * 0.4, cy + unit * 0.15)
        ..close();
      canvas.drawPath(tail, Paint()..color = const Color(0xFF38BDF8));
      canvas.drawPath(tail, outline);

      // Chubby body
      final bodyRect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: unit * 0.52,
        height: unit * 0.36,
      );
      canvas.drawOval(bodyRect, Paint()..color = const Color(0xFF60A5FA));
      // Belly highlight
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx - unit * 0.03, cy + unit * 0.07),
          width: unit * 0.34,
          height: unit * 0.16,
        ),
        Paint()..color = const Color(0xFFE0F2FE),
      );
      canvas.drawOval(bodyRect, outline);

      // Cute eye & blush
      canvas.drawCircle(
        Offset(cx - unit * 0.13, cy - unit * 0.03),
        unit * 0.032,
        Paint()..color = const Color(0xFF0F172A),
      );
      canvas.drawCircle(
        Offset(cx - unit * 0.14, cy - unit * 0.04),
        unit * 0.011,
        Paint()..color = Colors.white,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx - unit * 0.09, cy + unit * 0.04),
          width: unit * 0.08,
          height: unit * 0.045,
        ),
        Paint()..color = const Color(0xFFFDA4AF).withValues(alpha: 0.7),
      );
      // Golden crown on the fat fish
      final crown = Path()
        ..moveTo(cx - unit * 0.08, cy - unit * 0.18)
        ..lineTo(cx - unit * 0.06, cy - unit * 0.27)
        ..lineTo(cx, cy - unit * 0.21)
        ..lineTo(cx + unit * 0.06, cy - unit * 0.27)
        ..lineTo(cx + unit * 0.08, cy - unit * 0.18)
        ..close();
      canvas.drawPath(crown, Paint()..color = const Color(0xFFFACC15));
      canvas.drawPath(crown, outline);
    } else {
      // Cute round orange cat mascot
      final outline = Paint()
        ..color = const Color(0xFF5C2E14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round;

      final headR = unit * 0.23;
      // Ears
      final leftEar = Path()
        ..moveTo(cx - headR * 0.85, cy - headR * 0.35)
        ..lineTo(cx - headR * 0.95, cy - headR * 1.15)
        ..lineTo(cx - headR * 0.2, cy - headR * 0.82)
        ..close();
      final rightEar = Path()
        ..moveTo(cx + headR * 0.85, cy - headR * 0.35)
        ..lineTo(cx + headR * 0.95, cy - headR * 1.15)
        ..lineTo(cx + headR * 0.2, cy - headR * 0.82)
        ..close();
      final furPaint = Paint()..color = const Color(0xFFFDBA74);
      canvas.drawPath(leftEar, furPaint);
      canvas.drawPath(rightEar, furPaint);
      canvas.drawPath(leftEar, outline);
      canvas.drawPath(rightEar, outline);

      // Head circle
      canvas.drawCircle(Offset(cx, cy), headR, furPaint);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, cy + headR * 0.24),
          width: headR * 1.15,
          height: headR * 0.72,
        ),
        Paint()..color = const Color(0xFFFFF7ED),
      );
      canvas.drawCircle(Offset(cx, cy), headR, outline);

      // Eyes
      final eyePaint = Paint()..color = const Color(0xFF3B1D0E);
      canvas.drawCircle(Offset(cx - headR * 0.36, cy - headR * 0.06), headR * 0.11, eyePaint);
      canvas.drawCircle(Offset(cx + headR * 0.36, cy - headR * 0.06), headR * 0.11, eyePaint);
      canvas.drawCircle(Offset(cx - headR * 0.39, cy - headR * 0.09), headR * 0.04, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(cx + headR * 0.33, cy - headR * 0.09), headR * 0.04, Paint()..color = Colors.white);

      // Blush
      final blush = Paint()..color = const Color(0xFFFCA5A5).withValues(alpha: 0.7);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx - headR * 0.56, cy + headR * 0.12), width: headR * 0.28, height: headR * 0.16),
        blush,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx + headR * 0.56, cy + headR * 0.12), width: headR * 0.28, height: headR * 0.16),
        blush,
      );

      // Little 'w' mouth
      final mouth = Path()
        ..moveTo(cx - headR * 0.16, cy + headR * 0.14)
        ..quadraticBezierTo(cx - headR * 0.08, cy + headR * 0.26, cx, cy + headR * 0.14)
        ..quadraticBezierTo(cx + headR * 0.08, cy + headR * 0.26, cx + headR * 0.16, cy + headR * 0.14);
      canvas.drawPath(
        mouth,
        Paint()
          ..color = const Color(0xFF5C2E14)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.1
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MascotPainter oldDelegate) =>
      oldDelegate.isFish != isFish || oldDelegate.seed != seed;
}

// -----------------------------------------------------------------------------
// 3. Retro Pixel Comic Panel Art
// -----------------------------------------------------------------------------
class _PixelComicArt extends StatelessWidget {
  const _PixelComicArt({
    required this.seed,
    this.title,
    this.subtitle,
  });

  final int seed;
  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF2B2118);
    return Container(
      color: const Color(0xFFF6EFE0),
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _comicPanel(
                    bg: const Color(0xFFC7F0A8),
                    ink: ink,
                    emoji: '🤓',
                    label: '早上 09:00\n今天一定早下班',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _comicPanel(
                    bg: const Color(0xFFFDE68A),
                    ink: ink,
                    emoji: '🫠',
                    label: '下午 17:58\n临时加个小需求',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF29A85),
              border: Border.all(color: ink, width: 2),
              boxShadow: const [BoxShadow(color: ink, offset: Offset(2, 2))],
            ),
            child: Row(
              children: [
                const Text(
                  'COMIC',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title?.isNotEmpty == true ? title! : '当代打工人写实二格漫',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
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

  Widget _comicPanel({
    required Color bg,
    required Color ink,
    required String emoji,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: ink, width: 2),
        boxShadow: [BoxShadow(color: ink, offset: const Offset(2, 2))],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 28)),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: ink,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 4. Editorial Quote Poster Art
// -----------------------------------------------------------------------------
class _QuotePosterArt extends StatelessWidget {
  const _QuotePosterArt({
    required this.seed,
    this.title,
    this.subtitle,
  });

  final int seed;
  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final palettes = [
      (bg: const Color(0xFFF7F4EA), accent: const Color(0xFF1F6B4F), ink: const Color(0xFF172D25)),
      (bg: const Color(0xFF1D3329), accent: const Color(0xFFB7CE78), ink: const Color(0xFFF7F6F0)),
      (bg: const Color(0xFFFFF4EE), accent: const Color(0xFFD95B43), ink: const Color(0xFF3E221B)),
    ];
    final theme = palettes[seed % palettes.length];
    final headline = title?.isNotEmpty == true ? title! : '摸鱼片刻，尽欢就好。';

    return Container(
      color: theme.bg,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _SubtleGridPainter(color: theme.ink.withValues(alpha: 0.05)),
            ),
          ),
          Positioned(
            left: 14,
            top: 4,
            child: Text(
              '“',
              style: TextStyle(
                fontSize: 64,
                height: 1,
                fontWeight: FontWeight.w900,
                color: theme.accent.withValues(alpha: 0.28),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headline,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamilyFallback: const ['Songti SC', 'Noto Serif SC', 'serif'],
                      color: theme.ink,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      height: 1.4,
                      letterSpacing: 0.8,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      subtitle!,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.ink.withValues(alpha: 0.68),
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                border: Border.all(color: theme.accent, width: 1.4),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '尽欢 · 精选语录',
                style: TextStyle(
                  color: theme.accent,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 5. Gradient Sticker Collage Art
// -----------------------------------------------------------------------------
class _StickerBadgeArt extends StatelessWidget {
  const _StickerBadgeArt({
    required this.seed,
    this.title,
    this.subtitle,
  });

  final int seed;
  final String? title;
  final String? subtitle;

  static const _themes = [
    (
      colors: [Color(0xFFE6F4EA), Color(0xFFD6ECD9), Color(0xFFF3F8D9)],
      emoji: '✨',
      badge: '好图已存',
      ink: Color(0xFF172D25),
    ),
    (
      colors: [Color(0xFFFFE4EC), Color(0xFFFCE7F3), Color(0xFFE0E7FF)],
      emoji: '🎨',
      badge: '今日份快乐',
      ink: Color(0xFF4C1D95),
    ),
    (
      colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A), Color(0xFFFFEDD5)],
      emoji: '🔥',
      badge: '迷友热梗',
      ink: Color(0xFF78350F),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = _themes[seed % _themes.length];
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: t.colors,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: -18,
            top: -18,
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.35),
              ),
            ),
          ),
          Positioned(
            right: -12,
            bottom: -24,
            child: Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.32),
              ),
            ),
          ),
          Transform.rotate(
            angle: -0.04,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: t.ink, width: 2),
                boxShadow: [
                  BoxShadow(color: t.ink.withValues(alpha: 0.85), offset: const Offset(3, 4)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(t.emoji, style: const TextStyle(fontSize: 32)),
                  const SizedBox(height: 6),
                  Text(
                    title?.isNotEmpty == true ? title! : t.badge,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      height: 1.3,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.ink.withValues(alpha: 0.65),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 6. Workday Mood / Battery Meter Art
// -----------------------------------------------------------------------------
class _MoodMeterArt extends StatelessWidget {
  const _MoodMeterArt({
    required this.seed,
    this.title,
    this.subtitle,
  });

  final int seed;
  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final percent = 8 + (seed % 18); // 8%..25% low Monday energy!
    const ink = Color(0xFF172D25);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF4F6EE), Color(0xFFE5ECDD)],
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDECEB),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFE5484D)),
                ),
                child: const Text(
                  'LOW ENERGY WARNING',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFE5484D),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '$percent%',
                style: JinhuanTheme.tabular(
                  const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFE5484D),
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            title?.isNotEmpty == true ? title! : '周一精神状态实时监测',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          // Chunky retro battery meter
          Container(
            height: 24,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ink, width: 2),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: (percent / 100).clamp(0.12, 0.35),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF8A7A), Color(0xFFE5484D)],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle?.isNotEmpty == true ? subtitle! : '建议方案：刷 3 分钟尽欢 + 来杯冰美式',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: ink.withValues(alpha: 0.7),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _SubtleGridPainter extends CustomPainter {
  const _SubtleGridPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const step = 20.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SubtleGridPainter oldDelegate) =>
      oldDelegate.color != color;
}
