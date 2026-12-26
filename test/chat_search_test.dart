import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/data/models/chat_model.dart';
import 'package:jinhuan_app/data/models/user_model.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:jinhuan_app/data/repositories/chat_repository.dart';
import 'package:jinhuan_app/features/chat/chat_room_screen.dart';
import 'package:jinhuan_app/features/chat/chat_search_screen.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_emoji_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session extends SessionNotifier {
  @override
  SessionState build() => const SessionState(
    currentUser: JinhuanUser(id: 3, username: 'me', name: '我'),
    isLoggedIn: true,
  );
}

class _Api extends JinhuanApiClient {
  _Api() : super(baseUrl: 'https://52dmeme.com');
  @override
  Future<ChatGroupListing> getChatGroups() async =>
      const ChatGroupListing([ChatGroup(id: 1, name: '测试群')]);
  @override
  Future<List<DmThread>> getDmThreads() async => [];
  @override
  Stream<ChatGroupListing> watchGroupsRealtime({required int userId}) =>
      const Stream.empty();
  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => const ChatMessagesPage(items: []);
}

ChatMessage _message(int id, [String? text]) => ChatMessage(
  id: id,
  groupId: 1,
  floor: id,
  body: text ?? '结果 $id',
  createdAt: DateTime.utc(2026, 12, 26),
  sender: const JinhuanUser(id: 4, username: 'sender', name: '群友'),
);

class _SearchApi extends _Api {
  final requests =
      <({String query, String username, bool images, int? before})>[];
  final gates = <String, Completer<ChatMessagesPage>>{};
  String? failQuery;
  @override
  Future<ChatMessagesPage> searchGroupMessages(
    int groupId, {
    String query = '',
    String username = '',
    bool imagesOnly = false,
    int? before,
  }) async {
    expect(groupId, 1);
    requests.add((
      query: query,
      username: username,
      images: imagesOnly,
      before: before,
    ));
    if (query == failQuery) {
      throw const JinhuanApiException(message: '你无权查看本群历史', statusCode: 403);
    }
    if (gates[query] case final gate?) return gate.future;
    return ChatMessagesPage(
      items: [if (before == null) _message(20), _message(10)],
      more: before == null,
    );
  }
}

class _RoomSearchApi extends _SearchApi {
  final around = <int?>[];
  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    this.around.add(around);
    return ChatMessagesPage(
      items: after != null
          ? []
          : [
              if (around == 20)
                _message(20, '历史原文 20')
              else
                _message(80, '当前消息 #话题'),
            ],
    );
  }

  @override
  Future<void> markGroupRead(
    int groupId,
    int messageId, {
    int? readerId,
  }) async {}
}

Future<void> _pumpSearch(
  WidgetTester tester,
  _SearchApi api, {
  String query = '',
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [jinhuanApiClientProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: JinhuanTheme.light,
        home: ChatSearchScreen(groupId: 1, initialQuery: query),
      ),
    ),
  );
  await tester.pump();
}

List<TextSpan> _interactiveSpans(WidgetTester tester) {
  final spans = <TextSpan>[];
  void visit(InlineSpan span) {
    if (span is TextSpan) {
      if (span.recognizer != null) spans.add(span);
      for (final child in span.children ?? <InlineSpan>[]) {
        visit(child);
      }
    }
  }

  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    visit(rich.text);
  }
  return spans;
}

