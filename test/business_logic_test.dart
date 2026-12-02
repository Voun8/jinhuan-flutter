import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/data/mock_data/demo_seed.dart';
import 'package:jinhuan_app/data/models/guess_model.dart';
import 'package:jinhuan_app/data/repositories/chat_repository.dart';
import 'package:jinhuan_app/data/repositories/fish_valley_repository.dart';
import 'package:jinhuan_app/data/repositories/gallery_repository.dart';
import 'package:jinhuan_app/data/repositories/guess_repository.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('GuessScoringEngine', () {
    test('normalizes punctuation and whitespace', () {
      expect(GuessScoringEngine.normalizeAnswer('  长颈鹿! '), '长颈鹿');
      expect(GuessScoringEngine.normalizeAnswer('AI-Agent'), 'aiagent');
    });

    test('computes Wordle character matches accurately', () {
      final matches = GuessScoringEngine.computeCharacterMatches(
        '梅花鹿',
        '长颈鹿',
      );
      expect(matches.length, 3);
      expect(matches[0].status, GuessCharStatus.none);
      expect(matches[1].status, GuessCharStatus.none);
      expect(matches[2].status, GuessCharStatus.correct);

      final swapped = GuessScoringEngine.computeCharacterMatches(
        '鹿长',
        '长颈鹿',
      );
      expect(swapped[0].status, GuessCharStatus.present);
      expect(swapped[1].status, GuessCharStatus.present);
    });

    test('handles deterministic literal questions with 0 AI cost', () {
      final lenRes = GuessScoringEngine.checkLiteralQuestion(
        '答案有三个字吗',
        '长颈鹿',
      );
      expect(lenRes?.verdict, GuessVerdict.yes);
      expect(lenRes?.reply, contains('不消耗 AI'));

      final posRes = GuessScoringEngine.checkLiteralQuestion(
        '第一个字是长吗',
        '长颈鹿',
      );
      expect(posRes?.verdict, GuessVerdict.yes);

      final subRes = GuessScoringEngine.checkLiteralQuestion(
        'substring("颈")',
        '长颈鹿',
      );
      expect(subRes?.verdict, GuessVerdict.yes);

      final missRes = GuessScoringEngine.checkLiteralQuestion(
        '有猫字吗',
        '长颈鹿',
      );
      expect(missRes?.verdict, GuessVerdict.no);
    });

    test('scores semantic similarity and evaluates Yes/No attributes', () {
      final giraffe = DemoSeed.guessWordBank.first;
      expect(GuessScoringEngine.scoreSimilarity('梅花鹿', giraffe), 85);
      expect(GuessScoringEngine.scoreSimilarity('斑马', giraffe), 78);

      final yesRes = GuessScoringEngine.evaluateYesNo('是草原动物吗', giraffe);
      expect(yesRes.verdict, GuessVerdict.yes);

      final noRes = GuessScoringEngine.evaluateYesNo('会飞吗', giraffe);
      expect(noRes.verdict, GuessVerdict.no);
    });
  });

  group('OrdinaryGuessNotifier & UndercoverPainterNotifier', () {
    test('Ordinary Guess win awards D币 and closes round', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initialCoins = container.read(sessionProvider).currentUser.coins;
      final guessNotifier = container.read(ordinaryGuessProvider.notifier);

      // Submit a close guess
      final miss = guessNotifier.submitInput('斑马', isQuestion: false);
      expect(miss.score, 78);
      expect(container.read(ordinaryGuessProvider).isOpen, isTrue);

      // Reveal one letter while preserving >= 1 hidden letter
      guessNotifier.revealNextLetter();
      expect(container.read(ordinaryGuessProvider).revealedCount, 1);

      // Submit exact winning answer for default word (长颈鹿)
      final win = guessNotifier.submitInput('长颈鹿', isQuestion: false);
      expect(win.verdict, GuessVerdict.win);
      expect(win.score, 100);
      expect(container.read(ordinaryGuessProvider).isOpen, isFalse);
      expect(
        container.read(sessionProvider).currentUser.coins,
        greaterThan(initialCoins),
      );
    });

    test('Undercover Painter enforces role balance & stroke ownership', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final painter = container.read(undercoverPainterProvider.notifier);
      // 4 players must force spies == 1 and blank == false
      painter.startNewGame(playerCount: 4, spies: 2, blank: true);
      final state4 = container.read(undercoverPainterProvider);
      expect(state4.players.length, 4);
      expect(
        state4.players.where((p) => p.role == UndercoverRole.spy).length,
        1,
      );
      expect(
        state4.players.where((p) => p.role == UndercoverRole.blank).length,
        0,
      );

      // Add normalized stroke and undo
      painter.addStroke(const [
        StrokePoint(0.1, 0.2),
        StrokePoint(0.5, 0.6),
      ]);
      expect(container.read(undercoverPainterProvider).strokes.length, 1);
      painter.undoMyLastStroke();
      expect(container.read(undercoverPainterProvider).strokes, isEmpty);
    });
  });

  group('Chat Red Packets & Gallery Conversion', () {
    test('opening coin52 and phrase red packets credits wallet', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final chat = container.read(chatProvider.notifier);
      final coinsBefore = container.read(sessionProvider).currentUser.coins;

      // Phrase red packet (msg 98005) rejects wrong phrase
      final wrong = chat.openRedPacket(
        groupId: 1,
        messageId: 98005,
        phraseAnswer: '错误口令',
      );
      expect(wrong.success, isFalse);

      // Succeeds with exact phrase
      final okPhrase = chat.openRedPacket(
        groupId: 1,
        messageId: 98005,
        phraseAnswer: '摸鱼万岁',
      );
      expect(okPhrase.success, isTrue);
      expect(okPhrase.amount, 300);

      // Coin52 random red packet (msg 98007)
      final okRandom = chat.openRedPacket(groupId: 1, messageId: 98007);
      expect(okRandom.success, isTrue);
      expect(okRandom.amount, greaterThan(0));
      expect(
        container.read(sessionProvider).currentUser.coins,
        coinsBefore + okPhrase.amount + okRandom.amount,
      );

      // Convert message to gallery post
      final beforePosts = container.read(galleryProvider).posts.length;
      final newPostId = chat.convertMessageToGalleryPost(1, 98001);
      expect(newPostId, greaterThan(0));
      expect(container.read(galleryProvider).posts.length, beforePosts + 1);
    });
  });

  group('FishValleyNotifier', () {
    test('welcome gift, harvest, craft, and market sell update state & coins', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final valley = container.read(fishValleyProvider.notifier);
      final coins0 = container.read(sessionProvider).currentUser.coins;

      expect(valley.claimWelcomeGift(), isTrue);
      expect(valley.claimWelcomeGift(), isFalse); // one-time only
      expect(
        container.read(sessionProvider).currentUser.coins,
        coins0 + 1000000,
      );

      // Harvest ready plots (plots 0 & 1 are ready in DemoSeed)
      final harvestMsg = valley.harvestAllReady();
      expect(harvestMsg, contains('一键收菜完成'));

      // Craft strawberry jam (requires strawberry x2, we have plenty)
      final craftMsg = valley.craftItem('strawberry_jam');
      expect(craftMsg, contains('加工成功'));

      // Sell crafted strawberry jam
      final coinsBeforeSell = container.read(sessionProvider).currentUser.coins;
      final sellMsg = valley.sellItem('craft_strawberry_jam', 1);
      expect(sellMsg, contains('卖出'));
      expect(
        container.read(sessionProvider).currentUser.coins,
        greaterThan(coinsBeforeSell),
      );

      // Advance island day
      final dayBefore = container.read(fishValleyProvider).islandDay;
      valley.advanceIslandDay();
      expect(container.read(fishValleyProvider).islandDay, dayBefore + 1);
    });
  });
}
