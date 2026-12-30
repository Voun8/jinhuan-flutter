import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/models/user_model.dart';
import 'chat_group_image.dart';

String groupSettingsError(Object error) =>
    error is JinhuanApiException ? error.message : '操作失败，请重试';

Future<List<String>?> chooseGroupInvitees(BuildContext context) =>
    showDialog<List<String>>(
      context: context,
      builder: (_) => const _InviteDialog(),
    );

class _InviteDialog extends ConsumerStatefulWidget {
  const _InviteDialog();

  @override
  ConsumerState<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends ConsumerState<_InviteDialog> {
  final _input = TextEditingController();
  final _chosen = <String, JinhuanUser>{};
  List<JinhuanUser> _results = [];
  Timer? _debounce;
  int _request = 0;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _search(String text) {
    _debounce?.cancel();
    final request = ++_request;
    final term = text.trim();
    setState(() {
      _results = [];
      _loading = term.isNotEmpty;
      _error = null;
    });
    if (term.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final users = await ref
            .read(jinhuanApiClientProvider)
            .searchChatUsers(term);
        if (mounted && request == _request) {
          setState(() {
            _results = users;
            _loading = false;
          });
        }
      } on JinhuanApiException catch (error) {
        if (mounted && request == _request) {
          setState(() {
            _error = error.message;
            _loading = false;
          });
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('拉人进群'),
    scrollable: true,
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _input,
            maxLength: 64,
            onChanged: _search,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              labelText: '搜索昵称或用户名',
              counterText: '',
            ),
          ),
          if (_chosen.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final entry in _chosen.entries)
                  InputChip(
                    label: Text('@${entry.value.username}'),
                    onDeleted: () => setState(() => _chosen.remove(entry.key)),
                  ),
              ],
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: JinhuanLoadingPill(),
            ),
          if (_error case final error?) ...[
            Text(error),
            TextButton(
              onPressed: () => _search(_input.text),
              child: const Text('重试'),
            ),
          ] else if (!_loading &&
              _input.text.trim().isNotEmpty &&
              _results.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('没找到，对方需要先登录过本站'),
            ),
          for (final user
              in _results.where((u) => u.username.isNotEmpty).take(20))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: JinhuanAvatar(
                name: user.displayName,
                imageUrl: user.avatar,
                size: 32,
              ),
              title: Text(user.displayName),
              subtitle: Text('@${user.username}'),
              selected: _chosen.containsKey(user.username.toLowerCase()),
              onTap: () {
                final key = user.username.toLowerCase();
                setState(() {
                  if (_chosen.containsKey(key)) {
                    _chosen.remove(key);
                  } else if (_chosen.length < 20) {
                    _chosen[key] = user;
                  }
                });
              },
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: _chosen.isEmpty
            ? null
            : () => Navigator.pop(
                context,
                _chosen.values.map((user) => user.username).toList(),
              ),
        child: Text('拉人进群（${_chosen.length}）'),
      ),
    ],
  );
}

typedef GroupBotDraft = ({
  String name,
  String callback,
  Map<String, String> commands,
  bool galleryAccess,
  String chatName,
});

Map<String, String> parseBotCommands(String input) {
  final out = <String, String>{};
  final commandLine = RegExp(r'^/?([^/\s]+)(?:\s+(.+))?$');
  for (final raw in input.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final match = commandLine.firstMatch(line);
    if (match == null) throw const FormatException('命令格式为 /命令 描述，每行一条');
    final name = match[1]!.toLowerCase();
    if (const {'help', 'doc', 'chat'}.contains(name)) {
      throw FormatException('/$name 是站点保留命令');
    }
    out[name] = match[2]?.trim() ?? '';
  }
  return out;
}

