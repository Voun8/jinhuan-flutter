import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';

void main() {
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
      final groups = await api.watchGroupsRealtime().first.timeout(
        const Duration(seconds: 5),
      );
      expect(await socketRequest.future, (
        '/api/chat/ws',
        origin,
        'sid=sample',
      ));
      expect(await subscribed.future, {'type': 'inbox'});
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
