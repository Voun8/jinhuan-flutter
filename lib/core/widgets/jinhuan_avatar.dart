import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/jinhuan_api_client.dart';
import '../storage/app_preferences.dart';
import '../theme/jinhuan_colors.dart';
import '../theme/jinhuan_theme.dart';
import 'jinhuan_cached_image.dart';

/// User avatar with 5-tier Jinhuan badge ring (`tier` 0..5), optional online
/// indicator dot, and crisp deterministic initials fallback.
///
/// Tier rings match `spec-main.md` (`u-badge`):
/// - `0`: Clean hairline border
/// - `1`: Bronze metallic gradient
/// - `2`: Silver metallic gradient
/// - `3`: Gold gradient + subtle warm glow
/// - `4`: Static Rainbow `SweepGradient`
/// - `5`: Rotating Legendary `SweepGradient` + golden aura glow
class JinhuanAvatar extends StatelessWidget {
  const JinhuanAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 40,
    this.tier = 0,
    this.isOnline = false,
    this.badgeEmoji,
    this.onTap,
  });

  final String name;
  final String? imageUrl;
  final double size;

  /// Badge ring tier from 0 (none) to 5 (legendary rotating ring).
  final int tier;
  final bool isOnline;
  final String? badgeEmoji;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final clampedTier = tier.clamp(0, 5);
    final ringThickness = clampedTier == 0
        ? 1.0
        : (size >= 56 ? 3.2 : (size >= 36 ? 2.4 : 1.8));
    final innerGap = clampedTier == 0 ? 0.0 : (size >= 56 ? 2.5 : 1.5);
    final innerSize = math.max(12.0, size - (ringThickness + innerGap) * 2);

    Widget avatarCore = _AvatarCore(
      name: name,
      imageUrl: imageUrl,
      size: innerSize,
    );

    Widget framed;
    if (clampedTier == 5) {
      framed = _LegendaryAnimatedRing(
        size: size,
        ringThickness: ringThickness,
        innerGap: innerGap,
        child: avatarCore,
      );
    } else {
      framed = _StaticTierRing(
        size: size,
        tier: clampedTier,
        ringThickness: ringThickness,
        innerGap: innerGap,
        child: avatarCore,
      );
    }

    Widget result = SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          framed,
          if (isOnline)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: math.max(9, size * 0.25),
                height: math.max(9, size * 0.25),
                decoration: BoxDecoration(
                  color: const Color(0xFF22C55E),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: context.jinhuan.surface,
                    width: size >= 44 ? 2.2 : 1.6,
                  ),
                ),
              ),
            ),
          if (badgeEmoji != null && badgeEmoji!.isNotEmpty)
            Positioned(
              right: -3,
              top: -3,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: context.jinhuan.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.jinhuan.line, width: 1),
                ),
                child: Text(
                  badgeEmoji!,
                  style: TextStyle(fontSize: math.max(9, size * 0.24)),
                ),
              ),
            ),
        ],
      ),
    );

    if (onTap != null) {
      result = GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: result,
      );
    }

    return result;
  }
}

class _StaticTierRing extends StatelessWidget {
  const _StaticTierRing({
    required this.size,
    required this.tier,
    required this.ringThickness,
    required this.innerGap,
    required this.child,
  });

  final double size;
  final int tier;
  final double ringThickness;
  final double innerGap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;

    if (tier == 0) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.line, width: 1),
        ),
        child: ClipOval(child: child),
      );
    }

    final Gradient gradient = switch (tier) {
      1 => const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: JinhuanColors.tier1Bronze,
        ),
      2 => const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: JinhuanColors.tier2Silver,
        ),
      3 => const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: JinhuanColors.tier3Gold,
        ),
      _ => const SweepGradient(colors: JinhuanColors.tier4Rainbow),
    };

    final List<BoxShadow>? shadows = switch (tier) {
      3 => [
          BoxShadow(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
            blurRadius: 8,
            spreadRadius: 0.5,
          ),
        ],
      4 => [
          BoxShadow(
            color: const Color(0xFFA78BFA).withValues(alpha: 0.32),
            blurRadius: 10,
            spreadRadius: 0.5,
          ),
        ],
      _ => null,
    };

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ringThickness),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: gradient,
        boxShadow: shadows,
      ),
      child: Container(
        padding: EdgeInsets.all(innerGap),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.surface,
        ),
        child: ClipOval(child: child),
      ),
    );
  }
}

class _LegendaryAnimatedRing extends StatefulWidget {
  const _LegendaryAnimatedRing({
    required this.size,
    required this.ringThickness,
    required this.innerGap,
    required this.child,
  });

  final double size;
  final double ringThickness;
  final double innerGap;
  final Widget child;

  @override
  State<_LegendaryAnimatedRing> createState() => _LegendaryAnimatedRingState();
}

