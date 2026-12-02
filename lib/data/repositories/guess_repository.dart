import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/guess_api_client.dart';
import '../../core/network/jinhuan_api_client.dart';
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

  static ({GuessVerdict verdict, String reply})? checkLiteralQuestion(
    String question,
    String primaryAnswer,
  ) {
    final q = question.trim();
    final normAns = normalizeAnswer(primaryAnswer);
    final chars = normAns.runes.map(String.fromCharCode).toList();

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
      return (verdict: GuessVerdict.unknown, reply: '超出字数范围，无法判断。');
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

  static int scoreSimilarity(String guess, GuessWordEntry entry) {
    final normGuess = normalizeAnswer(guess);
    if (normGuess.isEmpty) return 0;

    for (final kv in entry.semanticScores.entries) {
      final normKey = normalizeAnswer(kv.key);
      if (normKey == normGuess) return kv.value.clamp(1, 99);
      if (normGuess.contains(normKey) || normKey.contains(normGuess)) {
        return (kv.value - 6).clamp(10, 94);
      }
    }

    final targetChars = normalizeAnswer(entry.primaryAnswer)
        .runes
        .map(String.fromCharCode)
        .toSet();
    final guessChars = normGuess.runes.map(String.fromCharCode).toSet();
    final overlap = targetChars.intersection(guessChars).length;
    if (overlap > 0) {
      final ratio = overlap / max(targetChars.length, guessChars.length);
      return (45 + ratio * 44).round().clamp(45, 92);
    }

    final hash = normGuess.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0xff);
    return (10 + (hash % 32)).clamp(8, 42);
  }

  static int? _parseZhNumber(String raw) {
    final digits = int.tryParse(raw);
    if (digits != null) return digits;
    const map = {
      '一': 1, '二': 2, '两': 2, '三': 3, '四': 4,
      '五': 5, '六': 6, '七': 7, '八': 8, '九': 9, '十': 10,
    };
    return map[raw];
  }
}

/// Live Ordinary Guess room state backed directly by `https://52dmeme.com`.
class OrdinaryGuessNotifier extends Notifier<GuessRoomState> {
  bool? _lastLoggedIn;
  int _nonceCounter = 0;

  @override
  GuessRoomState build() {
    final isLoggedIn = ref.watch(sessionProvider.select((s) => s.isLoggedIn));
    if (_lastLoggedIn != isLoggedIn) {
      _lastLoggedIn = isLoggedIn;
      if (isLoggedIn) {
        Future<void>.microtask(refreshLiveRoom);
      }
    }
    return GuessRoomState(
      roundId: 'live',
      messageId: 0,
      state: 'open',
      responseMode: GuessResponseMode.similarity,
      answerLength: 0,
      maskedLetters: const [],
      rewardCoins: 0,
      winnerSlots: 1,
      claimedSlots: 0,
      hiddenWinners: 0,
      ownerName: '',
      createdAt: DateTime.now(),
      endsAt: DateTime.now(),
      onlineCount: 0,
      participantCount: 0,
      myTotalWins: 0,
      currentWordId: '',
      latestBanner: isLoggedIn ? '正在连接 52dmeme.com 猜词房...' : '登录尽欢账号后参与实时猜词',
    );
  }

  String _nextNonce() {
    _nonceCounter += 1;
    return 'jh_${DateTime.now().millisecondsSinceEpoch}_$_nonceCounter';
  }

