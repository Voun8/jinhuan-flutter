import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/chat_model.dart';
import '../../data/models/gallery_model.dart';
import '../../data/models/skin_model.dart';
import '../../data/models/user_model.dart';
import '../storage/app_preferences.dart';
import '../storage/skin_css_cache.dart';
import 'dio_transport.dart';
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
    if (dio == null) {
      configureKeepAliveDio(_dio);
    }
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
  ChatInboxConnection? _chatInbox;
  bool _chatSessionChanged = false;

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

  /// 校验邮件注册/重置令牌是否有效（`GET /api/auth/token/check`）。
  Future<bool> checkAuthToken({
    required String kind,
    required String token,
  }) async {
    final data = await _getJson(
      '/api/auth/token/check',
      queryParameters: {'kind': kind, 't': token.trim().toLowerCase()},
    );
    return data['valid'] == true;
  }

  /// 使用邮件注册确认令牌激活账号并直接获取 `sid`（`POST /api/auth/email/verify`，无需 Turnstile）。
  Future<String?> verifyEmailSignup({
    required String token,
    String? invite,
  }) async {
    try {
      final res = await _dio.post<dynamic>(
        '/api/auth/email/verify',
        data: {
          't': token.trim().toLowerCase(),
          if (invite != null && invite.trim().isNotEmpty)
            'invite': invite.trim().toUpperCase(),
        },
      );
      if ((res.statusCode ?? 500) >= 400) {
        throw _errorFromResponse(res);
      }
      return _extractSidCookie(res.headers.map['set-cookie']);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  /// 使用 64 位十六进制令牌确认重置密码并获取新 `sid`（`POST /api/auth/reset/confirm`，无需 Turnstile）。
  Future<String?> confirmPasswordReset({
    required String token,
    required String password,
  }) async {
    try {
      final res = await _dio.post<dynamic>(
        '/api/auth/reset/confirm',
        data: {'token': token.trim().toLowerCase(), 'password': password},
      );
      if ((res.statusCode ?? 500) >= 400) {
        throw _errorFromResponse(res);
      }
      return _extractSidCookie(res.headers.map['set-cookie']);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Future<void> logout() async {
    await _postJson('/auth/logout', const {});
  }

  Future<JinhuanUser?> getMe() async {
    final data = await _getJson('/api/me');
    final rawUser = data['user'];
    if (rawUser is Map) {
      return JinhuanUser.fromJson(
        Map<String, dynamic>.from(rawUser),
        newbieOverride: data['newbie'] == true,
      );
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
  Future<Map<String, dynamic>> getDrawCatalog() =>
      _getJson('/api/draw/catalog');

  Future<Map<String, dynamic>> getDrawHome() => _getJson('/api/draw/home');

  Future<Map<String, dynamic>> openDrawPack({
    required String packId,
    required String requestId,
    required bool useFree,
  }) => _postJson('/api/draw/open', {
    'pack_id': packId,
    'request_id': requestId,
    'use_free': useFree,
  });

  Future<Map<String, dynamic>> getDrawCollection({
    String? theme,
    String? rarity,
    bool favorite = false,
  }) => _getJson(
    '/api/draw/collection',
    queryParameters: {
      'theme': ?theme,
      'rarity': ?rarity,
      if (favorite) 'fav': '1',
    },
  );

  Future<Map<String, dynamic>> getDrawCard(String id) =>
      _getJson('/api/draw/cards/${Uri.encodeComponent(id)}');

  Future<Map<String, dynamic>> setDrawCardFavorite(String id, bool on) =>
      _putJson('/api/draw/cards/${Uri.encodeComponent(id)}/favorite', {
        'on': on,
      });

  Future<Map<String, dynamic>> getDrawMarket() => _getJson('/api/draw/market');

  Future<Map<String, dynamic>> refreshDrawMarket() =>
      _postJson('/api/draw/market/refresh', const {});

  Future<Map<String, dynamic>> buyDrawPack(String packId, {int? slot}) =>
      _postJson('/api/draw/market/buy', {
        'pack_id': packId,
        'market_slot_idx': ?slot,
      });

  Future<Map<String, dynamic>> claimDrawLegend(int level) =>
      _postJson('/api/draw/market/claim-legend', {'level': level});

  Future<Map<String, dynamic>> claimDrawMilestone(int level) =>
      _postJson('/api/draw/claim-milestone', {'level': level});

  Future<Map<String, dynamic>> redeemDrawGift(String code) =>
      _postJson('/api/draw/gift', {'code': code});

  Future<Map<String, dynamic>> getDrawLeaderboard() =>
      _getJson('/api/draw/leaderboard');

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

  Future<MemePostsPage> getPosts({
    String sort = 'new',
    int limit = 20,
    int offset = 0,
    String? query,
    String? tag,
    String? day,
    String? series,
    bool featured = false,
    bool unseen = false,
    int? before,
    String? text,
    String? nsfw,
    String? author,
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
      'before': ?before,
      'text': ?text,
      'nsfw': ?nsfw,
      if (author != null && author.isNotEmpty) 'author': author,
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
    final items = raw is List
        ? raw.whereType<Map<String, dynamic>>().map(MemePost.fromJson).toList()
        : const <MemePost>[];
    return (
      items: items,
      offset: (data['offset'] as num?)?.toInt() ?? offset,
      anchor: (data['anchor'] as num?)?.toInt(),
      more: data['more'] as bool? ?? items.length >= limit,
    );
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

  Future<List<Map<String, dynamic>>> getGalleryAuthors({
    String? query,
    String? nsfw,
  }) async {
    final data = await _getJson(
      '/api/authors',
      queryParameters: {'q': ?query, 'nsfw': ?nsfw},
    );
    final raw = data['authors'];
    return raw is List
        ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const [];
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

  Future<ChatGroupListing> getChatGroups() async {
    return ChatGroupListing.fromJson(await _chatJson('GET', '/chat/groups'));
  }

  Future<Map<String, dynamic>> getChatGroupMembers(
    int groupId, {
    bool manage = false,
    int page = 0,
    String query = '',
    String sort = 'online',
  }) => _getJson(
    '/api/chat/groups/$groupId/members',
    queryParameters: manage
        ? {
            'view': 'manage',
            'sort': sort == 'inactive' ? 'inactive' : 'online',
            'page': page,
            'q': query.trim(),
          }
        : null,
  );

  Future<void> renameChatGroup(int groupId, String name) async {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 20) {
      throw JinhuanApiException(message: '群名须为 1–20 个字符');
    }
    await _patchJson('/api/chat/groups/$groupId', {'name': clean});
  }

  Future<void> setChatGroupNotice(int groupId, String notice) async {
    final clean = notice.trim();
    if (clean.length > 1000) {
      throw JinhuanApiException(message: '群公告不能超过 1000 个字符');
    }
    await _putJson('/api/chat/groups/$groupId/notice', {'notice': clean});
  }

  Future<List<JinhuanUser>> searchChatUsers(String query) async {
    final clean = query.trim().replaceFirst(RegExp(r'^@'), '');
    if (clean.isEmpty) return const [];
    if (clean.length > 64) {
      throw const JinhuanApiException(message: '搜索词不能超过 64 个字符');
    }
    final data = await _getJson(
      '/api/chat/users',
      queryParameters: {'q': clean},
    );
    return (data['users'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(JinhuanUser.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> inviteChatGroupMembers(
    int groupId,
    Iterable<String> usernames,
  ) {
    final clean = usernames.map((name) => name.trim()).toSet().toList();
    if (clean.isEmpty ||
        clean.length > 20 ||
        clean.any(
          (name) =>
              name.isEmpty ||
              name.length > 64 ||
              RegExp(r'\s|[\x00-\x1f]').hasMatch(name),
        )) {
      throw const JinhuanApiException(message: '请选择 1–20 个有效账号');
    }
    return _postJson('/api/chat/groups/$groupId/members', {'usernames': clean});
  }

  Future<void> removeChatGroupMember(int groupId, int userId) {
    if (userId <= 0) throw const JinhuanApiException(message: '无效的群成员');
    return _deleteJson('/api/chat/groups/$groupId/members/$userId');
  }

  Future<void> setChatGroupApplyOpen(int groupId, bool open) async {
    await _putJson('/api/chat/groups/$groupId/apply', {'open': open});
  }

  Future<String?> setChatGroupAvatar(int groupId, String? uploadKey) async {
    final data = await _putJson('/api/chat/groups/$groupId/avatar', {
      'key': uploadKey,
    });
    final avatar = data['avatar'];
    if (avatar is String && avatar.isNotEmpty) return avatar;
    if (uploadKey == null && (avatar == null || avatar == '')) return null;
    throw const JinhuanApiException(message: '未收到更新后的群头像');
  }

  Future<Map<String, dynamic>> getChatGroupBots(int groupId) =>
      _getJson('/api/chat/groups/$groupId/bots');

  String _chatBotPath(int groupId, String id) {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id)) {
      throw const JinhuanApiException(message: '无效的机器人编号');
    }
    return '/api/chat/groups/$groupId/bots/$id';
  }

  Future<Map<String, dynamic>> saveChatGroupBot(
    int groupId, {
    String? botId,
    required String name,
    required String callback,
    required Map<String, String> descriptions,
    required bool galleryAccess,
    required String chatName,
  }) {
    final url = Uri.tryParse(callback);
    if (name.trim().isEmpty ||
        name.trim().length > 24 ||
        chatName.trim().length > 24 ||
        callback.length > 500 ||
        (callback.isNotEmpty &&
            (url == null ||
                url.scheme != 'https' ||
                url.host.isEmpty ||
                url.userInfo.isNotEmpty ||
                url.hasFragment))) {
      throw const JinhuanApiException(message: '请检查回调名称、聊天身份名和 HTTPS 地址');
    }
    final body = <String, dynamic>{
      'name': name.trim(),
      'callback_url': callback,
      'commands': descriptions.keys.toList(),
      'descriptions': descriptions,
      'gallery_access': galleryAccess,
      'chat_name': chatName.trim(),
    };
    return botId == null
        ? _postJson('/api/chat/groups/$groupId/bots', body)
        : _patchJson(_chatBotPath(groupId, botId), body);
  }

  Future<void> setChatGroupBotEnabled(
    int groupId,
    String botId,
    bool enabled,
  ) async {
    await _patchJson(_chatBotPath(groupId, botId), {'enabled': enabled});
  }

  Future<Map<String, dynamic>> rotateChatGroupBot(int groupId, String botId) =>
      _postJson('${_chatBotPath(groupId, botId)}/rotate', const {});

  Future<void> removeChatGroupBot(int groupId, String botId) =>
      _deleteJson(_chatBotPath(groupId, botId));

  Future<Map<String, dynamic>> getChatGroupBotDeliveries(
    int groupId,
    String botId,
  ) => _getJson('${_chatBotPath(groupId, botId)}/deliveries');

  Future<void> setChatGroupBotDoc(int groupId, String url) async {
    await _putJson('/api/chat/groups/$groupId/bots/doc', {'url': url});
  }

  Future<void> setChatGroupBotConversation(
    int groupId, {
    required int limit,
    required String marker,
    required String mode,
    required String ending,
  }) async {
    await _putJson('/api/chat/groups/$groupId/bots/conversation', {
      'round_limit': limit,
      'end_marker': marker,
      'end_mode': mode,
      'end_text': ending,
    });
  }

  Future<void> setChatGroupBotAppearance(
    int groupId, {
    required String nickname,
    required String title,
    required String bubble,
    required bool removeAvatar,
    List<int>? avatar,
    String? filename,
  }) async {
    final form = FormData.fromMap({
      'nickname': nickname,
      'title': title,
      'bubble': bubble,
      if (avatar != null)
        'avatar': MultipartFile.fromBytes(avatar, filename: filename),
      if (removeAvatar) 'remove_avatar': '1',
    });
    try {
      _unwrapJson(
        await _dio.put<dynamic>(
          '/api/chat/groups/$groupId/bots/appearance',
          data: form,
        ),
      );
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Future<Map<String, dynamic>> getChatGroupOutsiders(
    int groupId, {
    required String kind,
    int? before,
  }) => _getJson(
    '/api/chat/groups/$groupId/outside',
    queryParameters: {'view': 'membership', 'kind': kind, 'before': ?before},
  );

  Future<void> reviewChatGroupApplication(
    int groupId,
    int userId,
    bool accept,
  ) async {
    await _postJson('/api/chat/groups/$groupId/join-req/$userId', {
      'ok': accept,
    });
  }

  Future<Map<String, dynamic>> getChatGroupAnonymousIdentity(int groupId) =>
      _getJson('/api/chat/groups/$groupId/anon');

  Future<Map<String, dynamic>> setChatGroupAnonymousIdentity(
    int groupId,
    bool enabled,
  ) => _putJson('/api/chat/groups/$groupId/anon', {'enabled': enabled});

  Future<Map<String, dynamic>> unlockChatAnonymousTheme(
    int groupId,
    Object series,
  ) => _postJson('/api/chat/groups/$groupId/anon/unlock', {'series': series});

  Future<Map<String, dynamic>> drawChatAnonymousRole(
    int groupId, {
    Object? series,
  }) => _postJson('/api/chat/groups/$groupId/anon/draw', {'series': ?series});

  Future<Map<String, dynamic>> claimChatAnonymousRole(
    int groupId,
    String action,
  ) {
    if (!{'take', 'seize', 'skip'}.contains(action)) {
      throw const JinhuanApiException(message: '无效的角色操作');
    }
    return _postJson('/api/chat/groups/$groupId/anon/claim', {
      'action': action,
    });
  }

  Future<void> leaveChatGroup(int groupId, int currentUserId) =>
      _deleteJson('/api/chat/groups/$groupId/members/$currentUserId');

  Future<void> dissolveChatGroup(int groupId) =>
      _deleteJson('/api/chat/groups/$groupId');

  Future<void> _deleteJson(String path) async {
    try {
      _unwrapJson(await _dio.delete<dynamic>(path));
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Future<bool> chatAiSummaryAvailable() async =>
      (await _getJson('/api/ai/config'))['summary'] == true;

  Stream<String> streamAwayChatSummary(
    int groupId, {
    required CancelToken cancelToken,
  }) async* {
    try {
      final response = await _dio.post<ResponseBody>(
        '/api/ai/chat/$groupId/summary',
        data: {'mode': 'away', 'n': 500},
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 90),
        ),
      );
      final content = response.data;
      if ((response.statusCode ?? 500) >= 400) {
        String? message;
        if (content != null) {
          final errorText = StringBuffer();
          await for (final chunk in utf8.decoder.bind(content.stream)) {
            if (errorText.length + chunk.length > 16384) break;
            errorText.write(chunk);
          }
          final payload = errorText.toString();
          try {
            final error = jsonDecode(payload);
            if (error is Map && error['error'] is String) {
              message = error['error'] as String;
            }
          } on FormatException {
            /* HTTP status still explains non-JSON errors. */
          }
        }
        throw JinhuanApiException(
          message: message ?? '生成摘要失败（${response.statusCode}）',
          statusCode: response.statusCode,
        );
      }
      if (content == null) {
        throw const JinhuanApiException(message: '摘要响应中断，请重试');
      }
      final event = <String>[];
      var eventName = '', buffer = '';
      var frameLength = 0, outputLength = 0;
      const frameMax = 2 * 1024 * 1024;
      await for (final chunk in utf8.decoder.bind(content.stream)) {
        buffer += chunk;
        int end;
        while ((end = buffer.indexOf('\n')) >= 0) {
          if (end + frameLength > frameMax) {
            throw const JinhuanApiException(message: '摘要响应太长，已停止');
          }
          final line = buffer
              .substring(0, end)
              .replaceFirst(RegExp(r'\r$'), '');
          buffer = buffer.substring(end + 1);
          if (line.startsWith('event:')) {
            eventName = line.substring(6).trim();
          }
          if (line.startsWith('data:')) {
            final value = line.substring(5).trimLeft();
            event.add(value);
            frameLength += value.length;
          }
          if (line.isNotEmpty) continue;
          if (event.isNotEmpty) {
            final text = event.join('\n');
            if (text == '[DONE]') return;
            if (eventName != 'meta') {
              final value = jsonDecode(text);
              if (value is! Map || value['error'] != null) {
                throw const JinhuanApiException(message: '摘要生成中断，请重试');
              }
              final choices = value['choices'];
              final choice = choices is List ? choices.firstOrNull : null;
              final delta = choice is Map ? choice['delta'] : null;
              if ((delta is Map ? delta['content'] : null)
                  case final String part) {
                outputLength += part.length;
                if (outputLength > 20000) {
                  throw const JinhuanApiException(message: '摘要太长，已停止');
                }
                yield part;
              }
            }
          }
          event.clear();
          eventName = '';
          frameLength = 0;
        }
        if (buffer.length + frameLength > frameMax) {
          throw const JinhuanApiException(message: '摘要响应太长，已停止');
        }
      }
      throw const JinhuanApiException(message: '摘要响应中断，请重试');
    } on DioException catch (e) {
      throw _errorFromDio(e);
    } on FormatException {
      throw const JinhuanApiException(message: '摘要响应格式不正确，请重试');
    }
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

  /// Uses the same history-reader permissions and descending cursor as web chat.
  Future<ChatMessagesPage> searchGroupMessages(
    int groupId, {
    String query = '',
    String username = '',
    bool imagesOnly = false,
    int? before,
  }) async {
    if (groupId <= 0 ||
        groupId > 9007199254740991 ||
        (before != null && (before <= 0 || before > 9007199254740991))) {
      throw const JinhuanApiException(message: '群聊或消息编号无效');
    }
    final q = query.trim();
    final who = username.trim().replaceFirst(RegExp(r'^@'), '');
    if (q.length > 50 || who.length > 40) {
      throw const JinhuanApiException(message: '搜索内容最多 50 字，用户名最多 40 字');
    }
    if (q.isEmpty && who.isEmpty && !imagesOnly) {
      return const ChatMessagesPage(items: []);
    }
    final data = await _chatJson(
      'GET',
      '/chat/groups/$groupId/search',
      queryParameters: {
        'q': q,
        'user': who,
        if (imagesOnly) 'img': '1',
        'before': ?before,
      },
    );
    return ChatMessagesPage(
      items: ChatMessage.listFromJson(data['items']),
      more: data['more'] == true,
    );
  }

  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    final data = await _chatJson(
      'GET',
      '/chat/groups/$groupId/messages',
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

  Stream<ChatGroupListing> watchGroupsRealtime({required int userId}) async* {
    if (_chatSessionChanged) return;
    _chatInbox?.close();
    final connection = _chatInbox = ChatInboxConnection(
      uri: _chatSocketUri,
      headers: _chatSocketHeaders,
      userId: userId,
      onSessionChanged: _closeChatSession,
    );
    try {
      yield* connection.snapshots;
    } finally {
      connection.close();
      if (identical(_chatInbox, connection)) _chatInbox = null;
    }
  }

  void _closeChatSession() {
    _chatSessionChanged = true;
    _chatInbox?.close();
    _chatInbox = null;
  }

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
    await _chatJson(
      'POST',
      '/chat/groups/$groupId/read',
      body: {'id': messageId, 'reader_id': ?readerId},
    );
  }

  Future<ChatMessage?> sendGroupMessage(
    int groupId, {
    required String body,
    int? replyTo,
  }) async {
    final data = await _chatJson(
      'POST',
      '/chat/groups/$groupId/messages',
      body: {'body': body, 'reply_to': ?replyTo},
      commandType: _ChatCommand.send,
    );
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<ChatMessage?> sendGroupImageMessage(
    int groupId, {
    required List<int> bytes,
    required String filename,
    String body = '',
    int? replyTo,
    int? width,
    int? height,
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      'body': body,
      if (replyTo != null && replyTo > 0) 'reply_to': replyTo.toString(),
      if (width != null && width > 0) 'width': width.toString(),
      if (height != null && height > 0) 'height': height.toString(),
    });
    try {
      final res = await _dio.post<dynamic>(
        '/api/chat/groups/$groupId/messages',
        data: form,
      );
      final data = _unwrapJson(res);
      return data['message'] is Map<String, dynamic>
          ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
          : null;
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Future<void> toggleGroupPin(int groupId, bool pinned) async {
    await _putJson('/api/chat/groups/$groupId/pin', {'pinned': pinned});
  }

  Future<void> toggleGroupMute(int groupId, bool muted) async {
    await _putJson('/api/chat/groups/$groupId/mute', {'muted': muted});
  }

  Future<ChatMessage?> toggleMessageReaction(int msgId, String emoji) async {
    final data = await _chatJson(
      'POST',
      '/chat/messages/$msgId/reactions',
      body: {'emoji': emoji},
      commandType: _ChatCommand.mutation,
    );
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<ChatMessage?> addMessageBoost(int msgId, String text) async {
    final data = await _chatJson(
      'POST',
      '/chat/messages/$msgId/boosts',
      body: {'text': text},
      commandType: _ChatCommand.mutation,
    );
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<void> favoriteChatMessage(int msgId) async {
    await _postJson('/api/chat/messages/$msgId/favorite', const {});
  }

  Future<List<Map<String, dynamic>>> getChatFavorites() async {
    final favorites = <Map<String, dynamic>>[];
    String? cursor;
    do {
      final data = await _getJson(
        '/api/chat/favorites',
        queryParameters: cursor == null ? null : {'before': cursor},
      );
      final items = data['items'];
      if (items is List) {
        favorites.addAll(items.whereType<Map<String, dynamic>>());
      }
      cursor = data['next']?.toString();
    } while (cursor != null && cursor.isNotEmpty && favorites.length < 100);
    return favorites;
  }

  Future<List<MemeMediaItem>> getChatFavoriteMedia(int msgId) async {
    final data = await _getJson('/api/chat/favorites/$msgId/media');
    final media = data['media'];
    return media is List
        ? media
              .whereType<Map<String, dynamic>>()
              .map(MemeMediaItem.fromJson)
              .toList()
        : const [];
  }

  Future<void> removeChatFavorite(int msgId) async {
    await _deleteJson('/api/chat/favorites/$msgId');
  }

  Future<Map<String, dynamic>> getAbyssStatus() => _getJson('/api/chat/abyss');

  Future<Map<String, dynamic>> joinAbyss(int groupId) => _postJson(
    '/api/chat/groups/$groupId/join-req',
    {'adult_content_ack': true},
  );

  Future<Map<String, dynamic>> watchDuel(
    int groupId, {
    String? tableId,
    required int revision,
    required CancelToken cancelToken,
    String? epoch,
    int? after,
  }) => _getJson(
    '/api/chat/groups/$groupId/duels${tableId == null ? '' : '/$tableId'}',
    queryParameters: {'rev': revision, 'epoch': ?epoch, 'after': ?after},
    cancelToken: cancelToken,
  );

  Future<String> openChatDuelTable(int groupId) async {
    final response = await _postJson('/api/chat/groups/$groupId/duels', {
      'options': {'mode': 'landlord', 'size': 3},
    });
    final id = response['id'];
    if (id is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
      throw const JinhuanApiException(message: '牌桌编号无效，请刷新大厅');
    }
    return id;
  }

  Future<void> sendDuelCommand(
    int groupId,
    String tableId,
    Map<String, dynamic> body,
  ) async {
    await _postJson('/api/chat/groups/$groupId/duels/$tableId', body);
  }

  Future<void> recallGroupMessage(int msgId) async {
    await _chatJson(
      'DELETE',
      '/chat/messages/$msgId',
      commandType: _ChatCommand.mutation,
    );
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

  Future<void> markDmRead(int threadId, int messageId) async {
    await _putJson('/api/dm/threads/$threadId/read', {'through': messageId});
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

  Future<({bool all, Set<String> owned})> getCommunityBubbleRights() async {
    final data = await _getJson('/api/community-bubbles/owned');
    return (
      all: data['all'] == true,
      owned: (data['owned'] as List? ?? const []).whereType<String>().toSet(),
    );
  }

  Future<Object?> getStickerManifest(String file) async {
    try {
      final res = await _dio.get<String>(
        '/stickers/$file.json',
        options: Options(responseType: ResponseType.plain),
      );
      if (res.statusCode != 200) throw _errorFromResponse(res);
      return jsonDecode(res.data ?? '');
    } on DioException catch (error) {
      throw _errorFromDio(error);
    }
  }

  Future<Map<String, dynamic>> getChatAppearanceCatalog() async {
    final data = await _getJson('/api/me');
    return {
      for (final key in const [
        'emoji_groups',
        'official_titles',
        'guess_rewards',
        'luck_rewards',
        'rank_rewards',
        'activity_rewards',
        'farm_badges',
      ])
        if (data[key] is List) key: data[key],
    };
  }

  Future<String> getOutfitStyles(String file) => _getSkinText('/$file.css');

  Future<String> getTitleCollection() => _getSkinText('/title-collection.js');

  /// 读取完整社区装扮目录（含 `source` 哈希，用于增量热更新比对）。
  Future<({String source, List<CommunitySkinItem> skins})>
  getCommunitySkinsCatalog() async {
    final data = await _getJson('/api/community-skins');
    final source = (data['source'] ?? '').toString();
    Iterable<CommunitySkinItem> read(String key) sync* {
      if (data[key] case final List entries) {
        yield* entries.whereType<Map<String, dynamic>>().map(
          CommunitySkinItem.fromJson,
        );
      }
    }

    final skins = {for (final skin in read('entries')) skin.id: skin};
    for (final old in read('archived')) {
      final current = skins[old.id];
      if (current == null) {
        skins[old.id] = old;
      } else {
        final merged = {...current.components};
        for (final key in const [
          'bubble',
          'title',
          'badge',
          'reply',
          'frame',
        ]) {
          if (!merged.containsKey(key) && old.components[key] != null) {
            merged[key] = old.components[key]!;
          }
        }
        skins[old.id] = current.copyWith(components: merged);
      }
    }
    return (source: source, skins: skins.values.toList());
  }

  Future<List<CommunitySkinItem>> getCommunitySkins() async =>
      (await getCommunitySkinsCatalog()).skins;

  Future<Map<String, dynamic>> getCommunitySkinsStatus() =>
      getJson('/api/community-skins/status');

  Future<String> getCommunitySkinCss(String id, String kind, String hash) =>
      SkinCssCache.getImmutable(
        'cskin_${id}_${kind}_$hash',
        () => getText('/api/community-skins/css/$id/$kind/$hash'),
      );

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
      if (start < 0) continue;
      // 匹配与起始花括号成对的闭合位置，避免文件后续新增导出对象时截断失败。
      final end = _matchBalancedBrace(source, start);
      if (end <= start) continue;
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

  static int _matchBalancedBrace(String source, int openIndex) {
    var depth = 0;
    String? quote;
    for (var i = openIndex; i < source.length; i++) {
      final c = source[i];
      if (c == '\\') {
        i++;
      } else if (quote != null) {
        if (c == quote) quote = null;
      } else if (c == '"' || c == "'") {
        quote = c;
      } else if (c == '{') {
        depth++;
      } else if (c == '}') {
        if (--depth == 0) return i;
      }
    }
    return -1;
  }

  Future<String> _getSkinText(String path) =>
      SkinCssCache.getStaleWhileRevalidate(
        'static_${serverOrigin}_$path',
        () => getText(path),
      );

  // ==================== 通用公开 HTTP 请求方法 ====================

  /// 发起 GET 请求并解包 JSON 响应。
  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) => _getJson(
    path,
    queryParameters: queryParameters,
    cancelToken: cancelToken,
  );

  /// 发起 POST JSON 请求并解包响应。
  Future<Map<String, dynamic>> postJson(
    String path, [
    Map<String, dynamic> body = const {},
  ]) => _postJson(path, body);

  /// 发起 PUT JSON 请求并解包响应。
  Future<Map<String, dynamic>> putJson(
    String path, [
    Map<String, dynamic> body = const {},
  ]) => _putJson(path, body);

  /// 发起 PATCH JSON 请求并解包响应。
  Future<Map<String, dynamic>> patchJson(
    String path, [
    Map<String, dynamic> body = const {},
  ]) => _patchJson(path, body);

  /// 发起 DELETE 请求并解包 JSON 响应。
  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final res = await _dio.delete<dynamic>(
        path,
        data: body,
        queryParameters: queryParameters,
      );
      return _unwrapJson(res);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  /// 发起 Multipart 表单上传并解包 JSON 响应。
  Future<Map<String, dynamic>> postMultipart(
    String path,
    FormData formData,
  ) async {
    try {
      final res = await _dio.post<dynamic>(path, data: formData);
      return _unwrapJson(res);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  /// 发起 GET 纯文本请求（用于拉取 CSS/静态脚本等文本资源）。
  Future<String> getText(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final res = await _dio.get<String>(
        path,
        queryParameters: queryParameters,
        options: Options(responseType: ResponseType.plain),
      );
      if ((res.statusCode ?? 500) >= 400 || res.data == null) {
        throw _errorFromResponse(res);
      }
      return res.data!;
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  // ==================== HTTP Helpers ====================

  Future<Map<String, dynamic>> _chatJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    _ChatCommand? commandType,
  }) async {
    const sessionChanged = JinhuanApiException(
      message: '群聊登录状态已变化，请重新登录',
      statusCode: 401,
      code: 'chat_rpc_session_changed',
    );
    if (_chatSessionChanged) throw sessionChanged;

    final inbox = _chatInbox;
    String? command;
    var replay = false;
    if (inbox != null && inbox.acceptsRequests) {
      final rpcPath = queryParameters == null
          ? path
          : Uri(
              path: path,
              queryParameters: queryParameters.map(
                (key, value) => MapEntry(key, value.toString()),
              ),
            ).toString();
      if (commandType != null) {
        command = _chatCommandId();
        if (commandType == _ChatCommand.send) {
          body = {...?body, 'command_id': command};
        }
      }
      try {
        final result = await inbox.request(
          method,
          rpcPath,
          body: body,
          command: command,
        );
        if (_chatSessionChanged) throw sessionChanged;
        final data = result.data;
        final code = data is Map<String, dynamic> ? data['code'] : null;
        final useHttp =
            method == 'GET' &&
            (code == 'chat_rpc_response_too_large' ||
                code == 'chat_rpc_group_list_changed');
        if (!useHttp) {
          return _unwrapJson(
            Response<dynamic>(
              requestOptions: RequestOptions(path: path),
              statusCode: result.status,
              data: data,
            ),
          );
        }
      } on ChatRpcFallback catch (error) {
        if (_chatSessionChanged) throw sessionChanged;
        replay = command != null && error.dispatched;
      }
    }
    try {
      final response = await _dio.request<dynamic>(
        replay ? '/api/chat-rpc/v1' : '/api$path',
        queryParameters: replay ? {'path': path} : queryParameters,
        data: body,
        options: Options(
          method: method,
          headers: {
            if (command != null) ...{
              'X-Jinhuan-Chat-Command': command,
              'X-Jinhuan-Chat-User': inbox!.userId.toString(),
            },
          },
          validateStatus: replay ? (status) => status != null : null,
        ),
      );
      if (_chatSessionChanged) throw sessionChanged;
      if (replay && response.headers.value('x-jinhuan-chat-replay') != '1') {
        throw const JinhuanApiException(message: '操作结果还未确认，请刷新群聊确认');
      }
      return _unwrapJson(response);
    } on DioException catch (error) {
      if (_chatSessionChanged) throw sessionChanged;
      if (replay && error.response == null) {
        throw const JinhuanApiException(message: '操作结果还未确认，请刷新群聊确认');
      }
      throw _errorFromDio(error);
    }
  }

  static final _commandRandom = Random.secure();

  static String newRequestId() {
    final hex = List.generate(
      32,
      (_) => _commandRandom.nextInt(16).toRadixString(16),
    ).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-a${hex.substring(17, 20)}-${hex.substring(20)}';
  }

  String _chatCommandId() =>
      base64Url.encode(List.generate(18, (_) => _commandRandom.nextInt(256)));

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

enum _ChatCommand { send, mutation }

final chatAppearanceCatalogProvider = FutureProvider(
  (ref) => ref.watch(jinhuanApiClientProvider).getChatAppearanceCatalog(),
);

final jinhuanApiClientProvider = Provider<JinhuanApiClient>((ref) {
  final config = ref.watch(
    appPreferencesProvider.select(
      (prefs) => (url: prefs.mainServerUrl, cookie: prefs.sessionCookie),
    ),
  );
  final api = JinhuanApiClient(
    baseUrl: config.url,
    sessionCookie: config.cookie,
  );
  ref.onDispose(api._closeChatSession);
  return api;
});
