import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/jinhuan_theme.dart';

/// 尽欢统一加载组件的尺寸档位。
enum JinhuanLoadingSize { xs, sm, md, lg }

/// 双弧松墨环加载组件。
class JinhuanLoading extends StatefulWidget {
  const JinhuanLoading({
    super.key,
    this.size = JinhuanLoadingSize.md,
    this.dimension,
    this.strokeWidth,
    this.color,
    this.secondaryColor,
    this.trackColor,
    this.progress,
    this.semanticsLabel = '加载中',
  });

  final JinhuanLoadingSize size;
  final double? dimension;
  final double? strokeWidth;
  final Color? color;
  final Color? secondaryColor;
  final Color? trackColor;
  final double? progress;
  final String? semanticsLabel;

  @override
  State<JinhuanLoading> createState() => _JinhuanLoadingState();
}

class _JinhuanLoadingState extends State<JinhuanLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1850),
  )..repeat();

  bool _reducedMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion == reducedMotion) return;
    _reducedMotion = reducedMotion;
    _controller.duration = reducedMotion
        ? const Duration(milliseconds: 2600)
        : const Duration(milliseconds: 1850);
    if (!_controller.isAnimating) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.jinhuan;
    final dimension = widget.dimension ?? _defaultDimension(widget.size);
    final strokeWidth = widget.strokeWidth ?? _defaultStroke(widget.size);
    final primary = widget.color ?? palette.primary;
    final secondary = widget.secondaryColor ?? palette.gold;
    final track = widget.trackColor ?? primary.withValues(alpha: 0.14);
    final progress = widget.progress?.clamp(0.0, 1.0);

    return Semantics(
      label: widget.semanticsLabel,
      liveRegion: true,
      child: SizedBox.square(
        dimension: dimension,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return CustomPaint(
              painter: _JinhuanLoadingPainter(
                animationValue: _controller.value,
                reducedMotion: _reducedMotion,
                progress: progress,
                primary: primary,
                secondary: secondary,
                track: track,
                strokeWidth: strokeWidth,
                showInnerArc: dimension > 16,
              ),
            );
          },
        ),
      ),
    );
  }

  double _defaultDimension(JinhuanLoadingSize size) {
    return switch (size) {
      JinhuanLoadingSize.xs => 14,
      JinhuanLoadingSize.sm => 20,
      JinhuanLoadingSize.md => 28,
      JinhuanLoadingSize.lg => 42,
    };
  }

  double _defaultStroke(JinhuanLoadingSize size) {
    return switch (size) {
      JinhuanLoadingSize.xs => 1.8,
      JinhuanLoadingSize.sm => 2.2,
      JinhuanLoadingSize.md => 2.6,
      JinhuanLoadingSize.lg => 3.2,
    };
  }
}

class _JinhuanLoadingPainter extends CustomPainter {
  const _JinhuanLoadingPainter({
    required this.animationValue,
    required this.reducedMotion,
    required this.progress,
    required this.primary,
    required this.secondary,
    required this.track,
    required this.strokeWidth,
    required this.showInnerArc,
  });

  final double animationValue;
  final bool reducedMotion;
  final double? progress;
  final Color primary;
  final Color secondary;
  final Color track;
  final double strokeWidth;
  final bool showInnerArc;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.max(
      0.0,
      math.min(size.width, size.height) / 2 - strokeWidth / 2,
    );
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress case final value?) {
      final progressPaint = Paint()
        ..color = primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        bounds,
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        progressPaint,
      );
      return;
    }

    final pulse = reducedMotion
        ? 0.72 + 0.28 * (0.5 + 0.5 * math.sin(animationValue * math.pi * 2))
        : 1.0;
    final rotation = reducedMotion ? 0.0 : animationValue * math.pi * 2;
    final arcLength = reducedMotion
        ? math.pi * 0.9
        : math.pi * (0.75 + 0.45 * math.sin(animationValue * math.pi * 2));
    final outerPaint = Paint()
      ..shader = SweepGradient(
        colors: [
          primary.withValues(alpha: 0.08 * pulse),
          primary.withValues(alpha: pulse),
          secondary.withValues(alpha: 0.78 * pulse),
          primary.withValues(alpha: 0.08 * pulse),
        ],
        stops: const [0.0, 0.42, 0.76, 1.0],
        transform: GradientRotation(rotation - math.pi / 2),
      ).createShader(bounds)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      bounds,
      -math.pi / 2 + rotation,
      arcLength,
      false,
      outerPaint,
    );

    if (!showInnerArc) return;

    final innerRadius = math.max(1.0, radius - strokeWidth * 2.15);
    final innerBounds = Rect.fromCircle(center: center, radius: innerRadius);
    final innerPaint = Paint()
      ..color = secondary.withValues(alpha: 0.64 * pulse)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, strokeWidth * 0.48)
      ..strokeCap = StrokeCap.round;
    final innerRotation = reducedMotion ? 0.0 : -rotation * 1.18;
    canvas.drawArc(
      innerBounds,
      -math.pi / 2 + innerRotation + math.pi * 0.12,
      math.pi * 0.62,
      false,
      innerPaint,
    );

    final corePaint = Paint()
      ..color = secondary.withValues(alpha: 0.55 + 0.45 * pulse)
      ..style = PaintingStyle.fill;
    final coreRadius = math.max(0.8, strokeWidth * (0.34 + 0.12 * pulse));
    canvas.drawCircle(center, coreRadius, corePaint);
  }

  @override
  bool shouldRepaint(covariant _JinhuanLoadingPainter oldDelegate) {
    return animationValue != oldDelegate.animationValue ||
        reducedMotion != oldDelegate.reducedMotion ||
        progress != oldDelegate.progress ||
        primary != oldDelegate.primary ||
        secondary != oldDelegate.secondary ||
        track != oldDelegate.track ||
        strokeWidth != oldDelegate.strokeWidth ||
        showInnerArc != oldDelegate.showInnerArc;
  }
}

/// 顶栏和局部同步状态使用的紧凑胶囊。
class JinhuanLoadingPill extends StatelessWidget {
  const JinhuanLoadingPill({
    super.key,
    this.text = '同步中',
    this.backgroundColor,
    this.borderColor,
    this.textColor,
    this.iconColor,
    this.icon,
  });

  final String? text;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? textColor;
  final Color? iconColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.jinhuan;
    final foreground = textColor ?? palette.text2;
    final loadingColor = iconColor ?? palette.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor ?? palette.surface2.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor ?? palette.line, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon == null
              ? JinhuanLoading(
                  size: JinhuanLoadingSize.xs,
                  color: loadingColor,
                  secondaryColor: loadingColor,
                )
              : Icon(icon, size: 14, color: loadingColor),
          if (text case final label?) ...[
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
