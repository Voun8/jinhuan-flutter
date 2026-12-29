import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../data/models/autumn_model.dart';

/// 死如秋叶板块状态。
@immutable
class AutumnState {
  const AutumnState({
    this.home,
    this.subtags = const [],
    this.isLoadingHome = false,
    this.accessDenied = false,
    this.accessDeniedReason,
    this.homeError,
    // 好久不见
    this.missWall,
    this.isLoadingMiss = false,
    this.missError,
    // 跃进
    this.leapConfig,
    this.leapPosts = const [],
    this.leapNext,
    this.leapCategory = '',
    this.leapSubtag = '',
    this.leapMineOnly = false,
    this.isLoadingLeap = false,
    this.leapError,
    // 标签图片
    this.taggedItems = const [],
    this.taggedNext,
    this.taggedFilter = '',
    this.taggedSubtag = '',
    this.isLoadingTagged = false,
    this.taggedError,
  });

  final AutumnHomeData? home;
  final List<AutumnSubtag> subtags;
  final bool isLoadingHome;
  final bool accessDenied;
  final String? accessDeniedReason;
  final String? homeError;

  final AutumnMissWallData? missWall;
  final bool isLoadingMiss;
  final String? missError;

  final AutumnLeapConfig? leapConfig;
  final List<AutumnLeapPost> leapPosts;
  final String? leapNext;
  final String leapCategory;
  final String leapSubtag;
  final bool leapMineOnly;
  final bool isLoadingLeap;
  final String? leapError;

  final List<AutumnTaggedItem> taggedItems;
  final int? taggedNext;
  final String taggedFilter;
  final String taggedSubtag;
  final bool isLoadingTagged;
  final String? taggedError;

  AutumnState copyWith({
    AutumnHomeData? home,
    List<AutumnSubtag>? subtags,
    bool? isLoadingHome,
    bool? accessDenied,
    String? accessDeniedReason,
    bool clearAccessDeniedReason = false,
    String? homeError,
    bool clearHomeError = false,
    AutumnMissWallData? missWall,
    bool? isLoadingMiss,
    String? missError,
    bool clearMissError = false,
    AutumnLeapConfig? leapConfig,
    List<AutumnLeapPost>? leapPosts,
    String? leapNext,
    bool clearLeapNext = false,
    String? leapCategory,
    String? leapSubtag,
    bool? leapMineOnly,
    bool? isLoadingLeap,
    String? leapError,
    bool clearLeapError = false,
    List<AutumnTaggedItem>? taggedItems,
    int? taggedNext,
    bool clearTaggedNext = false,
    String? taggedFilter,
    String? taggedSubtag,
    bool? isLoadingTagged,
    String? taggedError,
    bool clearTaggedError = false,
  }) {
    return AutumnState(
      home: home ?? this.home,
      subtags: subtags ?? this.subtags,
      isLoadingHome: isLoadingHome ?? this.isLoadingHome,
      accessDenied: accessDenied ?? this.accessDenied,
      accessDeniedReason: clearAccessDeniedReason
          ? null
          : (accessDeniedReason ?? this.accessDeniedReason),
      homeError: clearHomeError ? null : (homeError ?? this.homeError),
      missWall: missWall ?? this.missWall,
      isLoadingMiss: isLoadingMiss ?? this.isLoadingMiss,
      missError: clearMissError ? null : (missError ?? this.missError),
      leapConfig: leapConfig ?? this.leapConfig,
      leapPosts: leapPosts ?? this.leapPosts,
      leapNext: clearLeapNext ? null : (leapNext ?? this.leapNext),
      leapCategory: leapCategory ?? this.leapCategory,
      leapSubtag: leapSubtag ?? this.leapSubtag,
      leapMineOnly: leapMineOnly ?? this.leapMineOnly,
      isLoadingLeap: isLoadingLeap ?? this.isLoadingLeap,
      leapError: clearLeapError ? null : (leapError ?? this.leapError),
      taggedItems: taggedItems ?? this.taggedItems,
      taggedNext: clearTaggedNext ? null : (taggedNext ?? this.taggedNext),
      taggedFilter: taggedFilter ?? this.taggedFilter,
      taggedSubtag: taggedSubtag ?? this.taggedSubtag,
      isLoadingTagged: isLoadingTagged ?? this.isLoadingTagged,
      taggedError: clearTaggedError ? null : (taggedError ?? this.taggedError),
    );
  }
}

