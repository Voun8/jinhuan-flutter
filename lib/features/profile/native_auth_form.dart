import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/session_repository.dart';

/// 纯原生认证面板模式：
/// - [login]：尽欢登录名 + 密码主入口（免人机验证，直连 `POST /api/auth/password-login`）
/// - [cookie]：导入 `sid` Cookie 同步会话
/// - [token]：邮件注册激活 / 密码重置 64 位令牌确认（免 Turnstile）
enum JinhuanAuthMode { login, cookie, token }

/// 共享纯原生认证表单（供 `LoginScreen` 与 `JinhuanAuthSheet` 共同复用，杜绝重复代码）。
class JinhuanNativeAuthForm extends ConsumerStatefulWidget {
  const JinhuanNativeAuthForm({
    super.key,
    this.initialMode = JinhuanAuthMode.login,
    required this.onAuthenticated,
    this.showModeTabs = true,
  });

  final JinhuanAuthMode initialMode;
  final VoidCallback onAuthenticated;
  final bool showModeTabs;

  @override
  ConsumerState<JinhuanNativeAuthForm> createState() =>
      _JinhuanNativeAuthFormState();
}

class _JinhuanNativeAuthFormState extends ConsumerState<JinhuanNativeAuthForm> {
  late JinhuanAuthMode _mode;
  bool _tokenIsReset = true;
  bool _obscurePwd = true;
  bool _obscureNewPwd = true;
  String? _inlineError;
  String? _inlineHint;

  final _accountCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _cookieCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  final _tokenInviteCtrl = TextEditingController();
  final _tokenNewPwdCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  @override
  void dispose() {
    _accountCtrl.dispose();
    _passwordCtrl.dispose();
    _cookieCtrl.dispose();
    _tokenCtrl.dispose();
    _tokenInviteCtrl.dispose();
    _tokenNewPwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitPasswordLogin() async {
    final account = _accountCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (account.isEmpty || password.isEmpty) {
      setState(() {
        _inlineError = '请输入尽欢登录名与密码';
        _inlineHint = null;
      });
      return;
    }
    if (account.contains('@')) {
      setState(() {
        _inlineError =
            '检测到邮箱地址：服务端对邮箱密码登录强制要求 Cloudflare 人机验证，纯原生客户端暂无法直接提交邮箱登录。';
        _inlineHint =
            '请改用「尽欢登录名」登录（可在已登录网页端或客户端「我的 → 登录名与密码设置」中设置），或切换到「导入 Cookie」同步会话。';
      });
      return;
    }
    setState(() {
      _inlineError = null;
      _inlineHint = null;
    });
    final ok = await ref
        .read(sessionProvider.notifier)
        .loginWithAccountPassword(account: account, password: password);
    if (!mounted) return;
    if (ok) {
      JinhuanToast.show(context, '登录成功');
      widget.onAuthenticated();
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage);
    }
  }

  Future<void> _submitCookieLogin() async {
    setState(() {
      _inlineError = null;
      _inlineHint = null;
    });
    final ok = await ref
        .read(sessionProvider.notifier)
        .loginWithCookie(_cookieCtrl.text);
    if (!mounted) return;
    if (ok) {
      JinhuanToast.show(context, '已通过 Cookie 同步登录');
      widget.onAuthenticated();
    } else {
      setState(
        () => _inlineError =
            ref.read(sessionProvider).errorMessage ?? 'Cookie 无效或已过期',
      );
    }
  }

  /// 从邮件链接或纯文本中提取 64 位十六进制令牌。
  String _extractHexToken(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    final fromQuery = uri?.queryParameters['t'] ?? uri?.queryParameters['token'];
    if (fromQuery != null && RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(fromQuery)) {
      return fromQuery.toLowerCase();
    }
    final match = RegExp(r'[a-fA-F0-9]{64}').firstMatch(trimmed);
    return match?.group(0)?.toLowerCase() ?? trimmed.toLowerCase();
  }

