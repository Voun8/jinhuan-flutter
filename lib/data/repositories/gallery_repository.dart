import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../mock_data/demo_seed.dart';
import '../models/gallery_model.dart';
import 'session_repository.dart';

class GalleryState {
  const GalleryState({
    this.posts = const [],
    this.days = const [],
    this.folders = const [],
    this.selectedDay,
    this.selectedTag,
    this.searchQuery = '',
    this.sortBy = 'new',
    this.onlyFeatured = false,
    this.onlyUnseen = false,
    this.revealedSpoilerIds = const {},
    this.isLoading = false,
    this.errorMessage,
  });

  final List<MemePost> posts;
  final List<DaySummary> days;
  final List<MemeFolder> folders;
  final String? selectedDay;
  final String? selectedTag;
  final String searchQuery;
  final String sortBy; // 'new' | 'hot' | 'old'
  final bool onlyFeatured;
  final bool onlyUnseen;
  final Set<int> revealedSpoilerIds;
  final bool isLoading;
  final String? errorMessage;

  List<String> get availableTags {
    final counts = <String, int>{};
    for (final p in posts) {
      for (final tag in p.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.map((e) => e.key).toList();
  }

  List<MemePost> get filteredPosts {
    final q = searchQuery.trim().toLowerCase();
    final filtered = posts.where((post) {
      if (selectedDay != null && post.day != selectedDay) return false;
      if (selectedTag != null && !post.tags.contains(selectedTag)) return false;
      if (onlyFeatured && !post.featured) return false;
      if (onlyUnseen && post.seen) return false;
      if (q.isNotEmpty) {
        if (q.startsWith('#')) {
          final idStr = q.substring(1);
          return post.id.toString() == idStr;
        }
        final haystack =
            '${post.title} ${post.text} ${post.authorName} ${post.tags.join(' ')} ${post.series ?? ''}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();

    switch (sortBy) {
      case 'hot':
        filtered.sort((a, b) => b.hotScore.compareTo(a.hotScore));
      case 'old':
        filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      default:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return filtered;
  }

  GalleryState copyWith({
    List<MemePost>? posts,
    List<DaySummary>? days,
    List<MemeFolder>? folders,
    String? selectedDay,
    bool clearDay = false,
    String? selectedTag,
    bool clearTag = false,
    String? searchQuery,
    String? sortBy,
    bool? onlyFeatured,
    bool? onlyUnseen,
    Set<int>? revealedSpoilerIds,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GalleryState(
      posts: posts ?? this.posts,
      days: days ?? this.days,
      folders: folders ?? this.folders,
      selectedDay: clearDay ? null : (selectedDay ?? this.selectedDay),
      selectedTag: clearTag ? null : (selectedTag ?? this.selectedTag),
      searchQuery: searchQuery ?? this.searchQuery,
      sortBy: sortBy ?? this.sortBy,
      onlyFeatured: onlyFeatured ?? this.onlyFeatured,
      onlyUnseen: onlyUnseen ?? this.onlyUnseen,
      revealedSpoilerIds: revealedSpoilerIds ?? this.revealedSpoilerIds,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class GalleryNotifier extends Notifier<GalleryState> {
  int _nextPostId = 7000;
  int _nextCommentId = 9500;
  int _nextFolderId = 10;

  @override
  GalleryState build() {
    return GalleryState(
      posts: DemoSeed.buildMemePosts(),
      days: DemoSeed.buildDays(),
      folders: DemoSeed.buildFolders(),
    );
  }

  void setDay(String? day) {
    if (day == null || day == state.selectedDay) {
      state = state.copyWith(clearDay: true);
    } else {
      state = state.copyWith(selectedDay: day);
    }
  }

  void setTag(String? tag) {
    if (tag == null || tag == state.selectedTag) {
      state = state.copyWith(clearTag: true);
    } else {
      state = state.copyWith(selectedTag: tag);
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setSortBy(String sortBy) {
    state = state.copyWith(sortBy: sortBy);
  }

  void toggleFeaturedOnly() {
    state = state.copyWith(onlyFeatured: !state.onlyFeatured);
  }

  void toggleUnseenOnly() {
    state = state.copyWith(onlyUnseen: !state.onlyUnseen);
  }

  void revealSpoiler(int postId) {
    state = state.copyWith(
      revealedSpoilerIds: {...state.revealedSpoilerIds, postId},
    );
  }

  void markSeen(int postId) {
    _updatePost(postId, (post) => post.copyWith(seen: true));
  }

  Future<void> toggleLike(int postId) async {
    _updatePost(postId, (post) {
      final nextLiked = !post.liked;
      return post.copyWith(
        liked: nextLiked,
        likeCount: (post.likeCount + (nextLiked ? 1 : -1)).clamp(0, 999999),
      );
    });

    if (!ref.read(sessionProvider).isDemoMode) {
      try {
        final updated = await ref.read(jinhuanApiClientProvider).toggleLike(postId);
        if (updated != null) {
          _updatePost(postId, (_) => updated);
        }
      } catch (_) {}
    }
  }

  Future<void> toggleReaction(int postId, String emoji) async {
    _updatePost(postId, (post) {
      final list = [...post.reactions];
      final idx = list.indexWhere((r) => r.emoji == emoji);
      if (idx >= 0) {
        final existing = list[idx];
        final nextMine = !existing.mine;
        final nextCount = existing.count + (nextMine ? 1 : -1);
        if (nextCount <= 0) {
          list.removeAt(idx);
        } else {
          list[idx] = existing.copyWith(mine: nextMine, count: nextCount);
        }
      } else {
        final myCount = list.where((r) => r.mine).length;
        if (myCount >= 5) return post; // Spec: max 5 reactions per user per post
        list.add(MemeReaction(emoji: emoji, count: 1, mine: true));
      }
      return post.copyWith(reactions: list);
    });

    if (!ref.read(sessionProvider).isDemoMode) {
      try {
        final updated = await ref
            .read(jinhuanApiClientProvider)
            .toggleReaction(postId, emoji);
        if (updated != null) {
          _updatePost(postId, (_) => updated);
        }
      } catch (_) {}
    }
  }

  /// Post or replace the user's signature one-line reply (`一句回应`).
  Future<void> submitOneLineReply(int postId, String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final me = ref.read(sessionProvider).currentUser;

    _updatePost(postId, (post) {
      final list = post.oneLineReplies.map((r) {
        if (r.isAgreed) {
          final dec = (r.count - 1).clamp(0, 999999);
          return r.copyWith(isAgreed: false, count: dec);
        }
        return r;
      }).where((r) => r.count > 0).toList();

      final sameIdx = list.indexWhere((r) => r.text == clean);
      if (sameIdx >= 0) {
        final existing = list[sameIdx];
        list[sameIdx] = existing.copyWith(
          count: existing.count + 1,
          isAgreed: true,
        );
      } else {
        list.insert(
          0,
          OneLineReply(
            id: 'reply_${postId}_${DateTime.now().millisecondsSinceEpoch}',
            userId: me.id,
            username: me.username,
            name: me.displayName,
            avatar: me.avatar,
            text: clean,
            count: 1,
            isAgreed: true,
            createdAt: DateTime.now(),
          ),
        );
      }
      return post.copyWith(oneLineReplies: list);
    });

    if (!ref.read(sessionProvider).isDemoMode) {
      try {
        final updated = await ref
            .read(jinhuanApiClientProvider)
            .putOneLineReply(postId, clean);
        if (updated != null) {
          _updatePost(postId, (_) => updated);
        }
      } catch (_) {}
    }
  }

  /// Tap an existing one-line reply capsule to "+1 同感" (agree).
  Future<void> agreeOneLineReply(int postId, String replyText) async {
    await submitOneLineReply(postId, replyText);
  }

  Future<void> addComment(
    int postId,
    String body, {
    MemeComment? replyTo,
  }) async {
    final clean = body.trim();
    if (clean.isEmpty) return;
    final me = ref.read(sessionProvider).currentUser;
    final comment = MemeComment(
      id: ++_nextCommentId,
      userId: me.id,
      username: me.username,
      name: me.displayName,
      avatar: me.avatar,
      trustLevel: me.trustLevel,
      deco: me.deco,
      body: clean,
      createdAt: DateTime.now(),
      replyToId: replyTo?.id,
      replyToName: replyTo?.name,
      replyToText: replyTo?.body,
      canDelete: true,
    );

    _updatePost(postId, (post) {
      return post.copyWith(comments: [...post.comments, comment]);
    });

    if (!ref.read(sessionProvider).isDemoMode) {
      try {
        await ref
            .read(jinhuanApiClientProvider)
            .addComment(postId, clean, replyTo: replyTo?.id);
      } catch (_) {}
    }
  }

  Future<void> toggleSaveToFolder(int postId, int folderId) async {
    var added = false;
    _updatePost(postId, (post) {
      final folders = [...post.favFolderIds];
      if (folders.contains(folderId)) {
        folders.remove(folderId);
        added = false;
      } else {
        folders.add(folderId);
        added = true;
      }
      return post.copyWith(favFolderIds: folders);
    });

    final updatedFolders = state.folders.map((f) {
      if (f.id == folderId) {
        return f.copyWith(count: (f.count + (added ? 1 : -1)).clamp(0, 9999));
      }
      return f;
    }).toList();
    state = state.copyWith(folders: updatedFolders);

    if (!ref.read(sessionProvider).isDemoMode) {
      try {
        await ref
            .read(jinhuanApiClientProvider)
            .toggleFavorite(postId, folderId: folderId);
      } catch (_) {}
    }
  }

  void createFolder(String name) {
    final clean = name.trim();
    if (clean.isEmpty || state.folders.length >= 20) return;
    final folder = MemeFolder(
      id: ++_nextFolderId,
      name: clean.length > 12 ? clean.substring(0, 12) : clean,
      sort: state.folders.length + 1,
      count: 0,
    );
    state = state.copyWith(folders: [...state.folders, folder]);
  }

  Future<MemePost> publishPost({
    required String title,
    String text = '',
    String kind = 'image',
    String? artworkKey,
    String? imageUrl,
    List<String> tags = const ['日常'],
    bool spoiler = false,
  }) async {
    final me = ref.read(sessionProvider).currentUser;
    final now = DateTime.now();
    final today =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final post = MemePost(
      id: ++_nextPostId,
      kind: kind,
      title: title.trim(),
      text: text.trim(),
      imageUrl: imageUrl,
      artworkKey: kind == 'image' ? (artworkKey ?? 'monday_cat') : null,
      spoiler: spoiler,
      tags: tags.isEmpty ? const ['日常'] : tags,
      authorId: me.id,
      authorUsername: me.username,
      authorName: me.displayName,
      authorAvatar: me.avatar,
      authorDeco: me.deco,
      createdAt: now,
      day: today,
      seen: true,
    );
    state = state.copyWith(posts: [post, ...state.posts]);

    if (!ref.read(sessionProvider).isDemoMode) {
      try {
        await ref.read(jinhuanApiClientProvider).createPost(
          kind: kind,
          title: title,
          content: text,
          tags: tags,
          spoiler: spoiler,
        );
      } catch (_) {}
    }
    return post;
  }

  MemePost addPostFromChat({
    required String title,
    required String body,
    String? artworkKey,
    List<String> tags = const ['群聊搬运', '热梗'],
  }) {
    final me = ref.read(sessionProvider).currentUser;
    final now = DateTime.now();
    final today =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final post = MemePost(
      id: ++_nextPostId,
      kind: artworkKey != null ? 'image' : 'text',
      title: title,
      text: body,
      artworkKey: artworkKey,
      tags: tags,
      authorId: me.id,
      authorUsername: me.username,
      authorName: me.displayName,
      authorAvatar: me.avatar,
      authorDeco: me.deco,
      createdAt: now,
      day: today,
      seen: true,
    );
    state = state.copyWith(posts: [post, ...state.posts]);
    return post;
  }

  Future<void> refreshFromServer() async {
    if (ref.read(sessionProvider).isDemoMode) {
      state = state.copyWith(isLoading: false, clearError: true);
      return;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final posts = await api.getPosts(sort: state.sortBy);
      final days = await api.getDays();
      final folders = await api.getFolders();
      state = state.copyWith(
        posts: posts.isNotEmpty ? posts : state.posts,
        days: days.isNotEmpty ? days : state.days,
        folders: folders.isNotEmpty ? folders : state.folders,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: '刷新图廊失败，保留本地缓存：$e',
      );
    }
  }

  void _updatePost(int postId, MemePost Function(MemePost) transform) {
    final next = state.posts
        .map((p) => p.id == postId ? transform(p) : p)
        .toList();
    state = state.copyWith(posts: next);
  }
}

final galleryProvider = NotifierProvider<GalleryNotifier, GalleryState>(
  GalleryNotifier.new,
);
