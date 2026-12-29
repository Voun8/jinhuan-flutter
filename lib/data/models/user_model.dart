class UserDeco {
  const UserDeco({
    this.attributes = const {},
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
  });

  // Preserve server-managed title levels, colors and badge options across outfit edits.
  final Map<String, dynamic> attributes;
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

  UserDeco copyWith({
    String? bubbleSkin,
    String? title,
    String? titleFont,
    String? titleShape,
    String? titleFill,
    String? titleColor,
    bool? fancyName,
    int? badgeTier,
    String? badgeId,
    List<String>? accessories,
    String? communityBubble,
    String? communityFrame,
  }) {
    return UserDeco(
      attributes: attributes,
      bubbleSkin: bubbleSkin ?? this.bubbleSkin,
      title: title ?? this.title,
      titleFont: titleFont ?? this.titleFont,
      titleShape: titleShape ?? this.titleShape,
      titleFill: titleFill ?? this.titleFill,
      titleColor: titleColor ?? this.titleColor,
      fancyName: fancyName ?? this.fancyName,
      badgeTier: badgeTier ?? this.badgeTier,
      badgeId: badgeId ?? this.badgeId,
      accessories: accessories ?? this.accessories,
      communityBubble: communityBubble ?? this.communityBubble,
      communityFrame: communityFrame ?? this.communityFrame,
      communityTitle: communityTitle,
      communityBadge: communityBadge,
      communityReply: communityReply,
      personalTitle: personalTitle,
      officialTitle: officialTitle,
      scope: scope,
      badgeMode: badgeMode,
      fancyColors: fancyColors,
    );
  }

  factory UserDeco.fromJson(Map<String, dynamic>? json, {bool fancy = false}) {
    if (json == null) {
      return UserDeco(fancyName: fancy);
    }
    final community = json['community'] is Map<String, dynamic>
        ? json['community'] as Map<String, dynamic>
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

    return UserDeco(
      attributes: {
        for (final key in const [
          'gr',
          'ft',
          'fn',
          'fl',
          'fp',
          'fxp',
          'rt',
          'cg_size',
          'cg_motion',
          'cg_random',
          'cg_fire',
          'showcase',
          'c2',
          'bc',
          'fx',
          'bs',
          'bl',
          'bn',
          'cssb',
          'csst',
        ])
          if (json[key] != null) key: json[key],
      },
      bubbleSkin: (json['bb'] ?? json['bubbleSkin'] ?? 'default').toString(),
      title: (json['t'] ?? json['title'] ?? '').toString(),
      titleFont: (json['f'] ?? json['titleFont'] ?? 'hei').toString(),
      titleShape: (json['sh'] ?? json['titleShape'] ?? 'pill').toString(),
      titleFill: (json['fill'] ?? json['titleFill'] ?? 'soft').toString(),
      titleColor: (json['c'] ?? json['titleColor'])?.toString(),
      fancyName:
          (json['fancyName'] as bool?) ?? (json['fancy'] as bool?) ?? fancy,
      badgeTier:
          ((json['bl'] ?? json['badgeTier']) as num?)?.toInt() ??
          tierFromBn ??
          1,
      badgeId: (json['bd'] ?? json['badgeId'])?.toString(),
      accessories: accessories,
      communityBubble: community['bubble']?.toString(),
      communityFrame: community['frame']?.toString(),
      communityTitle: community['title']?.toString(),
      communityBadge: community['badge']?.toString(),
      communityReply: community['reply']?.toString(),
      personalTitle: json['pt'] as String?,
      officialTitle: json['ot'] as String?,
      scope: json['sc'] as String?,
      badgeMode: json['badge_mode'] as String?,
      fancyColors:
          (json['fc'] as List?)?.whereType<String>().toList() ?? const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      ...attributes,
      'bb': bubbleSkin,
      if (title.isNotEmpty) 't': title,
      'f': titleFont,
      'sh': titleShape,
      'fill': titleFill,
      if (titleColor != null) 'c': titleColor,
      'fancy': fancyName,
      if (fancyColors.isNotEmpty) 'fc': fancyColors,
      if (scope != null) 'sc': scope,
      if (personalTitle != null) 'pt': personalTitle,
      if (officialTitle != null) 'ot': officialTitle,
      if (badgeMode != null) 'badge_mode': badgeMode,
      'badgeTier': badgeTier,
      if (badgeId != null) 'bd': badgeId,
      if (accessories.isNotEmpty) 'accessories': accessories,
      if (community.isNotEmpty) 'community': community,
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
    );
  }

  factory JinhuanUser.fromJson(Map<String, dynamic> json) {
    final fancy = json['fancy'] == true;
    final decoRaw = json['deco'] is Map<String, dynamic>
        ? json['deco'] as Map<String, dynamic>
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