/// 死如秋叶状态管理器。
class AutumnNotifier extends Notifier<AutumnState> {
  @override
  AutumnState build() => const AutumnState();

  JinhuanApiClient get _api => ref.read(jinhuanApiClientProvider);

  /// 拉取首页权限及基础标签，有权限时自动并发拉取「好久不见」墙。
  Future<void> loadHome() async {
    state = state.copyWith(
      isLoadingHome: true,
      accessDenied: false,
      clearAccessDeniedReason: true,
      clearHomeError: true,
    );
    try {
      final home = await _api.getAutumnHome();
      List<AutumnSubtag> tags = const [];
      try {
        tags = await _api.getAutumnTags();
      } on JinhuanApiException {
        // 细分标签拉取失败不阻断主页渲染。
      }
      state = state.copyWith(
        home: home,
        subtags: tags,
        isLoadingHome: false,
        accessDenied: false,
      );
      await loadMissWall();
    } on JinhuanApiException catch (e) {
      final denied =
          e.statusCode == 403 ||
          e.code == 'autumn_members_only' ||
          e.code == 'newbie_locked';
      state = state.copyWith(
        isLoadingHome: false,
        accessDenied: denied,
        accessDeniedReason: denied ? e.message : null,
        homeError: denied ? null : e.message,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingHome: false,
        homeError: '打开死如秋叶失败：$e',
      );
    }
  }

  // ==================== 好久不见 ====================

  Future<void> loadMissWall() async {
    state = state.copyWith(isLoadingMiss: true, clearMissError: true);
    try {
      final wall = await _api.getAutumnMissWall();
      state = state.copyWith(missWall: wall, isLoadingMiss: false);
    } on JinhuanApiException catch (e) {
      if (e.statusCode == 403 || e.code == 'autumn_members_only') {
        state = state.copyWith(
          isLoadingMiss: false,
          accessDenied: true,
          accessDeniedReason: e.message,
        );
        return;
      }
      state = state.copyWith(isLoadingMiss: false, missError: e.message);
    } catch (e) {
      state = state.copyWith(
        isLoadingMiss: false,
        missError: '加载好久不见失败：$e',
      );
    }
  }

  Future<void> sayHello(AutumnMissPerson person) async {
    final res = await _api.sayHelloAutumnMiss(person.id);
    final wall = state.missWall;
    if (wall == null) return;
    final updatedPeople = wall.people
        .map(
          (p) => p.id == person.id
              ? p.copyWith(misses: res.misses, missed: res.missed)
              : p,
        )
        .toList();
    state = state.copyWith(
      missWall: AutumnMissWallData(
        idleDays: wall.idleDays,
        gifts: wall.gifts,
        people: updatedPeople,
      ),
    );
  }

  void recordGiftSent(int userId, String giftKey) {
    final wall = state.missWall;
    if (wall == null) return;
    final updatedPeople = wall.people.map((p) {
      if (p.id != userId) return p;
      final nextGifts = Map<String, int>.from(p.gifts);
      nextGifts[giftKey] = (nextGifts[giftKey] ?? 0) + 1;
      return p.copyWith(gifts: nextGifts);
    }).toList();
    state = state.copyWith(
      missWall: AutumnMissWallData(
        idleDays: wall.idleDays,
        gifts: wall.gifts,
        people: updatedPeople,
      ),
    );
  }

