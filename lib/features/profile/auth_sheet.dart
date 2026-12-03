import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/session_repository.dart';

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

enum _AccountSubMode { login, register, reset }

class JinhuanAuthSheet extends ConsumerStatefulWidget {
  const JinhuanAuthSheet({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<JinhuanAuthSheet> createState() => _JinhuanAuthSheetState();
}

class _JinhuanAuthSheetState extends ConsumerState<JinhuanAuthSheet> {
  late int _activeTab;
  _AccountSubMode _subMode = _AccountSubMode.login;

  final _accountCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscureLoginPwd = true;
  String? _inlineError;

  final _regEmailCtrl = TextEditingController();
  final _regHandleCtrl = TextEditingController();
  final _regNickCtrl = TextEditingController();
  final _regPwdCtrl = TextEditingController();
  final _regInviteCtrl = TextEditingController();
  bool _obscureRegPwd = true;

  final _resetEmailCtrl = TextEditingController();
  final _cookieCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 2);
  }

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
    _cookieCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    final account = _accountCtrl.text.trim();
    final pwd = _passwordCtrl.text;
    if (account.isEmpty || pwd.isEmpty) {
      setState(() => _inlineError = '请输入登录名或邮箱以及密码');
      return;
    }
    setState(() => _inlineError = null);
    final ok = await ref
        .read(sessionProvider.notifier)
        .loginWithAccountPassword(account: account, password: pwd);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      JinhuanToast.show(context, '登录成功');
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage);
    }
  }

  Future<void> _submitRegister() async {
    setState(() => _inlineError = null);
    final ok = await ref.read(sessionProvider.notifier).registerAccount(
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
      setState(() => _subMode = _AccountSubMode.login);
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage);
    }
  }

  Future<void> _submitReset() async {
    setState(() => _inlineError = null);
    final ok = await ref
        .read(sessionProvider.notifier)
        .requestPasswordReset(email: _resetEmailCtrl.text);
    if (!mounted) return;
    if (ok) {
      JinhuanToast.show(context, '重置邮件已发送');
      setState(() => _subMode = _AccountSubMode.login);
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage);
    }
  }

  Future<void> _submitCookie() async {
    setState(() => _inlineError = null);
    final ok = await ref
        .read(sessionProvider.notifier)
        .loginWithCookie(_cookieCtrl.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      JinhuanToast.show(context, '已通过 Cookie 登录');
    } else {
      setState(() => _inlineError = ref.read(sessionProvider).errorMessage ?? 'Cookie 无效或已过期');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: double.infinity,
                  child: CupertinoSlidingSegmentedControl<int>(
                    groupValue: _activeTab,
                    backgroundColor: p.surface2,
                    thumbColor: p.surface,
                    onValueChanged: (value) {
                      if (value == null) return;
                      FocusScope.of(context).unfocus();
                      setState(() {
                        _activeTab = value;
                        _inlineError = null;
                      });
                    },
                    children: {
                      for (final (index, label) in [
                        '账号密码',
                        'OAuth',
                        'Cookie',
                      ].indexed)
                        index: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(label, style: TextStyle(color: p.text)),
                        ),
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                  child: switch (_activeTab) {
                    0 => _buildAccountTab(context, session),
                    1 => _buildOAuthTab(context),
                    _ => _buildCookieTab(context, session),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAccountTab(BuildContext context, SessionState session) {
    final p = context.jinhuan;
    final err = _inlineError;

    if (_subMode == _AccountSubMode.register) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _regEmailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(hintText: '注册邮箱'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _regHandleCtrl,
            decoration: const InputDecoration(hintText: '用户名（3–20 位）'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _regNickCtrl,
            decoration: const InputDecoration(hintText: '昵称（可选）'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _regPwdCtrl,
            obscureText: _obscureRegPwd,
            decoration: InputDecoration(
              hintText: '密码（至少 8 位）',
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureRegPwd ? CupertinoIcons.eye : CupertinoIcons.eye_slash,
                  size: 18,
                ),
                onPressed: () =>
                    setState(() => _obscureRegPwd = !_obscureRegPwd),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _regInviteCtrl,
            decoration: const InputDecoration(hintText: '邀请码（可选）'),
          ),
          if (err != null) ...[
            const SizedBox(height: 10),
            Text(err, style: TextStyle(fontSize: 13, color: p.err)),
          ],
          const SizedBox(height: 16),
          CupertinoButton.filled(
            borderRadius: BorderRadius.circular(14),
            onPressed: session.isBusy ? null : _submitRegister,
            child: session.isBusy
                ? const CupertinoActivityIndicator(color: Colors.white)
                : const Text('发送验证邮件'),
          ),
          const SizedBox(height: 8),
          Center(
            child: CupertinoButton(
              onPressed: () => setState(() => _subMode = _AccountSubMode.login),
              child: const Text('返回账号密码登录'),
            ),
          ),
        ],
      );
    }

    if (_subMode == _AccountSubMode.reset) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _resetEmailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(hintText: '输入注册邮箱'),
          ),
          if (err != null) ...[
            const SizedBox(height: 10),
            Text(err, style: TextStyle(fontSize: 13, color: p.err)),
          ],
          const SizedBox(height: 16),
          CupertinoButton.filled(
            borderRadius: BorderRadius.circular(14),
            onPressed: session.isBusy ? null : _submitReset,
            child: session.isBusy
                ? const CupertinoActivityIndicator(color: Colors.white)
                : const Text('发送重置邮件'),
          ),
          const SizedBox(height: 8),
          Center(
            child: CupertinoButton(
              onPressed: () => setState(() => _subMode = _AccountSubMode.login),
              child: const Text('返回登录'),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '使用 52dmeme.com 登录名 + 密码可免人机验证直接登录',
          style: TextStyle(fontSize: 13, color: p.text2),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _accountCtrl,
          autofillHints: const [AutofillHints.username],
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            hintText: '登录名（推荐）或邮箱',
            prefixIcon: Icon(CupertinoIcons.person, size: 18),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _passwordCtrl,
          autofillHints: const [AutofillHints.password],
          obscureText: _obscureLoginPwd,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitLogin(),
          decoration: InputDecoration(
            hintText: '密码（8–128 位）',
            prefixIcon: const Icon(CupertinoIcons.lock, size: 18),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureLoginPwd ? CupertinoIcons.eye : CupertinoIcons.eye_slash,
                size: 18,
              ),
              onPressed: () =>
                  setState(() => _obscureLoginPwd = !_obscureLoginPwd),
            ),
          ),
        ),
        if (err != null) ...[
          const SizedBox(height: 10),
          Text(err, style: TextStyle(fontSize: 13, color: p.err)),
        ],
        const SizedBox(height: 16),
        CupertinoButton.filled(
          borderRadius: BorderRadius.circular(14),
          padding: const EdgeInsets.symmetric(vertical: 13),
          onPressed: session.isBusy ? null : _submitLogin,
          child: session.isBusy
              ? const CupertinoActivityIndicator(color: Colors.white)
              : const Text(
                  '登录',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              onPressed: () =>
                  setState(() => _subMode = _AccountSubMode.register),
              child: const Text('注册新账号', style: TextStyle(fontSize: 13.5)),
            ),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              onPressed: () => setState(() => _subMode = _AccountSubMode.reset),
              child: const Text('忘记密码', style: TextStyle(fontSize: 13.5)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOAuthTab(BuildContext context) {
    final p = context.jinhuan;
    final api = ref.read(jinhuanApiClientProvider);
    final providers = [
      ('Linux.DO Connect', api.buildLinuxDoOAuthUrl().toString()),
      ('Google 登录', api.buildGoogleOAuthUrl().toString()),
      ('GitHub 登录', api.buildGitHubOAuthUrl().toString()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '复制第三方授权链接在 Safari 登录后，在「账号密码」设置登录名或粘贴 sid Cookie 即可同步会话。',
          style: TextStyle(fontSize: 13.5, color: p.text2, height: 1.45),
        ),
        const SizedBox(height: 14),
        for (final (label, url) in providers) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: p.surface2,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: url));
                    JinhuanToast.show(context, '已复制 $label 链接');
                  },
                  child: const Text('复制链接', style: TextStyle(fontSize: 13.5)),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCookieTab(BuildContext context, SessionState session) {
    final p = context.jinhuan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '粘贴来自 52dmeme.com 浏览器的 sid Cookie 值以直接同步登录态。',
          style: TextStyle(fontSize: 13.5, color: p.text2),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cookieCtrl,
          maxLines: 2,
          decoration: const InputDecoration(hintText: 'sid=... 或 64 位会话串'),
        ),
        if (_inlineError != null) ...[
          const SizedBox(height: 10),
          Text(_inlineError!, style: TextStyle(fontSize: 13, color: p.err)),
        ],
        const SizedBox(height: 16),
        CupertinoButton.filled(
          borderRadius: BorderRadius.circular(14),
          onPressed: session.isBusy ? null : _submitCookie,
          child: session.isBusy
              ? const CupertinoActivityIndicator(color: Colors.white)
              : const Text('验证并登录'),
        ),
      ],
    );
  }
}
