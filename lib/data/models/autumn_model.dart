import 'gallery_model.dart';

/// 死如秋叶板块首页信息（`GET /api/autumn/home`）。
class AutumnHomeData {
  const AutumnHomeData({
    required this.freshGifts,
    required this.boards,
    required this.imageTags,
    required this.optOut,
    required this.owner,
  });

  final int freshGifts;

  /// 栏目列表：`[('miss', '好久不见'), ('leap', '跃进'), ('tagged', '标签图片')]`。
  final List<(String key, String label)> boards;
  final List<String> imageTags;
  final bool optOut;
  final bool owner;

  AutumnHomeData copyWith({int? freshGifts, bool? optOut}) {
    return AutumnHomeData(
      freshGifts: freshGifts ?? this.freshGifts,
      boards: boards,
      imageTags: imageTags,
      optOut: optOut ?? this.optOut,
      owner: owner,
    );
  }

  factory AutumnHomeData.fromJson(Map<String, dynamic> json) {
    final rawBoards = json['boards'];
    final parsedBoards = <(String, String)>[];
    if (rawBoards is List) {
      for (final item in rawBoards) {
        if (item is List && item.length >= 2) {
          parsedBoards.add((item[0].toString(), item[1].toString()));
        }
      }
    }
    final rawTags = json['image_tags'];
    return AutumnHomeData(
      freshGifts: (json['fresh_gifts'] as num?)?.toInt() ?? 0,
      boards: parsedBoards.isNotEmpty
          ? parsedBoards
          : const [('miss', '好久不见'), ('leap', '跃进'), ('tagged', '标签图片')],
      imageTags: rawTags is List
          ? rawTags.map((e) => e.toString()).toList()
          : const ['死如秋叶', '生如夏花'],
      optOut: json['opt_out'] == true,
      owner: json['owner'] == true,
    );
  }
}

/// 死如秋叶细分标签项（`GET /api/autumn/tags`）。
class AutumnSubtag {
  const AutumnSubtag({
    required this.id,
    required this.name,
    this.state,
    this.endsAt,
  });

  final String id;
  final String name;
  final String? state;
  final int? endsAt;

  factory AutumnSubtag.fromJson(Map<String, dynamic> json) {
    return AutumnSubtag(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      state: json['state']?.toString(),
      endsAt: (json['ends_at'] as num?)?.toInt(),
    );
  }
}

/// 「好久不见」礼物档位定义。
class AutumnGiftOption {
  const AutumnGiftOption({
    required this.key,
    required this.name,
    required this.price,
    required this.text,
  });

  final String key;
  final String name;
  final int price;
  final String text;

  String get glyph => switch (key) {
    'candy' => '🍬',
    'tea' => '🧋',
    'postcard' => '💌',
    'lamp' => '💡',
    'scarf' => '🧣',
    'ticket' => '🎫',
    'dinner' => '🍲',
    _ => '🎁',
  };

