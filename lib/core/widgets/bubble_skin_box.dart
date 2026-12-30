import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/jinhuan_theme.dart';

/// Metadata entry for a built-in Jinhuan chat bubble skin.
///
/// Shared as a single source of truth between Group Chat, DM, and Skins Studio.
@immutable
class BubbleSkinMeta {
  const BubbleSkinMeta({
    required this.id,
    required this.displayName,
    required this.category,
    required this.previewColors,
    required this.textColor,
    required this.description,
    this.borderColor,
    this.borderWidth = 1.5,
    this.shadowColor,
    this.hardShadow = false,
    this.defaultStamp,
    this.isFixedTheme = true,
    this.isAnimated = false,
    this.isMonospace = false,
    this.radius = 16,
    this.isPixel = false,
    this.hasBobaPearls = false,
    this.hasStarField = false,
    this.hasFizzBubbles = false,
    this.hasNeonStripe = false,
    this.hasRainbowBorder = false,
    this.hasDashedFeel = false,
    this.hasGlossHighlight = false,
    this.diagonalTag,
  });

  final String id;
  final String displayName;
  final String category;
  final List<Color> previewColors;
  final Color textColor;
  final String description;
  final Color? borderColor;
  final double borderWidth;
  final Color? shadowColor;
  final bool hardShadow;
  final String? defaultStamp;
  final bool isFixedTheme;
  final bool isAnimated;
  final bool isMonospace;
  final double radius;
  final bool isPixel;
  final bool hasBobaPearls;
  final bool hasStarField;
  final bool hasFizzBubbles;
  final bool hasNeonStripe;
  final bool hasRainbowBorder;
  final bool hasDashedFeel;
  final bool hasGlossHighlight;
  final String? diagonalTag;
}