  Future<void> refreshLiveRoom({int groupId = 1}) async {
    if (!ref.read(sessionProvider).isLoggedIn) {
      state = state.copyWith(latestBanner: '请先登录尽欢账号以同步实时猜词房');
      return;
    }
    try {
      final api = ref.read(guessApiClientProvider);
      final room = await api.getGuessRoom(groupId: groupId);
      Map<String, dynamic> sidebar = const {};
      try {
        sidebar = await api.getSidebarMessages();
      } catch (_) {}
      if (!ref.mounted) return;
      _applyServerOverview(room, sidebar);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        latestBanner: e is JinhuanApiException ? e.message : '当前主群暂无进行中的猜词题目',
      );
    }
  }

  void _applyServerOverview(
    Map<String, dynamic> room,
    Map<String, dynamic> sidebar,
  ) {
    final active = room['active'] is Map<String, dynamic>
        ? room['active'] as Map<String, dynamic>
        : (room['room'] is Map<String, dynamic>
            ? room['room'] as Map<String, dynamic>
            : room);

    final messageId = (active['message_id'] ?? active['id'] ?? 0) is num
        ? ((active['message_id'] ?? active['id']) as num).toInt()
        : 0;

    final rawSidebar = sidebar['items'] is List
        ? sidebar['items'] as List
        : (sidebar['messages'] is List ? sidebar['messages'] as List : const []);
    final sidebarMsgs = rawSidebar
        .whereType<Map<String, dynamic>>()
        .map(GuessSidebarMsg.fromJson)
        .toList();

    if (messageId <= 0) {
      state = state.copyWith(
        messageId: 0,
        answerLength: 0,
        maskedLetters: const [],
        attempts: const [],
        hints: const [],
        sidebarMessages: sidebarMsgs,
        latestBanner: '当前主群暂无进行中的猜词题目，点击右上角可随时刷新',
      );
      return;
    }

    final length = (active['length'] ?? active['word_length'] ?? 0) is num
        ? ((active['length'] ?? active['word_length']) as num).toInt()
        : 0;
    final rawMask = active['masked_letters'];
    final masked = rawMask is List
        ? rawMask.map((e) => e?.toString()).toList()
        : List<String?>.filled(length, null);

    final rawAttempts = active['entries'] is List
        ? active['entries'] as List
        : (active['attempts'] is List ? active['attempts'] as List : const []);
    final attempts = rawAttempts
        .whereType<Map<String, dynamic>>()
        .map(GuessAttempt.fromJson)
        .toList();

    final rawHints = active['hints'];
    final hints = rawHints is List
        ? rawHints.asMap().entries.map((e) {
            final item = e.value;
            final text = item is Map<String, dynamic>
                ? (item['text'] ?? '').toString()
                : item.toString();
            return GuessHint(
              ordinal: e.key + 1,
              text: text,
              source: 'owner',
              unlockedAt: DateTime.now(),
            );
          }).toList()
        : const <GuessHint>[];

    final endsAtSec = (active['ends_at'] as num?)?.toInt();
    final endsAt = endsAtSec != null
        ? DateTime.fromMillisecondsSinceEpoch(
            endsAtSec > 1000000000000 ? endsAtSec : endsAtSec * 1000,
          )
        : DateTime.now().add(const Duration(minutes: 15));

    state = state.copyWith(
      roundId: 'msg_$messageId',
      messageId: messageId,
      state: (active['status'] ?? 'open').toString(),
      responseMode: active['mode'] == 'yesno'
          ? GuessResponseMode.yesno
          : GuessResponseMode.similarity,
      rewardCoins: (active['reward_pool'] ?? active['reward'] ?? 0) is num
          ? ((active['reward_pool'] ?? active['reward']) as num).toInt()
          : 0,
      answerLength: length,
      maskedLetters: masked,
      ownerName: (active['creator_name'] ?? active['owner_name'] ?? '题主').toString(),
      revealedAnswer: active['answer']?.toString(),
      attempts: attempts,
      facts: attempts.where((a) => a.verdict == GuessVerdict.yes).toList(),
      negatives: attempts.where((a) => a.verdict == GuessVerdict.no).toList(),
      hints: hints,
      sidebarMessages: sidebarMsgs,
      endsAt: endsAt,
      latestBanner: active['status_text']?.toString() ?? '已同步 52dmeme.com 实时猜词房',
    );
  }

  GuessAttempt submitInput(String rawInput, {bool isQuestion = false}) {
    final text = rawInput.trim();
    submitGuess(text, asYesNoQuestion: isQuestion);
    final user = ref.read(sessionProvider).currentUser;
    return GuessAttempt(
      id: 'pending_${DateTime.now().microsecondsSinceEpoch}',
      userId: user.id,
      userName: user.displayName,
      userAvatar: user.avatar,
      text: text,
      isQuestion: isQuestion,
      verdict: isQuestion ? GuessVerdict.unknown : GuessVerdict.similarity,
      aiReply: state.messageId > 0 ? '已提交至线上猜词房，等待结果...' : '当前主群暂无进行中的猜词题目',
      createdAt: DateTime.now(),
    );
  }

  Future<void> submitGuess(String rawInput, {bool asYesNoQuestion = false}) async {
    final text = rawInput.trim();
    if (text.isEmpty) return;
    if (!ref.read(sessionProvider).isLoggedIn) {
      state = state.copyWith(latestBanner: '请先登录尽欢账号再提交猜测');
      return;
    }
    if (state.messageId <= 0) {
      state = state.copyWith(latestBanner: '当前暂无进行中的猜词题目');
      return;
    }

    final prefix = asYesNoQuestion
        ? (text.startsWith('?') || text.startsWith('？') ? text : '?$text')
        : (text.startsWith('!') || text.startsWith('！') ? text : '!$text');
    try {
      await ref.read(guessApiClientProvider).submitGuessRoomEntry(
            messageId: state.messageId,
            body: prefix,
            nonce: _nextNonce(),
          );
      await Future.wait([
        refreshLiveRoom(),
        ref.read(sessionProvider.notifier).refreshWalletBalance(),
      ]);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        latestBanner: e is JinhuanApiException ? e.message : '提交失败',
      );
    }
  }

  String? requestHint() {
    if (state.messageId <= 0) return '当前暂无进行中的猜词题目';
    submitGuess('@欢欢 线索');
    return '已请求下一条线索';
  }

  void revealNextLetter() {
    refreshLiveRoom();
  }

  void revealAndCloseRound() => giveUpAndReveal();

  void giveUpAndReveal() {
    refreshLiveRoom();
  }

  String placePrediction({required int targetId, required int stakeCoins}) {
    if (state.messageId <= 0) return '当前暂无进行中的猜词题目';
    ref
        .read(guessApiClientProvider)
        .placePrediction(
          messageId: state.messageId,
          targetId: targetId,
          amount: stakeCoins.toString(),
          nonce: _nextNonce(),
        )
        .then((_) {
          refreshLiveRoom();
          ref.read(sessionProvider.notifier).refreshWalletBalance();
        })
        .catchError((_) {});
    return '已提交 $stakeCoins D币预测下注';
  }

  Future<void> sendSidebarMessage(String rawBody) async {
    final body = rawBody.trim();
    if (body.isEmpty) return;
    try {
      await ref.read(guessApiClientProvider).sendSidebarMessage(
            body: body,
            nonce: _nextNonce(),
          );
      await refreshLiveRoom();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        latestBanner: e is JinhuanApiException ? e.message : '发送闲聊失败',
      );
    }
  }

  void startNewRound({
    String? customAnswer,
    String? customHint,
    List<String>? customHints,
    GuessResponseMode? mode,
    GuessResponseMode? responseMode,
    int rewardCoins = 0,
  }) => startNextRound(
    customAnswer: customAnswer,
    customHint: customHint ?? customHints?.firstOrNull,
    mode: responseMode ?? mode ?? GuessResponseMode.similarity,
    rewardCoins: rewardCoins,
  );

  void startNextRound({
    String? customAnswer,
    String? customHint,
    GuessResponseMode mode = GuessResponseMode.similarity,
    int rewardCoins = 0,
  }) {
    refreshLiveRoom();
  }
}

