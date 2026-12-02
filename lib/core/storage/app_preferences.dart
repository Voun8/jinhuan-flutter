import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ConnectionMode { demo, live }

class AppPreferencesState {
  const AppPreferencesState({
    this.connectionMode = ConnectionMode.demo,
    this.mainServerUrl = defaultMainServerUrl,
    this.guessServerUrl = defaultGuessServerUrl,
    this.sessionCookie,
    this.guessSessionCookie,
    this.equippedSkinId = 'pine',
    this.customTitle = '摸鱼圣体',
    this.fancyNameEnabled = true,
    this.userBio = '摸鱼片刻，尽欢就好。',
    this.equippedAccessories = const ['badge_moyu_lv4', 'frame_pine_leaf'],
    this.loaded = false,
  });

  static const String defaultMainServerUrl = 'https://52dmeme.com';
  static const String localMainServerUrl = 'http://127.0.0.1:8787';
  static const String defaultGuessServerUrl = 'http://127.0.0.1:8799';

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
  final bool loaded;

  bool get isDemoMode => connectionMode == ConnectionMode.demo;
  bool get isLiveMode => connectionMode == ConnectionMode.live;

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
      loaded: loaded ?? this.loaded,
    );
  }
}

class AppPreferencesNotifier extends Notifier<AppPreferencesState> {
  static const _kConnectionMode = 'jh_connection_mode';
  static const _kMainServerUrl = 'jh_main_server_url';
  static const _kGuessServerUrl = 'jh_guess_server_url';
  static const _kSessionCookie = 'jh_session_cookie';
  static const _kGuessSessionCookie = 'jh_guess_session_cookie';
  static const _kEquippedSkinId = 'jh_equipped_skin_id';
  static const _kCustomTitle = 'jh_custom_title';
  static const _kFancyNameEnabled = 'jh_fancy_name_enabled';
  static const _kUserBio = 'jh_user_bio';
  static const _kEquippedAccessories = 'jh_equipped_accessories';

  @override
  AppPreferencesState build() {
    Future<void>.microtask(hydrate);
    return const AppPreferencesState();
  }

  Future<void> hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      final modeStr = prefs.getString(_kConnectionMode);
      final mode = modeStr == 'live'
          ? ConnectionMode.live
          : ConnectionMode.demo;
      state = state.copyWith(
        connectionMode: mode,
        mainServerUrl:
            prefs.getString(_kMainServerUrl) ??
            AppPreferencesState.defaultMainServerUrl,
        guessServerUrl:
            prefs.getString(_kGuessServerUrl) ??
            AppPreferencesState.defaultGuessServerUrl,
        sessionCookie: prefs.getString(_kSessionCookie),
        guessSessionCookie: prefs.getString(_kGuessSessionCookie),
        equippedSkinId: prefs.getString(_kEquippedSkinId) ?? 'pine',
        customTitle: prefs.getString(_kCustomTitle) ?? '摸鱼圣体',
        fancyNameEnabled: prefs.getBool(_kFancyNameEnabled) ?? true,
        userBio: prefs.getString(_kUserBio) ?? '摸鱼片刻，尽欢就好。',
        equippedAccessories:
            prefs.getStringList(_kEquippedAccessories) ??
            const ['badge_moyu_lv4', 'frame_pine_leaf'],
        loaded: true,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(loaded: true);
    }
  }

  Future<void> setConnectionMode(ConnectionMode mode) async {
    state = state.copyWith(connectionMode: mode);
    final prefs = await _safePrefs();
    await prefs?.setString(
      _kConnectionMode,
      mode == ConnectionMode.live ? 'live' : 'demo',
    );
  }

  Future<void> setMainServerUrl(String url) async {
    final normalized = _normalizeUrl(url);
    state = state.copyWith(mainServerUrl: normalized);
    final prefs = await _safePrefs();
    await prefs?.setString(_kMainServerUrl, normalized);
  }

  Future<void> setGuessServerUrl(String url) async {
    final normalized = _normalizeUrl(url);
    state = state.copyWith(guessServerUrl: normalized);
    final prefs = await _safePrefs();
    await prefs?.setString(_kGuessServerUrl, normalized);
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
    );
    final prefs = await _safePrefs();
    await prefs?.remove(_kSessionCookie);
    await prefs?.remove(_kGuessSessionCookie);
  }

  Future<void> setEquippedSkinId(String skinId) async {
    state = state.copyWith(equippedSkinId: skinId);
    final prefs = await _safePrefs();
    await prefs?.setString(_kEquippedSkinId, skinId);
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

  String _normalizeUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.isEmpty) {
      return AppPreferencesState.defaultMainServerUrl;
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }
    return trimmed;
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesNotifier, AppPreferencesState>(
      AppPreferencesNotifier.new,
    );