Future<GroupBotDraft?> editGroupBot(
  BuildContext context, [
  Map<String, dynamic>? bot,
]) {
  final descriptions = bot?['descriptions'];
  var name = bot?['name'] as String? ?? '';
  var callback = bot?['callback_url'] as String? ?? '';
  var chatName = bot?['chat_name'] as String? ?? '';
  var galleryAccess = bot?['gallery_access'] == true;
  var commands = (bot?['commands'] as List? ?? const [])
      .whereType<String>()
      .where((cmd) => !{'help', 'doc', 'chat'}.contains(cmd))
      .map(
        (cmd) => '/$cmd ${descriptions is Map ? descriptions[cmd] ?? '' : ''}'
            .trimRight(),
      )
      .join('\n');
  final form = GlobalKey<FormState>();
  return showDialog<GroupBotDraft>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(bot == null ? '登记回调' : '编辑回调'),
        scrollable: true,
        content: SizedBox(
          width: 410,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  maxLength: 24,
                  readOnly: bot != null,
                  decoration: const InputDecoration(labelText: '回调名称'),
                  onChanged: (s) => name = s,
                  validator: (s) => s!.trim().isEmpty ? '请输入回调名称' : null,
                ),
                TextFormField(
                  initialValue: callback,
                  maxLength: 500,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'HTTPS 回调地址（可选）',
                  ),
                  onChanged: (s) => callback = s,
                  validator: (s) {
                    if (s!.trim().isEmpty) return null;
                    final url = Uri.tryParse(s.trim());
                    return url != null &&
                            url.scheme == 'https' &&
                            url.host.isNotEmpty &&
                            url.userInfo.isEmpty &&
                            !url.hasFragment
                        ? null
                        : '请输入有效的 HTTPS 地址';
                  },
                ),
                TextFormField(
                  initialValue: commands,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 4000,
                  decoration: const InputDecoration(
                    labelText: '命令和描述，每行一条',
                    hintText: '/status 查看状态',
                  ),
                  onChanged: (s) => commands = s,
                  validator: (s) {
                    try {
                      parseBotCommands(s!);
                      return null;
                    } on FormatException catch (e) {
                      return e.message;
                    }
                  },
                ),
                TextFormField(
                  initialValue: chatName,
                  maxLength: 24,
                  decoration: const InputDecoration(labelText: '聊天身份名（可选）'),
                  onChanged: (s) => chatName = s,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: galleryAccess,
                  title: const Text('允许此回调使用我的图库读取权限'),
                  onChanged: (v) => setState(() => galleryAccess = v == true),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState?.validate() != true) return;
              Navigator.pop(context, (
                name: name.trim(),
                callback: callback.trim(),
                commands: parseBotCommands(commands),
                galleryAccess: galleryAccess,
                chatName: chatName.trim(),
              ));
            },
            child: Text(bot == null ? '登记回调' : '保存回调'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showGroupBotCredentials(
  BuildContext context,
  Map<String, dynamic> values,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('机器人凭证'),
    scrollable: true,
    content: SizedBox(
      width: 450,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('凭证仅在签发时显示。请妥善保管，不要发到群里。'),
          for (final (label, key) in const [
            ('推送地址', 'push_url'),
            ('附件上传地址', 'upload_url'),
            ('推送 Token', 'push_token'),
            ('回调签名密钥', 'signing_secret'),
          ])
            if (values[key] case final String value when value.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Text(label), SelectableText(value)],
                      ),
                    ),
                    IconButton(
                      tooltip: '复制$label',
                      icon: const Icon(Icons.copy),
                      onPressed: () async {
                        try {
                          await Clipboard.setData(ClipboardData(text: value));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('已复制$label')),
                            );
                          }
                        } on PlatformException {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('复制失败，请选中文字复制')),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('关闭并清除凭证'),
      ),
    ],
  ),
);

typedef GroupBotAppearance = ({
  String nick,
  String title,
  String bubble,
  ChatGroupImage? image,
  bool reset,
});

Future<GroupBotAppearance?> editGroupBotAppearance(
  BuildContext context,
  Map<String, dynamic> identity,
  Future<ChatGroupImage?> Function() selectImage,
) {
  final deco = identity['deco'];
  var nick = identity['nick'] as String? ?? '';
  var title = deco is Map ? (deco['t'] as String? ?? '') : '';
  var bubble = deco is Map && deco['bb'] == 'aurora' ? 'aurora' : '';
  var reset = false, loading = false;
  ChatGroupImage? image;
  String? error;
  return showDialog<GroupBotAppearance>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('机器人外观'),
        scrollable: true,
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: nick,
                maxLength: 24,
                onChanged: (v) => nick = v,
                decoration: const InputDecoration(labelText: '机器人昵称'),
              ),
              TextFormField(
                initialValue: title,
                maxLength: 8,
                onChanged: (v) => title = v,
                decoration: const InputDecoration(labelText: '气泡称号'),
              ),
              DropdownButtonFormField<String>(
                initialValue: bubble,
                decoration: const InputDecoration(labelText: '气泡样式'),
                items: const [
                  DropdownMenuItem(value: '', child: Text('默认')),
                  DropdownMenuItem(value: 'aurora', child: Text('极光流转')),
                ],
                onChanged: (v) => bubble = v ?? '',
              ),
              if (identity['avatar'] is String &&
                  (identity['avatar'] as String).isNotEmpty)
                CheckboxListTile(
                  value: reset,
                  title: const Text('恢复默认头像'),
                  onChanged: loading
                      ? null
                      : (v) => update(() {
                          reset = v == true;
                          if (reset) image = null;
                        }),
                ),
              TextButton(
                onPressed: loading
                    ? null
                    : () async {
                        update(() {
                          loading = true;
                          error = null;
                        });
                        try {
                          final picked = await selectImage();
                          if (context.mounted && picked != null) {
                            update(() {
                              image = picked;
                              reset = false;
                            });
                          }
                        } on Exception catch (e) {
                          if (context.mounted) {
                            update(() => error = groupSettingsError(e));
                          }
                        } finally {
                          if (context.mounted) update(() => loading = false);
                        }
                      },
                child: Text(image == null ? '选择机器人头像' : '已选图片，重新选择'),
              ),
              if (error case final text?) Text(text),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: loading
                ? null
                : () => Navigator.pop(context, (
                    nick: nick.trim(),
                    title: title.trim(),
                    bubble: bubble,
                    image: image,
                    reset: reset,
                  )),
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );
}

