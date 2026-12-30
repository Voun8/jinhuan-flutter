import 'dart:convert';

import 'gallery_model.dart';
import 'user_model.dart';

/// 红包规则常量，与网页端 `dcoin-packet-rules.ts`、`coin-packets.ts`、`redpacket.ts` 保持一致。
abstract final class RedPacketRules {
  static const int maxDcoinAmount = 5000000;
  static const int minDcoinAmount = 1;
  static const int minCount = 1;
  static const int maxCount = 100;
  static const int minMinutes = 1;
  static const int maxMinutes = 1440;
  static const int defaultMinutes = 1440;
  static const int minCipherSecretLength = 6;
  static const int maxCipherSecretLength = 18;
  static const int maxPhraseLength = 1000;
  static const int maxPromptLength = 120;

  /// 字谜红包支持的玩法与说明，对齐网页端 `redpacket.js` 中的 `GAMES`。
  static const Map<String, ({String title, String hint})> cipherGames = {
    'reverse': (title: '倒放咒语 · 入门', hint: '从右往左读。'),
    'pairs': (title: '错位电波 · 入门', hint: '每两个字交换，落单的字不动。'),
    'tiles': (title: '弹幕拼字', hint: '点字块，拼出谜底。'),
    'rails': (title: '双轨密码', hint: '上下两行交替取字，先上后下。上行从左往右，下行从右往左。'),
    'stairs': (title: '回廊字阵', hint: '从最下面一行的左边出发，读完往上一行，换个方向继续读。空格跳过。'),
    'radio': (title: '两步电台', hint: '先把末尾两个字搬到最前，再将每两个字交换位置；落单的字不动。'),
  };
}

/// 密语（字谜）红包的结构化线索，对应服务端 `packetClue` 返回的 `clue` 对象。
class RedPacketClue {
  const RedPacketClue({this.text, this.tiles = const [], this.rows = const []});

  final String? text;
  final List<String> tiles;
  final List<List<String?>> rows;

  bool get isEmpty =>
      (text == null || text!.isEmpty) && tiles.isEmpty && rows.isEmpty;

  /// 将结构化线索转为适合单行/摘要展示的纯文本。
  String? get summaryText {
    if (text != null && text!.isNotEmpty) return text;
    if (tiles.isNotEmpty) return tiles.join(' ');
    if (rows.isNotEmpty) {
      return rows
          .map((row) => row.map((cell) => cell ?? '·').join(''))
          .join(' / ');
    }
    return null;
  }

  factory RedPacketClue.fromRaw(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      return trimmed.isEmpty
          ? const RedPacketClue()
          : RedPacketClue(text: trimmed);
    }
    if (raw is! Map) return const RedPacketClue();
    final text = raw['text']?.toString();
    final rawTiles = raw['tiles'];
    final tiles = rawTiles is List
        ? rawTiles.map((e) => e.toString()).toList(growable: false)
        : const <String>[];
    final rawRows = raw['rows'];
    final rows = rawRows is List
        ? rawRows
              .whereType<List>()
              .map(
                (row) =>
                    row.map((cell) => cell?.toString()).toList(growable: false),
              )
              .toList(growable: false)
        : const <List<String?>>[];
    return RedPacketClue(
      text: text != null && text.isNotEmpty ? text : null,
      tiles: tiles,
      rows: rows,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (text != null) 'text': text,
      if (tiles.isNotEmpty) 'tiles': tiles,
      if (rows.isNotEmpty) 'rows': rows,
    };
  }
}

/// 群红包袋中单个已领取用户的结算条目（对应 `redpack.bag.people[]`）。
class RedPacketBagPerson {
  const RedPacketBagPerson({
    required this.userId,
    required this.username,
    required this.name,
    required this.amount,
    this.pending = false,
    this.luck,
  });

  final int userId;
  final String username;
  final String name;
  final num amount;
  final bool pending;
  final String? luck; // 'king' | 'last' | null

  bool get isKing => luck == 'king';
  bool get isLast => luck == 'last';

  factory RedPacketBagPerson.fromJson(Map<String, dynamic> json) {
    final amountRaw = json['amount'];
    final amount = amountRaw is num
        ? amountRaw
        : num.tryParse(amountRaw?.toString() ?? '') ?? 0;
    return RedPacketBagPerson(
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? '').toString(),
      name: (json['name'] ?? json['username'] ?? '群成员').toString(),
      amount: amount,
      pending: json['pending'] == true,
      luck: json['luck']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'username': username,
      'name': name,
      'amount': amount,
      'pending': pending,
      if (luck != null) 'luck': luck,
    };
  }
}

/// 群红包袋中每条红包的结算摘要信息（对应服务端 `packetBagInfo` 下发的 `redpack.bag`）。
class RedPacketBagInfo {
  const RedPacketBagInfo({
    this.endsAt,
    this.ended = false,
    this.why,
    this.claimed = 0,
    this.count,
    this.unit = 'D币',
    this.people = const [],
  });

  final DateTime? endsAt;
  final bool ended;
  final String? why; // 'full' | 'expired' | 'closed' | null
  final int claimed;
  final int? count;
  final String unit;
  final List<RedPacketBagPerson> people;

  List<RedPacketBagPerson> get kings =>
      people.where((person) => person.isKing).toList(growable: false);
  List<RedPacketBagPerson> get lasts =>
      people.where((person) => person.isLast).toList(growable: false);

  factory RedPacketBagInfo.fromJson(Map<String, dynamic> json) {
    final endsAtRaw = (json['ends_at'] as num?)?.toInt();
    final rawPeople = json['people'];
    return RedPacketBagInfo(
      endsAt: endsAtRaw != null
          ? DateTime.fromMillisecondsSinceEpoch(
              endsAtRaw > 1000000000000 ? endsAtRaw : endsAtRaw * 1000,
            )
          : null,
      ended: json['ended'] == true,
      why: json['why']?.toString(),
      claimed: (json['claimed'] as num?)?.toInt() ?? 0,
      count: (json['count'] as num?)?.toInt(),
      unit: (json['unit'] ?? 'D币').toString(),
      people: rawPeople is List
          ? rawPeople
                .whereType<Map<String, dynamic>>()
                .map(RedPacketBagPerson.fromJson)
                .toList(growable: false)
          : const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (endsAt != null) 'ends_at': endsAt!.millisecondsSinceEpoch ~/ 1000,
      'ended': ended,
      if (why != null) 'why': why,
      'claimed': claimed,
      if (count != null) 'count': count,
      'unit': unit,
      'people': people.map((person) => person.toJson()).toList(),
    };
  }
}

