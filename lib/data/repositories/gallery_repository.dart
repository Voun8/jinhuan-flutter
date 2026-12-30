import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../models/gallery_model.dart';
import 'session_repository.dart';

enum GallerySortMode { newest, hot, featured }

class GalleryState {
  const GalleryState({
    this.posts = const [],
    this.days = const [],
    this.folders = const [],
    this.selectedDay,
    this.selectedTag,
    this.selectedSeries,
    this.selectedFolderId,
    this.searchQuery = '',
    this.sortMode = GallerySortMode.newest,
    this.onlyUnseen = false,
    this.textFilter,
    this.isMasonry = true,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.revealedSpoilerIds = const {},
    this.errorMessage,
    this.remoteTags = const [],
    this.selectedAuthor,
    this.authorNames = const {},
  });

  final List<MemePost> posts;
  final List<DaySummary> days;
  final List<MemeFolder> folders;
  final String? selectedDay;
  final String? selectedTag;
  final String? selectedSeries;
  final int? selectedFolderId;
  final String searchQuery;
  final GallerySortMode sortMode;
  final bool onlyUnseen;
  final String? textFilter;
  final bool isMasonry;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final Set<int> revealedSpoilerIds;
  final String? errorMessage;
  final List<String> remoteTags;
  final String? selectedAuthor;
  final Map<String, String> authorNames;

  List<String> get selectedAuthors {
    final raw = selectedAuthor;
    if (raw == null || raw.trim().isEmpty) return const [];
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  List<String> get availableTags {
    if (remoteTags.isNotEmpty) return remoteTags;
    final counts = <String, int>{};
    for (final p in posts) {
      for (final tag in p.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.map((e) => e.key).take(12).toList();
  }

  List<MemePost> get filteredPosts => selectedFolderId == null
      ? posts
      : posts.where((p) => p.favFolderIds.contains(selectedFolderId)).toList();

  MemePost? postById(int id) {
    for (final p in posts) {
      if (p.id == id) return p;
    }
    return null;
  }

  GalleryState copyWith({
    List<MemePost>? posts,
    List<DaySummary>? days,
    List<MemeFolder>? folders,
    String? selectedDay,
    bool clearDay = false,
    String? selectedTag,
    bool clearTag = false,
    String? selectedSeries,
    bool clearSeries = false,
    int? selectedFolderId,
    bool clearFolder = false,
    String? searchQuery,
    GallerySortMode? sortMode,
    bool? onlyUnseen,
    String? textFilter,
    bool clearTextFilter = false,
    bool? isMasonry,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Set<int>? revealedSpoilerIds,
    String? errorMessage,
    bool clearError = false,
    List<String>? remoteTags,
    String? selectedAuthor,
    bool clearAuthor = false,
    Map<String, String>? authorNames,
  }) {
    return GalleryState(
      posts: posts ?? this.posts,
      days: days ?? this.days,
      folders: folders ?? this.folders,
      selectedDay: clearDay ? null : (selectedDay ?? this.selectedDay),
      selectedTag: clearTag ? null : (selectedTag ?? this.selectedTag),
      selectedSeries: clearSeries
          ? null
          : (selectedSeries ?? this.selectedSeries),
      selectedFolderId: clearFolder
          ? null
          : (selectedFolderId ?? this.selectedFolderId),
      searchQuery: searchQuery ?? this.searchQuery,
      sortMode: sortMode ?? this.sortMode,
      onlyUnseen: onlyUnseen ?? this.onlyUnseen,
      textFilter: clearTextFilter ? null : textFilter ?? this.textFilter,
      isMasonry: isMasonry ?? this.isMasonry,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      revealedSpoilerIds: revealedSpoilerIds ?? this.revealedSpoilerIds,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      remoteTags: remoteTags ?? this.remoteTags,
      selectedAuthor: clearAuthor
          ? null
          : (selectedAuthor ?? this.selectedAuthor),
      authorNames: authorNames ?? this.authorNames,
    );
  }
}

class GalleryNotifier extends Notifier<GalleryState> {
  static const int _pageSize = 30;
  static const _guestSeenKey = 'jh_gallery_guest_seen';
  static const _guestSeenLimit = 20000;
  int _requestId = 0;
  final _guestSeen = <int>{};
  Future<SharedPreferences?>? _guestSeenPreferences;
  final _seenWrites = <(int, int), Future<void>>{};
  int _nextOffset = 0;
  int? _unseenAnchor;
  Set<int> _guestSeenSnapshot = const {};

  Future<MemePostsPage> _loadPosts(
    JinhuanApiClient api,
    int offset, {
    int? before,
    Set<int> guestSeen = const {},
  }) async {
    final session = ref.read(sessionProvider);
    final filters = state;
    final nsfw = ref.read(appPreferencesProvider).galleryContentMode.nsfw;
    if (filters.onlyUnseen && session.isLoggedIn) {
      await Future.wait([
        for (final entry in _seenWrites.entries)
          if (entry.key.$1 == session.currentUser.id) entry.value,
      ]);
    }
    return api.getPosts(
      sort: filters.sortMode == GallerySortMode.hot ? 'hot' : 'new',
      limit: _pageSize,
      offset: offset,
      query: filters.searchQuery.trim(),
      tag: filters.selectedTag,
      day: filters.selectedDay,
      series: filters.selectedSeries,
      featured: filters.sortMode == GallerySortMode.featured,
      unseen: filters.onlyUnseen,
      before: before,
      text: filters.textFilter,
      nsfw: nsfw,
      author: filters.selectedAuthor,
      guestSeen: guestSeen,
    );
  }

  List<MemePost> _pagePosts(MemePostsPage page) {
    final session = ref.read(sessionProvider);
    final locallySeen = session.isLoggedIn
        ? {
            for (final (userId, postId) in _seenWrites.keys)
              if (userId == session.currentUser.id) postId,
            for (final post in state.posts)
              if (post.seen) post.id,
          }
        : _guestSeen;
    final posts = <MemePost>[];
    for (final post in page.items) {
      final seen =
          (session.isLoggedIn && post.seen) || locallySeen.contains(post.id);
      if (state.onlyUnseen && seen) continue;
      posts.add(seen == post.seen ? post : post.copyWith(seen: seen));
    }
    return posts;
  }

  Future<SharedPreferences?> _loadGuestSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_guestSeenKey) ?? const [];
      _guestSeen.addAll(saved.map(int.tryParse).whereType<int>());
      return prefs;
    } on Exception {
      return null;
    }
  }

