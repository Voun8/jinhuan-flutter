enum GuessCharStatus { correct, present, none }

enum GuessResponseMode { similarity, yesno }

enum GuessVerdict { win, similarity, yes, no, unknown, notQuestion }

class GuessCharMatch {
  const GuessCharMatch({required this.char, required this.status});

  final String char;
  final GuessCharStatus status;

  factory GuessCharMatch.fromJson(Map<String, dynamic> json) {
    final statusStr = (json['status'] ?? 'none').toString();
    final status = switch (statusStr) {
      'correct' => GuessCharStatus.correct,
      'present' => GuessCharStatus.present,
      _ => GuessCharStatus.none,
    };
    return GuessCharMatch(
      char: (json['char'] ?? '').toString(),
      status: status,
    );
  }

  Map<String, dynamic> toJson() {
    return {'char': char, 'status': status.name};
  }
}

class GuessAttempt {
  const GuessAttempt({
    required this.id,
    required this.userId,
    required this.userName,
    this.userAvatar,
    required this.text,
    this.isQuestion = false,
    this.score = 0,
    this.verdict = GuessVerdict.similarity,
    required this.aiReply,
    this.charMatches = const [],
    this.reviewStatus,
    this.isHiddenWinner = false,
    required this.createdAt,
  });

  final String id;
  final int userId;
  final String userName;
  final String? userAvatar;
  final String text;
  final bool isQuestion;
  final int score; // 0..100
  final GuessVerdict verdict;
  final String aiReply;
  final List<GuessCharMatch> charMatches;
  final String? reviewStatus; // 'verified' | 'corrected' | 'uncertain'
  final bool isHiddenWinner;
  final DateTime createdAt;

  GuessAttempt copyWith({
    String? id,
    int? userId,
    String? userName,
    String? userAvatar,
    String? text,
    bool? isQuestion,
    int? score,
    GuessVerdict? verdict,
    String? aiReply,
    List<GuessCharMatch>? charMatches,
    String? reviewStatus,
    bool? isHiddenWinner,
    DateTime? createdAt,
  }) {
    return GuessAttempt(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userAvatar: userAvatar ?? this.userAvatar,
      text: text ?? this.text,
      isQuestion: isQuestion ?? this.isQuestion,
      score: score ?? this.score,
      verdict: verdict ?? this.verdict,
      aiReply: aiReply ?? this.aiReply,
      charMatches: charMatches ?? this.charMatches,
      reviewStatus: reviewStatus ?? this.reviewStatus,
      isHiddenWinner: isHiddenWinner ?? this.isHiddenWinner,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory GuessAttempt.fromJson(Map<String, dynamic> json) {
    final rawMatches = json['char_matches'] ?? json['charMatches'];
    final verdictStr = (json['verdict'] ?? 'similarity').toString();
    final verdict = switch (verdictStr) {
      'win' || 'correct' => GuessVerdict.win,
      'yes' => GuessVerdict.yes,
      'no' => GuessVerdict.no,
      'unknown' => GuessVerdict.unknown,
      'not_question' || 'notQuestion' => GuessVerdict.notQuestion,
      _ => GuessVerdict.similarity,
    };
    final ts = (json['created_at'] as num?)?.toInt();
    return GuessAttempt(
      id: (json['id'] ?? '').toString(),
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      userName: (json['user_name'] ?? json['name'] ?? '玩家').toString(),
      userAvatar: json['user_avatar']?.toString(),
      text: (json['text'] ?? '').toString(),
      isQuestion: json['is_question'] == true,
      score: (json['score'] as num?)?.toInt() ?? 0,
      verdict: verdict,
      aiReply: (json['ai_reply'] ?? json['ai_text'] ?? '').toString(),
      charMatches: rawMatches is List
          ? rawMatches
              .whereType<Map<String, dynamic>>()
              .map(GuessCharMatch.fromJson)
              .toList()
          : const [],
      reviewStatus: json['review_status']?.toString(),
      isHiddenWinner: json['is_hidden_winner'] == true,
      createdAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ts > 1000000000000 ? ts : ts * 1000,
            )
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'user_name': userName,
      'user_avatar': userAvatar,
      'text': text,
      'is_question': isQuestion,
      'score': score,
      'verdict': verdict.name,
      'ai_reply': aiReply,
      'char_matches': charMatches.map((e) => e.toJson()).toList(),
      if (reviewStatus != null) 'review_status': reviewStatus,
      'is_hidden_winner': isHiddenWinner,
      'created_at': createdAt.millisecondsSinceEpoch ~/ 1000,
    };
  }
}

class GuessHint {
  const GuessHint({
    required this.ordinal,
    required this.text,
    this.source = 'ai',
    required this.unlockedAt,
  });

