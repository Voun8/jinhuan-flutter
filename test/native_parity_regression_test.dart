import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/storage/app_preferences.dart';
import 'package:jinhuan_app/core/storage/sticker_preview_cache.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/theme/theme_provider.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_cached_image.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_emoji_picker.dart';
import 'package:jinhuan_app/core/widgets/viewer/jinhuan_media_helpers.dart';
import 'package:jinhuan_app/core/widgets/viewer/jinhuan_viewer_pages.dart';
import 'package:jinhuan_app/data/models/autumn_model.dart';
import 'package:jinhuan_app/data/models/bottles_model.dart';
import 'package:jinhuan_app/data/models/chat_model.dart';
import 'package:jinhuan_app/data/models/road_model.dart';
import 'package:jinhuan_app/data/models/user_model.dart';
import 'package:jinhuan_app/features/chat/chat_skin_border_image.dart';
import 'package:jinhuan_app/features/chat/chat_skin_css.dart';
import 'package:jinhuan_app/features/chat/chat_skin_values.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/mock_http_image.dart';

void main() {
  group('媒体请求头、候选代理与缓存下采样规则', () {
    test('同源媒体自动附带 Cookie、Origin、Referer 与 Sec-Fetch-* 强校验头', () {
      final imgHeaders = jinhuanMediaHeadersFor(
        '/api/autumn/leap/media/abc.webp',
        serverOrigin: 'https://52dmeme.com',
        sessionCookie: 'raw-sid-token',
      );
      expect(imgHeaders['User-Agent'], kJinhuanBrowserUserAgent);
      expect(imgHeaders['Origin'], 'https://52dmeme.com');
      expect(imgHeaders['Referer'], 'https://52dmeme.com/');
      expect(imgHeaders['Sec-Fetch-Dest'], 'image');
      expect(imgHeaders['Sec-Fetch-Site'], 'same-origin');
      expect(imgHeaders['Cookie'], 'sid=raw-sid-token');

      final videoHeaders = jinhuanMediaHeadersFor(
        'https://52dmeme.com/media/clip.mp4',
        serverOrigin: 'https://52dmeme.com',
        sessionCookie: 'sid=already-prefixed',
        isVideo: true,
      );
      expect(videoHeaders['Sec-Fetch-Dest'], 'video');
      expect(videoHeaders['Accept'], 'video/*,*/*;q=0.8');
      expect(videoHeaders['Cookie'], 'sid=already-prefixed');
    });

    test('跨源外链绝不泄漏会话 Cookie，B 站图床自动补齐 Referer', () {
      final biliHeaders = jinhuanMediaHeadersFor(
        'https://i0.hdslb.com/bfs/album/demo.jpg',
        serverOrigin: 'https://52dmeme.com',
        sessionCookie: 'secret-token',
      );
      expect(biliHeaders['Referer'], 'https://www.bilibili.com/');
      expect(biliHeaders.containsKey('Cookie'), isFalse);
      expect(biliHeaders.containsKey('Sec-Fetch-Site'), isFalse);

      final otherHeaders = jinhuanMediaHeadersFor(
        'https://example.org/pic.png',
        serverOrigin: 'https://52dmeme.com',
        sessionCookie: 'secret-token',
      );
      expect(otherHeaders.containsKey('Cookie'), isFalse);
      expect(otherHeaders.containsKey('Referer'), isFalse);
    });

    test('候选图片列表过滤纯视频地址，并为 linux.do / ldstatic.com 追加 /ext 兜底', () {
      final api = JinhuanApiClient(
        baseUrl: 'https://52dmeme.com',
        sessionCookie: 'demo',
      );
      final candidates = buildJinhuanImageCandidates([
        '/media/video.mp4',
        'https://cdn.ldstatic.com/uploads/default/1.webp',
        '/img/m/2.png',
      ], api);

      expect(candidates, [
        'https://cdn.ldstatic.com/uploads/default/1.webp',
        'https://52dmeme.com/ext?u=https%3A%2F%2Fcdn.ldstatic.com%2Fuploads%2Fdefault%2F1.webp',
        'https://52dmeme.com/img/m/2.png',
      ]);
    });

    test('视频候选地址保留相对路径、无扩展名接口与备用地址的顺序', () {
      final api = JinhuanApiClient(
        baseUrl: 'https://52dmeme.com',
        sessionCookie: 'demo',
      );
      final candidates = buildJinhuanVideoCandidates([
        '/api/chat/media/first',
        '/img/c/2026/12/first.mp4',
        '/api/chat/media/first',
      ], api);

      expect(candidates, [
        'https://52dmeme.com/api/chat/media/first',
        'https://52dmeme.com/img/c/2026/12/first.mp4',
      ]);
    });

    test('仅已知动图跳过下采样，普通静态 .webp 正常参与 ResizeImage 宽度对齐', () {
      expect(isKnownAnimatedImageUrl('https://52dmeme.com/a.gif'), isTrue);
      expect(isKnownAnimatedImageUrl('https://52dmeme.com/a.apng'), isTrue);
      expect(
        isKnownAnimatedImageUrl(
          'https://52dmeme.com/stickers/heartgif/01.webp',
        ),
        isTrue,
      );
      expect(
        isKnownAnimatedImageUrl('https://52dmeme.com/img/m/photo.webp'),
        isFalse,
      );
      expect(computeJinhuanDecodeWidth(180, 2.0), 384);
    });

    test('魔数优先识别无扩展名或 octet-stream 媒体格式', () {
      final pngFmt = inferMediaFileFormat(
        contentType: 'application/octet-stream',
        url: 'https://52dmeme.com/download/blob',
        bytes: kTestPngBytes,
      );
      expect(pngFmt.ext, 'png');
      expect(pngFmt.mime, 'image/png');

      final gifFmt = inferMediaFileFormat(
        contentType: null,
        url: 'https://52dmeme.com/download/blob',
        bytes: kTestGifBytes,
      );
      expect(gifFmt.ext, 'gif');
      expect(gifFmt.mime, 'image/gif');

      final webpBytes = Uint8List.fromList([
        0x52, 0x49, 0x46, 0x46, // RIFF
        0x24, 0x00, 0x00, 0x00,
        0x57, 0x45, 0x42, 0x50, // WEBP
      ]);
      final webpFmt = inferMediaFileFormat(
        contentType: null,
        url: 'https://52dmeme.com/download/blob',
        bytes: webpBytes,
      );
      expect(webpFmt.ext, 'webp');
      expect(webpFmt.mime, 'image/webp');
    });
  });

  group('冷启动同步预载与贴纸后缀持久化', () {
    test('ThemeModeNotifier 在 preloadedPrefsProvider 注入深色模式时首帧同步返回 dark', () async {
      SharedPreferences.setMockInitialValues({
        'jinhuan_theme_mode': 'dark',
        'jh_session_cookie': 'sid_preloaded',
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [preloadedPrefsProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      // 首帧同步读取，绝不闪回 ThemeMode.light
      expect(container.read(themeModeProvider), ThemeMode.dark);
      final appPrefs = container.read(appPreferencesProvider);
      expect(appPrefs.loaded, isTrue);
      expect(appPrefs.sessionCookie, 'sid_preloaded');
    });

    test('StickerResolvedExtStore 支持 remember 写入持久化与 lookup 读取', () async {
      SharedPreferences.setMockInitialValues({
        'stickerResolvedExtMapV1': jsonEncode({'tieba:001': 'gif'}),
      });
      final prefs = await SharedPreferences.getInstance();

      await StickerResolvedExtStore.instance.remember(
        'bili',
        'doge',
        'webp',
        preloadedPrefs: prefs,
      );
      expect(
        StickerResolvedExtStore.instance.lookup(
          'bili',
          'doge',
          preloadedPrefs: prefs,
        ),
        'webp',
      );
      final savedMap =
          jsonDecode(prefs.getString('stickerResolvedExtMapV1') ?? '{}')
              as Map<String, dynamic>;
      expect(savedMap['bili:doge'], 'webp');
    });
  });

  group('用户装扮 UserDeco 无损合并与动态皮肤引擎 CSS 增强', () {
    test('UserDeco 保留所有网页端未知字段，且支持 5 类社区皮肤显式置 null 卸下', () {
      final rawPayload = <String, dynamic>{
        'bb': 'aurora',
        't': '摸鱼导师',
        'gr': 'linear-gradient(90deg,#f00,#00f)',
        'ft': 'pixel',
        'showcase': ['b1', 'b2'],
        'community': {
          'bubble': 'cb_1',
          'frame': 'cf_1',
          'title': 'ct_1',
          'badge': 'cbd_1',
          'reply': 'cr_1',
          'experimental_slot': 'keep_me',
        },
      };

      final deco = UserDeco.fromJson(rawPayload);
      expect(deco.communityBubble, 'cb_1');
      expect(deco.communityFrame, 'cf_1');
      expect(deco.communityTitle, 'ct_1');
      expect(deco.communityBadge, 'cbd_1');
      expect(deco.communityReply, 'cr_1');

      final unequipped = deco.copyWith(
        communityFrame: null,
        communityReply: null,
      );
      final serialized = unequipped.toJson();

      // 网页端未知顶层字段与未知 community 子字段均被完整保留
      expect(serialized['gr'], 'linear-gradient(90deg,#f00,#00f)');
      expect(serialized['ft'], 'pixel');
      expect(serialized['showcase'], ['b1', 'b2']);

      final commOut = serialized['community'] as Map<String, dynamic>;
      expect(commOut['bubble'], 'cb_1');
      expect(commOut.containsKey('frame'), isFalse);
      expect(commOut.containsKey('reply'), isFalse);
      expect(commOut['experimental_slot'], 'keep_me');
    });

    test('ChatSkinSheet 解析暗色根变量块与 data-theme 变量级联', () {
      const css = '''
:root {
  --bubble-bg: #ffffff;
  --ink: #112233;
}
@media (prefers-color-scheme: dark) {
  :root {
    --bubble-bg: #101820;
  }
}
[data-theme="dark"] {
  --ink: #ddeeff;
}
.cskin-bubble-demo {
  background-color: var(--bubble-bg);
  color: var(--ink);
  border-color: var(--primary);
}
''';
      final sheet = ChatSkinSheet.parse(css, ChatSkinPart.bubble, 'demo');

      final lightSample = sheet
          .cascade((dark: false, mine: false, reduced: false, width: 390))
          .sample(0)[ChatSkinLayer.box]!;
      expect(lightSample['background-color'], '#ffffff');
      expect(lightSample['color'], '#112233');

      final darkSample = sheet
          .cascade((dark: true, mine: false, reduced: false, width: 390))
          .sample(0)[ChatSkinLayer.box]!;
      expect(darkSample['background-color'], '#101820');
      expect(darkSample['color'], '#ddeeff');
      // 站点级默认深色主题变量 --primary 也可被正常解析
      expect(darkSample['border-color'], '#b7ce78');
    });

    test('SkinBorderImage.read 完整解析 slice / fill / width / outset / repeat', () {
      const units = SkinUnits(Size(390, 844), 14);
      final borderImage = SkinBorderImage.read(
        {
          'border-image':
              'url("/api/community-skins/image/0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef") '
              '12 fill / 10px / 4px round repeat',
        },
        units,
        const EdgeInsets.all(2),
        const Size(200, 80),
      );

      expect(borderImage, isNotNull);
      expect(borderImage!.fill, isTrue);
      expect(borderImage.width, const EdgeInsets.all(10));
      expect(borderImage.outset, const EdgeInsets.all(4));
      expect(borderImage.repeatX, 'round');
      expect(borderImage.repeatY, 'repeat');
    });
  });

  group('群聊红包新规模型与手气排行计算', () {
    test('禁止自领 D 币红包与带 D 币奖池的口令/字谜红包', () {
      final future = DateTime.now().add(const Duration(hours: 2));
      final dcoinPacket = RedPacketInfo(
        id: 'rp_1',
        provider: 'coin52',
        prompt: '恭喜发财',
        totalAmount: 100,
        totalCount: 5,
        remainingCount: 5,
        remainingAmount: 100,
        expiresAt: future,
        senderId: 42,
        senderName: '发包人',
      );
      expect(dcoinPacket.isSelfClaimBlockedFor(42), isTrue);
      expect(dcoinPacket.canOpenFor(42), isFalse);
      expect(dcoinPacket.canOpenFor(99), isTrue);

      final cipherDcoinPacket = RedPacketInfo(
        id: 'rp_2',
        provider: 'native',
        paymentProvider: 'coin52',
        mode: 'cipher',
        game: 'rails',
        prompt: '双轨密码',
        totalAmount: 88,
        totalCount: 3,
        remainingCount: 3,
        remainingAmount: 88,
        expiresAt: future,
        senderId: 42,
        senderName: '发包人',
      );
      expect(cipherDcoinPacket.isSelfClaimBlockedFor(42), isTrue);
      expect(cipherDcoinPacket.typeBadge, '字谜红包');
    });

    test('RedPacketClue 支持文本、字块与矩阵三种线索结构，手气王/亡仅在已结算拼手气时标记', () {
      final tilesClue = RedPacketClue.fromRaw({
        'tiles': ['今', '晚', '打', '老', '虎'],
      });
      expect(tilesClue.tiles.length, 5);
      expect(tilesClue.summaryText, '今 晚 打 老 虎');

      final rowsClue = RedPacketClue.fromRaw({
        'rows': [
          ['天', null, '地'],
          ['玄', '黄', null],
        ],
      });
      expect(rowsClue.rows.length, 2);
      expect(rowsClue.summaryText, '天·地 / 玄黄·');

      final now = DateTime.now();
      final rawClaims = [
        RedPacketClaim(
          userId: 1,
          username: 'u1',
          name: '甲',
          amount: 10,
          claimedAt: now,
        ),
        RedPacketClaim(
          userId: 2,
          username: 'u2',
          name: '乙',
          amount: 65,
          claimedAt: now,
        ),
        RedPacketClaim(
          userId: 3,
          username: 'u3',
          name: '丙',
          amount: 25,
          claimedAt: now,
        ),
      ];

      // 未结算时不提前标手气王/手气亡
      final unsettled = resolveRedPacketLuckRanks(
        rawClaims,
        complete: false,
        isRandom: true,
      );
      expect(unsettled.any((c) => c.isKing || c.isLast), isFalse);

      // 已结算且拼手气时准确标出最高与最低
      final settled = resolveRedPacketLuckRanks(
        rawClaims,
        complete: true,
        isRandom: true,
      );
      expect(settled[0].isLast, isTrue);
      expect(settled[1].isKing, isTrue);
      expect(settled[2].isKing, isFalse);
      expect(settled[2].isLast, isFalse);
    });

    test('RedPacketBagPage 正确解析群红包袋分页与结算状态', () {
      final page = RedPacketBagPage.fromJson({
        'more': true,
        'next': 1024,
        'items': [
          {
            'id': 1025,
            'kind': 'redpack',
            'body': '',
            'created_at': 1700000000,
            'user': {'id': 7, 'username': 'alice', 'name': 'Alice'},
            'redpack': {
              'id': 'rp_bag_1',
              'mode': 'phrase',
              'prompt': '大吉大利',
              'phrase': '今晚吃鸡',
              'total_amount': 50,
              'total_count': 2,
              'remaining_count': 0,
              'remaining_amount': 0,
              'state': 'exhausted',
              'sender_id': 7,
              'sender_name': 'Alice',
              'bag': {
                'ended': true,
                'why': 'full',
                'claimed': 2,
                'count': 2,
                'unit': 'D币',
                'people': [
                  {
                    'user_id': 8,
                    'username': 'bob',
                    'name': 'Bob',
                    'amount': 35,
                    'luck': 'king',
                  },
                  {
                    'user_id': 9,
                    'username': 'carol',
                    'name': 'Carol',
                    'amount': 15,
                    'luck': 'last',
                  },
                ],
              },
            },
          },
        ],
      });

      expect(page.more, isTrue);
      expect(page.next, 1024);
      expect(page.items.single.redPacket?.bag?.kings.single.name, 'Bob');
      expect(page.items.single.redPacket?.bag?.lasts.single.name, 'Carol');
    });
  });

  group('纯原生漂流瓶 / 社区共建 / 死如秋叶数据模型与组件渲染', () {
    test('BottleHomeState 支持付费次数耗尽时将 throw_price 合并更新为 null，媒体区分实况与视频', () {
      final initial = BottleHomeState.fromJson({
        'throw_left': 0,
        'draw_left': 1,
        'throw_price': 10,
        'draw_price': 0,
        'balance': 200,
        'nick': '海边的星',
        'avatar': 'crab',
      });
      expect(initial.throwPrice, 10);

      final exhausted = initial.mergeQuotaFromJson({
        'throw_price': null,
        'balance': 190,
      });
      expect(exhausted.throwPrice, isNull);
      expect(exhausted.balance, 190);

      final liveMedia = BottleMediaItem(
        u: '/img/cover.jpg',
        v: '/img/live.mp4',
        t: '/img/thumb.jpg',
        k: 'l',
      );
      expect(liveMedia.isLivePhoto, isTrue);
      expect(liveMedia.isVideo, isFalse);
      expect(liveMedia.toMemeMediaItem().isLivePhoto, isTrue);
    });

    test('RoadItem、装扮变更动态与宣传位封面规则对齐网页端', () {
      final road = RoadItem.fromJson({
        'id': 88,
        'kind': 'feature',
        'title': '纯原生漂流瓶支持',
        'body': '去掉所有 WebView 依赖',
        'status': 'done',
        'score': 42,
        'comments': 5,
        'my': 1,
        'mine': true,
        'user': {'username': 'dev', 'name': '开发者', 'is_admin': true},
      });
      expect(road.status, 'done');
      expect(road.myVote, 1);
      expect(road.authorIsAdmin, isTrue);

      final skinUpdate = CommunitySkinUpdateItem.fromJson({
        'id': 'neon',
        'name': '赛博霓虹 V2',
        'previous_name': '赛博霓虹',
        'kind': 'renamed',
        'source': 'hash123',
      });
      expect(skinUpdate.displayTitle, '赛博霓虹 → 赛博霓虹 V2');
      expect(skinUpdate.kindLabel, '更名');

      final customPromo = CommunityPromoItem.fromJson({
        'id': 'p1',
        'title': '友站',
        'url': 'https://example.com',
        'theme': 'custom',
        'poster': '/uploads/poster.webp',
      });
      expect(customPromo.displayImagePath, '/uploads/poster.webp');

      final themedPromo = CommunityPromoItem.fromJson({
        'id': 'p2',
        'title': '默认主题推广',
        'url': 'https://example.com',
        'theme': 'mint',
      });
      expect(themedPromo.displayImagePath, '/community-promos/mint.webp');
    });

    test('AutumnHomeData、礼物图标映射与私密跃进媒体解析正确', () {
      final home = AutumnHomeData.fromJson({
        'fresh_gifts': 3,
        'opt_out': false,
        'owner': true,
      });
      expect(home.freshGifts, 3);
      expect(home.boards.length, 3);
      expect(home.boards.first, ('miss', '好久不见'));

      const scarf = AutumnGiftOption(
        key: 'scarf',
        name: '围巾',
        price: 50,
        text: '天冷加衣',
      );
      expect(scarf.glyph, '🧣');

      final leapMedia = AutumnLeapMedia.fromJson({
        'u': '/api/autumn/leap/media/token123',
        'w': 1200,
        'h': 900,
      }).toMemeMediaItem();
      expect(leapMedia.viewOnly, isTrue);
      expect(leapMedia.width, 1200);
    });

    testWidgets('JinhuanReplyText 正确渲染 Linux.DO :shortcode: 且不破坏 URL，无封面视频显示优雅占位态', (
      tester,
    ) async {
      await withMockHttpImages((overrides) async {
        Uri? tappedLink;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: JinhuanTheme.light,
              home: Scaffold(
                body: Column(
                  children: [
                    JinhuanMediaHero(
                      tag: 'hero-demo-1',
                      child: const SizedBox(
                        width: 120,
                        height: 90,
                        child: JinhuanMediaImage(
                          sources: ['/media/raw_clip.mp4'],
                          isVideo: true,
                        ),
                      ),
                    ),
                    JinhuanReplyText(
                      text: '欢迎 :distorted_face: 访问 https://52dmeme.com:8443/road',
                      onOpenLink: (uri) => tappedLink = uri,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // 无封面纯视频渲染“视频内容”占位而非报错文本
        expect(find.text('视频内容'), findsOneWidget);
        expect(find.textContaining('失败'), findsNothing);

        // 在屏 Hero 视口检测为可见
        final scaffoldCtx = tester.element(find.byType(Scaffold));
        expect(
          JinhuanMediaHero.isVisibleInViewport(scaffoldCtx, 'hero-demo-1'),
          isTrue,
        );
        expect(
          JinhuanMediaHero.isVisibleInViewport(scaffoldCtx, 'missing-hero'),
          isFalse,
        );

        // 富文本中包含 WidgetSpan（Linux.DO 短码表情），同时带端口的 URL 仍保持完整未被误切分
        final richText = tester.widget<RichText>(
          find.descendant(
            of: find.byType(JinhuanReplyText),
            matching: find.byType(RichText),
          ),
        );
        final plainRendered = richText.text.toPlainText();
        expect(plainRendered, contains('https://52dmeme.com:8443/road'));
        expect(tappedLink, isNull);
      });
    });
  });
}
