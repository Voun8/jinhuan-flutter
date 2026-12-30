import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../data/models/autumn_model.dart';

/// 单个动态图文栏目的不可变状态。
@immutable
class AutumnBoardState {
  const AutumnBoardState({
    this.config,
    this.posts = const [],
    this.next,
    this.category = '',
    this.subtag = '',
    this.mineOnly = false,
    this.isLoading = false,
    this.error,
  });

  final AutumnLeapConfig? config;
  final List<AutumnLeapPost> posts;
  final String? next;
  final String category;
  final String subtag;
  final bool mineOnly;
  final bool isLoading;
  final String? error;

  AutumnBoardState copyWith({
    AutumnLeapConfig? config,
    List<AutumnLeapPost>? posts,
    String? next,
    bool clearNext = false,
    String? category,
    String? subtag,
    bool? mineOnly,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return AutumnBoardState(
      config: config ?? this.config,
      posts: posts ?? this.posts,
      next: clearNext ? null : (next ?? this.next),
      category: category ?? this.category,
      subtag: subtag ?? this.subtag,
      mineOnly: mineOnly ?? this.mineOnly,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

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
    this.missWall,
    this.isLoadingMiss = false,
    this.missError,
    this.boards = const {},
    this.taggedItems = const [],
    this.taggedNext,
    this.taggedFilter = '',
    this.taggedSubtag = '',
    this.isLoadingTagged = false,
    this.taggedError,
    this.strictConfirmedUserIds = const {},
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
  final Map<String, AutumnBoardState> boards;
  final List<AutumnTaggedItem> taggedItems;
  final int? taggedNext;
  final String taggedFilter;
  final String taggedSubtag;
  final bool isLoadingTagged;
  final String? taggedError;
  final Set<int> strictConfirmedUserIds;

  AutumnBoardState boardState(String boardKey) =>
      boards[boardKey] ?? const AutumnBoardState();

  AutumnLeapConfig? get leapConfig => boardState('leap').config;
  List<AutumnLeapPost> get leapPosts => boardState('leap').posts;
  String? get leapNext => boardState('leap').next;
  String get leapCategory => boardState('leap').category;
  String get leapSubtag => boardState('leap').subtag;
  bool get leapMineOnly => boardState('leap').mineOnly;
  bool get isLoadingLeap => boardState('leap').isLoading;
  String? get leapError => boardState('leap').error;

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
    Map<String, AutumnBoardState>? boards,
    List<AutumnTaggedItem>? taggedItems,
    int? taggedNext,
    bool clearTaggedNext = false,
    String? taggedFilter,
    String? taggedSubtag,
    bool? isLoadingTagged,
    String? taggedError,
    bool clearTaggedError = false,
    Set<int>? strictConfirmedUserIds,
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
      boards: boards ?? this.boards,
      taggedItems: taggedItems ?? this.taggedItems,
      taggedNext: clearTaggedNext ? null : (taggedNext ?? this.taggedNext),
      taggedFilter: taggedFilter ?? this.taggedFilter,
      taggedSubtag: taggedSubtag ?? this.taggedSubtag,
      isLoadingTagged: isLoadingTagged ?? this.isLoadingTagged,
      taggedError: clearTaggedError ? null : (taggedError ?? this.taggedError),
      strictConfirmedUserIds:
          strictConfirmedUserIds ?? this.strictConfirmedUserIds,
    );
  }
}

/// 死如秋叶状态管理器。
class AutumnNotifier extends Notifier<AutumnState> {
  final Map<String, int> _boardSerials = {};
  int _taggedSerial = 0;

  @override
  AutumnState build() => const AutumnState();

  JinhuanApiClient get _api => ref.read(jinhuanApiClientProvider);

