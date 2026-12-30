import '../../data/models/chat_model.dart';
import 'jinhuan_api_client.dart';
import 'package:dio/dio.dart';

/// 群聊红包袋与口令匹配接口扩展。
///
/// 复用 [JinhuanApiClient] 暴露的 `getJson`/`postJson` 统一处理 Cookie、`Origin` 与错误解包。
extension JinhuanChatRedPacketApi on JinhuanApiClient {
  /// 读取抖音、X、微博或 Instagram 的群聊分享预览。
  Future<Map<String, dynamic>> getChatSocialPreview(
    int messageId,
    int index, {
    CancelToken? cancelToken,
  }) {
    return getJson(
      '/api/chat/messages/$messageId/preview',
      queryParameters: {'index': index},
      cancelToken: cancelToken,
    );
  }

  /// 读取 B 站短链或视频链接的群聊预览。
  Future<Map<String, dynamic>> getChatBilibiliPreview(
    int messageId,
    int index, {
    CancelToken? cancelToken,
  }) {
    return getJson(
      '/api/chat/messages/$messageId/preview/bilibili',
      queryParameters: {'index': index},
      cancelToken: cancelToken,
    );
  }

  /// 将群聊中的社交分享转换为帖子。
  Future<int> convertChatSocialToPost(int messageId, {String? tags}) {
    return convertMessageToPost(messageId, tags: tags);
  }

  /// 查询本群当前是否存在可领取的红包（`GET /api/chat/groups/:id/redpacks/available`）。
  Future<bool> hasAvailableGroupRedPackets(int groupId) async {
    final data = await getJson('/api/chat/groups/$groupId/redpacks/available');
    return data['has_available'] == true;
  }

  /// 分页拉取群红包袋记录（`GET /api/chat/groups/:id/redpacks`）。
  ///
  /// [view] 取值对齐网页端：`pending`（待拆）、`check`（待确认）、`puzzle`（猜谜）、
  /// `mine`（我发的）、`history`（历史）。
  Future<RedPacketBagPage> getGroupRedPacketBag(
    int groupId, {
    String view = 'pending',
    int? before,
  }) async {
    final data = await getJson(
      '/api/chat/groups/$groupId/redpacks',
      queryParameters: {
        'view': view,
        if (before != null && before > 0) 'before': before,
      },
    );
    return RedPacketBagPage.fromJson(data);
  }

  /// 查询刚发送的普通群消息是否命中可领取的口令红包
  /// （`GET /api/chat/groups/:id/redpacks/matches?message_id=<id>`）。
  Future<List<ChatMessage>> getMatchedPhraseRedPackets(
    int groupId, {
    required int messageId,
  }) async {
    if (messageId <= 0) return const [];
    final data = await getJson(
      '/api/chat/groups/$groupId/redpacks/matches',
      queryParameters: {'message_id': messageId},
    );
    return ChatMessage.listFromJson(data['items']);
  }

  /// 整理旧分享红包到群红包袋（`POST /api/chat/groups/:id/redpacks/import`）。
  Future<({int recognized, int? next})> importGroupSharedRedPackets(
    int groupId, {
    String scope = 'all',
    int? before,
  }) async {
    final data = await postJson('/api/chat/groups/$groupId/redpacks/import', {
      'scope': scope,
      if (before != null && before > 0) 'before': before,
    });
    return (
      recognized: (data['recognized'] as num?)?.toInt() ?? 0,
      next: (data['next'] as num?)?.toInt(),
    );
  }

  /// 拉取单条红包详情，保留统一扩展调用入口。
  Future<Map<String, dynamic>> fetchRedPacketDetailJson(int messageId) {
    return getJson('/api/chat/messages/$messageId/redpack');
  }

  /// 打开站内原生解谜/口令红包，并可传入谜底答案。
  Future<Map<String, dynamic>> openNativeRedPacketJson(
    int messageId, {
    String? answer,
  }) {
    return postJson('/api/chat/messages/$messageId/redpack/open', {
      'answer': ?answer,
    });
  }

  /// 领取纯 D 币红包（`POST /api/chat/messages/:id/redpack/coin52-claim`）。
  Future<Map<String, dynamic>> claimCoin52RedPacketJson(int messageId) {
    return postJson('/api/chat/messages/$messageId/redpack/coin52-claim');
  }

  /// 领取站内奖池（含口令/字谜附加的 D 币或 LDC 奖励）。
  Future<Map<String, dynamic>> claimNativeRewardJson(int messageId) {
    return postJson('/api/chat/messages/$messageId/ldc/claim');
  }
}