  Future<void> setOptOut(bool on) async {
    final next = await _api.setAutumnMissOptOut(on);
    final home = state.home;
    if (home != null) {
      state = state.copyWith(home: home.copyWith(optOut: next));
    }
  }

  void clearFreshGifts() {
    final home = state.home;
    if (home != null && home.freshGifts > 0) {
      state = state.copyWith(home: home.copyWith(freshGifts: 0));
    }
  }

  // ==================== 跃进 ====================

  Future<void> ensureLeapLoaded() async {
    if (state.leapConfig == null && !state.isLoadingLeap) {
      await loadLeap(refresh: true);
    }
  }

  Future<void> loadLeap({
    String? category,
    String? subtag,
    bool? mineOnly,
    bool refresh = false,
  }) async {
    final nextCat = category ?? state.leapCategory;
    final nextSubtag = subtag ?? state.leapSubtag;
    final nextMine = mineOnly ?? state.leapMineOnly;
    final cursor = refresh ? null : state.leapNext;
    if (!refresh && cursor == null && state.leapPosts.isNotEmpty) return;

    state = state.copyWith(
      leapCategory: nextCat,
      leapSubtag: nextSubtag,
      leapMineOnly: nextMine,
      isLoadingLeap: true,
      clearLeapError: true,
    );
    try {
      final config = state.leapConfig ?? await _api.getAutumnLeapConfig();
      final page = await _api.getAutumnLeapPosts(
        category: nextCat,
        subtag: nextSubtag,
        mine: nextMine,
        before: cursor,
      );
      final merged = refresh ? page.items : [...state.leapPosts, ...page.items];
      state = state.copyWith(
        leapConfig: config,
        leapPosts: merged,
        leapNext: page.next,
        clearLeapNext: page.next == null,
        isLoadingLeap: false,
      );
    } on JinhuanApiException catch (e) {
      state = state.copyWith(isLoadingLeap: false, leapError: e.message);
    } catch (e) {
      state = state.copyWith(
        isLoadingLeap: false,
        leapError: '加载跃进列表失败：$e',
      );
    }
  }

  void updateLeapPostInList(AutumnLeapPost updated) {
    state = state.copyWith(
      leapPosts: state.leapPosts
          .map((e) => e.pid == updated.pid ? updated : e)
          .toList(),
    );
  }

  void removeLeapPostFromList(String pid) {
    state = state.copyWith(
      leapPosts: state.leapPosts.where((e) => e.pid != pid).toList(),
    );
  }

  // ==================== 标签图片 ====================

  Future<void> ensureTaggedLoaded() async {
    if (state.taggedItems.isEmpty && !state.isLoadingTagged) {
      await loadTagged(refresh: true);
    }
  }

  Future<void> loadTagged({
    String? tag,
    String? subtag,
    bool refresh = false,
  }) async {
    final nextTag = tag ?? state.taggedFilter;
    final nextSubtag = subtag ?? state.taggedSubtag;
    final before = refresh ? null : state.taggedNext;
    if (!refresh && before == null && state.taggedItems.isNotEmpty) return;

    state = state.copyWith(
      taggedFilter: nextTag,
      taggedSubtag: nextSubtag,
      isLoadingTagged: true,
      clearTaggedError: true,
    );
    try {
      final page = await _api.getAutumnTagged(
        tag: nextTag,
        subtag: nextSubtag,
        before: before,
      );
      final merged = refresh
          ? page.items
          : [...state.taggedItems, ...page.items];
      state = state.copyWith(
        taggedItems: merged,
        taggedNext: page.next,
        clearTaggedNext: page.next == null,
        isLoadingTagged: false,
      );
    } on JinhuanApiException catch (e) {
      state = state.copyWith(isLoadingTagged: false, taggedError: e.message);
    } catch (e) {
      state = state.copyWith(
        isLoadingTagged: false,
        taggedError: '加载标签图片失败：$e',
      );
    }
  }
}

final autumnProvider = NotifierProvider<AutumnNotifier, AutumnState>(
  AutumnNotifier.new,
);
