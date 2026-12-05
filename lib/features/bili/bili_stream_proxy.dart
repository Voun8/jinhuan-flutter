import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'bili_api_client.dart';

class _StreamTarget {
  _StreamTarget({
    required this.rawUrl,
    required this.directUrl,
    required this.resolver,
    required this.updatedAt,
  });

  final String rawUrl;
  String directUrl;
  final Future<({String url, bool isDirectMedia})> Function(String rawUrl)
  resolver;
  DateTime updatedAt;
  int? totalBytes;
}

/// Local loopback HTTP Range proxy (`http://127.0.0.1:<port>/stream/<id>.mp4`).
///
/// Solves three native mobile player issues with `filebin.net` / S3 pre-signed URLs:
/// 1. S3 `GetObject` pre-signed URLs reject `HEAD` requests with `403 Forbidden`
///    (signature mismatch because `HEAD != GET`). This proxy translates `HEAD`
///    into a 1-byte `GET` (`Range: bytes=0-0`) and returns `200 OK` + `Content-Length`.
/// 2. Appends a clean `.mp4` path suffix so iOS `AVPlayer` and Android `VideoView`
///    always detect the MPEG-4 container immediately.
/// 3. Routes all upstream media traffic through Dart's in-process `HttpClient`
///    (reusing warm TLS keep-alive sockets and honoring app network/proxy state
///    rather than iOS `mediaserverd` out-of-process direct connections).
class BiliLocalStreamProxy {
  BiliLocalStreamProxy._();

  static final BiliLocalStreamProxy instance = BiliLocalStreamProxy._();

  HttpServer? _server;
  Future<HttpServer>? _starting;
  final Map<String, _StreamTarget> _targets = <String, _StreamTarget>{};
  final Random _rng = Random.secure();

  final HttpClient _upstreamClient = HttpClient()
    ..maxConnectionsPerHost = 8
    ..idleTimeout = const Duration(seconds: 60)
    ..connectionTimeout = const Duration(seconds: 15)
    ..autoUncompress = false;

  int? get port => _server?.port;