/// Complete catalog of built-in Jinhuan bubble skins (`spec-main.md` §1.4 & §3.4).
abstract final class BubbleSkinCatalog {
  static const List<BubbleSkinMeta> all = [
    BubbleSkinMeta(
      id: 'default',
      displayName: '默认温纸',
      category: '基础',
      previewColors: [Color(0xFFEBEEE7), Color(0xFFE6EEDB)],
      textColor: Color(0xFF172D25),
      description: '随昼夜主题自适应的尽欢原生气泡',
      isFixedTheme: false,
      radius: 14,
    ),
    BubbleSkinMeta(
      id: 'pine',
      displayName: '松林纸笺',
      category: '基础',
      previewColors: [Color(0xFFEAF4EE), Color(0xFFD6EBDF)],
      textColor: Color(0xFF172D25),
      borderColor: Color(0xFF2B7A5B),
      description: '尽欢招牌松绿清风，自带森林呼吸感',
      defaultStamp: '🌲',
      radius: 16,
    ),
    BubbleSkinMeta(
      id: 'jelly',
      displayName: '果冻甜心',
      category: '贴纸',
      previewColors: [Color(0xFFFFE4F1), Color(0xFFFFC4DE)],
      textColor: Color(0xFF831843),
      borderColor: Color(0xFFF9A8D4),
      shadowColor: Color(0xFFF9A8D4),
      defaultStamp: '♡',
      hasGlossHighlight: true,
      radius: 18,
      description: '粉嫩果冻高光质感，右上爱心贴纸',
    ),
    BubbleSkinMeta(
      id: 'puff',
      displayName: '棉花云',
      category: '贴纸',
      previewColors: [Color(0xFFFFFFFF), Color(0xFFF3F8FF)],
      textColor: Color(0xFF1E3A8A),
      borderColor: Color(0xFFBFDBFE),
      borderWidth: 2,
      shadowColor: Color(0xFFDBEAFE),
      defaultStamp: '☁',
      radius: 22,
      description: '蓬松轻盈的云朵气泡，柔软圆角',
    ),
    BubbleSkinMeta(
      id: 'paw',
      displayName: '橘猫爪',
      category: '贴纸',
      previewColors: [Color(0xFFFFF7ED), Color(0xFFFFEDD5)],
      textColor: Color(0xFF7C2D12),
      borderColor: Color(0xFFFDBA74),
      borderWidth: 2,
      shadowColor: Color(0xFFFED7AA),
      defaultStamp: '🐾',
      radius: 18,
      description: '暖橘奶猫爪贴纸，底部暖影加厚',
    ),
    BubbleSkinMeta(
      id: 'galaxy',
      displayName: '星河夜话',
      category: '贴纸',
      previewColors: [Color(0xFF1E1B4B), Color(0xFF312E81), Color(0xFF4C1D95)],
      textColor: Color(0xFFEEF2FF),
      borderColor: Color(0xFF6366F1),
      shadowColor: Color(0xFF312E81),
      defaultStamp: '✦',
      hasStarField: true,
      radius: 16,
      description: '深空靛紫星尘散点，右上金色星芒',
    ),
    BubbleSkinMeta(
      id: 'bit',
      displayName: '像素机',
      category: '贴纸',
      previewColors: [Color(0xFFC7F0A8), Color(0xFFB3E58E)],
      textColor: Color(0xFF14361A),
      borderColor: Color(0xFF14361A),
      borderWidth: 2.5,
      shadowColor: Color(0xFF14361A),
      hardShadow: true,
      isPixel: true,
      isMonospace: true,
      defaultStamp: '✚',
      radius: 0,
      description: '掌机经典绿屏，直角像素硬阴影',
    ),
    BubbleSkinMeta(
      id: 'pixel',
      displayName: '像素黑白',
      category: '经典',
      previewColors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      textColor: Color(0xFF111111),
      borderColor: Color(0xFF111111),
      borderWidth: 3,
      shadowColor: Color(0xFF111111),
      hardShadow: true,
      isPixel: true,
      isMonospace: true,
      radius: 0,
      description: '纯白底、黑色硬边与等宽字体',
    ),
    BubbleSkinMeta(
      id: 'petal',
      displayName: '樱吹雪',
      category: '贴纸',
      previewColors: [Color(0xFFFFF1F6), Color(0xFFFFE1EC)],
      textColor: Color(0xFF881337),
      borderColor: Color(0xFFFBCFE8),
      defaultStamp: '🌸',
      radius: 18,
      description: '淡粉樱瓣斜渐变，轻盈春风质感',
    ),
    BubbleSkinMeta(
      id: 'sakura',
      displayName: '樱粉渐变',
      category: '贴纸',
      previewColors: [Color(0xFFFFF1F6), Color(0xFFFFC7DC)],
      textColor: Color(0xFF881337),
      borderColor: Color(0xFFF3A5C1),
      defaultStamp: '🌸',
      radius: 18,
      description: '樱粉渐变与右下樱花点缀',
    ),
    BubbleSkinMeta(
      id: 'boba',
      displayName: '黑糖奶茶',
      category: '贴纸',
      previewColors: [Color(0xFFF5E6D3), Color(0xFFEAD2B4)],
      textColor: Color(0xFF3F2A1D),
      borderColor: Color(0xFFC8A27A),
      borderWidth: 2,
      defaultStamp: '🧋',
      hasBobaPearls: true,
      radius: 16,
      description: '浓郁奶茶渐变，底部一整排珍珠圆点',
    ),
    BubbleSkinMeta(
      id: 'cyber',
      displayName: '赛博霓虹',
      category: '贴纸',
      previewColors: [Color(0xFF0B0F1A), Color(0xFF111827)],
      textColor: Color(0xFFA5F3FC),
      borderColor: Color(0xFF22D3EE),
      borderWidth: 1.5,
      shadowColor: Color(0xFF22D3EE),
      hasNeonStripe: true,
      defaultStamp: '⚡',
      radius: 10,
      description: '霓虹青蓝夜色，左侧洋红能量灯条',
    ),
    BubbleSkinMeta(
      id: 'neon',
      displayName: '霓虹蓝',
      category: '经典',
      previewColors: [Color(0xFF0D0F1A), Color(0xFF0D0F1A)],
      textColor: Color(0xFFB9F7FF),
      borderColor: Color(0xFF37E8FF),
      shadowColor: Color(0xFF37E8FF),
      defaultStamp: '⚡',
      radius: 10,
      description: '深黑蓝底与青色霓虹辉光边框',
    ),
    BubbleSkinMeta(
      id: 'prism',
      displayName: '幻彩描边',
      category: '贴纸',
      previewColors: [Color(0xFFFFFFFF), Color(0xFFFAF5FF)],
      textColor: Color(0xFF1F2937),
      hasRainbowBorder: true,
      borderWidth: 2.5,
      defaultStamp: '✧',
      radius: 17,
      description: '纯白质感配五彩棱镜流光描边',
    ),
    BubbleSkinMeta(
      id: 'mint',
      displayName: '薄荷清茶',
      category: '贴纸',
      previewColors: [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
      textColor: Color(0xFF064E3B),
      borderColor: Color(0xFF6EE7B7),
      borderWidth: 2,
      defaultStamp: '🌿',
      radius: 18,
      description: '清爽冰镇薄荷绿，夏日解腻必备',
    ),
    BubbleSkinMeta(
      id: 'bunny',
      displayName: '奶油兔兔',
      category: '贴纸',
      previewColors: [Color(0xFFFDFAFF), Color(0xFFF3E8FF)],
      textColor: Color(0xFF4C1D95),
      borderColor: Color(0xFFDDD6FE),
      borderWidth: 2,
      defaultStamp: '🐰',
      radius: 18,
      description: '软萌香芋奶油底，点缀粉耳小兔标',
    ),
    BubbleSkinMeta(
      id: 'lemon',
      displayName: '柠檬汽水',
      category: '贴纸',
      previewColors: [Color(0xFFFEF9C3), Color(0xFFFDE68A)],
      textColor: Color(0xFF713F12),
      borderColor: Color(0xFFFACC15),
      borderWidth: 2,
      hasFizzBubbles: true,
      defaultStamp: '🍋',
      radius: 17,
      description: '鲜亮柠檬黄与上升汽水泡泡',
    ),
    BubbleSkinMeta(
      id: 'aurora',
      displayName: '极光流转',
      category: '限定',
      previewColors: [Color(0xFF0D1224), Color(0xFF191436)],
      textColor: Color(0xFFF8FAFC),
      hasRainbowBorder: true,
      isAnimated: true,
      borderWidth: 3,
      shadowColor: Color(0xFF8B5CF6),
      defaultStamp: '✦',
      radius: 17,
      description: '360° 动态流转极光全光谱边框',
    ),
    BubbleSkinMeta(
      id: 'laowu',
      displayName: '老吴严选',
      category: '经典',
      previewColors: [Color(0xFFFFF6D6), Color(0xFFFFE08A)],
      textColor: Color(0xFF5A3B00),
      borderColor: Color(0xFFE0A800),
      borderWidth: 2,
      diagonalTag: '老吴',
      radius: 15,
      description: '经典暖金底配右上红色斜标',
    ),
    BubbleSkinMeta(
      id: 'yinlu',
      displayName: '引路青笺',
      category: '限定',
      previewColors: [Color(0xFFF1F8DC), Color(0xFFE4F2BE)],
      textColor: Color(0xFF31482D),
      borderColor: Color(0xFF94B669),
      shadowColor: Color(0xFFBDD595),
      hardShadow: true,
      hasDashedFeel: true,
      defaultStamp: '🍃',
      radius: 14,
      description: '邀请限定嫩芽绿，虚线手账质感',
    ),
    BubbleSkinMeta(
      id: 'paper',
      displayName: '宣纸手札',
      category: '经典',
      previewColors: [Color(0xFFFCF9F0), Color(0xFFF5EFE0)],
      textColor: Color(0xFF2C241B),
      borderColor: Color(0xFFD6C7AE),
      shadowColor: Color(0xFFD6C7AE),
      defaultStamp: '📜',
      radius: 12,
      description: '温润米黄古宣纸，文人信笺风韵',
    ),
    BubbleSkinMeta(
      id: 'ink',
      displayName: '水墨丹青',
      category: '经典',
      previewColors: [Color(0xFFF6F7F5), Color(0xFFE8ECE7)],
      textColor: Color(0xFF1A201E),
      borderColor: Color(0xFF34423C),
      borderWidth: 1.6,
      diagonalTag: '欢',
      radius: 12,
      description: '素净淡墨配朱红印章落款',
    ),
    BubbleSkinMeta(
      id: 'gold',
      displayName: '鎏金御赐',
      category: '经典',
      previewColors: [Color(0xFFFFF8DC), Color(0xFFFBE29D)],
      textColor: Color(0xFF5E3A00),
      borderColor: Color(0xFFD49B2A),
      borderWidth: 2,
      shadowColor: Color(0xFFEAB308),
      hasGlossHighlight: true,
      defaultStamp: '👑',
      radius: 16,
      description: '皇室鎏金光泽，自带贵气高光',
    ),
    BubbleSkinMeta(
      id: 'candy',
      displayName: '糖果泡泡',
      category: '经典',
      previewColors: [Color(0xFFFFF0F6), Color(0xFFE0F2FE)],
      textColor: Color(0xFF4A1D4E),
      borderColor: Color(0xFFF472B6),
      borderWidth: 1.6,
      defaultStamp: '🍬',
      radius: 18,
      description: '粉蓝双色马卡龙糖果梯度',
    ),
    BubbleSkinMeta(
      id: 'cloud',
      displayName: '晴空云朵',
      category: '经典',
      previewColors: [Color(0xFFF0F9FF), Color(0xFFE0F2FE)],
      textColor: Color(0xFF0C4A6E),
      borderColor: Color(0xFF7DD3FC),
      defaultStamp: '⛅',
      radius: 18,
      description: '晴朗天蓝渐变，通透轻盈',
    ),
    BubbleSkinMeta(
      id: 'night',
      displayName: '静谧午夜',
      category: '经典',
      previewColors: [Color(0xFF182232), Color(0xFF0F172A)],
      textColor: Color(0xFFE2E8F0),
      borderColor: Color(0xFF334155),
      defaultStamp: '🌙',
      radius: 16,
      description: '深夜摸鱼专用低眩光夜空蓝',
    ),
    BubbleSkinMeta(
      id: 'retro',
      displayName: '复古木牌',
      category: '趣味',
      previewColors: [Color(0xFFF5E9D3), Color(0xFFEAD4B0)],
      textColor: Color(0xFF3D2418),
      borderColor: Color(0xFF5A361F),
      borderWidth: 2.2,
      shadowColor: Color(0xFF5A361F),
      hardShadow: true,
      defaultStamp: '🕹️',
      radius: 10,
      description: '鱼鱼谷同款手绘木牌硬阴影',
    ),
    BubbleSkinMeta(
      id: 'glass',
      displayName: '冰晶琉璃',
      category: '趣味',
      previewColors: [Color(0xE6F8FCFF), Color(0xCCF0F9FF)],
      textColor: Color(0xFF172D25),
      borderColor: Color(0xFFBAE6FD),
      hasGlossHighlight: true,
      defaultStamp: '🧊',
      radius: 18,
      description: '清透冰晶玻璃质感与顶部反光',
    ),
    BubbleSkinMeta(
      id: 'sunset',
      displayName: '橘子晚霞',
      category: '自然',
      previewColors: [Color(0xFFFFF1E6), Color(0xFFFFD6BA), Color(0xFFFEC8D8)],
      textColor: Color(0xFF5C2418),
      borderColor: Color(0xFFFCA5A5),
      defaultStamp: '🌅',
      radius: 17,
      description: '傍晚下班时分的温柔橘粉霞光',
    ),
    BubbleSkinMeta(
      id: 'ocean',
      displayName: '蔚蓝海盐',
      category: '自然',
      previewColors: [Color(0xFFE0F7FA), Color(0xFFBAE6FD)],
      textColor: Color(0xFF0E4A6B),
      borderColor: Color(0xFF38BDF8),
      hasFizzBubbles: true,
      defaultStamp: '🌊',
      radius: 17,
      description: '海盐汽水清凉蓝，点缀海浪气泡',
    ),
    BubbleSkinMeta(
      id: 'festive',
      displayName: '尽欢喜庆',
      category: '限定',
      previewColors: [Color(0xFFFFE8E0), Color(0xFFFFD2C4)],
      textColor: Color(0xFF5C1D16),
      borderColor: Color(0xFFE05A47),
      borderWidth: 2,
      shadowColor: Color(0xFF663F37),
      hardShadow: true,
      defaultStamp: '🏮',
      radius: 15,
      description: '节日限定珊瑚喜庆红配暖金点缀',
    ),
  ];

  static final Map<String, BubbleSkinMeta> _byId = {
    for (final s in all) s.id: s,
  };

  /// Alias map so alternate names (`sakura`, `pixel`, `neon`, `cat`) resolve
  /// seamlessly to their rich visual styles.
  static const Map<String, String> _aliases = {
    'cat': 'paw',
    'plain': 'default',
    'none': 'default',
    '': 'default',
  };

  /// Resolves any [skinId] (including aliases and unknown community IDs) to a
  /// valid [BubbleSkinMeta].
  static BubbleSkinMeta resolve(String? skinId) {
    final normalized = (skinId ?? 'default').trim().toLowerCase();
    final canonical = _aliases[normalized] ?? normalized;
    return _byId[canonical] ?? all.first;
  }

  /// Categories in display order for Skins Studio filtering.
  static const List<String> categories = ['全部', '基础', '贴纸', '经典', '自然', '趣味', '限定'];

  /// Returns the effective high-contrast text color for a given bubble skin.
  static Color textColorFor(
    BuildContext context,
    String? skinId, {
    bool isMe = false,
  }) {
    final meta = resolve(skinId);
    if (meta.isFixedTheme) return meta.textColor;
    final p = context.jinhuan;
    if (isMe && !p.isDark) return p.text;
    return p.text;
  }
}

/// Authentic Flutter chat bubble renderer supporting all Jinhuan bubble skins.
///
/// Automatically applies high-contrast [DefaultTextStyle] and [IconTheme] for
/// the resolved skin so chat text and inline badges remain legible in both
/// Light and Dark themes.
class BubbleSkinBox extends StatelessWidget {
  const BubbleSkinBox({
    super.key,
    required this.child,
    this.skinId,
    this.isMe = false,
    this.stamp,
    this.showStamp = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 13, vertical: 9.5),
    this.constraints,
  });

