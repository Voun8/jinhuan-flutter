import 'dart:convert';

import 'gallery_model.dart';
import 'user_model.dart';

class RedPacketClaim {
  const RedPacketClaim({
    required this.userId,
    required this.username,
    required this.name,
    this.avatar,
    required this.amount,
    required this.claimedAt,
    this.isKing = false,
    this.isLast = false,
  });

  final int userId;
  final String username;
  final String name;
  final String? avatar;
  final int amount;
  final DateTime claimedAt;
  final bool isKing; // 手气王
  final bool isLast; // 手气亡

  RedPacketClaim copyWith({
    int? userId,
    String? username,
    String? name,
    String? avatar,
    int? amount,
    DateTime? claimedAt,
    bool? isKing,
    bool? isLast,
  }) {
    return RedPacketClaim(
      userId: userId ?? this.userId,
      username: username ?? this.username,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      amount: amount ?? this.amount,
      claimedAt: claimedAt ?? this.claimedAt,
      isKing: isKing ?? this.isKing,
      isLast: isLast ?? this.isLast,
    );
  }

  factory RedPacketClaim.fromJson(Map<String, dynamic> json) {
    final ts = (json['claimed_at'] as num?)?.toInt();
    return RedPacketClaim(
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? 'user').toString(),
      name: (json['name'] ?? json['username'] ?? '群友').toString(),
      avatar: json['avatar']?.toString(),
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      claimedAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ts > 1000000000000 ? ts : ts * 1000,
            )
          : DateTime.now(),
      isKing: json['is_king'] == true || json['king'] == true,
      isLast: json['is_last'] == true || json['last'] == true,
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
    };
  }
}

class RedPacketInfo {
  const RedPacketInfo({
    required this.id,
    this.provider = 'coin52',
    this.mode = 'open',
    this.kind = 'random',
    required this.prompt,
    this.phrase,
    this.clue,
    this.secret,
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
    this.claimedByMe = false,
    this.myClaimAmount,
    this.claims = const [],
  });

  final String id;
  final String provider; // 'coin52' | 'native' | 'ldc' | 'free_guess'
  final String mode; // 'open' | 'phrase' | 'cipher' | 'image' | 'guess'
  final String kind; // 'random' | 'fixed'
  final String prompt;
  final String? phrase;
  final String? clue;
  final String? secret;
  final int totalAmount;
  final int totalCount;
  final int remainingCount;
  final int remainingAmount;
  final int openedCount;
  final bool hasCountLimit;
  final bool hasExpiry;
  final DateTime expiresAt;
  final String state; // 'active' | 'exhausted' | 'expired'
  final int senderId;
  final String senderName;
  final bool claimedByMe;
  final int? myClaimAmount;
  final List<RedPacketClaim> claims;

  bool get isExhausted =>
      state == 'exhausted' || (hasCountLimit && remainingCount <= 0);
  bool get isExpired =>
      state == 'expired' || (hasExpiry && DateTime.now().isAfter(expiresAt));
  bool get isOpenable => !claimedByMe && !isExhausted && !isExpired;
  String get typeBadge {
    if (mode == 'phrase') return '复读红包';
    if (mode == 'cipher' || mode == 'image') return '密语红包';
    if (mode == 'guess') return '猜词红包';
    return kind == 'fixed' ? '等额D币' : '拼手气';
  }