  final int ordinal;
  final String text;
  final String source; // 'ai' | 'preset' | 'owner'
  final DateTime unlockedAt;

  GuessHint copyWith({
    int? ordinal,
    String? text,
    String? source,
    DateTime? unlockedAt,
  }) {
    return GuessHint(
      ordinal: ordinal ?? this.ordinal,
      text: text ?? this.text,
      source: source ?? this.source,
      unlockedAt: unlockedAt ?? this.unlockedAt,
    );
  }

  factory GuessHint.fromJson(Map<String, dynamic> json) {
    final ts = (json['unlocked_at'] as num?)?.toInt();
    return GuessHint(
      ordinal: (json['ordinal'] as num?)?.toInt() ?? 1,
      text: (json['text'] ?? '').toString(),
      source: (json['source'] ?? 'ai').toString(),
      unlockedAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ts > 1000000000000 ? ts : ts * 1000,
            )
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'ordinal': ordinal,
      'text': text,
      'source': source,
      'unlocked_at': unlockedAt.millisecondsSinceEpoch ~/ 1000,
    };
  }
}

class GuessSidebarMsg {
  const GuessSidebarMsg({
    required this.id,
    required this.userId,
    required this.userName,
    this.userAvatar,
    required this.body,
    required this.createdAt,
    this.isSystem = false,
    this.systemWinnerRank,
    this.systemRewardCoins,
  });

  final int id;
  final int userId;
  final String userName;
  final String? userAvatar;
  final String body;
  final DateTime createdAt;
  final bool isSystem;
  final int? systemWinnerRank;
  final int? systemRewardCoins;

  factory GuessSidebarMsg.fromJson(Map<String, dynamic> json) {
    final sys = json['system'] is Map<String, dynamic>
        ? json['system'] as Map<String, dynamic>
        : null;
    final ts = (json['created_at'] as num?)?.toInt();
    return GuessSidebarMsg(
      id: (json['id'] as num?)?.toInt() ?? 0,
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      userName: (json['user_name'] ?? json['name'] ?? '玩家').toString(),
      userAvatar: json['user_avatar']?.toString(),
      body: (json['body'] ?? '').toString(),
      createdAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ts > 1000000000000 ? ts : ts * 1000,
            )
          : DateTime.now(),
      isSystem: sys != null || json['is_system'] == true,
      systemWinnerRank: (sys?['rank'] as num?)?.toInt(),
      systemRewardCoins: sys?['amount_cents'] is num
          ? ((sys!['amount_cents'] as num).toInt() ~/ 100)
          : (json['system_reward_coins'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'user_name': userName,
      'user_avatar': userAvatar,
      'body': body,
      'created_at': createdAt.millisecondsSinceEpoch ~/ 1000,
      'is_system': isSystem,
      if (systemWinnerRank != null) 'system_winner_rank': systemWinnerRank,
      if (systemRewardCoins != null) 'system_reward_coins': systemRewardCoins,
    };
  }
}

class GuessPlayerRank {
  const GuessPlayerRank({
    required this.userId,
    required this.name,
    this.avatar,
    this.bestScore = 0,
    this.winnerRank,
    this.title = '猜词新星',
    this.badge = '✧',
    this.level = 1,
  });

  final int userId;
  final String name;
  final String? avatar;
  final int bestScore;
  final int? winnerRank;
  final String title;
  final String badge;
  final int level;

  GuessPlayerRank copyWith({
    int? userId,
    String? name,
    String? avatar,
    int? bestScore,
    int? winnerRank,
    String? title,
    String? badge,
    int? level,
  }) {
    return GuessPlayerRank(
      userId: userId ?? this.userId,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      bestScore: bestScore ?? this.bestScore,
      winnerRank: winnerRank ?? this.winnerRank,
      title: title ?? this.title,
      badge: badge ?? this.badge,
      level: level ?? this.level,
    );
  }

