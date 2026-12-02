import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/jinhuan_theme.dart';

/// Official Jinhuan (尽欢) stacked-card logo vector (`logo.svg`, viewBox 0 0 64 64).
const String _kJinhuanLogoSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
  <g fill="#000000">
    <path d="M8 13 L27 7 Q32 5 34 11 L42 36 Q44 43 37 47 L25 53 Q17 56 14 48 L4 24 Q1 16 8 13 Z M12 21 L21 44 L31 40 L24 18 Z" fill-rule="evenodd"/>
    <path d="M38 10 L54 15 Q61 17 59 24 L51 47 Q48 54 41 51 L33 47 L39 39 L42 41 L49 23 L39 20 Z"/>
  </g>
</svg>
''';

/// Official Jinhuan (尽欢) hand-lettered calligraphy wordmark (`wordmark.svg`, viewBox 11 12 138 66).
const String _kJinhuanWordmarkSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="138" height="66" viewBox="11 12 138 66">
  <g transform="translate(10 8) scale(1)">
    <g fill="#000000">
      <path d="M9 7 L45 7 L51 11 L48 29 L23 30 L19 25 L41 24 L43 13 L17 13 Z"/>
      <path d="M11 10 L20 9 C20 29 16 41 5 51 L2 48 C10 35 12 23 11 10 Z"/>
      <path d="M20 25 C27 31 39 39 53 42 L49 49 C35 46 22 35 17 29 Z"/>
      <path d="M20 42 C25 42 31 45 34 48 L29 53 C25 49 22 47 18 46 Z"/>
      <path d="M22 55 C29 56 36 59 40 63 L34 68 C29 63 25 61 20 59 Z"/>
      <path d="M65 15 L87 15 L90 19 C86 35 77 45 63 51 L61 47 C72 39 78 30 81 22 L67 22 Z"/>
      <path d="M67 24 C76 30 84 36 91 44 L86 50 C79 40 71 32 65 29 Z"/>
      <path d="M101 5 L110 8 C106 18 100 27 91 33 L88 30 C95 22 99 14 101 5 Z"/>
      <path d="M101 17 L123 17 L127 21 L119 33 L115 31 L117 24 L99 24 Z"/>
      <path d="M105 28 L113 30 C109 49 103 61 87 69 L84 65 C99 54 103 42 105 28 Z"/>
      <path d="M109 37 C115 50 124 58 138 62 L133 68 C119 62 110 50 105 40 Z"/>
    </g>
  </g>
</svg>
''';

/// Authentic Jinhuan stacked-card brand mark.
///
/// Automatically tints with the active theme's `primary` color (Pine Green in
/// Warm Paper Light, Apple Green in Deep Forest Dark) unless [color] is given.
class JinhuanLogo extends StatelessWidget {
  const JinhuanLogo({
    super.key,
    this.size = 28,
    this.color,
    this.withBadge = false,
  });

  final double size;
  final Color? color;

  /// When true, wraps the icon in a soft rounded brand tile.
  final bool withBadge;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final tint = color ?? p.primary;

    final svg = SvgPicture.string(
      _kJinhuanLogoSvg,
      width: withBadge ? size * 0.64 : size,
      height: withBadge ? size * 0.64 : size,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
      semanticsLabel: '尽欢 Logo',
    );

    if (!withBadge) return svg;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.primarySoft,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: p.primary.withValues(alpha: 0.2)),
      ),
      alignment: Alignment.center,
      child: svg,
    );
  }
}

/// Authentic Jinhuan hand-lettered calligraphy wordmark («尽欢»).
class JinhuanWordmark extends StatelessWidget {
  const JinhuanWordmark({
    super.key,
    this.height = 24,
    this.color,
  });

  final double height;
  final Color? color;

  /// Native aspect ratio of `wordmark.svg` (138 / 66).
  static const double aspectRatio = 138 / 66;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final tint = color ?? p.primary;

    return SvgPicture.string(
      _kJinhuanWordmarkSvg,
      height: height,
      width: height * aspectRatio,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
      semanticsLabel: '尽欢',
    );
  }
}

/// Combined logo + calligraphy wordmark (+ optional serif slogan).
class JinhuanBrandLockup extends StatelessWidget {
  const JinhuanBrandLockup({
    super.key,
    this.logoSize = 28,
    this.wordmarkHeight = 22,
    this.color,
    this.showSlogan = false,
    this.slogan = '摸鱼片刻，尽欢就好。',
  });

  final double logoSize;
  final double wordmarkHeight;
  final Color? color;
  final bool showSlogan;
  final String slogan;

  @override
  Widget build(BuildContext context) {
    final lockup = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        JinhuanLogo(size: logoSize, color: color),
        SizedBox(width: logoSize * 0.28),
        JinhuanWordmark(height: wordmarkHeight, color: color),
      ],
    );

    if (!showSlogan) return lockup;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        lockup,
        const SizedBox(height: 6),
        Text(
          slogan,
          style: JinhuanTheme.sloganStyle(context, fontSize: 13.5),
        ),
      ],
    );
  }
}
