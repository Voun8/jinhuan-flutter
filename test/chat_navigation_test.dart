import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/widgets/bubble_skin_box.dart';
import 'package:jinhuan_app/data/models/chat_model.dart';
import 'package:jinhuan_app/data/models/user_model.dart';
import 'package:jinhuan_app/data/repositories/chat_repository.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:jinhuan_app/features/chat/chat_hub_screen.dart';
import 'package:jinhuan_app/features/chat/chat_room_screen.dart';

const _me = JinhuanUser(id: 3, username: 'me', name: '我');
const _sender = JinhuanUser(id: 4, username: 'sender', name: '群友');

class _Session extends SessionNotifier {
  @override
  SessionState build() =>
      const SessionState(currentUser: _me, isLoggedIn: true);
}

class _ChatApi extends JinhuanApiClient {
  _ChatApi() : super(baseUrl: 'https://52dmeme.com');

  final reads = <int>[];
  final aroundRequests = <int?>[];

  @override
  Future<List<ChatGroup>> getChatGroups() async => const [
    ChatGroup(id: 1, name: '测试群', unread: 69, lastRead: 11, latestId: 80),
  ];

  @override
  Future<List<DmThread>> getDmThreads() async => [];

  @override
  Stream<List<ChatGroup>> watchGroupsRealtime() => const Stream.empty();

  @override
  Future<void> markGroupRead(
    int groupId,
    int messageId, {
    int? readerId,
  }) async {
    expect(readerId, _me.id);
    reads.add(messageId);
  }

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    aroundRequests.add(around);
    final (first, last) = switch ((around, after, before)) {
      (final int anchor, _, _) when anchor < 31 => (1, 32),
      (_, 32, _) => (33, 50),
      (_, 50, _) => (51, 80),
      (_, _, 61) => (41, 60),
      (_, 80, _) => (81, 80),
      _ => (61, 80),
    };
    return ChatMessagesPage(
      items: [
        for (int id = first; id <= last; id++)
          ChatMessage(
            id: id,
            floor: id,
            groupId: groupId,
            body: id == 80
                ? '[quote="群友, msg:11"]\n被引用的正文\n[/quote]\n消息 80'
                : id % 4 == 0 && id < 79
                ? '消息 $id\n${'很长的内容\n' * 6}'
                : '消息 $id',
            createdAt: DateTime.utc(2026, 12, 3),
            sender: _sender,
            replyTo: id == 80
                ? const ChatReplyPreview(
                    id: 11,
                    username: 'sender',
                    name: '群友',
                    text: '较早的消息',
                  )
                : null,
          ),
      ],
      total: 80,
      lastRead: 11,
      more: after != null ? last < 80 : first > 1,
      moreAfter: around != null && last < 80,
    );
  }
}

class _LiveChatApi extends _ChatApi {
  final updates = StreamController<ChatRealtimeUpdate>();
  final afterRequests = <int>[];
  final subscriptions = <ChatRealtimeCursor>[];

  @override
  Future<List<ChatGroup>> getChatGroups() async => const [
    ChatGroup(id: 1, name: '测试群'),
  ];

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    if (after != null) afterRequests.add(after);
    return ChatMessagesPage(
      items: after == 101 ? [_message(102)] : [],
      lastRead: 0,
      realtimeCursor: (cursor: 50, generation: 'current'),
    );
  }

  @override
  Stream<ChatRealtimeUpdate> watchGroupRealtime(
    int groupId,
    ChatRealtimeCursor position,
  ) {
    subscriptions.add(position);
    return updates.stream;
  }
}

class _ChatMediaApi extends _ChatApi {
  @override
  Future<List<ChatGroup>> getChatGroups() async => const [
    ChatGroup(id: 1, name: '测试群'),
  ];

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => ChatMessagesPage(
    items: [
      _message(101).copyWith(body: '', imageUrl: '/img/first.png'),
      _message(102).copyWith(body: '图片说明', imageUrl: '/img/second.png'),
    ],
    lastRead: 102,
  );
}

