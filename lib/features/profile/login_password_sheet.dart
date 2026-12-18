import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';

/// 打开纯原生「登录名与密码设置」底部弹窗，调用 `GET / POST /api/me/login-password`。
Future<void> showLoginPasswordSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const LoginPasswordSheet(),
  );
}

class LoginPasswordSheet extends ConsumerStatefulWidget {
  const LoginPasswordSheet({super.key});

  @override
  ConsumerState<LoginPasswordSheet> createState() => _LoginPasswordSheetState();
}

class _LoginPasswordSheetState extends ConsumerState<LoginPasswordSheet> {
  final _loginCtrl = TextEditingController();
  final _currentCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _loading = true;
  bool _submitting = false;
  bool _available = true;
  bool _hasPassword = false;
  bool _reauthRequired = false;
  String? _currentLogin;
  String? _error;
  bool _obscureCurrent = true;
  bool _obscureNew = true;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _loginCtrl.dispose();
    _currentCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref
          .read(jinhuanApiClientProvider)
          .getLoginPasswordStatus();
      if (!mounted) return;
      final existingLogin = data['login']?.toString();
      final username = data['username']?.toString() ?? '';
      final defaultCandidate =
          (existingLogin != null && existingLogin.isNotEmpty)
          ? existingLogin
          : (RegExp(
                  r'^[A-Za-z0-9_][A-Za-z0-9_.-]{1,22}[A-Za-z0-9_]$',
                ).hasMatch(username) &&
                !RegExp(r'^\d+$').hasMatch(username))
          ? username
          : '';
      _loginCtrl.text = defaultCandidate;
      setState(() {
        _loading = false;
        _available = data['available'] != false;
        _hasPassword = data['has_password'] == true;
        _reauthRequired = data['reauth_required'] == true;
        _currentLogin = existingLogin;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is JinhuanApiException ? e.message : e.toString();
      });
    }
  }

  Future<void> _submit() async {
    final login = _loginCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;
    if (!RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.-]{1,22}[A-Za-z0-9_]$')
            .hasMatch(login) ||
        RegExp(r'^\d+$').hasMatch(login)) {
      setState(
        () => _error = '登录名需为 3–24 位字母、数字、下划线、点或短横线，且不能为纯数字',
      );
      return;
    }
    if (_hasPassword && _currentCtrl.text.isEmpty) {
      setState(() => _error = '修改已有密码前需先输入当前密码');
      return;
    }
    if (password.length < 8 || password.length > 128) {
      setState(() => _error = '新密码长度需在 8–128 位之间');
      return;
    }
    if (password != confirm) {
      setState(() => _error = '两次输入的新密码不一致');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(jinhuanApiClientProvider).setLoginPassword(
        login: login,
        password: password,
        confirm: confirm,
        current: _hasPassword ? _currentCtrl.text : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      JinhuanToast.show(context, '登录名与密码已保存（$login）');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e is JinhuanApiException ? e.message : e.toString();
      });
    }
  }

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
                      _currentLogin != null ? '修改登录名与密码' : '设置登录名与密码',
                      style: TextStyle(
                        fontSize: 19,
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
                  child: _loading
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 36),
                          child: Center(child: CupertinoActivityIndicator()),
                        )
                      : !_available
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            '站点暂未开放登录名密码功能，请稍后再试。',
                            style: TextStyle(fontSize: 14, color: p.text2),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _currentLogin != null
                                  ? '当前登录名：$_currentLogin。设置后可在纯原生客户端直接免人机验证登录。'
                                  : '设置独立的尽欢登录名与密码后，可在客户端直接登录，无需依赖第三方授权或人机验证。',
                              style: TextStyle(
                                fontSize: 13,
                                color: p.text2,
                                height: 1.45,
                              ),
                            ),
                            if (_reauthRequired) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: p.gold.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '安全提示：首次设置密码需要 5 分钟内刚通过第三方授权登录过。如提交返回需要重新验证，请先在网页端重新登录后再来设置。',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.gold,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            TextField(
                              controller: _loginCtrl,
                              autocorrect: false,
                              maxLength: 24,
                              decoration: const InputDecoration(
                                labelText: '尽欢登录名',
                                hintText: '3–24 位字母、数字、下划线（不区分大小写）',
                                counterText: '',
                              ),
                            ),
                            if (_hasPassword) ...[
                              const SizedBox(height: 10),
                              TextField(
                                controller: _currentCtrl,
                                obscureText: _obscureCurrent,
                                decoration: InputDecoration(
                                  labelText: '当前密码',
                                  hintText: '修改密码需先验证当前密码',
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscureCurrent
                                          ? CupertinoIcons.eye
                                          : CupertinoIcons.eye_slash,
                                      size: 18,
                                    ),
                                    onPressed: () => setState(
                                      () => _obscureCurrent = !_obscureCurrent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            TextField(
                              controller: _passwordCtrl,
                              obscureText: _obscureNew,
                              decoration: InputDecoration(
                                labelText: '新密码',
                                hintText: '8–128 位，请勿与登录名相同',
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureNew
                                        ? CupertinoIcons.eye
                                        : CupertinoIcons.eye_slash,
                                    size: 18,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscureNew = !_obscureNew,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _confirmCtrl,
                              obscureText: _obscureNew,
                              decoration: const InputDecoration(
                                labelText: '确认新密码',
                                hintText: '再输入一次新密码',
                              ),
                            ),
                            if (_error != null && _error!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                style: TextStyle(fontSize: 13, color: p.err),
                              ),
                            ],
                            const SizedBox(height: 18),
                            FilledButton(
                              onPressed: _submitting ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: p.primary,
                                foregroundColor: p.primaryInk,
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _submitting
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: p.primaryInk,
                                      ),
                                    )
                                  : const Text(
                                      '保存设置',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ],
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
