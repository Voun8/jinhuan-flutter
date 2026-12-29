import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../data/models/gallery_model.dart';
import '../../network/jinhuan_api_client.dart';
import '../../storage/app_preferences.dart';
import '../jinhuan_cached_image.dart';

const _mediaSaveChannel = MethodChannel('jinhuan/media_save');

bool _isExtProxyWhitelistedHost(String host) {
  final lower = host.toLowerCase();
  return lower == 'linux.do' ||
      lower.endsWith('.linux.do') ||
      lower == 'ldstatic.com' ||
      lower.endsWith('.ldstatic.com');
}

/// 判断给定 URL 路径是否属于视频扩展名。
bool isJinhuanVideoUrl(String? url) {
  if (url == null || url.trim().isEmpty) return false;
  final parsed = Uri.tryParse(url.trim());
  final lowerPath = (parsed?.path ?? url.trim()).toLowerCase();
  return lowerPath.endsWith('.mp4') ||
      lowerPath.endsWith('.webm') ||
      lowerPath.endsWith('.mov') ||
      lowerPath.endsWith('.m4v');
}

/// 基于 `JinhuanApiClient` 构造媒体请求头，转发到统一入口 `jinhuanMediaHeadersFor`。
Map<String, String>? buildJinhuanMediaHeaders(
  Uri? parsed,
  JinhuanApiClient api, {
  bool isVideo = false,
}) {
  if (kIsWeb || parsed == null) return null;
  return jinhuanMediaHeadersFor(
    parsed.toString(),
    serverOrigin: api.serverOrigin,
    sessionCookie: api.sessionCookie,
    isVideo: isVideo,
  );
}

/// 解析候选图片列表（自动过滤视频文件，并对白名单外链附加 `/ext` 代理兜底）。
List<String> buildJinhuanImageCandidates(
  List<String?> sources,
  JinhuanApiClient api,
) {
  final urls = <String>{};
  for (final source in sources) {
    final url = resolveJinhuanMediaUrl(source, baseUrl: api.serverOrigin);
    if (url == null || isJinhuanVideoUrl(url)) continue;
    final parsed = Uri.tryParse(url);
    urls.add(url);
    if (parsed != null &&
        parsed.origin != api.serverOrigin &&
        parsed.scheme == 'https' &&
        _isExtProxyWhitelistedHost(parsed.host)) {
      urls.add(
        Uri.parse(
          api.serverOrigin,
        ).replace(path: '/ext', queryParameters: {'u': url}).toString(),
      );
    }
  }
  return urls.toList();
}

/// 解析视频候选地址并保持服务端返回的优先顺序。
///
/// 视频地址可能是相对路径，也可能是没有文件扩展名的媒体接口地址，
/// 因此这里不能像图片候选那样按扩展名过滤。
List<String> buildJinhuanVideoCandidates(
  List<String?> sources,
  JinhuanApiClient api,
) {
  final urls = <String>{};
  for (final source in sources) {
    final url = resolveJinhuanMediaUrl(source, baseUrl: api.serverOrigin);
    if (url != null) urls.add(url);
  }
  return urls.toList();
}

/// 统一计算气泡内联图与查看器占位缩略图的下采样宽度，确保命中同一份 `ImageCache` key。
int? computeJinhuanDecodeWidth(double? logicalWidth, double devicePixelRatio) {
  if (kIsWeb || logicalWidth == null || logicalWidth <= 0) return null;
  return (((logicalWidth * devicePixelRatio).ceil() + 63) ~/ 64).clamp(2, 24) *
      64;
}

/// 媒体保存结果。
class MediaSaveResult {
  const MediaSaveResult({required this.ok, required this.message});

  final bool ok;
  final String message;
}

