import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../storage/jinhuan_media_cache.dart';

/// 统一浏览器风格 User-Agent，避免服务端和外链图床因默认 Dart UA 拦截媒体请求。
const String kJinhuanBrowserUserAgent =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

/// 按媒体类型（图片/视频）与同源规则构造统一的 HTTP 请求头。
///
/// - 自动补齐浏览器 `User-Agent` 与对应 `Accept`。
/// - 当 `url` 与 `serverOrigin` 同源，或 `url` 为相对路径且提供了 `serverOrigin` 时，
///   自动补齐 `Origin`/`Referer`，并在 `sessionCookie` 非空时附加标准化 `Cookie`。
/// - B 站图床自动补齐 `Referer: https://www.bilibili.com/`。
Map<String, String> jinhuanMediaHeadersFor(
  String url, {
  String? serverOrigin,
  String? sessionCookie,
  bool isVideo = false,
}) {
  final headers = <String, String>{
    'User-Agent': kJinhuanBrowserUserAgent,
    'Accept': isVideo
        ? 'video/*,*/*;q=0.8'
        : 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
  };
  final trimmedUrl = url.trim();
  if (trimmedUrl.isEmpty) return headers;

  final originUri = _parseOrigin(serverOrigin);
  final rawUri = Uri.tryParse(trimmedUrl);
  final isRelative = rawUri != null && !rawUri.hasScheme && originUri != null;
  final resolved = isRelative ? originUri.resolveUri(rawUri) : rawUri;
  if (resolved == null) return headers;

  final isSameOrigin =
      originUri != null &&
      resolved.hasScheme &&
      resolved.host.isNotEmpty &&
      resolved.origin == originUri.origin;
  if (isSameOrigin) {
    headers['Origin'] = originUri.origin;
    headers['Referer'] = '${originUri.origin}/';
    // 兼容服务端 autumnInlineRequest 对 Sec-Fetch-Dest / Sec-Fetch-Site 的同源强校验。
    headers['Sec-Fetch-Dest'] = isVideo ? 'video' : 'image';
    headers['Sec-Fetch-Site'] = 'same-origin';
    final cookie = sessionCookie?.trim();
    if (cookie != null && cookie.isNotEmpty) {
      headers['Cookie'] = cookie.contains('=') ? cookie : 'sid=$cookie';
    }
    return headers;
  }

  final host = resolved.host.toLowerCase();
  if (host == 'hdslb.com' ||
      host.endsWith('.hdslb.com') ||
      host == 'bilivideo.com' ||
      host.endsWith('.bilivideo.com') ||
      host == 'bilivideo.cn' ||
      host.endsWith('.bilivideo.cn') ||
      host == 'bilivideo.net' ||
      host.endsWith('.bilivideo.net') ||
      host == 'szbdyd.com' ||
      host.endsWith('.szbdyd.com') ||
      host == 'bilibili.com' ||
      host.endsWith('.bilibili.com') ||
      host == 'akamaized.net' ||
      host.endsWith('.akamaized.net')) {
    headers['Referer'] = 'https://www.bilibili.com/';
  }
  return headers;
}

Uri? _parseOrigin(String? serverOrigin) {
  final raw = serverOrigin?.trim();
  if (raw == null || raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
  return uri;
}

/// 判断给定 URL 是否指向已知动图资源，仅动图需要跳过 `ResizeImage` 下采样。
///
/// 静态 `.webp` 应继续参与下采样，避免全分辨率大图撑爆全局图片内存缓存。
bool isKnownAnimatedImageUrl(String url, {bool forceAnimated = false}) {
  if (forceAnimated) return true;
  final lowerPath = (Uri.tryParse(url)?.path ?? url).toLowerCase();
  return lowerPath.endsWith('.gif') ||
      lowerPath.endsWith('.apng') ||
      (lowerPath.endsWith('.webp') &&
          (lowerPath.contains('/heartgif/') ||
              lowerPath.contains('/touhou/') ||
              lowerPath.contains('/muscle/')));
}

/// 构造带磁盘缓存的 `ImageProvider`（Web 端直连 `NetworkImage`）。
ImageProvider<Object> jinhuanCachedProvider(
  String url, {
  BaseCacheManager? cacheManager,
  String? cacheKey,
  Map<String, String>? headers,
}) {
  if (kIsWeb) return NetworkImage(url, headers: headers);
  return CachedNetworkImageProvider(
    url,
    cacheManager: cacheManager ?? jinhuanMediaCache,
    cacheKey: cacheKey,
    headers: headers,
  );
}

/// 构造带磁盘缓存与按尺寸下采样的 `ImageProvider`（仅动图跳过下采样）。
ImageProvider<Object> jinhuanCachedImage(
  BuildContext context,
  String url,
  double size, {
  BaseCacheManager? cacheManager,
  String? cacheKey,
  Map<String, String>? headers,
  bool isAnimated = false,
}) {
  if (kIsWeb) return NetworkImage(url, headers: headers);
  final provider = CachedNetworkImageProvider(
    url,
    cacheManager: cacheManager ?? jinhuanMediaCache,
    cacheKey: cacheKey,
    headers: headers,
  );
  if (isKnownAnimatedImageUrl(url, forceAnimated: isAnimated)) {
    return provider;
  }
  final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
  // 相近显示尺寸按 64px 步进对齐，复用同一份解码结果。
  final decodeSize = ((pixels + 63) ~/ 64).clamp(1, 8) * 64;
  return ResizeImage(
    provider,
    width: decodeSize,
    height: decodeSize,
    policy: ResizeImagePolicy.fit,
  );
}