  factory AutumnGiftOption.fromJson(Map<String, dynamic> json) {
    return AutumnGiftOption(
      key: (json['key'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      price: (json['price'] as num?)?.toInt() ?? 0,
      text: (json['text'] ?? '').toString(),
    );
  }
}

/// 「好久不见」墙上的一位久未露面的朋友。
class AutumnMissPerson {
  const AutumnMissPerson({
    required this.id,
    required this.username,
    required this.name,
    this.avatar,
    required this.joined,
    required this.days,
    required this.tier,
    required this.words,
    required this.misses,
    required this.missed,
    required this.gifts,
  });

  final int id;
  final String username;
  final String name;
  final String? avatar;
  final String joined;
  final int days;
  final int tier;
  final String words;
  final int misses;
  final bool missed;
  final Map<String, int> gifts;

  int get totalGifts => gifts.values.fold(0, (a, b) => a + b);

  AutumnMissPerson copyWith({
    int? misses,
    bool? missed,
    Map<String, int>? gifts,
  }) {
    return AutumnMissPerson(
      id: id,
      username: username,
      name: name,
      avatar: avatar,
      joined: joined,
      days: days,
      tier: tier,
      words: words,
      misses: misses ?? this.misses,
      missed: missed ?? this.missed,
      gifts: gifts ?? this.gifts,
    );
  }

  factory AutumnMissPerson.fromJson(Map<String, dynamic> json) {
    final rawGifts = json['gifts'];
    final parsedGifts = <String, int>{};
    if (rawGifts is Map) {
      for (final entry in rawGifts.entries) {
        final v = (entry.value as num?)?.toInt() ?? 0;
        if (v > 0) parsedGifts[entry.key.toString()] = v;
      }
    }
    return AutumnMissPerson(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? '').toString(),
      name: (json['name'] ?? json['username'] ?? '老朋友').toString(),
      avatar: json['avatar']?.toString(),
      joined: (json['joined'] ?? '').toString(),
      days: (json['days'] as num?)?.toInt() ?? 0,
      tier: (json['tier'] as num?)?.toInt() ?? 3,
      words: (json['words'] ?? '').toString(),
      misses: (json['misses'] as num?)?.toInt() ?? 0,
      missed: json['missed'] == true,
      gifts: parsedGifts,
    );
  }
}

/// 「好久不见」墙面数据（`GET /api/autumn/miss`）。
class AutumnMissWallData {
  const AutumnMissWallData({
    required this.idleDays,
    required this.gifts,
    required this.people,
  });

  final int idleDays;
  final List<AutumnGiftOption> gifts;
  final List<AutumnMissPerson> people;