typedef GroupBotConversation = ({
  int limit,
  String marker,
  String mode,
  String ending,
});

Future<GroupBotConversation?> editGroupBotConversation(
  BuildContext context,
  Map<String, dynamic> identity,
) {
  var limit = '${identity['chat_round_limit'] ?? 0}';
  var marker = identity['chat_end_marker'] as String? ?? '结束会话';
  var ending =
      identity['chat_end_text'] as String? ?? '本次会话已结束。再次艾特机器人可以重新选择身份。';
  var mode = identity['chat_end_mode'] == 'callback' ? 'callback' : 'system';
  final form = GlobalKey<FormState>();
  return showDialog<GroupBotConversation>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('对话规则'),
      scrollable: true,
      content: SizedBox(
        width: 380,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: limit,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '轮次上限（0 表示不限）'),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) => limit = v,
                validator: (v) =>
                    int.tryParse(v ?? '') == null ? '请输入非负整数' : null,
              ),
              TextFormField(
                initialValue: marker,
                maxLength: 100,
                onChanged: (v) => marker = v,
                decoration: const InputDecoration(labelText: '结束口令'),
                validator: (v) => v!.trim().isEmpty ? '请输入口令' : null,
              ),
              DropdownButtonFormField<String>(
                initialValue: mode,
                decoration: const InputDecoration(labelText: '结束口令处理方式'),
                items: const [
                  DropdownMenuItem(value: 'system', child: Text('站点直接结束')),
                  DropdownMenuItem(value: 'callback', child: Text('交给当前回调')),
                ],
                onChanged: (v) => mode = v ?? 'system',
              ),
              TextFormField(
                initialValue: ending,
                minLines: 2,
                maxLines: 3,
                maxLength: 500,
                onChanged: (v) => ending = v,
                decoration: const InputDecoration(labelText: '站点结束语'),
                validator: (v) => v!.trim().isEmpty ? '请输入结束语' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState?.validate() == true) {
              Navigator.pop(context, (
                limit: int.parse(limit),
                marker: marker.trim(),
                mode: mode,
                ending: ending.trim(),
              ));
            }
          },
          child: const Text('保存'),
        ),
      ],
    ),
  );
}

Future<void> showGroupBotDeliveries(
  BuildContext context,
  Future<Map<String, dynamic>> Function() read,
) {
  var data = read();
  return showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('投递记录'),
        scrollable: true,
        content: SizedBox(
          width: 390,
          child: FutureBuilder(
            future: data,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: JinhuanLoading());
              }
              if (snapshot.hasError) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(groupSettingsError(snapshot.error!)),
                    TextButton(
                      onPressed: () => update(() => data = read()),
                      child: const Text('重试'),
                    ),
                  ],
                );
              }
              final rows = (snapshot.data?['items'] as List? ?? const [])
                  .whereType<Map>();
              if (rows.isEmpty) return const Text('暂无投递记录');
              const labels = {
                'pending': '等待投递',
                'delivering': '投递中',
                'delivered': '已送达',
                'failed': '投递失败',
                'cancelled': '已取消',
              };
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final row in rows)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '/${row['command'] ?? ''} · ${labels[row['state']] ?? '未知状态'}',
                      ),
                      subtitle: Text(
                        [
                          if (row['created_at'] case final num time)
                            DateTime.fromMillisecondsSinceEpoch(
                              time.toInt() * 1000,
                            ).toLocal().toString().split('.').first,
                          '${row['attempts'] ?? 0} 次',
                          if (row['error'] case final String text
                              when text.isNotEmpty)
                            text,
                        ].join(' · '),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    ),
  );
}
