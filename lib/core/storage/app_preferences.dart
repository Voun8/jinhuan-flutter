import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/gallery_model.dart';

/// 将 52dmeme.com 返回的相对媒体路径（例如 `/img/m/...`）解析为完整 HTTP(S) URL。
String? resolveJinhuanMediaUrl(String? raw, {String? baseUrl}) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final base = Uri.tryParse(
    baseUrl ?? AppPreferencesState.defaultMainServerUrl,
  );
  final path = Uri.tryParse(_normalizeJinhuanMediaPath(trimmed));
  if (base == null || path == null) return null;
  final resolved = base.resolveUri(path);
  return (resolved.scheme == 'http' || resolved.scheme == 'https') &&
          resolved.host.isNotEmpty
      ? resolved.toString()
      : null;
}

String _normalizeJinhuanMediaPath(String value) =>
    RegExp(r'^[acdhmq]/').hasMatch(value) ? '/img/$value' : value;

/// 应用本地持久化偏好状态（单一事实来源，仅存会话、内容模式、用户冷启动快照与游客标记）。
class AppPreferencesState {
  const AppPreferencesState({
    this.mainServerUrl = defaultMainServerUrl,
    this.guessServerUrl = defaultGuessServerUrl,
    this.sessionCookie,
    this.guessSessionCookie,
    this.galleryContentMode = GalleryContentMode.hide,
    this.cachedUserJson,
    this.guestBrowsing = false,
    this.loaded = false,
  });

  static const String defaultMainServerUrl = 'https://52dmeme.com';
  static const String defaultGuessServerUrl = 'https://52dmeme.com';

  final String mainServerUrl;
  final String guessServerUrl;
  final String? sessionCookie;

  /// 猜词独立会话 Cookie（兼容 `guess_api_client.dart` 回退读取，默认随主站会话）。
  final String? guessSessionCookie;
  final GalleryContentMode galleryContentMode;
  final String? cachedUserJson;
  final bool guestBrowsing;
  final bool loaded;

  AppPreferencesState copyWith({
    String? mainServerUrl,
    String? guessServerUrl,
    String? sessionCookie,
    bool clearSessionCookie = false,
    String? guessSessionCookie,
    bool clearGuessSessionCookie = false,
    GalleryContentMode? galleryContentMode,
    String? cachedUserJson,
    bool clearCachedUserJson = false,
    bool? guestBrowsing,
    bool? loaded,
  }) {
    return AppPreferencesState(
      mainServerUrl: mainServerUrl ?? this.mainServerUrl,
      guessServerUrl: guessServerUrl ?? this.guessServerUrl,
      sessionCookie: clearSessionCookie
          ? null
          : (sessionCookie ?? this.sessionCookie),
      guessSessionCookie: clearGuessSessionCookie
          ? null
          : (guessSessionCookie ?? this.guessSessionCookie),
      galleryContentMode: galleryContentMode ?? this.galleryContentMode,
      cachedUserJson: clearCachedUserJson
          ? null
          : (cachedUserJson ?? this.cachedUserJson),
      guestBrowsing: guestBrowsing ?? this.guestBrowsing,
      loaded: loaded ?? this.loaded,
    );
  }
}

class AppPreferencesNotifier extends Notifier<AppPreferencesState> {
  static const _kSessionCookie = 'jh_session_cookie';
  static const _kGuessSessionCookie = 'jh_guess_session_cookie';
  static const _kGalleryContentMode = 'jh_gallery_content_mode';
  static const _kCachedUserJson = 'jh_cached_user_json';
  static const _kGuestBrowsing = 'jh_guest_browsing';

  AppPreferencesState _readFromPrefs(SharedPreferences prefs) {
    return AppPreferencesState(
      mainServerUrl: AppPreferencesState.defaultMainServerUrl,
      guessServerUrl: AppPreferencesState.defaultGuessServerUrl,
      sessionCookie: prefs.getString(_kSessionCookie),
      guessSessionCookie: prefs.getString(_kGuessSessionCookie),
      galleryContentMode:
          GalleryContentMode.values
              .where(
                (mode) => mode.name == prefs.getString(_kGalleryContentMode),
              )
              .firstOrNull ??
          GalleryContentMode.hide,
      cachedUserJson: prefs.getString(_kCachedUserJson),
      guestBrowsing: prefs.getBool(_kGuestBrowsing) ?? false,
      loaded: true,
    );
  }

  @override
  AppPreferencesState build() {
    final preloaded = ref.watch(preloadedPrefsProvider);
    if (preloaded != null) {
      return _readFromPrefs(preloaded);
    }
    Future<void>.microtask(hydrate);
    return const AppPreferencesState();
  }

  Future<void> hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      state = _readFromPrefs(prefs);
    } catch (e) {
      debugPrint('AppPreferencesNotifier 初始化读取失败: $e');
      if (!ref.mounted) return;
      state = state.copyWith(loaded: true);
    }
  }

  Future<void> setCachedUserJson(String? jsonText) async {
    if (jsonText == null || jsonText.trim().isEmpty) {
      state = state.copyWith(clearCachedUserJson: true);
      final prefs = await _safePrefs();
      await prefs?.remove(_kCachedUserJson);
      return;
    }
    state = state.copyWith(cachedUserJson: jsonText);
    final prefs = await _safePrefs();
    await prefs?.setString(_kCachedUserJson, jsonText);
  }

  Future<void> setGuestBrowsing(bool enabled) async {
    state = state.copyWith(guestBrowsing: enabled);
    final prefs = await _safePrefs();
    await prefs?.setBool(_kGuestBrowsing, enabled);
  }

  Future<void> setSessionCookie(String? cookie) async {
    if (cookie == null || cookie.trim().isEmpty) {
      state = state.copyWith(clearSessionCookie: true);
      final prefs = await _safePrefs();
      await prefs?.remove(_kSessionCookie);
      return;
    }
    final trimmed = cookie.trim();
    state = state.copyWith(sessionCookie: trimmed);
    final prefs = await _safePrefs();
    await prefs?.setString(_kSessionCookie, trimmed);
  }

  Future<void> clearSessions() async {
    state = state.copyWith(
      clearSessionCookie: true,
      clearGuessSessionCookie: true,
      clearCachedUserJson: true,
    );
    final prefs = await _safePrefs();
    await prefs?.remove(_kSessionCookie);
    await prefs?.remove(_kGuessSessionCookie);
    await prefs?.remove(_kCachedUserJson);
  }

  Future<void> setGalleryContentMode(GalleryContentMode mode) async {
    state = state.copyWith(galleryContentMode: mode);
    final prefs = await _safePrefs();
    await prefs?.setString(_kGalleryContentMode, mode.name);
  }

  Future<SharedPreferences?> _safePrefs() async {
    final preloaded = ref.read(preloadedPrefsProvider);
    if (preloaded != null) return preloaded;
    try {
      return await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('AppPreferencesNotifier 获取 SharedPreferences 失败: $e');
      return null;
    }
  }
}

final preloadedPrefsProvider = Provider<SharedPreferences?>((ref) => null);

final appPreferencesProvider =
    NotifierProvider<AppPreferencesNotifier, AppPreferencesState>(
      AppPreferencesNotifier.new,
    );