/// 群红包袋分页响应（`GET /api/chat/groups/:id/redpacks`）。
class RedPacketBagPage {
  const RedPacketBagPage({required this.items, this.more = false, this.next});

  final List<ChatMessage> items;
  final bool more;
  final int? next;

  factory RedPacketBagPage.fromJson(Map<String, dynamic> json) {
    return RedPacketBagPage(
      items: ChatMessage.listFromJson(json['items']),
      more: json['more'] == true,
      next: (json['next'] as num?)?.toInt(),
    );
  }
}

/// 根据网页端 `packetLuckRanks` 规则在已结算拼手气列表中动态计算手气王与手气亡。
List<RedPacketClaim> resolveRedPacketLuckRanks(
  List<RedPacketClaim> claims, {
  required bool complete,
  required bool isRandom,
}) {
  if (!complete || !isRandom || claims.length < 2) {
    return claims;
  }
  if (claims.any((claim) => claim.isKing || claim.isLast)) {
    return claims;
  }
  final amounts = claims.map((claim) => claim.amountValue).toList();
  final high = amounts.reduce((a, b) => a > b ? a : b);
  final low = amounts.reduce((a, b) => a < b ? a : b);
  if (high <= low) return claims;
  return claims
      .map(
        (claim) => claim.copyWith(
          isKing: claim.amountValue == high,
          isLast: claim.amountValue == low,
        ),
      )
      .toList(growable: false);
}

class RedPacketClaim {
  const RedPacketClaim({
    required this.userId,
    required this.username,
    required this.name,
    this.avatar,
    required this.amount,
    double? amountValue,
    required this.claimedAt,
    this.isKing = false,
    this.isLast = false,
    this.state,
  }) : rawAmountValue = amountValue;

  final int userId;
  final String username;
  final String name;
  final String? avatar;
  final int amount;
  final double? rawAmountValue;
  double get amountValue => rawAmountValue ?? amount.toDouble();
  final DateTime claimedAt;
  final bool isKing; // 手气王
  final bool isLast; // 手气亡
  final String? state; // 站内奖池发放状态：'accepted' | 'pending' | ...

  RedPacketClaim copyWith({
    int? userId,
    String? username,
    String? name,
    String? avatar,
    int? amount,
    double? amountValue,
    DateTime? claimedAt,
    bool? isKing,
    bool? isLast,
    String? state,
  }) {
    return RedPacketClaim(
      userId: userId ?? this.userId,
      username: username ?? this.username,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      amount: amount ?? this.amount,
      amountValue: amountValue ?? this.amountValue,
      claimedAt: claimedAt ?? this.claimedAt,
      isKing: isKing ?? this.isKing,
      isLast: isLast ?? this.isLast,
      state: state ?? this.state,
    );
  }

  factory RedPacketClaim.fromJson(Map<String, dynamic> json) {
    final ts = ((json['claimed_at'] ?? json['at']) as num?)?.toInt();
    final rawAmount = json['amount'];
    final parsedDouble = rawAmount is num
        ? rawAmount.toDouble()
        : double.tryParse(rawAmount?.toString() ?? '') ?? 0;
    final luck = json['luck']?.toString();
    return RedPacketClaim(
      userId: ((json['recipient_id'] ?? json['user_id']) as num?)?.toInt() ?? 0,
      username: (json['username'] ?? 'user').toString(),
      name: (json['name'] ?? json['username'] ?? '群友').toString(),
      avatar: json['avatar']?.toString(),
      amount: parsedDouble.round(),
      amountValue: parsedDouble,
      claimedAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ts > 1000000000000 ? ts : ts * 1000,
            )
          : DateTime.now(),
      isKing: json['is_king'] == true || json['king'] == true || luck == 'king',
      isLast: json['is_last'] == true || json['last'] == true || luck == 'last',
      state: json['state']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'username': username,
      'name': name,
      'avatar': avatar,
      'amount': amount,
      'claimed_at': claimedAt.millisecondsSinceEpoch ~/ 1000,
      'is_king': isKing,
      'is_last': isLast,
      if (state != null) 'state': state,
    };
  }
}

class RedPacketInfo {
  const RedPacketInfo({
    required this.id,
    this.provider = 'coin52',
    this.paymentProvider,
    this.currency = 'D币',
    this.mode = 'open',
    this.game = '',
    this.kind = 'random',
    required this.prompt,
    this.phrase,
    this.clue,
    this.clueData,
    this.secret,
    this.secretLength,
    required this.totalAmount,
    required this.totalCount,
    required this.remainingCount,
    required this.remainingAmount,
    this.openedCount = 0,
    this.hasCountLimit = true,
    this.hasExpiry = true,
    required this.expiresAt,
    this.state = 'active',
    required this.senderId,
    required this.senderName,
    this.isOwner = false,
    this.refundedAt,
    this.claimedByMe = false,
    this.myClaimAmount,
    this.rewardError,
    this.claims = const [],
    this.bag,
  });

  final String id;
  final String provider; // 'coin52' | 'native' | 'ldc' | 'free_guess'
  final String? paymentProvider; // 'coin52' | 'credit' | 'fish'
  final String currency; // 'D币' | 'LDC'
  final String mode; // 'open' | 'phrase' | 'cipher' | 'image' | 'guess'
  final String game; // 'coin52' | 'reverse' | 'pairs' | 'tiles' | 'rails' | 'stairs' | 'radio' | ...
  final String kind; // 'random' | 'fixed'
  final String prompt;
  final String? phrase;
  final String? clue;
  final RedPacketClue? clueData;
  final String? secret;
  final int? secretLength;
  final int totalAmount;
  final int totalCount;
  final int remainingCount;
  final int remainingAmount;
  final int openedCount;
  final bool hasCountLimit;
  final bool hasExpiry;
  final DateTime expiresAt;
  final String state; // 'active' | 'exhausted' | 'expired' | 'closed'
  final int senderId;
  final String senderName;
  final bool isOwner;
  final DateTime? refundedAt;
  final bool claimedByMe;
  final int? myClaimAmount;
  final String? rewardError;
  final List<RedPacketClaim> claims;
  final RedPacketBagInfo? bag;

  /// 当前红包是否采用 D 币作为资金渠道（纯 D 币包或附加 D 币奖池的站内玩法包）。
  bool get usesDcoin =>
      provider == 'coin52' || paymentProvider == 'coin52' || currency == 'D币';

