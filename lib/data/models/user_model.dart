const Object _decoUnset = Object();

/// 用户装扮配置模型。
///
/// 通过 [raw] 完整保留服务端返回的所有未知/网页端高级字段（如 `gr`/`ft`/`fl`/`cg_*`/`rt`/`rf`/`showcase` 等），
/// 序列化回传 `PATCH /api/me/profile` 时基于原始 Map 合并覆盖，严禁抹除网页端装扮数据。
class UserDeco {
  const UserDeco({
    this.bubbleSkin = 'default',
    this.title = '',
    this.titleFont = 'hei',
    this.titleShape = 'pill',
    this.titleFill = 'soft',
    this.titleColor,
    this.fancyName = false,
    this.badgeTier = 1,
    this.badgeId,
    this.accessories = const [],
    this.communityBubble,
    this.communityFrame,
    this.communityTitle,
    this.communityBadge,
    this.communityReply,
    this.personalTitle,
    this.officialTitle,
    this.scope,
    this.badgeMode,
    this.fancyColors = const [],
    this.raw = const {},
  });

  final String bubbleSkin;
  final String title;
  final String titleFont;
  final String titleShape;
  final String titleFill;
  final String? titleColor;
  final bool fancyName;
  final int badgeTier;
  final String? badgeId;
  final List<String> accessories;
  final String? communityBubble;
  final String? communityFrame;
  final String? communityTitle;
  final String? communityBadge;
  final String? communityReply;
  final String? personalTitle;
  final String? officialTitle;
  final String? scope;
  final String? badgeMode;
  final List<String> fancyColors;

  /// 原始服务端 `deco` 字段镜像，保留所有未知/网页端高级字段以防保存时被抹除。
  final Map<String, dynamic> raw;

  bool get appliesInChat =>
      scope == null || scope == '' || scope == 'all' || scope == 'chat';

  Map<String, String> get community => {
    'bubble': ?communityBubble,
    'frame': ?communityFrame,
    'title': ?communityTitle,
    'badge': ?communityBadge,
    'reply': ?communityReply,
  };

  UserDeco withCommunity(Map<String, String> parts) => UserDeco.fromJson({
    ...toJson(),
    'community': parts,
    if (parts.containsKey('bubble')) 'bb': 'default',
    if (parts.containsKey('badge') && badgeMode == 'none') 'badge_mode': 'set',
    if (parts.keys.any((kind) => kind != 'frame') && !appliesInChat)
      'sc': 'all',
  });

  /// 判断某类社区装扮当前装备的皮肤 ID。
  String? communityPart(String kind) => switch (kind) {
    'bubble' => communityBubble,
    'frame' => communityFrame,
    'title' => communityTitle,
    'badge' => communityBadge,
    'reply' => communityReply,
    _ => null,
  };

  /// 使用 sentinel 支持将社区装扮等可空字段显式清空为 `null`。
  UserDeco copyWith({
    String? bubbleSkin,
    String? title,
    String? titleFont,
    String? titleShape,
    String? titleFill,
    Object? titleColor = _decoUnset,
    bool? fancyName,
    int? badgeTier,
    Object? badgeId = _decoUnset,
    List<String>? accessories,
    Object? communityBubble = _decoUnset,
    Object? communityFrame = _decoUnset,
    Object? communityTitle = _decoUnset,
    Object? communityBadge = _decoUnset,
    Object? communityReply = _decoUnset,
    Object? personalTitle = _decoUnset,
    Object? officialTitle = _decoUnset,
    Object? scope = _decoUnset,
    Object? badgeMode = _decoUnset,
    List<String>? fancyColors,
  }) {
    return UserDeco(
      bubbleSkin: bubbleSkin ?? this.bubbleSkin,
      title: title ?? this.title,
      titleFont: titleFont ?? this.titleFont,
      titleShape: titleShape ?? this.titleShape,
      titleFill: titleFill ?? this.titleFill,
      titleColor: identical(titleColor, _decoUnset)
          ? this.titleColor
          : titleColor as String?,
      fancyName: fancyName ?? this.fancyName,
      badgeTier: badgeTier ?? this.badgeTier,
      badgeId: identical(badgeId, _decoUnset)
          ? this.badgeId
          : badgeId as String?,
      accessories: accessories ?? this.accessories,
      communityBubble: identical(communityBubble, _decoUnset)
          ? this.communityBubble
          : communityBubble as String?,
      communityFrame: identical(communityFrame, _decoUnset)
          ? this.communityFrame
          : communityFrame as String?,
      communityTitle: identical(communityTitle, _decoUnset)
          ? this.communityTitle
          : communityTitle as String?,
      communityBadge: identical(communityBadge, _decoUnset)
          ? this.communityBadge
          : communityBadge as String?,
      communityReply: identical(communityReply, _decoUnset)
          ? this.communityReply
          : communityReply as String?,
      personalTitle: identical(personalTitle, _decoUnset)
          ? this.personalTitle
          : personalTitle as String?,
      officialTitle: identical(officialTitle, _decoUnset)
          ? this.officialTitle
          : officialTitle as String?,
      scope: identical(scope, _decoUnset) ? this.scope : scope as String?,
      badgeMode: identical(badgeMode, _decoUnset)
          ? this.badgeMode
          : badgeMode as String?,
      fancyColors: fancyColors ?? this.fancyColors,
      raw: raw,
    );
  }

