import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/storage/app_preferences.dart';
import 'package:jinhuan_app/data/models/chat_model.dart';
import 'package:jinhuan_app/data/models/gallery_model.dart';
import 'package:jinhuan_app/data/models/guess_model.dart';
import 'package:jinhuan_app/data/repositories/guess_repository.dart';
import 'package:jinhuan_app/features/bili/bili_api_client.dart';

void main() {
  group('Bilibili Downloader Parser & OAuth', () {
    test('parses BV, ep, ss, and b23.tv share text cleanly', () {
      expect(
        BiliInputTarget.parse(
          '【神作】https://www.bilibili.com/video/BV1GJ411x7h7/?spm_id=1',
        ).target?.id,
        'BV1GJ411x7h7',
      );
      expect(
        BiliInputTarget.parse('https://b23.tv/abcDEF_123').target?.type,
        'b23tv',
      );
      expect(
        BiliInputTarget.parse('https://www.bilibili.com/cheese/play/ep12345')
            .target
            ?.id,
        'ep12345',
      );
      final ss = BiliInputTarget.parse('ss678').target!;
      expect(ss.isSeason, isTrue);
      expect(BiliInputTarget.parse('av170001').error, isNotNull);
    });

    test('parses Jinhuan OAuth consent hidden fields', () {
      const html =
          '<form method="post" action="/oauth/authorize">'
          '<input type="hidden" name="req" value="req_abc123">'
          '<input type="hidden" name="csrf" value="csrf_xyz789">'
          '</form>';
      final tokens = parseJinhuanOAuthConsentHtml(html);
      expect(tokens, (req: 'req_abc123', csrf: 'csrf_xyz789'));
    });
  });

  group('Chat & RedPacket Parsing', () {
    test('reads image attachments and preserves legacy chat images', () {
      final message = ChatMessage.fromJson({
        'media': [
          {
            'u': '/img/chat/a.webp',
            't': '/img/chat/thumb.webp',
            'w': 300,
            'h': 100,
            'b': true,
          },
          {'u': '/img/chat/notes.txt', 'k': 'f'},
        ],
      });
      final images = message.viewableImages;
      expect(images.single.url, '/img/chat/a.webp');
      expect(images.single.thumbnail, '/img/chat/thumb.webp');
      expect(images.single.blurred, isTrue);
      expect(message.copyWith(mediaExpired: true).viewableImages, isEmpty);
      expect(
        ChatMessage.fromJson({'image': '/img/chat/legacy.png'})
            .viewableImages
            .single
            .url,
        '/img/chat/legacy.png',
      );
    });
    test('accepts current chat media keys and JSON-encoded media', () {
      final message = ChatMessage.fromJson({
        'image_key': 'c/2026/12/photo.webp',
        'media': jsonEncode([
          {
            'u': '/img/c/2026/12/photo.webp',
            'thumb_url': '/img/c/2026/12/photo-thumb.webp',
            'width': 320,
            'height': 240,
          },
        ]),
      });
      expect(message.imageUrl, '/img/c/2026/12/photo.webp');
      expect(message.media.single.thumbnail, '/img/c/2026/12/photo-thumb.webp');
      expect(message.media.single.width, 320);
      expect(
        resolveJinhuanMediaUrl('c/2026/12/photo.webp'),
        'https://52dmeme.com/img/c/2026/12/photo.webp',
      );
      final video = ChatMessage.fromJson({
        'media': jsonEncode([
          {
            'k': 'c/2026/12/video.mp4',
            'p': 'c/2026/12/video-poster.webp',
            'kind': 'v',
          },
        ]),
      });
      expect(video.media.single.url, '/img/c/2026/12/video-poster.webp');
      expect(video.media.single.videoUrl, '/img/c/2026/12/video.mp4');
      expect(video.media.single.kind, 'v');
    });
    test('reads the current 地狱修罗 group marker', () {
      final group = ChatGroup.fromJson({
        'id': 52,
        'name': '地狱修罗',
        'abyss': {
          'day': 20450,
          'visits': 7,
          'identity': '夜魇',
          'resets_at': 1893456000,
        },
      });
      expect(group.abyss?.visits, 7);
      expect(group.abyss?.identity, '夜魇');
      expect(group.abyss?.resetsAt, isNotNull);
      expect(group.abyss?.day, 20450);
    });
    test(
      'parses live native phrase red packet summary without marking exhausted',
      () {
        final rp = RedPacketInfo.fromJson(
          {
            'mode': 'phrase',
            'provider': 'native',
            'prompt': '一起来复读',
            'solved': false,
            'opened': 4,
          },
          fallbackSenderId: 42,
          fallbackSenderName: '站长',
        );
        expect(rp.mode, 'phrase');
        expect(rp.typeBadge, '复读红包');
        expect(rp.hasCountLimit, isFalse);
        expect(rp.isExhausted, isFalse);
        expect(rp.isOpenable, isTrue);
        expect(rp.openedCount, 4);
        expect(rp.senderName, '站长');
      },
    );

    test('parses ChatGroup last_read and latest.id for unread anchor', () {
      final g = ChatGroup.fromJson({
        'id': 1,
        'name': '迷友大群',
        'unread': 12,
        'last_read': 5500,
        'latest': {
          'id': 5512,
          'text': 'hello',
          'by': 'alice',
          'at': 1700000000,
        },
      });
      expect(g.unread, 12);
      expect(g.lastRead, 5500);
      expect(g.latestId, 5512);
    });
  });

  group('URL Resolution', () {
    test('resolves relative 52dmeme.com media paths to full HTTPS URLs', () {
      expect(
        resolveJinhuanMediaUrl('/img/m/2026/12/sample.png'),
        'https://52dmeme.com/img/m/2026/12/sample.png',
      );
      expect(
        resolveJinhuanMediaUrl('https://cdn.example.com/a.jpg'),
        'https://cdn.example.com/a.jpg',
      );
      expect(resolveJinhuanMediaUrl(''), isNull);
      expect(
        resolveJinhuanMediaUrl('//cdn.example.com/test.webp'),
        'https://cdn.example.com/test.webp',
      );
    });

    test('preserves gallery thumbnails, originals and album counts', () {
      final post = MemePost.fromJson({
        'image': '',
        'thumb': '/img/gallery/cover.webp',
        'image_count': 3,
        'images': [
          {
            'u': '/img/gallery/first.webp',
            't': '/img/gallery/first-thumb.webp',
            'o': '/img/gallery/raw.webp',
          },
        ],
      });
      expect(post.imageCount, 3);
      expect(
        post.viewableImages.single.thumbnail,
        '/img/gallery/first-thumb.webp',
      );
      expect(post.viewableImages.single.original, '/img/gallery/raw.webp');
      expect(
        MemePost.fromJson({'image': '', 'thumb': '/img/gallery/cover.webp'})
            .viewableImages
            .single
            .thumbnail,
        '/img/gallery/cover.webp',
      );
    });
  });

  group('GuessScoringEngine', () {
    test('normalizes whitespace and punctuation', () {
      expect(GuessScoringEngine.normalizeAnswer('  长颈鹿！ '), '长颈鹿');
      expect(GuessScoringEngine.normalizeAnswer('Hello, World!'), 'helloworld');
    });

    test('computes Wordle per-character exact, present, and miss matches', () {
      final matches = GuessScoringEngine.computeCharacterMatches('梅花鹿', '长颈鹿');
      expect(matches.length, 3);
      expect(matches[0].status, GuessCharStatus.none);
      expect(matches[1].status, GuessCharStatus.none);
      expect(matches[2].status, GuessCharStatus.correct);

      final present = GuessScoringEngine.computeCharacterMatches('鹿长颈', '长颈鹿');
      expect(present.every((m) => m.status == GuessCharStatus.present), isTrue);
    });

    test(
      'deterministic literal question checker handles length and position',
      () {
        final lenYes = GuessScoringEngine.checkLiteralQuestion(
          '答案有3个字吗',
          '长颈鹿',
        );
        expect(lenYes?.verdict, GuessVerdict.yes);

        final posYes = GuessScoringEngine.checkLiteralQuestion(
          '第三个字是鹿吗',
          '长颈鹿',
        );
        expect(posYes?.verdict, GuessVerdict.yes);

        final subNo = GuessScoringEngine.checkLiteralQuestion(
          'substring("猫")',
          '长颈鹿',
        );
        expect(subNo?.verdict, GuessVerdict.no);
      },
    );
  });

  group('UndercoverPainterNotifier', () {
    test('starts game, records normalized strokes, undoes, and votes', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(undercoverPainterProvider.notifier);
      notifier.startNewGame(passAndPlay: false, playerCount: 4, spyCount: 1);

      final state = container.read(undercoverPainterProvider);
      expect(state.phase, UndercoverPhase.drawing);
      expect(state.players.length, 4);

      notifier.addStroke(const [StrokePoint(0.1, 0.2), StrokePoint(0.5, 0.6)]);
      expect(container.read(undercoverPainterProvider).strokes.length, 1);

      notifier.undoMyLastStroke();
      expect(container.read(undercoverPainterProvider).strokes, isEmpty);

      notifier.startVote();
      expect(
        container.read(undercoverPainterProvider).phase,
        UndercoverPhase.vote,
      );
    });
  });
}