  /// 判断当前用户是否是发包者（兼容后端下发的 `owner` 与前端 `senderId == currentUserId` 兜底）。
  bool isOwnedBy(int? currentUserId) =>
      isOwner ||
      (currentUserId != null && currentUserId > 0 && senderId == currentUserId);

  /// 禁止自领自己的 D 币红包（含纯 D 币红包及带 D 币奖池的口令/字谜包）。
  bool isSelfClaimBlockedFor(int? currentUserId) =>
      isOwnedBy(currentUserId) &&
      (provider == 'coin52' ||
          paymentProvider == 'coin52' ||
          (provider == 'native' && totalAmount > 0 && usesDcoin));

  bool get isExhausted =>
      state == 'exhausted' ||
      bag?.why == 'full' ||
      (hasCountLimit && remainingCount <= 0);
  bool get isExpired =>
      state == 'expired' ||
      bag?.why == 'expired' ||
      (hasExpiry && DateTime.now().isAfter(expiresAt));
  bool get isClosed => state == 'closed' || bag?.ended == true;
  bool get isSettled => isExhausted || isExpired || isClosed;
  bool get isOpenable =>
      !isOwner && !claimedByMe && !isExhausted && !isExpired && !isClosed;

  /// 按当前登录用户校验是否可拆/可领（包含禁止自领校验）。
  bool canOpenFor(int? currentUserId) =>
      !isSelfClaimBlockedFor(currentUserId) && isOpenable;

  /// 计算附带手气王/手气亡标记的领取记录。
  List<RedPacketClaim> get rankedClaims => resolveRedPacketLuckRanks(
    claims,
    complete: isSettled,
    isRandom: kind == 'random',
  );

  String get typeBadge {
    if (mode == 'phrase') return '复读红包';
    if (mode == 'cipher') return '字谜红包';
    if (mode == 'image') return '识图红包';
    if (mode == 'guess' || game == 'free_guess' || game == 'ldc') return '猜词红包';
    return kind == 'fixed' ? '等额D币' : '拼手气';
  }

  RedPacketInfo copyWith({
    String? id,
    String? provider,
    String? paymentProvider,
    String? currency,
    String? mode,
    String? game,
    String? kind,
    String? prompt,
    String? phrase,
    String? clue,
    RedPacketClue? clueData,
    String? secret,
    int? secretLength,
    int? totalAmount,
    int? totalCount,
    int? remainingCount,
    int? remainingAmount,
    int? openedCount,
    bool? hasCountLimit,
    bool? hasExpiry,
    DateTime? expiresAt,
    String? state,
    int? senderId,
    String? senderName,
    bool? isOwner,
    DateTime? refundedAt,
    bool? claimedByMe,
    int? myClaimAmount,
    String? rewardError,
    List<RedPacketClaim>? claims,
    RedPacketBagInfo? bag,
  }) {
    return RedPacketInfo(
      id: id ?? this.id,
      provider: provider ?? this.provider,
      paymentProvider: paymentProvider ?? this.paymentProvider,
      currency: currency ?? this.currency,
      mode: mode ?? this.mode,
      game: game ?? this.game,
      kind: kind ?? this.kind,
      prompt: prompt ?? this.prompt,
      phrase: phrase ?? this.phrase,
      clue: clue ?? this.clue,
      clueData: clueData ?? this.clueData,
      secret: secret ?? this.secret,
      secretLength: secretLength ?? this.secretLength,
      totalAmount: totalAmount ?? this.totalAmount,
      totalCount: totalCount ?? this.totalCount,
      remainingCount: remainingCount ?? this.remainingCount,
      remainingAmount: remainingAmount ?? this.remainingAmount,
      openedCount: openedCount ?? this.openedCount,
      hasCountLimit: hasCountLimit ?? this.hasCountLimit,
      hasExpiry: hasExpiry ?? this.hasExpiry,
      expiresAt: expiresAt ?? this.expiresAt,
      state: state ?? this.state,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      isOwner: isOwner ?? this.isOwner,
      refundedAt: refundedAt ?? this.refundedAt,
      claimedByMe: claimedByMe ?? this.claimedByMe,
      myClaimAmount: myClaimAmount ?? this.myClaimAmount,
      rewardError: rewardError ?? this.rewardError,
      claims: claims ?? this.claims,
      bag: bag ?? this.bag,
    );
  }

  static int? _parseIntAmount(Object? raw) {
    if (raw == null) return null;
    if (raw is num) return raw.round();
    final parsed = double.tryParse(raw.toString().trim());
    return parsed?.round();
  }