final ordinaryGuessProvider =
    NotifierProvider<OrdinaryGuessNotifier, GuessRoomState>(
      OrdinaryGuessNotifier.new,
    );

// =============================================================================
// Local Pass-and-Play Undercover Painter Canvas (no fake online users)
// =============================================================================

const _localWordPairs = <UndercoverWordPair>[
  UndercoverWordPair(ordinaryWord: '奶茶', spyWord: '咖啡', category: '饮品'),
  UndercoverWordPair(ordinaryWord: '猫咪', spyWord: '老虎', category: '动物'),
  UndercoverWordPair(ordinaryWord: '键盘', spyWord: '钢琴', category: '乐器/数码'),
  UndercoverWordPair(ordinaryWord: '饺子', spyWord: '包子', category: '美食'),
  UndercoverWordPair(ordinaryWord: '眼镜', spyWord: '墨镜', category: '日常'),
  UndercoverWordPair(ordinaryWord: '苹果', spyWord: '梨子', category: '水果'),
];

class UndercoverPainterNotifier extends Notifier<UndercoverPainterState> {
  final Random _rng = Random();
  int _pairIdx = 0;

  @override
  UndercoverPainterState build() {
    return _buildLobbyState();
  }

  UndercoverPainterState _buildLobbyState({
    bool passAndPlay = true,
    int playerCount = 4,
    int drawSeconds = 20,
  }) {
    final players = List<UndercoverPlayer>.generate(playerCount, (i) {
      return UndercoverPlayer(
        id: i + 1,
        seatNumber: i + 1,
        name: '玩家 ${i + 1}',
        colorHex: UndercoverPainterState
            .drawColors[i % UndercoverPainterState.drawColors.length],
        isBot: !passAndPlay && i > 0,
      );
    });

    return UndercoverPainterState(
      roomId: 'local_canvas',
      phase: UndercoverPhase.lobby,
      passAndPlay: passAndPlay,
      drawSeconds: drawSeconds,
      remainingSeconds: drawSeconds,
      players: players,
    );
  }

