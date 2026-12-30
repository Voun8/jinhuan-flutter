import 'dart:convert';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/models/chat_model.dart';
import '../../data/models/user_model.dart';

final chatAwayClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

/// One absence per open room. A history page loaded later cannot be mistaken for
/// new messages: both its message IDs and server timestamps must match.
class ChatAwayTracker {
  DateTime? _start;
  DateTime? _end;
  int _lastKnownId = 0;
  bool _dismissed = false;

  void hide(DateTime now, int lastKnownId) {
    if (_start != null && _end == null) return;
    _start = now;
    _end = null;
    _lastKnownId = lastKnownId;
    _dismissed = false;
  }

  void resume(DateTime now) {
    if (_start != null && _end == null) _end = now;
  }

  void dismissBrief() => _dismissed = true;

  bool holdAutoScroll(DateTime now) {
    final start = _start, end = _end;
    return start != null &&
        (end == null ||
            (end.difference(start) >= const Duration(seconds: 1) &&
                now.difference(end) < const Duration(seconds: 4)));
  }

  ChatAwayDigest? digest(Iterable<ChatMessage> messages, String username) {
    final start = _start, end = _end;
    if (_dismissed ||
        start == null ||
        end == null ||
        end.difference(start) < const Duration(minutes: 1)) {
      return null;
    }
    final startSecond = DateTime.fromMillisecondsSinceEpoch(
      (start.millisecondsSinceEpoch ~/ 1000) * 1000,
    );
    final entries = messages
        .where(
          (message) =>
              message.id > _lastKnownId &&
              message.countsAsUnread &&
              !message.createdAt.isBefore(startSecond) &&
              !message.createdAt.isAfter(end),
        )
        .toList();
    if (entries.length < 3) return null;
    return ChatAwayDigest(
      minutes: (end.difference(start).inSeconds / 60).round(),
      messages: entries,
      username: username,
    );
  }
}

class ChatAwayDigest {
  ChatAwayDigest({
    required this.minutes,
    required this.messages,
    required String username,
  }) {
    final me = username.toLowerCase();
    final at = RegExp(
      '@${RegExp.escape(username)}(?![\\w.-])',
      caseSensitive: false,
    );
    final speakers = <String, (JinhuanUser, int)>{};
    final replies = <int, int>{};
    for (final m in messages) {
      final key = m.sender.username.isEmpty
          ? '${m.sender.id}:${m.sender.name}'
          : m.sender.username;
      speakers[key] = (m.sender, (speakers[key]?.$2 ?? 0) + 1);
      if (m.replyTo case final reply?) {
        replies.update(reply.id, (n) => n + 1, ifAbsent: () => 1);
        if (me.isNotEmpty && reply.username.toLowerCase() == me) {
          repliesToMe.add(m);
        }
      }
      if (me.isNotEmpty && !repliesToMe.contains(m) && at.hasMatch(m.body)) {
        mentions.add(m);
      }
      final images = m.viewableImages.length;
      if (images > 0) withImages.add(m);
      imageCount += images;
    }
    final hot =
        [
          for (final m in messages)
            (
              m,
              (replies[m.id] ?? 0) +
                  m.reactions.fold<int>(0, (n, reaction) => n + reaction.count),
            ),
        ]..sort((a, b) {
          final score = b.$2.compareTo(a.$2);
          return score != 0 ? score : a.$1.id.compareTo(b.$1.id);
        });
    popular.addAll(hot.where((v) => v.$2 > 0).take(8).map((v) => v.$1));
    people = speakers.length;
    final bySpeaker = speakers.values.toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    topSpeakers.addAll(bySpeaker.take(6));
  }

  final int minutes;
  final List<ChatMessage> messages;
  final mentions = <ChatMessage>[];
  final repliesToMe = <ChatMessage>[];
  final withImages = <ChatMessage>[];
  final popular = <ChatMessage>[];
  final topSpeakers = <(JinhuanUser, int)>[];
  int imageCount = 0;
  late final int people;

  String get summary => [
    '离开 $minutes 分钟',
    '${messages.length} 条',
    '$people 人说话',
    if (imageCount > 0) '$imageCount 张图',
    if (mentions.isNotEmpty) '@你 ${mentions.length} 次',
    if (repliesToMe.isNotEmpty) '回复你 ${repliesToMe.length} 次',
  ].join(' · ');
}

Future<int?> showChatAwayDigest(
  BuildContext context,
  ChatAwayDigest digest,
  String groupName,
) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _ChatAwayDigestSheet(digest: digest, groupName: groupName),
);

class _ChatAwayDigestSheet extends StatefulWidget {
  const _ChatAwayDigestSheet({required this.digest, required this.groupName});
  final ChatAwayDigest digest;
  final String groupName;
  @override
  State<_ChatAwayDigestSheet> createState() => _ChatAwayDigestSheetState();
}

class _ChatAwayDigestSheetState extends State<_ChatAwayDigestSheet> {
  int _selected = 0;
  String _brief(ChatMessage m) => m.body.trim().isNotEmpty
      ? m.body.trim()
      : m.viewableImages.isNotEmpty
      ? '[图片]'
      : m.hasRedPacket
      ? '[红包]'
      : '[消息]';

