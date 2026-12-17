import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/router/app_router.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/session_repository.dart';
import 'auth_sheet.dart';

enum _LoginMode { login, register, reset }

/// Full-screen startup login page: defaults to Jinhuan account/password login,
/// with third-party OAuth buttons below and a top-right "先逛逛" guest skip.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  _LoginMode _mode = _LoginMode.login;
  final _accountCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _regEmailCtrl = TextEditingController();
  final _regHandleCtrl = TextEditingController();
  final _regNickCtrl = TextEditingController();
  final _regPwdCtrl = TextEditingController();
  final _regInviteCtrl = TextEditingController();
  final _resetEmailCtrl = TextEditingController();

  bool _obscurePwd = true;
  String? _inlineError;

  @override
  void dispose() {
    _accountCtrl.dispose();
    _passwordCtrl.dispose();
    _regEmailCtrl.dispose();
    _regHandleCtrl.dispose();
    _regNickCtrl.dispose();
    _regPwdCtrl.dispose();
    _regInviteCtrl.dispose();
    _resetEmailCtrl.dispose();
    super.dispose();
  }

  Future<void> _enterGuestMode() async {
    await ref.read(appPreferencesProvider.notifier).setGuestBrowsing(true);
    if (mounted) context.go(JinhuanRoutes.gallery);
  }

  Future<void> _submitLogin() async {
    final account = _accountCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (account.isEmpty || password.isEmpty) {
      setState(() => _inlineError = '请输入登录名或邮箱以及密码');
      return;
    }
    setState(() => _inlineError = null);
    final ok = await ref
        .read(sessionProvider.notifier)
        .loginWithAccountPassword(account: account, password: password);
    if (!mounted) return;
    if (ok) {
      JinhuanToast.show(context, '登录成功');
      context.go(JinhuanRoutes.gallery);
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage);
    }
  }

  Future<void> _submitRegister() async {
    setState(() => _inlineError = null);
    final ok = await ref
        .read(sessionProvider.notifier)
        .registerAccount(
          email: _regEmailCtrl.text,
          handle: _regHandleCtrl.text,
          nick: _regNickCtrl.text,
          password: _regPwdCtrl.text,
          invite: _regInviteCtrl.text.trim().isEmpty
              ? null
              : _regInviteCtrl.text.trim(),
        );
    if (!mounted) return;
    if (ok) {
      JinhuanToast.show(context, '验证邮件已发送，请前往邮箱查收');
      setState(() => _mode = _LoginMode.login);
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage);
    }
  }

  Future<void> _submitReset() async {
    final email = _resetEmailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() => _inlineError = '请输入注册邮箱');
      return;
    }
    setState(() => _inlineError = null);
    final ok = await ref
        .read(sessionProvider.notifier)
        .requestPasswordReset(email: email);
    if (!mounted) return;
    if (ok) {
      JinhuanToast.show(context, '重置邮件已发送，请查收邮箱');
      setState(() => _mode = _LoginMode.login);
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage);
    }
  }

  Future<void> _launchOAuth(Uri url, String label) async {
    setState(() => _inlineError = null);
    final launched = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!mounted) return;
    if (!launched) {
      setState(() => _inlineError = '无法打开 $label 授权页，可点击下方 Cookie 导入');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
    final api = ref.read(jinhuanApiClientProvider);
    final busy = session.isBusy;
    final authConfig = session.authConfig;

    final oauthButtons = <({String label, String badge, Uri url})>[
      if (authConfig.google)
        (label: 'Google', badge: 'G', url: api.buildGoogleOAuthUrl()),
      if (authConfig.github)
        (label: 'GitHub', badge: 'GH', url: api.buildGitHubOAuthUrl()),
      if (authConfig.linuxdo)
        (label: 'Linux.DO', badge: 'LD', url: api.buildLinuxDoOAuthUrl()),
    ];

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
                      onPressed: busy ? null : _enterGuestMode,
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
                  if (_inlineError != null && _inlineError!.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: p.danger.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _inlineError!,
                        style: TextStyle(fontSize: 13, color: p.danger),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_mode == _LoginMode.login) ...[
                    _buildInput(
                      p,
                      controller: _accountCtrl,
                      label: '尽欢登录名 / 邮箱',
                      hint: '输入登录名或邮箱',
                      icon: CupertinoIcons.person,
                    ),
                    const SizedBox(height: 12),
                    _buildInput(
                      p,
                      controller: _passwordCtrl,
                      label: '密码',
                      hint: '输入密码',
                      icon: CupertinoIcons.lock,
                      obscure: _obscurePwd,
                      suffix: IconButton(
                        onPressed: () =>
                            setState(() => _obscurePwd = !_obscurePwd),
                        icon: Icon(
                          _obscurePwd
                              ? CupertinoIcons.eye
                              : CupertinoIcons.eye_slash,
                          size: 18,
                          color: p.text3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  _inlineError = null;
                                  _mode = _LoginMode.register;
                                }),
                          child: Text(
                            '注册新账号',
                            style: TextStyle(fontSize: 13, color: p.primary),
                          ),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  _inlineError = null;
                                  _mode = _LoginMode.reset;
                                }),
                          child: Text(
                            '忘记密码？',
                            style: TextStyle(fontSize: 13, color: p.text2),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: busy ? null : _submitLogin,
                      style: FilledButton.styleFrom(
                        backgroundColor: p.primary,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              '立即登录',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ] else if (_mode == _LoginMode.register) ...[
                    _buildInput(
                      p,
                      controller: _regEmailCtrl,
                      label: '邮箱',
                      hint: 'name@example.com',
                      icon: CupertinoIcons.mail,
                    ),
                    const SizedBox(height: 10),
                    _buildInput(
                      p,
                      controller: _regHandleCtrl,
                      label: '登录名',
                      hint: '字母/数字/下划线',
                      icon: CupertinoIcons.at,
                    ),
                    const SizedBox(height: 10),
                    _buildInput(
                      p,
                      controller: _regNickCtrl,
                      label: '昵称',
                      hint: '社区展示名称',
                      icon: CupertinoIcons.person,
                    ),
                    const SizedBox(height: 10),
                    _buildInput(
                      p,
                      controller: _regPwdCtrl,
                      label: '密码',
                      hint: '至少 8 位',
                      icon: CupertinoIcons.lock,
                      obscure: _obscurePwd,
                    ),
                    const SizedBox(height: 10),
                    _buildInput(
                      p,
                      controller: _regInviteCtrl,
                      label: '邀请码（可选）',
                      hint: '如站点开启邀请注册请填写',
                      icon: CupertinoIcons.ticket,
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: busy ? null : _submitRegister,
                      style: FilledButton.styleFrom(
                        backgroundColor: p.primary,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('注册账号'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _mode = _LoginMode.login),
                      child: Text('返回账号登录', style: TextStyle(color: p.text2)),
                    ),
                  ] else ...[
                    _buildInput(
                      p,
                      controller: _resetEmailCtrl,
                      label: '注册邮箱',
                      hint: '输入账号绑定的邮箱',
                      icon: CupertinoIcons.mail,
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: busy ? null : _submitReset,
                      style: FilledButton.styleFrom(
                        backgroundColor: p.primary,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('发送重置邮件'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _mode = _LoginMode.login),
                      child: Text('返回账号登录', style: TextStyle(color: p.text2)),
                    ),
                  ],
                  if (oauthButtons.isNotEmpty) ...[
                    const SizedBox(height: 26),
                    Row(
                      children: [
                        Expanded(child: Divider(color: p.line, height: 1)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            '其他方式授权登录',
                            style: TextStyle(fontSize: 12, color: p.text3),
                          ),
                        ),
                        Expanded(child: Divider(color: p.line, height: 1)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        for (var i = 0; i < oauthButtons.length; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: _OAuthButton(
                              label: oauthButtons[i].label,
                              badge: oauthButtons[i].badge,
                              onTap: busy
                                  ? null
                                  : () => _launchOAuth(
                                      oauthButtons[i].url,
                                      oauthButtons[i].label,
                                    ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  Center(
                    child: TextButton(
                      onPressed: busy
                          ? null
                          : () => showJinhuanAuthSheet(context, initialTab: 2),
                      child: Text(
                        '使用 Cookie 导入会话',
                        style: TextStyle(fontSize: 12.5, color: p.text3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInput(
    JinhuanPalette p, {
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscure = false,
    Widget? suffix,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: p.text2,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: obscure,
          style: TextStyle(fontSize: 14.5, color: p.text),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: p.text3, fontSize: 14),
            prefixIcon: Icon(icon, size: 18, color: p.text3),
            suffixIcon: suffix,
            filled: true,
            fillColor: p.surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: p.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: p.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: p.primary, width: 1.4),
            ),
          ),
        ),
      ],
    );
  }
}

class _OAuthButton extends StatelessWidget {
  const _OAuthButton({
    required this.label,
    required this.badge,
    required this.onTap,
  });

  final String label;
  final String badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.line),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: p.surface2,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: p.text2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
