import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'jinhuan_file_service.dart';

/// Shared high-concurrency disk cache for Gallery images, Chat images,
/// user avatars, and community skins.
final jinhuanMediaCache = JinhuanMediaCache(
  Config(
    'jinhuanMediaCache',
    stalePeriod: const Duration(days: 14),
    maxNrOfCacheObjects: 1200,
    fileService: createJinhuanFileService(
      maxConnections: 24,
      minCacheLifetime: const Duration(days: 14),
    ),
  ),
);

class JinhuanMediaCache extends CacheManager {
  JinhuanMediaCache(super.config);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    final cacheKey = key ?? url;
    final cached = await getFileFromCache(cacheKey);
    if (cached != null && await cached.file.exists()) {
      yield cached;
      return;
    }
    yield* super.getFileStream(
      url,
      key: cacheKey,
      headers: headers,
      withProgress: withProgress,
    );
  }
}
