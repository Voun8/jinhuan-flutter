import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/app_preferences.dart';
import '../../data/repositories/session_repository.dart';

const _jhBiliOrigin = 'https://jh-bili.cc.cd';
const _browserUa =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

class JhBiliException implements Exception {
  const JhBiliException(this.message, {this.unauthorized = false});

  final String message;
  final bool unauthorized;

  @override
  String toString() => message;
}

class JhBiliBrowserRequiredException extends JhBiliException {
  const JhBiliBrowserRequiredException(this.browserUrl)
    : super('该历史链接需跳转系统浏览器打开下载');

  final String browserUrl;
}

class BiliInputTarget {
  const BiliInputTarget({
    required this.type,
    required this.id,
    required this.label,
    this.isSeason = false,
  });

  /// `'bvid'` | `'course'` | `'b23tv'`
  final String type;
  final String id;
  final String label;
  final bool isSeason;

  static final _bvidRe = RegExp(r'(BV[A-Za-z0-9]{10})');
  static final _epRe = RegExp(r'(?:^|/|play/)(ep[1-9]\d*)(?=$|[/?&#\s])', caseSensitive: false);
  static final _ssRe = RegExp(r'(?:^|/|play/)(ss[1-9]\d*)(?=$|[/?&#\s])', caseSensitive: false);
  static final _b23Re = RegExp(
    r'https?://b23\.tv/([A-Za-z0-9_-]{1,64})',
    caseSensitive: false,
  );
  static final _avRe = RegExp(r'(?:^|/video/)(av[1-9]\d*)(?=$|[/?&#\s])', caseSensitive: false);

  /// Parses raw BV/ep/ss IDs, full bilibili.com URLs, or pasted share text containing b23.tv links.
  static ({BiliInputTarget? target, String? error}) parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return (target: null, error: null);

    final b23 = _b23Re.firstMatch(text);
    if (b23 != null) {
      final code = b23.group(1)!;
      return (
        target: BiliInputTarget(
          type: 'b23tv',
          id: code,
          label: 'b23.tv 短链 ($code)',
        ),
        error: null,
      );
    }

    final ep = _epRe.firstMatch(text);
    if (ep != null) {
      final id = ep.group(1)!.toLowerCase();
      return (
        target: BiliInputTarget(
          type: 'course',
          id: id,
          label: '课程单集 ($id)',
        ),
        error: null,
      );
    }

    final ss = _ssRe.firstMatch(text);
    if (ss != null) {
      final id = ss.group(1)!.toLowerCase();
      return (
        target: BiliInputTarget(
          type: 'course',
          id: id,
          label: '整套课程 ($id)',
          isSeason: true,
        ),
        error: null,
      );
    }

    final bv = _bvidRe.firstMatch(text);
    if (bv != null) {
      final id = bv.group(1)!;
      return (
        target: BiliInputTarget(
          type: 'bvid',
          id: id,
          label: '视频 ($id)',
        ),
        error: null,
      );
    }

    if (_avRe.hasMatch(text)) {
      return (target: null, error: '暂不支持 av 号，请粘贴 BV 号或视频分享链接');
    }

    return (
      target: null,
      error: '无法识别链接，支持 BV 号、课程 ep/ss 或 b23.tv 短链接',
    );
  }
}

String normalizeBiliImageUrl(String raw, {bool thumbnail = false}) {
  final s = raw.trim();
  if (s.isEmpty) return '';
  final https = s.startsWith('//')
      ? 'https:$s'
      : s.startsWith('http://')
      ? 'https://${s.substring(7)}'
      : s;
  if (thumbnail &&
      !https.contains('@') &&
      RegExp(r'\.(jpe?g|png)$', caseSensitive: false).hasMatch(https)) {
    return '$https@960w.webp';
  }
  return https;
}

class BiliMediaItem {
  const BiliMediaItem({
    required this.type,
    required this.id,
    required this.title,
    required this.thumbnail,
    this.duration,
  });

  final String type; // 'bvid' | 'course'
  final String id;
  final String title;
  final String thumbnail;
  final int? duration;

