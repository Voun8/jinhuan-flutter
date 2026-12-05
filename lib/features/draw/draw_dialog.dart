import 'dart:ui';

import 'package:flutter/material.dart';

bool drawReduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;

Future<T?> showDrawDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String label = '抽一下',
  Color? backgroundColor,
  bool fullScreen = false,
}) {
  final reduceMotion = drawReduceMotion(context);
  final defaultDialogBg = Theme.of(context).dialogTheme.backgroundColor;
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: !fullScreen,
    barrierLabel: '关闭$label',
    barrierColor: Colors.black.withValues(alpha: fullScreen ? .88 : .58),
    transitionDuration: Duration(milliseconds: reduceMotion ? 0 : 260),
    pageBuilder: (context, _, _) => fullScreen
        ? Material(
            key: const ValueKey('draw-dialog'),
            color: backgroundColor ?? const Color(0xff0b0918),
            child: SizedBox.expand(child: builder(context)),
          )
        : BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: SafeArea(
              child: Dialog(
                key: const ValueKey('draw-dialog'),
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 20,
                ),
                backgroundColor: backgroundColor ?? defaultDialogBg,
                surfaceTintColor: Colors.transparent,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 630,
                    maxHeight: 820,
                  ),
                  child: builder(context),
                ),
              ),
            ),
          ),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation,
      child: fullScreen
          ? child
          : ScaleTransition(
              scale: Tween(begin: .94, end: 1.0).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
              child: child,
            ),
    ),
  );
}
