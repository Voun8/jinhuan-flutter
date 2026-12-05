import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/data/models/user_model.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:jinhuan_app/features/chat/chat_special_message.dart';
import 'package:jinhuan_app/features/draw/draw_data.dart';
import 'package:jinhuan_app/features/draw/draw_screen.dart';

const _basic = {'id': 'mix-basic', 'name': '全明星基础包', 'price': 200, 'count': 1};
const _card = {
  'id': '0123456789abcdef',
  'name': '尽欢测试卡',
  'theme': 'jinhuan',
  'theme_name': '尽欢群像',
  'rarity': 'SSR',
  'score': 96,
  'stats': [92, 97, 98, 88, 95, 94],
  'form_label': '群聊传说',
};
const _catalog = {
  'packs': [_basic],
  'themes': [
    {'key': 'jinhuan', 'name': '尽欢群像'},
  ],
  'rarities': ['N', 'SSR'],
};

class _LoggedIn extends SessionNotifier {
  @override
  SessionState build() => const SessionState(
    currentUser: JinhuanUser(id: 15, username: 'tester', name: '测试'),
    isLoggedIn: true,
  );
}

Future<void> _pumpDraw(
  WidgetTester tester,
  InterceptorSendCallback onRequest, {
  String? cardId,
  ThemeData? theme,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final dio = Dio();
  final api = JinhuanApiClient(
    baseUrl: 'https://52dmeme.com',
    sessionCookie: 'sid=test',
    dio: dio,
  );
  dio.interceptors.add(InterceptorsWrapper(onRequest: onRequest));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_LoggedIn.new),
        jinhuanApiClientProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        theme: theme ?? JinhuanTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => DrawScreen.open(context, cardId: cardId),
                child: const Text('进入抽卡'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('进入抽卡'));
  await tester.pumpAndSettle();
}

void _respond(
  RequestInterceptorHandler handler,
  RequestOptions request,
  Map<String, Object?> body,
) => handler.resolve(
  Response(requestOptions: request, statusCode: 200, data: body),
);