  Future<void> _saveGuestSeen() async {
    final prefs = await (_guestSeenPreferences ??= _loadGuestSeen());
    try {
      await prefs?.setStringList(
        _guestSeenKey,
        _guestSeen.map((id) => id.toString()).toList(),
      );
    } on Exception {
      // The in-memory history remains available during this session.
    }
  }

  @override
  GalleryState build() {
    ref.watch(
      sessionProvider.select((s) => s.isLoggedIn ? s.currentUser.id : null),
    );
    ref.listen(
      appPreferencesProvider.select(
        (prefs) => (prefs.loaded, prefs.galleryContentMode),
      ),
      (previous, next) {
        if (previous?.$1 == false && next.$1 && previous?.$2 != next.$2) {
          refresh();
        }
      },
    );
    _requestId++;
    Future<void>.microtask(() async {
      if (ref.mounted) await refresh();
    });
    return const GalleryState(isLoading: true);
  }

  Future<void> refresh() async {
    final requestId = ++_requestId;
    state = state.copyWith(
      isLoading: true,
      isLoadingMore: false,
      clearError: true,
    );
    try {
      final loggedIn = ref.read(sessionProvider).isLoggedIn;
      if (!loggedIn) {
        await (_guestSeenPreferences ??= _loadGuestSeen());
        if (!ref.mounted || requestId != _requestId) return;
      }
      final guestSeen = !loggedIn && state.onlyUnseen
          ? Set<int>.of(_guestSeen)
          : const <int>{};
      final api = ref.read(jinhuanApiClientProvider);
      final results = await Future.wait<dynamic>([
        _loadPosts(api, 0, guestSeen: guestSeen),
        api
            .getGalleryTags(
              nsfw: ref.read(appPreferencesProvider).galleryContentMode.nsfw,
            )
            .catchError((_) => const <String>[]),
        api
            .getDays(
              nsfw: ref.read(appPreferencesProvider).galleryContentMode.nsfw,
            )
            .catchError((_) => const <DaySummary>[]),
        loggedIn
            ? api.getFolders().catchError((_) => const <MemeFolder>[])
            : Future.value(const <MemeFolder>[]),
      ]);
      if (!ref.mounted || requestId != _requestId) return;
      final page = results[0] as MemePostsPage;
      final items = _pagePosts(page);
      final remoteTags = results[1] as List<String>;
      final days = results[2] as List<DaySummary>;
      final folders = results[3] as List<MemeFolder>;
      _nextOffset = page.offset + page.items.length;
      _unseenAnchor = state.onlyUnseen ? page.anchor : null;
      _guestSeenSnapshot = guestSeen;
      state = state.copyWith(
        posts: items,
        days: days,
        folders: folders,
        remoteTags: remoteTags,
        isLoading: false,
        hasMore: page.more && page.items.isNotEmpty,
        clearError: true,
      );
      if (items.isEmpty && state.hasMore) unawaited(loadMore());
    } catch (e) {
      if (!ref.mounted || requestId != _requestId) return;
      state = state.copyWith(
        posts: const [],
        isLoading: false,
        hasMore: false,
        errorMessage: e is JinhuanApiException ? e.message : '加载图廊失败，请下拉重试',
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);
    final requestId = _requestId;
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final page = await _loadPosts(
        api,
        _nextOffset,
        before: _unseenAnchor,
        guestSeen: _guestSeenSnapshot,
      );
      if (!ref.mounted || requestId != _requestId) return;
      final existingIds = state.posts.map((p) => p.id).toSet();
      final fresh = _pagePosts(page)
          .where((post) => existingIds.add(post.id))
          .toList();
      final merged = [...state.posts, ...fresh];
      final nextOffset = page.offset + page.items.length;
      final advanced = nextOffset > _nextOffset;
      _nextOffset = nextOffset;
      state = state.copyWith(
        posts: merged,
        isLoadingMore: false,
        hasMore: page.more && advanced,
      );
      if (fresh.isEmpty && state.hasMore) unawaited(loadMore());
    } catch (_) {
      if (!ref.mounted || requestId != _requestId) return;
      state = state.copyWith(isLoadingMore: false);
    }
  }

