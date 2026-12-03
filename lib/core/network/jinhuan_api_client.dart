import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/chat_model.dart';
import '../../data/models/gallery_model.dart';
import '../../data/models/skin_model.dart';
import '../../data/models/user_model.dart';
import '../storage/app_preferences.dart';
import 'chat_realtime_client.dart';

class JinhuanApiException implements Exception {
  const JinhuanApiException({
    required this.message,
    this.statusCode,
    this.code,
    this.retryAfterSeconds,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final int? retryAfterSeconds;

  bool get isUnauthorized => statusCode == 401;
  bool get isConflict => statusCode == 409;
  bool get isGone => statusCode == 410;
  bool get isRateLimited => statusCode == 429;

  @override
  String toString() =>
      'JinhuanApiException($statusCode, code: $code): $message';
}

class JinhuanApiClient {
  JinhuanApiClient({required this.baseUrl, this.sessionCookie, Dio? dio})
    : _dio = dio ?? Dio() {
    _dio.options = BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 18),
      sendTimeout: const Duration(seconds: 18),
      validateStatus: (status) => status != null && status < 500,
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final uri = Uri.tryParse(baseUrl);
          final origin = uri != null && uri.hasScheme && uri.hasAuthority
              ? '${uri.scheme}://${uri.authority}'
              : baseUrl;

          final cookie = _cookieHeader;
          if (cookie != null) {
            options.headers['Cookie'] = cookie;
          }

          final method = options.method.toUpperCase();
          if (method != 'GET' && method != 'HEAD' && method != 'OPTIONS') {
            // Required by Jinhuan server `sameOrigin` CSRF middleware.
            options.headers['Origin'] = origin;
            if (options.data is! FormData &&
                options.contentType == null &&
                options.headers['Content-Type'] == null) {
              options.headers['Content-Type'] = 'application/json';
            }
          }
          handler.next(options);
        },
      ),
    );
  }

  final String baseUrl;
  final String? sessionCookie;
  final Dio _dio;

  String? get _cookieHeader {
    final cookie = sessionCookie;
    if (cookie == null || cookie.isEmpty) return null;
    return cookie.contains('=') ? cookie : 'sid=$cookie';
  }

  String get serverOrigin {
    final uri = Uri.tryParse(baseUrl);
    if (uri != null && uri.hasScheme && uri.hasAuthority) {
      return '${uri.scheme}://${uri.authority}';
    }
    return baseUrl;
  }

  Uri buildLinuxDoOAuthUrl({String next = '/', String? invite}) {
    final query = <String, String>{
      'next': next,
      if (invite != null && invite.isNotEmpty) 'invite': invite,
    };
    return Uri.parse('$serverOrigin/auth/login')
        .replace(queryParameters: query);
  }

  Uri buildGoogleOAuthUrl({String next = '/', String? invite}) {
    final query = <String, String>{
      'next': next,
      if (invite != null && invite.isNotEmpty) 'invite': invite,
    };
    return Uri.parse('$serverOrigin/auth/google/start')
        .replace(queryParameters: query);
  }

  Uri buildGitHubOAuthUrl({String next = '/', String? invite}) {
    final query = <String, String>{
      'next': next,
      if (invite != null && invite.isNotEmpty) 'invite': invite,
    };
    return Uri.parse('$serverOrigin/auth/github/start')
        .replace(queryParameters: query);
  }

  Future<AuthConfig> getAuthConfig() async {
    final data = await _getJson('/api/auth/config');
    return AuthConfig.fromJson(data);
  }

  /// Dev login via `POST /auth/dev` (form-urlencoded), returns extracted `sid`.
  Future<String?> devLogin({
    required String key,
    required String username,
    int trustLevel = 3,
    bool isAdmin = false,
    String next = '/',
  }) async {
    final res = await _dio.post<dynamic>(
      '/auth/dev',
      data: {
        'key': key,
        'username': username,
        'tl': trustLevel.clamp(0, 4).toString(),
        if (isAdmin) 'admin': '1',
        'next': next,
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    if ((res.statusCode ?? 500) >= 400) {
      throw _errorFromResponse(res);
    }
    return _extractSidCookie(res.headers.map['set-cookie']);
  }

  /// Live `52dmeme.com` username + password login via `POST /api/auth/password-login`.
  ///
  /// Does not require Turnstile; accepts a 3–24 char login name + 8–128 char password
  /// and returns extracted `sid` from `Set-Cookie`.
  Future<String?> loginWithPasswordLogin({
    required String login,
    required String password,
    String next = '/',
  }) async {
    final res = await _dio.post<dynamic>(
      '/api/auth/password-login',
      data: {'login': login.trim(), 'password': password, 'next': next},
    );
    if ((res.statusCode ?? 500) >= 400) {
      throw _errorFromResponse(res);
    }
    return _extractSidCookie(res.headers.map['set-cookie']);
  }

  /// Fetch current user's login-password setup status (`GET /api/me/login-password`).
  Future<Map<String, dynamic>> getLoginPasswordStatus() {
    return _getJson('/api/me/login-password');
  }

  /// Set or update login name & password (`POST /api/me/login-password`).
  Future<Map<String, dynamic>> setLoginPassword({
    required String login,
    required String password,
    required String confirm,
    String? current,
  }) {
    return _postJson('/api/me/login-password', {
      'login': login.trim(),
      'password': password,
      'confirm': confirm,
      if (current != null && current.isNotEmpty) 'current': current,
    });
  }

  /// Account/email + password login via `POST /api/auth/login`, returns `sid`.
  ///
  /// Per `website/src/routes/auth-email.ts`, the backend validates `email`,
  /// `password` (8–128 chars), and optional `turnstile`, returning
  /// `{ ok: true }` + `Set-Cookie: sid=...`.
  Future<String?> loginWithPassword({
    required String account,
    required String password,
    String? turnstile,
  }) async {
    final res = await _dio.post<dynamic>(
      '/api/auth/login',
      data: {
        'email': account.trim().toLowerCase(),
        'password': password,
        'turnstile': ?turnstile,
      },
    );
    if ((res.statusCode ?? 500) >= 400) {
      throw _errorFromResponse(res);
    }
    return _extractSidCookie(res.headers.map['set-cookie']);
  }

  /// Backward-compatible alias for [loginWithPassword].
  Future<String?> emailLogin({
    required String email,
    required String password,
    String? turnstile,
  }) {
    return loginWithPassword(
      account: email,
      password: password,
      turnstile: turnstile,
    );
  }

  /// Register a new account via `POST /api/auth/register`.
  /// Returns `true` when the server accepts the request (`202 { sent: true }`).
  Future<bool> registerAccount({
    required String email,
    required String handle,
    required String password,
    String nick = '',
    String? invite,
    String? turnstile,
  }) async {
    final data = await _postJson('/api/auth/register', {
      'email': email.trim().toLowerCase(),
      'handle': handle.trim(),
      if (nick.trim().isNotEmpty) 'nick': nick.trim(),
      'password': password,
      if (invite != null && invite.trim().isNotEmpty)
        'invite': invite.trim().toUpperCase(),
      'turnstile': ?turnstile,
    });
    return data['sent'] == true || data['ok'] == true;
  }

  /// Request a password reset email via `POST /api/auth/reset/request`.
  Future<bool> requestPasswordReset({
    required String email,
    String? turnstile,
  }) async {
    final data = await _postJson('/api/auth/reset/request', {
      'email': email.trim().toLowerCase(),
      'turnstile': ?turnstile,
    });
    return data['sent'] == true || data['ok'] == true;
  }

  /// Confirm password reset with 64-hex token via `POST /api/auth/reset/confirm`.
  Future<String?> confirmPasswordReset({
    required String token,
    required String password,
  }) async {
    final res = await _dio.post<dynamic>(
      '/api/auth/reset/confirm',
      data: {'token': token.trim().toLowerCase(), 'password': password},
    );
    if ((res.statusCode ?? 500) >= 400) {
      throw _errorFromResponse(res);
    }
    return _extractSidCookie(res.headers.map['set-cookie']);
  }

  Future<void> logout() async {
    await _postJson('/auth/logout', const {});
  }

  Future<JinhuanUser?> getMe() async {
    final data = await _getJson('/api/me');
    final rawUser = data['user'];
    if (rawUser is Map<String, dynamic>) {
      return JinhuanUser.fromJson(rawUser);
    }
    return null;
  }

  Future<JinhuanUser?> getUserProfile(String username) async {
    final encoded = Uri.encodeComponent(username);
    final data = await _getJson('/api/users/$encoded');
    final rawUser = data['user'];
    if (rawUser is Map<String, dynamic>) {
      return JinhuanUser.fromJson(rawUser);
    }
    return null;
  }

  Future<Map<String, dynamic>> updateProfile({
    String? nick,
    String? bio,
    UserDeco? deco,
  }) async {
    return _patchJson('/api/me/profile', {
      'nick': ?nick,
      'bio': ?bio,
      if (deco != null) 'deco': deco.toJson(),
    });
  }

  Future<int> getWalletBalance() async {
    final data = await _getJson('/api/farm/wallet');
    return (data['balance'] as num?)?.toInt() ?? 0;
  }

  /// Two-phase upload via `POST /api/uploads`.
  Future<Map<String, dynamic>> uploadMedia({
    required List<int> bytes,
    required String filename,
    String targetFor = 'meme', // 'meme' | 'chat' | 'dm' | 'avatar'
    String? nonce,
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      'for': targetFor,
      'nonce': ?nonce,
    });
    final res = await _dio.post<dynamic>('/api/uploads', data: form);
    return _unwrapJson(res);
  }

  // ==================== Gallery APIs ====================

  Future<List<MemePost>> getPosts({
    String sort = 'new',
    int limit = 20,
    int offset = 0,
    String? query,
    String? tag,
    String? day,
    String? series,
    bool featured = false,
    bool unseen = false,
    String? text,
    String? nsfw,
    Set<int> guestSeen = const {},
  }) async {
    final filters = {
      'sort': sort,
      'limit': limit,
      'offset': offset,
      if (query != null && query.isNotEmpty) 'q': query,
      if (tag != null && tag.isNotEmpty) 'tag': tag,
      if (day != null && day.isNotEmpty) 'day': day,
      'series': ?series,
      if (featured) 'featured': 1,
      if (unseen) 'unseen': 1,
      'text': ?text,
      'nsfw': ?nsfw,
    };
    final data = guestSeen.isEmpty
        ? await _getJson('/api/memes', queryParameters: filters)
        : _unwrapJson(
            await _dio.post<dynamic>(
              '/api/browse/memes',
              queryParameters: filters,
              data: {'seen': guestSeen.toList()},
            ),
          );
    final raw = data['items'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(MemePost.fromJson)
          .toList();
    }
    return const [];
  }

  Future<void> markPostSeen(int postId) async {
    final data = await _postJson('/api/views', {
      'visits': [
        {'id': postId, 'at': DateTime.now().millisecondsSinceEpoch ~/ 1000},
      ],
    });
    if (data['recorded'] != true) {
      throw const JinhuanApiException(message: '已看记录尚未同步');
    }
  }

  Future<List<DaySummary>> getDays({String? nsfw}) async {
    final data = await _getJson('/api/days', queryParameters: {'nsfw': ?nsfw});
    final raw = data['days'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(DaySummary.fromJson)
          .toList();
    }
    return const [];
  }

  Future<List<String>> getGalleryTags({String? nsfw}) async {
    final data = await _getJson('/api/tags', queryParameters: {'nsfw': ?nsfw});
    return (data['tags'] as List)
        .whereType<Map<String, dynamic>>()
        .map((row) => row['tag'])
        .whereType<String>()
        .toList();
  }

  Future<Map<String, dynamic>> getGroupActivity(
    int groupId, {
    required String period,
    required String metric,
  }) => _getJson(
    '/api/chat/groups/$groupId/activity-stats',
    queryParameters: {'period': period, 'metric': metric},
  );

  Future<Map<String, dynamic>> getGalleryFeed({
    String view = 'unread',
    int offset = 0,
    int limit = 20,
  }) async {
    return _getJson(
      '/api/gallery-feed',
      queryParameters: {'view': view, 'offset': offset, 'limit': limit},
    );
  }

  Future<MemePost?> getPostDetail(int id) async {
    final data = await _getJson('/api/memes/$id');
    final raw = data['meme'];
    if (raw is Map<String, dynamic>) {
      return MemePost.fromJson(raw);
    }
    return null;
  }

  Future<int> createPost({
    required String kind,
    required String title,
    String content = '',
    List<String> tags = const [],
    bool spoiler = false,
    List<Map<String, dynamic>>? items,
  }) async {
    final data = await _postJson('/api/memes', {
      'kind': kind,
      'title': title,
      'content': content,
      'tags': tags.join(' '),
      'spoiler': spoiler,
      'items': ?items,
    });
    return (data['id'] as num?)?.toInt() ?? 0;
  }

  Future<MemePost?> toggleLike(int memeId) async {
    final data = await _postJson('/api/memes/$memeId/like', const {});
    return data['item'] is Map<String, dynamic>
        ? MemePost.fromJson(data['item'] as Map<String, dynamic>)
        : null;
  }

  Future<MemePost?> toggleReaction(int memeId, String emoji) async {
    final data = await _postJson('/api/memes/$memeId/reactions', {
      'emoji': emoji,
    });
    return data['item'] is Map<String, dynamic>
        ? MemePost.fromJson(data['item'] as Map<String, dynamic>)
        : null;
  }

  Future<MemePost?> putOneLineReply(int memeId, String text) async {
    final data = await _putJson('/api/memes/$memeId/reply', {'text': text});
    return data['item'] is Map<String, dynamic>
        ? MemePost.fromJson(data['item'] as Map<String, dynamic>)
        : null;
  }

  Future<List<MemeComment>> getComments(int memeId) async {
    final data = await _getJson('/api/memes/$memeId/comments');
    final raw = data['comments'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(MemeComment.fromJson)
          .toList();
    }
    return const [];
  }

  Future<MemeComment?> addComment(
    int memeId,
    String body, {
    int? replyTo,
  }) async {
    final data = await _postJson('/api/memes/$memeId/comments', {
      'body': body,
      'reply_to': ?replyTo,
    });
    return data['comment'] is Map<String, dynamic>
        ? MemeComment.fromJson(data['comment'] as Map<String, dynamic>)
        : null;
  }

  Future<List<MemeFolder>> getFolders() async {
    final data = await _getJson('/api/folders');
    final raw = data['folders'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(MemeFolder.fromJson)
          .toList();
    }
    return const [];
  }

  Future<void> toggleFavorite(int memeId, {int? folderId}) async {
    await _postJson('/api/memes/$memeId/fav', {'folder_id': ?folderId});
  }

  // ==================== Chat & DM APIs ====================

  Future<List<ChatGroup>> getChatGroups() async {
    final data = await _getJson('/api/chat/groups');
    return ChatGroup.listFromJson(data['groups']);
  }

  Future<Map<String, dynamic>> getChatLinkPreview(
    int messageId,
    int index, {
    CancelToken? cancelToken,
  }) => _getJson(
    '/api/chat/messages/$messageId/preview/link',
    queryParameters: {'index': index},
    cancelToken: cancelToken,
  );

  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    final data = await _getJson(
      '/api/chat/groups/$groupId/messages',
      queryParameters: {
        'after': ?after,
        'before': ?before,
        'around': ?around,
        'since': ?since,
        'include_total': includeTotal ? 1 : 0,
      },
    );
    final cursor = data['realtime_cursor'];
    final generation = data['realtime_generation'];
    return ChatMessagesPage(
      items: ChatMessage.listFromJson(data['items']),
      changed: ChatMessage.listFromJson(data['changed']),
      more: data['more'] == true,
      moreAfter: data['more_after'] == true,
      total: (data['total'] as num?)?.toInt() ?? 0,
      lastRead: (data['last_read'] as num?)?.toInt(),
      now: (data['now'] as num?)?.toInt(),
      realtimeCursor:
          cursor is int && cursor >= 0 && data['realtime_mode'] != 'shadow'
          ? (
              cursor: cursor,
              generation: generation is String ? generation : null,
            )
          : null,
    );
  }

  Uri get _chatSocketUri {
    final origin = Uri.parse(serverOrigin);
    return origin.replace(
      scheme: origin.scheme == 'https' ? 'wss' : 'ws',
      path: '/api/chat/ws',
    );
  }

  Map<String, String> get _chatSocketHeaders => {
    'Origin': serverOrigin,
    'Cookie': ?_cookieHeader,
  };

  Stream<List<ChatGroup>> watchGroupsRealtime() =>
      watchChatInbox(uri: _chatSocketUri, headers: _chatSocketHeaders);

  Stream<ChatRealtimeUpdate> watchGroupRealtime(
    int groupId,
    ChatRealtimeCursor position,
  ) {
    return watchChatGroup(
      uri: _chatSocketUri,
      headers: _chatSocketHeaders,
      groupId: groupId,
      position: position,
      fetchMessages: (ids, generation) async {
        final data = await _getJson(
          '/api/chat/groups/$groupId/realtime-messages',
          queryParameters: {'ids': ids.join(','), 'generation': generation},
        );
        return ChatMessage.listFromJson(data['items']);
      },
    );
  }

  Future<List<ChatMessage>> getGroupMessages(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
  }) async {
    final page = await getGroupMessagesPage(
      groupId,
      after: after,
      before: before,
      around: around,
      since: since,
      includeTotal: false,
    );
    return page.items;
  }

  Future<void> markGroupRead(
    int groupId,
    int messageId, {
    int? readerId,
  }) async {
    if (messageId <= 0) return;
    await _postJson('/api/chat/groups/$groupId/read', {
      'id': messageId,
      'reader_id': ?readerId,
    });
  }

  Future<ChatMessage?> sendGroupMessage(
    int groupId, {
    required String body,
    int? replyTo,
  }) async {
    final data = await _postJson('/api/chat/groups/$groupId/messages', {
      'body': body,
      'reply_to': ?replyTo,
    });
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<void> toggleGroupPin(int groupId, bool pinned) async {
    await _putJson('/api/chat/groups/$groupId/pin', {'pinned': pinned});
  }

  Future<void> toggleGroupMute(int groupId, bool muted) async {
    await _putJson('/api/chat/groups/$groupId/mute', {'muted': muted});
  }

  Future<ChatMessage?> toggleMessageReaction(int msgId, String emoji) async {
    final data = await _postJson('/api/chat/messages/$msgId/reactions', {
      'emoji': emoji,
    });
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<ChatMessage?> addMessageBoost(int msgId, String text) async {
    final data = await _postJson('/api/chat/messages/$msgId/boosts', {
      'text': text,
    });
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<int> convertMessageToPost(int msgId, {String? tags}) async {
    final data = await _postJson('/api/chat/messages/$msgId/to-post', {
      'as': 'me',
      if (tags != null && tags.isNotEmpty) 'tags': tags,
    });
    return (data['id'] as num?)?.toInt() ?? 0;
  }

  Future<ChatMessage?> createRedPacket(
    int groupId,
    Map<String, dynamic> payload,
  ) async {
    final data = await _postJson('/api/chat/groups/$groupId/redpacks', payload);
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<Map<String, dynamic>> getRedPacketDetail(int msgId) async {
    return _getJson('/api/chat/messages/$msgId/redpack');
  }

  Future<Map<String, dynamic>> claimCoin52RedPacket(int msgId) async {
    return _postJson(
      '/api/chat/messages/$msgId/redpack/coin52-claim',
      const {},
    );
  }

  Future<Map<String, dynamic>> openNativeRedPacket(
    int msgId, {
    String? answer,
  }) async {
    return _postJson('/api/chat/messages/$msgId/redpack/open', {
      'answer': ?answer,
    });
  }

  Future<List<DmThread>> getDmThreads() async {
    final data = await _getJson('/api/dm/threads');
    final raw = data['threads'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(DmThread.fromJson)
          .toList();
    }
    return const [];
  }

  Future<List<DmMessage>> getDmMessages(
    int threadId, {
    int? after,
    int? since,
  }) async {
    final data = await _getJson(
      '/api/dm/threads/$threadId/messages',
      queryParameters: {'after': ?after, 'since': ?since},
    );
    final raw = data['messages'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(DmMessage.fromJson)
          .toList();
    }
    return const [];
  }

  Future<DmMessage?> sendDmMessage(
    int threadId, {
    required String body,
    required String nonce,
  }) async {
    final data = await _postJson('/api/dm/threads/$threadId/messages', {
      'body': body,
      'nonce': nonce,
    });
    return data['message'] is Map<String, dynamic>
        ? DmMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  // ==================== Fish Valley & Skins APIs ====================

  Future<Map<String, dynamic>> syncIsle({String? cursor}) async {
    return _getJson(
      '/api/isle/sync',
      queryParameters: {
        if (cursor != null && cursor.isNotEmpty) 'since': cursor,
      },
    );
  }

  Future<Map<String, dynamic>> getPetWorld() async {
    return _getJson('/api/pet/world');
  }

  Future<Map<String, dynamic>> actPetWorld({
    required String operation,
    required int rev,
    required List<Map<String, dynamic>> actions,
  }) async {
    return _postJson('/api/pet/world/act', {
      'operation': operation,
      'rev': rev,
      'actions': actions,
    });
  }

  Future<Map<String, dynamic>> claimFishValleyWelcome(String operation) async {
    return _postJson('/api/pet/world/welcome', {'operation': operation});
  }

  Future<List<CommunitySkinItem>> getCommunitySkins() async {
    final data = await _getJson('/api/community-skins');
    Iterable<CommunitySkinItem> read(String key) sync* {
      if (data[key] case final List entries) {
        yield* entries.whereType<Map<String, dynamic>>().map(
          CommunitySkinItem.fromJson,
        );
      }
    }

    final skins = {for (final skin in read('entries')) skin.id: skin};
    for (final old in read('archived')) {
      final bubble = old.components['bubble'];
      if (bubble == null) continue;
      final current = skins[old.id];
      if (current == null) {
        skins[old.id] = old;
      } else if (!current.components.containsKey('bubble')) {
        skins[old.id] = current.copyWith(
          components: {...current.components, 'bubble': bubble},
        );
      }
    }
    return skins.values.toList();
  }

  Future<String> getCommunitySkinCss(String id, String kind, String hash) =>
      _getSkinText('/api/community-skins/css/$id/$kind/$hash');

  Future<String> getPersonalSkinArt() => _getSkinText('/personal-v2-art.css');

  Future<String> getChatSkinPresets() => _getSkinText('/chat.css');

  Future<Map<String, String>> getPersonalSkinNames() async {
    final result = <String, String>{};
    for (final (file, marker) in const [
      ('personal-catalog.js', 'export const PERSONAL_TITLES'),
      ('personal-v2-catalog.js', 'export const PERSONAL_V2_TITLES'),
    ]) {
      final source = await _getSkinText('/$file');
      final declaration = source.indexOf(marker);
      if (declaration < 0) continue;
      final start = source.indexOf('{', declaration + marker.length);
      final end = source.lastIndexOf('}');
      if (start < 0 || end <= start) continue;
      final data = jsonDecode(source.substring(start, end + 1));
      if (data is! Map<String, dynamic>) continue;
      for (final entry in data.entries) {
        if (entry.value case {'name': final String name}) {
          result[entry.key] = name;
        }
      }
    }
    return result;
  }

  Future<String> _getSkinText(String path) async {
    final response = await _dio.get<String>(
      path,
      options: Options(responseType: ResponseType.plain),
    );
    if (response.statusCode != 200 || response.data == null) {
      throw const JinhuanApiException(message: '装扮素材加载失败');
    }
    return response.data!;
  }

  // ==================== HTTP Helpers ====================

  Future<Map<String, dynamic>> _getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) async {
    try {
      final res = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
      );
      return _unwrapJson(res);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await _dio.post<dynamic>(path, data: body);
      return _unwrapJson(res);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Future<Map<String, dynamic>> _putJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await _dio.put<dynamic>(path, data: body);
      return _unwrapJson(res);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Future<Map<String, dynamic>> _patchJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await _dio.patch<dynamic>(path, data: body);
      return _unwrapJson(res);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Map<String, dynamic> _unwrapJson(Response<dynamic> res) {
    final status = res.statusCode ?? 500;
    if (status >= 400) {
      throw _errorFromResponse(res);
    }
    if (res.data is Map<String, dynamic>) {
      return res.data as Map<String, dynamic>;
    }
    return const {};
  }

  JinhuanApiException _errorFromResponse(Response<dynamic> res) {
    final data = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : const <String, dynamic>{};
    final retryHeader = res.headers.value('retry-after');
    return JinhuanApiException(
      statusCode: res.statusCode,
      message: (data['error'] ?? '请求失败 (${res.statusCode})').toString(),
      code: data['code']?.toString(),
      retryAfterSeconds: retryHeader != null ? int.tryParse(retryHeader) : null,
    );
  }

  JinhuanApiException _errorFromDio(DioException e) {
    if (e.response != null) {
      return _errorFromResponse(e.response!);
    }
    return JinhuanApiException(
      message: '网络连接失败：${e.message ?? '服务器开小差了'}',
      code: 'network_error',
    );
  }

  String? _extractSidCookie(List<String>? setCookies) {
    if (setCookies == null) return null;
    for (final header in setCookies) {
      final firstPart = header.split(';').first.trim();
      if (firstPart.startsWith('sid=') ||
          firstPart.startsWith('cc_local_sid=') ||
          firstPart.startsWith('__Host-cc_sid=')) {
        return firstPart;
      }
    }
    return null;
  }
}

final jinhuanApiClientProvider = Provider<JinhuanApiClient>((ref) {
  final config = ref.watch(
    appPreferencesProvider.select(
      (prefs) => (url: prefs.mainServerUrl, cookie: prefs.sessionCookie),
    ),
  );
  return JinhuanApiClient(baseUrl: config.url, sessionCookie: config.cookie);
});