  String get originalThumbnail => normalizeBiliImageUrl(thumbnail);

  String get formattedThumbnail =>
      normalizeBiliImageUrl(thumbnail, thumbnail: true);

  factory BiliMediaItem.fromJson(Map<String, dynamic> json) {
    return BiliMediaItem(
      type: (json['type'] ?? 'bvid').toString(),
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '未命名视频').toString(),
      thumbnail: (json['thumbnail'] ?? '').toString(),
      duration: (json['duration'] as num?)?.toInt(),
    );
  }
}

class BiliCourseInfo {
  const BiliCourseInfo({
    required this.id,
    required this.title,
    required this.thumbnail,
  });

  final String id;
  final String title;
  final String thumbnail;

  factory BiliCourseInfo.fromJson(Map<String, dynamic> json) {
    return BiliCourseInfo(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '课程').toString(),
      thumbnail: (json['thumbnail'] ?? '').toString(),
    );
  }
}

class BiliLookupResult {
  const BiliLookupResult({
    required this.mode,
    this.singleItem,
    this.course,
    this.episodes = const [],
  });

  final String mode; // 'single' | 'multi'
  final BiliMediaItem? singleItem;
  final BiliCourseInfo? course;
  final List<BiliMediaItem> episodes;

  bool get isMulti => mode == 'multi';

  factory BiliLookupResult.fromJson(Map<String, dynamic> json) {
    final mode = (json['mode'] ?? 'single').toString();
    if (mode == 'multi') {
      final rawEps = json['episodes'];
      return BiliLookupResult(
        mode: 'multi',
        course: json['course'] is Map<String, dynamic>
            ? BiliCourseInfo.fromJson(json['course'] as Map<String, dynamic>)
            : null,
        episodes: rawEps is List
            ? rawEps
                  .whereType<Map<String, dynamic>>()
                  .map(BiliMediaItem.fromJson)
                  .toList()
            : const [],
      );
    }
    return BiliLookupResult(
      mode: 'single',
      singleItem: json['item'] is Map<String, dynamic>
          ? BiliMediaItem.fromJson(json['item'] as Map<String, dynamic>)
          : null,
    );
  }
}

class BiliJob {
  const BiliJob({
    required this.jobId,
    required this.mediaType,
    required this.mediaId,
    required this.title,
    required this.thumbnail,
    this.duration,
    required this.status,
    this.jobsAhead = 0,
    this.processedBytes,
    this.totalBytes,
    this.progressPercent,
    this.retryCount = 0,
    this.url,
    this.expiresAt,
    this.error,
    this.cached = false,
    this.deduplicated = false,
  });

  final String jobId;
  final String mediaType;
  final String mediaId;
  final String title;
  final String thumbnail;
  final int? duration;
  final String status;
  final int jobsAhead;
  final int? processedBytes;
  final int? totalBytes;
  final double? progressPercent;
  final int retryCount;
  final String? url;
  final DateTime? expiresAt;
  final String? error;
  final bool cached;
  final bool deduplicated;

  bool get isActive =>
      status == 'queued' ||
      status == 'downloading' ||
      status == 'muxing' ||
      status == 'uploading';

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed' || status == 'cancelled';

  BiliJob copyWith({String? thumbnail}) => BiliJob(
    jobId: jobId,
    mediaType: mediaType,
    mediaId: mediaId,
    title: title,
    thumbnail: thumbnail ?? this.thumbnail,
    duration: duration,
    status: status,
    jobsAhead: jobsAhead,
    processedBytes: processedBytes,
    totalBytes: totalBytes,
    progressPercent: progressPercent,
    retryCount: retryCount,
    url: url,
    expiresAt: expiresAt,
    error: error,
    cached: cached,
    deduplicated: deduplicated,
  );

