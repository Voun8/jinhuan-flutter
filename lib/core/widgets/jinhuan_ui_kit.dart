import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/jinhuan_colors.dart';
import '../theme/jinhuan_theme.dart';
import 'liquid_glass.dart';

export 'liquid_glass.dart';

/// Refined pill tag/filter chip matching Jinhuan's warm paper aesthetic.
class JinhuanTagChip extends StatelessWidget {
  const JinhuanTagChip({
    super.key,
    required this.label,
    this.selected = false,
    this.showHash = false,
    this.icon,
    this.count,
    this.color,
    this.compact = false,
    this.onTap,
  });

  final String label;
  final bool selected;
  final bool showHash;
  final IconData? icon;
  final int? count;
  final Color? color;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final accent = color ?? p.primary;

    final bg = selected
        ? (color != null
            ? accent.withValues(alpha: p.isDark ? 0.24 : 0.14)
            : p.primarySoft)
        : p.surface2;
    final border = selected ? accent.withValues(alpha: 0.55) : p.line;
    final fg = selected ? accent : p.text2;

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 12,
        vertical: compact ? 4 : 6.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 12.5 : 14, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            showHash ? '#$label' : label,
            style: TextStyle(
              fontSize: compact ? 11.5 : 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: fg,
              height: 1.1,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 5),
            Text(
              '$count',
              style: JinhuanTheme.tabular(
                TextStyle(
                  fontSize: compact ? 10.5 : 11,
                  fontWeight: FontWeight.w600,
                  color: fg.withValues(alpha: 0.72),
                  height: 1.1,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
        child: content,
      ),
    );
  }
}

/// Editorial mobile section header with optional accent indicator & action.
class JinhuanSectionHeader extends StatelessWidget {
  const JinhuanSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.trailing,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: p.primary),
            const SizedBox(width: 7),
          ] else ...[
            Container(
              width: 3.5,
              height: 15,
              decoration: BoxDecoration(
                color: p.primary,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: textTheme.titleMedium),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    style: textTheme.bodySmall?.copyWith(color: p.text3),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: p.primary,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(LucideIcons.chevronRight, size: 14, color: p.primary),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Friendly Jinhuan-tone empty state widget.
class JinhuanEmptyState extends StatelessWidget {
  const JinhuanEmptyState({
    super.key,
    required this.title,
    this.subtitle = '摸鱼片刻，尽欢就好。',
    this.icon = LucideIcons.sparkles,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 28,
          vertical: compact ? 20 : 44,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 48 : 62,
              height: compact ? 48 : 62,
              decoration: BoxDecoration(
                color: p.primarySoft,
                shape: BoxShape.circle,
                border: Border.all(
                  color: p.primary.withValues(alpha: 0.18),
                  width: 1,
                ),
              ),
              child: Icon(
                icon,
                size: compact ? 22 : 28,
                color: p.primary,
              ),
            ),
            SizedBox(height: compact ? 12 : 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: textTheme.titleMedium,
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(color: p.text3),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// iOS 26 Liquid Glass container for top headers, floating search bars, or chat bars.
///
/// Upgraded to multi-layer Liquid Glass optics while keeping full backward
/// compatibility with existing callers.
class JinhuanGlassBar extends StatelessWidget {
  const JinhuanGlassBar({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    this.borderRadius,
    this.blurSigma = 24,
    this.showBottomBorder = false,
    this.showTopBorder = false,
    this.tintColor,
    this.elevation = 0.0,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;
  final double blurSigma;
  final bool showBottomBorder;
  final bool showTopBorder;
  final Color? tintColor;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final sigma = blurSigma.clamp(0.0, 40.0);

    // Floating rounded bars delegate directly to full LiquidGlassSurface optics.
    if (borderRadius != null) {
      return LiquidGlassSurface(
        borderRadius: borderRadius,
        padding: padding,
        blurSigma: sigma,
        tintColor: tintColor,
        elevation: elevation > 0 ? elevation : 0.85,
        child: child,
      );
    }

    // Edge-to-edge top/bottom glass bars with subtle top caustic sheen + hairline rim.
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.mirror,
        ),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: p.isDark
                  ? [
                      const Color(0xFF243E32).withValues(alpha: 0.78),
                      const Color(0xFF192E24).withValues(alpha: 0.72),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.80),
                      JinhuanColors.lightBg.withValues(alpha: 0.70),
                    ],
            ),
            border: Border(
              top: showTopBorder
                  ? BorderSide(color: p.glassRimBright, width: 1)
                  : BorderSide.none,
              bottom: showBottomBorder
                  ? BorderSide(
                      color: p.isDark
                          ? p.line.withValues(alpha: 0.75)
                          : p.glassRimSoft,
                      width: 1,
                    )
                  : BorderSide.none,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Elevated Jinhuan card container with hairline border & subtle warm shadow.
class JinhuanSurfaceCard extends StatelessWidget {
  const JinhuanSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.borderRadius = JinhuanColors.radiusCard,
    this.color,
    this.borderColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final radius = BorderRadius.circular(borderRadius);

    Widget box = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color ?? p.surface,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? p.line, width: 1),
        boxShadow: [p.cardShadow],
      ),
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: radius,
                child: Padding(padding: padding, child: child),
              ),
            ),
    );

    return box;
  }
}

/// Visual tone for [JinhuanToast].
enum JinhuanToastType { info, success, warning, error }

/// Crisp floating pill toast helper built on [ScaffoldMessenger].
abstract final class JinhuanToast {
  static void show(
    BuildContext context,
    String message, {
    JinhuanToastType type = JinhuanToastType.info,
    Duration duration = const Duration(milliseconds: 2200),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final p = context.jinhuan;

    final (IconData icon, Color accent) = switch (type) {
      JinhuanToastType.success => (LucideIcons.circleCheck, p.ok),
      JinhuanToastType.warning => (LucideIcons.triangleAlert, p.warn),
      JinhuanToastType.error => (LucideIcons.circleAlert, p.err),
      JinhuanToastType.info => (LucideIcons.sparkles, p.brandAccent),
    };

    final bg = p.isDark ? JinhuanColors.lightSurface : JinhuanColors.darkSurface;
    final fg = p.isDark ? JinhuanColors.lightText : JinhuanColors.darkText;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration,
          backgroundColor: bg,
          elevation: 4,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          ),
          content: Row(
            children: [
              Icon(icon, size: 17, color: accent),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: fg,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          action: (actionLabel != null && onAction != null)
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: accent,
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }
}