  Future<void> _copy({required bool json}) async {
    final digest = widget.digest;
    final data = json
        ? jsonEncode({
            'group': widget.groupName,
            'count': digest.messages.length,
            'messages': [
              for (final m in digest.messages)
                {
                  'id': m.id,
                  'at': m.createdAt.toUtc().toIso8601String(),
                  'user': m.sender.username,
                  'name': m.sender.displayName,
                  'text': m.body,
                  'images': m.viewableImages
                      .map((item) => item.url)
                      .whereType<String>()
                      .toList(),
                  if (m.replyTo case final reply?)
                    'reply_to': {
                      'id': reply.id,
                      'user': reply.username,
                      'text': reply.text,
                    },
                  'reactions': m.reactions.map((r) => r.toJson()).toList(),
                },
            ],
          })
        : '以下是「${widget.groupName}」离开期间的 ${digest.messages.length} 条群消息，请概括讨论内容：\n\n'
              '${digest.messages.map((m) => '${m.sender.displayName}：${_brief(m)}').join('\n')}';
    try {
      await Clipboard.setData(ClipboardData(text: data));
      if (mounted) JinhuanToast.show(context, '已复制到剪贴板');
    } on PlatformException {
      if (mounted) JinhuanToast.show(context, '复制失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.digest;
    final categories = [
      ('全部', d.messages),
      ('@我', d.mentions),
      ('回复我', d.repliesToMe),
      ('热门', d.popular),
      ('有图', d.withImages),
    ];
    final visible = categories[_selected].$2;
    return FractionallySizedBox(
      heightFactor: .8,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            ListTile(
              title: const Text('离开速览'),
              subtitle: Text(d.summary),
              trailing: IconButton(
                tooltip: '关闭速览',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final (user, count) in d.topSpeakers)
                    Text('${user.displayName} $count 条'),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final (index, (label, rows)) in categories.indexed)
                    if (rows.isNotEmpty)
                      ChoiceChip(
                        label: Text('$label ${rows.length}'),
                        selected: _selected == index,
                        onSelected: (_) => setState(() => _selected = index),
                      ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final m = visible[i];
                  return ListTile(
                    leading: JinhuanAvatar(
                      name: m.sender.displayName,
                      imageUrl: m.sender.avatar,
                      size: 32,
                    ),
                    title: Text(
                      m.sender.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${TimeOfDay.fromDateTime(m.createdAt.toLocal()).format(context)} · ${_brief(m)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.pop(context, m.id),
                  );
                },
              ),
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => _copy(json: false),
                  child: const Text('复制给 AI'),
                ),
                TextButton(
                  onPressed: () => _copy(json: true),
                  child: const Text('复制 JSON'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showChatAwayAiSummary(BuildContext context, int groupId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AwayAiSummary(groupId: groupId),
    );

class _AwayAiSummary extends ConsumerStatefulWidget {
  const _AwayAiSummary({required this.groupId});
  final int groupId;
  @override
  ConsumerState<_AwayAiSummary> createState() => _AwayAiSummaryState();
}

class _AwayAiSummaryState extends ConsumerState<_AwayAiSummary> {
  late Future<bool> _available = ref
      .read(jinhuanApiClientProvider)
      .chatAiSummaryAvailable();
  CancelToken? _active;
  String _text = '';
  String? _status;

  @override
  void dispose() {
    _active?.cancel();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_active != null) return;
    final api = ref.read(jinhuanApiClientProvider);
    final token = CancelToken();
    setState(() {
      _active = token;
      _text = '';
      _status = '正在生成…';
    });
    try {
      await for (final part in api.streamAwayChatSummary(
        widget.groupId,
        cancelToken: token,
      )) {
        if (!mounted) return;
        setState(() => _text += part);
      }
      if (mounted) {
        setState(
          () => _status = _text.trim().isNotEmpty ? '仅你可见' : '没有生成内容，请重试',
        );
      }
    } on JinhuanApiException catch (e) {
      if (mounted) {
        setState(() => _status = token.isCancelled ? '已停止生成' : e.message);
      }
    } finally {
      if (mounted) setState(() => _active = null);
    }
  }

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: .7,
    child: SafeArea(
      top: false,
      child: Column(
        children: [
          ListTile(
            title: const Text('离开期间的 AI 摘要'),
            trailing: IconButton(
              tooltip: '关闭摘要',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(_text),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text('点生成后，站点会用离开期间的群消息生成摘要。结果仅你可见。'),
          ),
          if (_status case final status?)
            Padding(padding: const EdgeInsets.all(8), child: Text(status)),
          FutureBuilder(
            future: _available,
            builder: (context, state) {
              if (state.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: JinhuanLoadingPill(text: '读取中'),
                );
              }
              if (state.hasError) {
                return TextButton(
                  onPressed: () => setState(
                    () => _available = ref
                        .read(jinhuanApiClientProvider)
                        .chatAiSummaryAvailable(),
                  ),
                  child: const Text('读取功能状态失败，重试'),
                );
              }
              if (state.data != true) {
                return const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('站点暂未开放 AI 摘要'),
                );
              }
              return _active != null
                  ? TextButton(
                      onPressed: () => _active?.cancel(),
                      child: const Text('停止'),
                    )
                  : FilledButton(
                      onPressed: _generate,
                      child: const Text('生成摘要'),
                    );
            },
          ),
        ],
      ),
    ),
  );
}
