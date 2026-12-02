import 'package:flutter/material.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';

String formatValleyCoins(int coins) {
  final str = coins.toString();
  final buf = StringBuffer();
  for (var i = 0; i < str.length; i++) {
    if (i > 0 && (str.length - i) % 3 == 0) {
      buf.write(',');
    }
    buf.write(str[i]);
  }
  return buf.toString();
}

/// Signature Fish Valley pixel-wood signboard card (`#F2E2BF` + `#5A361F`).
class ValleyWoodCard extends StatelessWidget {
  const ValleyWoodCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.only(bottom: 12),
    this.color = JinhuanColors.valleyWood,
    this.borderColor = JinhuanColors.valleyBorder,
    this.radius = 14,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color color;
  final Color borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 2),
        boxShadow: const [
          BoxShadow(
            color: JinhuanColors.valleyBorder,
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Inner cream panel inside a wood signboard (`#FFF7E3`).
class ValleyCreamPanel extends StatelessWidget {
  const ValleyCreamPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.borderColor = JinhuanColors.valleyBorderSub,
    this.color = JinhuanColors.valleyCream,
    this.radius = 10,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: child,
    );
  }
}

/// Tactile pixel-wood action button with crisp hard offset shadow.
class ValleyWoodButton extends StatelessWidget {
  const ValleyWoodButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.emoji,
    this.topColor = JinhuanColors.valleyConfirmTop,
    this.bottomColor = JinhuanColors.valleyConfirmBottom,
    this.textColor = Colors.white,
    this.compact = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? emoji;
  final Color topColor;
  final Color bottomColor;
  final Color textColor;
  final bool compact;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final active = enabled && onPressed != null;
    return Opacity(
      opacity: active ? 1.0 : 0.5,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: active ? onPressed : null,
          borderRadius: BorderRadius.circular(10),
          child: Ink(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 14,
              vertical: compact ? 7 : 10,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [topColor, bottomColor],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: JinhuanColors.valleyBorder,
                width: 1.8,
              ),
              boxShadow: const [
                BoxShadow(
                  color: JinhuanColors.valleyBorder,
                  offset: Offset(0, 2),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (emoji != null) ...[
                  Text(emoji!, style: TextStyle(fontSize: compact ? 13 : 15)),
                  const SizedBox(width: 5),
                ] else if (icon != null) ...[
                  Icon(icon, size: compact ? 14 : 16, color: textColor),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontSize: compact ? 12 : 13.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Golden / red energy progress bar matching Fish Valley spec.
class ValleyEnergyBar extends StatelessWidget {
  const ValleyEnergyBar({
    super.key,
    required this.energy,
    required this.maxEnergy,
  });

  final int energy;
  final int maxEnergy;

  @override
  Widget build(BuildContext context) {
    final ratio = maxEnergy > 0 ? (energy / maxEnergy).clamp(0.0, 1.0) : 0.0;
    final low = ratio < 0.25;

    return Row(
      children: [
        const Text('⚡', style: TextStyle(fontSize: 13)),
        const SizedBox(width: 4),
        Expanded(
          child: Container(
            height: 14,
            decoration: BoxDecoration(
              color: JinhuanColors.valleyBorder.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: JinhuanColors.valleyBorder,
                width: 1.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: ratio,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: low
                        ? const [
                            JinhuanColors.valleyLowEnergyTop,
                            JinhuanColors.valleyLowEnergyBottom,
                          ]
                        : const [
                            JinhuanColors.valleyEnergyTop,
                            JinhuanColors.valleyEnergyBottom,
                          ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '$energy/$maxEnergy',
          style: JinhuanTheme.tabular(
            const TextStyle(
              color: JinhuanColors.valleyInk,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class ValleySectionTitle extends StatelessWidget {
  const ValleySectionTitle({
    super.key,
    required this.emoji,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String emoji;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: JinhuanColors.valleyInk,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: JinhuanColors.valleyBorderSub,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