  factory AutumnMissWallData.fromJson(Map<String, dynamic> json) {
    final rawGifts = json['gifts'];
    final rawPeople = json['people'];
    return AutumnMissWallData(
      idleDays: (json['idle_days'] as num?)?.toInt() ?? 15,
      gifts: rawGifts is List
          ? rawGifts
                .whereType<Map>()
                .map(
                  (e) => AutumnGiftOption.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
      people: rawPeople is List
          ? rawPeople
                .whereType<Map>()
                .map(
                  (e) => AutumnMissPerson.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
    );
  }
}

/// 「寄给我的 / 我送出的」礼物记录。
class AutumnGiftRecord {
  const AutumnGiftRecord({
    required this.id,
    required this.gift,
    required this.giftName,
    required this.note,
    required this.at,
    required this.personId,
    required this.personUsername,
    required this.personName,
    this.personAvatar,
    this.fresh = false,
    this.price,
  });

  final String id;
  final String gift;
  final String giftName;
  final String note;
  final int at;
  final int personId;
  final String personUsername;
  final String personName;
  final String? personAvatar;
  final bool fresh;
  final int? price;

  factory AutumnGiftRecord.fromJson(Map<String, dynamic> json) {
    final person = json['person'] is Map
        ? Map<String, dynamic>.from(json['person'] as Map)
        : const <String, dynamic>{};
    return AutumnGiftRecord(
      id: (json['id'] ?? '').toString(),
      gift: (json['gift'] ?? '').toString(),
      giftName: (json['gift_name'] ?? '礼物').toString(),
      note: (json['note'] ?? '').toString(),
      at: (json['at'] as num?)?.toInt() ?? 0,
      personId: (person['id'] as num?)?.toInt() ?? 0,
      personUsername: (person['username'] ?? '').toString(),
      personName: (person['name'] ?? person['username'] ?? '').toString(),
      personAvatar: person['avatar']?.toString(),
      fresh: json['fresh'] == true,
      price: (json['price'] as num?)?.toInt(),
    );
  }
}

/// 我的收送礼记录（`GET /api/autumn/miss/mine`）。
class AutumnMissMineData {
  const AutumnMissMineData({
    required this.misses,
    required this.received,
    required this.sent,
  });

  final int misses;
  final List<AutumnGiftRecord> received;
  final List<AutumnGiftRecord> sent;

  factory AutumnMissMineData.fromJson(Map<String, dynamic> json) {
    List<AutumnGiftRecord> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => AutumnGiftRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return AutumnMissMineData(
      misses: (json['misses'] as num?)?.toInt() ?? 0,
      received: parseList(json['received']),
      sent: parseList(json['sent']),
    );
  }
}

/// 跃进栏目配置（`GET /api/autumn/leap/config`）。
class AutumnLeapConfig {
  const AutumnLeapConfig({
    required this.key,
    required this.label,
    required this.intro,
    required this.categories,
    required this.rules,
    required this.confirms,
    required this.rulesVersion,
    required this.reasons,
    required this.mod,
  });

  final String key;
  final String label;
  final String intro;
  final List<(String key, String label)> categories;
  final List<String> rules;
  final List<String> confirms;
  final String rulesVersion;
  final List<(String key, String label)> reasons;
  final bool mod;

  bool get isStrict => confirms.isNotEmpty;

  String categoryLabel(String code) {
    for (final (k, l) in categories) {
      if (k == code) return l;
    }
    return code;
  }

  factory AutumnLeapConfig.fromJson(Map<String, dynamic> json) {
    List<(String, String)> parsePairs(dynamic raw) {
      final out = <(String, String)>[];
      if (raw is List) {
        for (final item in raw) {
          if (item is List && item.length >= 2) {
            out.add((item[0].toString(), item[1].toString()));
          }
        }
      }
      return out;
    }

    List<String> parseStrings(dynamic raw) {
      if (raw is! List) return const [];
      return raw.map((e) => e.toString()).toList();
    }

    return AutumnLeapConfig(
      key: (json['key'] ?? 'leap').toString(),
      label: (json['label'] ?? '跃进').toString(),
      intro: (json['intro'] ?? '').toString(),
      categories: parsePairs(json['categories']),
      rules: parseStrings(json['rules']),
      confirms: parseStrings(json['confirms']),
      rulesVersion: (json['rules_version'] ?? '').toString(),
      reasons: parsePairs(json['reasons']),
      mod: json['mod'] == true,
    );
  }
}

/// 跃进帖子人物信息。
class AutumnAuthor {
  const AutumnAuthor({
    required this.id,
    required this.username,
    required this.name,
    this.avatar,
  });

  final int id;
  final String username;
  final String name;
  final String? avatar;

  factory AutumnAuthor.fromJson(Map<String, dynamic> json) {
    return AutumnAuthor(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? '').toString(),
      name: (json['name'] ?? json['username'] ?? '').toString(),
      avatar: json['avatar']?.toString(),
    );
  }
}

/// 跃进帖子图片项（私密鉴权路径 `/api/autumn/leap/media/...`）。
class AutumnLeapMedia {
  const AutumnLeapMedia({required this.u, this.w, this.h});

  final String u;
  final int? w;
  final int? h;

  MemeMediaItem toMemeMediaItem() {
    return MemeMediaItem(
      url: u,
      thumbnail: u,
      viewOnly: true,
      kind: 'i',
      width: w ?? 800,
      height: h ?? 640,
    );
  }

  factory AutumnLeapMedia.fromJson(Map<String, dynamic> json) {
    return AutumnLeapMedia(
      u: (json['u'] ?? '').toString(),
      w: (json['w'] as num?)?.toInt(),
      h: (json['h'] as num?)?.toInt(),
    );
  }
}

/// 跃进帖子附带的资源链接。
class AutumnLeapLink {
  const AutumnLeapLink({
    required this.url,
    required this.title,
    required this.note,
  });

  final String url;
  final String title;
  final String note;

  Map<String, dynamic> toJson() => {'url': url, 'title': title, 'note': note};

