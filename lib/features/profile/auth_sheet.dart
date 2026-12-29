import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/jinhuan_theme.dart';
import 'native_auth_form.dart';

/// 弹出纯原生认证弹窗（支持登录名密码、sid Cookie 导入与邮件验证/重置令牌确认）。
Future<void> showJinhuanAuthSheet(BuildContext context, {int initialTab = 0}) {
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      CupertinoPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            child: Center(child: JinhuanAuthSheet(initialTab: initialTab)),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (_) => JinhuanAuthSheet(initialTab: initialTab),
  );
}

class JinhuanAuthSheet extends StatelessWidget {
  const JinhuanAuthSheet({super.key, this.initialTab = 0});

  final int initialTab;

  JinhuanAuthMode get _initialMode => switch (initialTab) {
    1 => JinhuanAuthMode.cookie,
    2 => JinhuanAuthMode.token,
    _ => JinhuanAuthMode.login,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(28),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4.5,
                decoration: BoxDecoration(
                  color: p.text3.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
                child: Row(
                  children: [
                    Text(
                      '登录尽欢',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                    const Spacer(),
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(32, 32),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Icon(
                        CupertinoIcons.xmark_circle_fill,
                        size: 26,
                        color: p.text3.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                  child: JinhuanNativeAuthForm(
                    initialMode: _initialMode,
                    onAuthenticated: () {
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
