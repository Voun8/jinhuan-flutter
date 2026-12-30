import 'package:dio/dio.dart';

import '../../data/models/autumn_model.dart';
import '../../data/models/bottles_model.dart';
import '../../data/models/road_model.dart';
import 'jinhuan_api_client.dart';

/// 网页端新模块（漂流瓶 `/bottles`、社区共建 `/road`、死如秋叶 `/autumn`）纯原生接口扩展。
extension JinhuanWebModulesApi on JinhuanApiClient {
  // ==================== 漂流瓶（/api/bottles） ====================

  /// 获取漂流瓶首页概览、配额与心情配置（`GET /api/bottles`）。
  Future<BottleHomeState> getBottlesHome() async {
    final data = await getJson('/api/bottles');
    return BottleHomeState.fromJson(data);
  }

  /// 重新随机匿名昵称与像素头像（`GET /api/bottles/roll`）。
  Future<BottleRollIdentity> rollBottleIdentity() async {
    final data = await getJson('/api/bottles/roll');
    return BottleRollIdentity.fromJson(data);
  }

  /// 漂流瓶附件上传（`POST /api/uploads`，附带 `for=bottle` 与 `purpose=bottle`）。
  ///
  /// 服务端会擦除 EXIF 并返回 `{ key, mime, ... }`。
  Future<Map<String, dynamic>> uploadBottleMedia({
    required List<int> bytes,
    required String filename,
    String? nonce,
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      'for': 'bottle',
      'purpose': 'bottle',
      'nonce': ?nonce,
    });
    return postMultipart('/api/uploads', form);
  }

  /// 扔出一个漂流瓶（`POST /api/bottles`）。
  Future<BottleActionResult> throwBottle({
    required String op,
    required String body,
    String mood = '',
    int days = 30,
    bool anon = true,
    String? nick,
    String? avatar,
    bool showBadge = true,
    int? price,
    bool mini = true,
    List<BottleUploadPayload> media = const [],
  }) async {
    final data = await postJson('/api/bottles', {
      'op': op,
      'body': body,
      'mood': mood,
      'days': days,
      'anon': anon,
      if (anon && nick != null) 'nick': nick,
      if (anon && avatar != null && avatar.isNotEmpty) 'avatar': avatar,
      'show_badge': showBadge,
      'mini': mini,
      'price': ?price,
      if (media.isNotEmpty) 'media': media.map((m) => m.toJson()).toList(),
    });
    return BottleActionResult.fromJson(data);
  }

  /// 捞一个漂流瓶（`POST /api/bottles/draw`）。
  Future<BottleActionResult> drawBottle({
    required String op,
    String mood = '',
    int? price,
  }) async {
    final data = await postJson('/api/bottles/draw', {
      'op': op,
      'mood': mood,
      'price': ?price,
    });
    return BottleActionResult.fromJson(data);
  }

  /// 获取我的瓶子列表（`GET /api/bottles/mine?tab=...&cursor=...`）。
  ///
  /// [tab] 支持：`thrown`、`drawn`、`liked`、`replied`、`kept`。
  Future<BottleListPage> getMyBottles({
    required String tab,
    String? cursor,
  }) async {
    final data = await getJson(
      '/api/bottles/mine',
      queryParameters: {
        'tab': tab,
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      },
    );
    return BottleListPage.fromJson(data);
  }

  /// 获取单个漂流瓶详情及首屏回信（`GET /api/bottles/:id`）。
  Future<BottleDetailData> getBottleDetail(int id) async {
    final data = await getJson('/api/bottles/$id');
    return BottleDetailData.fromJson(data);
  }

  /// 删除漂流瓶（`DELETE /api/bottles/:id`）。
  Future<void> deleteBottle(int id) async {
    await deleteJson('/api/bottles/$id');
  }

  /// 切换匿名瓶徽章显隐（`PUT /api/bottles/:id/badge`）。
  Future<BottleItem> setBottleBadgeVisible(int id, bool on) async {
    final data = await putJson('/api/bottles/$id/badge', {'on': on});
    return BottleItem.fromJson(
      Map<String, dynamic>.from(data['bottle'] as Map? ?? const {}),
    );
  }

  /// 漂流瓶互动开关：喜欢（`like`）、不喜欢（`poop`）、收藏（`keep`）。
  Future<BottleItem> toggleBottleReaction({
    required int id,
    required String action,
    required bool on,
  }) async {
    final path = '/api/bottles/$id/$action';
    final data = on ? await putJson(path) : await deleteJson(path);
    return BottleItem.fromJson(
      Map<String, dynamic>.from(data['bottle'] as Map? ?? const {}),
    );
  }

  /// 分页加载漂流瓶回信（`GET /api/bottles/:id/replies?after=...`）。
  Future<BottleRepliesPage> getBottleReplies(int id, {int after = 0}) async {
    final data = await getJson(
      '/api/bottles/$id/replies',
      queryParameters: {if (after > 0) 'after': after},
    );
    return BottleRepliesPage.fromJson(data);
  }

  /// 寄出漂流瓶回信（`POST /api/bottles/:id/replies`）。
  Future<BottleReplyItem> sendBottleReply({
    required int bottleId,
    required String op,
    required String body,
    bool anon = false,
    String? nick,
    String? avatar,
    int? replyTo,
    bool? asHost,
    List<BottleUploadPayload> media = const [],
  }) async {
    final data = await postJson('/api/bottles/$bottleId/replies', {
      'op': op,
      'body': body,
      'anon': anon,
      if (anon && nick != null && nick.isNotEmpty) 'nick': nick,
      if (anon && avatar != null && avatar.isNotEmpty) 'avatar': avatar,
      'reply_to': ?replyTo,
      'as_host': ?asHost,
      if (media.isNotEmpty) 'media': media.map((m) => m.toJson()).toList(),
    });
    return BottleReplyItem.fromJson(
      Map<String, dynamic>.from(data['reply'] as Map? ?? const {}),
    );
  }

  /// 删除漂流瓶回信（`DELETE /api/bottles/replies/:rid`）。
  Future<void> deleteBottleReply(int replyId) async {
    await deleteJson('/api/bottles/replies/$replyId');
  }

  /// 举报漂流瓶（`POST /api/bottles/:id/report`）。
  Future<void> reportBottle(int bottleId, {String reason = ''}) async {
    await postJson('/api/bottles/$bottleId/report', {'reason': reason});
  }

  // ==================== 社区共建（/api/road、装扮更新、社区宣传） ====================

  /// 获取社区共建建议与路线图列表（`GET /api/road`）。
  Future<List<RoadItem>> getRoadItems({
    String kind = '',
    String status = '',
    String sort = 'hot',
  }) async {
    final data = await getJson(
      '/api/road',
      queryParameters: {
        if (kind.isNotEmpty) 'kind': kind,
        if (status.isNotEmpty) 'status': status,
        if (sort.isNotEmpty) 'sort': sort,
      },
    );
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => RoadItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 提交新的社区共建建议/反馈（`POST /api/road`）。
  Future<int> createRoadItem({
    required String kind,
    required String title,
    required String body,
  }) async {
    final data = await postJson('/api/road', {
      'kind': kind,
      'title': title,
      'body': body,
    });
    return (data['id'] as num?)?.toInt() ?? 0;
  }

  /// 对社区共建条目投票或取消投票（`POST /api/road/:id/vote`，`v: 1 | 0 | -1`）。
  Future<({int score, int my})> voteRoadItem(int id, int v) async {
    final data = await postJson('/api/road/$id/vote', {'v': v});
    return (
      score: (data['score'] as num?)?.toInt() ?? 0,
      my: (data['my'] as num?)?.toInt() ?? v,
    );
  }

  /// 删除自己提交的共建条目（`DELETE /api/road/:id`）。
  Future<void> deleteRoadItem(int id) async {
    await deleteJson('/api/road/$id');
  }

  /// 获取共建条目评论列表（`GET /api/road/:id/comments`）。
  Future<List<RoadComment>> getRoadComments(int id) async {
    final data = await getJson('/api/road/$id/comments');
    final raw = data['comments'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => RoadComment.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 发表共建条目评论（`POST /api/road/:id/comments`）。
  Future<void> postRoadComment(int id, String body) async {
    await postJson('/api/road/$id/comments', {'body': body});
  }

  /// 获取社区装扮动态更新流（`GET /api/community-skins/updates`）。
  Future<CommunitySkinUpdatesFeed> getCommunitySkinUpdates() async {
    final data = await getJson('/api/community-skins/updates');
    return CommunitySkinUpdatesFeed.fromJson(data);
  }

  /// 获取社区推荐/宣传位列表（`GET /api/community-promos/feed`）。
  Future<CommunityPromosFeed> getCommunityPromosFeed() async {
    final data = await getJson('/api/community-promos/feed');
    return CommunityPromosFeed.fromJson(data);
  }

  /// 上报社区宣传位点击（`POST /api/community-promos/click`）。
  Future<int> recordCommunityPromoClick({
    required String id,
    required String revision,
  }) async {
    final data = await postJson('/api/community-promos/click', {
      'id': id,
      'revision': revision,
    });
    return (data['clicks'] as num?)?.toInt() ?? 0;
  }

  // ==================== 死如秋叶（/api/autumn/*） ====================

  /// 获取死如秋叶首页权限与栏目信息（`GET /api/autumn/home`）。
  Future<AutumnHomeData> getAutumnHome() async {
    final data = await getJson('/api/autumn/home');
    return AutumnHomeData.fromJson(data);
  }

  /// 获取死如秋叶细分标签（`GET /api/autumn/tags`）。
  Future<List<AutumnSubtag>> getAutumnTags() async {
    final data = await getJson('/api/autumn/tags');
    final raw = data['tags'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AutumnSubtag.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 获取「好久不见」纪念墙数据（`GET /api/autumn/miss`）。
  Future<AutumnMissWallData> getAutumnMissWall() async {
    final data = await getJson('/api/autumn/miss');
    return AutumnMissWallData.fromJson(data);
  }

  /// 对墙上老朋友点亮今日想念（`POST /api/autumn/miss/:id/hello`）。
  Future<({int misses, bool missed})> sayHelloAutumnMiss(int userId) async {
    final data = await postJson('/api/autumn/miss/$userId/hello');
    return (
      misses: (data['misses'] as num?)?.toInt() ?? 0,
      missed: data['missed'] == true,
    );
  }

  /// 查询当前 D 币余额（`GET /api/autumn/miss/wallet`）。
  Future<int> getAutumnMissWalletBalance() async {
    final data = await getJson('/api/autumn/miss/wallet');
    return (data['balance'] as num?)?.toInt() ?? 0;
  }

  /// 给墙上老朋友送出 D 币礼物（`POST /api/autumn/miss/:id/gift`）。
  Future<({bool sent, bool duplicate, int price, int balance})>
  sendAutumnMissGift({
    required int userId,
    required String giftKey,
    required int price,
    required String note,
    required String nonce,
  }) async {
    final data = await postJson('/api/autumn/miss/$userId/gift', {
      'gift': giftKey,
      'price': price,
      'note': note,
      'nonce': nonce,
      'confirm': true,
    });
    return (
      sent: data['sent'] == true,
      duplicate: data['duplicate'] == true,
      price: (data['price'] as num?)?.toInt() ?? price,
      balance: (data['balance'] as num?)?.toInt() ?? 0,
    );
  }

  /// 获取寄给我的 / 我送出的礼物记录（`GET /api/autumn/miss/mine`）。
  Future<AutumnMissMineData> getAutumnMissMine() async {
    final data = await getJson('/api/autumn/miss/mine');
    return AutumnMissMineData.fromJson(data);
  }

  /// 标记收到的想念礼物为已读（`POST /api/autumn/miss/mine/seen`）。
  Future<void> markAutumnMissGiftsSeen() async {
    await postJson('/api/autumn/miss/mine/seen');
  }

  /// 收起某条收到的礼物（`DELETE /api/autumn/miss/mine/:gid`）。
  Future<void> hideAutumnReceivedGift(String giftId) async {
    await deleteJson('/api/autumn/miss/mine/$giftId');
  }

  /// 切换「以后不在好久不见墙展示我」（`PUT /api/autumn/miss/opt-out`）。
  Future<bool> setAutumnMissOptOut(bool on) async {
    final data = await putJson('/api/autumn/miss/opt-out', {'on': on});
    return data['opt_out'] == true;
  }

  /// 获取跃进栏目配置（`GET /api/autumn/leap/config`）。
  Future<AutumnLeapConfig> getAutumnLeapConfig({String boardKey = 'leap'}) async {
    final data = await getJson('/api/autumn/$boardKey/config');
    return AutumnLeapConfig.fromJson(data);
  }

  /// 分页获取跃进帖子列表（`GET /api/autumn/leap/posts`）。
  Future<AutumnLeapPostsPage> getAutumnLeapPosts({
    String boardKey = 'leap',
    String category = '',
    String subtag = '',
    bool mine = false,
    String? before,
  }) async {
    final data = await getJson(
      '/api/autumn/$boardKey/posts',
      queryParameters: {
        if (category.isNotEmpty) 'category': category,
        if (subtag.isNotEmpty) 'subtag': subtag,
        if (mine) 'mine': '1',
        if (before != null && before.isNotEmpty) 'before': before,
      },
    );
    return AutumnLeapPostsPage.fromJson(data);
  }

  /// 获取跃进单帖详情（`GET /api/autumn/leap/posts/:pid`）。
  Future<AutumnLeapPost> getAutumnLeapPostDetail(
    String pid, {
    String boardKey = 'leap',
  }) async {
    final data = await getJson('/api/autumn/$boardKey/posts/$pid');
    return AutumnLeapPost.fromJson(
      Map<String, dynamic>.from(data['post'] as Map? ?? const {}),
    );
  }

  /// 上传跃进静态图片（`POST /api/autumn/leap/uploads`）。
  Future<Map<String, dynamic>> uploadAutumnLeapImage({
    String boardKey = 'leap',
    required List<int> bytes,
    required String filename,
    required String nonce,
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      'nonce': nonce,
    });
    return postMultipart('/api/autumn/$boardKey/uploads', form);
  }

  /// 发布跃进帖子（`POST /api/autumn/leap/posts`）。
  Future<String> createAutumnLeapPost({
    String boardKey = 'leap',
    required String requestId,
    required String title,
    required String body,
    required String category,
    bool anon = false,
    List<AutumnLeapLink> links = const [],
    List<Map<String, dynamic>> media = const [],
    List<String> autumnTagIds = const [],
    List<bool> confirms = const [],
    String? rulesVersion,
  }) async {
    final data = await postJson('/api/autumn/$boardKey/posts', {
      'request_id': requestId,
      'title': title,
      'body': body,
      'category': category,
      'anon': anon,
      if (links.isNotEmpty) 'links': links.map((l) => l.toJson()).toList(),
      if (media.isNotEmpty) 'media': media,
      if (autumnTagIds.isNotEmpty) 'autumn_tag_ids': autumnTagIds,
      if (confirms.isNotEmpty) 'confirms': confirms,
      if (confirms.isNotEmpty) 'rules_version': rulesVersion,
    });
    return (data['pid'] ?? '').toString();
  }

  /// 删除跃进帖子（`DELETE /api/autumn/leap/posts/:pid`）。
  Future<void> deleteAutumnLeapPost(String pid, {String boardKey = 'leap'}) async {
    await deleteJson('/api/autumn/$boardKey/posts/$pid');
  }

  /// 点赞或取消点赞跃进帖子（`PUT /api/autumn/leap/posts/:pid/like`）。
  Future<({bool liked, int likes})> setAutumnLeapPostLike(
    String pid,
    bool on, {
    String boardKey = 'leap',
  }) async {
    final data = await putJson('/api/autumn/$boardKey/posts/$pid/like', {'on': on});
    return (
      liked: data['liked'] == true,
      likes: (data['likes'] as num?)?.toInt() ?? 0,
    );
  }

  /// 获取跃进帖子评论（`GET /api/autumn/leap/posts/:pid/comments`）。
  Future<AutumnLeapCommentsPage> getAutumnLeapComments(
    String pid, {
    String boardKey = 'leap',
    String? after,
  }) async {
    final data = await getJson(
      '/api/autumn/$boardKey/posts/$pid/comments',
      queryParameters: {if (after != null && after.isNotEmpty) 'after': after},
    );
    return AutumnLeapCommentsPage.fromJson(data);
  }

  /// 发表跃进帖子评论（`POST /api/autumn/leap/posts/:pid/comments`）。
  Future<void> postAutumnLeapComment({
    String boardKey = 'leap',
    required String pid,
    required String requestId,
    required String body,
  }) async {
    await postJson('/api/autumn/$boardKey/posts/$pid/comments', {
      'request_id': requestId,
      'body': body,
    });
  }

  /// 删除跃进帖子评论（`DELETE /api/autumn/leap/posts/:pid/comments/:cid`）。
  Future<void> deleteAutumnLeapComment(
    String pid,
    String cid, {
    String boardKey = 'leap',
  }) async {
    await deleteJson('/api/autumn/$boardKey/posts/$pid/comments/$cid');
  }

  /// 举报秋叶栏目中的帖子或评论。
  Future<bool> reportAutumnBoardItem({
    required String boardKey,
    required String pid,
    required String reason,
    String note = '',
    String? cid,
  }) async {
    final data = await postJson('/api/autumn/$boardKey/posts/$pid/report', {
      'reason': reason,
      'note': note,
      if (cid != null && cid.isNotEmpty) 'cid': cid,
    });
    return data['hidden'] == true;
  }

  /// 获取秋叶栏目举报队列。
  Future<AutumnReportsPage> getAutumnBoardReports(String boardKey) async {
    final data = await getJson('/api/autumn/$boardKey/reports');
    return AutumnReportsPage.fromJson(data);
  }

  /// 处理秋叶栏目举报。
  Future<void> resolveAutumnBoardReport({
    required String boardKey,
    required String reportId,
    required String action,
  }) async {
    await postJson('/api/autumn/$boardKey/reports/$reportId', {'action': action});
  }

  /// 查看举报中的匿名作者。
  Future<({String name, String username})> revealAutumnBoardReportAuthor({
    required String boardKey,
    required String reportId,
  }) async {
    final data = await postJson(
      '/api/autumn/$boardKey/reports/$reportId/reveal',
    );
    return (
      name: (data['name'] ?? '').toString(),
      username: (data['username'] ?? '').toString(),
    );
  }

  /// 获取标签图片分页（`GET /api/autumn/tagged`）。
  Future<AutumnTaggedPage> getAutumnTagged({
    String tag = '',
    String subtag = '',
    int? before,
  }) async {
    final data = await getJson(
      '/api/autumn/tagged',
      queryParameters: {
        if (tag.isNotEmpty) 'tag': tag,
        if (subtag.isNotEmpty) 'subtag': subtag,
        'before': ?before,
      },
    );
    return AutumnTaggedPage.fromJson(data);
  }
}
