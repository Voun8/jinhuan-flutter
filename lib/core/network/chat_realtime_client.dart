import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../data/models/chat_model.dart';
import 'chat_web_socket.dart' if (dart.library.io) 'chat_web_socket_io.dart';

const _timeout = Duration(seconds: 10);

typedef ChatRpcResult = ({int status, Object? data});

class ChatRpcFallback implements Exception {
  const ChatRpcFallback({required this.dispatched});

  final bool dispatched;
}

class ChatInboxConnection {
  ChatInboxConnection({
    required Uri uri,
    required Map<String, String> headers,
    required this.userId,
    required this.onSessionChanged,
  }) {
    _socket = openChatSocket(uri, headers);
    _inbox.onListen = () => unawaited(_start());
    _inbox.onCancel = close;
  }

  final int userId;
  final void Function() onSessionChanged;
  final _inbox = StreamController<ChatGroupListing>();
  final _pending = <int, Completer<ChatRpcResult>>{};
  late final WebSocketChannel _socket;
  StreamSubscription<Object?>? _frames;
  Timer? _snapshotTimer;
  bool _closed = false;
  bool _rpcReady = false;
  int _nextId = 0;

  Stream<ChatGroupListing> get snapshots => _inbox.stream;
  bool get acceptsRequests => _rpcReady && !_closed;

  Future<void> _start() async {
    _frames = _socket.stream.listen(
      _receive,
      onError: (Object error) {
        if (!_closed) _inbox.addError(error);
        close();
      },
      onDone: close,
    );
    try {
      await _socket.ready.timeout(_timeout);
      if (_closed) return;
      _socket.sink.add(jsonEncode({'type': 'inbox'}));
      _snapshotTimer = Timer(_timeout, () {
        _inbox.addError(TimeoutException('群列表订阅超时', _timeout));
        close();
      });
    } catch (error) {
      if (!_closed) _inbox.addError(error);
      close();
    }
  }

  Future<ChatRpcResult> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? command,
  }) async {
    if (!acceptsRequests || _pending.length >= 8 || path.length > 4096) {
      throw const ChatRpcFallback(dispatched: false);
    }
    final id = ++_nextId;
    final payload = jsonEncode({
      'type': 'rpc_request',
      'id': id,
      'method': method,
      'path': path,
      'body': ?body,
      'command': ?command,
    });
    if (utf8.encode(path).length > 4096 ||
        utf8.encode(payload).length > 32768) {
      throw const ChatRpcFallback(dispatched: false);
    }
    final pending = _pending[id] = Completer<ChatRpcResult>();
    try {
      _socket.sink.add(payload);
      return await pending.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => throw const ChatRpcFallback(dispatched: true),
      );
    } finally {
      _pending.remove(id);
    }
  }

  void _receive(Object? event) {
    if (_closed) return;
    final frame = _decodeFrame(event);
    if (frame == null) return;
    final data = frame['data'];
    final code = data is Map<String, dynamic> ? data['code'] : null;
    final status = frame['status'];
    switch (frame['type']) {
      case 'rpc_ready':
        if (frame['version'] != 1) return;
        if (frame['user_id'] != userId) {
          onSessionChanged();
          close();
        } else {
          _rpcReady = true;
        }
      case 'inbox_revoked':
        onSessionChanged();
        close();
      case 'inbox':
        if (data is! Map<String, dynamic> || data['groups'] is! List) return;
        _snapshotTimer?.cancel();
        _inbox.add(ChatGroupListing.fromJson(data));
      case 'rpc_unavailable':
        _pending
            .remove(frame['id'])
            ?.completeError(const ChatRpcFallback(dispatched: false));
      case 'rpc_result':
        if (status == 401 && code == 'chat_rpc_session_changed') {
          onSessionChanged();
          close();
          return;
        }
        if (status is! int ||
            status < 200 ||
            status > 599 ||
            !frame.containsKey('data')) {
          return;
        }
        final pending = _pending.remove(frame['id']);
        if (status == 502 && code == 'chat_rpc_result_unavailable') {
          pending?.completeError(const ChatRpcFallback(dispatched: true));
        } else {
          pending?.complete((status: status, data: data));
        }
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _snapshotTimer?.cancel();
    for (final request in _pending.values) {
      request.completeError(const ChatRpcFallback(dispatched: true));
    }
    _pending.clear();
    unawaited(_frames?.cancel());
    unawaited(_socket.sink.close());
    unawaited(_inbox.close());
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
