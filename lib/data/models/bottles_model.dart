import 'gallery_model.dart';

/// 漂流瓶匿名身份（昵称 + 像素头像）。
class BottleRollIdentity {
  const BottleRollIdentity({required this.nick, required this.avatar});

  final String nick;
  final String avatar;

  factory BottleRollIdentity.fromJson(Map<String, dynamic> json) {
    return BottleRollIdentity(
      nick: (json['nick'] ?? '').toString(),
      avatar: (json['avatar'] ?? '').toString(),
    );
  }
}

/// 漂流瓶首页概览与今日配额（`GET /api/bottles`）。
class BottleHomeState {
  const BottleHomeState({
    required this.throwLeft,
    required this.drawLeft,
    required this.throwPrice,
    required this.drawPrice,
    required this.throwPaid,
    required this.drawPaid,
    required this.balance,
    required this.moods,
    required this.max,
    required this.days,
    required this.defaultDays,
    required this.nick,
    required this.avatar,
    required this.reward,
    required this.admin,
    required this.owner,
    required this.reports,
  });

  final int throwLeft;
  final int drawLeft;

  /// `0` 表示免费，`null` 表示今日付费次数已用尽，`> 0` 表示本次需支付的 D 币。
  final int? throwPrice;
  final int? drawPrice;
  final int throwPaid;
  final int drawPaid;
  final int balance;
  final List<String> moods;
  final int max;
  final List<int> days;
  final int defaultDays;
  final String nick;
  final String avatar;
  final int reward;
  final bool admin;
  final bool owner;
  final int reports;

  BottleHomeState mergeQuotaFromJson(Map<String, dynamic> json) {
    return BottleHomeState(
      throwLeft: (json['throw_left'] as num?)?.toInt() ?? throwLeft,
      drawLeft: (json['draw_left'] as num?)?.toInt() ?? drawLeft,
      throwPrice: json.containsKey('throw_price')
          ? (json['throw_price'] as num?)?.toInt()
          : throwPrice,
      drawPrice: json.containsKey('draw_price')
          ? (json['draw_price'] as num?)?.toInt()
          : drawPrice,
      throwPaid: (json['throw_paid'] as num?)?.toInt() ?? throwPaid,
      drawPaid: (json['draw_paid'] as num?)?.toInt() ?? drawPaid,
      balance: (json['balance'] as num?)?.toInt() ?? balance,
      moods: moods,
      max: max,
      days: days,
      defaultDays: defaultDays,
      nick: nick,
      avatar: avatar,
      reward: reward,
      admin: admin,
      owner: owner,
      reports: reports,
    );
  }

