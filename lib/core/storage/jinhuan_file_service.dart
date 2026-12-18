import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'jinhuan_file_service_stub.dart'
    if (dart.library.io) 'jinhuan_file_service_io.dart' as impl;

/// 创建供 `CacheManager` 使用的高并发 HTTP 文件服务。
FileService createJinhuanFileService({
  int maxConnections = 24,
  Duration minCacheLifetime = const Duration(days: 14),
}) => impl.createJinhuanFileService(
  maxConnections: maxConnections,
  minCacheLifetime: minCacheLifetime,
);

/// 异步清理历史遗留的缓存目录（例如已废弃的 V1 贴纸目录或旧主图目录）。
Future<void> deleteLegacyCacheDirectory(String cacheKey) =>
    impl.deleteLegacyCacheDirectory(cacheKey);
