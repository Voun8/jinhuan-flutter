import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/gallery_model.dart';

/// Resolves relative media paths returned by 52dmeme.com (e.g. `/img/m/...`)
/// into full HTTPS URLs.
String? resolveJinhuanMediaUrl(String? raw, {String? baseUrl}) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final base = Uri.tryParse(
    baseUrl ?? AppPreferencesState.defaultMainServerUrl,
  );
  final path = Uri.tryParse(trimmed);
  if (base == null || path == null) return null;
  final resolved = base.resolveUri(path);
  return (resolved.scheme == 'http' || resolved.scheme == 'https') &&
          resolved.host.isNotEmpty
      ? resolved.toString()
      : null;
}

enum ConnectionMode { live }

class AppPreferencesState {
  const AppPreferencesState({
    this.connectionMode = ConnectionMode.live,
    this.mainServerUrl = defaultMainServerUrl,
    this.guessServerUrl = defaultGuessServerUrl,
    this.sessionCookie,
    this.guessSessionCookie,
    this.equippedSkinId = 'default',
    this.customTitle = '',
    this.fancyNameEnabled = false,
    this.userBio = '',
    this.equippedAccessories = const [],
    this.galleryContentMode = GalleryContentMode.hide,
    this.cachedUserJson,
    this.guestBrowsing = false,
    this.loaded = false,
  });

  static const String defaultMainServerUrl = 'https://52dmeme.com';
  static const String localMainServerUrl = 'http://127.0.0.1:8787';
  static const String defaultGuessServerUrl = 'https://52dmeme.com';

  final ConnectionMode connectionMode;
  final String mainServerUrl;
  final String guessServerUrl;
  final String? sessionCookie;
  final String? guessSessionCookie;
  final String equippedSkinId;
  final String customTitle;
  final bool fancyNameEnabled;
  final String userBio;
  final List<String> equippedAccessories;
  final GalleryContentMode galleryContentMode;
  final String? cachedUserJson;
  final bool guestBrowsing;
  final bool loaded;

  bool get isDemoMode => false;
  bool get isLiveMode => true;

  AppPreferencesState copyWith({
    ConnectionMode? connectionMode,
    String? mainServerUrl,
    String? guessServerUrl,
    String? sessionCookie,
    bool clearSessionCookie = false,
    String? guessSessionCookie,
    bool clearGuessSessionCookie = false,
    String? equippedSkinId,
    String? customTitle,
    bool? fancyNameEnabled,
    String? userBio,
    List<String>? equippedAccessories,
    GalleryContentMode? galleryContentMode,
    String? cachedUserJson,
    bool clearCachedUserJson = false,
    bool? guestBrowsing,
    bool? loaded,
  }) {
    return AppPreferencesState(
      connectionMode: connectionMode ?? this.connectionMode,
      mainServerUrl: mainServerUrl ?? this.mainServerUrl,
      guessServerUrl: guessServerUrl ?? this.guessServerUrl,
      sessionCookie: clearSessionCookie
          ? null
          : (sessionCookie ?? this.sessionCookie),
      guessSessionCookie: clearGuessSessionCookie
          ? null
          : (guessSessionCookie ?? this.guessSessionCookie),
      equippedSkinId: equippedSkinId ?? this.equippedSkinId,
      customTitle: customTitle ?? this.customTitle,
      fancyNameEnabled: fancyNameEnabled ?? this.fancyNameEnabled,
      userBio: userBio ?? this.userBio,
      equippedAccessories: equippedAccessories ?? this.equippedAccessories,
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
  static const _kEquippedSkinId = 'jh_equipped_skin_id';
  static const _kCustomTitle = 'jh_custom_title';
  static const _kFancyNameEnabled = 'jh_fancy_name_enabled';
  static const _kUserBio = 'jh_user_bio';
  static const _kEquippedAccessories = 'jh_equipped_accessories';
  static const _kGalleryContentMode = 'jh_gallery_content_mode';
  static const _kCachedUserJson = 'jh_cached_user_json';
  static const _kGuestBrowsing = 'jh_guest_browsing';

  AppPreferencesState _readFromPrefs(SharedPreferences prefs) {
    return AppPreferencesState(
      connectionMode: ConnectionMode.live,
      mainServerUrl: AppPreferencesState.defaultMainServerUrl,
      guessServerUrl: AppPreferencesState.defaultGuessServerUrl,
      sessionCookie: prefs.getString(_kSessionCookie),
      guessSessionCookie: prefs.getString(_kGuessSessionCookie),
      equippedSkinId: prefs.getString(_kEquippedSkinId) ?? 'default',
      customTitle: prefs.getString(_kCustomTitle) ?? '',
      fancyNameEnabled: prefs.getBool(_kFancyNameEnabled) ?? false,
      userBio: prefs.getString(_kUserBio) ?? '',
      equippedAccessories:
          prefs.getStringList(_kEquippedAccessories) ?? const [],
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
    } catch (_) {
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

  Future<void> setGuessSessionCookie(String? cookie) async {
    if (cookie == null || cookie.trim().isEmpty) {
      state = state.copyWith(clearGuessSessionCookie: true);
      final prefs = await _safePrefs();
      await prefs?.remove(_kGuessSessionCookie);
      return;
    }
    final trimmed = cookie.trim();
    state = state.copyWith(guessSessionCookie: trimmed);
    final prefs = await _safePrefs();
    await prefs?.setString(_kGuessSessionCookie, trimmed);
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

  Future<void> setEquippedSkinId(String skinId) async {
    state = state.copyWith(equippedSkinId: skinId);
    final prefs = await _safePrefs();
    await prefs?.setString(_kEquippedSkinId, skinId);
  }

  Future<void> setGalleryContentMode(GalleryContentMode mode) async {
    state = state.copyWith(galleryContentMode: mode);
    final prefs = await _safePrefs();
    await prefs?.setString(_kGalleryContentMode, mode.name);
  }

  Future<void> setCustomTitle(String title) async {
    final clean = title.trim();
    state = state.copyWith(customTitle: clean);
    final prefs = await _safePrefs();
    await prefs?.setString(_kCustomTitle, clean);
  }

  Future<void> setFancyNameEnabled(bool enabled) async {
    state = state.copyWith(fancyNameEnabled: enabled);
    final prefs = await _safePrefs();
    await prefs?.setBool(_kFancyNameEnabled, enabled);
  }

  Future<void> setUserBio(String bio) async {
    final clean = bio.trim();
    state = state.copyWith(userBio: clean);
    final prefs = await _safePrefs();
    await prefs?.setString(_kUserBio, clean);
  }

  Future<void> setEquippedAccessories(List<String> accessories) async {
    final next = List<String>.unmodifiable(accessories);
    state = state.copyWith(equippedAccessories: next);
    final prefs = await _safePrefs();
    await prefs?.setStringList(_kEquippedAccessories, next);
  }

  Future<SharedPreferences?> _safePrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }
}

final preloadedPrefsProvider = Provider<SharedPreferences?>((ref) => null);

final appPreferencesProvider =
    NotifierProvider<AppPreferencesNotifier, AppPreferencesState>(
      AppPreferencesNotifier.new,
    );
