import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/data/models/chat_model.dart';
import 'package:jinhuan_app/data/models/skin_model.dart';
import 'package:jinhuan_app/data/models/user_model.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:jinhuan_app/features/chat/chat_link_preview.dart';
import 'package:jinhuan_app/features/chat/chat_message_body.dart';
import 'package:jinhuan_app/features/chat/chat_message_skin.dart';
import 'package:jinhuan_app/features/chat/chat_skin_art.dart';
import 'package:jinhuan_app/features/chat/chat_skin_border_image.dart';
import 'package:jinhuan_app/features/chat/chat_skin_css.dart';
import 'package:jinhuan_app/features/chat/chat_skin_surface.dart';
import 'package:jinhuan_app/features/chat/chat_skin_values.dart';
import 'package:jinhuan_app/features/chat/chat_special_message.dart';
import 'package:xml/xml.dart';

const _hash =
    '1ca1e3cfa3a29ec18471745e2fd38e3391dbd7cd60c7292f8abba4e80fd5b695';
const _sampleSvg =
    'data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 '
    'viewBox=%220 0 8 8%22%3E%3Ccircle cx=%224%22 cy=%224%22 '
    'r=%223%22 fill=%22cyan%22/%3E%3C/svg%3E';

void _testNewMessageStyles() {
  test(
    'raw community component selectors use the requested part and theme',
    () {
      final sheet = ChatSkinSheet.parse(
        '''
      .bubble { color: #733e23; }
      .bubble::after { content: 'mark'; }
      [data-theme="dark"] .bubble { color: #ffeddb; }
      .bubble-extra, .title { color: red; }
    ''',
        ChatSkinPart.bubble,
        'new-suite',
      );
      for (final dark in [false, true]) {
        final layers = sheet
            .cascade((dark: dark, mine: false, reduced: true, width: 360.0))
            .sample(0);
        expect(
          layers[ChatSkinLayer.box]?['color'],
          dark ? '#ffeddb' : '#733e23',
        );
        expect(layers[ChatSkinLayer.after]?['content'], "'mark'");
      }
    },
  );

  testWidgets('paused random skins change only after leaving the viewport', (
    tester,
  ) async {
    final sheet = ChatSkinSheet.parse(
      '''
      .cskin-bubble-example {
        animation: cast 4s steps(1,end) -1s 1 normal both paused;
        animation-delay: random(-3s,-1s,2s);
        animation-play-state: paused !important;
      }
      @keyframes cast {
        0% { color: #ff0000; }
        50%, 100% { color: #0000ff; }
      }
    ''',
      ChatSkinPart.bubble,
      'example',
    );
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: JinhuanTheme.light,
        home: Center(
          child: SizedBox(
            width: 260,
            height: 150,
            child: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  ChatSkinSurface(
                    part: ChatSkinPart.bubble,
                    style: ChatSkinStyle(sheet, 'https://52dmeme.com'),
                    child: const Text('派遣样式'),
                  ),
                  const SizedBox(height: 400),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Color? ink() =>
        DefaultTextStyle.of(tester.element(find.text('派遣样式'))).style.color;
    final first = ink();
    expect(first, anyOf(const Color(0xffff0000), const Color(0xff0000ff)));
    await tester.pump(const Duration(seconds: 5));
    expect(ink(), first);
    scroll.jumpTo(160);
    await tester.pump();
    await tester.pump();
    scroll.jumpTo(0);
    await tester.pump();
    expect(ink(), isNot(first));
    await tester.pump(const Duration(seconds: 5));
    expect(ink(), isNot(first));
  });

  testWidgets(
    'release notice preserves its text and opens the update details',
    (tester) async {
      const body = '【更新提醒】群聊更新\n• 打开群聊时自动同步。\n• 支持查看历史。';
      await tester.pumpWidget(
        MaterialApp(
          theme: JinhuanTheme.light,
          home: const Scaffold(
            body: ChatReleaseNotice(body: body, deleted: false),
          ),
        ),
      );
      expect(find.text(body), findsOneWidget);
      await tester.tap(find.text('查看更新'));
      await tester.pumpAndSettle();
      expect(find.text('系统更新'), findsOneWidget);
      expect(find.widgetWithText(SelectableText, body), findsOneWidget);
    },
  );
}

class _ChatAppearanceApi extends JinhuanApiClient {
  _ChatAppearanceApi() : super(baseUrl: 'https://52dmeme.com');

  final previews = <(int, int)>[];
  final styleParts = <String>[];
  final equippedId = 'rem-dual-form';

  @override
  Future<String> getPersonalSkinArt() async => '''
    .pt-pv2-p030-ssr{--pv-title-y:51%}
    .pt-pv2-p038-ssr{--pv-title-y:40%}
  ''';

  @override
  Future<Map<String, String>> getPersonalSkinNames() async => {
    'pv2-p030-ssr': '懒鱼巧构',
    'pv2-p038-ssr': '寻星拾趣',
  };

  @override
  Future<String> getChatSkinPresets() async =>
      '''
    @property --angle { syntax: '<angle>'; initial-value: 0deg; }
    @keyframes streamer { to { --angle: 360deg; } }
    .cm-text.bb-aurora {
      color: #f8fafc; border: 3.5px solid transparent;
      background: linear-gradient(#0d1224, #191436) padding-box,
        conic-gradient(from var(--angle), cyan, magenta, cyan) border-box;
      animation: streamer 1s linear infinite;
    }
    .cm-row:not([data-bubble-live=true]) .cm-text.bb-aurora {
      animation: none !important;
    }
    :is(.u-title.cskin-title-aurora-preset) { color: #fdf4ff; }
    :is(.u-title.cskin-title-aurora-preset)::before {
      content: ''; width: 15px; height: 15px;
      background: center / contain no-repeat url("$_sampleSvg");
    }
    :is(.cskin-badge-aurora-preset) { width: 26px; height: 26px; }
    :is(.cskin-badge-aurora-preset) .medallion-star { width: 19px; }
    :is(.cskin-badge-aurora-preset):not(:has(.aurora-medallion))::before {
      content: ''; position: absolute; inset: 0;
      background: center / contain no-repeat url("$_sampleSvg");
    }
    :is(.cm-boost.cskin-reply-aurora-preset, .rp.cskin-reply-aurora-preset) {
      color: #1e293b;
    }
  ''';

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
    expect(id, kind == 'title' ? 'another-suite' : equippedId);
    expect(hash, _hash);
    styleParts.add(kind);
    return '''
      .cskin-$kind-$id { --ink: #164183; color: var(--ink); padding: 5px 12px; }
      [data-theme="dark"] .cskin-$kind-$id { --ink: #eef6ff; }
      .cskin-$kind-$id::before { content: "$kind decoration"; position: absolute;
        width: 60px; height: 13px; left: 0; top: -10px; font-size: 9px; }
    ''';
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
        },
      }),
      CommunitySkinItem.fromJson({
        'id': 'another-suite',
        'name': '另一套称号',
        'components': {
          'title': {'type': 'text/css', 'sha256': _hash},
        },
      }),
    ],
  );
}