  factory UserDeco.fromJson(Map<String, dynamic>? json, {bool fancy = false}) {
    if (json == null) {
      return UserDeco(fancyName: fancy);
    }
    final rawCopy = _cloneMap(json);
    final community = json['community'] is Map
        ? Map<String, dynamic>.from(json['community'] as Map)
        : const <String, dynamic>{};
    final rawAccessories = json['accessories'];
    final accessories = rawAccessories is List
        ? rawAccessories.map((e) => e.toString()).toList()
        : const <String>[];
    final bn = (json['bn'] as num?)?.toInt();
    final tierFromBn = bn == null
        ? null
        : (bn >= 100
              ? 5
              : bn >= 30
              ? 4
              : bn >= 10
              ? 3
              : bn >= 3
              ? 2
              : 1);

    String? readNonEmpty(dynamic v) {
      final text = v?.toString().trim();
      return (text == null || text.isEmpty) ? null : text;
    }

    return UserDeco(
      bubbleSkin: (json['bb'] ?? json['bubbleSkin'] ?? 'default').toString(),
      title: (json['t'] ?? json['title'] ?? '').toString(),
      titleFont: (json['f'] ?? json['titleFont'] ?? 'hei').toString(),
      titleShape: (json['sh'] ?? json['titleShape'] ?? 'pill').toString(),
      titleFill: (json['fill'] ?? json['titleFill'] ?? 'soft').toString(),
      titleColor: readNonEmpty(json['c'] ?? json['titleColor']),
      fancyName:
          (json['fancyName'] as bool?) ?? (json['fancy'] as bool?) ?? fancy,
      badgeTier:
          ((json['bl'] ?? json['badgeTier']) as num?)?.toInt() ??
          tierFromBn ??
          1,
      badgeId: readNonEmpty(json['bd'] ?? json['badgeId']),
      accessories: accessories,
      communityBubble: readNonEmpty(community['bubble']),
      communityFrame: readNonEmpty(community['frame']),
      communityTitle: readNonEmpty(community['title']),
      communityBadge: readNonEmpty(community['badge']),
      communityReply: readNonEmpty(community['reply']),
      personalTitle: readNonEmpty(json['pt']),
      officialTitle: readNonEmpty(json['ot']),
      scope: readNonEmpty(json['sc']),
      badgeMode: readNonEmpty(json['badge_mode']),
      fancyColors:
          (json['fc'] as List?)?.whereType<String>().toList() ?? const [],
      raw: rawCopy,
    );
  }

  /// 基于 [raw] 合并已知字段，保留所有未知/网页端高级字段（如 `gr`/`ft`/`fl`/`cg_*`/`rt`/`rf`）。
  Map<String, dynamic> toJson() {
    final merged = _cloneMap(raw);
    merged['bb'] = bubbleSkin;
    if (title.isNotEmpty) {
      merged['t'] = title;
    } else {
      merged.remove('t');
      merged.remove('title');
    }
    merged['f'] = titleFont;
    merged['sh'] = titleShape;
    merged['fill'] = titleFill;
    if (titleColor != null && titleColor!.isNotEmpty) {
      merged['c'] = titleColor;
    } else {
      merged.remove('c');
    }
    merged['fancy'] = fancyName;
    if (fancyColors.isNotEmpty) {
      merged['fc'] = fancyColors;
    } else {
      merged.remove('fc');
    }
    if (scope != null && scope!.isNotEmpty) {
      merged['sc'] = scope;
    } else {
      merged.remove('sc');
    }
    if (personalTitle != null && personalTitle!.isNotEmpty) {
      merged['pt'] = personalTitle;
    } else {
      merged.remove('pt');
    }
    if (officialTitle != null && officialTitle!.isNotEmpty) {
      merged['ot'] = officialTitle;
    } else {
      merged.remove('ot');
    }
    if (badgeMode != null && badgeMode!.isNotEmpty) {
      merged['badge_mode'] = badgeMode;
    } else {
      merged.remove('badge_mode');
    }
    merged['badgeTier'] = badgeTier;
    if (badgeId != null && badgeId!.isNotEmpty) {
      merged['bd'] = badgeId;
    } else {
      merged.remove('bd');
    }
    if (accessories.isNotEmpty) {
      merged['accessories'] = accessories;
    } else {
      merged.remove('accessories');
    }

    final existingCommunity = merged['community'] is Map
        ? Map<String, dynamic>.from(merged['community'] as Map)
        : <String, dynamic>{};
    void setPart(String key, String? value) {
      if (value != null && value.isNotEmpty) {
        existingCommunity[key] = value;
      } else {
        existingCommunity.remove(key);
      }
    }

    setPart('bubble', communityBubble);
    setPart('frame', communityFrame);
    setPart('title', communityTitle);
    setPart('badge', communityBadge);
    setPart('reply', communityReply);
    if (existingCommunity.isNotEmpty) {
      merged['community'] = existingCommunity;
    } else {
      merged.remove('community');
    }
    return merged;
  }

