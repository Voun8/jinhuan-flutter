import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';

void main() {
  test(
    'uses negotiated RPC and replays an interrupted send with the same ID',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final origin = 'http://127.0.0.1:${server.port}';
      final sent = Completer<Map<String, dynamic>>();
      final history = Completer<String>();
      final replay = Completer<(String, String?, String?, String?, Object?)>();
      server.listen((request) async {
        if (request.uri.path == '/api/chat/ws') {
          final socket = await WebSocketTransformer.upgrade(request);
          socket.add(
            jsonEncode({'type': 'rpc_ready', 'version': 1, 'user_id': 5}),
          );
          socket.listen((event) {
            final frame = jsonDecode(event as String) as Map<String, dynamic>;
            if (frame['type'] == 'inbox') {
              socket.add(
                jsonEncode({
                  'type': 'inbox',
                  'data': {'groups': []},
                }),
              );
            } else if (frame['method'] == 'GET') {
              history.complete(frame['path'] as String);
              socket.add(
                jsonEncode({
                  'type': 'rpc_result',
                  'id': frame['id'],
                  'status': 200,
                  'data': {
                    'items': [
                      {'id': 11, 'body': '历史消息'},
                    ],
                  },
                }),
              );
            } else {
              sent.complete(frame);
              unawaited(socket.close());
            }
          });
        } else if (request.uri.path == '/api/chat-rpc/v1') {
          replay.complete((
            request.uri.queryParameters['path']!,
            request.headers.value('x-jinhuan-chat-command'),
            request.headers.value('x-jinhuan-chat-user'),
            request.headers.value('origin'),
            jsonDecode(await utf8.decoder.bind(request).join()),
          ));
          request.response.headers
            ..contentType = ContentType.json
            ..set('x-jinhuan-chat-replay', '1');
          request.response.write(
            jsonEncode({
              'message': {'id': 12, 'body': '新消息'},
            }),
          );
          await request.response.close();
        } else {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
        }
      });
      final api = JinhuanApiClient(
        baseUrl: origin,
        sessionCookie: 'sid=sample',
      );
      final ready = Completer<void>();
      final subscription = api.watchGroupsRealtime(userId: 5).listen((_) {
        ready.complete();
      });
      addTearDown(subscription.cancel);
      await ready.future.timeout(const Duration(seconds: 5));

      final page = await api.getGroupMessagesPage(7, before: 12);
      expect(
        await history.future,
        '/chat/groups/7/messages?before=12&include_total=1',
      );
      expect(page.items.single.body, '历史消息');
      final message = await api.sendGroupMessage(7, body: '新消息');
      final frame = await sent.future;
      final command = frame['command'] as String;
      expect(command, matches(r'^[a-zA-Z0-9_-]{16,80}$'));
      expect(frame['path'], '/chat/groups/7/messages');
      final (path, replayCommand, userId, replayOrigin, replayBody) =
          await replay.future;
      expect((path, replayCommand, userId, replayOrigin), (
        '/chat/groups/7/messages',
        command,
        '5',
        origin,
      ));
      expect(replayBody, frame['body']);
      expect(frame['body'], {'body': '新消息', 'command_id': command});
      expect(message?.id, 12);
    },
  );

  test(
    'subscribes to the inbox with the session and parses group previews',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final origin = 'http://127.0.0.1:${server.port}';
      final subscribed = Completer<Object?>();
      final socketRequest = Completer<(String, String?, String?)>();
      server.listen((request) async {
        socketRequest.complete((
          request.uri.path,
          request.headers.value('Origin'),
          request.headers.value(HttpHeaders.cookieHeader),
        ));
        final socket = await WebSocketTransformer.upgrade(request);
        socket.listen((event) {
          subscribed.complete(jsonDecode(event as String));
          socket.add(
            jsonEncode({
              'type': 'inbox',
              'data': {
                'can_manage': true,
                'dm_unread': 4,
                'groups': [
                  {
                    'id': 7,
                    'name': '测试群',
                    'unread': 13,
                    'last_read': 21,
                    'latest': {'id': 35, 'text': '新消息', 'at': 1796263200},
                  },
                ],
              },
            }),
          );
        });
      });

      final api = JinhuanApiClient(
        baseUrl: origin,
        sessionCookie: 'sid=sample',
      );
      final inbox = await api
          .watchGroupsRealtime(userId: 5)
          .first
          .timeout(const Duration(seconds: 5));
      expect(await socketRequest.future, (
        '/api/chat/ws',
        origin,
        'sid=sample',
      ));
      expect(await subscribed.future, {'type': 'inbox'});
      expect(inbox.canManage, true);
      expect(inbox.dmUnread, 4);
      final groups = inbox.groups;
      expect(groups.single.latestId, 35);
      expect(groups.single.latestText, '新消息');
      expect(groups.single.lastRead, 21);
      expect(groups.single.unread, 13);
    },
  );

  test(
    'subscribes with the session and hydrates the notified messages',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final origin = 'http://127.0.0.1:${server.port}';
      final subscribed = Completer<Map<String, dynamic>>();
      final fetched = Completer<Uri>();
      final socketRequest = Completer<(String?, String?)>();
      server.listen((request) async {
        final cookie = request.headers.value(HttpHeaders.cookieHeader);
        if (request.uri.path == '/api/chat/ws') {
          socketRequest.complete((request.headers.value('Origin'), cookie));
          final socket = await WebSocketTransformer.upgrade(request);
          socket.listen((event) {
            subscribed.complete(
              jsonDecode(event as String) as Map<String, dynamic>,
            );
            for (final frame in [
              {'type': 'ready', 'cursor': 10},
              {
                'type': 'notify',
                'from': 10,
                'cursor': 11,
                'state_cursor': 11,
                'item_ids': [21],
                'changed_ids': [20],
              },
            ]) {
              socket.add(jsonEncode({'group': 7, 'subscription': 1, ...frame}));
            }
          });
        } else if (request.uri.path == '/api/chat/groups/7/realtime-messages' &&
            cookie == 'sid=sample') {
          fetched.complete(request.uri);
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'items': [
                {'id': 20, 'group_id': 7, 'body': '已更新'},
                {'id': 21, 'group_id': 7, 'body': '新消息'},
              ],
            }),
          );
          await request.response.close();
        } else {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
        }
      });

      final api = JinhuanApiClient(
        baseUrl: origin,
        sessionCookie: 'sid=sample',
      );
      final update = await api
          .watchGroupRealtime(7, (cursor: 10, generation: 'test'))
          .firstWhere((update) => update.items.isNotEmpty)
          .timeout(const Duration(seconds: 5));
      expect(await socketRequest.future, (origin, 'sid=sample'));
      expect(await subscribed.future, {
        'type': 'subscribe',
        'group': 7,
        'cursor': 10,
        'subscription': 1,
        'mode': 'live',
        'generation': 'test',
      });
      expect((await fetched.future).queryParameters, {
        'ids': '21,20',
        'generation': 'test',
      });
      expect(update.items.single.body, '新消息');
      expect(update.changed.single.body, '已更新');
    },
  );
}
