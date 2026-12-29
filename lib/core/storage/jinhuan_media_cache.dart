import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'jinhuan_file_service.dart';

const _legacyMediaCacheCleanupDoneKey = 'legacyMediaCacheV1Cleaned';

/// 轻量小图（头像、社区皮肤素材、抽卡立绘等）专用磁盘缓存。
///
/// 聊天与图廊主图已改为直连网络（仅走 Flutter 内存 `imageCache`），不再写入此磁盘库；
/// 升级至 V2 后会在首次访问时异步清理历史遗留的旧 `jinhuanMediaCache` 大图目录。
final jinhuanMediaCache = JinhuanMediaCache(
  Config(
    'jinhuanAssetCacheV2',
    stalePeriod: const Duration(days: 14),
    maxNrOfCacheObjects: 600,
    fileService: createJinhuanFileService(
      maxConnections: 24,
      minCacheLifetime: const Duration(days: 14),
    ),
  ),
);

bool _legacyMediaCleanupScheduled = false;

/// 异步清理历史遗留的旧版 `jinhuanMediaCache` 磁盘目录（每个安装实例只清理一次）。
void scheduleLegacyMediaCacheCleanup([SharedPreferences? preloadedPrefs]) {
  if (kIsWeb || _legacyMediaCleanupScheduled) return;
  _legacyMediaCleanupScheduled = true;
  unawaited(_cleanupLegacyMediaCache(preloadedPrefs));
}

Future<void> _cleanupLegacyMediaCache(SharedPreferences? preloadedPrefs) async {
  try {
    final prefs = preloadedPrefs ?? await SharedPreferences.getInstance();
    if (prefs.getBool(_legacyMediaCacheCleanupDoneKey) == true) return;
    await deleteLegacyCacheDirectory('jinhuanMediaCache');
    await prefs.setBool(_legacyMediaCacheCleanupDoneKey, true);
  } on Exception catch (error) {
    debugPrint('清理历史主图磁盘缓存失败: $error');
  }
}

class JinhuanMediaCache extends CacheManager {
  JinhuanMediaCache(super.config);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    scheduleLegacyMediaCacheCleanup();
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