  void startNewGame({
    int playerCount = 4,
    int? spyCount,
    int? spies,
    bool? includeBlank,
    bool? blank,
    bool passAndPlay = true,
    int drawSeconds = 20,
  }) {
    final clampedCount = playerCount.clamp(3, 8);
    var clampedSpy = (spies ?? spyCount ?? 1).clamp(1, 2);
    var useBlank = blank ?? includeBlank ?? false;
    if (clampedSpy >= clampedCount - 1) clampedSpy = 1;
    if (useBlank && clampedSpy + 1 >= clampedCount - 1) useBlank = false;

    final pair = _localWordPairs[_pairIdx++ % _localWordPairs.length];
    final roles = <UndercoverRole>[
      for (var i = 0; i < clampedSpy; i++) UndercoverRole.spy,
      if (useBlank) UndercoverRole.blank,
    ];
    while (roles.length < clampedCount) {
      roles.add(UndercoverRole.ordinary);
    }
    roles.shuffle(_rng);

    final players = List<UndercoverPlayer>.generate(clampedCount, (i) {
      final role = roles[i];
      return UndercoverPlayer(
        id: i + 1,
        seatNumber: i + 1,
        name: '玩家 ${i + 1}',
        colorHex: UndercoverPainterState
            .drawColors[i % UndercoverPainterState.drawColors.length],
        isBot: !passAndPlay && i > 0,
        role: role,
        word: switch (role) {
          UndercoverRole.ordinary => pair.ordinaryWord,
          UndercoverRole.spy => pair.spyWord,
          UndercoverRole.blank => null,
        },
      );
    });

    state = UndercoverPainterState(
      roomId: 'local_${DateTime.now().millisecondsSinceEpoch}',
      phase: passAndPlay ? UndercoverPhase.handoff : UndercoverPhase.drawing,
      passAndPlay: passAndPlay,
      round: 1,
      turnIndex: 0,
      drawSeconds: drawSeconds.clamp(10, 60),
      remainingSeconds: drawSeconds.clamp(10, 60),
      players: players,
      strokes: const [],
      ordinaryWord: pair.ordinaryWord,
      spyWord: pair.spyWord,
      wordRevealed: !passAndPlay,
    );
  }

  void confirmHandoff() {
    if (state.phase != UndercoverPhase.handoff) return;
    state = state.copyWith(
      phase: UndercoverPhase.drawing,
      remainingSeconds: state.drawSeconds,
      wordRevealed: false,
    );
  }

  void toggleWordVisibility() {
    state = state.copyWith(wordRevealed: !state.wordRevealed);
  }

  void setBrushWidth(int width) {
    state = state.copyWith(selectedBrushWidth: width.clamp(1, 12));
  }

  void addStroke(List<StrokePoint> normalizedPoints) {
    if (state.phase != UndercoverPhase.drawing) return;
    final drawer = state.currentPlayer;
    if (drawer == null || normalizedPoints.length < 2) return;
    final stroke = DrawingStroke(
      id: 'st_${DateTime.now().microsecondsSinceEpoch}',
      userId: drawer.id,
      colorHex: drawer.colorHex,
      width: state.selectedBrushWidth,
      points: normalizedPoints,
    );
    state = state.copyWith(strokes: [...state.strokes, stroke]);
  }

  void clearCanvas() {
    state = state.copyWith(strokes: const []);
  }

  void tickSecond() {
    if (state.phase != UndercoverPhase.drawing &&
        state.phase != UndercoverPhase.vote) {
      return;
    }
    if (state.remainingSeconds > 1) {
      state = state.copyWith(remainingSeconds: state.remainingSeconds - 1);
    } else if (state.phase == UndercoverPhase.drawing) {
      nextTurn();
    }
  }

  void undoMyLastStroke() {
    final cur = state.currentPlayer;
    if (cur == null || state.strokes.isEmpty) return;
    final next = List<DrawingStroke>.from(state.strokes);
    for (var i = next.length - 1; i >= 0; i--) {
      if (next[i].userId == cur.id) {
        next.removeAt(i);
        break;
      }
    }
    state = state.copyWith(strokes: next);
  }