class _InboxChatApi extends _ChatApi {
  final updates = StreamController<List<ChatGroup>>();
  final initialGroups = Completer<List<ChatGroup>>();
  int groupRequests = 0;

  @override
  Future<List<ChatGroup>> getChatGroups() {
    groupRequests++;
    if (groupRequests == 1) return initialGroups.future;
    return Future.value([
      const ChatGroup(
        id: 1,
        name: '测试群',
        latestId: 102,
        latestText: '补到的新消息',
        lastRead: 101,
        unread: 1,
      ),
    ]);
  }

  @override
  Stream<List<ChatGroup>> watchGroupsRealtime() => updates.stream;

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => ChatMessagesPage(items: [_message(101)], lastRead: 100);
}

ChatMessage _message(int id) => ChatMessage(
  id: id,
  floor: id - 100,
  groupId: 1,
  body: '实时消息 $id',
  createdAt: DateTime.utc(2026, 12, 3),
  sender: _sender,
);

Future<ProviderContainer> _pumpRoom(
  WidgetTester tester,
  _ChatApi api, {
  bool settle = true,
  GlobalKey? capture,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer(
    overrides: [
      sessionProvider.overrideWith(_Session.new),
      jinhuanApiClientProvider.overrideWithValue(api),
    ],
  );
  addTearDown(container.dispose);
  container.read(chatProvider);
  await tester.pump();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: JinhuanTheme.light,
        home: capture == null
            ? const ChatRoomScreen(groupId: 1)
            : RepaintBoundary(
                key: capture,
                child: const ChatRoomScreen(groupId: 1),
              ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets(
    'keeps the same chat background when scrolling away from latest',
    (tester) async {
      final capture = GlobalKey();
      final container = await _pumpRoom(tester, _ChatApi(), capture: capture);
      final latest = find.textContaining('回到最新');
      expect(latest, findsOneWidget);
      await tester.tap(latest);
      await tester.pumpAndSettle();
      expect(latest, findsNothing);

      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final list = find.byType(SuperListView);
      final viewport = tester.getRect(list);
      final sample = boundary.globalToLocal(
        Offset(viewport.right - 3, viewport.center.dy),
      );
      Future<int?> background() => tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final pixels = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return pixels!.getUint32(
            (sample.dy.floor() * image.width + sample.dx.floor()) * 4,
          );
        } finally {
          image.dispose();
        }
      });
      final bg = JinhuanPalette.light.bg.toARGB32();
      final rgba = ((bg & 0xffffff) << 8) | (bg >> 24);
      expect(await background(), rgba);

      await tester.drag(list, const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(latest, findsOneWidget);
      expect(await background(), rgba);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('shows photos outside bubbles and swipes across messages', (
    tester,
  ) async {
    final container = await _pumpRoom(tester, _ChatMediaApi());
    final first = find.byKey(
      const ValueKey<(int, int, String?, String?)>((
        101,
        0,
        '/img/first.png',
        null,
      )),
    );
    final second = find.byKey(
      const ValueKey<(int, int, String?, String?)>((
        102,
        0,
        '/img/second.png',
        null,
      )),
    );
    expect(first.hitTestable(), findsOneWidget);
    expect(second.hitTestable(), findsOneWidget);
    expect(find.byType(BubbleSkinBox), findsOneWidget);
    expect(
      find.ancestor(of: second, matching: find.byType(BubbleSkinBox)),
      findsNothing,
    );

    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pumpAndSettle();
    expect(first.hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('first visible chat frame is anchored to unread messages', (
    tester,
  ) async {
    final api = _ChatApi();
    final container = await _pumpRoom(tester, api, settle: false);
    final visibleMessages = find
        .textContaining(RegExp(r'^消息 \d+'))
        .hitTestable();
    for (
      var frame = 0;
      frame < 12 && visibleMessages.evaluate().isEmpty;
      frame++
    ) {
      expect(api.reads, isEmpty);
      expect(find.text('群里还很安静'), findsNothing);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('消息 13').hitTestable(), findsOneWidget);
    expect(find.text('消息 1').hitTestable(), findsNothing);
    expect(api.reads, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('anchors unread, latest and quote return to visible rows', (
    tester,
  ) async {
    final api = _ChatApi();
    final container = await _pumpRoom(tester, api);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(api.aroundRequests, [11]);
    expect(api.reads.last, inInclusiveRange(12, 22));
    expect(container.read(chatProvider).groups.single.unread, lessThan(69));

    await tester.tap(find.textContaining('回到最新'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    final latest = find.text('消息 80').hitTestable();
    expect(latest, findsOneWidget);
    expect(api.reads.last, 80);
    final latestPosition = tester.getTopLeft(latest);

    expect(container.read(chatProvider).groups.single.unread, 0);
    expect(find.text('未读起点'), findsNothing);
    expect(find.textContaining('条未读'), findsNothing);

    expect(find.text('较早的消息').hitTestable(), findsOneWidget);
    expect(find.textContaining('[quote'), findsNothing);
    expect(find.text('群友：').hitTestable(), findsOneWidget);
    await tester.tap(find.text('被引用的正文').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('消息 11').hitTestable(), findsOneWidget);
    await tester.tap(find.text('回到当前聊天'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(latest).dy, closeTo(latestPosition.dy, 1));
    await tester.tap(find.text('较早的消息').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('消息 11').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets(
    'displays live messages in an empty room and catches up on close',
    (tester) async {
      final api = _LiveChatApi();
      final container = await _pumpRoom(tester, api);
      expect(api.subscriptions, [(cursor: 50, generation: 'current')]);
      expect(find.text('群里还很安静'), findsOneWidget);

      api.updates.add(const ChatRealtimeUpdate(cursor: 50, ready: true));
      api.updates.add(ChatRealtimeUpdate(cursor: 51, items: [_message(101)]));
      await tester.pumpAndSettle();
      expect(find.text('实时消息 101').hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(api.afterRequests, isEmpty);
      expect(container.read(chatProvider).groups.single.lastRead, 101);

      unawaited(api.updates.close());
      await tester.pumpAndSettle();
      expect(api.afterRequests, [101]);
      expect(find.text('实时消息 102').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('updates the group list live and reports reads on quick back', (
    tester,
  ) async {
    final api = _InboxChatApi();
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Session.new),
          jinhuanApiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          navigatorKey: nav,
          theme: JinhuanTheme.light,
          home: const ChatHubScreen(),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatHubScreen)),
    );
    const pushedGroup = ChatGroup(
      id: 1,
      name: '测试群',
      latestId: 101,
      latestText: '推送的新消息',
      lastRead: 100,
      unread: 1,
    );
    api.updates.add([pushedGroup]);
    api.initialGroups.complete([
      const ChatGroup(id: 1, name: '测试群', latestText: '旧消息'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('推送的新消息'), findsOneWidget);
    expect(find.text('旧消息'), findsNothing);
    expect(container.read(chatProvider).totalGroupUnread, 1);

    await tester.tap(find.text('测试群'));
    await tester.pump();
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('实时消息 101'), findsOneWidget);
    expect(find.text('以下是新消息（1 条未读）'), findsOneWidget);
    expect(api.reads, isEmpty);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(api.reads, [101]);
    expect(container.read(chatProvider).totalGroupUnread, 0);
    api.updates.add([pushedGroup]);
    await tester.pumpAndSettle();
    expect(container.read(chatProvider).totalGroupUnread, 0);

    unawaited(api.updates.close());
    await tester.pumpAndSettle();
    expect(api.groupRequests, 2);
    expect(find.text('补到的新消息'), findsOneWidget);
    expect(container.read(chatProvider).totalGroupUnread, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
