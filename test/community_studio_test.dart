import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_emoji_picker.dart';
import 'package:jinhuan_app/data/models/skin_model.dart';
import 'package:jinhuan_app/data/models/user_model.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:jinhuan_app/features/skins/skins_studio_screen.dart';

class _Session extends SessionNotifier {
  @override
  SessionState build() => SessionState(
    isLoggedIn: true,
    currentUser: const JinhuanUser(
      id: 4,
      name: '测试',
      username: 'member',
      deco: UserDeco(communityFrame: 'old-frame'),
    ),
    skinsCatalog: [
      CommunitySkinItem.fromJson({'id': 'old-suite'}),
    ],
  );
}

class _Api extends JinhuanApiClient {
  _Api() : super(baseUrl: 'https://example.org');
  final saved = <UserDeco>[];
  bool reject = false;
  @override
  Future<({bool all, Set<String> owned})> getCommunityBubbleRights() async =>
      (all: false, owned: <String>{});
  @override
  Future<List<CommunitySkinItem>> getCommunitySkins() async => [
    CommunitySkinItem.fromJson({
      'id': 'test-pack',
      'name': '新投稿',
      'components': {
        'title': {
          'styleCss': ':scope{font:0/0 sans-serif;padding:2px 7px 2px 25px;color:transparent}:scope::after{content:"肖帽";font:650 13px/18px sans-serif;color:#345578}',
        },
        'bubble': {
          'styleCss':
              '.cskin-bubble-test-pack{background:#fefcde;color:#123456}',
        },
      },
    }),
  ];
  @override
  Future<Map<String, dynamic>> updateProfile({
    String? nick,
    String? bio,
    UserDeco? deco,
  }) async {
    if (reject) throw const JinhuanApiException(message: '保存失败');
    saved.add(deco!);
    return {'deco': deco.toJson()};
  }
}

void main() {
  test('merges remote sticker manifests, preserves hidden formats and prefers the primary pack', () {
    final catalog = buildEmojiCatalog({
      'packs': [
        {
          'key': 'qq',
          'label': 'A',
          'ext': 'webp',
          'items': ['ok'],
        },
        {
          'key': 'hidden',
          'hidden': true,
          'ext': 'gif',
          'items': ['no'],
        },
      ],
      'extra': [
        {
          'key': 'qq',
          'ext': 'png',
          'items': ['duplicate'],
        },
        {
          'key': 'future',
          'ext': 'gif',
          'items': ['new'],
        },
      ],
    });
    expect(catalog.extMap['qq'], 'webp');
    expect(catalog.extMap['hidden'], 'gif');
    expect(
      catalog.packTabs.expand((t) => t.items),
      unorderedEquals(['qq:ok', 'future:new']),
    );
    expect(jinhuanStandaloneStickerKeys('[new-1:abc_1]'), ['new-1:abc_1']);
  });
  testWidgets(
    'community preview uses fresh CSS, saves only unlocked parts after confirmation',
    (tester) async {
      final api = _Api();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_Session.new),
            jinhuanApiClientProvider.overrideWithValue(api),
          ],
          child: MaterialApp(
            theme: JinhuanTheme.light,
            home: const SkinsStudioScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('社区投稿'));
      await tester.pumpAndSettle();
      expect(find.text('你好呀'), findsOneWidget);
      await tester.tap(find.text('新投稿'));
      await tester.pumpAndSettle();
      expect(api.saved, isEmpty);
      expect(find.text('肖帽'), findsOneWidget);
      expect(tester.widget<Text>(find.text('肖帽')).style?.fontSize, 13);
      expect(
        DefaultTextStyle.of(tester.element(find.text('今天也要开心呀！'))).style.color,
        const Color(0xff123456),
      );
      await tester.tap(find.widgetWithText(ChoiceChip, '气泡'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '确认使用'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.widgetWithText(ChoiceChip, '称号'));
      await tester.pumpAndSettle();
      expect(api.saved, isEmpty);
      api.reject = true;
      await tester.tap(find.text('确认使用'));
      await tester.pumpAndSettle();
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(SkinsStudioScreen)),
        listen: false,
      );
      expect(scope.read(sessionProvider).currentUser.deco.community, {
        'frame': 'old-frame',
      });
      expect(api.saved, isEmpty);
      api.reject = false;
      await tester.tap(find.text('确认使用'));
      await tester.pumpAndSettle();
      expect(api.saved.single.community, {
        'frame': 'old-frame',
        'title': 'test-pack',
      });
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
