import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Web 端文件服务占位实现。
FileService createJinhuanFileService({
  int maxConnections = 24,
  Duration minCacheLifetime = const Duration(days: 14),
}) => HttpFileService()..concurrentFetches = maxConnections;

/// Web 端无本地缓存目录，无需清理。
Future<void> deleteLegacyCacheDirectory(String cacheKey) async {}