  Map<String, AutumnBoardState> _withBoard(
    String key,
    AutumnBoardState board,
  ) => Map<String, AutumnBoardState>.unmodifiable({...state.boards, key: board});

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
      final denied = e.statusCode == 403 ||
          e.code == 'autumn_members_only' ||
          e.code == 'newbie_locked';
      state = state.copyWith(
        isLoadingHome: false,
        accessDenied: denied,
        accessDeniedReason: denied ? e.message : null,
        homeError: denied ? null : e.message,
      );
    } catch (e) {
      state = state.copyWith(isLoadingHome: false, homeError: '打开死如秋叶失败：$e');
    }
  }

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
      state = state.copyWith(isLoadingMiss: false, missError: '加载好久不见失败：$e');
    }
  }

  Future<void> sayHello(AutumnMissPerson person) async {
    final res = await _api.sayHelloAutumnMiss(person.id);
    final wall = state.missWall;
    if (wall == null) return;
    state = state.copyWith(
      missWall: AutumnMissWallData(
        idleDays: wall.idleDays,
        gifts: wall.gifts,
        people: wall.people
            .map((p) => p.id == person.id
                ? p.copyWith(misses: res.misses, missed: res.missed)
                : p)
            .toList(),
      ),
    );
  }

  void recordGiftSent(int userId, String giftKey) {
    final wall = state.missWall;
    if (wall == null) return;
    state = state.copyWith(
      missWall: AutumnMissWallData(
        idleDays: wall.idleDays,
        gifts: wall.gifts,
        people: wall.people.map((p) {
          if (p.id != userId) return p;
          final gifts = Map<String, int>.from(p.gifts);
          gifts[giftKey] = (gifts[giftKey] ?? 0) + 1;
          return p.copyWith(gifts: gifts);
        }).toList(),
      ),
    );
  }

  Future<void> setOptOut(bool on) async {
    final next = await _api.setAutumnMissOptOut(on);
    final home = state.home;
    if (home != null) state = state.copyWith(home: home.copyWith(optOut: next));
  }

  void clearFreshGifts() {
    final home = state.home;
    if (home != null && home.freshGifts > 0) {
      state = state.copyWith(home: home.copyWith(freshGifts: 0));
    }
  }

  Future<void> ensureBoardLoaded(String boardKey) async {
    final board = state.boardState(boardKey);
    if (board.config == null && !board.isLoading) {
      await loadBoard(boardKey, refresh: true);
    }
  }

  Future<void> loadBoard(
    String boardKey, {
    String? category,
    String? subtag,
    bool? mineOnly,
    bool refresh = false,
  }) async {
    final current = state.boardState(boardKey);
    if (!refresh && current.isLoading) return;
    final nextCategory = category ?? current.category;
    final nextSubtag = subtag ?? current.subtag;
    final nextMineOnly = mineOnly ?? current.mineOnly;
    final cursor = refresh ? null : current.next;
    if (!refresh && cursor == null && current.posts.isNotEmpty) return;
    final serial = (_boardSerials[boardKey] ?? 0) + 1;
    _boardSerials[boardKey] = serial;
    final loadingBoard = current.copyWith(
      posts: refresh ? const [] : current.posts,
      clearNext: refresh,
      category: nextCategory,
      subtag: nextSubtag,
      mineOnly: nextMineOnly,
      isLoading: true,
      clearError: true,
    );
    state = state.copyWith(boards: _withBoard(boardKey, loadingBoard));
    try {
      final config = current.config ?? await _api.getAutumnLeapConfig(boardKey: boardKey);
      final page = await _api.getAutumnLeapPosts(
        boardKey: boardKey,
        category: nextCategory,
        subtag: nextSubtag,
        mine: nextMineOnly,
        before: cursor,
      );
      if (_boardSerials[boardKey] != serial) return;
      final latest = state.boardState(boardKey);
      final result = latest.copyWith(
        config: config,
        posts: refresh ? page.items : [...latest.posts, ...page.items],
        next: page.next,
        clearNext: page.next == null,
        isLoading: false,
      );
      state = state.copyWith(boards: _withBoard(boardKey, result));
    } on JinhuanApiException catch (e) {
      if (_boardSerials[boardKey] != serial) return;
      state = state.copyWith(boards: _withBoard(
        boardKey,
        state.boardState(boardKey).copyWith(isLoading: false, error: e.message),
      ));
    } catch (e) {
      if (_boardSerials[boardKey] != serial) return;
      state = state.copyWith(boards: _withBoard(
        boardKey,
        state.boardState(boardKey).copyWith(
          isLoading: false,
          error: '加载栏目失败：$e',
        ),
      ));
    }
  }

  Future<void> ensureLeapLoaded() => ensureBoardLoaded('leap');

  Future<void> loadLeap({
    String? category,
    String? subtag,
    bool? mineOnly,
    bool refresh = false,
  }) => loadBoard(
    'leap',
    category: category,
    subtag: subtag,
    mineOnly: mineOnly,
    refresh: refresh,
  );

  void updateBoardPostInList(String boardKey, AutumnLeapPost updated) {
    final board = state.boardState(boardKey);
    state = state.copyWith(boards: _withBoard(
      boardKey,
      board.copyWith(
        posts: board.posts.map((e) => e.pid == updated.pid ? updated : e).toList(),
      ),
    ));
  }

  void removeBoardPostFromList(String boardKey, String pid) {
    final board = state.boardState(boardKey);
    state = state.copyWith(boards: _withBoard(
      boardKey,
      board.copyWith(posts: board.posts.where((e) => e.pid != pid).toList()),
    ));
  }

  void updateLeapPostInList(AutumnLeapPost updated) =>
      updateBoardPostInList('leap', updated);

  void removeLeapPostFromList(String pid) => removeBoardPostFromList('leap', pid);

  void confirmStrictGate(int userId) {
    if (userId <= 0) return;
    state = state.copyWith(strictConfirmedUserIds: {
      ...state.strictConfirmedUserIds,
      userId,
    });
  }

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
    if (!refresh && state.isLoadingTagged) return;
    final nextTag = tag ?? state.taggedFilter;
    final nextSubtag = subtag ?? state.taggedSubtag;
    final before = refresh ? null : state.taggedNext;
    if (!refresh && before == null && state.taggedItems.isNotEmpty) return;
    final serial = ++_taggedSerial;
    state = state.copyWith(
      taggedItems: refresh ? const [] : state.taggedItems,
      clearTaggedNext: refresh,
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
      if (serial != _taggedSerial) return;
      state = state.copyWith(
        taggedItems: refresh ? page.items : [...state.taggedItems, ...page.items],
        taggedNext: page.next,
        clearTaggedNext: page.next == null,
        isLoadingTagged: false,
      );
    } on JinhuanApiException catch (e) {
      if (serial != _taggedSerial) return;
      state = state.copyWith(isLoadingTagged: false, taggedError: e.message);
    } catch (e) {
      if (serial != _taggedSerial) return;
      state = state.copyWith(isLoadingTagged: false, taggedError: '加载标签图片失败：$e');
    }
  }
}

final autumnProvider = NotifierProvider<AutumnNotifier, AutumnState>(
  AutumnNotifier.new,
);