  void selectDay(String? day) {
    state = day == null || day == state.selectedDay
        ? state.copyWith(clearDay: true)
        : state.copyWith(selectedDay: day);
    refresh();
  }

  void selectTag(String? tag) {
    state = tag == null || tag == state.selectedTag
        ? state.copyWith(clearTag: true)
        : state.copyWith(selectedTag: tag);
    refresh();
  }

  void selectSeries(String? series) {
    state = series == null || series == state.selectedSeries
        ? state.copyWith(clearSeries: true)
        : state.copyWith(selectedSeries: series);
    refresh();
  }

  void selectFolder(int? folderId) {
    state = folderId == null || folderId == state.selectedFolderId
        ? state.copyWith(clearFolder: true)
        : state.copyWith(selectedFolderId: folderId);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
    refresh();
  }

  void setSortMode(GallerySortMode mode) {
    if (state.sortMode == mode && state.selectedDay == null) return;
    state = state.copyWith(sortMode: mode, clearDay: true);
    refresh();
  }

  void toggleOnlyUnseen() {
    state = state.copyWith(onlyUnseen: !state.onlyUnseen);
    refresh();
  }

  Future<void> applyFilters({
    required Set<String> tags,
    required bool onlyUnseen,
    required String? text,
    GalleryContentMode? contentMode,
    String? author,
    Map<String, String> authorNames = const {},
  }) async {
    state = state.copyWith(
      selectedTag: tags.join(','),
      clearTag: tags.isEmpty,
      onlyUnseen: onlyUnseen,
      textFilter: text,
      clearTextFilter: text == null,
      selectedAuthor: author,
      clearAuthor: author == null,
      authorNames: authorNames,
    );
    final prefs = ref.read(appPreferencesProvider);
    final saveContentMode =
        contentMode != null && contentMode != prefs.galleryContentMode
        ? ref
              .read(appPreferencesProvider.notifier)
              .setGalleryContentMode(contentMode)
        : null;
    await refresh();
    await saveContentMode;
  }