  /// Returns `true` when the completed job was uploaded to a legacy web-only
  /// host (such as Cloudflare Turnstile-gated `storage.to`) that has no raw
  /// MP4 stream and requires the user to complete verification in a browser.
  bool get isWebGateHost {
    final raw = url?.trim();
    if (raw == null || raw.isEmpty) return false;
    final host = Uri.tryParse(raw)?.host.toLowerCase() ?? '';
    return host == 'storage.to' || host.endsWith('.storage.to');
  }

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !expiresAt!.isAfter(now);

  String get statusLabel => switch (status) {
    'queued' => '排队中',
    'downloading' => '下载中',
    'muxing' => '合成处理中',
    'uploading' => retryCount > 0 ? '上传中 (重试 $retryCount)' : '上传中',
    'completed' => '已完成',
    'cancelled' => '已取消',
    'failed' => '下载失败',
    _ => status,
  };

  factory BiliJob.fromJson(Map<String, dynamic> json) {
    final expRaw = json['expiresAt']?.toString();
    return BiliJob(
      jobId: (json['jobId'] ?? json['id'] ?? '').toString(),
      mediaType: (json['mediaType'] ?? 'bvid').toString(),
      mediaId: (json['mediaId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      thumbnail: (json['thumbnail'] ?? '').toString(),
      duration: (json['duration'] as num?)?.toInt(),
      status: (json['status'] ?? 'queued').toString(),
      jobsAhead: (json['jobsAhead'] as num?)?.toInt() ?? 0,
      processedBytes: (json['processedBytes'] as num?)?.toInt(),
      totalBytes: (json['totalBytes'] as num?)?.toInt(),
      progressPercent: (json['progressPercent'] as num?)?.toDouble(),
      retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
      url: json['url']?.toString(),
      expiresAt: expRaw != null && expRaw.isNotEmpty
          ? DateTime.tryParse(expRaw)
          : null,
      error: json['error']?.toString(),
      cached: json['cached'] == true,
      deduplicated: json['deduplicated'] == true,
    );
  }
}

class BiliHistoryEntry {
  const BiliHistoryEntry({
    required this.id,
    this.requestedAt,
    this.reusedCache = false,
    required this.downloaderName,
    this.downloaderImage,
    required this.job,
  });

  final String id;
  final DateTime? requestedAt;
  final bool reusedCache;
  final String downloaderName;
  final String? downloaderImage;
  final BiliJob job;

  BiliHistoryEntry copyWith({BiliJob? job}) => BiliHistoryEntry(
    id: id,
    requestedAt: requestedAt,
    reusedCache: reusedCache,
    downloaderName: downloaderName,
    downloaderImage: downloaderImage,
    job: job ?? this.job,
  );

  factory BiliHistoryEntry.fromJson(Map<String, dynamic> json) {
    final reqRaw = json['requestedAt']?.toString();
    return BiliHistoryEntry(
      id: (json['id'] ?? '').toString(),
      requestedAt: reqRaw != null ? DateTime.tryParse(reqRaw) : null,
      reusedCache: json['reusedCache'] == true,
      downloaderName: (json['downloaderName'] ?? '尽欢用户').toString(),
      downloaderImage: json['downloaderImage']?.toString(),
      job: BiliJob.fromJson(
        json['job'] is Map<String, dynamic>
            ? json['job'] as Map<String, dynamic>
            : const {},
      ),
    );
  }
}

class BiliHistoryPage {
  const BiliHistoryPage({
    required this.scope,
    required this.items,
    this.page = 1,
    this.pageSize = 10,
    this.total = 0,
    this.totalPages = 1,
  });

  final String scope;
  final List<BiliHistoryEntry> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory BiliHistoryPage.fromJson(Map<String, dynamic> json) {
    final rawList = json['history'];
    final pag = json['pagination'] is Map<String, dynamic>
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return BiliHistoryPage(
      scope: (json['scope'] ?? 'me').toString(),
      items: rawList is List
          ? rawList
                .whereType<Map<String, dynamic>>()
                .map(BiliHistoryEntry.fromJson)
                .toList()
          : const [],
      page: (pag['page'] as num?)?.toInt() ?? 1,
      pageSize: (pag['pageSize'] as num?)?.toInt() ?? 10,
      total: (pag['total'] as num?)?.toInt() ?? 0,
      totalPages: (pag['totalPages'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Extracts `req` and `csrf` hidden inputs from Jinhuan's `/oauth/authorize` consent HTML.
({String req, String csrf})? parseJinhuanOAuthConsentHtml(String html) {
  String? findInput(String name) {
    final forward = RegExp(
      'name=["\']$name["\'][^>]*value=["\']([^"\']+)["\']',
      caseSensitive: false,
    ).firstMatch(html);
    if (forward != null) return forward.group(1);
    final reverse = RegExp(
      'value=["\']([^"\']+)["\'][^>]*name=["\']$name["\']',
      caseSensitive: false,
    ).firstMatch(html);
    return reverse?.group(1);
  }

  final req = findInput('req');
  final csrf = findInput('csrf');
  if (req != null && req.isNotEmpty && csrf != null && csrf.isNotEmpty) {
    return (req: req, csrf: csrf);
  }
  return null;
}

class JhBiliApiClient {
  JhBiliApiClient({
    required this.jinhuanOrigin,
    required this.jinhuanSessionCookie,
    required this.userId,
    Dio? dio,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 25),
               sendTimeout: const Duration(seconds: 15),
               validateStatus: (status) => status != null && status < 500,
               headers: {'User-Agent': _browserUa},
             ),
           );

  final String jinhuanOrigin;
  final String? jinhuanSessionCookie;
  final int userId;
  final Dio _dio;

  String? _biliCookie;
  Future<void>? _authenticating;

  String get _prefsKey => 'jh_bili_session_u$userId';

  String? get _formattedJinhuanCookie {
    final c = jinhuanSessionCookie?.trim();
    if (c == null || c.isEmpty) return null;
    return c.contains('=') ? c : 'sid=$c';
  }

  Future<void> _loadSavedCookie() async {
    if (_biliCookie != null) return;
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (saved != null && saved.isNotEmpty) {
      _biliCookie = saved;
    }
  }

  Future<void> _saveCookie(String cookie) async {
    _biliCookie = cookie;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, cookie);
  }

  Future<void> clearSession() async {
    _biliCookie = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  static Map<String, String> _parseSetCookies(List<String>? rawHeaders) {
    final map = <String, String>{};
    if (rawHeaders == null) return map;
    for (final header in rawHeaders) {
      final pair = header.split(';').first.trim();
      final eq = pair.indexOf('=');
      if (eq > 0) {
        final k = pair.substring(0, eq).trim();
        final v = pair.substring(eq + 1).trim();
        if (v.isNotEmpty && v != 'deleted') {
          map[k] = v;
        }
      }
    }
    return map;
  }

  static String _formatCookieMap(Map<String, String> cookies) =>
      cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

  /// Performs a zero-WebView OAuth 2.0 + PKCE single sign-on against `jh-bili.cc.cd`
  /// using the user's already-authenticated `52dmeme.com` `sid` session cookie!
  Future<void> ensureAuthenticated({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      await _loadSavedCookie();
      if (_biliCookie != null && _biliCookie!.isNotEmpty) return;
    }
    if (_authenticating != null) {
      return _authenticating!;
    }
    final future = _performSilentOAuth();
    _authenticating = future;
    try {
      await future;
    } finally {
      if (identical(_authenticating, future)) {
        _authenticating = null;
      }
    }
  }

  Future<void> _performSilentOAuth() async {
    final sidHeader = _formattedJinhuanCookie;
    if (sidHeader == null) {
      throw const JhBiliException('请先在「我的」登录尽欢账号', unauthorized: true);
    }

    // 1. Initiate Better Auth social sign-in on jh-bili.cc.cd
    final initRes = await _dio.post<dynamic>(
      '$_jhBiliOrigin/api/auth/sign-in/social',
      data: const {
        'provider': 'jinhuan',
        'callbackURL': '/',
        'errorCallbackURL': '/login',
        'disableRedirect': true,
      },
      options: Options(
        headers: {
          'Content-Type': 'application/json',
          'Origin': _jhBiliOrigin,
        },
      ),
    );
    if ((initRes.statusCode ?? 500) >= 400 || initRes.data is! Map) {
      throw const JhBiliException('无法发起尽欢授权连接，请稍后重试');
    }
    final authUrl = (initRes.data as Map)['url']?.toString();
    if (authUrl == null || authUrl.isEmpty) {
      throw const JhBiliException('未获取到授权地址');
    }
    final biliCookies = _parseSetCookies(initRes.headers.map['set-cookie']);

    // 2. Hit 52dmeme.com /oauth/authorize carrying our existing `sid` cookie
    var authRes = await _dio.get<String>(
      authUrl,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 500,
        headers: {'Cookie': sidHeader},
      ),
    );

    String? callbackLocation = authRes.headers.value('location');

    // Follow internal `/oauth/authorize?req=...` redirect if any
    if (callbackLocation != null &&
        callbackLocation.startsWith('/oauth/authorize')) {
      authRes = await _dio.get<String>(
        '$jinhuanOrigin$callbackLocation',
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (s) => s != null && s < 500,
          headers: {'Cookie': sidHeader},
        ),
      );
      callbackLocation = authRes.headers.value('location');
    }

    // If redirected to /login, our Jinhuan sid expired
    if (callbackLocation != null && callbackLocation.startsWith('/login')) {
      throw const JhBiliException(
        '尽欢登录状态已过期，请在「我的」重新登录',
        unauthorized: true,
      );
    }

    // First-time authorization: parse consent form and approve automatically
    if (callbackLocation == null && authRes.statusCode == 200) {
      final html = authRes.data ?? '';
      final tokens = parseJinhuanOAuthConsentHtml(html);
      if (tokens == null) {
        final errMatch = RegExp(
          r'<p class="oauth-muted">([^<]+)</p>',
        ).firstMatch(html);
        throw JhBiliException(errMatch?.group(1) ?? '无法完成尽欢账号授权');
      }
      final consentRes = await _dio.post<String>(
        '$jinhuanOrigin/oauth/authorize',
        data: {
          'req': tokens.req,
          'csrf': tokens.csrf,
          'decision': 'allow',
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (s) => s != null && s < 500,
          headers: {
            'Cookie': sidHeader,
            'Origin': jinhuanOrigin,
          },
        ),
      );
      callbackLocation = consentRes.headers.value('location');
      if (callbackLocation == null) {
        final errMatch = RegExp(
          r'<p class="oauth-muted">([^<]+)</p>',
        ).firstMatch(consentRes.data ?? '');
        throw JhBiliException(errMatch?.group(1) ?? '尽欢账号授权未通过');
      }
    } else if (callbackLocation == null) {
      final errMatch = RegExp(
        r'<p class="oauth-muted">([^<]+)</p>',
      ).firstMatch(authRes.data ?? '');
      throw JhBiliException(errMatch?.group(1) ?? '尽欢授权请求失败');
    }

    // 3. Complete callback on jh-bili.cc.cd to receive session_token cookie
    final resolvedCallback = callbackLocation.startsWith('http')
        ? callbackLocation
        : '$_jhBiliOrigin$callbackLocation';
    if (Uri.tryParse(resolvedCallback)?.queryParameters['error']
        case final String err when err.isNotEmpty) {
      throw JhBiliException('授权被拒绝 ($err)');
    }

    final cbRes = await _dio.get<String>(
      resolvedCallback,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 500,
        headers: {
          if (biliCookies.isNotEmpty) 'Cookie': _formatCookieMap(biliCookies),
        },
      ),
    );
    biliCookies.addAll(_parseSetCookies(cbRes.headers.map['set-cookie']));

    final hasSession = biliCookies.keys.any((k) => k.contains('session_token'));
    if (!hasSession) {
      throw const JhBiliException('未获取到下载服务会话凭证，请稍后重试');
    }
    await _saveCookie(_formatCookieMap(biliCookies));
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
  }) async {
    await ensureAuthenticated();
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await _dio.request<dynamic>(
          '$_jhBiliOrigin$path',
          queryParameters: query,
          data: body,
          options: Options(
            method: method,
            headers: {
              'Cookie': ?_biliCookie,
              if (method != 'GET') 'Origin': _jhBiliOrigin,
              if (body != null) 'Content-Type': 'application/json',
            },
          ),
        );
        if (res.statusCode == 401 && attempt == 0) {
          await clearSession();
          await ensureAuthenticated(forceRefresh: true);
          continue;
        }
        final status = res.statusCode ?? 500;
        final data = res.data is Map<String, dynamic>
            ? res.data as Map<String, dynamic>
            : const <String, dynamic>{};
        if (status >= 400) {
          throw JhBiliException(
            (data['error'] ?? '请求失败 ($status)').toString(),
            unauthorized: status == 401,
          );
        }
        return data;
      } on DioException catch (e) {
        throw JhBiliException('网络连接异常：${e.message ?? '请稍后重试'}');
      }
    }
    throw const JhBiliException('登录授权已失效，请重试', unauthorized: true);
  }

