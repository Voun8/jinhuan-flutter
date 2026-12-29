import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../data/repositories/session_repository.dart';
import 'native_auth_form.dart';

/// 启动独立全屏纯原生登录页：复用 [JinhuanNativeAuthForm]，无任何 WebView。
class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  Future<void> _enterGuestMode(BuildContext context, WidgetRef ref) async {
    await ref.read(appPreferencesProvider.notifier).setGuestBrowsing(true);
    if (context.mounted) context.go(JinhuanRoutes.gallery);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;
    final busy = ref.watch(sessionProvider.select((s) => s.isBusy));

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      onPressed: busy ? null : () => _enterGuestMode(context, ref),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '先逛逛',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: p.text2,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            CupertinoIcons.chevron_right,
                            size: 14,
                            color: p.text3,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            p.primary,
                            p.primary.withValues(alpha: 0.72),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '欢',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '欢迎回到尽欢',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '登录账号同步图廊、群聊、红包与社区装扮',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: p.text2),
                  ),
                  const SizedBox(height: 24),
                  JinhuanNativeAuthForm(
                    onAuthenticated: () {
                      if (context.mounted) {
                        context.go(JinhuanRoutes.gallery);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