void main() {
  _testNewMessageStyles();

  test('normalizes SVG skin gradients before rendering', () {
    const source = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8">
  <defs>
    <linearGradient id="empty"><!-- no stops --></linearGradient>
    <radialGradient id="single"><stop offset="40%" stop-color="#369" stop-opacity=".5"/></radialGradient>
    <linearGradient id="normal"><stop offset="0"/><stop offset="1"/></linearGradient>
    <linearGradient id="inherited" href="#normal"> </linearGradient>
  </defs>
  <path d="M0 0h8v8z" fill="url(#empty)"/>
</svg>
""";
    final svg = Uri.dataFromString(source, mimeType: 'image/svg+xml');
    final art = ChatSkinArt.fromCss('url("$svg")', 'https://52dmeme.com');
    final document = XmlDocument.parse(art!.svg!);
    final gradients = {
      for (final element in document.descendants.whereType<XmlElement>())
        if (element.getAttribute('id') case final String id) id: element,
    };
    List<XmlElement> stops(String id) =>
        gradients[id]!.findElements('stop').toList();

    expect(stops('empty').map((stop) => stop.getAttribute('stop-opacity')), [
      '0',
      '0',
    ]);
    expect(stops('single').map((stop) => stop.getAttribute('offset')), [
      '0',
      '1',
    ]);
    expect(stops('single').map((stop) => stop.getAttribute('stop-color')), [
      '#369',
      '#369',
    ]);
    expect(stops('single').map((stop) => stop.getAttribute('stop-opacity')), [
      '.5',
      '.5',
    ]);
    expect(stops('normal').map((stop) => stop.getAttribute('offset')), [
      '0',
      '1',
    ]);
    final inherited = gradients['inherited']!;
    expect(inherited.getAttribute('href'), '#normal');
    expect(inherited.isSelfClosing, isTrue);
  });

  testWidgets('a link in the body uses its own tap handler', (tester) async {
    final opened = <Uri>[];
    var bubbleTaps = 0;
    const address = 'https://www.bilibili.com/cheese';
    await tester.pumpWidget(
      MaterialApp(
        theme: JinhuanTheme.light,
        home: Scaffold(
          body: GestureDetector(
            onTap: () => bubbleTaps++,
            child: ChatMessageBody(
              body: address,
              onJumpToMessage: (_, _) {},
              onOpenPost: (_) {},
              onOpenLink: opened.add,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text(address, findRichText: true));
    expect(opened, [Uri.parse(address)]);
    expect(bubbleTaps, 0);
  });

  testWidgets('uses the website link preview index after a direct image', (
    tester,
  ) async {
    final api = _ChatAppearanceApi();
    final opened = <Uri>[];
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
          home: Scaffold(
            body: ChatLinkPreviews(
              message: message,
              width: 290,
              alignRight: false,
              onOpen: opened.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(api.previews, [(42, 1)]);
    expect(find.text('www.bilibili.com'), findsOneWidget);
    expect(find.text('bilibili课堂首页'), findsOneWidget);
    expect(find.textContaining('提供付费内容'), findsOneWidget);
    await tester.tap(find.text('bilibili课堂首页'));
    expect(opened, [Uri.parse('https://www.bilibili.com/cheese')]);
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
        'community': {'title': 'another-suite', 'bubble': 'rem-dual-form'},
      },
    });
    expect(member.deco.toJson()['community'], {
      'title': 'another-suite',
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
    expect(find.text('另一套称号'), findsOneWidget);
    expect(find.text('站务'), findsNothing);
    expect(find.byType(ChatSkinSurface), findsNWidgets(2));
    expect(find.text('bubble decoration'), findsOneWidget);
    expect(find.text('title decoration'), findsOneWidget);
    final message = tester.element(find.text('消息正文'));
    expect(DefaultTextStyle.of(message).style.color, const Color(0xff164183));
  });

  testWidgets('reserves bubble margin and centers translated pseudo art', (
    tester,
  ) async {
    final skin = ChatSkinStyle(
      ChatSkinSheet.parse(
        '''
      .cskin-bubble-example-bolt {
        margin-inline-start: 28px; width: 160px; height: 46px;
        max-width: calc(100% - 28px); padding: 0;
      }
      .cskin-bubble-example-bolt::before {
        content: '装饰'; position: absolute; top: 50%; left: -15px;
        height: clamp(60px, calc(100% + 30px), 100px); aspect-ratio: 56 / 73;
        translate: -50% -50%; z-index: 2; font-size: 10px; text-align: center;
      }
    ''',
        ChatSkinPart.bubble,
        'example-bolt',
      ),
      'https://52dmeme.com',
    );
    const bubble = ValueKey('bubble');
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 240,
            child: Align(
              alignment: Alignment.centerLeft,
              child: ChatSkinSurface(
                key: bubble,
                part: ChatSkinPart.bubble,
                style: skin,
                child: const Text('消息正文'),
              ),
            ),
          ),
        ),
      ),
    );
    final board = tester.getRect(find.byKey(bubble));
    final body = tester.getRect(find.text('消息正文'));
    final art = tester.getRect(find.text('装饰'));
    expect(body.left, closeTo(board.left + 28, 1));
    expect(art.center.dx, closeTo(body.left - 15, 1));
    expect(art.top, closeTo(board.center.dy - (board.height + 30) / 2, 1));
  });

  test('to-only sprite animation starts at the position in background', () {
    const id = 'example-swim';
    final animation = ChatSkinSheet.parse(
      '''
      .cskin-bubble-$id::before {
        content: ''; background: url("$_sampleSvg") 0 0 / 380px 33px no-repeat;
        animation: swim 1.8s steps(10,end) infinite;
      }
      @keyframes swim { to { background-position: -380px 0; } }
    ''',
      ChatSkinPart.bubble,
      id,
    ).cascade((dark: false, mine: false, reduced: false, width: 390));
    const units = SkinUnits(Size(390, 844), 14);
    double? offset(double time) => units.read(
      skinCssWords(
        animation.sample(time)[ChatSkinLayer.before]!['background-position']!,
      ).first,
    );
    expect(offset(0), 0);
    expect(offset(.10), 0);
    expect(offset(.94), closeTo(-190, .01));
    expect(offset(1.7), closeTo(-342, .01));
    expect(offset(1.8), 0);
  });

  testWidgets(
    'reserves the web bubble margins so art does not cover the quote',
    (tester) async {
      const id = 'example-character';
      final style = ChatSkinStyle(
        ChatSkinSheet.parse(
          '''
      .cskin-bubble-$id { margin: 12px 0 2px; width: 205px; height: 62px; padding: 0; }
      .cskin-bubble-$id::before { content: '角色'; position: absolute; left: 19px;
        bottom: 4px; width: 103px; height: 76px; font-size: 12px; }
    ''',
          ChatSkinPart.bubble,
          id,
        ),
        'https://52dmeme.com',
      );
      const quote = ValueKey('quote');
      const bubble = ValueKey('character-bubble');
      const end = ValueKey('end');
      await tester.pumpWidget(
        MaterialApp(
          home: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(key: quote, height: 24, child: Text('回复引用')),
                // Web's .cm-main gap plus the quote button's bottom margin.
                const SizedBox(height: 6),
                ChatSkinSurface(
                  key: bubble,
                  part: ChatSkinPart.bubble,
                  style: style,
                  child: const Text('消息正文'),
                ),
                const SizedBox(key: end),
              ],
            ),
          ),
        ),
      );
      final board = tester.getRect(find.byKey(bubble));
      final quoteBottom = tester.getBottomLeft(find.byKey(quote)).dy;
      final artTop = tester.getTopLeft(find.text('角色')).dy;
      expect(board.height, 12 + 62 + 2);
      expect(tester.getTopLeft(find.byKey(end)).dy, board.bottom);
      expect(artTop, greaterThanOrEqualTo(quoteBottom));
    },
  );

  testWidgets('the cycling title and badge show the matching visible face', (
    tester,
  ) async {
    ChatSkinStyle style(ChatSkinPart part, String css) => ChatSkinStyle(
      ChatSkinSheet.parse(css, part, 'example-oath'),
      'https://52dmeme.com',
    );
    final title = style(ChatSkinPart.title, '''
      .cskin-title-example-oath { width: 168px; height: 24px; font-size: 0; padding: 0; }
      .cskin-title-example-oath::before { position:absolute; inset:0;
        content:'第一句'; text-align:center; font-size:12px;
        animation: words 2s steps(1, end) infinite; }
      @keyframes words { 0% { content:'第一句'; } 25%, 100% { content:'第二句'; } }
    ''');
    final badge = style(ChatSkinPart.badge, '''
      .cskin-badge-example-oath { perspective: 140px; width: 26px; height: 28px; }
      .cskin-badge-example-oath::before, .cskin-badge-example-oath::after {
        position:absolute; inset:0; backface-visibility:hidden; font-size:10px; }
      .cskin-badge-example-oath::before { content:'正面'; animation: front 2s linear infinite; }
      .cskin-badge-example-oath::after { content:'背面'; animation: rear 2s linear infinite; }
      @keyframes front { 0% { transform:rotateY(0deg); } 25%, 100% { transform:rotateY(180deg); } }
      @keyframes rear { 0% { transform:rotateY(180deg); } 25%, 100% { transform:rotateY(360deg); } }
    ''');
    const titleKey = ValueKey('title');
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChatSkinSurface(
                key: titleKey,
                part: ChatSkinPart.title,
                style: title,
                child: const Text('套装名称'),
              ),
              ChatSkinSurface(
                part: ChatSkinPart.badge,
                style: badge,
                child: const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('第一句'), findsOneWidget);
    expect(find.text('套装名称'), findsNothing);
    expect(
      tester.getCenter(find.text('第一句')).dx,
      closeTo(tester.getCenter(find.byKey(titleKey)).dx, 1),
    );
    expect(find.text('正面'), findsOneWidget);
    expect(find.text('背面'), findsNothing);
    await tester.pump(const Duration(milliseconds: 520));
    expect(find.text('第二句'), findsOneWidget);
    expect(find.text('正面'), findsNothing);
    expect(find.text('背面'), findsOneWidget);
  });

  test('rejects CSS colors when reading lengths', () {
    const units = SkinUnits(Size(390, 844), 15);
    expect(units.read('#08122024'), isNull);
    expect(units.read('#0005'), isNull);
    expect(units.read('calc(100% - 12px)', basis: 200), 188);
    expect(units.read('sin(90deg)'), closeTo(1, .0001));
    expect(units.read('cos(.5turn)'), closeTo(-1, .0001));
  });

  test('samples keyframes, theme overrides, and reduced motion', () {
    const id = 'example-suite';
    final sheet = ChatSkinSheet.parse(
      '''
      .cskin-badge-$id { --ink: #ffffff; color: var(--ink); }
      [data-theme="dark"] .cskin-badge-$id { --ink: #00aabb; }
      .cskin-badge-$id::after { content: "badge"; opacity: 0;
        animation: display-badge 2s linear infinite; }
      @keyframes display-badge { from { opacity: 0; } to { opacity: 1; } }
      @media (prefers-reduced-motion: reduce) {
        .cskin-badge-$id::after { animation: none !important; }
      }
    ''',
      ChatSkinPart.badge,
      id,
    );
    final normal = sheet.cascade((
      dark: true,
      mine: false,
      reduced: false,
      width: 390,
    ));
    expect(normal.animated, isTrue);
    expect(normal.sample(1)[ChatSkinLayer.box]?['color'], '#00aabb');
    expect(
      double.parse(normal.sample(1)[ChatSkinLayer.after]!['opacity']!),
      closeTo(.5, .01),
    );
    final reduced = sheet.cascade((
      dark: false,
      mine: false,
      reduced: true,
      width: 390,
    ));
    expect(reduced.animated, isFalse);
    expect(reduced.sample(1)[ChatSkinLayer.box]?['color'], '#ffffff');
  });

  testWidgets('renders the built-in preset without a catalog entry', (
    tester,
  ) async {
    final member = JinhuanUser.fromJson({
      'name': '群友',
      'deco': {
        'bb': 'aurora',
        'pt': 'pv2-p030-ssr',
        'community': {
          'title': 'aurora-preset',
          'badge': 'aurora-preset',
          'reply': 'aurora-preset',
        },
      },
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          jinhuanApiClientProvider.overrideWithValue(_ChatAppearanceApi()),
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
                      width: 240,
                      child: const Text('气泡测试'),
                    ),
                    ChatMessageSkin.replyFrame(
                      ref,
                      member.deco,
                      child: const Text('回应测试'),
                      fallback: (child) => child,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('极光流转'), findsOneWidget);
    expect(find.text('懒鱼巧构'), findsNothing);
    expect(find.byType(SvgPicture), findsNWidgets(2));
    final surfaces = {
      for (final widget in tester.widgetList<ChatSkinSurface>(
        find.byType(ChatSkinSurface),
      ))
        widget.part: widget,
    };
    expect(surfaces.keys, {
      ChatSkinPart.title,
      ChatSkinPart.badge,
      ChatSkinPart.bubble,
      ChatSkinPart.reply,
    });
    Map<String, String> sample(ChatSkinPart part) => surfaces[part]!
        .style!
        .sheet
        .cascade((dark: false, mine: false, reduced: false, width: 390))
        .sample(.25)[ChatSkinLayer.box]!;
    expect(sample(ChatSkinPart.badge)['width'], '26px');
    expect(
      sample(ChatSkinPart.bubble)['background'],
      contains('from 90.00000deg'),
    );
    expect(sample(ChatSkinPart.reply)['color'], '#1e293b');
  });

  testWidgets('anchors absolute art inside the border and animates the peek', (
    tester,
  ) async {
    final sheet = ChatSkinSheet.parse(
      '''
      .cskin-bubble-example-suite {
        border: solid transparent; border-width: 27px 19px 29px;
      }
      .cskin-bubble-example-suite::after {
        content: "装饰"; position: absolute; width: 40px; height: 27px;
        top: calc(100% - 1px); left: calc(100% - 12px);
        animation: peek 1s linear infinite;
      }
      @keyframes peek {
        from { transform: translateY(0) rotate(0); clip-path: inset(0); }
        to { transform: translateY(-12px) rotate(-4deg); clip-path: inset(12px 0 0); }
      }
      ''',
      ChatSkinPart.bubble,
      'example-suite',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: JinhuanTheme.light,
        home: Scaffold(
          body: Center(
            child: ChatSkinSurface(
              part: ChatSkinPart.bubble,
              style: ChatSkinStyle(sheet, 'https://52dmeme.com'),
              child: const Text('气泡内容'),
            ),
          ),
        ),
      ),
    );
    final bubble = tester.getRect(find.byType(ChatSkinSurface));
    final art = tester.getTopLeft(find.text('装饰'));
    expect(art.dx, closeTo(bubble.right - 19 - 12, .01));
    expect(art.dy, closeTo(bubble.bottom - 29 - 1, .01));
    final half = sheet
        .cascade((dark: false, mine: false, reduced: false, width: 390))
        .sample(.5)[ChatSkinLayer.after]!;
    expect(half['transform'], 'translateY(-6.00000px) rotate(-2.00000deg)');
    expect(half['clip-path'], 'inset(6.00000px 0.00000 0.00000 0.00000)');
  });

  testWidgets('draws an SVG border with the component stylesheet slices', (
    tester,
  ) async {
    final svg = Uri.dataFromString(
      '<svg xmlns="http://www.w3.org/2000/svg" width="36" height="24">'
      '<rect width="36" height="24" fill="#ee7935"/></svg>',
      mimeType: 'image/svg+xml',
    );
    final sheet = ChatSkinSheet.parse(
      '''
      .cskin-bubble-example-suite {
        border-image: url("$svg") 8 fill / 12px 9px !important;
        border-image-slice: 4;
        border-width: 12px 9px !important;
      }
      ''',
      ChatSkinPart.bubble,
      'example-suite',
    );
    final art = find.byType(SkinBorderArt);
    await tester.pumpWidget(
      MaterialApp(
        theme: JinhuanTheme.light,
        home: Scaffold(
          body: Center(
            child: ChatSkinSurface(
              part: ChatSkinPart.bubble,
              style: ChatSkinStyle(sheet, 'https://52dmeme.com'),
              image: const NetworkImage('https://52dmeme.com/default.webp'),
              slice: const [4, 5, 6, 7],
              child: const Text('贴图气泡'),
            ),
          ),
        ),
      ),
    );
    final frame = tester.widget<SkinBorderArt>(art);
    expect(frame.border.fill, isTrue);
    expect(frame.border.slice, '8');
    expect(
      frame.border.width,
      const EdgeInsets.symmetric(horizontal: 9, vertical: 12),
    );
    await tester.runAsync(() async {
      await precacheImage(
        frame.image,
        tester.element(art),
        onError: (error, _) => fail('SVG decode failed: $error'),
      );
    });
    await tester.pump();
    expect(
      find.descendant(of: art, matching: find.byType(CustomPaint)),
      findsOneWidget,
    );
  });

  testWidgets('lays out personal titles and bubbles from their art data', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          jinhuanApiClientProvider.overrideWithValue(_ChatAppearanceApi()),
          sessionProvider.overrideWith(_SkinSession.new),
        ],
        child: MaterialApp(
          theme: JinhuanTheme.light,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => Column(
                children: [
                  for (final id in ['pv2-p030-ssr', 'pv2-p038-ssr'])
                    Builder(
                      key: ValueKey(id),
                      builder: (context) {
                        final user = JinhuanUser(
                          id: 9,
                          username: 'member',
                          name: '群友',
                          deco: UserDeco(personalTitle: id),
                        );
                        final skin = ChatMessageSkin.resolve(ref, user);
                        return Column(
                          children: [
                            skin.identity(context, user),
                            skin.messageBubble(
                              mine: false,
                              width: 250,
                              child: const Text('消息正文'),
                            ),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titles = [
      for (final label in ['懒鱼巧构', '寻星拾趣'])
        tester.widget<Transform>(
          find.ancestor(of: find.text(label), matching: find.byType(Transform)),
        ),
    ];
    expect(titles[0].transform.getTranslation().y, closeTo(.24, .01));
    expect(titles[1].transform.getTranslation().y, closeTo(-2.4, .01));
    final frames = tester.widgetList<SkinBorderArt>(find.byType(SkinBorderArt));
    expect(frames, hasLength(2));
    for (final frame in frames) {
      expect(frame.border.slice, '30% 18% 30% 18%');
      expect(frame.border.fill, isTrue);
      expect(
        frame.border.width,
        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      );
    }
  });
}