class _LegendaryAnimatedRingState extends State<_LegendaryAnimatedRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  ScrollPosition? _scrollPosition;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (_scrollPosition != next) {
      _scrollPosition?.isScrollingNotifier.removeListener(_onScrollState);
      _scrollPosition = next;
      _scrollPosition?.isScrollingNotifier.addListener(_onScrollState);
      _onScrollState();
    }
  }

  void _onScrollState() {
    final scrolling = _scrollPosition?.isScrollingNotifier.value ?? false;
    if (scrolling && _controller.isAnimating) {
      _controller.stop(canceled: false);
    } else if (!scrolling && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _scrollPosition?.isScrollingNotifier.removeListener(_onScrollState);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return RepaintBoundary(
      child: AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          width: widget.size,
          height: widget.size,
          padding: EdgeInsets.all(widget.ringThickness),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(
              colors: JinhuanColors.tier5Legend,
              transform: GradientRotation(_controller.value * math.pi * 2),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFDE047).withValues(alpha: 0.45),
                blurRadius: 12,
                spreadRadius: 1,
              ),
            ],
          ),
          child: child,
        );
      },
      child: Container(
        padding: EdgeInsets.all(widget.innerGap),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.surface,
        ),
        child: ClipOval(child: widget.child),
      ),
      ),
    );
  }
}

class _AvatarCore extends ConsumerWidget {
  const _AvatarCore({
    required this.name,
    required this.imageUrl,
    required this.size,
  });

  final String name;
  final String? imageUrl;
  final double size;

  static const List<List<Color>> _fallbackPalettes = [
    [Color(0xFF1F6B4F), Color(0xFF3E8E6E)], // Pine
    [Color(0xFF4F6D45), Color(0xFF8AA860)], // Moss Apple
    [Color(0xFFC26D52), Color(0xFFE6967A)], // Coral Terracotta
    [Color(0xFF3D6E8F), Color(0xFF69A2C4)], // Sea Cove
    [Color(0xFF8B5E3C), Color(0xFFC69363)], // Warm Wood
    [Color(0xFF6B538C), Color(0xFF9F84C4)], // Twilight Plum
    [Color(0xFFB57A25), Color(0xFFE0A94B)], // Warm Gold
    [Color(0xFF2D7A78), Color(0xFF5FB2A9)], // Jade Mint
  ];

  String get _initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '欢';
    final runes = trimmed.runes.toList();
    final first = String.fromCharCode(runes.first);
    // 英文/拉丁用户名最多展示前 2 个大写字母。
    if (runes.first < 128 && runes.length >= 2) {
      final second = String.fromCharCode(runes[1]);
      return '$first$second'.toUpperCase();
    }
    return first.toUpperCase();
  }

  List<Color> get _palette {
    var hash = 0;
    for (final unit in name.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return _fallbackPalettes[hash % _fallbackPalettes.length];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _palette,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: math.max(10, size * 0.42),
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );

    final api = ref.watch(jinhuanApiClientProvider);
    final url = resolveJinhuanMediaUrl(imageUrl, baseUrl: api.serverOrigin);
    if (url == null) return fallback;

    final headers = kIsWeb
        ? null
        : jinhuanMediaHeadersFor(
            url,
            serverOrigin: api.serverOrigin,
            sessionCookie: api.sessionCookie,
          );
    return Image(
      image: jinhuanCachedImage(context, url, size, headers: headers),
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => fallback,
      frameBuilder: (_, child, frame, _) => frame == null ? fallback : child,
    );
  }
}

/// Rarity tiers for Jinhuan collectible badges (`spec-main.md` §3.4).
enum JinhuanBadgeRarity { legend, epic, rare, fun }

/// Collectible badge pill with rarity gradient fill + optional tier ring.
class JinhuanBadgePill extends StatelessWidget {
  const JinhuanBadgePill({
    super.key,
    required this.label,
    this.emoji,
    this.rarity = JinhuanBadgeRarity.rare,
    this.tier = 1,
    this.compact = false,
  });

  final String label;
  final String? emoji;
  final JinhuanBadgeRarity rarity;
  final int tier;
  final bool compact;

  List<Color> get _bgColors => switch (rarity) {
        JinhuanBadgeRarity.legend => const [Color(0xFFF59E0B), Color(0xFFFDE047)],
        JinhuanBadgeRarity.epic => const [Color(0xFF7C3AED), Color(0xFFDB2777)],
        JinhuanBadgeRarity.rare => const [Color(0xFF0369A1), Color(0xFF0D9488)],
        JinhuanBadgeRarity.fun => const [Color(0xFFE11D48), Color(0xFFEA580C)],
      };

  Color get _inkColor =>
      rarity == JinhuanBadgeRarity.legend ? const Color(0xFF451A03) : Colors.white;

  @override
  Widget build(BuildContext context) {
    final clampedTier = tier.clamp(1, 5);
    final borderColors = switch (clampedTier) {
      1 => JinhuanColors.tier1Bronze,
      2 => JinhuanColors.tier2Silver,
      3 => JinhuanColors.tier3Gold,
      4 => JinhuanColors.tier4Rainbow,
      _ => JinhuanColors.tier5Legend,
    };

    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(colors: borderColors),
      ),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 10,
          vertical: compact ? 2.5 : 4,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _bgColors,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (emoji != null && emoji!.isNotEmpty) ...[
              Text(emoji!, style: TextStyle(fontSize: compact ? 10 : 12)),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                color: _inkColor,
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: 4),
              Text(
                'Lv$clampedTier',
                style: TextStyle(
                  color: _inkColor.withValues(alpha: 0.85),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