  Future<BiliLookupResult> lookupVideo({
    required String type,
    required String id,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/video',
      query: {'type': type, 'id': id},
    );
    return BiliLookupResult.fromJson(data);
  }

  Future<BiliJob> createJob(BiliMediaItem item) async {
    final data = await _requestJson(
      'POST',
      '/api/jobs',
      body: {
        'type': item.type,
        'id': item.id,
        'title': item.title,
        'thumbnail': item.thumbnail,
        'duration': ?item.duration,
      },
    );
    final raw = data['job'];
    if (raw is! Map<String, dynamic>) {
      throw const JhBiliException('未返回下载任务信息');
    }
    return BiliJob.fromJson(raw);
  }

  Future<BiliJob> getJob(String jobId) async {
    final data = await _requestJson('GET', '/api/jobs/$jobId');
    final raw = data['job'];
    if (raw is! Map<String, dynamic>) {
      throw const JhBiliException('无法读取任务状态');
    }
    return BiliJob.fromJson(raw);
  }

  Future<BiliHistoryPage> getHistory({
    String scope = 'me',
    int page = 1,
    int pageSize = 10,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/history',
      query: {'scope': scope, 'page': page, 'pageSize': pageSize},
    );
    final parsed = BiliHistoryPage.fromJson(data);
    return _hydrateCachedThumbnails(parsed);
  }