  factory BottleHomeState.fromJson(Map<String, dynamic> json) {
    final rawMoods = json['moods'];
    final rawDays = json['days'];
    return BottleHomeState(
      throwLeft: (json['throw_left'] as num?)?.toInt() ?? 0,
      drawLeft: (json['draw_left'] as num?)?.toInt() ?? 0,
      throwPrice: (json['throw_price'] as num?)?.toInt(),
      drawPrice: (json['draw_price'] as num?)?.toInt(),
      throwPaid: (json['throw_paid'] as num?)?.toInt() ?? 0,
      drawPaid: (json['draw_paid'] as num?)?.toInt() ?? 0,
      balance: (json['balance'] as num?)?.toInt() ?? 0,
      moods: rawMoods is List
          ? rawMoods.map((e) => e.toString()).toList()
          : const ['平静', '开心', '想念', '难过', '迷茫', '期待', '疲惫', '感悟'],
      max: (json['max'] as num?)?.toInt() ?? 500,
      days: rawDays is List
          ? rawDays.whereType<num>().map((e) => e.toInt()).toList()
          : const [1, 3, 7, 15, 30, 90],
      defaultDays: (json['default_days'] as num?)?.toInt() ?? 30,
      nick: (json['nick'] ?? '').toString(),
      avatar: (json['avatar'] ?? '').toString(),
      reward: (json['reward'] as num?)?.toInt() ?? 0,
      admin: json['admin'] == true,
      owner: json['owner'] == true,
      reports: (json['reports'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 漂流瓶徽章信息。
class BottleBadge {
  const BottleBadge({
    required this.key,
    required this.name,
    required this.from,
  });

  final String key;
  final String name;
  final String from;

  factory BottleBadge.fromJson(Map<String, dynamic> json) {
    return BottleBadge(
      key: (json['key'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      from: (json['from'] ?? '').toString(),
    );
  }
}

/// 漂流瓶作者或回信人信息（实名或匿名）。
class BottlePerson {
  const BottlePerson({
    this.id,
    this.username,
    required this.name,
    this.avatar,
    this.sub,
    this.anon = false,
  });

  final int? id;
  final String? username;
  final String name;
  final String? avatar;
  final String? sub;
  final bool anon;

  factory BottlePerson.fromJson(Map<String, dynamic> json) {
    return BottlePerson(
      id: (json['id'] as num?)?.toInt(),
      username: json['username']?.toString(),
      name: (json['name'] ?? json['username'] ?? '匿名').toString(),
      avatar: json['avatar']?.toString(),
      sub: json['sub']?.toString(),
      anon: json['anon'] == true,
    );
  }
}

/// 漂流瓶媒体附件（兼容图片 / GIF / 视频 / 实况，可直接转 `MemeMediaItem` 预览）。
class BottleMediaItem {
  const BottleMediaItem({
    required this.u,
    this.v,
    required this.t,
    this.w,
    this.h,
    this.k,
  });

  /// 图片或视频封面地址。
  final String u;

  /// 视频地址（视频/实况时有值）。
  final String? v;

  /// 缩略图地址。
  final String t;
  final int? w;
  final int? h;

  /// 媒体类型：`g` GIF、`v` 视频、`l` 实况、`null` 静态图。
  final String? k;

  bool get isVideo => v != null && v!.isNotEmpty && k != 'l';
  bool get isLivePhoto => k == 'l' && v != null && v!.isNotEmpty;
  bool get isGif => k == 'g';

  MemeMediaItem toMemeMediaItem() {
    return MemeMediaItem(
      url: u,
      thumbnail: t,
      videoUrl: v,
      kind: k ?? (v != null && v!.isNotEmpty ? 'v' : 'i'),
      width: w ?? 800,
      height: h ?? 640,
    );
  }

  factory BottleMediaItem.fromJson(Map<String, dynamic> json) {
    final u = (json['u'] ?? '').toString();
    return BottleMediaItem(
      u: u,
      v: json['v']?.toString(),
      t: (json['t'] ?? u).toString(),
      w: (json['w'] as num?)?.toInt(),
      h: (json['h'] as num?)?.toInt(),
      k: json['k']?.toString(),
    );
  }
}

/// 扔瓶子 / 发回信时提交的已上传附件参数。
class BottleUploadPayload {
  const BottleUploadPayload({
    required this.key,
    this.poster,
    this.thumb,
    this.w,
    this.h,
    this.kind,
  });

  final String key;
  final String? poster;
  final String? thumb;
  final int? w;
  final int? h;
  final String? kind;

  Map<String, dynamic> toJson() {
    return {
      'key': key,
      if (poster != null && poster!.isNotEmpty) 'poster': poster,
      if (thumb != null && thumb!.isNotEmpty) 'thumb': thumb,
      if (w != null && w! > 0) 'w': w,
      if (h != null && h! > 0) 'h': h,
      if (kind != null && kind!.isNotEmpty) 'kind': kind,
    };
  }
}

/// 单个漂流瓶实体（对应服务端 `toView` 返回结构）。
class BottleItem {
  const BottleItem({
    required this.id,
    required this.body,
    required this.media,
    required this.mood,
    required this.day,
    required this.mine,
    required this.anon,
    this.nick,
    this.avatar,
    this.user,
    this.badge,
    required this.liked,
    required this.pooped,
    required this.kept,
    required this.likes,
    required this.replies,
    required this.expired,
    required this.state,
    this.expiresDay,
    this.poops,
    this.sunk,
    this.showBadge,
    this.mini,
  });

  final int id;
  final String body;
  final List<BottleMediaItem> media;
  final String mood;
  final String day;
  final bool mine;
  final bool anon;
  final String? nick;
  final String? avatar;
  final BottlePerson? user;
  final BottleBadge? badge;
  final bool liked;
  final bool pooped;
  final bool kept;
  final int likes;
  final int replies;
  final bool expired;
  final String state; // 'ok' | 'hidden' | 'removed'
  final String? expiresDay;
  final int? poops;
  final bool? sunk;
  final bool? showBadge;
  final bool? mini;

  String get displayName =>
      anon ? (nick?.isNotEmpty == true ? nick! : '匿名旅人') : (user?.name ?? '鱼友');

  String? get displayAvatar => anon ? avatar : user?.avatar;

  factory BottleItem.fromJson(Map<String, dynamic> json) {
    final rawMedia = json['media'];
    return BottleItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      body: (json['body'] ?? '').toString(),
      media: rawMedia is List
          ? rawMedia
                .whereType<Map>()
                .map(
                  (e) => BottleMediaItem.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      mood: (json['mood'] ?? '').toString(),
      day: (json['day'] ?? '').toString(),
      mine: json['mine'] == true,
      anon: json['anon'] == true,
      nick: json['nick']?.toString(),
      avatar: json['avatar']?.toString(),
      user: json['user'] is Map
          ? BottlePerson.fromJson(Map<String, dynamic>.from(json['user'] as Map))
          : null,
      badge: json['badge'] is Map
          ? BottleBadge.fromJson(Map<String, dynamic>.from(json['badge'] as Map))
          : null,
      liked: json['liked'] == true,
      pooped: json['pooped'] == true,
      kept: json['kept'] == true,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      replies: (json['replies'] as num?)?.toInt() ?? 0,
      expired: json['expired'] == true,
      state: (json['state'] ?? 'ok').toString(),
      expiresDay: json['expires_day']?.toString(),
      poops: (json['poops'] as num?)?.toInt(),
      sunk: json['sunk'] is bool ? json['sunk'] as bool : null,
      showBadge: json['show_badge'] is bool ? json['show_badge'] as bool : null,
      mini: json['mini'] is bool ? json['mini'] as bool : null,
    );
  }
}

/// 回信所回复目标的简要信息。
class BottleReplyTarget {
  const BottleReplyTarget({
    required this.id,
    required this.host,
    required this.name,
  });

  final int id;
  final bool host;
  final String name;

  factory BottleReplyTarget.fromJson(Map<String, dynamic> json) {
    return BottleReplyTarget(
      id: (json['id'] as num?)?.toInt() ?? 0,
      host: json['host'] == true,
      name: (json['name'] ?? '').toString(),
    );
  }
}

/// 漂流瓶单条回信。
class BottleReplyItem {
  const BottleReplyItem({
    required this.id,
    required this.body,
    required this.media,
    required this.day,
    required this.host,
    required this.mine,
    this.user,
    this.replyTo,
  });

  final int id;
  final String body;
  final List<BottleMediaItem> media;
  final String day;
  final bool host;
  final bool mine;
  final BottlePerson? user;
  final BottleReplyTarget? replyTo;

  factory BottleReplyItem.fromJson(Map<String, dynamic> json) {
    final rawMedia = json['media'];
    return BottleReplyItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      body: (json['body'] ?? '').toString(),
      media: rawMedia is List
          ? rawMedia
                .whereType<Map>()
                .map(
                  (e) => BottleMediaItem.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      day: (json['day'] ?? '').toString(),
      host: json['host'] == true,
      mine: json['mine'] == true,
      user: json['user'] is Map
          ? BottlePerson.fromJson(Map<String, dynamic>.from(json['user'] as Map))
          : null,
      replyTo: json['reply_to'] is Map
          ? BottleReplyTarget.fromJson(
              Map<String, dynamic>.from(json['reply_to'] as Map),
            )
          : null,
    );
  }
}

/// 我的瓶子列表分页响应（`GET /api/bottles/mine`）。
class BottleListPage {
  const BottleListPage({required this.items, this.next});

  final List<BottleItem> items;
  final String? next;

  factory BottleListPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return BottleListPage(
      items: raw is List
          ? raw
                .whereType<Map>()
                .map((e) => BottleItem.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
      next: json['next']?.toString(),
    );
  }
}

/// 单个漂流瓶详情响应（`GET /api/bottles/:id`）。
class BottleDetailData {
  const BottleDetailData({
    required this.bottle,
    required this.replies,
    this.next,
    this.myAlias,
  });

  final BottleItem bottle;
  final List<BottleReplyItem> replies;
  final int? next;
  final BottleRollIdentity? myAlias;

  factory BottleDetailData.fromJson(Map<String, dynamic> json) {
    final rawReplies = json['replies'];
    return BottleDetailData(
      bottle: BottleItem.fromJson(
        Map<String, dynamic>.from(json['bottle'] as Map? ?? const {}),
      ),
      replies: rawReplies is List
          ? rawReplies
                .whereType<Map>()
                .map(
                  (e) => BottleReplyItem.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      next: (json['next'] as num?)?.toInt(),
      myAlias: json['my_alias'] is Map
          ? BottleRollIdentity.fromJson(
              Map<String, dynamic>.from(json['my_alias'] as Map),
            )
          : null,
    );
  }
}

/// 漂流瓶回信分页响应（`GET /api/bottles/:id/replies`）。
class BottleRepliesPage {
  const BottleRepliesPage({required this.replies, this.next});

  final List<BottleReplyItem> replies;
  final int? next;

  factory BottleRepliesPage.fromJson(Map<String, dynamic> json) {
    final raw = json['replies'];
    return BottleRepliesPage(
      replies: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (e) => BottleReplyItem.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      next: (json['next'] as num?)?.toInt(),
    );
  }
}

/// 捞瓶子 / 扔瓶子结果（带最新配额字段）。
class BottleActionResult {
  const BottleActionResult({this.bottle, required this.rawQuota});

  final BottleItem? bottle;
  final Map<String, dynamic> rawQuota;

  factory BottleActionResult.fromJson(Map<String, dynamic> json) {
    return BottleActionResult(
      bottle: json['bottle'] is Map
          ? BottleItem.fromJson(
              Map<String, dynamic>.from(json['bottle'] as Map),
            )
          : null,
      rawQuota: json,
    );
  }
}
