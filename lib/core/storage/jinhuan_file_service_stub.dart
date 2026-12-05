import 'package:flutter_cache_manager/flutter_cache_manager.dart';

FileService createJinhuanFileService({
  int maxConnections = 24,
  Duration minCacheLifetime = const Duration(days: 14),
}) => HttpFileService()..concurrentFetches = maxConnections;