  factory AutumnLeapLink.fromJson(Map<String, dynamic> json) {
    return AutumnLeapLink(
      url: (json['url'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
    );
  }
}

/// 跃进帖子（列表摘要与详情共用，按服务端原始字段保留）。
class AutumnLeapPost {
  const AutumnLeapPost({
    required this.pid,
    required this.category,
    required this.title,
    required this.autumnTags,
    required this.anon,
    this.author,
    required this.at,
    required this.mine,
    required this.canDelete,
    required this.liked,
    required this.likes,
    required this.comments,
    this.excerpt,
    this.length,
    this.cover,
    this.mediaCount = 0,
    this.linkCount = 0,
    this.body,
    this.media = const [],
    this.links = const [],
  });

  final String pid;
  final String category;
  final String title;
  final List<AutumnSubtag> autumnTags;
  final bool anon;
  final AutumnAuthor? author;
  final int at;
  final bool mine;
  final bool canDelete;
  final bool liked;
  final int likes;
  final int comments;

  // 列表模式字段
  final String? excerpt;
  final int? length;
  final AutumnLeapMedia? cover;
  final int mediaCount;
  final int linkCount;

  // 详情模式字段
  final String? body;
  final List<AutumnLeapMedia> media;
  final List<AutumnLeapLink> links;

  AutumnLeapPost copyWith({bool? liked, int? likes, int? comments}) {
    return AutumnLeapPost(
      pid: pid,
      category: category,
      title: title,
      autumnTags: autumnTags,
      anon: anon,
      author: author,
      at: at,
      mine: mine,
      canDelete: canDelete,
      liked: liked ?? this.liked,
      likes: likes ?? this.likes,
      comments: comments ?? this.comments,
      excerpt: excerpt,
      length: length,
      cover: cover,
      mediaCount: mediaCount,
      linkCount: linkCount,
      body: body,
      media: media,
      links: links,
    );
  }

  factory AutumnLeapPost.fromJson(Map<String, dynamic> json) {
    final rawTags = json['autumn_tags'];
    final rawMedia = json['media'];
    final rawLinks = json['links'];
    return AutumnLeapPost(
      pid: (json['pid'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      autumnTags: rawTags is List
          ? rawTags
                .whereType<Map>()
                .map((e) => AutumnSubtag.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
      anon: json['anon'] == true,
      author: json['author'] is Map
          ? AutumnAuthor.fromJson(
              Map<String, dynamic>.from(json['author'] as Map),
            )
          : null,
      at: (json['at'] as num?)?.toInt() ?? 0,
      mine: json['mine'] == true,
      canDelete: json['can_delete'] == true,
      liked: json['liked'] == true,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      comments: (json['comments'] as num?)?.toInt() ?? 0,
      excerpt: json['excerpt']?.toString(),
      length: (json['length'] as num?)?.toInt(),
      cover: json['cover'] is Map
          ? AutumnLeapMedia.fromJson(
              Map<String, dynamic>.from(json['cover'] as Map),
            )
          : null,
      mediaCount: (json['media_count'] as num?)?.toInt() ?? 0,
      linkCount: (json['link_count'] as num?)?.toInt() ?? 0,
      body: json['body']?.toString(),
      media: rawMedia is List
          ? rawMedia
                .whereType<Map>()
                .map(
                  (e) => AutumnLeapMedia.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      links: rawLinks is List
          ? rawLinks
                .whereType<Map>()
                .map(
                  (e) => AutumnLeapLink.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
    );
  }
}

/// 跃进帖子分页响应。
class AutumnLeapPostsPage {
  const AutumnLeapPostsPage({required this.items, this.next});

  final List<AutumnLeapPost> items;
  final String? next;

  factory AutumnLeapPostsPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final rawNext = json['next']?.toString();
    return AutumnLeapPostsPage(
      items: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (e) => AutumnLeapPost.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      next: rawNext == null || rawNext.isEmpty ? null : rawNext,
    );
  }
}

/// 跃进评论项（`GET /api/autumn/leap/posts/:pid/comments`）。
class AutumnLeapComment {
  const AutumnLeapComment({
    required this.cid,
    required this.body,
    required this.op,
    required this.anon,
    this.author,
    required this.at,
    required this.mine,
    required this.canDelete,
  });

  final String cid;
  final String body;
  final bool op;
  final bool anon;
  final AutumnAuthor? author;
  final int at;
  final bool mine;
  final bool canDelete;

  factory AutumnLeapComment.fromJson(Map<String, dynamic> json) {
    return AutumnLeapComment(
      cid: (json['cid'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      op: json['op'] == true,
      anon: json['anon'] == true,
      author: json['author'] is Map
          ? AutumnAuthor.fromJson(
              Map<String, dynamic>.from(json['author'] as Map),
            )
          : null,
      at: (json['at'] as num?)?.toInt() ?? 0,
      mine: json['mine'] == true,
      canDelete: json['can_delete'] == true,
    );
  }
}

/// 跃进评论分页响应。
class AutumnLeapCommentsPage {
  const AutumnLeapCommentsPage({required this.items, this.next});

  final List<AutumnLeapComment> items;
  final String? next;

  factory AutumnLeapCommentsPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final rawNext = json['next']?.toString();
    return AutumnLeapCommentsPage(
      items: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (e) =>
                      AutumnLeapComment.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      next: rawNext == null || rawNext.isEmpty ? null : rawNext,
    );
  }
}

/// 死如秋叶标签图片条目（`GET /api/autumn/tagged`）。
class AutumnTaggedItem {
  const AutumnTaggedItem({
    required this.id,
    this.title,
    required this.createdAt,
    required this.tags,
    required this.autumnTags,
    required this.image,
  });

  final int id;
  final String? title;
  final int createdAt;
  final List<String> tags;
  final List<AutumnSubtag> autumnTags;
  final String image;

  String get displayTitle =>
      title != null && title!.trim().isNotEmpty ? title!.trim() : '图片帖 #$id';

  MemeMediaItem toMemeMediaItem() {
    return MemeMediaItem(
      url: image,
      thumbnail: image,
      viewOnly: true,
      kind: 'i',
    );
  }

  factory AutumnTaggedItem.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final rawSubtags = json['autumn_tags'];
    return AutumnTaggedItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString(),
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      tags: rawTags is List ? rawTags.map((e) => e.toString()).toList() : const [],
      autumnTags: rawSubtags is List
          ? rawSubtags
                .whereType<Map>()
                .map((e) => AutumnSubtag.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
      image: (json['image'] ?? '').toString(),
    );
  }
}

/// 标签图片分页响应。
class AutumnTaggedPage {
  const AutumnTaggedPage({required this.items, this.next});

  final List<AutumnTaggedItem> items;
  final int? next;

  factory AutumnTaggedPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return AutumnTaggedPage(
      items: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (e) =>
                      AutumnTaggedItem.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      next: (json['next'] as num?)?.toInt(),
    );
  }
}

/// 秋叶栏目举报项。
class AutumnReportItem {
  const AutumnReportItem({
    required this.id,
    required this.kind,
    required this.reason,
    required this.reporter,
    required this.at,
    required this.hidden,
    required this.note,
    required this.title,
    required this.body,
    required this.media,
    required this.anon,
  });

  final String id;
  final String kind;
  final String reason;
  final String reporter;
  final int at;
  final bool hidden;
  final String note;
  final String title;
  final String body;
  final List<AutumnLeapMedia> media;
  final bool anon;

  factory AutumnReportItem.fromJson(Map<String, dynamic> json) {
    final rawMedia = json['media'];
    return AutumnReportItem(
      id: (json['id'] ?? '').toString(),
      kind: (json['kind'] ?? 'post').toString(),
      reason: (json['reason'] ?? '').toString(),
      reporter: (json['reporter'] ?? '').toString(),
      at: (json['at'] as num?)?.toInt() ?? 0,
      hidden: json['hidden'] == true,
      note: (json['note'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      media: rawMedia is List
          ? rawMedia
                .whereType<Map>()
                .map((e) => AutumnLeapMedia.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
      anon: json['anon'] == true,
    );
  }
}

/// 秋叶栏目举报队列。
class AutumnReportsPage {
  const AutumnReportsPage({required this.owner, required this.items});

  final bool owner;
  final List<AutumnReportItem> items;

  factory AutumnReportsPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return AutumnReportsPage(
      owner: json['owner'] == true,
      items: raw is List
          ? raw
                .whereType<Map>()
                .map((e) => AutumnReportItem.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
    );
  }
}