void main() {
  testWidgets('group room exposes server history search', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Session.new),
          jinhuanApiClientProvider.overrideWithValue(_Api()),
        ],
        child: MaterialApp(
          theme: JinhuanTheme.light,
          home: const ChatRoomScreen(groupId: 1),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('搜索聊天记录'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test(
    'search API encodes web parameters and reads descending pages',
    () async {
      final seen = <RequestOptions>[];
      final dio = Dio();
      final api = JinhuanApiClient(
        baseUrl: 'https://test.invalid',
        sessionCookie: 'test-only',
        dio: dio,
      );
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            seen.add(options);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'items': [
                    {
                      'id': 123,
                      'group_id': 8,
                      'body': '#话题 & 特殊',
                      'floor': 9,
                      'created_at': 1798243200,
                      'user': {'id': 4, 'username': 'friend', 'name': '群友'},
                    },
                  ],
                  'more': true,
                },
              ),
            );
          },
        ),
      );
      final result = await api.searchGroupMessages(
        8,
        query: ' #话题 & 特殊 ',
        username: '@群友',
        imagesOnly: true,
        before: 999,
      );
      expect(seen.single.path, '/api/chat/groups/8/search');
      expect(seen.single.method, 'GET');
      expect(seen.single.queryParameters, {
        'q': '#话题 & 特殊',
        'user': '群友',
        'img': '1',
        'before': 999,
      });
      expect(seen.single.uri.fragment, isEmpty);
      expect(seen.single.headers['Cookie'], 'sid=test-only');
      expect(result.items.single.id, 123);
      expect(result.items.single.floor, 9);
      expect(result.more, isTrue);
      await api.searchGroupMessages(8);
      expect(seen, hasLength(1));
      for (final group in [0, -1, 9007199254740992]) {
        await expectLater(
          api.searchGroupMessages(group, query: 'x'),
          throwsA(isA<JinhuanApiException>()),
        );
      }
      await expectLater(
        api.searchGroupMessages(8, query: 'x' * 51),
        throwsA(isA<JinhuanApiException>()),
      );
      await expectLater(
        api.searchGroupMessages(8, username: 'x' * 41),
        throwsA(isA<JinhuanApiException>()),
      );
      await expectLater(
        api.searchGroupMessages(8, query: 'x', before: 0),
        throwsA(isA<JinhuanApiException>()),
      );
      expect(seen, hasLength(1));
    },
  );

  testWidgets('search filters sender and images, paginates and deduplicates', (
    tester,
  ) async {
    final api = _SearchApi();
    await _pumpSearch(tester, api, query: '#话题 @群友');
    expect(api.requests.single.query, '#话题');
    expect(api.requests.single.username, '群友');
    expect(find.text('结果 20'), findsOneWidget);
    await tester.tap(find.text('更多结果'));
    await tester.pump();
    expect(api.requests.last.before, 10);
    expect(find.text('结果 10'), findsOneWidget);
    expect(find.text('更多结果'), findsNothing);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(api.requests.last.images, isTrue);
    expect(api.requests.last.before, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('clearing during debounce rejects stale search responses', (
    tester,
  ) async {
    final api = _SearchApi();
    final gate = api.gates['旧词'] = Completer<ChatMessagesPage>();
    await _pumpSearch(tester, api, query: '旧词');
    await tester.enterText(find.byType(TextField), '新词');
    gate.complete(ChatMessagesPage(items: [_message(30, '旧查询结果')]));
    await tester.pump();
    expect(find.text('旧查询结果'), findsNothing);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.requests, hasLength(1));
    expect(find.text('旧查询结果'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('out-of-order queries preserve only newest results', (
    tester,
  ) async {
    final api = _SearchApi();
    final old = api.gates['旧词'] = Completer<ChatMessagesPage>();
    final current = api.gates['新词'] = Completer<ChatMessagesPage>();
    await _pumpSearch(tester, api, query: '旧词');
    await tester.enterText(find.byType(TextField), '新词');
    await tester.pump(const Duration(milliseconds: 310));
    current.complete(ChatMessagesPage(items: [_message(22, '新查询结果')]));
    await tester.pump();
    old.complete(ChatMessagesPage(items: [_message(21, '旧查询结果')]));
    await tester.pump();
    expect(find.text('新查询结果'), findsOneWidget);
    expect(find.text('旧查询结果'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('permission errors are visible and retry works', (tester) async {
    final api = _SearchApi()..failQuery = '受限';
    await _pumpSearch(tester, api, query: '受限');
    expect(find.text('你无权查看本群历史'), findsOneWidget);
    api.failQuery = null;
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(find.text('你无权查看本群历史'), findsNothing);
    expect(find.text('结果 20'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'hashtag renderer preserves URLs, punctuation and callback updates',
    (tester) async {
      final opened = <String>[];
      final links = <Uri>[];
      Widget body(ValueChanged<String> onTag) => MaterialApp(
        theme: JinhuanTheme.light,
        home: Scaffold(
          body: JinhuanReplyText(
            text: '讨论 #中文话题，#flutter-test！https://example.com/#fragment ##忽略 a#忽略 /#忽略 #第二个',
            stylePresets: false,
            onOpenHashtag: onTag,
            onOpenLink: links.add,
          ),
        ),
      );
      await tester.pumpWidget(body(opened.add));
      final spans = _interactiveSpans(tester);
      expect(spans.map((s) => s.text), [
        '#中文话题',
        '#flutter-test',
        'https://example.com/#fragment',
        '#第二个',
      ]);
      (spans.first.recognizer! as TapGestureRecognizer).onTap!();
      expect(opened, ['中文话题']);
      (spans[2].recognizer! as TapGestureRecognizer).onTap!();
      expect(links.single.fragment, 'fragment');
      await tester.pumpWidget(body((tag) => opened.add('更新:$tag')));
      (_interactiveSpans(tester).first.recognizer! as TapGestureRecognizer)
          .onTap!();
      expect(opened.last, '更新:中文话题');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'late response after closing search does not update disposed state',
    (tester) async {
      final api = _SearchApi();
      final gate = api.gates['关闭'] = Completer<ChatMessagesPage>();
      await _pumpSearch(tester, api, query: '关闭');
      await tester.pumpWidget(const SizedBox());
      gate.complete(ChatMessagesPage(items: [_message(30)]));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tapping a room hashtag searches server and opens result context',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _RoomSearchApi();
      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(_Session.new),
          jinhuanApiClientProvider.overrideWithValue(api),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: JinhuanTheme.light,
            home: const ChatRoomScreen(groupId: 1),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 200));
      final tag = _interactiveSpans(tester).singleWhere((s) => s.text == '#话题');
      (tag.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.requests.single.query, '#话题');
      expect(find.byType(ChatSearchScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chat-search-20')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.around, contains(20));
      expect(find.text('历史原文 20'), findsOneWidget);
      expect(container.read(chatProvider).messagesForGroup(1).single.id, 80);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      container.dispose();
    },
  );
}