  static const _thumbPrefsPrefix = 'jh_bili_thumb_v1_';

  Future<BiliHistoryPage> _hydrateCachedThumbnails(BiliHistoryPage page) async {
    final hasEmpty = page.items.any((e) => e.job.thumbnail.trim().isEmpty);
    if (!hasEmpty) return page;
    final prefs = await SharedPreferences.getInstance();
    final updated = page.items.map((entry) {
      if (entry.job.thumbnail.trim().isNotEmpty) return entry;
      final key = '$_thumbPrefsPrefix${entry.job.mediaType}:${entry.job.mediaId}';
      final cached = prefs.getString(key);
      if (cached != null && cached.isNotEmpty) {
        return entry.copyWith(job: entry.job.copyWith(thumbnail: cached));
      }
      return entry;
    }).toList();
    return BiliHistoryPage(
      scope: page.scope,
      items: updated,
      page: page.page,
      pageSize: page.pageSize,
      total: page.total,
      totalPages: page.totalPages,
    );
  }

  /// Fetches and caches missing cover URLs for history entries whose `thumbnail`
  /// was recorded as empty `""` by `jh-bili.cc.cd`.
  Future<Map<String, String>> fetchMissingThumbnails(
    Iterable<BiliJob> jobs,
  ) async {
    final resolved = <String, String>{};
    final prefs = await SharedPreferences.getInstance();
    final seen = <String>{};

    for (final job in jobs) {
      if (job.thumbnail.trim().isNotEmpty || job.mediaId.trim().isEmpty) {
        continue;
      }
      final mediaKey = '${job.mediaType}:${job.mediaId}';
      if (!seen.add(mediaKey)) continue;

      final prefsKey = '$_thumbPrefsPrefix$mediaKey';
      final cached = prefs.getString(prefsKey);
      if (cached != null && cached.isNotEmpty) {
        resolved[mediaKey] = cached;
        continue;
      }

      try {
        final lookup = await lookupVideo(type: job.mediaType, id: job.mediaId);
        final thumb =
            lookup.singleItem?.thumbnail ??
            lookup.course?.thumbnail ??
            (lookup.episodes.isNotEmpty ? lookup.episodes.first.thumbnail : '');
        final normalized = normalizeBiliImageUrl(thumb);
        if (normalized.isNotEmpty) {
          resolved[mediaKey] = normalized;
          await prefs.setString(prefsKey, normalized);
        }
      } catch (_) {
        // Ignore individual lookup failures gracefully.
      }
    }
    return resolved;
  }

