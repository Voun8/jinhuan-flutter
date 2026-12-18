import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../widgets/jinhuan_cached_image.dart';

/// 创建支持连接复用与响应体排空的 IO 文件服务。
FileService createJinhuanFileService({
  int maxConnections = 24,
  Duration minCacheLifetime = const Duration(days: 14),
}) => _JinhuanIoFileService(
  maxConnections: maxConnections,
  minCacheLifetime: minCacheLifetime,
);

/// 异步清理历史遗留的 `flutter_cache_manager` 磁盘缓存目录与索引文件。
Future<void> deleteLegacyCacheDirectory(String cacheKey) async {
  if (cacheKey.trim().isEmpty) return;
  try {
    final tempRoot = Directory.systemTemp;
    final legacyDir = Directory('${tempRoot.path}${Platform.pathSeparator}$cacheKey');
    if (await legacyDir.exists()) {
      await legacyDir.delete(recursive: true);
    }
    final legacyDb = File('${tempRoot.path}${Platform.pathSeparator}$cacheKey.json');
    if (await legacyDb.exists()) {
      await legacyDb.delete();
    }
  } on FileSystemException catch (error) {
    debugPrint('清理旧缓存目录 $cacheKey 失败: $error');
  }
}

class _JinhuanIoFileService extends FileService {
  _JinhuanIoFileService({
    required int maxConnections,
    required this.minCacheLifetime,
  }) : _client = HttpClient()
         ..maxConnectionsPerHost = maxConnections
         ..idleTimeout = const Duration(seconds: 30)
         ..connectionTimeout = const Duration(seconds: 12)
         ..userAgent = kJinhuanBrowserUserAgent {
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
        req.headers.set(HttpHeaders.userAgentHeader, kJinhuanBrowserUserAgent);
        if (headers != null) {
          headers.forEach((key, value) {
            req.headers.set(key, value);
          });
        }
        final res = await req.close().timeout(const Duration(seconds: 20));
        final contentType =
            res.headers.contentType?.mimeType.toLowerCase() ?? '';
        // 非 200 响应必须排空响应体，释放底层 keep-alive socket。
        if (res.statusCode != HttpStatus.ok) {
          await _drainResponse(res);
          return _EmptyErrorResponse(res.statusCode);
        }
        // 拦截站点 SPA 200 HTML/JSON 回退页，防止错误响应被当作图片缓存。
        if (contentType.startsWith('text/html') ||
            contentType.startsWith('application/json')) {
          await _drainResponse(res);
          return _EmptyErrorResponse(HttpStatus.notFound);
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

  Future<void> _drainResponse(HttpClientResponse res) async {
    try {
      await res.drain<void>();
    } on Exception catch (error) {
      debugPrint('排空媒体错误响应流失败: $error');
    }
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
