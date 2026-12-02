import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../mock_data/demo_seed.dart';
import '../models/guess_model.dart';
import 'session_repository.dart';

/// Pure-Dart 1:1 port of `jinhuan-guess` normalization and Wordle char matcher.
class GuessScoringEngine {
  GuessScoringEngine._();

  static final RegExp _stripPattern = RegExp(
    r'[\s\p{P}\p{Z}]',
    unicode: true,
  );

  static String normalizeAnswer(String raw) {
    return raw.trim().toLowerCase().replaceAll(_stripPattern, '');
  }

  /// Wordle-style per-character feedback (`correct` green, `present` amber, `none`).
  static List<GuessCharMatch> computeCharacterMatches(
    String guess,
    String target,
  ) {
    final normTarget = normalizeAnswer(target);
    final targetChars = normTarget.runes.map(String.fromCharCode).toList();
    final targetSet = targetChars.toSet();

    final guessRunes = guess.runes.map(String.fromCharCode).toList();
    var normPos = 0;
    final matches = <GuessCharMatch>[];

    for (final ch in guessRunes) {
      final normCh = normalizeAnswer(ch);
      if (normCh.isEmpty) {
        matches.add(GuessCharMatch(char: ch, status: GuessCharStatus.none));
        continue;
      }
      if (normPos < targetChars.length && targetChars[normPos] == normCh) {
        matches.add(GuessCharMatch(char: ch, status: GuessCharStatus.correct));
      } else if (targetSet.contains(normCh)) {
        matches.add(GuessCharMatch(char: ch, status: GuessCharStatus.present));
      } else {
        matches.add(GuessCharMatch(char: ch, status: GuessCharStatus.none));
      }
      normPos += 1;
    }
    return matches;
  }

  /// Deterministic literal question checker (0 AI cost, per `substring.ts`).
  static ({GuessVerdict verdict, String reply})? checkLiteralQuestion(
    String question,
    String primaryAnswer,
  ) {
    final q = question.trim();
    final normAns = normalizeAnswer(primaryAnswer);
    final chars = normAns.runes.map(String.fromCharCode).toList();

    // substring("X") or substring('X')
    final subMatch = RegExp(
      r'''substring\(\s*["'](.+?)["']\s*\)''',
      caseSensitive: false,
    ).firstMatch(q);
    if (subMatch != null) {
      final needle = normalizeAnswer(subMatch.group(1)!);
      final hit = needle.isNotEmpty && normAns.contains(needle);
      return (
        verdict: hit ? GuessVerdict.yes : GuessVerdict.no,
        reply: hit ? '包含。· 字词核验，不消耗 AI' : '不包含。· 字词核验，不消耗 AI',
      );
    }

    // Length check: "答案有三个字吗" / "有3个字吗"
    final lenMatch = RegExp(r'有\s*([一二三四五六七八九十\d]+)\s*个?字').firstMatch(q);
    if (lenMatch != null) {
      final askedLen = _parseZhNumber(lenMatch.group(1)!);
      if (askedLen != null) {
        final hit = chars.length == askedLen;
        return (
          verdict: hit ? GuessVerdict.yes : GuessVerdict.no,
          reply: hit ? '是。· 字数核验，不消耗 AI' : '不是。· 字数核验，不消耗 AI',
        );
      }
    }

    // Position check: "第一个字是长吗" / "最后一个字是鹿吗"
    final posMatch = RegExp(
      r'第\s*([一二三四五六七八\d]+)\s*个?字\s*(不是|是)\s*[「"“]?([^\s「」"”吗？?])[」"”]?',
    ).firstMatch(q);
    if (posMatch != null) {
      final idx = _parseZhNumber(posMatch.group(1)!);
      final negated = posMatch.group(2) == '不是';
      final expected = normalizeAnswer(posMatch.group(3)!);
      if (idx != null && idx >= 1 && idx <= chars.length) {
        final actual = chars[idx - 1] == expected;
        final hit = negated ? !actual : actual;
        return (
          verdict: hit ? GuessVerdict.yes : GuessVerdict.no,
          reply: hit ? '是。· 字位核验，不消耗 AI' : '不是。· 字位核验，不消耗 AI',
        );
      }
      return (
        verdict: GuessVerdict.unknown,
        reply: '超出字数范围，无法判断。',
      );
    }

    final lastMatch = RegExp(
      r'最后一个字\s*(不是|是)\s*[「"“]?([^\s「」"”吗？?])[」"”]?',
    ).firstMatch(q);
    if (lastMatch != null && chars.isNotEmpty) {
      final negated = lastMatch.group(1) == '不是';
      final expected = normalizeAnswer(lastMatch.group(2)!);
      final actual = chars.last == expected;
      final hit = negated ? !actual : actual;
      return (
        verdict: hit ? GuessVerdict.yes : GuessVerdict.no,
        reply: hit ? '是。· 字位核验，不消耗 AI' : '不是。· 字位核验，不消耗 AI',
      );
    }

    // Substring containment: "有鹿字吗" / "包含「长」吗"
    final hasMatch = RegExp(
      r'(?:包含|含有|有)\s*[「"“]?([^\s「」"”字吗？?]{1,3})[」"”]?\s*字?吗',
    ).firstMatch(q);
    if (hasMatch != null) {
      final token = normalizeAnswer(hasMatch.group(1)!);
      const metaWords = {'汉字', '英文', '数字', '简体', '繁体', '动物', '植物', '食物'};
      if (token.isNotEmpty && !metaWords.contains(token)) {
        final hit = normAns.contains(token);
        return (
          verdict: hit ? GuessVerdict.yes : GuessVerdict.no,
          reply: hit ? '包含。· 字词核验，不消耗 AI' : '不包含。· 字词核验，不消耗 AI',
        );
      }
    }

    return null;
  }