  factory RedPacketInfo.fromJson(
    Map<String, dynamic> json, {
    int? fallbackSenderId,
    String? fallbackSenderName,
  }) {
    final snapshot = json['snapshot'] is Map<String, dynamic>
        ? json['snapshot'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final coin52 = json['coin52'] is Map<String, dynamic>
        ? json['coin52'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final reward = json['reward'] is Map<String, dynamic>
        ? json['reward'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final ldc = json['ldc'] is Map<String, dynamic>
        ? json['ldc'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final bagJson = json['bag'] is Map<String, dynamic>
        ? json['bag'] as Map<String, dynamic>
        : null;
    final bag = bagJson != null ? RedPacketBagInfo.fromJson(bagJson) : null;

    final provider = (json['provider'] ?? 'coin52').toString();
    final paymentProvider =
        (reward['payment_provider'] ??
                ldc['payment_provider'] ??
                json['payment_provider'] ??
                (provider == 'coin52' ? 'coin52' : null))
            ?.toString();
    final currency =
        (coin52['currency'] ??
                reward['currency'] ??
                ldc['currency'] ??
                bag?.unit ??
                (paymentProvider == 'coin52' || provider == 'coin52'
                    ? 'D币'
                    : 'D币'))
            .toString();
    final mode = (json['mode'] ?? 'open').toString();
    final game = (json['game'] ?? '').toString();
    final expRaw =
        (coin52['expires_at'] ??
                reward['ends_at'] ??
                ldc['ends_at'] ??
                bagJson?['ends_at'] ??
                snapshot['expires_at'] ??
                json['expires_at'])
            as num?;
    final refundedRaw = (coin52['refunded_at'] ?? json['refunded_at']) as num?;
    final rawClaims =
        coin52['recipients'] ??
        reward['recipients'] ??
        reward['claims'] ??
        ldc['recipients'] ??
        ldc['claims'] ??
        json['claims'];

    final totalCountRaw =
        snapshot['total'] ??
        coin52['count'] ??
        reward['count'] ??
        ldc['count'] ??
        bagJson?['count'] ??
        json['ldc_count'] ??
        json['total_count'];
    final totalCount = (totalCountRaw as num?)?.toInt() ?? 0;

    final claimedCountRaw =
        reward['claimed_count'] ?? ldc['claimed_count'] ?? bagJson?['claimed'];
    final claimedCount = (claimedCountRaw as num?)?.toInt();

    final remainingRaw =
        snapshot['remaining'] ??
        coin52['remaining_count'] ??
        reward['remaining'] ??
        ldc['remaining'] ??
        json['remaining_count'];
    final computedRemaining = remainingRaw != null
        ? (remainingRaw as num).toInt()
        : (claimedCount != null && totalCount > 0
              ? (totalCount - claimedCount).clamp(0, totalCount)
              : null);
    final hasCountLimit =
        computedRemaining != null ||
        ((provider == 'coin52' ||
                reward.isNotEmpty ||
                ldc.isNotEmpty ||
                bag?.count != null) &&
            totalCount > 0);
    final remainingCount =
        computedRemaining ?? (hasCountLimit ? totalCount : 0);

    final totalAmountRaw =
        coin52['total'] ??
        reward['total'] ??
        ldc['total'] ??
        json['ldc_total'] ??
        json['total_amount'];

    final rewardMine = reward['mine'] is Map<String, dynamic>
        ? reward['mine'] as Map<String, dynamic>
        : null;
    final ldcMine = ldc['mine'] is Map<String, dynamic>
        ? ldc['mine'] as Map<String, dynamic>
        : null;
    final myClaimRaw =
        coin52['mine'] ??
        rewardMine?['amount'] ??
        ldcMine?['amount'] ??
        reward['my_amount'] ??
        ldc['my_amount'] ??
        json['my_claim_amount'];
    final solved =
        json['solved'] == true ||
        snapshot['claimed'] == true ||
        json['claimed_by_me'] == true ||
        myClaimRaw != null ||
        reward['claimed'] == true ||
        ldc['claimed'] == true;

    final rawState =
        (snapshot['state'] ??
                coin52['state'] ??
                reward['state'] ??
                ldc['state'] ??
                (bag?.why ?? (bag?.ended == true ? 'closed' : null)) ??
                json['state'] ??
                'active')
            .toString();
    final normalizedState = switch (rawState) {
      'open' => 'active',
      'full' => 'exhausted',
      _ => rawState,
    };

    final parsedClue = RedPacketClue.fromRaw(json['clue']);
    final isOwner =
        coin52['owner'] == true ||
        reward['owner'] == true ||
        ldc['owner'] == true ||
        json['owner'] == true;
    final parsedClaims = rawClaims is List
        ? rawClaims
              .whereType<Map<String, dynamic>>()
              .map(RedPacketClaim.fromJson)
              .toList(growable: false)
        : const <RedPacketClaim>[];
    final parsedKind =
        (snapshot['kind'] ??
                coin52['mode'] ??
                reward['mode'] ??
                ldc['mode'] ??
                json['ldc_mode'] ??
                json['kind'] ??
                'random')
            .toString();
    final normalizedKind = parsedKind == 'fixed' ? 'fixed' : 'random';
    final effectiveClaims = resolveRedPacketLuckRanks(
      parsedClaims,
      complete:
          normalizedState == 'exhausted' ||
          normalizedState == 'expired' ||
          normalizedState == 'closed' ||
          (hasCountLimit && remainingCount <= 0),
      isRandom: normalizedKind == 'random',
    );

    return RedPacketInfo(
      id: (json['id'] ?? 'rp_${DateTime.now().millisecondsSinceEpoch}')
          .toString(),
      provider: provider,
      paymentProvider: paymentProvider,
      currency: currency,
      mode: mode,
      game: game,
      kind: normalizedKind,
      prompt: (json['prompt'] ?? '恭喜发财，大吉大利').toString(),
      phrase: json['phrase']?.toString(),
      clue: parsedClue.summaryText,
      clueData: parsedClue.isEmpty ? null : parsedClue,
      secret: json['secret']?.toString(),
      secretLength: (json['length'] as num?)?.toInt(),
      totalAmount: _parseIntAmount(totalAmountRaw) ?? 0,
      totalCount: totalCount,
      remainingCount: remainingCount,
      remainingAmount:
          _parseIntAmount(coin52['remaining'] ?? json['remaining_amount']) ?? 0,
      openedCount: (json['opened'] as num?)?.toInt() ?? 0,
      hasCountLimit: hasCountLimit,
      hasExpiry: expRaw != null,
      expiresAt: expRaw != null
          ? DateTime.fromMillisecondsSinceEpoch(
              expRaw.toInt() > 1000000000000
                  ? expRaw.toInt()
                  : expRaw.toInt() * 1000,
            )
          : DateTime.now().add(const Duration(hours: 24)),
      state: normalizedState,
      senderId:
          ((coin52['owner_id'] ?? json['sender_id']) as num?)?.toInt() ??
          fallbackSenderId ??
          0,
      senderName: (json['sender_name'] ?? fallbackSenderName ?? '热心群友')
          .toString(),
      isOwner: isOwner,
      refundedAt: refundedRaw != null
          ? DateTime.fromMillisecondsSinceEpoch(
              refundedRaw.toInt() > 1000000000000
                  ? refundedRaw.toInt()
                  : refundedRaw.toInt() * 1000,
            )
          : null,
      claimedByMe: solved,
      myClaimAmount: _parseIntAmount(myClaimRaw),
      rewardError: json['reward_error']?.toString(),
      claims: effectiveClaims,
      bag: bag,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'provider': provider,
      if (paymentProvider != null) 'payment_provider': paymentProvider,
      'currency': currency,
      'mode': mode,
      if (game.isNotEmpty) 'game': game,
      'kind': kind,
      'prompt': prompt,
      if (phrase != null) 'phrase': phrase,
      if (clueData != null && !clueData!.isEmpty)
        'clue': clueData!.toJson()
      else if (clue != null)
        'clue': clue,
      if (secret != null) 'secret': secret,
      if (secretLength != null) 'length': secretLength,
      'total_amount': totalAmount,
      'total_count': totalCount,
      'remaining_count': remainingCount,
      'remaining_amount': remainingAmount,
      'opened': openedCount,
      'expires_at': expiresAt.millisecondsSinceEpoch ~/ 1000,
      'state': state,
      'sender_id': senderId,
      'sender_name': senderName,
      'owner': isOwner,
      if (refundedAt != null)
        'refunded_at': refundedAt!.millisecondsSinceEpoch ~/ 1000,
      'claimed_by_me': claimedByMe,
      if (myClaimAmount != null) 'my_claim_amount': myClaimAmount,
      if (rewardError != null) 'reward_error': rewardError,
      'claims': claims.map((e) => e.toJson()).toList(),
      if (bag != null) 'bag': bag!.toJson(),
    };
  }
}

class ChatReaction {
  const ChatReaction({
    required this.emoji,
    required this.count,
    this.mine = false,
  });

  final String emoji;
  final int count;
  final bool mine;

  ChatReaction copyWith({String? emoji, int? count, bool? mine}) {
    return ChatReaction(
      emoji: emoji ?? this.emoji,
      count: count ?? this.count,
      mine: mine ?? this.mine,
    );
  }

  factory ChatReaction.fromJson(Map<String, dynamic> json) {
    return ChatReaction(
      emoji: (json['emoji'] ?? '👍').toString(),
      count: (json['count'] as num?)?.toInt() ?? 1,
      mine: json['mine'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {'emoji': emoji, 'count': count, 'mine': mine};
  }
}

class ChatBoost {
  const ChatBoost({
    required this.text,
    required this.username,
    required this.name,
    this.avatar,
    this.deco = const UserDeco(),
    this.isAi = false,
    this.mine = false,
  });

  final String text;
  final String username;
  final String name;
  final String? avatar;
  final UserDeco deco;
  final bool isAi;
  final bool mine;

  ChatBoost copyWith({
    String? text,
    String? username,
    String? name,
    String? avatar,
    bool? isAi,
    bool? mine,
  }) {
    return ChatBoost(
      text: text ?? this.text,
      username: username ?? this.username,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      deco: deco,
      isAi: isAi ?? this.isAi,
      mine: mine ?? this.mine,
    );
  }

  factory ChatBoost.fromJson(Map<String, dynamic> json) {
    return ChatBoost(
      text: (json['text'] ?? '').toString(),
      username: (json['username'] ?? 'huanhuan').toString(),
      name: (json['name'] ?? json['username'] ?? '欢欢').toString(),
      avatar: json['avatar']?.toString(),
      deco: UserDeco.fromJson(
        json['deco'] is Map<String, dynamic>
            ? json['deco'] as Map<String, dynamic>
            : null,
      ),
      isAi: json['ai'] == true || json['is_ai'] == true,
      mine: json['mine'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'username': username,
      'name': name,
      'avatar': avatar,
      'deco': deco.toJson(),
      'ai': isAi,
      'mine': mine,
    };
  }
}

class ChatReplyPreview {
  const ChatReplyPreview({
    required this.id,
    required this.username,
    required this.name,
    required this.text,
    this.avatar,
    this.hasImage = false,
    this.deleted = false,
    this.thumb,
    this.file,
    this.mediaExpired = false,
  });

  final int id;
  final String username;
  final String name;
  final String text;
  final String? avatar;
  final bool hasImage;
  final bool deleted;
  final String? thumb;
  final String? file;
  final bool mediaExpired;

  ChatReplyPreview copyWith({
    int? id,
    String? username,
    String? name,
    String? text,
    String? avatar,
    bool? hasImage,
    bool? deleted,
    String? thumb,
    String? file,
    bool? mediaExpired,
  }) {
    return ChatReplyPreview(
      id: id ?? this.id,
      username: username ?? this.username,
      name: name ?? this.name,
      text: text ?? this.text,
      avatar: avatar ?? this.avatar,
      hasImage: hasImage ?? this.hasImage,
      deleted: deleted ?? this.deleted,
      thumb: thumb ?? this.thumb,
      file: file ?? this.file,
      mediaExpired: mediaExpired ?? this.mediaExpired,
    );
  }

  factory ChatReplyPreview.fromJson(Map<String, dynamic> json) {
    final rawThumb = json['thumb']?.toString().trim();
    final rawFile = json['file']?.toString().trim();
    return ChatReplyPreview(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? '').toString(),
      name: (json['name'] ?? json['username'] ?? '').toString(),
      text: (json['text'] ?? '').toString(),
      avatar: json['avatar']?.toString(),
      hasImage:
          json['image'] == true ||
          (json['image'] is String && (json['image'] as String).isNotEmpty) ||
          json['hasImage'] == true ||
           rawThumb != null && rawThumb.isNotEmpty,
      deleted: json['deleted'] == true,
      thumb: rawThumb != null && rawThumb.isNotEmpty ? rawThumb : null,
      file: rawFile != null && rawFile.isNotEmpty ? rawFile : null,
      mediaExpired:
          json['media_expired'] == true || json['mediaExpired'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'name': name,
      'text': text,
      if (avatar != null) 'avatar': avatar,
      'image': hasImage,
      'deleted': deleted,
      if (thumb != null) 'thumb': thumb,
      if (file != null) 'file': file,
      if (mediaExpired) 'media_expired': true,
    };
  }
}

class ChatGroupListing {
  const ChatGroupListing(
    this.groups, {
    this.canManage,
    this.dmUnread,
    this.abyssEntry,
  });

  factory ChatGroupListing.fromJson(Map<String, dynamic> data) =>
      ChatGroupListing(
        ChatGroup.listFromJson(data['groups']),
        abyssEntry: ChatGroup.listFromJson(data['gone'])
            .where((group) => group.abyss != null && group.id > 0)
            .firstOrNull,
        canManage: data['can_manage'] is bool
            ? data['can_manage'] as bool
            : null,
        dmUnread: data['dm_unread'] is int ? data['dm_unread'] as int : null,
      );

  final List<ChatGroup> groups;
  final ChatGroup? abyssEntry;
  final bool? canManage;
  final int? dmUnread;
}

class ChatGroup {
  const ChatGroup({
    required this.id,
    required this.name,
    this.avatar,
    this.description = '',
    this.isDefault = false,
    this.isAnonymous = false,
    this.abyss,
    this.ownerControls = false,
    this.applyOpen = false,
    this.members = 0,
    this.online = 0,
    this.unread = 0,
    this.atMe = 0,
    this.lastRead = 0,
    this.muted = false,
    this.pinned = false,
    this.notice,
    this.latestId = 0,
    this.latestText,
    this.latestBy,
    this.latestAt,
  });

  final int id;
  final String name;
  final String? avatar;
  final String description;
  final bool isDefault;
  final bool isAnonymous;
  final ChatAbyssInfo? abyss;
  final bool ownerControls;
  final bool applyOpen;
  final int members;
  final int online;
  final int unread;
  final int atMe;
  final int lastRead;
  final bool muted;
  final bool pinned;
  final String? notice;
  final int latestId;
  final String? latestText;
  final String? latestBy;
  final DateTime? latestAt;

  static List<ChatGroup> listFromJson(Object? raw) => raw is List
      ? raw.whereType<Map<String, dynamic>>().map(ChatGroup.fromJson).toList()
      : const [];

  ChatGroup copyWith({
    int? id,
    String? name,
    String? avatar,
    bool clearAvatar = false,
    String? description,
    bool? isDefault,
    bool? isAnonymous,
    ChatAbyssInfo? abyss,
    bool? ownerControls,
    bool? applyOpen,
    int? members,
    int? online,
    int? unread,
    int? atMe,
    int? lastRead,
    bool? muted,
    bool? pinned,
    String? notice,
    int? latestId,
    String? latestText,
    String? latestBy,
    DateTime? latestAt,
  }) {
    return ChatGroup(
      id: id ?? this.id,
      name: name ?? this.name,
      avatar: clearAvatar ? null : avatar ?? this.avatar,
      description: description ?? this.description,
      isDefault: isDefault ?? this.isDefault,
      isAnonymous: isAnonymous ?? this.isAnonymous,
      abyss: abyss ?? this.abyss,
      ownerControls: ownerControls ?? this.ownerControls,
      applyOpen: applyOpen ?? this.applyOpen,
      members: members ?? this.members,
      online: online ?? this.online,
      unread: unread ?? this.unread,
      atMe: atMe ?? this.atMe,
      lastRead: lastRead ?? this.lastRead,
      muted: muted ?? this.muted,
      pinned: pinned ?? this.pinned,
      notice: notice ?? this.notice,
      latestId: latestId ?? this.latestId,
      latestText: latestText ?? this.latestText,
      latestBy: latestBy ?? this.latestBy,
      latestAt: latestAt ?? this.latestAt,
    );
  }

  factory ChatGroup.fromJson(Map<String, dynamic> json) {
    final latest = json['latest'] is Map<String, dynamic>
        ? json['latest'] as Map<String, dynamic>
        : null;
    final latestAtRaw = (latest?['at'] as num?)?.toInt();
    return ChatGroup(
      id: (json['id'] as num?)?.toInt() ?? 1,
      name: (json['name'] ?? '迷友群').toString(),
      avatar: json['avatar']?.toString(),
      description: (json['description'] ?? '').toString(),
      isDefault: json['is_default'] == true,
      isAnonymous:
          json['is_anonymous'] == true ||
          json['anon'] == true ||
          json['anon'] is Map,
      abyss: json['abyss'] is Map<String, dynamic>
          ? ChatAbyssInfo.fromJson(json['abyss'] as Map<String, dynamic>)
          : null,
      ownerControls: json['owner_ctl'] == true,
      applyOpen: json['apply_open'] == true,
      members: (json['members'] as num?)?.toInt() ?? 0,
      online: (json['online'] as num?)?.toInt() ?? 0,
      unread: (json['unread'] as num?)?.toInt() ?? 0,
      atMe: (json['at_me'] as num?)?.toInt() ?? 0,
      lastRead: (json['last_read'] as num?)?.toInt() ?? 0,
      muted: json['muted'] == true,
      pinned: json['pinned'] == true,
      notice: json['notice']?.toString(),
      latestId: (latest?['id'] as num?)?.toInt() ?? 0,
      latestText: latest?['text']?.toString(),
      latestBy: latest?['by']?.toString(),
      latestAt: latestAtRaw != null
          ? DateTime.fromMillisecondsSinceEpoch(
              latestAtRaw > 1000000000000 ? latestAtRaw : latestAtRaw * 1000,
            )
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'avatar': avatar,
      'description': description,
      'is_default': isDefault,
      'is_anonymous': isAnonymous,
      if (abyss != null) 'abyss': abyss!.toJson(),
      'owner_ctl': ownerControls,
      'apply_open': applyOpen,
      'members': members,
      'online': online,
      'unread': unread,
      'at_me': atMe,
      'last_read': lastRead,
      'muted': muted,
      'pinned': pinned,
      'notice': notice,
      if (latestText != null)
        'latest': {
          if (latestId > 0) 'id': latestId,
          'text': latestText,
          'by': latestBy,
          if (latestAt != null) 'at': latestAt!.millisecondsSinceEpoch ~/ 1000,
        },
    };
  }
}

class ChatAbyssInfo {
  const ChatAbyssInfo({
    required this.visits,
    this.identity,
    this.resetsAt,
    this.day,
  });

  final int visits;
  final String? identity;
  final DateTime? resetsAt;
  final int? day;

  factory ChatAbyssInfo.fromJson(Map<String, dynamic> json) {
    final raw = (json['resets_at'] as num?)?.toInt();
    return ChatAbyssInfo(
      visits: (json['visits'] as num?)?.toInt() ?? 0,
      identity: json['identity']?.toString(),
      day: (json['day'] as num?)?.toInt(),
      resetsAt: raw == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              raw > 1000000000000 ? raw : raw * 1000,
            ),
    );
  }

  Map<String, dynamic> toJson() => {
    'visits': visits,
    'identity': identity,
    if (day != null) 'day': day,
    if (resetsAt != null) 'resets_at': resetsAt!.millisecondsSinceEpoch ~/ 1000,
  };
}

typedef ChatRealtimeCursor = ({int cursor, String? generation});

class ChatMessagesPage {
  const ChatMessagesPage({
    required this.items,
    this.more = false,
    this.moreAfter = false,
    this.total = 0,
    this.lastRead,
    this.changed = const [],
    this.now,
    this.realtimeCursor,
  });

  final List<ChatMessage> items;
  final bool more;
  final bool moreAfter;
  final int total;
  final int? lastRead;
  final List<ChatMessage> changed;
  final int? now;
  final ChatRealtimeCursor? realtimeCursor;
}

class ChatRealtimeUpdate {
  const ChatRealtimeUpdate({
    required this.cursor,
    this.now,
    this.ready = false,
    this.items = const [],
    this.changed = const [],
  });

  final int cursor;
  final int? now;
  final bool ready;
  final List<ChatMessage> items;
  final List<ChatMessage> changed;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    this.floor = 0,
    required this.groupId,
    required this.body,
    this.imageUrl,
    this.media = const [],
    this.width = 240,
    this.height = 180,
    this.artworkKey,
    this.mediaExpired = false,
    this.deleted = false,
    this.systemKind,
    this.systemRef,
    required this.createdAt,
    this.editedAt,
    required this.sender,
    this.replyTo,
    this.replyCount = 0,
    this.reactions = const [],
    this.boosts = const [],
    this.redPacket,
    this.memeId,
    this.mine = false,
  });

  final int id;
  final int floor;
  final int groupId;
  final String body;
  final String? imageUrl;
  final List<MemeMediaItem> media;
  final int width;
  final int height;
  final String? artworkKey;
  final bool mediaExpired;
  final bool deleted;
  final String? systemKind;
  final String? systemRef;
  final DateTime createdAt;
  final DateTime? editedAt;
  final JinhuanUser sender;
  final ChatReplyPreview? replyTo;
  final int replyCount;
  final List<ChatReaction> reactions;
  final List<ChatBoost> boosts;
  final RedPacketInfo? redPacket;
  final int? memeId;
  final bool mine;

  bool get isSystem => systemKind != null;
  bool get isDailyRank =>
      !deleted &&
      systemKind == 'rank_award' &&
      (systemRef?.startsWith('rank:daily:') ?? body.startsWith('每日榜单'));
  bool get hasRedPacket => redPacket != null;
  String? get linkedImage {
    for (final match in RegExp(r'https?://[^\s<>"\]]+').allMatches(body)) {
      final url = match[0]!.replaceFirst(RegExp(r'[.,，。!！?？;；:：]+$'), '');
      final parsed = Uri.tryParse(url);
      if (parsed != null &&
          RegExp(
            r'\.(png|jpe?g|gif|webp)$',
            caseSensitive: false,
          ).hasMatch(parsed.path)) {
        return url;
      }
    }
    return null;
  }

  List<MemeMediaItem> get viewableImages {
    if (mediaExpired || deleted) return const [];
    if (media.isNotEmpty) {
      final images = media.where((item) => item.hasViewableMedia).toList();
      if (images.isNotEmpty || imageUrl == null) return images;
    }
    final legacy = MemeMediaItem(
      url: imageUrl?.trim().isNotEmpty == true ? imageUrl : linkedImage,
      width: width,
      height: height,
    );
    return legacy.hasImage ? [legacy] : const [];
  }

  ChatMessage copyWith({
    int? id,
    int? floor,
    int? groupId,
    String? body,
    String? imageUrl,
    String? artworkKey,
    bool? mediaExpired,
    bool? deleted,
    String? systemKind,
    String? systemRef,
    DateTime? createdAt,
    DateTime? editedAt,
    JinhuanUser? sender,
    ChatReplyPreview? replyTo,
    int? replyCount,
    List<ChatReaction>? reactions,
    List<ChatBoost>? boosts,
    RedPacketInfo? redPacket,
    int? memeId,
    bool? mine,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      floor: floor ?? this.floor,
      groupId: groupId ?? this.groupId,
      body: body ?? this.body,
      imageUrl: imageUrl ?? this.imageUrl,
      media: media,
      width: width,
      height: height,
      artworkKey: artworkKey ?? this.artworkKey,
      mediaExpired: mediaExpired ?? this.mediaExpired,
      deleted: deleted ?? this.deleted,
      systemKind: systemKind ?? this.systemKind,
      systemRef: systemRef ?? this.systemRef,
      createdAt: createdAt ?? this.createdAt,
      editedAt: editedAt ?? this.editedAt,
      sender: sender ?? this.sender,
      replyTo: replyTo ?? this.replyTo,
      replyCount: replyCount ?? this.replyCount,
      reactions: reactions ?? this.reactions,
      boosts: boosts ?? this.boosts,
      redPacket: redPacket ?? this.redPacket,
      memeId: memeId ?? this.memeId,
      mine: mine ?? this.mine,
    );
  }

  static List<ChatMessage> listFromJson(Object? raw) => raw is List
      ? raw.whereType<Map<String, dynamic>>().map(ChatMessage.fromJson).toList()
      : const [];

  bool get countsAsUnread => !mine && !deleted && !isSystem;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final ts = (json['created_at'] as num?)?.toInt();
    final editTs = (json['edited_at'] as num?)?.toInt();
    final rawReactions = json['reactions'] is List
        ? json['reactions'] as List
        : const [];
    final rawBoosts = json['boosts'] is List
        ? json['boosts'] as List
        : const [];
    final rawUser = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : const <String, dynamic>{};

    final sender = JinhuanUser.fromJson(rawUser);

    final rawMedia = json['media'];
    final mediaJson = rawMedia is String
        ? _decodeMediaJson(rawMedia)
        : rawMedia is List
        ? rawMedia
        : const [];
    final image = json['image'];
    final resolvedImage = image is String && image.trim().isNotEmpty
        ? image
        : mediaAssetUrl(json['image_key']);

    return ChatMessage(
      id: (json['id'] as num?)?.toInt() ?? 0,
      floor: (json['floor'] as num?)?.toInt() ?? 0,
      groupId: (json['group_id'] as num?)?.toInt() ?? 1,
      body: (json['body'] ?? '').toString(),
      imageUrl: resolvedImage,
      media: mediaJson
          .whereType<Map<String, dynamic>>()
          .map(MemeMediaItem.fromJson)
          .toList(),
      width: (json['width'] as num?)?.toInt() ?? 240,
      height: (json['height'] as num?)?.toInt() ?? 180,
      artworkKey: json['artworkKey']?.toString(),
      mediaExpired: json['media_expired'] == true,
      deleted: json['deleted'] == true,
      systemKind: json['system_kind']?.toString(),
      systemRef: json['system_ref']?.toString(),
      createdAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ts > 1000000000000 ? ts : ts * 1000,
            )
          : DateTime.now(),
      editedAt: editTs != null
          ? DateTime.fromMillisecondsSinceEpoch(
              editTs > 1000000000000 ? editTs : editTs * 1000,
            )
          : null,
      sender: sender,
      replyTo: json['reply_to'] is Map<String, dynamic>
          ? ChatReplyPreview.fromJson(json['reply_to'] as Map<String, dynamic>)
          : null,
      replyCount: (json['reply_count'] as num?)?.toInt() ?? 0,
      reactions: rawReactions
          .whereType<Map<String, dynamic>>()
          .map(ChatReaction.fromJson)
          .toList(),
      boosts: rawBoosts
          .whereType<Map<String, dynamic>>()
          .map(ChatBoost.fromJson)
          .toList(),
      redPacket: json['redpack'] is Map<String, dynamic>
          ? RedPacketInfo.fromJson(
              json['redpack'] as Map<String, dynamic>,
              fallbackSenderId: sender.id,
              fallbackSenderName: sender.displayName,
            )
          : null,
      memeId: (json['meme_id'] as num?)?.toInt(),
      mine: json['mine'] == true,
    );
  }

  static List<dynamic> _decodeMediaJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded : const [];
    } on FormatException {
      return const [];
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'floor': floor,
      'group_id': groupId,
      'body': body,
      'image': imageUrl,
      if (media.isNotEmpty)
        'media': media.map((item) => item.toJson()).toList(),
      'width': width,
      'height': height,
      if (artworkKey != null) 'artworkKey': artworkKey,
      'media_expired': mediaExpired,
      'deleted': deleted,
      'system_kind': systemKind,
      'system_ref': ?systemRef,
      'created_at': createdAt.millisecondsSinceEpoch ~/ 1000,
      if (editedAt != null)
        'edited_at': editedAt!.millisecondsSinceEpoch ~/ 1000,
      'user': sender.toJson(),
      if (replyTo != null) 'reply_to': replyTo!.toJson(),
      'reply_count': replyCount,
      'reactions': reactions.map((e) => e.toJson()).toList(),
      'boosts': boosts.map((e) => e.toJson()).toList(),
      if (redPacket != null) 'redpack': redPacket!.toJson(),
      'meme_id': memeId,
      'mine': mine,
    };
  }
}