  final Widget child;
  final String? skinId;
  final bool isMe;

  /// Optional custom decorative corner icon/stamp overriding the skin's default.
  final String? stamp;
  final bool showStamp;
  final EdgeInsetsGeometry padding;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final meta = BubbleSkinCatalog.resolve(skinId);
    final effectiveStamp = showStamp ? (stamp ?? meta.defaultStamp) : null;

    if (meta.isAnimated) {
      return _AuroraAnimatedBubble(
        meta: meta,
        isMe: isMe,
        stamp: effectiveStamp,
        padding: padding,
        constraints: constraints,
        child: child,
      );
    }

    return _StaticStyledBubble(
      meta: meta,
      isMe: isMe,
      stamp: effectiveStamp,
      padding: padding,
      constraints: constraints,
      child: child,
    );
  }
}

BorderRadius _bubbleRadius(BubbleSkinMeta meta, bool isMe) {
  if (meta.isPixel) return BorderRadius.zero;
  final r = meta.radius;
  final tail = math.min(6.0, r * 0.35);
  return isMe
      ? BorderRadius.only(
          topLeft: Radius.circular(r),
          topRight: Radius.circular(tail),
          bottomLeft: Radius.circular(r),
          bottomRight: Radius.circular(r),
        )
      : BorderRadius.only(
          topLeft: Radius.circular(tail),
          topRight: Radius.circular(r),
          bottomLeft: Radius.circular(r),
          bottomRight: Radius.circular(r),
        );
}

