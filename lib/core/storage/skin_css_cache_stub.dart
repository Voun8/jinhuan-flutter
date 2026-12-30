import 'dart:async';

final Map<String, String> _memory = {};
final Map<String, Future<String>> _inflight = {};
final Set<String> _revalidatedKeys = {};

Future<String> _fetchAndCache(String key, Future<String> Function() fetch) {
  final existing = _inflight[key];
  if (existing != null) return existing;
  final future = fetch().then((text) {
    if (text.isNotEmpty) _memory[key] = text;
    return text;
  }).whenComplete(() => _inflight.remove(key));
  _inflight[key] = future;
  return future;
}

/// Web 端仅使用内存缓存不可变皮肤 CSS。
Future<String> getImmutableSkinCss(
  String key,
  Future<String> Function() fetch,
) async {
  final cached = _memory[key];
  if (cached != null) return cached;
  return _fetchAndCache(key, fetch);
}

/// Web 端仅使用内存缓存静态皮肤文本，每会话后台静默刷新一次。
Future<String> getStaleWhileRevalidateSkinCss(
  String key,
  Future<String> Function() fetch,
) async {
  final cached = _memory[key];
  if (cached != null) {
    if (_revalidatedKeys.add(key)) {
      unawaited(
        _fetchAndCache(key, fetch).then<void>((_) {}, onError: (Object _) {}),
      );
    }
    return cached;
  }
  _revalidatedKeys.add(key);
  return _fetchAndCache(key, fetch);
}