class DmThread {
  const DmThread({
    required this.id,
    required this.peer,
    this.lastMessageId = 0,
    this.lastBody = '',
    required this.lastAt,
    this.unread = 0,
  });

  final int id;
  final JinhuanUser peer;
  final int lastMessageId;
  final String lastBody;
  final DateTime lastAt;
  final int unread;

  DmThread copyWith({
    int? id,
    JinhuanUser? peer,
    int? lastMessageId,
    String? lastBody,
    DateTime? lastAt,
    int? unread,
  }) {
    return DmThread(
      id: id ?? this.id,
      peer: peer ?? this.peer,
      lastMessageId: lastMessageId ?? this.lastMessageId,
      lastBody: lastBody ?? this.lastBody,
      lastAt: lastAt ?? this.lastAt,
      unread: unread ?? this.unread,
    );
  }

  factory DmThread.fromJson(Map<String, dynamic> json) {
    final ts = (json['last_at'] as num?)?.toInt();
    return DmThread(
      id: (json['id'] as num?)?.toInt() ?? 0,
      peer: JinhuanUser(
        id: (json['peer_id'] as num?)?.toInt() ?? 0,
        username: (json['peer_username'] ?? 'peer').toString(),
        name: (json['peer_name'] ?? json['peer_username'] ?? '好友').toString(),
        avatar: json['peer_avatar']?.toString(),
      ),
      lastMessageId: (json['last_message_id'] as num?)?.toInt() ?? 0,
      lastBody: (json['last_body'] ?? '').toString(),
      lastAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ts > 1000000000000 ? ts : ts * 1000,
            )
          : DateTime.now(),
      unread: (json['unread'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'peer_id': peer.id,
      'peer_username': peer.username,
      'peer_name': peer.name,
      'peer_avatar': peer.avatar,
      'last_message_id': lastMessageId,
      'last_body': lastBody,
      'last_at': lastAt.millisecondsSinceEpoch ~/ 1000,
      'unread': unread,
    };
  }
}

class DmMessage {
  const DmMessage({
    required this.id,
    required this.threadId,
    required this.senderId,
    required this.senderName,
    this.senderAvatar,
    required this.body,
    this.imageUrl,
    required this.createdAt,
    this.deleted = false,
    this.mine = false,
    this.replyToText,
  });