  /// Offline semantic similarity scorer (0..99; 100 reserved strictly for exact win).
  static int scoreSimilarity(String guess, GuessWordEntry entry) {
    final normGuess = normalizeAnswer(guess);
    if (normGuess.isEmpty) return 0;

    // 1. Direct lookup in curated semantic score table
    for (final kv in entry.semanticScores.entries) {
      final normKey = normalizeAnswer(kv.key);
      if (normKey == normGuess) {
        return kv.value.clamp(1, 99);
      }
      if (normGuess.contains(normKey) || normKey.contains(normGuess)) {
        return (kv.value - 6).clamp(10, 94);
      }
    }

    // 2. Character overlap bonus with primary answer
    final targetChars = normalizeAnswer(entry.primaryAnswer).runes.toSet();
    final guessChars = normGuess.runes.toSet();
    final overlap = targetChars.intersection(guessChars).length;
    if (overlap > 0) {
      final ratio = overlap / max(targetChars.length, guessChars.length);
      return (45 + (ratio * 46).round()).clamp(48, 93);
    }

    // 3. Category/attribute keyword resonance
    for (final attr in entry.attributes.entries) {
      if (attr.value && normGuess.contains(attr.key)) {
        return 42;
      }
    }

    // 4. Deterministic low-similarity score based on hash (5..28%)
    var hash = 0;
    for (final r in normGuess.runes) {
      hash = (hash * 31 + r) & 0x7fffffff;
    }
    return 6 + (hash % 23);
  }

  static ({GuessVerdict verdict, String reply}) evaluateYesNo(
    String question,
    GuessWordEntry entry,
  ) {
    final literal = checkLiteralQuestion(question, entry.primaryAnswer);
    if (literal != null) return literal;

    final q = question.trim();
    if (q.contains('是什么') || q.contains('哪一个') || q.contains('叫什么')) {
      return (
        verdict: GuessVerdict.notQuestion,
        reply: '这不是可回答是非的问题，请换成明确的是非提问。',
      );
    }

    for (final attr in entry.attributes.entries) {
      if (q.contains(attr.key)) {
        final ans = attr.value;
        return (
          verdict: ans ? GuessVerdict.yes : GuessVerdict.no,
          reply: ans ? '是。' : '不是。',
        );
      }
    }

    if (q.contains(entry.category.substring(0, 2))) {
      return (verdict: GuessVerdict.yes, reply: '是。');
    }

    return (
      verdict: GuessVerdict.unknown,
      reply: '无法判断，请补充更明确的是非条件。',
    );
  }

  static int? _parseZhNumber(String s) {
    final parsed = int.tryParse(s);
    if (parsed != null) return parsed;
    const map = {
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
      '十': 10,
    };
    return map[s];
  }
}

// ============================================================================
// Ordinary Guess Riverpod Notifier
// ============================================================================

class OrdinaryGuessNotifier extends Notifier<GuessRoomState> {
  final Random _rng = Random();
  int _wordIndex = 0;
  int _msgSeq = 100;
  final Map<String, GuessWordEntry> _customWords = {};

  @override
  GuessRoomState build() {
    return _createSeededRound(DemoSeed.guessWordBank.first, seededHistory: true);
  }

  GuessWordEntry get _currentWord {
    return _customWords[state.currentWordId] ??
        DemoSeed.guessWordBank.firstWhere(
          (w) => w.id == state.currentWordId,
          orElse: () => DemoSeed.guessWordBank.first,
        );
  }