class _StaticStyledBubble extends StatelessWidget {
  const _StaticStyledBubble({
    required this.meta,
    required this.isMe,
    required this.stamp,
    required this.padding,
    required this.constraints,
    required this.child,
  });

  final BubbleSkinMeta meta;
  final bool isMe;
  final String? stamp;
  final EdgeInsetsGeometry padding;
  final BoxConstraints? constraints;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final radius = _bubbleRadius(meta, isMe);
    final textColor = BubbleSkinCatalog.textColorFor(context, meta.id, isMe: isMe);

    final BoxDecoration innerDecoration;
    if (!meta.isFixedTheme) {
      // Adaptive default bubble: subtle pine-soft tint for `isMe`, surface2/surface for others.
      final bg = isMe
          ? p.primarySoft
          : (p.isDark ? p.surface2 : p.surface);
      final border = isMe
          ? p.primary.withValues(alpha: p.isDark ? 0.35 : 0.22)
          : p.line;
      innerDecoration = BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(color: border, width: 1),
        boxShadow: p.isDark ? null : [p.cardShadow],
      );
    } else {
      final shadows = <BoxShadow>[];
      if (meta.hardShadow && meta.shadowColor != null) {
        shadows.add(
          BoxShadow(
            color: meta.shadowColor!,
            blurRadius: 0,
            offset: const Offset(2.5, 3),
          ),
        );
      } else if (meta.shadowColor != null) {
        shadows.add(
          BoxShadow(
            color: meta.shadowColor!.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        );
      }

      innerDecoration = BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: meta.previewColors,
        ),
        borderRadius: radius,
        border: meta.hasRainbowBorder
            ? null
            : Border.all(
                color: meta.borderColor ?? Colors.transparent,
                width: meta.borderWidth,
              ),
        boxShadow: shadows.isEmpty ? null : shadows,
      );
    }

    Widget bubbleBody = ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          if (meta.hasStarField ||
              meta.hasBobaPearls ||
              meta.hasFizzBubbles ||
              meta.hasGlossHighlight ||
              meta.hasDashedFeel)
            Positioned.fill(
              child: CustomPaint(
                painter: _BubbleDecorPainter(meta: meta),
              ),
            ),
          if (meta.hasNeonStripe)
            Positioned(
              left: 0,
              top: 4,
              bottom: 4,
              width: 3.5,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF472B6),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFF472B6).withValues(alpha: 0.7),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: padding,
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: textColor,
                fontFamily: meta.isMonospace ? 'monospace' : null,
                height: 1.5,
              ),
              child: IconTheme.merge(
                data: IconThemeData(color: textColor),
                child: child,
              ),
            ),
          ),
        ],
      ),
    );

    Widget framed;
    if (meta.hasRainbowBorder) {
      framed = Container(
        constraints: constraints,
        padding: EdgeInsets.all(meta.borderWidth),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF472B6),
              Color(0xFFFBBF24),
              Color(0xFF34D399),
              Color(0xFF60A5FA),
              Color(0xFFA78BFA),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFA78BFA).withValues(alpha: 0.22),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Container(
          decoration: innerDecoration,
          child: bubbleBody,
        ),
      );
    } else {
      framed = Container(
        constraints: constraints,
        decoration: innerDecoration,
        child: bubbleBody,
      );
    }

    if (stamp == null && meta.diagonalTag == null) {
      return framed;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        framed,
        if (meta.diagonalTag != null)
          Positioned(
            top: -6,
            right: -6,
            child: Transform.rotate(
              angle: 0.14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFD93A2B),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.white, width: 1),
                ),
                child: Text(
                  meta.diagonalTag!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          )
        else if (stamp != null && stamp!.isNotEmpty)
          Positioned(
            top: -7,
            right: isMe ? null : -7,
            left: isMe ? -7 : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
              decoration: BoxDecoration(
                color: meta.previewColors.first,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: meta.borderColor ?? p.line,
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                stamp!,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.1,
                  color: meta.id == 'bit'
                      ? const Color(0xFFD93A2B)
                      : textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Animated 360° rotating full-spectrum border for the `aurora` bubble skin.
class _AuroraAnimatedBubble extends StatefulWidget {
  const _AuroraAnimatedBubble({
    required this.meta,
    required this.isMe,
    required this.stamp,
    required this.padding,
    required this.constraints,
    required this.child,
  });

  final BubbleSkinMeta meta;
  final bool isMe;
  final String? stamp;
  final EdgeInsetsGeometry padding;
  final BoxConstraints? constraints;
  final Widget child;

  @override
  State<_AuroraAnimatedBubble> createState() => _AuroraAnimatedBubbleState();
}

class _AuroraAnimatedBubbleState extends State<_AuroraAnimatedBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = _bubbleRadius(widget.meta, widget.isMe);
    final innerRadius = BorderRadius.circular(math.max(0, widget.meta.radius - 2.5));

    final innerContent = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: widget.meta.previewColors,
        ),
        borderRadius: innerRadius,
      ),
      child: ClipRRect(
        borderRadius: innerRadius,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _BubbleDecorPainter(
                  meta: widget.meta,
                  forceStars: true,
                ),
              ),
            ),
            Padding(
              padding: widget.padding,
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: widget.meta.textColor,
                  height: 1.5,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(color: widget.meta.textColor),
                  child: widget.child,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final animatedBox = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          constraints: widget.constraints,
          padding: EdgeInsets.all(widget.meta.borderWidth),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: SweepGradient(
              colors: const [
                Color(0xFF38BDF8),
                Color(0xFFA78BFA),
                Color(0xFFF472B6),
                Color(0xFFFDE047),
                Color(0xFF34D399),
                Color(0xFF38BDF8),
              ],
              transform: GradientRotation(_controller.value * math.pi * 2),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: child,
        );
      },
      child: innerContent,
    );

    if (widget.stamp == null || widget.stamp!.isEmpty) {
      return animatedBox;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        animatedBox,
        Positioned(
          top: -7,
          right: widget.isMe ? null : -7,
          left: widget.isMe ? -7 : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: const Color(0xFF191436),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFF38BDF8), width: 1),
            ),
            child: Text(
              widget.stamp!,
              style: const TextStyle(
                color: Color(0xFFFDE047),
                fontSize: 10.5,
                height: 1.1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BubbleDecorPainter extends CustomPainter {
  const _BubbleDecorPainter({
    required this.meta,
    this.forceStars = false,
  });

  final BubbleSkinMeta meta;
  final bool forceStars;

  @override
  void paint(Canvas canvas, Size size) {
    if (meta.hasGlossHighlight) {
      final glossPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.42));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(8, 3, math.max(0, size.width - 16), size.height * 0.32),
          const Radius.circular(12),
        ),
        glossPaint,
      );
    }

    if (meta.hasStarField || forceStars) {
      final starPaint = Paint()..color = Colors.white.withValues(alpha: 0.5);
      final goldPaint = Paint()..color = const Color(0xFFFDE047).withValues(alpha: 0.7);
      const pts = [
        (0.12, 0.24, 1.3, false),
        (0.28, 0.72, 1.0, false),
        (0.54, 0.18, 1.5, true),
        (0.76, 0.64, 1.1, false),
        (0.88, 0.28, 1.6, true),
        (0.42, 0.84, 1.0, false),
      ];
      for (final (fx, fy, r, isGold) in pts) {
        canvas.drawCircle(
          Offset(size.width * fx, size.height * fy),
          r,
          isGold ? goldPaint : starPaint,
        );
      }
    }

    if (meta.hasBobaPearls) {
      final pearlPaint = Paint()..color = const Color(0xFF4A2E1B).withValues(alpha: 0.26);
      final highlightPaint = Paint()..color = Colors.white.withValues(alpha: 0.35);
      const step = 16.0;
      for (double x = 10; x < size.width - 6; x += step) {
        final y = size.height - 5.5;
        canvas.drawCircle(Offset(x, y), 3.6, pearlPaint);
        canvas.drawCircle(Offset(x - 1, y - 1), 1.0, highlightPaint);
      }
    }

    if (meta.hasFizzBubbles) {
      final ringPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1;
      const bubbles = [
        (0.14, 0.78, 3.0),
        (0.22, 0.42, 2.0),
        (0.84, 0.74, 3.5),
        (0.78, 0.34, 2.2),
        (0.62, 0.82, 2.4),
      ];
      for (final (fx, fy, r) in bubbles) {
        canvas.drawCircle(Offset(size.width * fx, size.height * fy), r, ringPaint);
      }
    }

    if (meta.hasDashedFeel) {
      final dotPaint = Paint()
        ..color = const Color(0xFF94B669).withValues(alpha: 0.4)
        ..strokeWidth = 1;
      for (double x = 8; x < size.width - 8; x += 8) {
        canvas.drawLine(
          Offset(x, size.height - 4),
          Offset(x + 4, size.height - 4),
          dotPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BubbleDecorPainter oldDelegate) =>
      oldDelegate.meta.id != meta.id || oldDelegate.forceStars != forceStars;
}
