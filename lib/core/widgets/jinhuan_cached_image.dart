import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../storage/jinhuan_media_cache.dart';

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

ImageProvider<Object> jinhuanCachedImage(
  BuildContext context,
  String url,
  double size, {
  BaseCacheManager? cacheManager,
  String? cacheKey,
  Map<String, String>? headers,
}) {
  if (kIsWeb) return NetworkImage(url, headers: headers);
  final provider = CachedNetworkImageProvider(
    url,
    cacheManager: cacheManager ?? jinhuanMediaCache,
    cacheKey: cacheKey,
    headers: headers,
  );
  final lowerPath = (Uri.tryParse(url)?.path ?? url).toLowerCase();
  final isAnimated =
      lowerPath.endsWith('.gif') ||
      lowerPath.endsWith('.apng') ||
      (lowerPath.endsWith('.webp') &&
          (lowerPath.contains('/heartgif/') ||
              lowerPath.contains('/touhou/') ||
              lowerPath.contains('/muscle/')));
  if (isAnimated) {
    return provider;
  }
  final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
  // Nearby display sizes can reuse the same decoded image.
  final decodeSize = ((pixels + 63) ~/ 64).clamp(1, 8) * 64;
  return ResizeImage(
    provider,
    width: decodeSize,
    height: decodeSize,
    policy: ResizeImagePolicy.fit,
  );
}