  GuessRoomState _createSeededRound(
    GuessWordEntry entry, {
    bool seededHistory = false,
    GuessResponseMode responseMode = GuessResponseMode.similarity,
    int rewardCoins = 2000,
    int minutes = 20,
    int winnerSlots = 3,
    String ownerName = '欢欢AI',
  }) {
    final now = DateTime.now();
    final chars = entry.primaryAnswer.runes.map(String.fromCharCode).toList();
    final initialHints = entry.hints.isNotEmpty
        ? [
            GuessHint(
              ordinal: 1,
              text: entry.hints.first,
              source: 'ai',
              unlockedAt: now.subtract(const Duration(minutes: 4)),
            ),
          ]
        : const <GuessHint>[];

    final attempts = <GuessAttempt>[];
    final facts = <GuessAttempt>[];
    final negatives = <GuessAttempt>[];
    final players = <GuessPlayerRank>[];
    final sidebar = <GuessSidebarMsg>[];

    if (seededHistory) {
      attempts.addAll([
        GuessAttempt(
          id: 'seed_a1',
          userId: DemoSeed.nightCat.id,
          userName: DemoSeed.nightCat.name,
          text: '梅花鹿',
          score: 85,
          verdict: GuessVerdict.similarity,
          aiReply: '相关度 85% · 非常接近！',
          charMatches: GuessScoringEngine.computeCharacterMatches(
            '梅花鹿',
            entry.primaryAnswer,
          ),
          reviewStatus: 'verified',
          createdAt: now.subtract(const Duration(minutes: 3)),
        ),
        GuessAttempt(
          id: 'seed_a2',
          userId: DemoSeed.painterFish.id,
          userName: DemoSeed.painterFish.name,
          text: '斑马',
          score: 78,
          verdict: GuessVerdict.similarity,
          aiReply: '相关度 78% · 同属非洲草原动物',
          charMatches: GuessScoringEngine.computeCharacterMatches(
            '斑马',
            entry.primaryAnswer,
          ),
          reviewStatus: 'verified',
          createdAt: now.subtract(const Duration(minutes: 5)),
        ),
        GuessAttempt(
          id: 'seed_a3',
          userId: DemoSeed.moyuMaster.id,
          userName: DemoSeed.moyuMaster.name,
          text: '大象',
          score: 64,
          verdict: GuessVerdict.similarity,
          aiReply: '相关度 64%',
          charMatches: GuessScoringEngine.computeCharacterMatches(
            '大象',
            entry.primaryAnswer,
          ),
          createdAt: now.subtract(const Duration(minutes: 6)),
        ),
      ]);
      facts.add(
        GuessAttempt(
          id: 'seed_f1',
          userId: DemoSeed.moyuMaster.id,
          userName: DemoSeed.moyuMaster.name,
          text: '是生活在草原上的动物吗？',
          isQuestion: true,
          verdict: GuessVerdict.yes,
          aiReply: '是。',
          createdAt: now.subtract(const Duration(minutes: 7)),
        ),
      );
      negatives.add(
        GuessAttempt(
          id: 'seed_n1',
          userId: DemoSeed.valleyTycoon.id,
          userName: DemoSeed.valleyTycoon.name,
          text: '答案会飞吗？',
          isQuestion: true,
          verdict: GuessVerdict.no,
          aiReply: '不是。',
          createdAt: now.subtract(const Duration(minutes: 6)),
        ),
      );
      players.addAll([
        GuessPlayerRank(
          userId: DemoSeed.nightCat.id,
          name: DemoSeed.nightCat.name,
          bestScore: 85,
          title: '灵感猎手',
          badge: '✥',
          level: 3,
        ),
        GuessPlayerRank(
          userId: DemoSeed.painterFish.id,
          name: DemoSeed.painterFish.name,
          bestScore: 78,
          title: '识词达人',
          badge: '✦',
          level: 2,
        ),
        GuessPlayerRank(
          userId: DemoSeed.moyuMaster.id,
          name: DemoSeed.moyuMaster.name,
          bestScore: 64,
          title: '猜词新星',
          badge: '✧',
          level: 1,
        ),
      ]);
      sidebar.addAll([
        GuessSidebarMsg(
          id: 1,
          userId: DemoSeed.aiHuanhuan.id,
          userName: '系统',
          body: '新的一轮「普通猜词」已开启！总奖池 $rewardCoins D币，本局触发随机幸运福袋 🎁',
          createdAt: now.subtract(const Duration(minutes: 8)),
          isSystem: true,
        ),
        GuessSidebarMsg(
          id: 2,
          userId: DemoSeed.nightCat.id,
          userName: DemoSeed.nightCat.name,
          body: '梅花鹿直接 85% 还中了一个绿字「鹿」，答案呼之欲出了！',
          createdAt: now.subtract(const Duration(minutes: 2)),
        ),
      ]);
    }

    return GuessRoomState(
      roundId: 'round_${now.millisecondsSinceEpoch}',
      messageId: 52000 + _wordIndex,
      state: 'open',
      responseMode: responseMode,
      answerLength: chars.length,
      maskedLetters: List<String?>.filled(chars.length, null),
      revealedCount: 0,
      rewardCoins: rewardCoins,
      winnerSlots: winnerSlots,
      claimedSlots: 0,
      hiddenWinners: winnerSlots > 1 ? 1 : 0,
      guessCount: attempts.length,
      questionCount: facts.length + negatives.length,
      aiCount: attempts.length + facts.length + negatives.length,
      ownerName: ownerName,
      createdAt: now.subtract(Duration(minutes: seededHistory ? 8 : 0)),
      endsAt: now.add(Duration(minutes: minutes)),
      hints: initialHints,
      nextHintAt: 5,
      attempts: attempts,
      facts: facts,
      negatives: negatives,
      players: players,
      sidebarMessages: sidebar,
      prediction: GuessPrediction(
        enabled: true,
        totalPool: seededHistory ? 900 : 0,
        betCount: seededHistory ? 3 : 0,
        stakesByTarget: seededHistory
            ? {
                DemoSeed.nightCat.id: 400,
                DemoSeed.painterFish.id: 300,
                DemoSeed.moyuMaster.id: 200,
              }
            : const {},
      ),
      luckybag: GuessLuckybag(
        active: true,
        totalCoins: 666,
        participantCount: seededHistory ? 4 : 1,
        capacity: 666,
      ),
      onlineCount: 42 + _rng.nextInt(15),
      participantCount: seededHistory ? 6 : 1,
      myTotalWins: seededHistory ? 3 : state.myTotalWins,
      currentWordId: entry.id,
      latestBanner: seededHistory
          ? '最新回答：深夜代码猫「梅花鹿」→ 相关度 85%'
          : '新一局已开始，快来猜词或问是非！',
    );
  }