  void toggleLayout() {
    state = state.copyWith(isMasonry: !state.isMasonry);
  }

  void clearFilters() {
    state = state.copyWith(
      clearDay: true,
      clearTag: true,
      clearSeries: true,
      clearFolder: true,
      searchQuery: '',
      onlyUnseen: false,
      clearTextFilter: true,
      sortMode: GallerySortMode.newest,
      clearAuthor: true,
      authorNames: const {},
    );
    refresh();
  }

  void setAuthors(List<String> usernames, {Map<String, String>? names}) {
    final cleaned = <String>[];
    final seen = <String>{};
    for (final raw in usernames) {
      final u = raw.trim();
      if (u.isEmpty || !seen.add(u)) continue;
      cleaned.add(u);
      if (cleaned.length >= 20) break;
    }
    final author = cleaned.isEmpty ? null : cleaned.join(',');
    state = state.copyWith(
      selectedAuthor: author,
      clearAuthor: author == null,
      authorNames: names == null
          ? state.authorNames
          : {...state.authorNames, ...names},
    );
    refresh();
  }

  void removeAuthor(String username) {
    final next = state.selectedAuthors
        .where((item) => item != username)
        .toList();
    if (next.length == state.selectedAuthors.length) return;
    setAuthors(next);
  }

  void revealSpoiler(int postId) {
    state = state.copyWith(
      revealedSpoilerIds: {...state.revealedSpoilerIds, postId},
    );
  }

  void markSeen(int postId) {
    final session = ref.read(sessionProvider);
    final key = (session.currentUser.id, postId);
    if (postId <= 0 ||
        state.postById(postId)?.seen == true ||
        _seenWrites.containsKey(key)) {
      return;
    }
    _updatePost(postId, (p) => p.copyWith(seen: true));
    if (!session.isLoggedIn) {
      if (_guestSeen.add(postId)) {
        if (_guestSeen.length > _guestSeenLimit) {
          _guestSeen.remove(_guestSeen.first);
        }
        unawaited(_saveGuestSeen());
      }
      return;
    }
    _seenWrites[key] = _saveSeen(key);
  }

  Future<void> _saveSeen((int, int) key) async {
    final (userId, postId) = key;
    try {
      await ref.read(jinhuanApiClientProvider).markPostSeen(postId);
    } catch (_) {
      if (ref.mounted && ref.read(sessionProvider).currentUser.id == userId) {
        _updatePost(postId, (p) => p.copyWith(seen: false));
      }
    } finally {
      _seenWrites.remove(key);
    }
  }

  Future<void> loadComments(int postId) async {
    try {
      final comments = await ref
          .read(jinhuanApiClientProvider)
          .getComments(postId);
      if (!ref.mounted) return;
      _updatePost(postId, (p) => p.copyWith(comments: comments));
    } catch (_) {}
  }

  Future<void> toggleLike(int postId) async {
    final before = state.postById(postId);
    if (before == null) return;
    final optimisticLiked = !before.liked;
    _updatePost(
      postId,
      (p) => p.copyWith(
        liked: optimisticLiked,
        likeCount: (p.likeCount + (optimisticLiked ? 1 : -1)).clamp(0, 999999),
      ),
    );
    try {
      final updated = await ref
          .read(jinhuanApiClientProvider)
          .toggleLike(postId);
      if (updated != null && ref.mounted) {
        _replacePost(updated);
      }
    } catch (e) {
      if (!ref.mounted) return;
      _replacePost(before);
      state = state.copyWith(
        errorMessage: e is JinhuanApiException ? e.message : '请先登录后点赞',
      );
    }
  }

