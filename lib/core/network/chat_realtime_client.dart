import 'dart:async';
import 'dart:convert';

import '../../data/models/chat_model.dart';
import 'chat_web_socket.dart' if (dart.library.io) 'chat_web_socket_io.dart';

const _timeout = Duration(seconds: 10);

Stream<List<ChatGroup>> watchChatInbox({
  required Uri uri,
  required Map<String, String> headers,
}) async* {
  final socket = openChatSocket(uri, headers);
  var receivedSnapshot = false;
  try {
    await socket.ready.timeout(_timeout);
    socket.sink.add(jsonEncode({'type': 'inbox'}));
    await for (final event in socket.stream.timeout(
      _timeout,
      onTimeout: (sink) {
        if (!receivedSnapshot) {
          sink.addError(TimeoutException('群列表订阅超时', _timeout));
        }
      },
    )) {
      final frame = _decodeFrame(event);
      if (frame?['type'] == 'inbox_revoked') return;
      if (frame?['type'] != 'inbox') continue;
      final data = frame?['data'];
      if (data is! Map<String, dynamic> || data['groups'] is! List) continue;
      receivedSnapshot = true;
      yield ChatGroup.listFromJson(data['groups']);
    }
  } finally {
    unawaited(socket.sink.close());
  }
}

Stream<ChatRealtimeUpdate> watchChatGroup({
  required Uri uri,
  required Map<String, String> headers,
  required int groupId,
  required ChatRealtimeCursor position,
  required Future<List<ChatMessage>> Function(List<int> ids, String generation)
  fetchMessages,
}) async* {
  final socket = openChatSocket(uri, headers);
  var cursor = position.cursor;
  var ready = false;
  try {
    await socket.ready.timeout(_timeout);
    socket.sink.add(
      jsonEncode({
        'type': 'subscribe',
        'group': groupId,
        'cursor': cursor,
        'subscription': 1,
        'mode': 'live',
        'generation': ?position.generation,
      }),
    );
    final frames = socket.stream.timeout(
      _timeout,
      onTimeout: (sink) {
        if (!ready) sink.addError(TimeoutException('群聊订阅超时', _timeout));
      },
    );
    await for (final event in frames) {
      final frame = _decodeFrame(event);
      if (frame == null ||
          frame['group'] != groupId ||
          frame['subscription'] != 1) {
        continue;
      }
      final type = frame['type'];
      if (type == 'reset' || type == 'disabled' || type == 'revoked') return;
      final next = frame['cursor'];
      final now = frame['now'];
      if (type == 'ready') {
        if (next != cursor) return;
        ready = true;
        yield ChatRealtimeUpdate(
          cursor: cursor,
          now: now is int ? now : null,
          ready: true,
        );
        continue;
      }
      if (type != 'notify' && type != 'batch') continue;
      if (next is! int || next < 0) return;
      if (next <= cursor) continue;
      if (frame['from'] != cursor) return;

      final List<ChatMessage> items;
      final List<ChatMessage> changed;
      if (type == 'notify') {
        final itemIds = frame['item_ids'];
        final changedIds = frame['changed_ids'];
        final generation = position.generation;
        final stateCursor = frame['state_cursor'];
        if (itemIds is! List ||
            changedIds is! List ||
            generation == null ||
            stateCursor is! int ||
            stateCursor < next) {
          return;
        }
        final rawIds = [...itemIds, ...changedIds];
        final ids = rawIds.whereType<int>().toList();
        if (ids.length != rawIds.length ||
            ids.length > 32 ||
            ids.any((id) => id <= 0) ||
            ids.toSet().length != ids.length) {
          return;
        }
        final fetched = ids.isEmpty
            ? const <ChatMessage>[]
            : await fetchMessages(ids, generation).timeout(_timeout);
        final byId = {for (final message in fetched) message.id: message};
        if (fetched.length != ids.length ||
            ids.any((id) => byId[id]?.groupId != groupId)) {
          return;
        }
        items = [for (final id in itemIds) byId[id]!];
        changed = [for (final id in changedIds) byId[id]!];
      } else {
        if (frame['items'] is! List || frame['changed'] is! List) return;
        items = ChatMessage.listFromJson(frame['items']);
        changed = ChatMessage.listFromJson(frame['changed']);
      }
      cursor = next;
      yield ChatRealtimeUpdate(
        cursor: cursor,
        now: (frame['state_cursor'] ?? next) == next && now is int ? now : null,
        ready: ready,
        items: items,
        changed: changed,
      );
    }
  } finally {
    unawaited(socket.sink.close());
  }
}

Map<String, dynamic>? _decodeFrame(Object? event) {
  if (event is! String) return null;
  try {
    final data = jsonDecode(event);
    return data is Map<String, dynamic> ? data : null;
  } on FormatException {
    return null;
  }
}