  /// Submit either a guess (`isQuestion == false`) or Yes/No question (`isQuestion == true`).
  GuessAttempt submitInput(String rawText, {required bool isQuestion}) {
    final text = rawText.trim();
    final me = ref.read(sessionProvider).currentUser;
    final entry = _currentWord;
    final now = DateTime.now();

    if (!state.isOpen || text.isEmpty) {
      return GuessAttempt(
        id: 'noop_${now.millisecondsSinceEpoch}',
        userId: me.id,
        userName: me.displayName,
        text: text,
        isQuestion: isQuestion,
        aiReply: '本局已结束，点击「发起新一局」继续玩！',
        createdAt: now,
      );
    }

    if (isQuestion) {
      final res = GuessScoringEngine.evaluateYesNo(text, entry);
      final attempt = GuessAttempt(
        id: 'q_${now.millisecondsSinceEpoch}',
        userId: me.id,
        userName: me.displayName,
        userAvatar: me.avatar,
        text: text,
        isQuestion: true,
        verdict: res.verdict,
        aiReply: res.reply,
        createdAt: now,
      );
      final nextFacts = res.verdict == GuessVerdict.yes
          ? [attempt, ...state.facts]
          : state.facts;
      final nextNegs = res.verdict == GuessVerdict.no
          ? [attempt, ...state.negatives]
          : state.negatives;

      final lucky = state.luckybag.active && !state.luckybag.joined
          ? state.luckybag.copyWith(
              joined: true,
              participantCount: state.luckybag.participantCount + 1,
            )
          : state.luckybag;

      state = state.copyWith(
        questionCount: state.questionCount + 1,
        aiCount: state.aiCount + (res.reply.contains('不消耗 AI') ? 0 : 1),
        facts: nextFacts,
        negatives: nextNegs,
        luckybag: lucky,
        latestBanner: '最新问答：${me.displayName}「$text」→ ${res.reply}',
      );
      _maybeAutoUnlockHint();
      return attempt;
    }

    // Guess mode: check exact win first!
    final normGuess = GuessScoringEngine.normalizeAnswer(text);
    final isWin = entry.answers.any(
      (ans) => GuessScoringEngine.normalizeAnswer(ans) == normGuess,
    );
    final charMatches = GuessScoringEngine.computeCharacterMatches(
      text,
      entry.primaryAnswer,
    );

    if (isWin) {
      final rank = state.claimedSlots + 1;
      final rewardShare = rank == 1
          ? (state.rewardCoins * 0.6).round()
          : (state.rewardCoins * 0.25).round();
      final winAttempt = GuessAttempt(
        id: 'win_${now.millisecondsSinceEpoch}',
        userId: me.id,
        userName: me.displayName,
        userAvatar: me.avatar,
        text: text,
        score: 100,
        verdict: GuessVerdict.win,
        aiReply: '🎉 恭喜第 $rank 位猜中！获得 $rewardShare D币',
        charMatches: charMatches,
        reviewStatus: 'verified',
        createdAt: now,
      );

      ref.read(sessionProvider.notifier).adjustCoins(rewardShare);

      // Settle luckybag bonus if joined/active
      var nextLucky = state.luckybag;
      var luckyBonus = 0;
      if (nextLucky.active && !nextLucky.settled) {
        luckyBonus = 88 + _rng.nextInt(160);
        ref.read(sessionProvider.notifier).adjustCoins(luckyBonus);
        nextLucky = nextLucky.copyWith(
          joined: true,
          settled: true,
          myPayout: luckyBonus,
        );
      }

      // Settle prediction bet if user bet on winner
      final pred = state.prediction;
      if (pred.myTargetId != null && pred.myStake > 0) {
        if (pred.myTargetId == me.id) {
          final payout = (pred.myStake * pred.oddsFor(me.id)).round();
          ref.read(sessionProvider.notifier).adjustCoins(payout);
        }
      }

      final updatedPlayers = _upsertPlayerRank(
        state.players,
        userId: me.id,
        name: me.displayName,
        score: 100,
        winnerRank: rank,
      );
      final sysMsg = GuessSidebarMsg(
        id: ++_msgSeq,
        userId: DemoSeed.aiHuanhuan.id,
        userName: '系统',
        body:
            '🎉 ${me.displayName} 第 $rank 位猜中答案「${entry.primaryAnswer}」！奖励 $rewardShare D币${luckyBonus > 0 ? ' + 福袋 $luckyBonus D币' : ''}',
        createdAt: now,
        isSystem: true,
        systemWinnerRank: rank,
        systemRewardCoins: rewardShare,
      );

      final allLetters =
          entry.primaryAnswer.runes.map(String.fromCharCode).toList();
      state = state.copyWith(
        state: 'closed',
        claimedSlots: rank,
        guessCount: state.guessCount + 1,
        maskedLetters: allLetters,
        revealedCount: allLetters.length,
        revealedAnswer: entry.primaryAnswer,
        explanation: entry.explanation,
        attempts: [winAttempt, ...state.attempts],
        players: updatedPlayers,
        sidebarMessages: [...state.sidebarMessages, sysMsg],
        prediction: pred.copyWith(closed: true),
        luckybag: nextLucky,
        myTotalWins: state.myTotalWins + 1,
        latestBanner: '🎉 恭喜猜中「${entry.primaryAnswer}」！+$rewardShare D币',
      );
      return winAttempt;
    }

    // Non-winning guess -> compute similarity + Wordle matches
    final score = state.responseMode == GuessResponseMode.yesno
        ? 0
        : GuessScoringEngine.scoreSimilarity(text, entry);
    final reply = state.responseMode == GuessResponseMode.yesno
        ? '还没猜中，可以继续提问或猜答案。'
        : (score >= 80
              ? '相关度 $score% · 滚烫！答案就在眼前！'
              : score >= 55
              ? '相关度 $score% · 方向很对'
              : '相关度 $score%');

    final attempt = GuessAttempt(
      id: 'g_${now.millisecondsSinceEpoch}',
      userId: me.id,
      userName: me.displayName,
      userAvatar: me.avatar,
      text: text,
      score: score,
      verdict: GuessVerdict.similarity,
      aiReply: reply,
      charMatches: charMatches,
      createdAt: now,
    );

    final nextAttempts = [...state.attempts, attempt]
      ..sort((a, b) => b.score.compareTo(a.score));

    final updatedPlayers = _upsertPlayerRank(
      state.players,
      userId: me.id,
      name: me.displayName,
      score: score,
    );

    final lucky = state.luckybag.active && !state.luckybag.joined
        ? state.luckybag.copyWith(
            joined: true,
            participantCount: state.luckybag.participantCount + 1,
          )
        : state.luckybag;

    state = state.copyWith(
      guessCount: state.guessCount + 1,
      aiCount: state.aiCount + 1,
      attempts: nextAttempts,
      players: updatedPlayers,
      luckybag: lucky,
      latestBanner: '最新回答：${me.displayName}「$text」→ $reply',
    );
    _maybeAutoUnlockHint();
    return attempt;
  }