  /// Resolves `filebin.net/<bin>/<file>.mp4` (or any redirect wrapper) directly
  /// to the underlying signed S3 MP4 stream URL without hitting `filebin.net`'s
  /// HTML `"Please read / Proceed to download"` interstitial gate.
  ///
  /// Returns `(url, isDirectMedia)` where `isDirectMedia` is `false` if the
  /// host is an interactive web page (e.g. legacy Cloudflare-gated `storage.to`)
  /// that must be opened in an external browser rather than `AVPlayer`/`Dio`.
  Future<({String url, bool isDirectMedia})> resolveVideoStream(
    String rawUrl,
  ) async {
    final trimmed = rawUrl.trim();
    if (kIsWeb || trimmed.isEmpty) {
      return (url: trimmed, isDirectMedia: false);
    }

    var current = trimmed;
    final hopCookies = <String, String>{};
    var retriedCookieGate = false;

    for (var hop = 0; hop < 5; hop++) {
      final uri = Uri.tryParse(current);
      if (uri == null) break;

      final host = uri.host.toLowerCase();
      // Signed S3 storage URLs are already direct media streams (no cookies needed)
      if (uri.queryParameters.containsKey('X-Amz-Signature') ||
          host.startsWith('storage.filebin.') ||
          host.contains('.s3.') ||
          host.contains('r2.cloudflarestorage.com')) {
        return (url: current, isDirectMedia: true);
      }

      // Pre-seed filebin.net's interstitial acknowledgement cookie so hop 1
      // immediately receives `302 Found -> https://storage.filebin.net/...`.
      if ((host == 'filebin.net' || host.endsWith('.filebin.net')) &&
          !host.startsWith('storage.')) {
        hopCookies.putIfAbsent('verified', () => '2024-05-24');
      }

      try {
        final res = await _dio.get<ResponseBody>(
          current,
          options: Options(
            responseType: ResponseType.stream,
            followRedirects: false,
            validateStatus: (s) => s != null && s < 500,
            headers: {
              'Accept': 'video/mp4,video/*;q=0.9,*/*;q=0.8',
              'Range': 'bytes=0-1',
              if (hopCookies.isNotEmpty) 'Cookie': _formatCookieMap(hopCookies),
            },
          ),
        );
        // Immediately close opened stream body so socket isn't held
        await res.data?.stream.listen((_) {}).cancel();

        final newCookies = _parseSetCookies(res.headers.map['set-cookie']);
        if (newCookies.isNotEmpty) {
          hopCookies.addAll(newCookies);
        }

        final status = res.statusCode ?? 0;
        if (status >= 300 && status < 400) {
          final loc = res.headers.value('location');
          if (loc != null && loc.isNotEmpty) {
            current = uri.resolve(loc).toString();
            continue;
          }
        }

        if (status == 404 || status == 410) {
          throw const JhBiliException('云端缓存文件已过期或被清理，请重新提交解析');
        }

        final contentType = (res.headers.value('content-type') ?? '')
            .toLowerCase();

        // If filebin rotated its `verified` cookie date and returned an HTML
        // interstitial alongside a fresh `Set-Cookie`, retry once with it.
        if (status == 200 &&
            contentType.contains('text/html') &&
            newCookies.isNotEmpty &&
            !retriedCookieGate) {
          retriedCookieGate = true;
          continue;
        }

        // Direct video / binary stream confirmed
        if ((status == 200 || status == 206) &&
            !contentType.contains('text/html')) {
          return (url: current, isDirectMedia: true);
        }

        // Interactive web page or anti-bot challenge (e.g. legacy storage.to)
        if (status == 403 || contentType.contains('text/html')) {
          return (url: current, isDirectMedia: false);
        }

        return (url: current, isDirectMedia: true);
      } on JhBiliException {
        rethrow;
      } catch (_) {
        return (url: current, isDirectMedia: true);
      }
    }

    final finalUri = Uri.tryParse(current);
    final isS3 =
        finalUri != null &&
        (finalUri.queryParameters.containsKey('X-Amz-Signature') ||
            finalUri.host.startsWith('storage.'));
    return (url: current, isDirectMedia: isS3);
  }

