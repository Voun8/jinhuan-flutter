import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../data/models/bottles_model.dart';

/// 漂流瓶模块页面状态。
@immutable
class BottlesState {
  const BottlesState({
    this.home,
    this.selectedMood = '',
    this.mineTab = 'thrown',
    this.drawnToday = const [],
    this.mineItems = const {},
    this.mineCursors = const {},
    this.isLoadingHome = false,
    this.isDrawing = false,
    this.isLoadingMine = false,
    this.isNewbieLocked = false,
    this.errorMessage,
  });

  final BottleHomeState? home;
  final String selectedMood;
  final String mineTab;
  final List<BottleItem> drawnToday;
  final Map<String, List<BottleItem>> mineItems;
  final Map<String, String?> mineCursors;
  final bool isLoadingHome;
  final bool isDrawing;
  final bool isLoadingMine;
  final bool isNewbieLocked;
  final String? errorMessage;

  List<BottleItem> get currentMineItems => mineItems[mineTab] ?? const [];
  String? get currentMineCursor => mineCursors[mineTab];

  BottlesState copyWith({
    BottleHomeState? home,
    String? selectedMood,
    String? mineTab,
    List<BottleItem>? drawnToday,
    Map<String, List<BottleItem>>? mineItems,
    Map<String, String?>? mineCursors,
    bool? isLoadingHome,
    bool? isDrawing,
    bool? isLoadingMine,
    bool? isNewbieLocked,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BottlesState(
      home: home ?? this.home,
      selectedMood: selectedMood ?? this.selectedMood,
      mineTab: mineTab ?? this.mineTab,
      drawnToday: drawnToday ?? this.drawnToday,
      mineItems: mineItems ?? this.mineItems,
      mineCursors: mineCursors ?? this.mineCursors,
      isLoadingHome: isLoadingHome ?? this.isLoadingHome,
      isDrawing: isDrawing ?? this.isDrawing,
      isLoadingMine: isLoadingMine ?? this.isLoadingMine,
      isNewbieLocked: isNewbieLocked ?? this.isNewbieLocked,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// 漂流瓶状态管理器。
class BottlesNotifier extends Notifier<BottlesState> {
  @override
  BottlesState build() => const BottlesState();

  JinhuanApiClient get _api => ref.read(jinhuanApiClientProvider);

  /// 拉取首页配额与今日已捞列表。
  Future<void> loadHome() async {
    state = state.copyWith(
      isLoadingHome: true,
      isNewbieLocked: false,
      clearError: true,
    );
    try {
      final results = await Future.wait([
        _api.getBottlesHome(),
        _api.getMyBottles(tab: 'drawn'),
      ]);
      final home = results[0] as BottleHomeState;
      final drawn = results[1] as BottleListPage;
      final mood = home.moods.contains(state.selectedMood)
          ? state.selectedMood
          : '';
      state = state.copyWith(
        home: home,
        selectedMood: mood,
        drawnToday: drawn.items,
        mineItems: {...state.mineItems, 'drawn': drawn.items},
        mineCursors: {...state.mineCursors, 'drawn': drawn.next},
        isLoadingHome: false,
        isNewbieLocked: false,
        clearError: true,
      );
    } on JinhuanApiException catch (e) {
      state = state.copyWith(
        isLoadingHome: false,
        isNewbieLocked: _isNewbieError(e),
        errorMessage: e.message,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingHome: false,
        errorMessage: '加载漂流瓶失败：$e',
      );
    }
  }

  /// 切换捞瓶子心情筛选。
  void selectMood(String mood) {
    state = state.copyWith(selectedMood: mood);
  }

  /// 捞一个漂流瓶；若免费次数已用尽且价格变化，抛出异常交给页面确认付费。
  Future<BottleItem?> drawOne({int? confirmedPrice}) async {
    if (state.isDrawing) return null;
    state = state.copyWith(isDrawing: true, clearError: true);
    try {
      final result = await _api.drawBottle(
        op: JinhuanApiClient.newRequestId(),
        mood: state.selectedMood,
        price: confirmedPrice ?? state.home?.drawPrice,
      );
      final updatedHome = state.home?.mergeQuotaFromJson(result.rawQuota);
      final bottle = result.bottle;
      final nextDrawn = bottle == null
          ? state.drawnToday
          : [
              bottle,
              ...state.drawnToday.where((item) => item.id != bottle.id),
            ];
      state = state.copyWith(
        home: updatedHome,
        drawnToday: nextDrawn,
        mineItems: {...state.mineItems, 'drawn': nextDrawn},
        isDrawing: false,
      );
      return bottle;
    } on JinhuanApiException catch (e) {
      state = state.copyWith(
        isDrawing: false,
        isNewbieLocked: _isNewbieError(e),
      );
      if (e.code == 'price' || e.statusCode == 409) {
        // 价格或配额已变动，刷新最新配额再把原异常抛给调用方提示确认。
        await _refreshQuotaQuietly();
      }
      rethrow;
    } on Object {
      state = state.copyWith(isDrawing: false);
      rethrow;
    }
  }

  /// 切换「我的瓶子」子标签并按需加载。
  Future<void> selectMineTab(String tab, {bool refresh = false}) async {
    state = state.copyWith(mineTab: tab);
    if (refresh || !state.mineItems.containsKey(tab)) {
      await loadMineTab(tab, refresh: true);
    }
  }

  /// 加载或翻页指定「我的瓶子」标签。
  Future<void> loadMineTab(String tab, {bool refresh = false}) async {
    if (state.isLoadingMine) return;
    final cursor = refresh ? null : state.mineCursors[tab];
    if (!refresh && cursor == null && state.mineItems.containsKey(tab)) {
      return;
    }
    state = state.copyWith(isLoadingMine: true, clearError: true);
    try {
      final page = await _api.getMyBottles(tab: tab, cursor: cursor);
      final existing = refresh
          ? const <BottleItem>[]
          : (state.mineItems[tab] ?? const <BottleItem>[]);
      final merged = [...existing, ...page.items];
      state = state.copyWith(
        mineItems: {...state.mineItems, tab: merged},
        mineCursors: {...state.mineCursors, tab: page.next},
        drawnToday: tab == 'drawn' ? merged : state.drawnToday,
        isLoadingMine: false,
      );
    } on JinhuanApiException catch (e) {
      state = state.copyWith(
        isLoadingMine: false,
        isNewbieLocked: _isNewbieError(e),
        errorMessage: e.message,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingMine: false,
        errorMessage: '加载瓶子列表失败：$e',
      );
    }
  }

  /// 扔瓶子成功后同步最新配额与「我扔的」列表。
  void applyThrownBottle(BottleActionResult result) {
    final updatedHome = state.home?.mergeQuotaFromJson(result.rawQuota);
    final bottle = result.bottle;
    if (bottle == null) {
      state = state.copyWith(home: updatedHome);
      return;
    }
    final thrown = state.mineItems['thrown'] ?? const <BottleItem>[];
    state = state.copyWith(
      home: updatedHome,
      mineItems: {
        ...state.mineItems,
        'thrown': [bottle, ...thrown.where((e) => e.id != bottle.id)],
      },
    );
  }

  /// 同步单个瓶子的最新状态（点赞/踩/收藏/徽章变动后）。
  void updateBottleInLists(BottleItem updated) {
    final nextDrawn = state.drawnToday
        .map((item) => item.id == updated.id ? updated : item)
        .toList();
    final nextMine = <String, List<BottleItem>>{};
    for (final entry in state.mineItems.entries) {
      var list = entry.value
          .map((item) => item.id == updated.id ? updated : item)
          .toList();
      if (entry.key == 'kept' && !updated.kept) {
        list = list.where((item) => item.id != updated.id).toList();
      }
      if (entry.key == 'liked' && !updated.liked) {
        list = list.where((item) => item.id != updated.id).toList();
      }
      nextMine[entry.key] = list;
    }
    state = state.copyWith(drawnToday: nextDrawn, mineItems: nextMine);
  }

  /// 从各列表中移除已删除的瓶子。
  void removeBottleFromLists(int bottleId) {
    final nextDrawn = state.drawnToday
        .where((item) => item.id != bottleId)
        .toList();
    final nextMine = {
      for (final entry in state.mineItems.entries)
        entry.key: entry.value.where((item) => item.id != bottleId).toList(),
    };
    state = state.copyWith(drawnToday: nextDrawn, mineItems: nextMine);
  }

  Future<void> _refreshQuotaQuietly() async {
    try {
      final home = await _api.getBottlesHome();
      state = state.copyWith(home: home);
    } on JinhuanApiException {
      // 配额刷新失败不影响外层价格变动提示。
    }
  }

  bool _isNewbieError(JinhuanApiException e) {
    return e.code == 'newbie_locked' ||
        (e.statusCode == 403 && e.message.contains('30 天'));
  }
}

final bottlesProvider = NotifierProvider<BottlesNotifier, BottlesState>(
  BottlesNotifier.new,
);