  /// Unlock the next staged hint from the current word entry.
  String? requestHint() {
    final entry = _currentWord;
    if (state.hints.length >= entry.hints.length) {
      return null;
    }
    final nextIdx = state.hints.length;
    final hint = GuessHint(
      ordinal: nextIdx + 1,
      text: entry.hints[nextIdx],
      source: 'ai',
      unlockedAt: DateTime.now(),
    );
    state = state.copyWith(
      hints: [...state.hints, hint],
      nextHintAt: state.guessCount + state.questionCount + 5,
      latestBanner: '💡 新线索 #${hint.ordinal} 已公开：${hint.text}',
    );
    return hint.text;
  }

  void appendManualHint(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final hint = GuessHint(
      ordinal: state.hints.length + 1,
      text: clean,
      source: 'owner',
      unlockedAt: DateTime.now(),
    );
    state = state.copyWith(
      hints: [...state.hints, hint],
      latestBanner: '📌 题主追加线索：${hint.text}',
    );
  }

  /// Reveal one random hidden letter (halfway letter-reveal mechanic).
  void revealNextLetter() {
    if (!state.isOpen) return;
    final chars =
        _currentWord.primaryAnswer.runes.map(String.fromCharCode).toList();
    final hiddenIndices = <int>[];
    for (var i = 0; i < state.maskedLetters.length; i++) {
      if (state.maskedLetters[i] == null) hiddenIndices.add(i);
    }
    // Spec invariant: always retain at least 1 hidden character until round ends.
    if (hiddenIndices.length <= 1) return;

    final pick = hiddenIndices[_rng.nextInt(hiddenIndices.length)];
    final updated = [...state.maskedLetters];
    updated[pick] = chars[pick];
    state = state.copyWith(
      maskedLetters: updated,
      revealedCount: state.revealedCount + 1,
      latestBanner: '🔤 半程揭字已触发：公开第 ${pick + 1} 个字「${chars[pick]}」',
    );
  }

  /// Place a prediction bet (`押TA`) on who will win 1st place.
  String placePrediction({required int targetId, required int stakeCoins}) {
    if (!state.isOpen || state.prediction.closed) {
      return '本局竞猜已封盘';
    }
    if (state.prediction.myTargetId != null) {
      return '每局仅可下注一次哦';
    }
    if (stakeCoins < 100 || stakeCoins > 100000) {
      return '下注金额须在 100 – 100,000 D币之间';
    }
    final me = ref.read(sessionProvider).currentUser;
    if (me.coins < stakeCoins) {
      return 'D币余额不足';
    }

    ref.read(sessionProvider.notifier).adjustCoins(-stakeCoins);
    final nextStakes = Map<int, int>.from(state.prediction.stakesByTarget);
    nextStakes[targetId] = (nextStakes[targetId] ?? 0) + stakeCoins;

    state = state.copyWith(
      prediction: state.prediction.copyWith(
        totalPool: state.prediction.totalPool + stakeCoins,
        betCount: state.prediction.betCount + 1,
        myTargetId: targetId,
        myStake: stakeCoins,
        stakesByTarget: nextStakes,
      ),
    );
    return '已下注 $stakeCoins D币，静候揭晓！';
  }

  void sendSidebarMessage(String body) {
    final clean = body.trim();
    if (clean.isEmpty) return;
    final me = ref.read(sessionProvider).currentUser;
    final msg = GuessSidebarMsg(
      id: ++_msgSeq,
      userId: me.id,
      userName: me.displayName,
      userAvatar: me.avatar,
      body: clean,
      createdAt: DateTime.now(),
    );
    state = state.copyWith(
      sidebarMessages: [...state.sidebarMessages, msg],
    );
  }

  /// Reveal answer & close the current round early.
  void revealAndCloseRound() {
    final entry = _currentWord;
    final letters =
        entry.primaryAnswer.runes.map(String.fromCharCode).toList();
    state = state.copyWith(
      state: 'closed',
      maskedLetters: letters,
      revealedCount: letters.length,
      revealedAnswer: entry.primaryAnswer,
      explanation: entry.explanation,
      prediction: state.prediction.copyWith(closed: true),
      latestBanner: '本局已揭晓答案：${entry.primaryAnswer}',
    );
  }

  /// Start a brand new Ordinary Guess round (next bank word or custom word).
  void startNewRound({
    String? customAnswer,
    List<String>? customHints,
    GuessResponseMode responseMode = GuessResponseMode.similarity,
    int rewardCoins = 2000,
    int minutes = 20,
    int winnerSlots = 3,
  }) {
    late final GuessWordEntry entry;
    var ownerName = '欢欢AI';

    if (customAnswer != null && customAnswer.trim().isNotEmpty) {
      final clean = customAnswer.trim();
      final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
      entry = GuessWordEntry(
        id: id,
        answers: [clean],
        category: '自定义出题',
        hints: (customHints != null && customHints.isNotEmpty)
            ? customHints
            : ['自定义词', '共${clean.runes.length}个字', '试试问是非'],
        explanation: '本局由玩家自定义出题，谜底为「$clean」。',
        attributes: const {},
        semanticScores: const {},
      );
      _customWords[id] = entry;
      ownerName = ref.read(sessionProvider).currentUser.displayName;
    } else {
      _wordIndex = (_wordIndex + 1) % DemoSeed.guessWordBank.length;
      entry = DemoSeed.guessWordBank[_wordIndex];
    }

    state = _createSeededRound(
      entry,
      seededHistory: false,
      responseMode: responseMode,
      rewardCoins: rewardCoins,
      minutes: minutes,
      winnerSlots: winnerSlots,
      ownerName: ownerName,
    );
  }