({String ext, String mime}) inferMediaFileFormat({
  String? contentType,
  required String url,
  Uint8List? bytes,
  bool isVideo = false,
}) {
  final mimeRaw = contentType?.split(';').first.trim().toLowerCase() ?? '';
  switch (mimeRaw) {
    case 'image/png':
      return (ext: 'png', mime: 'image/png');
    case 'image/gif':
      return (ext: 'gif', mime: 'image/gif');
    case 'image/webp':
      return (ext: 'webp', mime: 'image/webp');
    case 'image/jpeg':
    case 'image/jpg':
      return (ext: 'jpg', mime: 'image/jpeg');
    case 'video/mp4':
      return (ext: 'mp4', mime: 'video/mp4');
    case 'video/quicktime':
      return (ext: 'mov', mime: 'video/quicktime');
  }

  // 根据文件头魔数兜底识别真实格式（避免扩展名缺失或 Content-Type 为 octet-stream）。
  if (bytes != null && bytes.length >= 12) {
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return (ext: 'png', mime: 'image/png');
    }
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return (ext: 'gif', mime: 'image/gif');
    }
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return (ext: 'webp', mime: 'image/webp');
    }
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return (ext: 'jpg', mime: 'image/jpeg');
    }
  }

  final lowerPath = (Uri.tryParse(url)?.path ?? url).toLowerCase();
  if (lowerPath.endsWith('.png')) return (ext: 'png', mime: 'image/png');
  if (lowerPath.endsWith('.gif')) return (ext: 'gif', mime: 'image/gif');
  if (lowerPath.endsWith('.webp')) return (ext: 'webp', mime: 'image/webp');
  if (lowerPath.endsWith('.jpeg') || lowerPath.endsWith('.jpg')) {
    return (ext: 'jpg', mime: 'image/jpeg');
  }
  if (lowerPath.endsWith('.mov')) {
    return (ext: 'mov', mime: 'video/quicktime');
  }
  if (lowerPath.endsWith('.mp4') || lowerPath.endsWith('.m4v') || isVideo) {
    return (ext: 'mp4', mime: 'video/mp4');
  }
  return (ext: 'jpg', mime: 'image/jpeg');
}

/// 下载并保存当前媒体（图片或视频）到系统相册。
///
/// 始终通过临时 `Dio` 带超时下载并在 `finally` 关闭连接；
/// 传给原生 `jinhuan/media_save` 时同时提供 `filename`（兼容 `name`）与准确 `mime`。
Future<MediaSaveResult> saveJinhuanMediaToAlbum({
  required MemeMediaItem item,
  required JinhuanApiClient api,
  required bool preferOriginal,
}) async {
  if (kIsWeb) {
    return const MediaSaveResult(ok: false, message: '网页端请使用浏览器打开后保存');
  }
  if (item.isVideo) {
    return _saveVideoToAlbum(item: item, api: api);
  }
  return _saveImageToAlbum(
    item: item,
    api: api,
    preferOriginal: preferOriginal,
  );
}