  Future<void> toggleReaction(int postId, String emoji) async {
    final before = state.postById(postId);
    if (before == null) return;
    try {
      final updated = await ref
          .read(jinhuanApiClientProvider)
          .toggleReaction(postId, emoji);
      if (updated != null && ref.mounted) {
        _replacePost(updated);
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        errorMessage: e is JinhuanApiException ? e.message : '请先登录后互动',
      );
    }
  }

  Future<void> submitOneLineReply(int postId, String rawText) =>
      addOneLineReply(postId, rawText);

  Future<void> addOneLineReply(int postId, String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty) return;
    try {
      final updated = await ref
          .read(jinhuanApiClientProvider)
          .putOneLineReply(postId, text);
      if (updated != null && ref.mounted) {
        _replacePost(updated);
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        errorMessage: e is JinhuanApiException ? e.message : '请先登录后发送一句回应',
      );
    }
  }

  Future<void> agreeOneLineReply(int postId, String replyId) =>
      toggleOneLineAgree(postId, replyId);

  Future<void> toggleOneLineAgree(int postId, String replyId) async {
    final post = state.postById(postId);
    if (post == null) return;
    final target = post.oneLineReplies
        .where((r) => r.id == replyId)
        .firstOrNull;
    if (target == null) return;
    await addOneLineReply(postId, target.text);
  }

  Future<void> addComment(
    int postId,
    String rawBody, {
    int? replyToId,
    MemeComment? replyTo,
    String? replyToName,
    String? replyToText,
  }) async {
    final body = rawBody.trim();
    if (body.isEmpty) return;
    try {
      final comment = await ref
          .read(jinhuanApiClientProvider)
          .addComment(postId, body, replyTo: replyTo?.id ?? replyToId);
      if (comment != null && ref.mounted) {
        _updatePost(
          postId,
          (p) => p.copyWith(comments: [...p.comments, comment]),
        );
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        errorMessage: e is JinhuanApiException ? e.message : '请先登录后评论',
      );
    }
  }

  Future<void> toggleSaveToFolder(int postId, int folderId) async {
    try {
      await ref
          .read(jinhuanApiClientProvider)
          .toggleFavorite(postId, folderId: folderId);
      if (!ref.mounted) return;
      _updatePost(postId, (p) {
        final ids = List<int>.from(p.favFolderIds);
        if (ids.contains(folderId)) {
          ids.remove(folderId);
        } else {
          ids.add(folderId);
        }
        return p.copyWith(favFolderIds: ids);
      });
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        errorMessage: e is JinhuanApiException ? e.message : '请先登录后收藏',
      );
    }
  }

  void createFolder(String name) {
    // Folder creation is managed via server; keep no-op if unauthenticated.
  }

  Future<MemePost?> publishPost({
    required String title,
    String kind = 'image',
    String text = '',
    String? imageUrl,
    String? artworkKey,
    List<String> tags = const [],
    String? series,
    bool spoiler = false,
  }) async {
    try {
      final effectiveKind = (imageUrl != null && imageUrl.trim().isNotEmpty)
          ? kind
          : 'text';
      final id = await ref
          .read(jinhuanApiClientProvider)
          .createPost(
            kind: effectiveKind,
            title: title.trim(),
            content: text.trim(),
            tags: tags,
            spoiler: spoiler,
          );
      await refresh();
      return state.postById(id);
    } catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(
        errorMessage: e is JinhuanApiException ? e.message : '发布失败，请先登录',
      );
      return null;
    }
  }

  void addPostFromChat({
    required String title,
    required String text,
    List<String> tags = const ['群聊名场面'],
  }) {
    publishPost(title: title, text: text, tags: tags);
  }

  void _updatePost(int postId, MemePost Function(MemePost) transform) {
    final next = state.posts
        .map((p) => p.id == postId ? transform(p) : p)
        .toList();
    state = state.copyWith(posts: next);
  }

  void _replacePost(MemePost updated) {
    _updatePost(
      updated.id,
      (current) => updated.copyWith(seen: current.seen || updated.seen),
    );
  }
}

final galleryProvider = NotifierProvider<GalleryNotifier, GalleryState>(
  GalleryNotifier.new,
);
