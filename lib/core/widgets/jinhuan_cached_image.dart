import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

ImageProvider<Object> jinhuanCachedImage(
  BuildContext context,
  String url,
  double size, {
  BaseCacheManager? cacheManager,
  String? cacheKey,
}) {
  if (kIsWeb) return NetworkImage(url);
  final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
  // Nearby display sizes can reuse the same decoded image.
  final decodeSize = ((pixels + 63) ~/ 64).clamp(1, 8) * 64;
  return ResizeImage(
    CachedNetworkImageProvider(
      url,
      cacheManager: cacheManager,
      cacheKey: cacheKey,
    ),
    width: decodeSize,
    height: decodeSize,
    policy: ResizeImagePolicy.fit,
  );
}
