import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/jinhuan_theme.dart';

/// 尽欢统一的动效、弹窗和媒体加载规范。
abstract final class JinhuanMotion {
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration standard = Duration(milliseconds: 280);
  static const Duration sheet = Duration(milliseconds: 320);
  static const Cubic curve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve reverseCurve = Curves.easeInCubic;
}

Future<T?> showJinhuanSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useRootNavigator = true,
  bool useSafeArea = true,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? backgroundColor,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    barrierColor: const Color(0x6B0A1410),
    backgroundColor: backgroundColor ?? context.jinhuan.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: AnimationStyle(
      duration: reduceMotion ? Duration.zero : JinhuanMotion.sheet,
      reverseDuration: reduceMotion ? Duration.zero : JinhuanMotion.standard,
      curve: JinhuanMotion.curve,
      reverseCurve: JinhuanMotion.reverseCurve,
    ),
    builder: builder,
  );
}

Future<T?> showJinhuanDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  String barrierLabel = '关闭',
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    barrierColor: const Color(0x6B0A1410),
    transitionDuration: reduceMotion ? Duration.zero : JinhuanMotion.standard,
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      if (reduceMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: JinhuanMotion.curve,
        reverseCurve: JinhuanMotion.reverseCurve,
      );
      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: 5 * curved.value,
          sigmaY: 5 * curved.value,
        ),
        child: FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.018),
              end: Offset.zero,
            ).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
              child: child,
            ),
          ),
        ),
      );
    },
  );
}

/// 图片和视频占位使用的极简纯白三圆点加载指示器。
class JinhuanImageDotsLoading extends StatefulWidget {
  const JinhuanImageDotsLoading({
    super.key,
    this.dotSize = 6.0,
    this.gap = 5.0,
    this.showBackdrop = true,
    this.backdropColor,
  });

  final double dotSize;
  final double gap;
  final bool showBackdrop;
  final Color? backdropColor;

  @override
  State<JinhuanImageDotsLoading> createState() =>
      _JinhuanImageDotsLoadingState();
}

class _JinhuanImageDotsLoadingState extends State<JinhuanImageDotsLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == reduceMotion) return;
    _reduceMotion = reduceMotion;
    if (reduceMotion) {
      _controller.stop();
    } else {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < 3; index++) ...[
              if (index > 0) SizedBox(width: widget.gap),
              _buildDot(index),
            ],
          ],
        );
      },
    );
    if (!widget.showBackdrop) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: widget.backdropColor ?? Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: EdgeInsets.all(widget.dotSize + widget.gap),
        child: content,
      ),
    );
  }

  Widget _buildDot(int index) {
    final phase = (_controller.value - index * 0.16) % 1.0;
    final wave = _triangleWave(phase);
    final scale = _reduceMotion ? 1.0 : 0.82 + 0.24 * wave;
    final opacity = _reduceMotion ? 0.86 : (0.45 + 0.55 * wave).clamp(0.0, 1.0);
    return Opacity(
      opacity: opacity,
      child: Transform.scale(
        scale: scale,
        child: SizedBox.square(
          dimension: widget.dotSize,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }

  double _triangleWave(double value) {
    final normalized = value < 0 ? value + 1 : value;
    return normalized < 0.5 ? normalized * 2 : 2 - normalized * 2;
  }
}