void main() {
  testWidgets('confirms opening and reuses the request ID after a timeout', (
    tester,
  ) async {
    final attempts = <RequestOptions>[];
    await _pumpDraw(tester, (request, handler) {
      switch (request.path) {
        case '/api/draw/catalog':
          _respond(handler, request, _catalog);
        case '/api/draw/home':
          _respond(handler, request, {
            'player': {
              'level': 1,
              'free_packs': attempts.isEmpty ? 1 : 0,
              'balance': 600,
            },
            'inventory': {},
          });
        case '/api/draw/open':
          attempts.add(request);
          if (attempts.length == 1) {
            handler.reject(
              DioException(
                requestOptions: request,
                type: DioExceptionType.receiveTimeout,
              ),
            );
          } else {
            _respond(handler, request, {
              'cards': [
                _card,
                {..._card, 'id': '0123456789abcde0', 'name': '第二张卡'},
              ],
              'duplicate_request': true,
            });
          }
        case '/api/farm/wallet':
          _respond(handler, request, {'balance': 600});
        default:
          fail('Unexpected request ${request.path}');
      }
    });

    expect(
      ModalRoute.of(tester.element(find.byType(DrawScreen))),
      isA<PageRoute<void>>(),
    );
    expect(tester.getSize(find.byType(DrawScreen)).width, 390);
    await tester.tap(find.text('免费开包'));
    await tester.pumpAndSettle();
    expect(attempts, isEmpty);
    expect(find.textContaining('优先使用免费次数'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(attempts, isEmpty);

    await tester.tap(find.text('免费开包'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(attempts, hasLength(1));
    expect(attempts.single.headers['Cookie'], 'sid=test');
    expect(attempts.single.headers['Origin'], 'https://52dmeme.com');
    expect(attempts.single.data, containsPair('use_free', true));

    await tester.tap(find.text('重试开包'));
    await tester.pumpAndSettle();
    expect(attempts, hasLength(2));
    expect(attempts.last.data, attempts.first.data);
    expect(find.text('尽欢测试卡').hitTestable(), findsOneWidget);
    await tester.tap(find.text('下一张'));
    await tester.pumpAndSettle();
    expect(find.text('第二张卡').hitTestable(), findsOneWidget);
  });

  testWidgets('buys a shelf pack and applies server-side collection filters', (
    tester,
  ) async {
    final buys = <RequestOptions>[];
    final collectionReads = <RequestOptions>[];
    await _pumpDraw(tester, (request, handler) {
      switch (request.path) {
        case '/api/draw/catalog':
          _respond(handler, request, _catalog);
        case '/api/draw/home':
          _respond(handler, request, {
            'player': {'level': 3, 'free_packs': 0, 'balance': 900},
          });
        case '/api/draw/market':
          _respond(handler, request, {
            'balance': buys.isEmpty ? 900 : 450,
            'shelf': {
              'slots': [
                {
                  'slot_idx': 0,
                  'pack': {
                    ..._basic,
                    'id': 'theme-jinhuan',
                    'name': '尽欢群像包',
                    'price': 450,
                  },
                  'bought': buys.isNotEmpty,
                },
              ],
            },
          });
        case '/api/draw/market/buy':
          buys.add(request);
          _respond(handler, request, {
            'balance': 450,
            'inventory': {'theme-jinhuan': 1},
          });
        case '/api/draw/collection':
          collectionReads.add(request);
          _respond(handler, request, {
            'cards': [_card],
          });
        case '/api/farm/wallet':
          _respond(handler, request, {'balance': 450});
        default:
          fail('Unexpected request ${request.path}');
      }
    });
    await tester.tap(find.text('集市'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '450 D 币'));
    await tester.pumpAndSettle();
    expect(buys, isEmpty);
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(buys.single.data, {
      'pack_id': 'theme-jinhuan',
      'market_slot_idx': 0,
    });
    expect(find.text('已购买'), findsOneWidget);
    expect(find.text('余额 450 D 币'), findsOneWidget);

    await tester.tap(find.text('图鉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('只看收藏'));
    await tester.pumpAndSettle();
    expect(collectionReads.last.queryParameters, {'fav': '1'});
    expect(find.text('尽欢测试卡'), findsOneWidget);
  });

  testWidgets('opens a group share as native card details', (tester) async {
    await _pumpDraw(tester, (request, handler) {
      switch (request.path) {
        case '/api/draw/catalog':
          _respond(handler, request, _catalog);
        case '/api/draw/cards/0123456789abcdef':
          _respond(handler, request, {'card': _card, 'holder': null});
        default:
          fail('Unexpected request ${request.path}');
      }
    }, cardId: _card['id'] as String);
    expect(find.text('卡牌详情'), findsOneWidget);
    expect(find.text('尽欢测试卡'), findsOneWidget);
    expect(find.text('收藏卡牌'), findsNothing);
  });

  test('native card shares round trip through the chat parser', () {
    final card = DrawCard({..._card, 'name': List.filled(70, '🐟').join()});
    final share = ChatDrawShare.parse(card.shareBody());
    expect(share?.id, card.id);
    expect(share?.talents, '抽一下典藏');
    expect(share?.headline.length, lessThanOrEqualTo(120));
  });

  testWidgets('follows dark theme and renders reveal FX across full screen', (
    tester,
  ) async {
    await _pumpDraw(tester, (request, handler) {
      switch (request.path) {
        case '/api/draw/catalog':
          _respond(handler, request, _catalog);
        case '/api/draw/home':
          _respond(handler, request, {
            'player': {'level': 2, 'free_packs': 1, 'balance': 500},
            'inventory': {},
          });
        case '/api/draw/open':
          _respond(handler, request, {
            'cards': [_card],
          });
        case '/api/farm/wallet':
          _respond(handler, request, {'balance': 500});
        default:
          fail('Unexpected request ${request.path}');
      }
    }, theme: JinhuanTheme.dark);

    // Verify Draw workspace inherits dark theme instead of forcing white
    final innerScaffoldCtx = tester.element(find.text('礼物码'));
    expect(Theme.of(innerScaffoldCtx).brightness, Brightness.dark);
    expect(innerScaffoldCtx.jinhuan.isDark, isTrue);

    // Open pack and verify ceremony FX canvas & stage span 100% screen width (390px)
    await tester.tap(find.text('免费开包'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pump(const Duration(milliseconds: 300));

    final canvasSize = tester.getSize(
      find.byKey(const ValueKey('draw-ceremony-canvas')),
    );
    final stageSize = tester.getSize(
      find.byKey(const ValueKey('draw-reveal-stage')),
    );
    expect(canvasSize, const Size(390, 844));
    expect(stageSize.width, 390);
    await tester.pumpAndSettle();
  });
}
