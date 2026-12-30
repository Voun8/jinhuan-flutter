import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

final Map<String, String> _memory = {};
final Map<String, Future<String>> _inflight = {};
final Set<String> _revalidatedKeys = {};

bool _isValidCss(String text) {
  final trimmed = text.trim();
  return trimmed.isNotEmpty && !text.trimLeft().startsWith('<');
}

String _safeFileName(String key) =>
    '${key.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}.css';

Directory _cacheDir() => Directory(
  '${Directory.systemTemp.path}${Platform.pathSeparator}jinhuan_skin_css_v1',
);

Future<String?> _readDisk(String key) async {
  try {
    final file = File('${_cacheDir().path}${Platform.pathSeparator}${_safeFileName(key)}');
    if (!await file.exists()) return null;
    final text = await file.readAsString();
    if (!_isValidCss(text)) {
      try {
        await file.delete();
      } catch (_) {}
      return null;
    }
    _memory[key] = text;
    return text;
  } on FileSystemException catch (error) {
    debugPrint('读取皮肤 CSS 缓存失败 ($key): $error');
    return null;
  }
}

Future<void> _writeDisk(String key, String text) async {
  if (!_isValidCss(text)) return;
  try {
    final dir = _cacheDir();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}${_safeFileName(key)}');
    await file.writeAsString(text, flush: true);
  } on FileSystemException catch (error) {
    debugPrint('写入皮肤 CSS 缓存失败 ($key): $error');
  }
}

Future<String> _fetchAndCache(String key, Future<String> Function() fetch) {
  final existing = _inflight[key];
  if (existing != null) return existing;
  final future = fetch().then((text) {
    if (_isValidCss(text)) {
      _memory[key] = text;
      unawaited(_writeDisk(key, text));
    }
    return text;
  }).whenComplete(() => _inflight.remove(key));
  _inflight[key] = future;
  return future;
}

/// 读取不可变皮肤 CSS（优先内存与磁盘，未命中才请求网络）。
Future<String> getImmutableSkinCss(
  String key,
  Future<String> Function() fetch,
) async {
  final cachedMem = _memory[key];
  if (cachedMem != null) return cachedMem;
  final cachedDisk = await _readDisk(key);
  if (cachedDisk != null) return cachedDisk;
  return _fetchAndCache(key, fetch);
}

/// 读取可变更静态皮肤文本（命中内存直接返回；命中磁盘先返回并每会话后台静默刷新一次）。
Future<String> getStaleWhileRevalidateSkinCss(
  String key,
  Future<String> Function() fetch,
) async {
  final cachedMem = _memory[key];
  if (cachedMem != null) {
    if (_revalidatedKeys.add(key)) {
      unawaited(
        _fetchAndCache(key, fetch).then<void>((_) {}, onError: (Object _) {}),
      );
    }
    return cachedMem;
  }
  final cachedDisk = await _readDisk(key);
  if (cachedDisk != null) {
    if (_revalidatedKeys.add(key)) {
      unawaited(
        _fetchAndCache(key, fetch).then<void>((_) {}, onError: (Object _) {}),
      );
    }
    return cachedDisk;
  }
  _revalidatedKeys.add(key);
  return _fetchAndCache(key, fetch);
}
