import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/models/chat_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../gallery/meme_detail_screen.dart';
import 'abyss_badge.dart';
import 'chat_group_image.dart';
import 'chat_group_settings_forms.dart';
import 'chat_rank_sheet.dart';
import 'chat_reading_preferences.dart';

enum _Section {
  members('群成员'),
  info('群资料'),
  bots('群机器人'),
  requests('移出与申请'),
  rank('水群榜'),
  anonymous('匿名身份'),
  preferences('我的偏好'),
  exit('退出与管理');

  const _Section(this.label);
  final String label;
}

// Match the site's category order and lazily load only the selected section.
typedef _Query = ({
  int id,
  _Section section,
  bool admin,
  int page,
  String filter,
  String sort,
});
final _sectionData = FutureProvider.autoDispose
    .family<Map<String, dynamic>, _Query>((ref, key) {
      final api = ref.watch(jinhuanApiClientProvider);
      return switch (key.section) {
        _Section.members => api.getChatGroupMembers(
          key.id,
          manage: key.admin,
          query: key.filter,
          sort: key.sort,
          page: key.page,
        ),
        _Section.bots => api.getChatGroupBots(key.id),
        _Section.requests => api.getChatGroupOutsiders(
          key.id,
          kind: key.filter,
          before: key.page == 0 ? null : key.page,
        ),
        _Section.anonymous => api.getChatGroupAnonymousIdentity(key.id),
        _ => throw StateError('群设置栏目没有远程数据'),
      };
    });

class ChatGroupSettingsSheet extends ConsumerStatefulWidget {
  const ChatGroupSettingsSheet({
    super.key,
    required this.group,
    required this.admin,
  });

  final ChatGroup group;
  final bool admin;

  static Future<bool?> show(
    BuildContext context, {
    required ChatGroup group,
    required bool admin,
  }) => showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    // A drag dismissal bypasses PopScope while a write is in flight.
    enableDrag: false,
    showDragHandle: false,
    builder: (_) => ChatGroupSettingsSheet(group: group, admin: admin),
  );

  @override
  ConsumerState<ChatGroupSettingsSheet> createState() =>
      _ChatGroupSettingsSheetState();
}