  /// Resolves `rawUrl` to a direct MP4 stream URL when possible.
  Future<String> resolveDirectVideoUrl(String rawUrl) async {
    final resolved = await resolveVideoStream(rawUrl);
    return resolved.url;
  }

  /// Downloads the resolved direct MP4 stream to a temporary local `.mp4` file
  /// with live byte progress and validates that the payload is a real media file
  /// (never an HTML interstitial page) before saving to System Photos/Movies.
  Future<String> downloadVideoToTempFile(
    String rawUrl, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final resolved = await resolveVideoStream(rawUrl);
    if (!resolved.isDirectMedia) {
      throw JhBiliBrowserRequiredException(resolved.url);
    }

    final tempPath =
        '${Directory.systemTemp.path}/jinhuan_bili_${DateTime.now().millisecondsSinceEpoch}.mp4';
    final response = await _dio.download(
      resolved.url,
      tempPath,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress,
      options: Options(
        followRedirects: true,
        receiveTimeout: const Duration(minutes: 20),
        validateStatus: (s) => s != null && s >= 200 && s < 300,
        headers: const {'Accept': 'video/mp4,video/*;q=0.9,*/*;q=0.8'},
      ),
    );

    final contentType = (response.headers.value('content-type') ?? '')
        .toLowerCase();
    final file = File(tempPath);
    if (contentType.contains('text/html')) {
      if (file.existsSync()) await file.delete();
      throw const JhBiliException('下载链接返回了网页而非视频文件，请稍后重试');
    }

    if (!file.existsSync()) {
      throw const JhBiliException('视频临时文件写入失败');
    }
    final length = await file.length();
    if (length < 1024) {
      await file.delete();
      throw const JhBiliException('下载的视频文件不完整或已失效');
    }

    // Check leading bytes to guard against HTML error pages served with wrong MIME
    final headBytes = await file.openRead(0, 32).expand((chunk) => chunk).toList();
    final headAscii = String.fromCharCodes(
      headBytes.where((b) => b >= 32 && b < 127),
    ).trimLeft().toLowerCase();
    if (headAscii.startsWith('<!doctype') || headAscii.startsWith('<html')) {
      await file.delete();
      throw const JhBiliException('下载内容不是有效 MP4 视频文件');
    }

    return tempPath;
  }
}

final jhBiliApiClientProvider = Provider<JhBiliApiClient>((ref) {
  final prefs = ref.watch(appPreferencesProvider);
  final userId = ref.watch(sessionProvider.select((s) => s.currentUser.id));
  final uri = Uri.tryParse(prefs.mainServerUrl);
  final origin = uri != null && uri.hasScheme && uri.hasAuthority
      ? '${uri.scheme}://${uri.authority}'
      : prefs.mainServerUrl;
  return JhBiliApiClient(
    jinhuanOrigin: origin,
    jinhuanSessionCookie: prefs.sessionCookie,
    userId: userId,
  );
});