  void _maybeAutoUnlockHint() {
    final total = state.guessCount + state.questionCount;
    if (total >= state.nextHintAt) {
      requestHint();
    }
  }

  List<GuessPlayerRank> _upsertPlayerRank(
    List<GuessPlayerRank> current, {
    required int userId,
    required String name,
    required int score,
    int? winnerRank,
  }) {
    final list = [...current];
    final idx = list.indexWhere((p) => p.userId == userId);
    if (idx >= 0) {
      final existing = list[idx];
      list[idx] = existing.copyWith(
        bestScore: max(existing.bestScore, score),
        winnerRank: winnerRank ?? existing.winnerRank,
      );
    } else {
      list.add(
        GuessPlayerRank(
          userId: userId,
          name: name,
          bestScore: score,
          winnerRank: winnerRank,
          title: '猜词新星',
          badge: '✧',
          level: 1,
        ),
      );
    }
    list.sort((a, b) {
      if (a.winnerRank != null && b.winnerRank != null) {
        return a.winnerRank!.compareTo(b.winnerRank!);
      }
      if (a.winnerRank != null) return -1;
      if (b.winnerRank != null) return 1;
      return b.bestScore.compareTo(a.bestScore);
    });
    return list;
  }
}

final ordinaryGuessProvider =
    NotifierProvider<OrdinaryGuessNotifier, GuessRoomState>(
      OrdinaryGuessNotifier.new,
    );

// ============================================================================
// Undercover Painter (卧底画家) Riverpod Notifier
// ============================================================================

class UndercoverPainterNotifier extends Notifier<UndercoverPainterState> {
  final Random _rng = Random();
  int _strokeSeq = 1;
  int _pairIdx = 0;

  @override
  UndercoverPainterState build() {
    return _buildLobbyState();
  }

  UndercoverPainterState _buildLobbyState() {
    final me = DemoSeed.currentUser;
    return UndercoverPainterState(
      roomId: 'draw_room_local',
      phase: UndercoverPhase.lobby,
      players: [
        UndercoverPlayer(
          id: me.id,
          seatNumber: 1,
          name: me.displayName,
          colorHex: UndercoverPainterState.drawColors[0],
          isBot: false,
        ),
        UndercoverPlayer(
          id: DemoSeed.painterFish.id,
          seatNumber: 2,
          name: DemoSeed.painterFish.name,
          colorHex: UndercoverPainterState.drawColors[1],
          isBot: true,
        ),
        UndercoverPlayer(
          id: DemoSeed.nightCat.id,
          seatNumber: 3,
          name: DemoSeed.nightCat.name,
          colorHex: UndercoverPainterState.drawColors[2],
          isBot: true,
        ),
        UndercoverPlayer(
          id: DemoSeed.moyuMaster.id,
          seatNumber: 4,
          name: DemoSeed.moyuMaster.name,
          colorHex: UndercoverPainterState.drawColors[3],
          isBot: true,
        ),
        UndercoverPlayer(
          id: DemoSeed.valleyTycoon.id,
          seatNumber: 5,
          name: DemoSeed.valleyTycoon.name,
          colorHex: UndercoverPainterState.drawColors[4],
          isBot: true,
        ),
      ],
    );
  }

  /// Start a new Undercover Painter game enforcing `drawing-engine.ts` balance rules.
  void startNewGame({
    int playerCount = 5,
    int spies = 1,
    bool blank = false,
    bool passAndPlay = false,
    int drawSeconds = 20,
    UndercoverWordPair? customPair,
  }) {
    final n = playerCount.clamp(3, 8);
    // Exact role balance invariant from spec-guess.md §2.2.1:
    // 3-4 players: spies = 1, blank = false
    // 5-8 players: spies + blank < ordinary
    final effectiveSpies = n <= 4 ? 1 : spies.clamp(1, 2);
    final effectiveBlank = n <= 4
        ? false
        : (blank && (effectiveSpies + 1 < n - effectiveSpies - 1));

    final pair = customPair ??
        DemoSeed.undercoverWordPairs[_pairIdx++ %
            DemoSeed.undercoverWordPairs.length];

    final me = ref.read(sessionProvider).currentUser;
    final botPool = [
      DemoSeed.painterFish,
      DemoSeed.nightCat,
      DemoSeed.moyuMaster,
      DemoSeed.valleyTycoon,
      DemoSeed.adminK,
      DemoSeed.aiHuanhuan,
    ];

    final roles = <UndercoverRole>[
      for (var i = 0; i < effectiveSpies; i++) UndercoverRole.spy,
      if (effectiveBlank) UndercoverRole.blank,
    ];
    while (roles.length < n) {
      roles.add(UndercoverRole.ordinary);
    }
    roles.shuffle(_rng);

    final players = <UndercoverPlayer>[];
    for (var i = 0; i < n; i++) {
      final role = roles[i];
      final word = switch (role) {
        UndercoverRole.ordinary => pair.ordinaryWord,
        UndercoverRole.spy => pair.spyWord,
        UndercoverRole.blank => null,
      };
      final isFirst = i == 0;
      final bot = (i >= 1 && i - 1 < botPool.length) ? botPool[i - 1] : null;
      players.add(
        UndercoverPlayer(
          id: passAndPlay
              ? (2000 + i)
              : (isFirst ? me.id : (bot?.id ?? (3000 + i))),
          seatNumber: i + 1,
          name: passAndPlay
              ? (isFirst ? me.displayName : '玩家 ${i + 1}')
              : (isFirst ? me.displayName : (bot?.name ?? '画手 ${i + 1}')),
          colorHex: UndercoverPainterState.drawColors[i],
          isBot: !passAndPlay && !isFirst,
          alive: true,
          role: role,
          word: word,
        ),
      );
    }

    state = UndercoverPainterState(
      roomId: 'draw_${DateTime.now().millisecondsSinceEpoch}',
      phase: passAndPlay ? UndercoverPhase.handoff : UndercoverPhase.drawing,
      passAndPlay: passAndPlay,
      round: 1,
      turnIndex: 0,
      drawSeconds: drawSeconds,
      remainingSeconds: drawSeconds,
      players: players,
      strokes: const [],
      ordinaryWord: pair.ordinaryWord,
      spyWord: pair.spyWord,
      selectedBrushWidth: 5,
      wordRevealed: !passAndPlay,
    );
  }

