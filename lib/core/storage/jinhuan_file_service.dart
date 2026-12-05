import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'jinhuan_file_service_stub.dart'
    if (dart.library.io) 'jinhuan_file_service_io.dart' as impl;

FileService createJinhuanFileService({
  int maxConnections = 24,
  Duration minCacheLifetime = const Duration(days: 14),
}) => impl.createJinhuanFileService(
  maxConnections: maxConnections,
  minCacheLifetime: minCacheLifetime,
);
