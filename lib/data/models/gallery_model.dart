import 'user_model.dart';

String? mediaAssetUrl(Object? raw) {
  final value = raw is String ? raw.trim() : null;
  if (value == null || value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (value.startsWith('/') || uri?.hasScheme == true) return value;
  if (value.startsWith('img/') ||
      value.startsWith('stickers/') ||
      value.startsWith('emoji/') ||
      value.startsWith('assets/')) {
    return '/$value';
  }
  return '/img/$value';
}

bool _isMediaKind(String? value) =>
    value == 'i' ||
    value == 'g' ||
    value == 'v' ||
    value == 'l' ||
    value == 'f';

typedef MemePostsPage = ({
  List<MemePost> items,
  int offset,
  int? anchor,
  bool more,
});

enum GalleryContentMode {
  hide('隐藏敏感', '0'),
  blur('模糊显示'),
  show('直接显示'),
  only('只看 NSFW', 'only');

  const GalleryContentMode(this.label, [this.nsfw]);

  final String label;
  final String? nsfw;

  bool includes(MemePost post) => switch (this) {
    hide => !post.isSensitive,
    only => post.isSensitive,
    blur || show => true,
  };
}

class MemeMediaItem {
  const MemeMediaItem({
    this.url,
    this.thumbnail,
    this.original,
    this.viewOnly = false,
    this.videoUrl,
    this.blurred = false,
    this.kind = 'i',
    this.width = 800,
    this.height = 640,
    this.artworkKey,
  });

  final String? url;
  final String? thumbnail;
  final String? original;
  final bool viewOnly;
  final String? videoUrl;
  final bool blurred;
  final String kind; // 'i' | 'g' | 'v' | 'l'
  final int width;
  final int height;
  final String? artworkKey;

  bool get isLivePhoto =>
      kind == 'l' && (videoUrl?.trim().isNotEmpty == true);

  bool get isVideo =>
      kind == 'v' && (videoUrl?.trim().isNotEmpty == true);

  bool get hasVideoStream => videoUrl?.trim().isNotEmpty == true;

  bool get hasImage =>
      kind != 'f' &&
      (url?.trim().isNotEmpty == true || thumbnail?.trim().isNotEmpty == true);

  bool get hasViewableMedia => hasImage || isVideo || isLivePhoto;

  MemeMediaItem copyWith({
    String? url,
    String? videoUrl,
    String? kind,
    int? width,
    int? height,
    String? artworkKey,
  }) {
    return MemeMediaItem(
      url: url ?? this.url,
      thumbnail: thumbnail,
      original: original,
      viewOnly: viewOnly,
      videoUrl: videoUrl ?? this.videoUrl,
      blurred: blurred,
      kind: kind ?? this.kind,
      width: width ?? this.width,
      height: height ?? this.height,
      artworkKey: artworkKey ?? this.artworkKey,
    );
  }

  factory MemeMediaItem.fromJson(Map<String, dynamic> json) {
    final rawKey = json['k']?.toString();
    final posterKey = json['p']?.toString();
    final explicitUrl = json['u'] ?? json['url'] ?? json['image_url'];
    final explicitVideo = json['v'] ?? json['videoUrl'] ?? json['video_url'];
    final videoUrl = explicitVideo != null
        ? mediaAssetUrl(explicitVideo)
        : posterKey != null && rawKey != null && !_isMediaKind(rawKey)
        ? mediaAssetUrl(rawKey)
        : null;
    return MemeMediaItem(
      url:
          mediaAssetUrl(explicitUrl) ??
          mediaAssetUrl(
            posterKey ??
                (rawKey != null && !_isMediaKind(rawKey) ? rawKey : null),
          ) ??
          mediaAssetUrl(json['o'] ?? json['original']),
      thumbnail: mediaAssetUrl(
        json['t'] ?? json['thumbnail'] ?? json['thumb_url'],
      ),
      original: mediaAssetUrl(json['o'] ?? json['original']),
      viewOnly: json['view_only'] == true || json['view_only'] == 1,
      videoUrl: videoUrl,
      blurred: json['b'] == true || json['b'] == 1,
      kind:
          (json['kind'] ??
                  (_isMediaKind(rawKey) ? rawKey : null) ??
                  (videoUrl != null ? 'v' : 'i'))
              .toString(),
      width: switch (json['w'] ?? json['width']) {
        final num value => value.toInt(),
        _ => 800,
      },
      height: switch (json['h'] ?? json['height']) {
        final num value => value.toInt(),
        _ => 640,
      },
      artworkKey: json['artworkKey']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (url != null) 'u': url,
      if (thumbnail != null) 't': thumbnail,
      if (original != null) 'o': original,
      if (viewOnly) 'view_only': true,
      if (videoUrl != null) 'v': videoUrl,
      if (blurred) 'b': true,
      'k': kind,
      'w': width,
      'h': height,
      if (artworkKey != null) 'artworkKey': artworkKey,
    };
  }
}

class MemeReaction {
  const MemeReaction({
    required this.emoji,
    required this.count,
    this.mine = false,
  });

  final String emoji;
  final int count;
  final bool mine;

  MemeReaction copyWith({String? emoji, int? count, bool? mine}) {
    return MemeReaction(
      emoji: emoji ?? this.emoji,
      count: count ?? this.count,
      mine: mine ?? this.mine,
    );
  }

  factory MemeReaction.fromJson(Map<String, dynamic> json) {
    return MemeReaction(
      emoji: (json['emoji'] ?? '😂').toString(),
      count: (json['count'] as num?)?.toInt() ?? 0,
      mine: json['mine'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {'emoji': emoji, 'count': count, 'mine': mine};
  }
}

class OneLineReply {
  const OneLineReply({
    required this.id,
    required this.userId,
    required this.username,
    required this.name,
    this.avatar,
    required this.text,
    this.count = 1,
    this.isAgreed = false,
    required this.createdAt,
  });

  final String id;
  final int userId;
  final String username;
  final String name;
  final String? avatar;
  final String text;
  final int count;
  final bool isAgreed;
  final DateTime createdAt;

  OneLineReply copyWith({
    String? id,
    int? userId,
    String? username,
    String? name,
    String? avatar,
    String? text,
    int? count,
    bool? isAgreed,
    DateTime? createdAt,
  }) {
    return OneLineReply(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      username: username ?? this.username,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      text: text ?? this.text,
      count: count ?? this.count,
      isAgreed: isAgreed ?? this.isAgreed,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory OneLineReply.fromJson(Map<String, dynamic> json) {
    final atRaw = (json['at'] as num?)?.toInt();
    final created = atRaw != null
        ? DateTime.fromMillisecondsSinceEpoch(
            atRaw > 1000000000000 ? atRaw : atRaw * 1000,
          )
        : DateTime.now();
    return OneLineReply(
      id: (json['id'] ?? '${json['user_id'] ?? 0}_${json['text'] ?? ''}')
          .toString(),
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? 'anon').toString(),
      name: (json['name'] ?? json['username'] ?? '摸鱼友').toString(),
      avatar: json['avatar']?.toString(),
      text: (json['text'] ?? '').toString(),
      count: switch (json['n'] ?? json['count']) {
        final num value => value.toInt(),
        _ => 1,
      },
      isAgreed: json['mine'] == true || json['isAgreed'] == true,
      createdAt: created,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'username': username,
      'name': name,
      'avatar': avatar,
      'text': text,
      'n': count,
      'mine': isAgreed,
      'at': createdAt.millisecondsSinceEpoch ~/ 1000,
    };
  }
}

class MemeComment {
  const MemeComment({
    required this.id,
    required this.userId,
    required this.username,
    required this.name,
    this.avatar,
    this.trustLevel = 1,
    this.deco = const UserDeco(),
    required this.body,
    required this.createdAt,
    this.replyToId,
    this.replyToName,
    this.replyToText,
    this.canDelete = false,
  });

  final int id;
  final int userId;
  final String username;
  final String name;
  final String? avatar;
  final int trustLevel;
  final UserDeco deco;
  final String body;
  final DateTime createdAt;
  final int? replyToId;
  final String? replyToName;
  final String? replyToText;
  final bool canDelete;

  MemeComment copyWith({
    int? id,
    int? userId,
    String? username,
    String? name,
    String? avatar,
    int? trustLevel,
    UserDeco? deco,
    String? body,
    DateTime? createdAt,
    int? replyToId,
    String? replyToName,
    String? replyToText,
    bool? canDelete,
  }) {
    return MemeComment(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      username: username ?? this.username,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      trustLevel: trustLevel ?? this.trustLevel,
      deco: deco ?? this.deco,
      body: body ?? this.body,
      createdAt: createdAt ?? this.createdAt,
      replyToId: replyToId ?? this.replyToId,
      replyToName: replyToName ?? this.replyToName,
      replyToText: replyToText ?? this.replyToText,
      canDelete: canDelete ?? this.canDelete,
    );
  }

  factory MemeComment.fromJson(Map<String, dynamic> json) {
    final replyTo = json['reply_to'] is Map<String, dynamic>
        ? json['reply_to'] as Map<String, dynamic>
        : null;
    final rawCreated = (json['created_at'] as num?)?.toInt();
    return MemeComment(
      id: (json['id'] as num?)?.toInt() ?? 0,
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? 'anon').toString(),
      name: (json['name'] ?? json['username'] ?? '摸鱼友').toString(),
      avatar: json['avatar']?.toString(),
      trustLevel: (json['trust_level'] as num?)?.toInt() ?? 1,
      deco: UserDeco.fromJson(
        json['deco'] is Map<String, dynamic>
            ? json['deco'] as Map<String, dynamic>
            : null,
      ),
      body: (json['body'] ?? '').toString(),
      createdAt: rawCreated != null
          ? DateTime.fromMillisecondsSinceEpoch(
              rawCreated > 1000000000000 ? rawCreated : rawCreated * 1000,
            )
          : DateTime.now(),
      replyToId: (replyTo?['id'] as num?)?.toInt(),
      replyToName: replyTo?['name']?.toString(),
      replyToText: replyTo?['text']?.toString(),
      canDelete: json['can_delete'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'username': username,
      'name': name,
      'avatar': avatar,
      'trust_level': trustLevel,
      'deco': deco.toJson(),
      'body': body,
      'created_at': createdAt.millisecondsSinceEpoch ~/ 1000,
      if (replyToId != null)
        'reply_to': {'id': replyToId, 'name': replyToName, 'text': replyToText},
      'can_delete': canDelete,
    };
  }
}

class MemeFolder {
  const MemeFolder({
    required this.id,
    required this.name,
    this.sort = 0,
    this.count = 0,
  });

  final int id;
  final String name;
  final int sort;
  final int count;

  MemeFolder copyWith({int? id, String? name, int? sort, int? count}) {
    return MemeFolder(
      id: id ?? this.id,
      name: name ?? this.name,
      sort: sort ?? this.sort,
      count: count ?? this.count,
    );
  }

  factory MemeFolder.fromJson(Map<String, dynamic> json) {
    return MemeFolder(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '默认收藏').toString(),
      sort: (json['sort'] as num?)?.toInt() ?? 0,
      count: switch (json['n'] ?? json['count']) {
        final num value => value.toInt(),
        _ => 0,
      },
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'name': name, 'sort': sort, 'n': count};
  }
}

class DaySummary {
  const DaySummary({
    required this.day,
    required this.label,
    required this.count,
    this.unseen = 0,
    this.latestText,
    this.latestBy,
  });

  final String day; // YYYY-MM-DD
  final String label;
  final int count;
  final int unseen;
  final String? latestText;
  final String? latestBy;

  DaySummary copyWith({
    String? day,
    String? label,
    int? count,
    int? unseen,
    String? latestText,
    String? latestBy,
  }) {
    return DaySummary(
      day: day ?? this.day,
      label: label ?? this.label,
      count: count ?? this.count,
      unseen: unseen ?? this.unseen,
      latestText: latestText ?? this.latestText,
      latestBy: latestBy ?? this.latestBy,
    );
  }

  factory DaySummary.fromJson(Map<String, dynamic> json) {
    final latest = json['latest'] is Map<String, dynamic>
        ? json['latest'] as Map<String, dynamic>
        : null;
    final day = (json['day'] ?? '').toString();
    return DaySummary(
      day: day,
      label: (json['label'] ?? day).toString(),
      count: switch (json['n'] ?? json['count']) {
        final num value => value.toInt(),
        _ => 0,
      },
      unseen: (json['unseen'] as num?)?.toInt() ?? 0,
      latestText: latest?['text']?.toString(),
      latestBy: latest?['by']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'day': day,
      'label': label,
      'n': count,
      'unseen': unseen,
      if (latestText != null || latestBy != null)
        'latest': {'text': latestText, 'by': latestBy},
    };
  }
}

class MemePost {
  const MemePost({
    required this.id,
    this.kind = 'image',
    required this.title,
    this.text = '',
    this.imageUrl,
    this.thumbnail,
    this.imageCount = 0,
    this.autumnViewOnly = false,
    this.artworkKey,
    this.width = 800,
    this.height = 640,
    this.images = const [],
    this.spoiler = false,
    this.sensitive = false,
    this.featured = false,
    this.series,
    this.tags = const [],
    required this.authorId,
    required this.authorUsername,
    required this.authorName,
    this.authorAvatar,
    this.authorDeco = const UserDeco(),
    this.likeCount = 0,
    this.liked = false,
    this.reactions = const [],
    this.oneLineReplies = const [],
    this.comments = const [],
    this.favFolderIds = const [],
    required this.createdAt,
    required this.day,
    this.seen = false,
  });

  final int id;
  final String kind; // 'image' | 'text'
  final String title;
  final String text;
  final String? imageUrl;
  final String? thumbnail;
  final int imageCount;
  final bool autumnViewOnly;
  final String? artworkKey;
  final int width;
  final int height;
  final List<MemeMediaItem> images;
  final bool spoiler;
  final bool sensitive;
  final bool featured;
  final String? series;
  final List<String> tags;
  final int authorId;
  final String authorUsername;
  final String authorName;
  final String? authorAvatar;
  final UserDeco authorDeco;
  final int likeCount;
  final bool liked;
  final List<MemeReaction> reactions;
  final List<OneLineReply> oneLineReplies;
  final List<MemeComment> comments;
  final List<int> favFolderIds;
  final DateTime createdAt;
  final String day;
  final bool seen;

  bool get isTextOnly => kind == 'text';
  bool get isSensitive => sensitive || spoiler;
  List<MemeMediaItem> get viewableImages {
    final media = images.where((item) => item.hasViewableMedia).toList();
    if (media.isNotEmpty) return media;
    final cover = MemeMediaItem(
      url: imageUrl,
      thumbnail: thumbnail,
      width: width,
      height: height,
    );
    return cover.hasViewableMedia ? [cover] : const [];
  }

  bool get isFavorited => favFolderIds.isNotEmpty;
  int get reactionTotal =>
      reactions.fold<int>(0, (sum, item) => sum + item.count);
  int get replyTotal =>
      oneLineReplies.fold<int>(0, (sum, item) => sum + item.count);
  int get commentCount => comments.length;
  int get hotScore =>
      likeCount * 3 + reactionTotal * 2 + replyTotal * 2 + comments.length * 4;

  MemePost copyWith({
    int? id,
    String? kind,
    String? title,
    String? text,
    String? imageUrl,
    String? artworkKey,
    int? width,
    int? height,
    List<MemeMediaItem>? images,
    bool? spoiler,
    bool? sensitive,
    bool? featured,
    String? series,
    List<String>? tags,
    int? authorId,
    String? authorUsername,
    String? authorName,
    String? authorAvatar,
    UserDeco? authorDeco,
    int? likeCount,
    bool? liked,
    List<MemeReaction>? reactions,
    List<OneLineReply>? oneLineReplies,
    List<MemeComment>? comments,
    List<int>? favFolderIds,
    DateTime? createdAt,
    String? day,
    bool? seen,
  }) {
    return MemePost(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      text: text ?? this.text,
      imageUrl: imageUrl ?? this.imageUrl,
      thumbnail: thumbnail,
      imageCount: imageCount,
      autumnViewOnly: autumnViewOnly,
      artworkKey: artworkKey ?? this.artworkKey,
      width: width ?? this.width,
      height: height ?? this.height,
      images: images ?? this.images,
      spoiler: spoiler ?? this.spoiler,
      sensitive: sensitive ?? this.sensitive,
      featured: featured ?? this.featured,
      series: series ?? this.series,
      tags: tags ?? this.tags,
      authorId: authorId ?? this.authorId,
      authorUsername: authorUsername ?? this.authorUsername,
      authorName: authorName ?? this.authorName,
      authorAvatar: authorAvatar ?? this.authorAvatar,
      authorDeco: authorDeco ?? this.authorDeco,
      likeCount: likeCount ?? this.likeCount,
      liked: liked ?? this.liked,
      reactions: reactions ?? this.reactions,
      oneLineReplies: oneLineReplies ?? this.oneLineReplies,
      comments: comments ?? this.comments,
      favFolderIds: favFolderIds ?? this.favFolderIds,
      createdAt: createdAt ?? this.createdAt,
      day: day ?? this.day,
      seen: seen ?? this.seen,
    );
  }

  factory MemePost.fromJson(Map<String, dynamic> json) {
    final createdRaw = (json['created_at'] as num?)?.toInt();
    final created = createdRaw != null
        ? DateTime.fromMillisecondsSinceEpoch(
            createdRaw > 1000000000000 ? createdRaw : createdRaw * 1000,
          )
        : DateTime.now();
    final dayStr =
        json['day']?.toString() ??
        created
            .toUtc()
            .add(const Duration(hours: 8))
            .toIso8601String()
            .substring(0, 10);
    final imagesRaw = json['images'] is List
        ? json['images'] as List
        : const [];
    final reactionsRaw = json['reactions'] is List
        ? json['reactions'] as List
        : const [];
    final repliesRaw = json['reply_list'] is List
        ? json['reply_list'] as List
        : (json['replies'] is List ? json['replies'] as List : const []);
    final commentsRaw = json['comments'] is List
        ? json['comments'] as List
        : const [];
    final tagsRaw = json['tags'] is List ? json['tags'] as List : const [];
    final favRaw = json['fav_folders'] is List
        ? json['fav_folders'] as List
        : const [];

    return MemePost(
      id: (json['id'] as num?)?.toInt() ?? 0,
      kind: (json['kind'] ?? 'image').toString(),
      title: (json['title'] ?? '').toString(),
      text: (json['text'] ?? json['content'] ?? '').toString(),
      imageUrl: (json['image'] ?? json['thumb'])?.toString(),
      thumbnail: json['thumb']?.toString(),
      imageCount: (json['image_count'] as num?)?.toInt() ?? imagesRaw.length,
      autumnViewOnly: json['autumn_view_only'] == true,
      artworkKey: json['artworkKey']?.toString(),
      width: (json['width'] as num?)?.toInt() ?? 800,
      height: (json['height'] as num?)?.toInt() ?? 640,
      images: imagesRaw
          .whereType<Map<String, dynamic>>()
          .map(MemeMediaItem.fromJson)
          .toList(),
      spoiler: json['spoiler'] == true,
      sensitive: json['sensitive'] == true,
      featured:
          (json['featured'] is num && (json['featured'] as num) > 0) ||
          json['featured'] == true,
      series: json['series']?.toString(),
      tags: tagsRaw.map((e) => e.toString()).toList(),
      authorId: (json['author_id'] as num?)?.toInt() ?? 0,
      authorUsername: (json['author_name'] ?? 'moyu').toString(),
      authorName: (json['author_nick'] ?? json['author_name'] ?? '摸鱼友')
          .toString(),
      authorAvatar: json['author_avatar']?.toString(),
      authorDeco: UserDeco.fromJson(
        json['author_deco'] is Map<String, dynamic>
            ? json['author_deco'] as Map<String, dynamic>
            : null,
        fancy: json['author_fancy'] == true,
      ),
      likeCount: (json['like_count'] as num?)?.toInt() ?? 0,
      liked: json['liked'] == true,
      reactions: reactionsRaw
          .whereType<Map<String, dynamic>>()
          .map(MemeReaction.fromJson)
          .toList(),
      oneLineReplies: repliesRaw
          .whereType<Map<String, dynamic>>()
          .map(OneLineReply.fromJson)
          .toList(),
      comments: commentsRaw
          .whereType<Map<String, dynamic>>()
          .map(MemeComment.fromJson)
          .toList(),
      favFolderIds: favRaw.whereType<num>().map((e) => e.toInt()).toList(),
      createdAt: created,
      day: dayStr,
      seen: json['seen_at'] != null || json['seen'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'kind': kind,
      'title': title,
      'text': text,
      'image': imageUrl,
      if (thumbnail != null) 'thumb': thumbnail,
      'image_count': imageCount,
      if (autumnViewOnly) 'autumn_view_only': true,
      if (artworkKey != null) 'artworkKey': artworkKey,
      'width': width,
      'height': height,
      'images': images.map((e) => e.toJson()).toList(),
      'spoiler': spoiler,
      'sensitive': sensitive,
      'featured': featured ? 1 : 0,
      'series': series,
      'tags': tags,
      'author_id': authorId,
      'author_name': authorUsername,
      'author_nick': authorName,
      'author_avatar': authorAvatar,
      'author_deco': authorDeco.toJson(),
      'author_fancy': authorDeco.fancyName,
      'like_count': likeCount,
      'liked': liked,
      'reactions': reactions.map((e) => e.toJson()).toList(),
      'reply_list': oneLineReplies.map((e) => e.toJson()).toList(),
      'comments': comments.map((e) => e.toJson()).toList(),
      'fav_folders': favFolderIds,
      'created_at': createdAt.millisecondsSinceEpoch ~/ 1000,
      'day': day,
      'seen': seen,
    };
  }
}