  static Map<String, dynamic> _cloneMap(Map<String, dynamic> source) {
    return {
      for (final entry in source.entries)
        entry.key: switch (entry.value) {
          final Map map => _cloneMap(Map<String, dynamic>.from(map)),
          final List list => List<dynamic>.from(list),
          final other => other,
        },
    };
  }
}

class JinhuanUser {
  const JinhuanUser({
    required this.id,
    required this.username,
    required this.name,
    this.avatar,
    this.trustLevel = 1,
    this.isAdmin = false,
    this.chatAdmin,
    this.coins = 0,
    this.bio = '',
    this.joinedAt,
    this.lastSeen,
    this.postsCount = 0,
    this.repliesCount = 0,
    this.commentsCount = 0,
    this.deco = const UserDeco(),
    this.badges = const [],
    this.isBot = false,
    this.anon,
    this.abyssIdentity,
    this.abyssVisits = 0,
    this.autumnAccess = false,
    this.ascentCrown = false,
    this.missGifts = 0,
    this.newbie = false,
  });

  final int id;
  final String username;
  final String name;
  final String? avatar;
  final int trustLevel;
  final bool isAdmin;
  final bool? chatAdmin;
  final int coins;
  final String bio;
  final DateTime? joinedAt;
  final DateTime? lastSeen;
  final int postsCount;
  final int repliesCount;
  final int commentsCount;
  final UserDeco deco;
  final List<String> badges;
  final bool isBot;
  final Map<String, dynamic>? anon;
  final String? abyssIdentity;
  final int abyssVisits;

  /// 是否拥有「死如秋叶」板块访问权限（对应 `/api/me` 的 `user.autumn_access`）。
  final bool autumnAccess;
  final bool ascentCrown;

  /// 「死如秋叶 · 好久不见」未读礼物数（对应 `/api/me` 的 `user.miss_gifts`）。
  final int missGifts;

  /// 是否受 30 天新手门控限制（对应 `/api/me` 顶层 `newbie`）。
  final bool newbie;

  String get displayName => name.isNotEmpty ? name : username;

  JinhuanUser copyWith({
    int? id,
    String? username,
    String? name,
    String? avatar,
    int? trustLevel,
    bool? isAdmin,
    bool? chatAdmin,
    int? coins,
    String? bio,
    DateTime? joinedAt,
    DateTime? lastSeen,
    int? postsCount,
    int? repliesCount,
    int? commentsCount,
    UserDeco? deco,
    List<String>? badges,
    bool? isBot,
    bool? autumnAccess,
    bool? ascentCrown,
    int? missGifts,
    bool? newbie,
  }) {
    return JinhuanUser(
      id: id ?? this.id,
      username: username ?? this.username,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      trustLevel: trustLevel ?? this.trustLevel,
      isAdmin: isAdmin ?? this.isAdmin,
      chatAdmin: chatAdmin ?? this.chatAdmin,
      coins: coins ?? this.coins,
      bio: bio ?? this.bio,
      joinedAt: joinedAt ?? this.joinedAt,
      lastSeen: lastSeen ?? this.lastSeen,
      postsCount: postsCount ?? this.postsCount,
      repliesCount: repliesCount ?? this.repliesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      deco: deco ?? this.deco,
      badges: badges ?? this.badges,
      isBot: isBot ?? this.isBot,
      anon: anon,
      abyssIdentity: abyssIdentity,
      abyssVisits: abyssVisits,
      autumnAccess: autumnAccess ?? this.autumnAccess,
      ascentCrown: ascentCrown ?? this.ascentCrown,
      missGifts: missGifts ?? this.missGifts,
      newbie: newbie ?? this.newbie,
    );
  }