  Future<void> _submitTokenAction() async {
    final token = _extractHexToken(_tokenCtrl.text);
    setState(() {
      _inlineError = null;
      _inlineHint = null;
    });
    final notifier = ref.read(sessionProvider.notifier);
    final bool ok;
    if (_tokenIsReset) {
      ok = await notifier.confirmPasswordReset(
        token: token,
        password: _tokenNewPwdCtrl.text,
      );
    } else {
      ok = await notifier.verifyEmailSignupToken(
        token: token,
        invite: _tokenInviteCtrl.text.trim().isEmpty
            ? null
            : _tokenInviteCtrl.text.trim(),
      );
    }
    if (!mounted) return;
    if (ok) {
      final session = ref.read(sessionProvider);
      if (session.isLoggedIn) {
        JinhuanToast.show(context, session.statusMessage ?? '验证成功');
        widget.onAuthenticated();
      } else {
        JinhuanToast.show(context, session.statusMessage ?? '已完成，请使用登录名登录');
        setState(() => _mode = JinhuanAuthMode.login);
      }
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage);
    }
  }

  Future<void> _openWebAccountPasswordPage() async {
    final api = ref.read(jinhuanApiClientProvider);
    final url = Uri.parse('${api.serverOrigin}/account-password.html');
    final launched = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!mounted || launched) return;
    await Clipboard.setData(ClipboardData(text: url.toString()));
    if (!mounted) return;
    JinhuanToast.show(context, '已复制网页端设置链接');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
    final busy = session.isBusy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showModeTabs) ...[
          SizedBox(
            width: double.infinity,
            child: CupertinoSlidingSegmentedControl<JinhuanAuthMode>(
              groupValue: _mode,
              backgroundColor: p.surface2,
              thumbColor: p.surface,
              onValueChanged: (value) {
                if (value == null) return;
                FocusScope.of(context).unfocus();
                setState(() {
                  _mode = value;
                  _inlineError = null;
                  _inlineHint = null;
                });
              },
              children: {
                JinhuanAuthMode.login: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('登录名密码', style: TextStyle(color: p.text)),
                ),
                JinhuanAuthMode.cookie: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('导入 Cookie', style: TextStyle(color: p.text)),
                ),
                JinhuanAuthMode.token: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('邮件令牌', style: TextStyle(color: p.text)),
                ),
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (_inlineError != null && _inlineError!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.err.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _inlineError!,
                  style: TextStyle(fontSize: 13, color: p.err, height: 1.4),
                ),
                if (_inlineHint != null && _inlineHint!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    _inlineHint!,
                    style: TextStyle(fontSize: 12.5, color: p.text2, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        switch (_mode) {
          JinhuanAuthMode.login => _buildPasswordLoginTab(p, busy),
          JinhuanAuthMode.cookie => _buildCookieTab(p, busy),
          JinhuanAuthMode.token => _buildTokenTab(p, busy),
        },
      ],
    );
  }

  Widget _buildPasswordLoginTab(JinhuanPalette p, bool busy) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '使用 52dmeme.com「尽欢登录名 + 密码」免人机验证直连登录。',
          style: TextStyle(fontSize: 13, color: p.text2, height: 1.4),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _accountCtrl,
          autofillHints: const [AutofillHints.username],
          textInputAction: TextInputAction.next,
          autocorrect: false,
          decoration: _inputDecoration(
            p,
            hint: '尽欢登录名（3–24 位，非邮箱）',
            prefixIcon: CupertinoIcons.person,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _passwordCtrl,
          autofillHints: const [AutofillHints.password],
          obscureText: _obscurePwd,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => busy ? null : _submitPasswordLogin(),
          decoration: _inputDecoration(
            p,
            hint: '密码（8–128 位）',
            prefixIcon: CupertinoIcons.lock,
            suffix: IconButton(
              icon: Icon(
                _obscurePwd ? CupertinoIcons.eye : CupertinoIcons.eye_slash,
                size: 18,
                color: p.text3,
              ),
              onPressed: () => setState(() => _obscurePwd = !_obscurePwd),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _submitPasswordLogin,
          style: FilledButton.styleFrom(
            backgroundColor: p.primary,
            foregroundColor: p.primaryInk,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: p.primaryInk,
                  ),
                )
              : const Text(
                  '立即登录',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.surface2.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '还没设置尽欢登录名？',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '若此前使用 Linux.DO / Google / GitHub 或邮箱登录，可先在网页端登录后前往「账号密码」设置独立登录名，或直接复制 sid Cookie 导入。',
                style: TextStyle(fontSize: 12, color: p.text2, height: 1.45),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    onPressed: busy ? null : _openWebAccountPasswordPage,
                    child: Text(
                      '打开网页端设置登录名',
                      style: TextStyle(fontSize: 12.5, color: p.primary),
                    ),
                  ),
                  Text('·', style: TextStyle(color: p.text3)),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    onPressed: busy
                        ? null
                        : () => setState(() {
                              _mode = JinhuanAuthMode.cookie;
                              _inlineError = null;
                              _inlineHint = null;
                            }),
                    child: Text(
                      '改用 Cookie 导入',
                      style: TextStyle(fontSize: 12.5, color: p.primary),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCookieTab(JinhuanPalette p, bool busy) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '粘贴 52dmeme.com 浏览器会话中的 sid Cookie（支持直接粘贴 64 位值或完整 sid=... 字符串），验证通过后立即登录。',
          style: TextStyle(fontSize: 13, color: p.text2, height: 1.45),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cookieCtrl,
          maxLines: 3,
          minLines: 2,
          autocorrect: false,
          decoration: _inputDecoration(
            p,
            hint: '粘贴 sid=... 或 64 位会话串',
            prefixIcon: CupertinoIcons.doc_on_clipboard,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            minimumSize: Size.zero,
            onPressed: busy
                ? null
                : () async {
                    final clip = await Clipboard.getData(Clipboard.kTextPlain);
                    final text = clip?.text?.trim();
                    if (text != null && text.isNotEmpty) {
                      _cookieCtrl.text = text;
                    }
                  },
            child: Text(
              '从剪贴板粘贴',
              style: TextStyle(fontSize: 13, color: p.primary),
            ),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: busy ? null : _submitCookieLogin,
          style: FilledButton.styleFrom(
            backgroundColor: p.primary,
            foregroundColor: p.primaryInk,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: p.primaryInk,
                  ),
                )
              : const Text(
                  '验证并同步登录',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                ),
        ),
      ],
    );
  }

  Widget _buildTokenTab(JinhuanPalette p, bool busy) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '若已在网页端触发注册验证或找回密码邮件，可直接粘贴邮件链接或 64 位令牌在 App 内完成确认（无需人机验证）。',
          style: TextStyle(fontSize: 13, color: p.text2, height: 1.45),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                label: const Text('重置密码确认'),
                selected: _tokenIsReset,
                onSelected: busy
                    ? null
                    : (_) => setState(() {
                          _tokenIsReset = true;
                          _inlineError = null;
                        }),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                label: const Text('注册邮箱验证'),
                selected: !_tokenIsReset,
                onSelected: busy
                    ? null
                    : (_) => setState(() {
                          _tokenIsReset = false;
                          _inlineError = null;
                        }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _tokenCtrl,
          maxLines: 2,
          minLines: 1,
          autocorrect: false,
          decoration: _inputDecoration(
            p,
            hint: '粘贴邮件链接或 64 位十六进制令牌',
            prefixIcon: CupertinoIcons.mail,
          ),
        ),
        const SizedBox(height: 10),
        if (_tokenIsReset)
          TextField(
            controller: _tokenNewPwdCtrl,
            obscureText: _obscureNewPwd,
            decoration: _inputDecoration(
              p,
              hint: '设置新密码（8–128 位）',
              prefixIcon: CupertinoIcons.lock,
              suffix: IconButton(
                icon: Icon(
                  _obscureNewPwd
                      ? CupertinoIcons.eye
                      : CupertinoIcons.eye_slash,
                  size: 18,
                  color: p.text3,
                ),
                onPressed: () =>
                    setState(() => _obscureNewPwd = !_obscureNewPwd),
              ),
            ),
          )
        else
          TextField(
            controller: _tokenInviteCtrl,
            autocorrect: false,
            decoration: _inputDecoration(
              p,
              hint: '邀请码（如站点开启邀请注册请填写，可选）',
              prefixIcon: CupertinoIcons.ticket,
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _submitTokenAction,
          style: FilledButton.styleFrom(
            backgroundColor: p.primary,
            foregroundColor: p.primaryInk,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: p.primaryInk,
                  ),
                )
              : Text(
                  _tokenIsReset ? '确认重置密码并登录' : '验证邮箱并登录',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(
    JinhuanPalette p, {
    required String hint,
    required IconData prefixIcon,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: p.text3, fontSize: 14),
      prefixIcon: Icon(prefixIcon, size: 18, color: p.text3),
      suffixIcon: suffix,
      filled: true,
      fillColor: p.surface2.withValues(alpha: 0.55),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
    );
  }
}