  RedPacketInfo copyWith({
    String? id,
    String? provider,
    String? mode,
    String? kind,
    String? prompt,
    String? phrase,
    String? clue,
    String? secret,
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
    bool? claimedByMe,
    int? myClaimAmount,
    List<RedPacketClaim>? claims,
  }) {
    return RedPacketInfo(
      id: id ?? this.id,
      provider: provider ?? this.provider,
      mode: mode ?? this.mode,
      kind: kind ?? this.kind,
      prompt: prompt ?? this.prompt,
      phrase: phrase ?? this.phrase,
      clue: clue ?? this.clue,
      secret: secret ?? this.secret,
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
      claimedByMe: claimedByMe ?? this.claimedByMe,
      myClaimAmount: myClaimAmount ?? this.myClaimAmount,
      claims: claims ?? this.claims,
    );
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
    final provider = (json['provider'] ?? 'coin52').toString();
    final mode = (json['mode'] ?? 'open').toString();
    final expRaw =
        (coin52['expires_at'] ??
                reward['ends_at'] ??
                ldc['ends_at'] ??
                snapshot['expires_at'] ??
                json['expires_at'])
            as num?;
    final rawClaims =
        coin52['recipients'] ??
        reward['claims'] ??
        ldc['claims'] ??
        json['claims'];
    final remainingRaw =
        snapshot['remaining'] ??
        coin52['remaining_count'] ??
        reward['remaining'] ??
        ldc['remaining'] ??
        json['remaining_count'];
    final totalCountRaw =
        snapshot['total'] ??
        coin52['count'] ??
        reward['count'] ??
        ldc['count'] ??
        json['ldc_count'] ??
        json['total_count'];
    final totalAmountRaw =
        coin52['total'] ??
        reward['total'] ??
        ldc['total'] ??
        json['ldc_total'] ??
        json['total_amount'];
    final hasCountLimit =
        remainingRaw != null || (provider == 'coin52' && totalCountRaw != null);
    final totalCount = (totalCountRaw as num?)?.toInt() ?? 0;
    final remainingCount =
        (remainingRaw as num?)?.toInt() ?? (hasCountLimit ? totalCount : 0);
    final myClaimRaw =
        coin52['mine'] ??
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
                json['state'] ??
                'active')
            .toString();
    final normalizedState = rawState == 'open' ? 'active' : rawState;
    return RedPacketInfo(
      id: (json['id'] ?? 'rp_${DateTime.now().millisecondsSinceEpoch}')
          .toString(),
      provider: provider,
      mode: mode,
      kind:
          (snapshot['kind'] ??
                  coin52['mode'] ??
                  json['ldc_mode'] ??
                  json['kind'] ??
                  'random')
              .toString(),
      prompt: (json['prompt'] ?? '恭喜发财，大吉大利').toString(),
      phrase: json['phrase']?.toString(),
      clue: json['clue'] is Map
          ? (json['clue'] as Map)['text']?.toString()
          : json['clue']?.toString(),
      secret: json['secret']?.toString(),
      totalAmount: (totalAmountRaw as num?)?.toInt() ?? 0,
      totalCount: totalCount,
      remainingCount: remainingCount,
      remainingAmount:
          ((coin52['remaining'] ?? json['remaining_amount'] ?? 0) as num)
              .toInt(),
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
      senderId: (json['sender_id'] as num?)?.toInt() ?? fallbackSenderId ?? 0,
      senderName: (json['sender_name'] ?? fallbackSenderName ?? '热心群友')
          .toString(),
      claimedByMe: solved,
      myClaimAmount: (myClaimRaw as num?)?.toInt(),
      claims: rawClaims is List
          ? rawClaims
                .whereType<Map<String, dynamic>>()
                .map(RedPacketClaim.fromJson)
                .toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'provider': provider,
      'mode': mode,
      'kind': kind,
      'prompt': prompt,
      if (phrase != null) 'phrase': phrase,
      if (clue != null) 'clue': clue,
      if (secret != null) 'secret': secret,
      'total_amount': totalAmount,
      'total_count': totalCount,
      'remaining_count': remainingCount,
      'remaining_amount': remainingAmount,
      'opened': openedCount,
      'expires_at': expiresAt.millisecondsSinceEpoch ~/ 1000,
      'state': state,
      'sender_id': senderId,
      'sender_name': senderName,
      'claimed_by_me': claimedByMe,
      if (myClaimAmount != null) 'my_claim_amount': myClaimAmount,
      'claims': claims.map((e) => e.toJson()).toList(),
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
  });

  final int id;
  final String username;
  final String name;
  final String text;
  final String? avatar;
  final bool hasImage;
  final bool deleted;

  ChatReplyPreview copyWith({
    int? id,
    String? username,
    String? name,
    String? text,
    String? avatar,
    bool? hasImage,
    bool? deleted,
  }) {
    return ChatReplyPreview(
      id: id ?? this.id,
      username: username ?? this.username,
      name: name ?? this.name,
      text: text ?? this.text,
      avatar: avatar ?? this.avatar,
      hasImage: hasImage ?? this.hasImage,
      deleted: deleted ?? this.deleted,
    );
  }

  factory ChatReplyPreview.fromJson(Map<String, dynamic> json) {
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
          json['thumb'] is String,
      deleted: json['deleted'] == true,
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
      final images = media.where((item) => item.hasImage).toList();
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