  factory GuessPlayerRank.fromJson(Map<String, dynamic> json) {
    return GuessPlayerRank(
      userId: (json['id'] ?? json['user_id'] ?? 0) is num
          ? ((json['id'] ?? json['user_id']) as num).toInt()
          : 0,
      name: (json['name'] ?? '玩家').toString(),
      avatar: json['avatar']?.toString(),
      bestScore: (json['score'] ?? json['best_score'] ?? 0) is num
          ? ((json['score'] ?? json['best_score']) as num).toInt()
          : 0,
      winnerRank: (json['winner_rank'] as num?)?.toInt(),
      title: (json['title'] ?? '猜词新星').toString(),
      badge: (json['badge'] ?? '✧').toString(),
      level: (json['level'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': userId,
      'name': name,
      'avatar': avatar,
      'score': bestScore,
      'winner_rank': winnerRank,
      'title': title,
      'badge': badge,
      'level': level,
    };
  }
}

class GuessPrediction {
  const GuessPrediction({
    this.enabled = true,
    this.currency = 'D币',
    this.closed = false,
    this.totalPool = 0,
    this.betCount = 0,
    this.myTargetId,
    this.myStake = 0,
    this.stakesByTarget = const {},
  });

  final bool enabled;
  final String currency;
  final bool closed;
  final int totalPool;
  final int betCount;
  final int? myTargetId;
  final int myStake;
  final Map<int, int> stakesByTarget;

  double oddsFor(int targetId) {
    final targetStake = stakesByTarget[targetId] ?? 0;
    if (totalPool <= 0 || targetStake <= 0) return 2.5;
    return (totalPool / targetStake).clamp(1.1, 12.0);
  }

  GuessPrediction copyWith({
    bool? enabled,
    String? currency,
    bool? closed,
    int? totalPool,
    int? betCount,
    int? myTargetId,
    bool clearMyTarget = false,
    int? myStake,
    Map<int, int>? stakesByTarget,
  }) {
    return GuessPrediction(
      enabled: enabled ?? this.enabled,
      currency: currency ?? this.currency,
      closed: closed ?? this.closed,
      totalPool: totalPool ?? this.totalPool,
      betCount: betCount ?? this.betCount,
      myTargetId: clearMyTarget ? null : (myTargetId ?? this.myTargetId),
      myStake: myStake ?? this.myStake,
      stakesByTarget: stakesByTarget ?? this.stakesByTarget,
    );
  }
}

class GuessLuckybag {
  const GuessLuckybag({
    this.active = true,
    this.totalCoins = 666,
    this.participantCount = 4,
    this.capacity = 666,
    this.joined = false,
    this.settled = false,
    this.myPayout,
  });

  final bool active;
  final int totalCoins;
  final int participantCount;
  final int capacity;
  final bool joined;
  final bool settled;
  final int? myPayout;

  GuessLuckybag copyWith({
    bool? active,
    int? totalCoins,
    int? participantCount,
    int? capacity,
    bool? joined,
    bool? settled,
    int? myPayout,
  }) {
    return GuessLuckybag(
      active: active ?? this.active,
      totalCoins: totalCoins ?? this.totalCoins,
      participantCount: participantCount ?? this.participantCount,
      capacity: capacity ?? this.capacity,
      joined: joined ?? this.joined,
      settled: settled ?? this.settled,
      myPayout: myPayout ?? this.myPayout,
    );
  }
}

class GuessWordEntry {
  const GuessWordEntry({
    required this.id,
    required this.answers,
    required this.category,
    required this.hints,
    required this.explanation,
    required this.attributes,
    required this.semanticScores,
  });

  final String id;
  final List<String> answers;
  final String category;
  final List<String> hints;
  final String explanation;
  final Map<String, bool> attributes;
  final Map<String, int> semanticScores;

  String get primaryAnswer => answers.first;
}

class GuessRoomState {
  const GuessRoomState({
    required this.roundId,
    required this.messageId,
    this.state = 'open',
    this.responseMode = GuessResponseMode.similarity,
    required this.answerLength,
    required this.maskedLetters,
    this.revealedCount = 0,
    this.rewardCoins = 2000,
    this.currency = 'D币',
    this.winnerSlots = 3,
    this.claimedSlots = 0,
    this.hiddenWinners = 1,
    this.guessCount = 0,
    this.questionCount = 0,
    this.aiCount = 0,
    this.aiLimit = 300,
    this.ownerName = '欢欢AI',
    required this.createdAt,
    required this.endsAt,
    this.revealedAnswer,
    this.explanation,
    this.hints = const [],
    this.nextHintAt = 5,
    this.attempts = const [],
    this.facts = const [],
    this.negatives = const [],
    this.players = const [],
    this.sidebarMessages = const [],
    this.prediction = const GuessPrediction(),
    this.luckybag = const GuessLuckybag(),
    this.onlineCount = 42,
    this.participantCount = 8,
    this.myTotalWins = 3,
    required this.currentWordId,
    this.latestBanner,
  });

  final String roundId;
  final int messageId;
  final String state; // 'open' | 'closed'
  final GuessResponseMode responseMode;
  final int answerLength;
  final List<String?> maskedLetters;
  final int revealedCount;
  final int rewardCoins;
  final String currency;
  final int winnerSlots;
  final int claimedSlots;
  final int hiddenWinners;
  final int guessCount;
  final int questionCount;
  final int aiCount;
  final int aiLimit;
  final String ownerName;
  final DateTime createdAt;
  final DateTime endsAt;
  final String? revealedAnswer;
  final String? explanation;
  final List<GuessHint> hints;
  final int nextHintAt;
  final List<GuessAttempt> attempts;
  final List<GuessAttempt> facts;
  final List<GuessAttempt> negatives;
  final List<GuessPlayerRank> players;
  final List<GuessSidebarMsg> sidebarMessages;
  final GuessPrediction prediction;
  final GuessLuckybag luckybag;
  final int onlineCount;
  final int participantCount;
  final int myTotalWins;
  final String currentWordId;
  final String? latestBanner;

  bool get isOpen => state == 'open';
  int get remainingSlots => (winnerSlots - claimedSlots).clamp(0, winnerSlots);
  Duration get remainingTime {
    final diff = endsAt.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  GuessRoomState copyWith({
    String? roundId,
    int? messageId,
    String? state,
    GuessResponseMode? responseMode,
    int? answerLength,
    List<String?>? maskedLetters,
    int? revealedCount,
    int? rewardCoins,
    String? currency,
    int? winnerSlots,
    int? claimedSlots,
    int? hiddenWinners,
    int? guessCount,
    int? questionCount,
    int? aiCount,
    int? aiLimit,
    String? ownerName,
    DateTime? createdAt,
    DateTime? endsAt,
    String? revealedAnswer,
    bool clearRevealedAnswer = false,
    String? explanation,
    bool clearExplanation = false,
    List<GuessHint>? hints,
    int? nextHintAt,
    List<GuessAttempt>? attempts,
    List<GuessAttempt>? facts,
    List<GuessAttempt>? negatives,
    List<GuessPlayerRank>? players,
    List<GuessSidebarMsg>? sidebarMessages,
    GuessPrediction? prediction,
    GuessLuckybag? luckybag,
    int? onlineCount,
    int? participantCount,
    int? myTotalWins,
    String? currentWordId,
    String? latestBanner,
  }) {
    return GuessRoomState(
      roundId: roundId ?? this.roundId,
      messageId: messageId ?? this.messageId,
      state: state ?? this.state,
      responseMode: responseMode ?? this.responseMode,
      answerLength: answerLength ?? this.answerLength,
      maskedLetters: maskedLetters ?? this.maskedLetters,
      revealedCount: revealedCount ?? this.revealedCount,
      rewardCoins: rewardCoins ?? this.rewardCoins,
      currency: currency ?? this.currency,
      winnerSlots: winnerSlots ?? this.winnerSlots,
      claimedSlots: claimedSlots ?? this.claimedSlots,
      hiddenWinners: hiddenWinners ?? this.hiddenWinners,
      guessCount: guessCount ?? this.guessCount,
      questionCount: questionCount ?? this.questionCount,
      aiCount: aiCount ?? this.aiCount,
      aiLimit: aiLimit ?? this.aiLimit,
      ownerName: ownerName ?? this.ownerName,
      createdAt: createdAt ?? this.createdAt,
      endsAt: endsAt ?? this.endsAt,
      revealedAnswer: clearRevealedAnswer
          ? null
          : (revealedAnswer ?? this.revealedAnswer),
      explanation: clearExplanation
          ? null
          : (explanation ?? this.explanation),
      hints: hints ?? this.hints,
      nextHintAt: nextHintAt ?? this.nextHintAt,
      attempts: attempts ?? this.attempts,
      facts: facts ?? this.facts,
      negatives: negatives ?? this.negatives,
      players: players ?? this.players,
      sidebarMessages: sidebarMessages ?? this.sidebarMessages,
      prediction: prediction ?? this.prediction,
      luckybag: luckybag ?? this.luckybag,
      onlineCount: onlineCount ?? this.onlineCount,
      participantCount: participantCount ?? this.participantCount,
      myTotalWins: myTotalWins ?? this.myTotalWins,
      currentWordId: currentWordId ?? this.currentWordId,
      latestBanner: latestBanner ?? this.latestBanner,
    );
  }
}

// ============================================================================
// Undercover Painter (卧底画家) Models — Exact 5:3 normalized [0,1] protocol
// ============================================================================

enum UndercoverPhase { lobby, handoff, drawing, vote, finished }

enum UndercoverRole { ordinary, spy, blank }

class StrokePoint {
  const StrokePoint(this.x, this.y);

  final double x; // normalized [0.0, 1.0]
  final double y; // normalized [0.0, 1.0]

  factory StrokePoint.fromJson(List<dynamic> pair) {
    final x = pair.isNotEmpty && pair[0] is num
        ? (pair[0] as num).toDouble().clamp(0.0, 1.0)
        : 0.0;
    final y = pair.length > 1 && pair[1] is num
        ? (pair[1] as num).toDouble().clamp(0.0, 1.0)
        : 0.0;
    return StrokePoint(x, y);
  }

  List<double> toJson() => [
    double.parse(x.clamp(0.0, 1.0).toStringAsFixed(4)),
    double.parse(y.clamp(0.0, 1.0).toStringAsFixed(4)),
  ];
}

class DrawingStroke {
  const DrawingStroke({
    required this.id,
    required this.userId,
    required this.points,
    required this.colorHex,
    this.width = 4,
  });

  final String id;
  final int userId;
  final List<StrokePoint> points;
  final String colorHex; // '#2563eb', etc.
  final int width; // 1..12

  DrawingStroke copyWith({
    String? id,
    int? userId,
    List<StrokePoint>? points,
    String? colorHex,
    int? width,
  }) {
    return DrawingStroke(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      points: points ?? this.points,
      colorHex: colorHex ?? this.colorHex,
      width: width ?? this.width,
    );
  }

  factory DrawingStroke.fromJson(Map<String, dynamic> json) {
    final rawPts = json['points'] is List ? json['points'] as List : const [];
    return DrawingStroke(
      id: (json['id'] ?? '').toString(),
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      points: rawPts
          .whereType<List<dynamic>>()
          .map(StrokePoint.fromJson)
          .toList(),
      colorHex: (json['color'] ?? '#2563eb').toString(),
      width: ((json['width'] as num?)?.toInt() ?? 4).clamp(1, 12),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'points': points.map((p) => p.toJson()).toList(),
      'color': colorHex,
      'width': width.clamp(1, 12),
    };
  }
}

class UndercoverPlayer {
  const UndercoverPlayer({
    required this.id,
    required this.seatNumber,
    required this.name,
    this.avatar,
    required this.colorHex,
    this.isBot = false,
    this.alive = true,
    this.role = UndercoverRole.ordinary,
    this.word,
  });

  final int id;
  final int seatNumber; // 1..8
  final String name;
  final String? avatar;
  final String colorHex;
  final bool isBot;
  final bool alive;
  final UndercoverRole role;
  final String? word;

  String get roleLabel => switch (role) {
    UndercoverRole.ordinary => '平民',
    UndercoverRole.spy => '卧底',
    UndercoverRole.blank => '白板',
  };

  UndercoverPlayer copyWith({
    int? id,
    int? seatNumber,
    String? name,
    String? avatar,
    String? colorHex,
    bool? isBot,
    bool? alive,
    UndercoverRole? role,
    String? word,
    bool clearWord = false,
  }) {
    return UndercoverPlayer(
      id: id ?? this.id,
      seatNumber: seatNumber ?? this.seatNumber,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      colorHex: colorHex ?? this.colorHex,
      isBot: isBot ?? this.isBot,
      alive: alive ?? this.alive,
      role: role ?? this.role,
      word: clearWord ? null : (word ?? this.word),
    );
  }
}

class UndercoverWordPair {
  const UndercoverWordPair({
    required this.ordinaryWord,
    required this.spyWord,
    required this.category,
  });

  final String ordinaryWord;
  final String spyWord;
  final String category;
}

class UndercoverVoteResult {
  const UndercoverVoteResult({
    required this.round,
    required this.informational,
    required this.tallies,
    this.eliminatedUserId,
    this.isRunoff = false,
    required this.summary,
  });

  final int round;
  final bool informational;
  final Map<int, int> tallies;
  final int? eliminatedUserId;
  final bool isRunoff;
  final String summary;
}

class UndercoverPainterState {
  const UndercoverPainterState({
    required this.roomId,
    this.phase = UndercoverPhase.lobby,
    this.passAndPlay = false,
    this.round = 1,
    this.turnIndex = 0,
    this.drawSeconds = 20,
    this.remainingSeconds = 20,
    this.voteSeconds = 20,
    this.voteRun = 1,
    this.voteCandidates = const [],
    this.votes = const {},
    this.players = const [],
    this.strokes = const [],
    this.ordinaryWord = '奶茶',
    this.spyWord = '咖啡',
    this.winner,
    this.lastVoteResult,
    this.selectedBrushWidth = 5,
    this.wordRevealed = true,
  });

  /// Canonical 8 seat colors from `jinhuan-guess` `DRAW_COLORS`.
  static const List<String> drawColors = [
    '#2563eb',
    '#dc2626',
    '#15803d',
    '#7e22ce',
    '#c2410c',
    '#0e7490',
    '#a16207',
    '#be185d',
  ];

  final String roomId;
  final UndercoverPhase phase;
  final bool passAndPlay;
  final int round;
  final int turnIndex;
  final int drawSeconds;
  final int remainingSeconds;
  final int voteSeconds;
  final int voteRun; // 1 = normal vote, 2 = tie-breaker runoff
  final List<int> voteCandidates;
  final Map<int, int> votes; // voterId -> targetId
  final List<UndercoverPlayer> players;
  final List<DrawingStroke> strokes;
  final String ordinaryWord;
  final String spyWord;
  final String? winner; // 'ordinary' | 'undercover' | 'cancelled'
  final UndercoverVoteResult? lastVoteResult;
  final int selectedBrushWidth; // 1..12
  final bool wordRevealed;

  UndercoverPlayer? get currentPlayer =>
      (turnIndex >= 0 && turnIndex < players.length)
          ? players[turnIndex]
          : null;

  UndercoverPlayer? get humanPlayer {
    for (final p in players) {
      if (!p.isBot) return p;
    }
    return players.isNotEmpty ? players.first : null;
  }

  bool get isMyTurn {
    final cur = currentPlayer;
    if (cur == null || phase != UndercoverPhase.drawing) return false;
    return passAndPlay || !cur.isBot;
  }

  List<UndercoverPlayer> get alivePlayers =>
      players.where((p) => p.alive).toList();

  UndercoverPainterState copyWith({
    String? roomId,
    UndercoverPhase? phase,
    bool? passAndPlay,
    int? round,
    int? turnIndex,
    int? drawSeconds,
    int? remainingSeconds,
    int? voteSeconds,
    int? voteRun,
    List<int>? voteCandidates,
    Map<int, int>? votes,
    List<UndercoverPlayer>? players,
    List<DrawingStroke>? strokes,
    String? ordinaryWord,
    String? spyWord,
    String? winner,
    bool clearWinner = false,
    UndercoverVoteResult? lastVoteResult,
    bool clearLastVoteResult = false,
    int? selectedBrushWidth,
    bool? wordRevealed,
  }) {
    return UndercoverPainterState(
      roomId: roomId ?? this.roomId,
      phase: phase ?? this.phase,
      passAndPlay: passAndPlay ?? this.passAndPlay,
      round: round ?? this.round,
      turnIndex: turnIndex ?? this.turnIndex,
      drawSeconds: drawSeconds ?? this.drawSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      voteSeconds: voteSeconds ?? this.voteSeconds,
      voteRun: voteRun ?? this.voteRun,
      voteCandidates: voteCandidates ?? this.voteCandidates,
      votes: votes ?? this.votes,
      players: players ?? this.players,
      strokes: strokes ?? this.strokes,
      ordinaryWord: ordinaryWord ?? this.ordinaryWord,
      spyWord: spyWord ?? this.spyWord,
      winner: clearWinner ? null : (winner ?? this.winner),
      lastVoteResult: clearLastVoteResult
          ? null
          : (lastVoteResult ?? this.lastVoteResult),
      selectedBrushWidth: selectedBrushWidth ?? this.selectedBrushWidth,
      wordRevealed: wordRevealed ?? this.wordRevealed,
    );
  }
}