Future<MediaSaveResult> _saveImageToAlbum({
  required MemeMediaItem item,
  required JinhuanApiClient api,
  required bool preferOriginal,
}) async {
  final candidates = buildJinhuanImageCandidates([
    if (preferOriginal) item.original,
    item.url,
    item.thumbnail,
  ], api);
  if (candidates.isEmpty) {
    return const MediaSaveResult(ok: false, message: '没有可保存的图片地址');
  }

  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  try {
    Uint8List? bytes;
    String? matchedUrl;
    String? contentType;
    Object? lastDownloadError;

    for (final url in candidates) {
      try {
        final headers = jinhuanMediaHeadersFor(
          url,
          serverOrigin: api.serverOrigin,
          sessionCookie: api.sessionCookie,
        );
        final res = await dio.get<List<int>>(
          url,
          options: Options(
            responseType: ResponseType.bytes,
            headers: headers,
          ),
        );
        final data = res.data;
        if (data != null && data.isNotEmpty) {
          bytes = Uint8List.fromList(data);
          matchedUrl = url;
          contentType = res.headers.value(Headers.contentTypeHeader);
          break;
        }
      } on DioException catch (error) {
        lastDownloadError = error;
        debugPrint('下载图片候选 $url 失败: ${error.message}');
      }
    }

    if (bytes == null || matchedUrl == null) {
      debugPrint('所有图片候选下载失败: $lastDownloadError');
      return const MediaSaveResult(ok: false, message: '下载失败，请稍后重试');
    }

    final fmt = inferMediaFileFormat(
      contentType: contentType,
      url: matchedUrl,
      bytes: bytes,
    );
    final filename =
        'jinhuan_${DateTime.now().millisecondsSinceEpoch}.${fmt.ext}';

    await _mediaSaveChannel.invokeMethod<void>('saveImage', {
      'bytes': bytes,
      'filename': filename,
      'name': filename,
      'mime': fmt.mime,
    });
    return const MediaSaveResult(ok: true, message: '已保存到相册');
  } on PlatformException catch (error) {
    debugPrint('调用原生 saveImage 失败: ${error.code} ${error.message}');
    return MediaSaveResult(
      ok: false,
      message: _friendlySavePlatformError(error, '保存失败'),
    );
  } on Exception catch (error) {
    debugPrint('保存图片异常: $error');
    return const MediaSaveResult(ok: false, message: '保存失败，请稍后重试');
  } finally {
    dio.close(force: true);
  }
}

Future<MediaSaveResult> _saveVideoToAlbum({
  required MemeMediaItem item,
  required JinhuanApiClient api,
}) async {
  final resolved = resolveJinhuanMediaUrl(
    item.videoUrl,
    baseUrl: api.serverOrigin,
  );
  if (resolved == null) {
    return const MediaSaveResult(ok: false, message: '无效的视频地址');
  }

  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 90),
    ),
  );
  File? tempFile;
  try {
    final headers = jinhuanMediaHeadersFor(
      resolved,
      serverOrigin: api.serverOrigin,
      sessionCookie: api.sessionCookie,
      isVideo: true,
    );
    final initialFmt = inferMediaFileFormat(url: resolved, isVideo: true);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    tempFile = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'jinhuan_vid_$stamp.${initialFmt.ext}',
    );
    final res = await dio.download(
      resolved,
      tempFile.path,
      options: Options(headers: headers),
    );
    final fmt = inferMediaFileFormat(
      contentType: res.headers.value(Headers.contentTypeHeader),
      url: resolved,
      isVideo: true,
    );
    final filename = 'jinhuan_$stamp.${fmt.ext}';
    await _mediaSaveChannel.invokeMethod<void>('saveVideoFile', {
      'path': tempFile.path,
      'filename': filename,
      'name': filename,
      'mime': fmt.mime,
    });
    return const MediaSaveResult(ok: true, message: '视频已保存到相册');
  } on DioException catch (error) {
    debugPrint('下载视频失败: ${error.message}');
    return const MediaSaveResult(ok: false, message: '视频下载失败，请稍后重试');
  } on PlatformException catch (error) {
    debugPrint('调用原生 saveVideoFile 失败: ${error.code} ${error.message}');
    return MediaSaveResult(
      ok: false,
      message: _friendlySavePlatformError(error, '保存视频失败'),
    );
  } on Exception catch (error) {
    debugPrint('保存视频异常: $error');
    return const MediaSaveResult(ok: false, message: '保存视频失败，请稍后重试');
  } finally {
    dio.close(force: true);
    if (tempFile != null) {
      try {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } on FileSystemException catch (error) {
        debugPrint('清理视频临时文件失败: $error');
      }
    }
  }
}

String _friendlySavePlatformError(PlatformException error, String fallback) {
  if (error.code == 'PERMISSION_DENIED') {
    return error.message?.trim().isNotEmpty == true
        ? error.message!.trim()
        : '请在系统设置中允许尽欢访问相册';
  }
  final msg = error.message?.trim();
  return (msg != null && msg.isNotEmpty) ? msg : fallback;
}