  Future<HttpServer> _ensureServer() async {
    if (_server != null) return _server!;
    if (_starting != null) return _starting!;

    final fut = HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
      shared: true,
    ).then((srv) {
      _server = srv;
      srv.listen(
        _handleRequest,
        onError: (_) {},
        cancelOnError: false,
      );
      return srv;
    });
    _starting = fut;
    try {
      return await fut;
    } finally {
      if (identical(_starting, fut)) {
        _starting = null;
      }
    }
  }

  /// Registers [directUrl] (originally resolved from [rawUrl]) and returns a
  /// local `http://127.0.0.1:<port>/stream/<token>.mp4` URL for native playback.
  Future<String> registerStream({
    required String rawUrl,
    required String directUrl,
    required Future<({String url, bool isDirectMedia})> Function(String rawUrl)
    resolver,
  }) async {
    final srv = await _ensureServer();

    // Evict oldest entries if map grows beyond 12 items
    while (_targets.length >= 12) {
      _targets.remove(_targets.keys.first);
    }

    final token = List<String>.generate(
      12,
      (_) => _rng.nextInt(16).toRadixString(16),
    ).join();
    _targets[token] = _StreamTarget(
      rawUrl: rawUrl,
      directUrl: directUrl,
      resolver: resolver,
      updatedAt: DateTime.now(),
    );

    return 'http://127.0.0.1:${srv.port}/stream/$token.mp4';
  }

  Future<void> _refreshTargetIfNeeded(_StreamTarget target, {bool force = false}) async {
    final age = DateTime.now().difference(target.updatedAt);
    if (!force && age < const Duration(minutes: 10)) return;
    final fresh = await target.resolver(target.rawUrl);
    if (fresh.isDirectMedia && fresh.url.isNotEmpty) {
      target.directUrl = fresh.url;
      target.updatedAt = DateTime.now();
    }
  }

  static int? _parseTotalFromContentRange(String? contentRange) {
    if (contentRange == null) return null;
    final slash = contentRange.lastIndexOf('/');
    if (slash < 0 || slash + 1 >= contentRange.length) return null;
    return int.tryParse(contentRange.substring(slash + 1).trim());
  }

  Future<HttpClientResponse> _openUpstreamGet(
    _StreamTarget target, {
    required String? rangeHeader,
  }) async {
    await _refreshTargetIfNeeded(target);

    for (var attempt = 0; attempt < 2; attempt++) {
      final uri = Uri.parse(target.directUrl);
      final req = await _upstreamClient.getUrl(uri);
      req.followRedirects = true;
      req.headers.set(HttpHeaders.acceptHeader, 'video/mp4,video/*;q=0.9,*/*;q=0.8');
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15',
      );
      if (rangeHeader != null && rangeHeader.isNotEmpty) {
        req.headers.set(HttpHeaders.rangeHeader, rangeHeader);
      }

      final res = await req.close();
      if ((res.statusCode == HttpStatus.forbidden ||
              res.statusCode == HttpStatus.unauthorized) &&
          attempt == 0) {
        await res.drain<void>().catchError((_) {});
        await _refreshTargetIfNeeded(target, force: true);
        continue;
      }
      return res;
    }

    throw const JhBiliException('上游视频流签名已失效');
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      final match = RegExp(r'^/stream/([a-f0-9]+)\.mp4$').firstMatch(req.uri.path);
      final token = match?.group(1);
      final target = token != null ? _targets[token] : null;
      if (target == null) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }

      final method = req.method.toUpperCase();
      if (method != 'GET' && method != 'HEAD') {
        req.response.statusCode = HttpStatus.methodNotAllowed;
        await req.response.close();
        return;
      }

      // Translate HEAD into a 1-byte GET so S3 GetObject signatures never return 403!
      if (method == 'HEAD') {
        if (target.totalBytes == null) {
          final up = await _openUpstreamGet(target, rangeHeader: 'bytes=0-0');
          final cr = up.headers.value(HttpHeaders.contentRangeHeader);
          target.totalBytes =
              _parseTotalFromContentRange(cr) ??
              (up.contentLength > 0 ? up.contentLength : null);
          await up.listen((_) {}).cancel().catchError((_) {});
        }
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
        req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        if (target.totalBytes != null) {
          req.response.headers.contentLength = target.totalBytes!;
        }
        await req.response.close();
        return;
      }

      // Forward GET (with or without Range)
      final range = req.headers.value(HttpHeaders.rangeHeader);
      final up = await _openUpstreamGet(target, rangeHeader: range);
      final cr = up.headers.value(HttpHeaders.contentRangeHeader);
      final parsedTotal = _parseTotalFromContentRange(cr);
      if (parsedTotal != null) {
        target.totalBytes = parsedTotal;
      }

      req.response.statusCode = up.statusCode;
      req.response.bufferOutput = false;
      req.response.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
      req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      if (cr != null && cr.isNotEmpty) {
        req.response.headers.set(HttpHeaders.contentRangeHeader, cr);
      }
      if (up.contentLength >= 0) {
        req.response.headers.contentLength = up.contentLength;
      }

      StreamSubscription<List<int>>? sub;
      final completer = Completer<void>();

      // If AVPlayer aborts this Range connection mid-stream (normal during seek),
      // cancel upstream reading cleanly without buffered memory buildup.
      req.response.done.then((_) {
        sub?.cancel();
        if (!completer.isCompleted) completer.complete();
      }).catchError((_) {
        sub?.cancel();
        if (!completer.isCompleted) completer.complete();
      });

      sub = up.listen(
        (chunk) {
          try {
            req.response.add(chunk);
          } catch (_) {
            sub?.cancel();
            if (!completer.isCompleted) completer.complete();
          }
        },
        onDone: () async {
          try {
            await req.response.close();
          } catch (_) {}
          if (!completer.isCompleted) completer.complete();
        },
        onError: (_) async {
          try {
            await req.response.close();
          } catch (_) {}
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );

      await completer.future;
    } catch (_) {
      try {
        req.response.statusCode = HttpStatus.badGateway;
        await req.response.close();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    _targets.clear();
    final srv = _server;
    _server = null;
    await srv?.close(force: true);
  }
}