  final int id;
  final int threadId;
  final int senderId;
  final String senderName;
  final String? senderAvatar;
  final String body;
  final String? imageUrl;
  final DateTime createdAt;
  final bool deleted;
  final bool mine;
  final String? replyToText;

  DmMessage copyWith({
    int? id,
    int? threadId,
    int? senderId,
    String? senderName,
    String? senderAvatar,
    String? body,
    String? imageUrl,
    DateTime? createdAt,
    bool? deleted,
    bool? mine,
    String? replyToText,
  }) {
    return DmMessage(
      id: id ?? this.id,
      threadId: threadId ?? this.threadId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderAvatar: senderAvatar ?? this.senderAvatar,
      body: body ?? this.body,
      imageUrl: imageUrl ?? this.imageUrl,
      createdAt: createdAt ?? this.createdAt,
      deleted: deleted ?? this.deleted,
      mine: mine ?? this.mine,
      replyToText: replyToText ?? this.replyToText,
    );
  }

  factory DmMessage.fromJson(Map<String, dynamic> json) {
    final ts = (json['created_at'] as num?)?.toInt();
    return DmMessage(
      id: (json['id'] as num?)?.toInt() ?? 0,
      threadId: (json['thread_id'] as num?)?.toInt() ?? 0,
      senderId: (json['sender_id'] as num?)?.toInt() ?? 0,
      senderName: (json['sender_name'] ?? '好友').toString(),
      senderAvatar: json['sender_avatar']?.toString(),
      body: (json['body'] ?? '').toString(),
      imageUrl: json['image']?.toString(),
      createdAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ts > 1000000000000 ? ts : ts * 1000,
            )
          : DateTime.now(),
      deleted: json['deleted'] == true,
      mine: json['mine'] == true,
      replyToText: json['reply_to_text']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'thread_id': threadId,
      'sender_id': senderId,
      'sender_name': senderName,
      'sender_avatar': senderAvatar,
      'body': body,
      'image': imageUrl,
      'created_at': createdAt.millisecondsSinceEpoch ~/ 1000,
      'deleted': deleted,
      'mine': mine,
      if (replyToText != null) 'reply_to_text': replyToText,
    };
  }
}

class StickerItem {
  const StickerItem({
    required this.id,
    required this.pack,
    required this.label,
    required this.emoji,
    this.imageUrl,
  });

  final String id;
  final String pack;
  final String label;
  final String emoji;
  final String? imageUrl;

  factory StickerItem.fromJson(Map<String, dynamic> json) {
    return StickerItem(
      id: (json['id'] ?? '').toString(),
      pack: (json['pack'] ?? 'jh').toString(),
      label: (json['label'] ?? '').toString(),
      emoji: (json['emoji'] ?? '😄').toString(),
      imageUrl: json['imageUrl']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'pack': pack,
      'label': label,
      'emoji': emoji,
      if (imageUrl != null) 'imageUrl': imageUrl,
    };
  }
}