  factory JinhuanUser.fromJson(
    Map<String, dynamic> json, {
    bool? newbieOverride,
  }) {
    final fancy = json['fancy'] == true;
    final decoRaw = json['deco'] is Map
        ? Map<String, dynamic>.from(json['deco'] as Map)
        : null;
    final rawBadges = json['badges'];
    return JinhuanUser(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? 'guest').toString(),
      name: (json['name'] ?? json['nick'] ?? json['username'] ?? '摸鱼友')
          .toString(),
      avatar: json['avatar']?.toString(),
      trustLevel: switch (json['trust_level'] ?? json['trustLevel']) {
        final num value => value.toInt(),
        _ => 1,
      },
      isAdmin: json['is_admin'] == true || json['isAdmin'] == true,
      chatAdmin: json['chat_admin'] is bool ? json['chat_admin'] as bool : null,
      coins: (json['coins'] as num?)?.toInt() ?? 0,
      bio: (json['bio'] ?? '').toString(),
      joinedAt: _parseEpoch(json['joined_at']),
      lastSeen: _parseEpoch(json['last_seen']),
      postsCount: (json['posts'] as num?)?.toInt() ?? 0,
      repliesCount: (json['replies'] as num?)?.toInt() ?? 0,
      commentsCount: (json['comments'] as num?)?.toInt() ?? 0,
      deco: UserDeco.fromJson(decoRaw, fancy: fancy),
      badges: rawBadges is List
          ? rawBadges.map((e) => e.toString()).toList()
          : const [],
      isBot: json['is_bot'] == true || json['ai'] == true,
      abyssIdentity: json['abyss_identity']?.toString(),
      abyssVisits: (json['abyss_visits'] as num?)?.toInt() ?? 0,
      anon: json['anon'] is Map<String, dynamic>
          ? json['anon'] as Map<String, dynamic>
          : null,
      autumnAccess:
          json['autumn_access'] == true || json['autumnAccess'] == true,
      ascentCrown:
          json['ascent_crown'] == true || json['ascentCrown'] == true,
      missGifts: (json['miss_gifts'] as num?)?.toInt() ?? 0,
      newbie: newbieOverride ?? (json['newbie'] == true),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'name': name,
      'avatar': avatar,
      'trust_level': trustLevel,
      'is_admin': isAdmin,
      'chat_admin': ?chatAdmin,
      'coins': coins,
      'bio': bio,
      if (joinedAt != null)
        'joined_at': joinedAt!.millisecondsSinceEpoch ~/ 1000,
      if (lastSeen != null)
        'last_seen': lastSeen!.millisecondsSinceEpoch ~/ 1000,
      'posts': postsCount,
      'replies': repliesCount,
      'comments': commentsCount,
      'fancy': deco.fancyName,
      'deco': deco.toJson(),
      'badges': badges,
      'is_bot': isBot,
      'anon': ?anon,
      'abyss_identity': ?abyssIdentity,
      if (abyssVisits > 0) 'abyss_visits': abyssVisits,
      'autumn_access': autumnAccess,
      'ascent_crown': ascentCrown,
      'miss_gifts': missGifts,
      'newbie': newbie,
    };
  }

  static DateTime? _parseEpoch(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      final value = raw.toInt();
      if (value <= 0) return null;
      return value > 1000000000000
          ? DateTime.fromMillisecondsSinceEpoch(value)
          : DateTime.fromMillisecondsSinceEpoch(value * 1000);
    }
    if (raw is String) {
      return DateTime.tryParse(raw);
    }
    return null;
  }
}

class AuthConfig {
  const AuthConfig({
    this.open = true,
    this.email = true,
    this.google = false,
    this.github = false,
    this.linuxdo = true,
    this.passwordLogin = true,
    this.registerMode = 'open',
  });

  final bool open;
  final bool email;
  final bool google;
  final bool github;
  final bool linuxdo;
  final bool passwordLogin;
  final String registerMode;

  factory AuthConfig.fromJson(Map<String, dynamic> json) {
    return AuthConfig(
      open: json['open'] != false,
      email: json['email'] == true,
      google: json['google'] == true,
      github: json['github'] == true,
      linuxdo: json['linuxdo'] != false,
      passwordLogin: json['password_login'] == true,
      registerMode: (json['register_mode'] ?? 'open').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'open': open,
      'email': email,
      'google': google,
      'github': github,
      'linuxdo': linuxdo,
      'password_login': passwordLogin,
      'register_mode': registerMode,
    };
  }
}