  void confirmHandoff() {
    if (state.phase != UndercoverPhase.handoff) return;
    state = state.copyWith(
      phase: UndercoverPhase.drawing,
      wordRevealed: false,
    );
  }

  void toggleWordVisibility() {
    state = state.copyWith(wordRevealed: !state.wordRevealed);
  }

  void setBrushWidth(int width) {
    state = state.copyWith(selectedBrushWidth: width.clamp(1, 12));
  }

  /// Record a normalized `[0, 1]` stroke using the active player's fixed seat color.
  void addStroke(List<StrokePoint> rawPoints) {
    if (state.phase != UndercoverPhase.drawing) return;
    if (rawPoints.length < 2 || state.strokes.length >= 500) return;
    final painter = state.currentPlayer;
    if (painter == null || !painter.alive) return;

    // Downsample to <= 128 points per spec contract.
    final points = _downsample(rawPoints, 128);
    final stroke = DrawingStroke(
      id: 'st_${_strokeSeq++}',
      userId: painter.id,
      points: points,
      colorHex: painter.colorHex, // Server rule: always force seat color
      width: state.selectedBrushWidth,
    );
    state = state.copyWith(strokes: [...state.strokes, stroke]);
  }

  /// Undo the active player's most recent stroke only (does not remove others').
  void undoMyLastStroke() {
    if (state.phase != UndercoverPhase.drawing) return;
    final painter = state.currentPlayer;
    if (painter == null) return;
    final list = [...state.strokes];
    for (var i = list.length - 1; i >= 0; i--) {
      if (list[i].userId == painter.id) {
        list.removeAt(i);
        state = state.copyWith(strokes: list);
        return;
      }
    }
  }

  void clearCanvas() {
    state = state.copyWith(strokes: const []);
  }

  /// Advance to the next alive player's turn; auto-draws strokes for bots!
  void nextTurn() {
    if (state.phase != UndercoverPhase.drawing) return;
    final players = state.players;
    if (players.isEmpty) return;

    var nextIdx = state.turnIndex;
    var nextRound = state.round;
    for (var step = 0; step < players.length; step++) {
      nextIdx += 1;
      if (nextIdx >= players.length) {
        nextIdx = 0;
        nextRound += 1;
      }
      if (players[nextIdx].alive) break;
    }

    final nextPlayer = players[nextIdx];
    state = state.copyWith(
      round: nextRound,
      turnIndex: nextIdx,
      remainingSeconds: state.drawSeconds,
      phase: state.passAndPlay
          ? UndercoverPhase.handoff
          : UndercoverPhase.drawing,
      wordRevealed: !state.passAndPlay,
    );

    if (nextPlayer.isBot && state.phase == UndercoverPhase.drawing) {
      _performBotDrawing(nextPlayer);
    }
  }

  /// Called by UI 1-second timer during drawing/vote phases.
  void tickSecond() {
    if (state.phase == UndercoverPhase.drawing) {
      if (state.remainingSeconds <= 1) {
        nextTurn();
      } else {
        state = state.copyWith(remainingSeconds: state.remainingSeconds - 1);
      }
    } else if (state.phase == UndercoverPhase.vote) {
      if (state.voteSeconds <= 1) {
        _finalizeVote();
      } else {
        state = state.copyWith(voteSeconds: state.voteSeconds - 1);
      }
    }
  }

  void startVote() {
    if (state.phase != UndercoverPhase.drawing) return;
    final candidates = state.alivePlayers.map((p) => p.id).toList();
    state = state.copyWith(
      phase: UndercoverPhase.vote,
      voteRun: 1,
      voteSeconds: 20,
      voteCandidates: candidates,
      votes: const {},
    );
  }

  void castVote(int targetUserId, {int? voterUserId}) {
    if (state.phase != UndercoverPhase.vote) return;
    if (!state.voteCandidates.contains(targetUserId)) return;

    final voter = voterUserId ??
        (state.passAndPlay ? state.currentPlayer?.id : state.humanPlayer?.id);
    if (voter == null) return;

    final updatedVotes = Map<int, int>.from(state.votes)..[voter] = targetUserId;

    // In solo-vs-bots mode, bots immediately cast their votes after the human votes!
    if (!state.passAndPlay) {
      for (final bot in state.alivePlayers.where((p) => p.isBot)) {
        if (updatedVotes.containsKey(bot.id)) continue;
        final choices = state.voteCandidates.where((id) => id != bot.id).toList();
        if (choices.isEmpty) continue;
        // Slight bias toward suspicious / spy players on round >= 3
        final spiesInPool = state.alivePlayers
            .where((p) => p.role != UndercoverRole.ordinary && choices.contains(p.id))
            .toList();
        final pick = (spiesInPool.isNotEmpty && _rng.nextDouble() < 0.45)
            ? spiesInPool[_rng.nextInt(spiesInPool.length)].id
            : choices[_rng.nextInt(choices.length)];
        updatedVotes[bot.id] = pick;
      }
    }

    state = state.copyWith(votes: updatedVotes);
    if (updatedVotes.length >= state.alivePlayers.length || !state.passAndPlay) {
      _finalizeVote();
    }
  }

