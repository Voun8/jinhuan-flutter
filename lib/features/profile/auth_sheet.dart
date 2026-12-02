import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/session_repository.dart';

/// Opens the Jinhuan multi-mode authentication bottom sheet supporting:
/// 1. Linux.DO Connect OAuth2 guide
/// 2. Local Dev login (`/auth/dev`)
/// 3. Email & Password login (`/api/auth/login`)
/// 4. Manual `sid` Cookie paste (for self-hosted / Cloudflare instances)
Future<void> showJinhuanAuthSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const JinhuanAuthSheet(),
  );
}

class JinhuanAuthSheet extends ConsumerStatefulWidget {
  const JinhuanAuthSheet({super.key});

  @override
  ConsumerState<JinhuanAuthSheet> createState() => _JinhuanAuthSheetState();
}

class _JinhuanAuthSheetState extends ConsumerState<JinhuanAuthSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Dev login form
  final _devKeyCtrl = TextEditingController();
  final _devUserCtrl = TextEditingController(text: 'moyu_tester');
  int _devTrustLevel = 3;
  bool _devIsAdmin = false;

  // Email login form
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;

  // Cookie paste form
  final _cookieCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _devKeyCtrl.dispose();
    _devUserCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _cookieCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 16, 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      LucideIcons.keyRound,
                      size: 18,
                      color: p.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '尽欢账号认证',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          session.isDemoMode
                              ? '当前处于演示模式 · 也可预配置自建站点凭证'
                              : '目标站点：${session.mainServerUrl}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: p.text3,
                              ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 19),
                  ),
                ],
              ),
            ),

            // Status / Error banner if present
            if (session.errorMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: _FeedbackBanner(
                  message: session.errorMessage!,
                  isError: true,
                ),
              )
            else if (session.statusMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: _FeedbackBanner(
                  message: session.statusMessage!,
                  isError: false,
                ),
              ),

            // Tab bar
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              tabs: const [
                Tab(text: 'Linux.DO'),
                Tab(text: 'Dev 登录'),
                Tab(text: '邮箱密码'),
                Tab(text: '粘贴 Cookie'),
              ],
            ),

            // Tab body
            Flexible(
              child: SizedBox(
                height: 350,
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildLinuxDoTab(context, session),
                    _buildDevLoginTab(context, session),
                    _buildEmailLoginTab(context, session),
                    _buildCookieTab(context, session),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLinuxDoTab(BuildContext context, SessionState session) {
    final p = context.jinhuan;
    final oauthUrl = '${session.mainServerUrl}/auth/login?next=/';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.primarySoft.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.primary.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.shieldCheck, size: 17, color: p.primary),
                    const SizedBox(width: 7),
                    Text(
                      'Linux.DO Connect OAuth2 授权引导',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: p.primary,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '尽欢主站采用 Linux.DO 社区信任等级体系（TL1+ 可发图，TL3+ 解锁炫彩昵称）。\n'
                  '1. 在系统浏览器打开下方授权地址并完成 Linux.DO 登录。\n'
                  '2. 回调写入 HttpOnly `sid` Cookie 后，在浏览器复制 `sid` 值。\n'
                  '3. 切到「粘贴 Cookie」页填入即可与主站及鱼鱼谷实时同步。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        height: 1.6,
                        color: p.text2,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.surface2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.line),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.link, size: 15, color: p.text3),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    oauthUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: p.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: oauthUrl));
                    if (context.mounted) {
                      JinhuanToast.show(
                        context,
                        '已复制 OAuth 授权链接，请到浏览器打开',
                        type: JinhuanToastType.success,
                      );
                    }
                  },
                  icon: const Icon(LucideIcons.copy, size: 14),
                  label: const Text('复制'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: session.isBusy
                      ? null
                      : () => ref.read(sessionProvider.notifier).probeLiveServer(),
                  icon: const Icon(LucideIcons.radio, size: 15),
                  label: const Text('探测服务器配置'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _tabController.animateTo(3),
                  icon: const Icon(LucideIcons.cookie, size: 15),
                  label: const Text('去粘贴 sid'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDevLoginTab(BuildContext context, SessionState session) {
    final p = context.jinhuan;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            session.isDemoMode
                ? '演示模式下可直接切换测试昵称、信任等级与管理员标识；连接本地开发实例时将自动提交 POST /auth/dev。'
                : '适用于开启了 DEV_LOGIN_KEY (≥16位) 的本地/自建尽欢开发实例，登录成功后自动捕获 sid Cookie。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.text3),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _devKeyCtrl,
            decoration: const InputDecoration(
              labelText: 'DEV_LOGIN_KEY（开发口令）',
              hintText: '演示模式可留空；自建实例填入 ≥16 位口令',
              prefixIcon: Icon(LucideIcons.key, size: 17),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _devUserCtrl,
            decoration: const InputDecoration(
              labelText: '用户名 / 昵称',
              hintText: '例如：moyu_dev',
              prefixIcon: Icon(LucideIcons.user, size: 17),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '信任等级 (TL)',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (int lv = 0; lv <= 4; lv++) ...[
                        JinhuanTagChip(
                          label: 'Lv$lv',
                          selected: _devTrustLevel == lv,
                          compact: true,
                          onTap: () => setState(() => _devTrustLevel = lv),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('赋予站务管理员权限 (admin=1)'),
            value: _devIsAdmin,
            onChanged: (v) => setState(() => _devIsAdmin = v),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: session.isBusy ? null : _submitDevLogin,
            icon: session.isBusy
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.terminal, size: 16),
            label: Text(session.isDemoMode ? '应用测试身份' : '提交 /auth/dev 登录'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmailLoginTab(BuildContext context, SessionState session) {
    final p = context.jinhuan;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '通过 POST /api/auth/login 使用站内绑定的邮箱与密码登录（自动注入同源 Origin 请求头）。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.text3),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: '邮箱地址',
              hintText: 'you@example.com',
              prefixIcon: Icon(LucideIcons.mail, size: 17),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _passwordCtrl,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: '密码',
              hintText: '输入账号密码',
              prefixIcon: const Icon(LucideIcons.lock, size: 17),
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                  size: 17,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: session.isBusy ? null : _submitEmailLogin,
            icon: session.isBusy
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.logIn, size: 16),
            label: const Text('邮箱登录'),
          ),
        ],
      ),
    );
  }

  Widget _buildCookieTab(BuildContext context, SessionState session) {
    final p = context.jinhuan;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '适合自建站点或已完成浏览器 OAuth 登录的用户：粘贴 `sid=<64位十六进制>` 或纯 token 值，应用会自动附带至后续请求。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.text3),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _cookieCtrl,
            minLines: 2,
            maxLines: 3,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
            decoration: const InputDecoration(
              labelText: 'sid Session Cookie',
              hintText: 'sid=9f86d081884c7d659a2feaa0c55ad015...',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null && data!.text!.trim().isNotEmpty) {
                    _cookieCtrl.text = data.text!.trim();
                  }
                },
                icon: const Icon(LucideIcons.clipboardPaste, size: 15),
                label: const Text('粘贴'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: session.isBusy ? null : _submitCookie,
                  icon: const Icon(LucideIcons.check, size: 16),
                  label: const Text('保存并验证会话'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _submitDevLogin() async {
    final ok = await ref.read(sessionProvider.notifier).loginDev(
          key: _devKeyCtrl.text.trim(),
          username: _devUserCtrl.text.trim(),
          trustLevel: _devTrustLevel,
          isAdmin: _devIsAdmin,
        );
    if (ok && mounted) {
      Navigator.of(context).pop();
      JinhuanToast.show(
        context,
        '身份认证已生效',
        type: JinhuanToastType.success,
      );
    }
  }

  Future<void> _submitEmailLogin() async {
    final email = _emailCtrl.text.trim();
    final pwd = _passwordCtrl.text;
    if (email.isEmpty || pwd.isEmpty) {
      JinhuanToast.show(
        context,
        '请填写完整邮箱和密码',
        type: JinhuanToastType.warning,
      );
      return;
    }
    final ok = await ref.read(sessionProvider.notifier).loginEmail(
          email: email,
          password: pwd,
        );
    if (ok && mounted) {
      Navigator.of(context).pop();
      JinhuanToast.show(
        context,
        '欢迎回到尽欢！',
        type: JinhuanToastType.success,
      );
    }
  }

  Future<void> _submitCookie() async {
    final raw = _cookieCtrl.text.trim();
    if (raw.isEmpty) {
      JinhuanToast.show(
        context,
        '请先粘贴 sid Cookie 内容',
        type: JinhuanToastType.warning,
      );
      return;
    }
    await ref.read(sessionProvider.notifier).loginWithSessionCookie(raw);
    if (mounted) {
      Navigator.of(context).pop();
      JinhuanToast.show(
        context,
        'Session Cookie 已保存',
        type: JinhuanToastType.success,
      );
    }
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.message,
    required this.isError,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final bg = isError ? p.errSoft : p.okSoft;
    final fg = isError ? p.err : p.ok;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusSm),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? LucideIcons.circleAlert : LucideIcons.circleCheck,
            size: 15,
            color: fg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
