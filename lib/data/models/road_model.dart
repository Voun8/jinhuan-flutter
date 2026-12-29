import 'gallery_model.dart';
import 'user_model.dart';

/// 社区共建需求/反馈条目（`GET /api/road`）。
class RoadItem {
  const RoadItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.status,
    this.reply,
    required this.score,
    required this.comments,
    required this.createdAt,
    required this.updatedAt,
    required this.myVote,
    required this.mine,
    required this.media,
    this.sourceMsgId,
    this.sourceGroupId,
    this.skinId,
    this.skinSource,
    this.githubIssue,
    this.githubUrl,
    required this.authorName,
    required this.authorUsername,
    this.authorAvatar,
    this.authorIsAdmin = false,
    this.authorAnon = false,
    this.authorDeco,
  });

  final int id;

  /// 类型：`feature`（功能建议）、`bug`（问题反馈）、`idea`（想法讨论）。
  final String kind;
  final String title;
  final String body;

  /// 状态：`open` | `planned` | `doing` | `done` | `declined`。
  final String status;

  /// 官方回复说明。
  final String? reply;
  final int score;
  final int comments;
  final int createdAt;
  final int updatedAt;

  /// 当前用户投票：`1` 赞同、`-1` 反对、`0` 未投票。
  final int myVote;
  final bool mine;
  final List<MemeMediaItem> media;
  final int? sourceMsgId;
  final int? sourceGroupId;
  final String? skinId;
  final String? skinSource;
  final int? githubIssue;
  final String? githubUrl;
  final String authorName;
  final String authorUsername;
  final String? authorAvatar;
  final bool authorIsAdmin;
  final bool authorAnon;
  final UserDeco? authorDeco;

  RoadItem copyWith({
    int? score,
    int? myVote,
    int? comments,
    String? status,
    String? reply,
  }) {
    return RoadItem(
      id: id,
      kind: kind,
      title: title,
      body: body,
      status: status ?? this.status,
      reply: reply ?? this.reply,
      score: score ?? this.score,
      comments: comments ?? this.comments,
      createdAt: createdAt,
      updatedAt: updatedAt,
      myVote: myVote ?? this.myVote,
      mine: mine,
      media: media,
      sourceMsgId: sourceMsgId,
      sourceGroupId: sourceGroupId,
      skinId: skinId,
      skinSource: skinSource,
      githubIssue: githubIssue,
      githubUrl: githubUrl,
      authorName: authorName,
      authorUsername: authorUsername,
      authorAvatar: authorAvatar,
      authorIsAdmin: authorIsAdmin,
      authorAnon: authorAnon,
      authorDeco: authorDeco,
    );
  }

  factory RoadItem.fromJson(Map<String, dynamic> json) {
    final userMap = json['user'] is Map
        ? Map<String, dynamic>.from(json['user'] as Map)
        : const <String, dynamic>{};
    final rawMedia = json['media'];
    return RoadItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      kind: (json['kind'] ?? 'idea').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      status: (json['status'] ?? 'open').toString(),
      reply: json['reply']?.toString(),
      score: (json['score'] as num?)?.toInt() ?? 0,
      comments: (json['comments'] as num?)?.toInt() ?? 0,
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
      myVote: (json['my'] as num?)?.toInt() ?? 0,
      mine: json['mine'] == true,
      media: rawMedia is List
          ? rawMedia
                .whereType<Map>()
                .map(
                  (e) => MemeMediaItem.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      sourceMsgId: (json['source_msg_id'] as num?)?.toInt(),
      sourceGroupId: (json['source_group_id'] as num?)?.toInt(),
      skinId: json['skin_id']?.toString(),
      skinSource: json['skin_source']?.toString(),
      githubIssue: (json['github_issue'] as num?)?.toInt(),
      githubUrl: json['github_url']?.toString(),
      authorName: (userMap['name'] ?? userMap['username'] ?? '鱼友').toString(),
      authorUsername: (userMap['username'] ?? '').toString(),
      authorAvatar: userMap['avatar']?.toString(),
      authorIsAdmin: userMap['is_admin'] == true,
      authorAnon: userMap['anon'] != null,
      authorDeco: userMap['deco'] is Map
          ? UserDeco.fromJson(
              Map<String, dynamic>.from(userMap['deco'] as Map),
              fancy: userMap['fancy'] == true,
            )
          : null,
    );
  }
}

/// 社区共建条目下的评论（`GET /api/road/:id/comments`）。
class RoadComment {
  const RoadComment({
    required this.id,
    required this.body,
    required this.media,
    required this.createdAt,
    required this.authorName,
    required this.authorUsername,
    this.authorAvatar,
    this.authorIsAdmin = false,
  });

  final int id;
  final String body;
  final List<MemeMediaItem> media;
  final int createdAt;
  final String authorName;
  final String authorUsername;
  final String? authorAvatar;
  final bool authorIsAdmin;