class _ChatGroupSettingsSheetState
    extends ConsumerState<ChatGroupSettingsSheet> {
  static const _outsideTabs = {
    'req': '待审批',
    'new': '已注册未入群',
    'left': '主动退群',
    'kick': '被踢出',
  };
  late _Section _section = widget.admin
      ? _Section.members
      : _Section.preferences;
  String _memberSearch = '';
  String _memberSort = 'online';
  int _memberPage = 0;
  String _outsideKind = 'req';
  int _outsideBefore = 0;
  bool _busy = false;
  String? _error;

  String _describe(Object error) => groupSettingsError(error);

  Future<bool> _run(Future<void> Function() action) async {
    if (_busy || !mounted) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      return mounted;
    } on Exception catch (error) {
      if (mounted) setState(() => _error = _describe(error));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(
    String title,
    String description,
    String action,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _edit(
    String label,
    String current,
    int limit,
    Future<void> Function(String) save, {
    bool multiline = false,
  }) async {
    var next = current;
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(label),
        content: TextFormField(
          autofocus: true,
          initialValue: current,
          maxLength: limit,
          minLines: multiline ? 3 : 1,
          maxLines: multiline ? 5 : 1,
          onChanged: (value) => next = value,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, next),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (value != null && mounted && value.trim() != current) {
      await _run(() => save(value));
    }
  }

  _Query _query(_Section section) => (
    id: widget.group.id,
    section: section,
    admin: widget.admin,
    page: section == _Section.members
        ? _memberPage
        : section == _Section.requests
        ? _outsideBefore
        : 0,
    sort: section == _Section.members ? _memberSort : '',
    filter: switch (section) {
      _Section.members => widget.admin ? _memberSearch : '',
      _Section.requests => _outsideKind,
      _ => '',
    },
  );

  List<Widget> _remote(
    _Query query,
    List<Widget> Function(Map<String, dynamic>) draw,
  ) {
    final data = ref.watch(_sectionData(query));
    return data.when(
      skipLoadingOnRefresh: false,
      data: draw,
      error: (error, _) => [
        _note(_describe(error)),
        TextButton(
          onPressed: () => ref.invalidate(_sectionData(query)),
          child: const Text('重试'),
        ),
      ],
      loading: () => const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: JinhuanLoading()),
        ),
      ],
    );
  }

  static Map<String, dynamic>? _map(Object? raw) =>
      raw is Map<String, dynamic> ? raw : null;
  static Iterable<Map<String, dynamic>> _rows(Object? raw) =>
      raw is List ? raw.whereType<Map<String, dynamic>>() : const [];
  static String _text(Object? value) => value is String ? value.trim() : '';

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: context.jinhuan.text2),
    ),
  );

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );

  Future<void> _inviteMembers() async {
    final names = await chooseGroupInvitees(context);
    if (!mounted || names == null || names.isEmpty) return;
    await _run(() async {
      final result = await ref
          .read(jinhuanApiClientProvider)
          .inviteChatGroupMembers(widget.group.id, names);
      if (!mounted) return;
      _refreshMembers();
      final missing = (result['missing'] as List? ?? const [])
          .whereType<String>()
          .join('、');
      JinhuanToast.show(
        context,
        '拉进 ${result['added'] ?? 0} 人${missing.isEmpty ? '' : '，没找到：$missing'}',
      );
    });
  }

  void _refreshMembers() {
    ref.invalidate(_sectionData(_query(_Section.members)));
    if (_memberPage > 0) setState(() => _memberPage = 0);
  }

  Future<void> _removeMember(ChatGroup group, Map<String, dynamic> row) async {
    final id = row['id'];
    if (id is! int || id <= 0) return;
    final username = _text(row['username']);
    final name = username.isEmpty ? _text(row['name']) : '@$username';
    final note = group.isDefault ? '移出后不会自动加入默认群。' : '';
    if (!await _confirm('移出群聊', '把 $name 移出「${group.name}」？$note', '移出') ||
        !mounted) {
      return;
    }
    await _run(() async {
      await ref
          .read(jinhuanApiClientProvider)
          .removeChatGroupMember(group.id, id);
      if (!mounted) return;
      _refreshMembers();
      JinhuanToast.show(context, '已移出 $name');
    });
  }

  List<Widget> _members(ChatGroup group) => [
    if (widget.admin)
      ListTile(
        title: const Text('拉人进群'),
        subtitle: const Text('按昵称或用户名搜索，可多选'),
        trailing: const Icon(Icons.person_add_outlined),
        onTap: _busy ? null : _inviteMembers,
      ),
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: TextFormField(
        initialValue: _memberSearch,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          labelText: widget.admin ? '搜索群成员，回车确认' : '搜索群成员',
        ),
        onFieldSubmitted: widget.admin
            ? (text) => setState(() {
                _memberSearch = text.trim();
                _memberPage = 0;
              })
            : null,
        onChanged: widget.admin
            ? null
            : (text) => setState(() => _memberSearch = text.trim()),
      ),
    ),
    ..._remote(_query(_Section.members), (data) {
      final anonymous = data['anon_roster'] == true;
      final me = ref.watch(sessionProvider).currentUser;
      final total = data['total'] as num? ?? group.members;
      final online = data['online'] as num? ?? group.online;
      final search = _memberSearch.toLowerCase();
      final rows = _rows(data['members'])
          .where(
            (row) =>
                widget.admin ||
                search.isEmpty ||
                [row['name'], if (!anonymous) row['username']]
                    .whereType<String>()
                    .any((s) => s.toLowerCase().contains(search)),
          )
          .toList();
      int tier(Map<String, dynamic> row) =>
          row['owner'] == true || row['creator'] == true
          ? 0
          : row['is_admin'] == true || row['role'] == 'gadmin'
          ? 1
          : 2;
      final sections = List.generate(
        3,
        (i) => rows.where((row) => tier(row) == i),
      );
      Widget rowTile(Map<String, dynamic> row) {
        final id = row['id'];
        final canKick =
            widget.admin &&
            !anonymous &&
            id is int &&
            id > 0 &&
            id != me.id &&
            row['is_admin'] != true &&
            (row['role'] != 'gadmin' || me.isAdmin);
        return _person(
          row,
          anonymous: anonymous,
          trailing: canKick
              ? PopupMenuButton<String>(
                  enabled: !_busy,
                  tooltip: '${_text(row['name'])} 的更多操作',
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'kick', child: Text('移出群聊')),
                  ],
                  onSelected: (_) => _removeMember(group, row),
                )
              : null,
        );
      }

      return [
        if (widget.admin && !anonymous)
          _choice(
            '群成员排序',
            const ['online', 'inactive'],
            _memberSort,
            (v) => v == 'online' ? '在线优先' : '最久未发言优先',
            (v) => setState(() {
              _memberSort = v;
              _memberPage = 0;
            }),
          ),
        _note(
          anonymous ? '$total 人 · 仅显示公开身份和本周发言的角色' : '$total 人 · $online 人在线',
        ),
        if (rows.isEmpty) _note(search.isEmpty ? '暂无可显示的成员' : '没有找到成员'),
        if (anonymous)
          for (final row in rows) rowTile(row)
        else
          for (final (index, entries) in sections.indexed)
            if (entries.isNotEmpty) ...[
              _heading(['群主', '管理', '成员'][index]),
              for (final row in entries) rowTile(row),
            ],
        if (widget.admin && (_memberPage > 0 || data['more'] == true))
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: _memberPage > 0
                    ? () => setState(() => _memberPage--)
                    : null,
                child: const Text('上一页'),
              ),
              Text('第 ${_memberPage + 1} 页'),
              TextButton(
                onPressed: data['more'] == true
                    ? () => setState(() => _memberPage++)
                    : null,
                child: const Text('下一页'),
              ),
            ],
          ),
      ];
    }),
  ];

  Widget _person(
    Map<String, dynamic> row, {
    bool anonymous = false,
    Widget? trailing,
  }) {
    final avatar = _text(row['avatar']);
    final username = _text(row['username']);
    final nick = _text(row['name']);
    final name = nick.isNotEmpty
        ? nick
        : !anonymous && username.isNotEmpty
        ? username
        : '群友';
    final label = anonymous
        ? _text(_map(row['anon'])?['series_name'])
        : [
            if (username.isNotEmpty) '@$username',
            if (row['owner'] == true || row['creator'] == true)
              '群主'
            else if (row['is_admin'] == true)
              '管理员'
            else if (row['role'] == 'gadmin')
              '群管',
          ].join(' · ');
    return ListTile(
      leading: JinhuanAvatar(
        name: name,
        imageUrl: avatar.isEmpty ? null : avatar,
        size: 36,
      ),
      title: Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(name),
          if (row['abyss_identity'] case final String identity)
            AbyssBadge(
              identity: identity,
              visits: (row['abyss_visits'] as num?)?.toInt() ?? 0,
            ),
        ],
      ),
      subtitle: label.isEmpty ? null : Text(label),
      trailing: trailing,
    );
  }

  Future<ChatGroupImage?> _selectImage({bool square = false}) async {
    final pick = ref.read(chatGroupImagePickerProvider);
    final file = await pick();
    if (file == null) return null;
    return prepareGroupImage(file, square: square);
  }

  Future<void> _changeAvatar(ChatGroup group, {bool reset = false}) async {
    if (reset &&
        (!await _confirm('恢复默认头像', '确定移除这个群的自定义头像？', '恢复默认') || !mounted)) {
      return;
    }
    await _run(() async {
      final api = ref.read(jinhuanApiClientProvider);
      final notifier = ref.read(chatProvider.notifier);
      String? key;
      if (!reset) {
        final image = await _selectImage(square: true);
        if (image == null || !mounted) return;
        final receipt = await api.uploadMedia(
          bytes: image.bytes,
          filename: image.filename,
          targetFor: 'avatar',
          nonce: JinhuanApiClient.newRequestId(),
        );
        key = _text(receipt['key']);
        if (key.isEmpty) {
          throw const JinhuanApiException(message: '上传未返回头像凭证，请重试');
        }
      }
      if (!mounted) return;
      await notifier.setGroupAvatar(group.id, key);
      if (mounted) JinhuanToast.show(context, reset ? '已恢复默认头像' : '群头像已更新');
    });
  }

  List<Widget> _info(ChatGroup group) {
    final notifier = ref.read(chatProvider.notifier);
    final notice = group.notice?.trim() ?? '';
    return [
      if (group.ownerControls) ...[
        _heading('入群申请通道'),
        SwitchListTile.adaptive(
          title: const Text('开放申请'),
          subtitle: const Text('开启后其他人可看到并申请加入；关闭后只能手动拉人'),
          value: group.applyOpen,
          onChanged: _busy
              ? null
              : (on) => _run(() => notifier.setGroupApplyOpen(group.id, on)),
        ),
      ],
      ListTile(
        leading: JinhuanAvatar(
          name: group.name,
          imageUrl: group.avatar,
          size: 44,
        ),
        title: Text(group.name),
        subtitle: Text(
          group.description.isEmpty
              ? '${group.members} 位成员'
              : group.description,
        ),
        trailing: widget.admin
            ? TextButton(
                onPressed: _busy
                    ? null
                    : () => _edit(
                        '群名',
                        group.name,
                        20,
                        (name) => notifier.renameGroup(group.id, name),
                      ),
                child: const Text('改群名'),
              )
            : null,
      ),
      if (widget.admin) ...[
        ListTile(
          title: const Text('更换群头像'),
          trailing: const Icon(Icons.photo_outlined),
          onTap: _busy ? null : () => _changeAvatar(group),
        ),
        if (group.avatar?.isNotEmpty == true)
          ListTile(
            title: const Text('恢复默认头像'),
            onTap: _busy ? null : () => _changeAvatar(group, reset: true),
          ),
      ],
      _heading('群公告'),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        child: SelectableText(notice.isEmpty ? '本群暂未设置公告。' : notice),
      ),
      if (widget.admin)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _busy
                ? null
                : () => _edit(
                    '编辑群公告',
                    notice,
                    1000,
                    (text) => notifier.editGroupNotice(group.id, text),
                    multiline: true,
                  ),
            child: const Text('编辑公告'),
          ),
        ),
    ];
  }

  Future<void> _saveBot(
    _Query query, {
    Map<String, dynamic>? bot,
    String? id,
  }) async {
    final draft = await editGroupBot(context, bot);
    if (draft == null || !mounted) return;
    if (draft.galleryAccess &&
        bot?['gallery_access'] != true &&
        (!await _confirm('授予图库读取权限', '允许这个回调使用你在站内的图库读取权限？', '允许并保存') ||
            !mounted)) {
      return;
    }
    Map<String, dynamic>? result;
    final saved = await _run(() async {
      result = await ref
          .read(jinhuanApiClientProvider)
          .saveChatGroupBot(
            query.id,
            botId: id,
            name: draft.name,
            callback: draft.callback,
            descriptions: draft.commands,
            galleryAccess: draft.galleryAccess,
            chatName: draft.chatName,
          );
      if (mounted) ref.invalidate(_sectionData(query));
    });
    if (!mounted || !saved) return;
    JinhuanToast.show(context, id == null ? '回调已登记' : '回调已更新');
    final credentials = result;
    if (credentials != null &&
        (credentials['push_token'] != null ||
            credentials['signing_secret'] != null)) {
      await showGroupBotCredentials(context, credentials);
    }
  }

  Future<void> _manageBot(
    _Query query,
    Map<String, dynamic> bot,
    String id,
    String action,
  ) async {
    final api = ref.read(jinhuanApiClientProvider);
    final name = _text(bot['name']);
    if (action == 'edit') return _saveBot(query, bot: bot, id: id);
    if (action == 'deliveries') {
      return showGroupBotDeliveries(
        context,
        () => api.getChatGroupBotDeliveries(query.id, id),
      );
    }
    if (action == 'rotate' &&
        (!await _confirm('轮换凭证', '旧凭证将失效，接入服务需要更新 Token 和签名密钥。', '轮换') ||
            !mounted)) {
      return;
    }
    if (action == 'remove' &&
        (!await _confirm('移除回调', '移除「$name」后，它将无法继续向本群发送消息。', '移除') ||
            !mounted)) {
      return;
    }
    Map<String, dynamic>? credentials;
    final saved = await _run(() async {
      switch (action) {
        case 'rotate':
          credentials = await api.rotateChatGroupBot(query.id, id);
        case 'remove':
          await api.removeChatGroupBot(query.id, id);
        case 'enable':
          await api.setChatGroupBotEnabled(
            query.id,
            id,
            bot['enabled'] != true,
          );
        default:
          throw ArgumentError.value(action);
      }
      if (mounted) ref.invalidate(_sectionData(query));
    });
    if (saved && mounted && credentials != null) {
      await showGroupBotCredentials(context, credentials!);
    }
  }

  Future<void> _botConfig(
    _Query query,
    Map<String, dynamic> identity,
    String kind,
  ) async {
    final api = ref.read(jinhuanApiClientProvider);
    Future<void> save(Future<void> Function() write) async {
      await _run(() async {
        await write();
        if (mounted) ref.invalidate(_sectionData(query));
      });
    }

    switch (kind) {
      case 'appearance':
        final value = await editGroupBotAppearance(
          context,
          identity,
          _selectImage,
        );
        if (value == null || !mounted) return;
        await save(
          () => api.setChatGroupBotAppearance(
            query.id,
            nickname: value.nick,
            title: value.title,
            bubble: value.bubble,
            removeAvatar: value.reset,
            avatar: value.image?.bytes,
            filename: value.image?.filename,
          ),
        );
      case 'doc':
        final id = identity['doc_post_id'];
        await _edit(
          '/doc 站内帖子链接',
          id is int && id > 0 ? '${api.serverOrigin}/m/$id' : '',
          500,
          (raw) async {
            final url = raw.trim();
            final parsed = Uri.tryParse(url);
            if (url.isNotEmpty &&
                (parsed == null ||
                    !parsed.hasAuthority ||
                    parsed.userInfo.isNotEmpty ||
                    parsed.origin != api.serverOrigin ||
                    !RegExp(r'^/m/[1-9]\d*/?$').hasMatch(parsed.path))) {
              throw const JinhuanApiException(
                message: '请输入本站帖子链接，例如 /m/123 对应的完整地址',
              );
            }
            await api.setChatGroupBotDoc(query.id, url);
            if (mounted) ref.invalidate(_sectionData(query));
          },
        );
      case 'conversation':
        final value = await editGroupBotConversation(context, identity);
        if (value == null || !mounted) return;
        await save(
          () => api.setChatGroupBotConversation(
            query.id,
            limit: value.limit,
            marker: value.marker,
            mode: value.mode,
            ending: value.ending,
          ),
        );
    }
  }

  List<Widget> _bots() {
    final query = _query(_Section.bots);
    return _remote(query, (data) {
      final identity = _map(data['identity']) ?? const <String, dynamic>{};
      final bots = _rows(data['bots']);
      final username = _text(identity['username']);
      final doc = identity['doc_post_id'];
      return [
        if (username.isNotEmpty) _heading('本群机器人 @$username'),
        if (doc is int && doc > 0)
          ListTile(
            title: const Text('查看对接说明'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MemeDetailScreen(postId: doc),
              ),
            ),
          ),
        if (data['can_edit_doc'] == true) ...[
          for (final (label, kind) in const [
            ('机器人外观', 'appearance'),
            ('编辑对接说明链接', 'doc'),
            ('对话规则', 'conversation'),
          ])
            ListTile(
              title: Text(label),
              onTap: _busy ? null : () => _botConfig(query, identity, kind),
            ),
        ],
        ListTile(
          title: const Text('登记回调'),
          trailing: const Icon(Icons.add),
          onTap: _busy ? null : () => _saveBot(query),
        ),
        if (bots.isEmpty) _note('本群还没有回调'),
        for (final bot in bots) _botRow(query, bot),
      ];
    });
  }

  Widget _botRow(_Query query, Map<String, dynamic> bot) {
    final id = switch (bot['id']) {
      final int id when id > 0 => '$id',
      final String id => id,
      _ => '',
    };
    final commands = (bot['commands'] as List? ?? const []).whereType<String>();
    final descriptions = _map(bot['descriptions']);
    final enabled = bot['enabled'] == true;
    return ListTile(
      title: Text(_text(bot['name'])),
      subtitle: Text(
        [
          '维护者 @${_text(bot['maintainer'])} · ${enabled && bot['active_owner'] != false ? '已启用' : '未启用'}',
          if (_text(bot['chat_name']).isNotEmpty)
            '聊天身份 · ${_text(bot['chat_name'])}',
          for (final cmd in commands)
            '/$cmd${_text(descriptions?[cmd]).isEmpty ? '' : ' · ${_text(descriptions?[cmd])}'}',
        ].join('\n'),
      ),
      trailing: bot['own'] == true && id.isNotEmpty
          ? PopupMenuButton<String>(
              enabled: !_busy,
              tooltip: '${_text(bot['name'])} 的回调操作',
              onSelected: (action) => _manageBot(query, bot, id, action),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('编辑回调')),
                PopupMenuItem(
                  value: 'enable',
                  child: Text(enabled ? '暂停' : '启用'),
                ),
                const PopupMenuItem(value: 'rotate', child: Text('轮换凭证')),
                if (_text(bot['callback_url']).isNotEmpty)
                  const PopupMenuItem(value: 'deliveries', child: Text('投递记录')),
                const PopupMenuItem(value: 'remove', child: Text('移除回调')),
              ],
            )
          : null,
    );
  }

  List<Widget> _requests() {
    final query = _query(_Section.requests);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Wrap(
          spacing: 6,
          children: [
            for (final entry in _outsideTabs.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: _outsideKind == entry.key,
                showCheckmark: false,
                onSelected: _busy
                    ? null
                    : (_) => setState(() {
                        _outsideKind = entry.key;
                        _outsideBefore = 0;
                        _error = null;
                      }),
              ),
          ],
        ),
      ),
      ..._remote(query, (data) {
        final rows = _rows(data['users']);
        final next = data['next_before'];
        return [
          if (rows.isEmpty) _note(query.filter == 'req' ? '没有待审批的申请' : '暂无人员'),
          for (final row in rows)
            _person(
              row,
              trailing:
                  row['id'] is int &&
                      (row['req'] == 0 ||
                          query.filter == 'left' ||
                          query.filter == 'kick')
                  ? PopupMenuButton<bool>(
                      enabled: !_busy,
                      tooltip: '处理申请',
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: true,
                          child: Text(row['req'] == 0 ? '同意' : '拉回'),
                        ),
                        if (row['req'] == 0)
                          const PopupMenuItem(value: false, child: Text('拒绝')),
                      ],
                      onSelected: (accept) async {
                        final action = accept
                            ? row['req'] == 0
                                  ? '同意'
                                  : '拉回'
                            : '拒绝';
                        if (!await _confirm(
                              '$action申请',
                              '确认对 ${_text(row['name'] ?? row['username'])} 执行此操作？',
                              action,
                            ) ||
                            !mounted) {
                          return;
                        }
                        await _run(() async {
                          await ref
                              .read(jinhuanApiClientProvider)
                              .reviewChatGroupApplication(
                                query.id,
                                row['id'] as int,
                                accept,
                              );
                          if (mounted) ref.invalidate(_sectionData(query));
                        });
                      },
                    )
                  : null,
            ),
          if (next is int && next > 0)
            TextButton(
              onPressed: () => setState(() => _outsideBefore = next),
              child: const Text('下一页'),
            ),
          if (_outsideBefore > 0)
            TextButton(
              onPressed: () => setState(() => _outsideBefore = 0),
              child: const Text('返回第一页'),
            ),
        ];
      }),
    ];
  }

  Future<void> _changeAnonymous(
    _Query query,
    Future<Map<String, dynamic>> Function(JinhuanApiClient) change,
  ) async {
    await _run(() async {
      try {
        await change(ref.read(jinhuanApiClientProvider));
      } finally {
        // Even a time-out can follow a committed draw. Re-read the price and
        // pending role before enabling the next action.
        if (mounted) ref.invalidate(_sectionData(query));
      }
    });
  }

  Future<void> _drawAnonymous(
    _Query query,
    Map<String, dynamic> data,
    Map<String, dynamic>? theme,
  ) async {
    final series = theme?['id'];
    if (series != null && theme?['unlocked'] != true) {
      final price = data['theme_cost'];
      if (price is! num ||
          !await _confirm(
            '解锁主题',
            '花 $price D币解锁「${theme?['name']}」？解锁长期有效。',
            '确认解锁',
          ) ||
          !mounted) {
        return;
      }
      await _changeAnonymous(
        query,
        (api) => api.unlockChatAnonymousTheme(query.id, series),
      );
      return;
    }
    if (data['free_left'] is! num || data['draw_cost'] is! num) return;
    if ((data['free_left'] as num) <= 0 &&
        (!await _confirm('抽角色', '花 ${data['draw_cost']} D币抽一次？', '确认抽取') ||
            !mounted)) {
      return;
    }
    await _changeAnonymous(
      query,
      (api) => api.drawChatAnonymousRole(query.id, series: series),
    );
  }

  List<Widget> _anonymous() {
    final query = _query(_Section.anonymous);
    final prefs = ref.watch(chatReadingPreferencesProvider).value;
    return _remote(query, (data) {
      final identity = _map(data['identity']);
      final pending = _map(data['pending']);
      final themes = _rows(data['themes'])
          .where((t) => t['id'] is String || t['id'] is int)
          .toList();
      final current = themes
          .where((t) => '${t['id']}' == prefs?.anonymousTheme)
          .firstOrNull;
      final eligible = data['eligible_at'];
      final wait = eligible is num && eligible > 0
          ? DateTime.fromMillisecondsSinceEpoch(eligible.toInt() * 1000)
                .toLocal()
          : null;
      final free = (data['free_left'] as num?)?.toInt();
      final price = free != null && free > 0
          ? '免费（剩 $free 次）'
          : '${data['draw_cost'] ?? '—'} D币';
      final locked = current != null && current['unlocked'] != true;
      final canDraw =
          free != null &&
          data['draw_cost'] is num &&
          (!locked || data['theme_cost'] is num);
      Widget role(Map<String, dynamic> row, [String? status]) => ListTile(
        leading: JinhuanAvatar(
          name: _text(row['name']),
          imageUrl: row['avatar'] as String?,
          size: 44,
        ),
        title: Text(_text(row['name'])),
        subtitle: Text(
          [
            _text(row['series_name']),
            ?status,
          ].where((v) => v.isNotEmpty).join(' · '),
        ),
      );
      Future<void> claim(String action) async {
        if (action == 'seize' &&
            (!await _confirm(
                  '侵占角色',
                  '花 ${data['seize_cost']} D币侵占「${pending?['name']}」？原主人会失去这个角色。',
                  '确认侵占',
                ) ||
                !mounted)) {
          return;
        }
        await _changeAnonymous(
          query,
          (api) => api.claimChatAnonymousRole(query.id, action),
        );
      }

      return [
        SwitchListTile.adaptive(
          title: const Text('匿名发言'),
          subtitle: Text(
            wait != null && wait.isAfter(DateTime.now())
                ? '新进群前 3 天为实名，${MaterialLocalizations.of(context).formatShortDate(wait)} ${TimeOfDay.fromDateTime(wait).format(context)} 后生效'
                : '仅影响之后发送的消息',
          ),
          value: data['enabled'] == true,
          onChanged: _busy
              ? null
              : (enabled) => _changeAnonymous(
                  query,
                  (api) => api.setChatGroupAnonymousIdentity(query.id, enabled),
                ),
        ),
        _heading('我的角色'),
        if (identity == null)
          _note('还没有角色。开启匿名时，群友看到的是「鱼友」。')
        else
          role(identity),
        _heading('抽角色'),
        _note('随机抽到后，可选择换上、放弃或继续抽。当前余额：${data['balance'] ?? '—'} D币。'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DropdownButtonFormField<Object>(
            key: ValueKey(current?['id']),
            initialValue: current?['id'] ?? '',
            isExpanded: true,
            decoration: const InputDecoration(labelText: '抽取主题'),
            items: [
              DropdownMenuItem<Object>(
                value: '',
                child: Text('全部主题（${data['pool'] ?? '—'} 个角色）'),
              ),
              for (final t in themes.where((t) => t['id'] != ''))
                DropdownMenuItem<Object>(
                  value: t['id'] as Object,
                  child: Text(
                    '${t['name']}（${t['count'] ?? '—'}）${t['unlocked'] == true ? '' : ' · 未解锁'}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _busy || prefs == null
                ? null
                : (v) => _run(
                    () => ref
                        .read(chatReadingPreferencesProvider.notifier)
                        .save(
                          prefs.copyWith(anonymousTheme: v?.toString() ?? ''),
                        ),
                  ),
          ),
        ),
        if (pending != null)
          role(
            pending,
            pending['mine'] == true
                ? '已是你的角色'
                : pending['taken'] == true
                ? '已被群友使用'
                : '没人用',
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (pending != null &&
                  pending['mine'] != true &&
                  pending['taken'] != true)
                FilledButton(
                  onPressed: _busy ? null : () => claim('take'),
                  child: const Text('换上'),
                ),
              if (pending != null &&
                  pending['taken'] == true &&
                  data['seize_cost'] is num)
                FilledButton(
                  onPressed: _busy ? null : () => claim('seize'),
                  child: Text('侵占 · ${data['seize_cost']} D币'),
                ),
              FilledButton.tonal(
                onPressed: _busy || !canDraw
                    ? null
                    : () => _drawAnonymous(query, data, current),
                child: Text(
                  locked
                      ? '解锁主题 · ${data['theme_cost']} D币'
                      : '${pending == null ? '抽一次' : '继续抽'} · $price',
                ),
              ),
              if (pending != null)
                TextButton(
                  onPressed: _busy ? null : () => claim('skip'),
                  child: Text(pending['mine'] == true ? '知道了' : '放弃'),
                ),
            ],
          ),
        ),
      ];
    });
  }

  List<Widget> _preferences(ChatGroup group, bool available) {
    final notifier = ref.read(chatProvider.notifier);
    final local = ref.watch(chatReadingPreferencesProvider);
    final prefs = local.value;
    void save(ChatReadingPreferences next) => _run(
      () => ref.read(chatReadingPreferencesProvider.notifier).save(next),
    );
    return [
      SwitchListTile.adaptive(
        title: const Text('置顶此群'),
        subtitle: const Text('跨设备同步'),
        value: group.pinned,
        onChanged: _busy || !available
            ? null
            : (value) => _run(() => notifier.setGroupPinned(group.id, value)),
      ),
      SwitchListTile.adaptive(
        title: const Text('消息免打扰'),
        subtitle: const Text('开启后只提醒 @ 我的消息'),
        value: group.muted,
        onChanged: _busy || !available
            ? null
            : (value) => _run(() => notifier.setGroupMuted(group.id, value)),
      ),
      if (prefs == null) ...[
        if (local.hasError) ...[
          _note('读取本机群聊偏好失败'),
          TextButton(
            onPressed: () => ref.invalidate(chatReadingPreferencesProvider),
            child: const Text('重试'),
          ),
        ] else
          const Center(child: JinhuanLoading()),
      ] else ...[
        SwitchListTile.adaptive(
          title: const Text('提醒我还有红包'),
          subtitle: const Text('只影响本机当前群，关闭后仍可打开红包袋'),
          value: prefs.packetReminder(group.id),
          onChanged: _busy
              ? null
              : (enabled) {
                  final groups = {...prefs.mutedPacketGroups};
                  if (enabled) {
                    groups.remove(group.id);
                  } else {
                    groups.add(group.id);
                  }
                  save(
                    prefs.copyWith(mutedPacketGroups: Set.unmodifiable(groups)),
                  );
                },
        ),
        const Divider(indent: 16, endIndent: 16),
        _heading('本机阅读与装扮显示'),
        SwitchListTile.adaptive(
          title: const Text('自己的消息靠右显示'),
          value: prefs.ownMessagesOnRight,
          onChanged: _busy
              ? null
              : (v) => save(prefs.copyWith(ownMessagesOnRight: v)),
        ),
        SwitchListTile.adaptive(
          title: const Text('离开速览'),
          subtitle: const Text('回到群聊时，在未读分隔线显示离开期间的统计'),
          value: prefs.showAwayDigest,
          onChanged: _busy
              ? null
              : (v) => save(prefs.copyWith(showAwayDigest: v)),
        ),
        _choice(
          '群聊来新消息时',
          ChatAutoScroll.values,
          prefs.autoScroll,
          (v) => v.label,
          (v) => save(prefs.copyWith(autoScroll: v)),
        ),
        _choice(
          '媒体显示尺寸',
          ChatMediaSize.values,
          prefs.mediaSize,
          (v) => v.label,
          (v) => save(prefs.copyWith(mediaSize: v)),
        ),
        SwitchListTile.adaptive(
          title: const Text('显示群聊站外链接预览'),
          value: prefs.linkPreviews,
          onChanged: _busy
              ? null
              : (v) => save(prefs.copyWith(linkPreviews: v)),
        ),
        SwitchListTile.adaptive(
          title: const Text('打开站外链接前确认'),
          value: prefs.confirmExternalLinks,
          onChanged: _busy
              ? null
              : (v) => save(prefs.copyWith(confirmExternalLinks: v)),
        ),
        SwitchListTile.adaptive(
          title: const Text('显示气泡装扮'),
          value: prefs.showBubbleSkins,
          onChanged: _busy
              ? null
              : (v) => save(prefs.copyWith(showBubbleSkins: v)),
        ),
      ],
    ];
  }

  Widget _choice<T>(
    String label,
    List<T> values,
    T selected,
    String Function(T) labelOf,
    ValueChanged<T> onChange,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (final value in values)
              ChoiceChip(
                label: Text(labelOf(value)),
                selected: value == selected,
                showCheckmark: false,
                onSelected: _busy
                    ? null
                    : (on) {
                        if (on) onChange(value);
                      },
              ),
          ],
        ),
      ],
    ),
  );

  List<Widget> _exit(ChatGroup group) {
    final me = ref.watch(sessionProvider).currentUser;
    final p = context.jinhuan;
    Future<void> leave({bool dissolve = false}) async {
      final action = dissolve ? '解散群聊' : '退出群聊';
      final text = dissolve
          ? '解散「${group.name}」会删除群和聊天记录，不能恢复。'
          : '确定退出「${group.name}」？这只影响你的账号。';
      if (!await _confirm(action, text, action) || !mounted) return;
      if (await _run(
            () => ref
                .read(chatProvider.notifier)
                .leaveGroup(group.id, dissolve: dissolve),
          ) &&
          mounted) {
        Navigator.of(context).pop(true);
      }
    }

    return [
      ListTile(
        title: Text('退出群聊', style: TextStyle(color: p.err)),
        subtitle: const Text('退出只影响自己'),
        onTap: _busy ? null : leave,
      ),
      if (me.isAdmin && !group.isDefault)
        ListTile(
          title: Text('解散这个群', style: TextStyle(color: p.err)),
          subtitle: const Text('删除群聊和记录，不可恢复'),
          onTap: _busy ? null : () => leave(dissolve: true),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final known = ref.watch(
      chatProvider.select(
        (state) =>
            state.groups.where((g) => g.id == widget.group.id).firstOrNull,
      ),
    );
    final group = known ?? widget.group;
    final p = context.jinhuan;
    final content = switch (_section) {
      _Section.members => _members(group),
      _Section.info => _info(group),
      _Section.bots => _bots(),
      _Section.requests when widget.admin => _requests(),
      _Section.rank => [
        ListTile(
          title: const Text('消息 / 早起 / 夜聊榜'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            useRootNavigator: true,
            useSafeArea: true,
            isScrollControlled: true,
            builder: (_) => ChatRankSheet(group: group),
          ),
        ),
      ],
      _Section.anonymous when group.isAnonymous => _anonymous(),
      _Section.exit => _exit(group),
      _ => _preferences(group, known != null),
    };
    final title = widget.admin ? '群管理' : '群设置';
    return PopScope<bool>(
      canPop: !_busy,
      child: FractionallySizedBox(
        heightFactor: .92,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
                title: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                subtitle: Text(group.name),
                trailing: IconButton(
                  tooltip: '关闭群设置',
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      for (final section in _Section.values)
                        if ((section != _Section.requests || widget.admin) &&
                            (section != _Section.anonymous ||
                                group.isAnonymous))
                          ChoiceChip(
                            label: Text(section.label),
                            selected: section == _section,
                            showCheckmark: false,
                            onSelected: _busy
                                ? null
                                : (yes) {
                                    if (yes) {
                                      setState(() {
                                        _section = section;
                                        _error = null;
                                      });
                                    }
                                  },
                          ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: JinhuanLoadingPill(text: '保存中'),
                ),
              if (_error case final String error)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(error, style: TextStyle(color: p.err)),
                ),
              Expanded(
                child: ListView(
                  key: ValueKey(_section),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: content,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
