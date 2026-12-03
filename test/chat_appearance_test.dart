import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/data/models/chat_model.dart';
import 'package:jinhuan_app/data/models/skin_model.dart';
import 'package:jinhuan_app/data/models/user_model.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:jinhuan_app/features/chat/chat_link_preview.dart';
import 'package:jinhuan_app/features/chat/chat_message_skin.dart';

const _hash =
    '1ca1e3cfa3a29ec18471745e2fd38e3391dbd7cd60c7292f8abba4e80fd5b695';

class _ChatAppearanceApi extends JinhuanApiClient {
  _ChatAppearanceApi() : super(baseUrl: 'https://52dmeme.com');

  final previews = <(int, int)>[];
  final styleParts = <String>[];

  @override
  Future<Map<String, dynamic>> getChatLinkPreview(
    int messageId,
    int index, {
    CancelToken? cancelToken,
  }) async {
    previews.add((messageId, index));
    return {
      'host': 'www.bilibili.com',
      'title': 'bilibili课堂首页',
      'description': 'bilibili课堂为UP主提供付费内容制作与交付。',
    };
  }

  @override
  Future<String> getCommunitySkinCss(
    String id,
    String kind,
    String hash,
  ) async {
    expect(id, 'rem-dual-form');
    expect(hash, _hash);
    styleParts.add(kind);
    return ':root { --skin-rem-dual-form-$kind-paper: #e8f2ff; }';
  }
}

class _SkinSession extends SessionNotifier {
  @override
  SessionState build() => SessionState(
    currentUser: SessionState.guestUser,
    skinsCatalog: [
      CommunitySkinItem.fromJson({
        'id': 'rem-dual-form',
        'name': '蕾姆·昼夜誓约',
        'components': {
          'bubble': {'type': 'text/css', 'sha256': _hash},
          'title': {'type': 'text/css', 'sha256': _hash},
        },
      }),
    ],
  );
}

void main() {
  testWidgets('uses the website link preview index after a direct image', (
    tester,
  ) async {
    final api = _ChatAppearanceApi();
    final message = ChatMessage.fromJson({
      'id': 42,
      'body':
          'https://52dmeme.com/gallery https://www.bilibili.com/video/BV1ab2Cd3Ef4 '
          'https://example.com/picture.png https://www.bilibili.com/cheese',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [jinhuanApiClientProvider.overrideWithValue(api)],
        child: MaterialApp(
          theme: JinhuanTheme.light,
          home: Scaffold(body: ChatLinkPreviews(message: message, width: 290)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(api.previews, [(42, 1)]);
    expect(find.text('www.bilibili.com'), findsOneWidget);
    expect(find.text('bilibili课堂首页'), findsOneWidget);
    expect(find.textContaining('提供付费内容'), findsOneWidget);
  });

  testWidgets('uses equipped community parts and the supplied title', (
    tester,
  ) async {
    final api = _ChatAppearanceApi();
    final member = JinhuanUser.fromJson({
      'name': '群友',
      'is_admin': true,
      'deco': {
        'sc': 'chat',
        'community': {'title': 'rem-dual-form', 'bubble': 'rem-dual-form'},
      },
    });
    expect(member.deco.toJson()['community'], {
      'title': 'rem-dual-form',
      'bubble': 'rem-dual-form',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          jinhuanApiClientProvider.overrideWithValue(api),
          sessionProvider.overrideWith(_SkinSession.new),
        ],
        child: MaterialApp(
          theme: JinhuanTheme.light,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final skin = ChatMessageSkin.resolve(ref, member);
                return Column(
                  children: [
                    skin.identity(context, member),
                    skin.messageBubble(
                      mine: false,
                      width: 250,
                      child: const Text('消息正文'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(api.styleParts, unorderedEquals(['title', 'bubble']));
    expect(find.text('蕾姆·昼夜誓约'), findsOneWidget);
    expect(find.text('站务'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color ==
                const Color(0xffe8f2ff),
      ),
      findsNWidgets(2),
    );
  });
}