  void finishGame() {
    state = state.copyWith(
      phase: UndercoverPhase.finished,
      winner: 'cancelled',
      wordRevealed: true,
    );
  }

  void returnToLobby() {
    state = _buildLobbyState();
  }

  void _performBotDrawing(UndercoverPlayer bot) {
    final word = bot.word ?? state.ordinaryWord;
    final strokes = DemoSeed.botSketchForWord(word, state.round + bot.seatNumber);
    final nextStrokes = [...state.strokes];
    for (final pts in strokes) {
      if (nextStrokes.length >= 500) break;
      // Add slight organic jitter so each bot's stroke feels hand-drawn.
      final jitterX = (_rng.nextDouble() - 0.5) * 0.08;
      final jitterY = (_rng.nextDouble() - 0.5) * 0.08;
      final shifted = pts
          .map(
            (p) => StrokePoint(
              (p.x + jitterX).clamp(0.04, 0.96),
              (p.y + jitterY).clamp(0.04, 0.96),
            ),
          )
          .toList();
      nextStrokes.add(
        DrawingStroke(
          id: 'bot_${_strokeSeq++}',
          userId: bot.id,
          points: shifted,
          colorHex: bot.colorHex,
          width: 4 + _rng.nextInt(3),
        ),
      );
    }
    state = state.copyWith(strokes: nextStrokes);
  }

  void _finalizeVote() {
    final tallies = <int, int>{};
    for (final target in state.votes.values) {
      tallies[target] = (tallies[target] ?? 0) + 1;
    }

    if (tallies.isEmpty) {
      state = state.copyWith(
        phase: UndercoverPhase.drawing,
        lastVoteResult: UndercoverVoteResult(
          round: state.round,
          informational: state.round < 4,
          tallies: const {},
          summary: '本轮无人投票，继续作画！',
        ),
      );
      return;
    }

    final maxVotes = tallies.values.reduce(max);
    final leaders = tallies.entries
        .where((e) => e.value == maxVotes)
        .map((e) => e.key)
        .toList();

    // Spec rule: tie on voteRun == 1 triggers a 20s runoff (`voteRun == 2`).
    if (leaders.length > 1 && state.voteRun == 1) {
      state = state.copyWith(
        voteRun: 2,
        voteSeconds: 20,
        voteCandidates: leaders,
        votes: const {},
        lastVoteResult: UndercoverVoteResult(
          round: state.round,
          informational: state.round < 4,
          tallies: tallies,
          isRunoff: true,
          summary: '出现平票，进入加投环节！',
        ),
      );
      return;
    }

    // Spec rule: Rounds 1-3 are informational only; Round >= 4 eliminates leader.
    final informational = state.round < 4;
    if (informational || leaders.length > 1) {
      final topName = state.players
          .where((p) => p.id == leaders.first)
          .firstOrNull
          ?.name;
      state = state.copyWith(
        phase: UndercoverPhase.drawing,
        lastVoteResult: UndercoverVoteResult(
          round: state.round,
          informational: true,
          tallies: tallies,
          summary: leaders.length > 1
              ? '加投仍平票，本轮无人出局'
              : '第 ${state.round} 轮仅统计票数（不淘汰）：$topName 获 $maxVotes 票',
        ),
      );
      return;
    }

    final eliminatedId = leaders.first;
    final eliminatedPlayer =
        state.players.firstWhere((p) => p.id == eliminatedId);
    final updatedPlayers = state.players.map((p) {
      return p.id == eliminatedId ? p.copyWith(alive: false) : p;
    }).toList();

    final aliveBad = updatedPlayers
        .where((p) => p.alive && p.role != UndercoverRole.ordinary)
        .length;
    final aliveGood = updatedPlayers
        .where((p) => p.alive && p.role == UndercoverRole.ordinary)
        .length;

    String? winner;
    if (aliveBad == 0) {
      winner = 'ordinary';
    } else if (aliveBad >= aliveGood) {
      winner = 'undercover';
    }

    state = state.copyWith(
      players: updatedPlayers,
      phase: winner != null ? UndercoverPhase.finished : UndercoverPhase.drawing,
      winner: winner,
      wordRevealed: winner != null ? true : state.wordRevealed,
      lastVoteResult: UndercoverVoteResult(
        round: state.round,
        informational: false,
        tallies: tallies,
        eliminatedUserId: eliminatedId,
        summary: '${eliminatedPlayer.name}（${eliminatedPlayer.roleLabel}）被票出！',
      ),
    );
  }

  List<StrokePoint> _downsample(List<StrokePoint> pts, int maxLen) {
    if (pts.length <= maxLen) return pts;
    final step = (pts.length - 1) / (maxLen - 1);
    return List<StrokePoint>.generate(
      maxLen,
      (i) => pts[(i * step).round().clamp(0, pts.length - 1)],
    );
  }
}

final undercoverPainterProvider =
    NotifierProvider<UndercoverPainterNotifier, UndercoverPainterState>(
      UndercoverPainterNotifier.new,
    );
