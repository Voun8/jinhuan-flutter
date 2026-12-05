import 'dart:async';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

const _browserUserAgent =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

FileService createJinhuanFileService({
  int maxConnections = 24,
  Duration minCacheLifetime = const Duration(days: 14),
}) => _JinhuanIoFileService(
  maxConnections: maxConnections,
  minCacheLifetime: minCacheLifetime,
);

class _JinhuanIoFileService extends FileService {
  _JinhuanIoFileService({
    required int maxConnections,
    required this.minCacheLifetime,
  }) : _client = HttpClient()
         ..maxConnectionsPerHost = maxConnections
         ..idleTimeout = const Duration(seconds: 30)
         ..connectionTimeout = const Duration(seconds: 12)
         ..userAgent = _browserUserAgent {
    concurrentFetches = maxConnections;
  }

  final HttpClient _client;
  final Duration minCacheLifetime;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final uri = Uri.parse(url);
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final req = await _client.getUrl(uri);
        req.headers.set(
          HttpHeaders.acceptHeader,
          'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
        );
        req.headers.set(HttpHeaders.userAgentHeader, _browserUserAgent);
        if (headers != null) {
          headers.forEach((key, value) {
            req.headers.set(key, value);
          });
        }
        final res = await req.close().timeout(const Duration(seconds: 20));
        final contentType =
            res.headers.contentType?.mimeType.toLowerCase() ?? '';
        // Reject SPA HTML fallback (52dmeme returns HTTP 200 text/html for
        // missing sticker extensions) so broken HTML is never cached as an image.
        if (res.statusCode == 200 &&
            (contentType.startsWith('text/html') ||
                contentType.startsWith('application/json'))) {
          unawaited(res.drain<void>().catchError((_) {}));
          return _EmptyErrorResponse(404);
        }
        return _IoFileServiceResponse(res, uri, minCacheLifetime);
      } on SocketException catch (e) {
        lastError = e;
      } on HandshakeException catch (e) {
        lastError = e;
      } on HttpException catch (e) {
        lastError = e;
      } on TimeoutException catch (e) {
        lastError = e;
      }
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }
    }
    throw lastError!;
  }
}

class _EmptyErrorResponse implements FileServiceResponse {
  _EmptyErrorResponse(this.statusCode);

  @override
  final int statusCode;

  @override
  Stream<List<int>> get content => const Stream.empty();

  @override
  int? get contentLength => 0;

  @override
  DateTime get validTill => DateTime.now();

  @override
  String? get eTag => null;

  @override
  String get fileExtension => '';
}

class _IoFileServiceResponse implements FileServiceResponse {
  _IoFileServiceResponse(this._response, this._uri, this._minLifetime)
    : _receivedTime = DateTime.now();

  final HttpClientResponse _response;
  final Uri _uri;
  final Duration _minLifetime;
  final DateTime _receivedTime;

  @override
  Stream<List<int>> get content => _response;

  @override
  int? get contentLength =>
      _response.contentLength >= 0 ? _response.contentLength : null;

  @override
  int get statusCode => _response.statusCode;

  @override
  DateTime get validTill {
    var age = _minLifetime;
    final cc = _response.headers.value(HttpHeaders.cacheControlHeader);
    if (cc != null) {
      for (final part in cc.split(',')) {
        final s = part.trim().toLowerCase();
        if (s.startsWith('max-age=')) {
          final secs = int.tryParse(s.substring(8)) ?? 0;
          if (secs > age.inSeconds) {
            age = Duration(seconds: secs);
          }
        }
      }
    }
    return _receivedTime.add(age);
  }

  @override
  String? get eTag => _response.headers.value(HttpHeaders.etagHeader);

  @override
  String get fileExtension {
    final mime = _response.headers.contentType?.mimeType.toLowerCase();
    switch (mime) {
      case 'image/png':
        return '.png';
      case 'image/jpeg':
      case 'image/jpg':
        return '.jpg';
      case 'image/webp':
        return '.webp';
      case 'image/gif':
        return '.gif';
      case 'image/avif':
        return '.avif';
      case 'image/svg+xml':
        return '.svg';
    }
    final path = _uri.path;
    final dot = path.lastIndexOf('.');
    if (dot > 0 && path.length - dot <= 6) {
      return path.substring(dot).toLowerCase();
    }
    return '.bin';
  }
}
