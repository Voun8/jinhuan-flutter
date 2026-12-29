import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../data/models/road_model.dart';

/// 社区共建页面状态。
@immutable
class RoadState {
  const RoadState({
    this.items = const [],
    this.kind = '',
    this.status = '',
    this.sort = 'hot',
    this.isLoadingRoad = false,
    this.roadError,
    this.isNewbieLocked = false,
    this.skinUpdates,
    this.isLoadingSkinUpdates = false,
    this.skinUpdatesError,
    this.promos,
    this.isLoadingPromos = false,
    this.promosError,
  });

  final List<RoadItem> items;
  final String kind;
  final String status;
  final String sort;
  final bool isLoadingRoad;
  final String? roadError;
  final bool isNewbieLocked;

  final CommunitySkinUpdatesFeed? skinUpdates;
  final bool isLoadingSkinUpdates;
  final String? skinUpdatesError;

  final CommunityPromosFeed? promos;
  final bool isLoadingPromos;
  final String? promosError;

  RoadState copyWith({
    List<RoadItem>? items,
    String? kind,
    String? status,
    String? sort,
    bool? isLoadingRoad,
    String? roadError,
    bool clearRoadError = false,
    bool? isNewbieLocked,
    CommunitySkinUpdatesFeed? skinUpdates,
    bool? isLoadingSkinUpdates,
    String? skinUpdatesError,
    bool clearSkinUpdatesError = false,
    CommunityPromosFeed? promos,
    bool? isLoadingPromos,
    String? promosError,
    bool clearPromosError = false,
  }) {
    return RoadState(
      items: items ?? this.items,
      kind: kind ?? this.kind,
      status: status ?? this.status,
      sort: sort ?? this.sort,
      isLoadingRoad: isLoadingRoad ?? this.isLoadingRoad,
      roadError: clearRoadError ? null : (roadError ?? this.roadError),
      isNewbieLocked: isNewbieLocked ?? this.isNewbieLocked,
      skinUpdates: skinUpdates ?? this.skinUpdates,
      isLoadingSkinUpdates: isLoadingSkinUpdates ?? this.isLoadingSkinUpdates,
      skinUpdatesError: clearSkinUpdatesError
          ? null
          : (skinUpdatesError ?? this.skinUpdatesError),
      promos: promos ?? this.promos,
      isLoadingPromos: isLoadingPromos ?? this.isLoadingPromos,
      promosError: clearPromosError ? null : (promosError ?? this.promosError),
    );
  }
}

/// 社区共建状态管理器。
class RoadNotifier extends Notifier<RoadState> {
  @override
  RoadState build() => const RoadState();

  JinhuanApiClient get _api => ref.read(jinhuanApiClientProvider);

  /// 并发初始化建议列表、装扮更新流与社区推荐。
  Future<void> loadAll() async {
    await Future.wait([loadRoad(), loadSkinUpdates(), loadPromos()]);
  }

  /// 按当前筛选条件拉取 `/api/road`。
  Future<void> loadRoad({String? kind, String? status, String? sort}) async {
    final nextKind = kind ?? state.kind;
    final nextStatus = status ?? state.status;
    final nextSort = sort ?? state.sort;
    state = state.copyWith(
      kind: nextKind,
      status: nextStatus,
      sort: nextSort,
      isLoadingRoad: true,
      isNewbieLocked: false,
      clearRoadError: true,
    );
    try {
      final items = await _api.getRoadItems(
        kind: nextKind,
        status: nextStatus,
        sort: nextSort,
      );
      state = state.copyWith(
        items: items,
        isLoadingRoad: false,
        isNewbieLocked: false,
        clearRoadError: true,
      );
    } on JinhuanApiException catch (e) {
      state = state.copyWith(
        isLoadingRoad: false,
        isNewbieLocked:
            e.code == 'newbie_locked' ||
            (e.statusCode == 403 && e.message.contains('30 天')),
        roadError: e.message,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingRoad: false,
        roadError: '加载社区建议失败：$e',
      );
    }
  }

  /// 投票或取消投票（`POST /api/road/:id/vote`）。
  Future<void> vote(RoadItem item, int targetValue) async {
    final nextV = item.myVote == targetValue ? 0 : targetValue;
    final res = await _api.voteRoadItem(item.id, nextV);
    state = state.copyWith(
      items: state.items
          .map(
            (e) => e.id == item.id
                ? e.copyWith(score: res.score, myVote: res.my)
                : e,
          )
          .toList(),
    );
  }

  /// 提交新建议并刷新列表。
  Future<void> createItem({
    required String kind,
    required String title,
    required String body,
  }) async {
    await _api.createRoadItem(kind: kind, title: title, body: body);
    await loadRoad(sort: 'new');
  }

  /// 删除共建条目并从本地列表移除。
  Future<void> deleteItem(int id) async {
    await _api.deleteRoadItem(id);
    state = state.copyWith(
      items: state.items.where((e) => e.id != id).toList(),
    );
  }

  /// 同步某条建议的新增评论数。
  void incrementCommentCount(int id) {
    state = state.copyWith(
      items: state.items
          .map((e) => e.id == id ? e.copyWith(comments: e.comments + 1) : e)
          .toList(),
    );
  }

  /// 拉取社区装扮更新流（`GET /api/community-skins/updates`）。
  Future<void> loadSkinUpdates() async {
    state = state.copyWith(
      isLoadingSkinUpdates: true,
      clearSkinUpdatesError: true,
    );
    try {
      final feed = await _api.getCommunitySkinUpdates();
      state = state.copyWith(
        skinUpdates: feed,
        isLoadingSkinUpdates: false,
        clearSkinUpdatesError: true,
      );
    } on JinhuanApiException catch (e) {
      state = state.copyWith(
        isLoadingSkinUpdates: false,
        skinUpdatesError: e.message,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingSkinUpdates: false,
        skinUpdatesError: '加载装扮动态失败：$e',
      );
    }
  }

  /// 拉取社区宣传/推荐（`GET /api/community-promos/feed`）。
  Future<void> loadPromos() async {
    state = state.copyWith(isLoadingPromos: true, clearPromosError: true);
    try {
      final feed = await _api.getCommunityPromosFeed();
      state = state.copyWith(
        promos: feed,
        isLoadingPromos: false,
        clearPromosError: true,
      );
    } on JinhuanApiException catch (e) {
      state = state.copyWith(
        isLoadingPromos: false,
        promosError: e.message,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingPromos: false,
        promosError: '加载社区推荐失败：$e',
      );
    }
  }
}

final roadProvider = NotifierProvider<RoadNotifier, RoadState>(
  RoadNotifier.new,
);
