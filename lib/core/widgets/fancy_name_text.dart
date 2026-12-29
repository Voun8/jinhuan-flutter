import 'package:flutter/material.dart';

import '../theme/jinhuan_colors.dart';
import '../theme/jinhuan_theme.dart';

/// Renders a Jinhuan username with optional fancy rainbow/gradient styling,
/// custom title badge (`title` / `deco['t']`), and optional admin marker.
///
/// Designed for crisp readability in both Warm Paper Light and Deep Forest Dark.
class FancyNameText extends StatelessWidget {
  const FancyNameText({
    super.key,
    required this.name,
    this.title,
    this.fancyName = false,
    this.fancyColors,
    this.deco,
    this.titleColor,
    this.titleShape,
    this.isAdmin = false,
    this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.spacing = 6,
  });

  final String name;
  final String? title;
  final bool fancyName;
  final List<Color>? fancyColors;

  /// Optional raw Jinhuan decoration payload (`{ t, sh, fill, c, c2, fancy, fc }`).
  final Map<String, dynamic>? deco;
  final Color? titleColor;
  final String? titleShape;
  final bool isAdmin;
  final TextStyle? style;
  final int maxLines;
  final TextOverflow overflow;
  final double spacing;

  String? get _resolvedTitle {
    if (title != null && title!.trim().isNotEmpty) return title!.trim();
    final raw = deco?['t'] ?? deco?['title'];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return null;
  }

  bool get _isFancy {
    if (fancyName) return true;
    final raw = deco?['fancy'] ?? deco?['fancyName'];
    return raw == true;
  }

  String get _resolvedShape {
    if (titleShape != null && titleShape!.isNotEmpty) return titleShape!;
    final raw = deco?['sh'];
    if (raw is String && raw.isNotEmpty) return raw;
    return 'pill';
  }

  List<Color> _resolveGradient(bool isDark) {
    if (fancyColors != null && fancyColors!.length >= 2) {
      return fancyColors!;
    }
    final rawFc = deco?['fc'];
    if (rawFc is List) {
      final parsed = rawFc
          .whereType<String>()
          .map(_tryParseHex)
          .whereType<Color>()
          .toList();
      if (parsed.length >= 2) return parsed;
    }
    return isDark
        ? JinhuanColors.fancyRainbowDark
        : JinhuanColors.fancyRainbowLight;
  }

  Color? _resolveTitleAccent(JinhuanPalette p) {
    if (titleColor != null) return titleColor;
    final rawC = deco?['c'];
    if (rawC is String) return _tryParseHex(rawC);
    return null;
  }

  static Color? _tryParseHex(String hex) {
    final cleaned = hex.trim().replaceFirst('#', '');
    if (cleaned.length == 6) {
      final val = int.tryParse('FF$cleaned', radix: 16);
      if (val != null) return Color(val);
    } else if (cleaned.length == 8) {
      final val = int.tryParse(cleaned, radix: 16);
      if (val != null) return Color(val);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final baseStyle =
        (style ?? Theme.of(context).textTheme.titleSmall)?.copyWith(
          fontWeight: style?.fontWeight ?? FontWeight.w600,
          color: style?.color ?? p.text,
        ) ??
        TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text);

    final background =
        context.findAncestorWidgetOfExactType<Material>()?.color ?? p.bg;
    final surface = Color.alphaBlend(background, p.bg);
    final luminance = surface.computeLuminance();
    Color readable(Color ink) {
      double contrast(Color color) {
        final value = Color.alphaBlend(color, surface).computeLuminance();
        return value > luminance
            ? (value + .05) / (luminance + .05)
            : (luminance + .05) / (value + .05);
      }

      if (contrast(ink) >= 4.5) return ink;
      final target = luminance > .179 ? Colors.black : Colors.white;
      for (var step = 1; step < 10; step++) {
        final adjusted = Color.lerp(ink, target, step / 10)!;
        if (contrast(adjusted) >= 4.5) return adjusted;
      }
      return target;
    }

    Widget nameWidget;
    if (_isFancy) {
      final colors = _resolveGradient(p.isDark).map(readable).toList();
      final fontSize = baseStyle.fontSize ?? 13.5;
      final approxWidth = (name.length * fontSize).clamp(36.0, 220.0);
      final shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: colors,
      ).createShader(Rect.fromLTWH(0, 0, approxWidth, fontSize * 1.35));
      nameWidget = Text(
        name,
        maxLines: maxLines,
        overflow: overflow,
        style: baseStyle.copyWith(
          fontWeight: FontWeight.w700,
          foreground: Paint()..shader = shader,
        ),
      );
    } else {
      nameWidget = Text(
        name,
        maxLines: maxLines,
        overflow: overflow,
        style: baseStyle.copyWith(color: readable(baseStyle.color ?? p.text)),
      );
    }

    final resolvedTitle = _resolvedTitle;
    if (resolvedTitle == null && !isAdmin) {
      return nameWidget;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(child: nameWidget),
        if (isAdmin) ...[
          SizedBox(width: spacing * 0.7),
          _TitleBadge(
            text: '站务',
            accent: p.gold,
            bgColor: p.goldSoft,
            shape: 'seal',
          ),
        ],
        if (resolvedTitle != null) ...[
          SizedBox(width: spacing),
          _TitleBadge(
            text: resolvedTitle,
            accent: _resolveTitleAccent(p) ?? p.primary,
            bgColor:
                _resolveTitleAccent(p)
                    ?.withValues(alpha: p.isDark ? 0.22 : 0.13) ??
                p.primarySoft,
            shape: _resolvedShape,
          ),
        ],
      ],
    );
  }
}

class _TitleBadge extends StatelessWidget {
  const _TitleBadge({
    required this.text,
    required this.accent,
    required this.bgColor,
    required this.shape,
  });

  final String text;
  final Color accent;
  final Color bgColor;
  final String shape;

  @override
  Widget build(BuildContext context) {
    final radius = switch (shape) {
      'rect' || 'seal' => BorderRadius.circular(4),
      'tag' => const BorderRadius.only(
        topLeft: Radius.circular(4),
        bottomLeft: Radius.circular(4),
        topRight: Radius.circular(999),
        bottomRight: Radius.circular(999),
      ),
      'ribbon' => const BorderRadius.only(
        topLeft: Radius.circular(8),
        bottomRight: Radius.circular(8),
        topRight: Radius.circular(2),
        bottomLeft: Radius.circular(2),
      ),
      _ => BorderRadius.circular(999),
    };

    if (shape == 'none') {
      return Text(
        '「$text」',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: accent,
          height: 1.1,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: radius,
        border: Border.all(
          color: accent.withValues(alpha: shape == 'seal' ? 0.7 : 0.32),
          width: shape == 'seal' ? 1.2 : 0.9,
        ),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: accent,
          height: 1.15,
          letterSpacing: shape == 'seal' ? 0.4 : 0.1,
        ),
      ),
    );
  }
}