  void nextTurn() {
    if (state.phase != UndercoverPhase.drawing) return;
    var nextIdx = state.turnIndex + 1;
    while (nextIdx < state.players.length && !state.players[nextIdx].alive) {
      nextIdx += 1;
    }
    if (nextIdx >= state.players.length) {
      startVote();
      return;
    }
    state = state.copyWith(
      turnIndex: nextIdx,
      phase: state.passAndPlay ? UndercoverPhase.handoff : UndercoverPhase.drawing,
      remainingSeconds: state.drawSeconds,
      wordRevealed: !state.passAndPlay,
    );
  }

  void startVote() {
    final aliveIds = state.alivePlayers.map((p) => p.id).toList();
    state = state.copyWith(
      phase: UndercoverPhase.vote,
      voteRun: 1,
      voteCandidates: aliveIds,
      votes: const {},
      remainingSeconds: state.voteSeconds,
    );
  }

  void castVote(int targetId, {int? voterUserId}) {
    if (state.phase != UndercoverPhase.vote) return;
    final voter = voterUserId ?? state.humanPlayer?.id ?? 1;
    final nextVotes = Map<int, int>.from(state.votes)..[voter] = targetId;

    if (!state.passAndPlay) {
      for (final bot in state.alivePlayers.where((p) => p.isBot)) {
        final choices =
            state.alivePlayers.where((p) => p.id != bot.id).toList();
        if (choices.isNotEmpty) {
          nextVotes[bot.id] = choices[_rng.nextInt(choices.length)].id;
        }
      }
    }

    if (nextVotes.length >= state.alivePlayers.length) {
      _tallyVotes(nextVotes);
    } else {
      state = state.copyWith(votes: nextVotes);
    }
  }

  void _tallyVotes(Map<int, int> votes) {
    final counts = <int, int>{};
    for (final t in votes.values) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
    int? topId;
    var topCount = 0;
    for (final e in counts.entries) {
      if (e.value > topCount) {
        topCount = e.value;
        topId = e.key;
      }
    }
    final informational = state.round < 4;
    final eliminatedId = informational ? null : topId;
    final nextPlayers = state.players
        .map((p) => p.id == eliminatedId ? p.copyWith(alive: false) : p)
        .toList();
    final spiesAlive = nextPlayers
        .where((p) => p.alive && p.role == UndercoverRole.spy)
        .length;
    final ordAlive = nextPlayers
        .where((p) => p.alive && p.role == UndercoverRole.ordinary)
        .length;

    String? winner;
    if (spiesAlive == 0) {
      winner = 'ordinary';
    } else if (spiesAlive >= ordAlive) {
      winner = 'undercover';
    }

    if (winner != null) {
      state = state.copyWith(
        phase: UndercoverPhase.finished,
        players: nextPlayers,
        winner: winner,
        lastVoteResult: UndercoverVoteResult(
          round: state.round,
          informational: false,
          tallies: counts,
          eliminatedUserId: eliminatedId,
          summary: winner == 'ordinary' ? '平民获胜！卧底已出局' : '卧底获胜！',
        ),
      );
      return;
    }

    final firstAliveIdx = nextPlayers.indexWhere((p) => p.alive);
    state = state.copyWith(
      phase: state.passAndPlay ? UndercoverPhase.handoff : UndercoverPhase.drawing,
      round: state.round + 1,
      turnIndex: firstAliveIdx < 0 ? 0 : firstAliveIdx,
      players: nextPlayers,
      votes: const {},
      remainingSeconds: state.drawSeconds,
      wordRevealed: !state.passAndPlay,
      lastVoteResult: UndercoverVoteResult(
        round: state.round,
        informational: informational,
        tallies: counts,
        eliminatedUserId: eliminatedId,
        summary: informational ? '信息展示轮完成，进入下一轮' : '已淘汰得票最高者，继续下一轮',
      ),
    );
  }

  void finishGame() {
    state = state.copyWith(
      phase: UndercoverPhase.finished,
      winner: state.winner ?? 'cancelled',
    );
  }

  void returnToLobby() {
    state = _buildLobbyState(
      passAndPlay: state.passAndPlay,
      playerCount: state.players.isEmpty ? 4 : state.players.length,
      drawSeconds: state.drawSeconds,
    );
  }
}

final undercoverPainterProvider =
    NotifierProvider<UndercoverPainterNotifier, UndercoverPainterState>(
      UndercoverPainterNotifier.new,
    );
