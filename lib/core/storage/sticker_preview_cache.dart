import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'jinhuan_file_service.dart';

final stickerPreviewCache = StickerPreviewCache(
  Config(
    'jinhuanStickerPreviewsV2',
    stalePeriod: const Duration(days: 60),
    maxNrOfCacheObjects: 2400,
    fileService: createJinhuanFileService(
      maxConnections: 24,
      minCacheLifetime: const Duration(days: 60),
    ),
  ),
);

String stickerPreviewCacheKey(String url) => 'sticker-preview:$url';

class StickerPreviewCache extends CacheManager {
  StickerPreviewCache(super.config);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    final cacheKey = key ?? stickerPreviewCacheKey(url);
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

  Future<void> rememberFallback(String url, String fallbackUrl) async {
    try {
      final fallback = await getFileFromCache(
        stickerPreviewCacheKey(fallbackUrl),
      );
      if (fallback == null) return;
      await putFileStream(
        url,
        fallback.file.openRead(),
        key: stickerPreviewCacheKey(url),
      );
    } on Exception catch (error) {
      cacheLogger.log(
        'Could not remember the sticker fallback for $url: $error',
        CacheManagerLogLevel.debug,
      );
    }
  }
}
