import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'jinhuan_file_service.dart';

const _legacyStickerCacheCleanupDoneKey = 'legacyStickerCacheV1Cleaned';
const _resolvedStickerExtPrefsKey = 'stickerResolvedExtMapV1';
const _maxResolvedStickerExtEntries = 512;

/// 表情包贴纸预览与聊天内联贴纸专用磁盘缓存（V2）。
///
/// 首次使用时异步清理已废弃的 V1 `jinhuanStickerPreviews` 目录；
/// 贴纸回退后缀通过 `SharedPreferences` 持久化 `pack:name -> 实际后缀` 映射表，
/// 不再把真实动图字节误写进旧扩展名缓存 key 下。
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

/// 生成贴纸预览缓存 key。
String stickerPreviewCacheKey(String url) => 'sticker-preview:$url';

bool _legacyStickerCleanupScheduled = false;

/// 异步清理历史遗留的 V1 `jinhuanStickerPreviews` 磁盘目录。
void scheduleLegacyStickerCacheCleanup([SharedPreferences? preloadedPrefs]) {
  if (kIsWeb || _legacyStickerCleanupScheduled) return;
  _legacyStickerCleanupScheduled = true;
  unawaited(_cleanupLegacyStickerCache(preloadedPrefs));
}

Future<void> _cleanupLegacyStickerCache(
  SharedPreferences? preloadedPrefs,
) async {
  try {
    final prefs = preloadedPrefs ?? await SharedPreferences.getInstance();
    if (prefs.getBool(_legacyStickerCacheCleanupDoneKey) == true) return;
    await deleteLegacyCacheDirectory('jinhuanStickerPreviews');
    await prefs.setBool(_legacyStickerCacheCleanupDoneKey, true);
  } on Exception catch (error) {
    debugPrint('清理历史 V1 贴纸磁盘缓存失败: $error');
  }
}

/// 持久化 `pack:name -> 实际后缀` 映射表，避免冷启动后重复探测 404，
/// 并确保动图始终以真实后缀加载、不被误判为静态图下采样。
class StickerResolvedExtStore {
  StickerResolvedExtStore._();

  static final StickerResolvedExtStore instance = StickerResolvedExtStore._();

  final Map<String, String> _cache = <String, String>{};
  bool _hydrated = false;
  Future<void>? _loadingFuture;

  /// 使用启动预载的 `SharedPreferences` 同步恢复映射表，消除冷启动闪断。
  void hydrateSync(SharedPreferences? prefs) {
    if (_hydrated || prefs == null) return;
    _loadFromPrefs(prefs);
    _hydrated = true;
  }

  /// 兜底异步加载映射表（无预载实例时调用）。
  Future<void> ensureLoaded([SharedPreferences? preloadedPrefs]) {
    if (_hydrated) return Future<void>.value();
    if (preloadedPrefs != null) {
      hydrateSync(preloadedPrefs);
      return Future<void>.value();
    }
    return _loadingFuture ??= _loadAsync();
  }

  Future<void> _loadAsync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_hydrated) {
        _loadFromPrefs(prefs);
        _hydrated = true;
      }
    } on Exception catch (error) {
      debugPrint('读取贴纸回退后缀映射表失败: $error');
    } finally {
      _loadingFuture = null;
    }
  }

  void _loadFromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(_resolvedStickerExtPrefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          final k = entry.key.toString();
          final v = entry.value?.toString().trim().toLowerCase() ?? '';
          if (k.isNotEmpty && v.isNotEmpty) {
            _cache[k] = v;
          }
        }
      }
    } on FormatException catch (error) {
      debugPrint('解析贴纸回退后缀映射表失败，将清理脏数据: $error');
      unawaited(prefs.remove(_resolvedStickerExtPrefsKey));
    }
  }

  /// 读取某张贴纸已确认可用的实际扩展名（例如 `gif`/`webp`/`png`）。
  String? lookup(String pack, String name, {SharedPreferences? preloadedPrefs}) {
    hydrateSync(preloadedPrefs);
    return _cache['$pack:$name'];
  }

  /// 记录并持久化某张贴纸回退探测后的真实扩展名。
  Future<void> remember(
    String pack,
    String name,
    String ext, {
    SharedPreferences? preloadedPrefs,
  }) async {
    final cleanExt = ext.trim().toLowerCase();
    if (cleanExt.isEmpty) return;
    final key = '$pack:$name';
    if (_cache[key] == cleanExt) return;
    if (_cache.length >= _maxResolvedStickerExtEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = cleanExt;
    try {
      final prefs = preloadedPrefs ?? await SharedPreferences.getInstance();
      await prefs.setString(_resolvedStickerExtPrefsKey, jsonEncode(_cache));
    } on Exception catch (error) {
      debugPrint('保存贴纸回退后缀映射表失败: $error');
    }
  }
}

class StickerPreviewCache extends CacheManager {
  StickerPreviewCache(super.config);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    scheduleLegacyStickerCacheCleanup();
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
}