  factory RoadComment.fromJson(Map<String, dynamic> json) {
    final userMap = json['user'] is Map
        ? Map<String, dynamic>.from(json['user'] as Map)
        : const <String, dynamic>{};
    final rawMedia = json['media'];
    return RoadComment(
      id: (json['id'] as num?)?.toInt() ?? 0,
      body: (json['body'] ?? '').toString(),
      media: rawMedia is List
          ? rawMedia
                .whereType<Map>()
                .map(
                  (e) => MemeMediaItem.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      authorName: (userMap['name'] ?? userMap['username'] ?? '鱼友').toString(),
      authorUsername: (userMap['username'] ?? '').toString(),
      authorAvatar: userMap['avatar']?.toString(),
      authorIsAdmin: userMap['is_admin'] == true,
    );
  }
}

/// 社区装扮单条变更记录（`GET /api/community-skins/updates`）。
class CommunitySkinUpdateItem {
  const CommunitySkinUpdateItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.source,
    this.previousName,
    this.publishedAt,
  });

  final String id;
  final String name;

  /// `added` 上新 | `updated` 更新 | `renamed` 更名 | `removed` 下架。
  final String kind;
  final String source;
  final String? previousName;
  final int? publishedAt;

  String get displayTitle =>
      kind == 'renamed' && previousName != null && previousName!.isNotEmpty
      ? '$previousName → $name'
      : name;

  String get kindLabel => switch (kind) {
    'added' => '上新',
    'updated' => '更新',
    'renamed' => '更名',
    'removed' => '下架',
    _ => kind,
  };

  factory CommunitySkinUpdateItem.fromJson(Map<String, dynamic> json) {
    final rawAt = json['published_at'];
    int? parsedAt;
    if (rawAt is num) {
      parsedAt = rawAt.toInt();
    } else if (rawAt is String) {
      final dt = DateTime.tryParse(rawAt);
      if (dt != null) {
        parsedAt = dt.millisecondsSinceEpoch ~/ 1000;
      }
    }
    return CommunitySkinUpdateItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['id'] ?? '').toString(),
      kind: (json['kind'] ?? 'updated').toString(),
      source: (json['source'] ?? '').toString(),
      previousName: json['previous_name']?.toString(),
      publishedAt: parsedAt,
    );
  }
}

/// 社区装扮变更总览响应。
class CommunitySkinUpdatesFeed {
  const CommunitySkinUpdatesFeed({
    required this.updates,
    required this.pending,
    this.pendingSourceAvailable = true,
  });

  final List<CommunitySkinUpdateItem> updates;
  final List<CommunitySkinUpdateItem> pending;
  final bool pendingSourceAvailable;

  factory CommunitySkinUpdatesFeed.fromJson(Map<String, dynamic> json) {
    List<CommunitySkinUpdateItem> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map(
            (e) =>
                CommunitySkinUpdateItem.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();
    }

    return CommunitySkinUpdatesFeed(
      updates: parseList(json['updates']),
      pending: parseList(json['pending']),
      pendingSourceAvailable: json['pending_source_available'] != false,
    );
  }
}

/// 社区宣传 / 推荐位卡片（`GET /api/community-promos/feed`）。
class CommunityPromoItem {
  const CommunityPromoItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.url,
    required this.description,
    required this.clicks,
    required this.revision,
    this.image,
    required this.theme,
    this.poster,
  });

  final String id;

  /// `friend` 友链 | `oauth` 接入应用。
  final String kind;
  final String title;
  final String url;
  final String description;
  final int clicks;
  final String revision;
  final String? image;
  final String theme;
  final String? poster;

  /// 与网页端 `community-promos.js:52` 一致的展示封面路径。
  String get displayImagePath {
    if (image != null && image!.isNotEmpty) return image!;
    if (theme == 'custom' && poster != null && poster!.isNotEmpty) {
      return poster!;
    }
    return '/community-promos/$theme.webp';
  }

  factory CommunityPromoItem.fromJson(Map<String, dynamic> json) {
    return CommunityPromoItem(
      id: (json['id'] ?? '').toString(),
      kind: (json['kind'] ?? 'friend').toString(),
      title: (json['title'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      clicks: (json['clicks'] as num?)?.toInt() ?? 0,
      revision: (json['revision'] ?? '').toString(),
      image: json['image']?.toString(),
      theme: (json['theme'] ?? 'friend').toString(),
      poster: json['poster']?.toString(),
    );
  }
}

/// 社区宣传位 Feed 响应。
class CommunityPromosFeed {
  const CommunityPromosFeed({required this.items, required this.moderator});

  final List<CommunityPromoItem> items;
  final bool moderator;

  factory CommunityPromosFeed.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return CommunityPromosFeed(
      items: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (e) =>
                      CommunityPromoItem.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      moderator: json['moderator'] == true,
    );
  }
}
