import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../models/skin_model.dart';
import '../models/user_model.dart';

class SessionState {
  const SessionState({
    required this.currentUser,
    this.isLoggedIn = false,
    this.isBusy = false,
    this.isHydrated = false,
    this.statusMessage,
    this.errorMessage,
    this.skinsCatalog = const [],
    this.authConfig = const AuthConfig(),
  });

  static const JinhuanUser guestUser = JinhuanUser(
    id: 0,
    username: 'guest',
    name: '未登录',
    trustLevel: 0,
    coins: 0,
    bio: '登录尽欢账号，同步你的图廊、群聊与 D币钱包',
  );

  final JinhuanUser currentUser;
  final bool isLoggedIn;
  final bool isBusy;
  final bool isHydrated;
  final String? statusMessage;
  final String? errorMessage;
  final List<CommunitySkinItem> skinsCatalog;
  final AuthConfig authConfig;

  String get mainServerUrl => AppPreferencesState.defaultMainServerUrl;
  String get guessServerUrl => AppPreferencesState.defaultGuessServerUrl;
  bool get isDemoMode => false;

  SessionState copyWith({
    JinhuanUser? currentUser,
    bool? isLoggedIn,
    bool? isBusy,
    bool? isHydrated,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
    List<CommunitySkinItem>? skinsCatalog,
    AuthConfig? authConfig,
  }) {
    return SessionState(
      currentUser: currentUser ?? this.currentUser,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      isBusy: isBusy ?? this.isBusy,
      isHydrated: isHydrated ?? this.isHydrated,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      skinsCatalog: skinsCatalog ?? this.skinsCatalog,
      authConfig: authConfig ?? this.authConfig,
    );
  }
}

class SessionNotifier extends Notifier<SessionState> {
  String? _lastLoadedCookie;

  JinhuanUser? _decodeCachedUser(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final user = JinhuanUser.fromJson(decoded);
        if (user.id > 0) return user;
      }
    } catch (_) {}
    return null;
  }

  void _cacheUserSnapshot(JinhuanUser user) {
    try {
      final encoded = jsonEncode({
        'id': user.id,
        'username': user.username,
        'name': user.name,
        'avatar': user.avatar,
        'trust_level': user.trustLevel,
        'is_admin': user.isAdmin,
        'coins': user.coins,
        'bio': user.bio,
        'fancy': user.deco.fancyName,
        'deco': user.deco.toJson(),
      });
      ref.read(appPreferencesProvider.notifier).setCachedUserJson(encoded);
    } catch (_) {}
  }

  @override
  SessionState build() {
    final auth = ref.watch(
      appPreferencesProvider.select(
        (prefs) => (
          loaded: prefs.loaded,
          cookie: prefs.sessionCookie ?? '',
        ),
      ),
    );
    if (auth.loaded && _lastLoadedCookie != auth.cookie) {
      _lastLoadedCookie = auth.cookie;
      Future<void>.microtask(refreshSession);
    }
    final cachedUser = auth.cookie.isNotEmpty
        ? _decodeCachedUser(ref.read(appPreferencesProvider).cachedUserJson)
        : null;
    if (cachedUser != null) {
      return SessionState(
        currentUser: cachedUser,
        isLoggedIn: true,
        isBusy: false,
        isHydrated: true,
      );
    }
    return const SessionState(
      currentUser: SessionState.guestUser,
      isLoggedIn: false,
      isBusy: false,
      isHydrated: false,
    );
  }

  /// Refreshes `/api/me` first so logged-in UI settles immediately, then fetches
  /// auth config, wallet balance, full profile, and community skins concurrently.
  Future<void> refreshSession() async {
    final silent = state.isLoggedIn;
    if (!silent) {
      state = state.copyWith(isBusy: true, clearError: true);
    }
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final configFuture = api.getAuthConfig().catchError((_) => state.authConfig);
      final me = await api.getMe();
      if (!ref.mounted) return;

      if (me == null) {
        final config = await configFuture;
        if (!ref.mounted) return;
        final prefsNotifier = ref.read(appPreferencesProvider.notifier);
        if (ref.read(appPreferencesProvider).sessionCookie?.isNotEmpty ==
            true) {
          // 清理已失效的本地会话 Cookie，避免路由误判为已登录而跳过登录页。
          _lastLoadedCookie = '';
          await prefsNotifier.clearSessions();
        } else {
          await prefsNotifier.setCachedUserJson(null);
        }
        if (!ref.mounted) return;
        state = state.copyWith(
          currentUser: SessionState.guestUser,
          isLoggedIn: false,
          isBusy: false,
          isHydrated: true,
          authConfig: config,
          clearStatus: true,
        );
        return;
      }

      // Immediately publish authenticated state so startup never stalls on secondary calls.
      _cacheUserSnapshot(me);
      state = state.copyWith(
        currentUser: me,
        isLoggedIn: true,
        isBusy: false,
        isHydrated: true,
        clearError: true,
      );

      final results = await Future.wait<Object?>([
        configFuture,
        api.getWalletBalance().catchError((_) => me.coins),
        api.getUserProfile(me.username).catchError((_) => null),
        api.getCommunitySkins().catchError((_) => state.skinsCatalog),
      ]);
      if (!ref.mounted) return;

      final config = results[0] as AuthConfig;
      final realCoins = results[1] as int;
      final full = results[2] as JinhuanUser?;
      final skins = results[3] as List<CommunitySkinItem>;

      JinhuanUser enriched = me;
      if (full != null) {
        enriched = me.copyWith(
          postsCount: full.postsCount,
          repliesCount: full.repliesCount,
          commentsCount: full.commentsCount,
          bio: full.bio.isNotEmpty ? full.bio : me.bio,
        );
      }
      final latest = state.currentUser;
      final fullUser = enriched.copyWith(
        coins: realCoins,
        deco: latest.id == me.id ? latest.deco : enriched.deco,
      );
      _cacheUserSnapshot(fullUser);
      state = state.copyWith(
        currentUser: fullUser,
        isLoggedIn: true,
        isBusy: false,
        isHydrated: true,
        authConfig: config,
        skinsCatalog: skins,
        clearError: true,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isBusy: false,
        isHydrated: true,
        errorMessage: _friendlyError(e),
      );
    }
  }

  /// Refreshes ONLY the real D币 wallet balance from `/api/farm/wallet`.
  Future<void> refreshWalletBalance() async {
    if (!state.isLoggedIn) return;
    final userId = state.currentUser.id;
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final realCoins = await api.getWalletBalance();
      if (!ref.mounted ||
          !state.isLoggedIn ||
          state.currentUser.id != userId ||
          !identical(api, ref.read(jinhuanApiClientProvider))) {
        return;
      }
      state = state.copyWith(
        currentUser: state.currentUser.copyWith(coins: realCoins),
      );
    } catch (_) {}
  }

  /// Live account + password login against `https://52dmeme.com`:
  /// - Non-email login name (3–24 chars) -> `POST /api/auth/password-login` (no Turnstile).
  /// - Email (`@`) -> `POST /api/auth/login`.
  Future<bool> loginWithAccountPassword({
    required String account,
    required String password,
    String? turnstile,
  }) async {
    final trimmed = account.trim();
    if (trimmed.isEmpty || password.isEmpty) {
      state = state.copyWith(errorMessage: '请输入登录名或邮箱以及密码');
      return false;
    }

    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final bool isEmail = trimmed.contains('@');
      final String? sid;
      if (!isEmail) {
        if (trimmed.length < 3 || trimmed.length > 24) {
          state = state.copyWith(
            isBusy: false,
            errorMessage: '登录名需为 3–24 位（字母、数字、下划线、点或短横线）',
          );
          return false;
        }
        if (password.length < 8 || password.length > 128) {
          state = state.copyWith(
            isBusy: false,
            errorMessage: '密码长度需在 8–128 位之间',
          );
          return false;
        }
        sid = await api.loginWithPasswordLogin(
          login: trimmed,
          password: password,
        );
      } else {
        if (password.length < 8 || password.length > 128) {
          state = state.copyWith(
            isBusy: false,
            errorMessage: '密码长度需在 8–128 位之间',
          );
          return false;
        }
        sid = await api.loginWithPassword(
          account: trimmed,
          password: password,
          turnstile: turnstile,
        );
      }

      if (sid != null && sid.isNotEmpty) {
        await ref.read(appPreferencesProvider.notifier).setSessionCookie(sid);
        _lastLoadedCookie = sid;
      }

      // Immediately hydrate real `/api/me` and real `/api/farm/wallet` balance.
      final authedApi = JinhuanApiClient(
        baseUrl: AppPreferencesState.defaultMainServerUrl,
        sessionCookie: sid ?? ref.read(appPreferencesProvider).sessionCookie,
      );
      final me = await authedApi.getMe();
      if (me == null) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: '登录未返回有效会话，请检查账号或密码',
        );
        return false;
      }

      int realCoins = me.coins;
      try {
        realCoins = await authedApi.getWalletBalance();
      } catch (_) {}

      List<CommunitySkinItem> skins = state.skinsCatalog;
      try {
        skins = await authedApi.getCommunitySkins();
      } catch (_) {}

      if (!ref.mounted) return false;
      final fullUser = me.copyWith(coins: realCoins);
      state = state.copyWith(
        isBusy: false,
        isLoggedIn: true,
        isHydrated: true,
        currentUser: fullUser,
        skinsCatalog: skins,
        statusMessage: '已登录 ${fullUser.displayName}',
        clearError: true,
      );
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(isBusy: false, errorMessage: _friendlyError(e));
      return false;
    }
  }

  Future<bool> loginEmail({
    required String email,
    required String password,
    String? turnstile,
  }) {
    return loginWithAccountPassword(
      account: email,
      password: password,
      turnstile: turnstile,
    );
  }

  Future<bool> registerAccount({
    required String email,
    required String handle,
    required String password,
    String nick = '',
    String? invite,
    String? turnstile,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    final trimmedHandle = handle.trim();
    if (!trimmedEmail.contains('@')) {
      state = state.copyWith(errorMessage: '请输入有效的邮箱地址');
      return false;
    }
    if (trimmedHandle.length < 3 || trimmedHandle.length > 20) {
      state = state.copyWith(errorMessage: '用户名需为 3–20 位');
      return false;
    }
    if (password.length < 8 || password.length > 128) {
      state = state.copyWith(errorMessage: '密码长度需在 8–128 位之间');
      return false;
    }

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      await api.registerAccount(
        email: trimmedEmail,
        handle: trimmedHandle,
        password: password,
        nick: nick.trim(),
        invite: invite,
        turnstile: turnstile,
      );
      state = state.copyWith(
        isBusy: false,
        statusMessage: '验证邮件已发送至 $trimmedEmail，请查收邮件完成激活',
        clearError: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: _friendlyError(e));
      return false;
    }
  }

  Future<bool> requestPasswordReset({
    required String email,
    String? turnstile,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!trimmedEmail.contains('@')) {
      state = state.copyWith(errorMessage: '请输入注册邮箱');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      await api.requestPasswordReset(email: trimmedEmail, turnstile: turnstile);
      state = state.copyWith(
        isBusy: false,
        statusMessage: '如该邮箱已注册，重置邮件已发送至 $trimmedEmail',
        clearError: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: _friendlyError(e));
      return false;
    }
  }

  Future<bool> confirmPasswordReset({
    required String token,
    required String password,
  }) async {
    if (token.trim().isEmpty || password.length < 8) {
      state = state.copyWith(errorMessage: '请输入有效的重置令牌与至少 8 位新密码');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final sid = await api.confirmPasswordReset(
        token: token.trim(),
        password: password,
      );
      if (sid != null && sid.isNotEmpty) {
        await ref.read(appPreferencesProvider.notifier).setSessionCookie(sid);
        _lastLoadedCookie = sid;
        await refreshSession();
      } else {
        state = state.copyWith(isBusy: false, statusMessage: '密码已重置，请重新登录');
      }
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: _friendlyError(e));
      return false;
    }
  }

  Future<bool> loginWithCookie(String rawCookie) async {
    final clean = rawCookie.trim();
    if (clean.isEmpty) {
      state = state.copyWith(errorMessage: '请输入有效的 sid Cookie');
      return false;
    }
    final sidValue = clean.startsWith('sid=') ? clean.substring(4) : clean;
    await ref.read(appPreferencesProvider.notifier).setSessionCookie(sidValue);
    _lastLoadedCookie = sidValue;
    await refreshSession();
    return state.isLoggedIn;
  }

  Future<void> logout() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await ref.read(jinhuanApiClientProvider).logout();
    } catch (_) {}
    final prefsNotifier = ref.read(appPreferencesProvider.notifier);
    await prefsNotifier.clearSessions();
    await prefsNotifier.setGuestBrowsing(false);
    _lastLoadedCookie = '';
    if (!ref.mounted) return;
    state = state.copyWith(
      isBusy: false,
      isLoggedIn: false,
      currentUser: SessionState.guestUser,
      statusMessage: '已退出登录',
    );
  }

  Future<void> updateProfile({String? nick, String? bio}) async {
    if (!state.isLoggedIn) return;
    final nextNick = nick?.trim();
    final nextBio = bio?.trim();
    final updated = state.currentUser.copyWith(
      name: (nextNick != null && nextNick.isNotEmpty)
          ? nextNick
          : state.currentUser.name,
      bio: nextBio ?? state.currentUser.bio,
    );
    state = state.copyWith(currentUser: updated, clearError: true);
    try {
      await ref
          .read(jinhuanApiClientProvider)
          .updateProfile(nick: nextNick, bio: nextBio);
      state = state.copyWith(statusMessage: '个人资料已同步');
    } catch (e) {
      state = state.copyWith(errorMessage: _friendlyError(e));
    }
  }

  Future<void> equipSkin(String skinId) => equipBubbleSkin(skinId);

  Future<void> updateCustomTitle(String title) => updateDeco(title: title);

  Future<void> toggleFancyName([bool? enabled]) =>
      updateDeco(fancyName: enabled ?? !state.currentUser.deco.fancyName);

  Future<void> equipBubbleSkin(String skinId) async {
    final nextDeco = state.currentUser.deco.copyWith(bubbleSkin: skinId);
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(deco: nextDeco),
      statusMessage: '已切换气泡样式',
      clearError: true,
    );
    await ref.read(appPreferencesProvider.notifier).setEquippedSkinId(skinId);
    if (state.isLoggedIn) {
      try {
        await ref.read(jinhuanApiClientProvider).updateProfile(deco: nextDeco);
      } catch (e) {
        state = state.copyWith(errorMessage: _friendlyError(e));
      }
    }
  }

  Future<void> updateDeco({
    String? bubbleSkin,
    String? title,
    bool? fancyName,
    int? badgeTier,
    List<String>? accessories,
  }) async {
    final nextDeco = state.currentUser.deco.copyWith(
      bubbleSkin: bubbleSkin,
      title: title,
      fancyName: fancyName,
      badgeTier: badgeTier,
      accessories: accessories,
    );
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(deco: nextDeco),
      statusMessage: '装扮已保存',
      clearError: true,
    );
    if (state.isLoggedIn) {
      try {
        await ref.read(jinhuanApiClientProvider).updateProfile(deco: nextDeco);
      } catch (e) {
        state = state.copyWith(errorMessage: _friendlyError(e));
      }
    }
  }

  void adjustCoins(int delta) {
    final nextCoins = (state.currentUser.coins + delta).clamp(0, 999999999);
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(coins: nextCoins),
    );
  }

  Future<bool> unlockSkin(String skinId) async {
    await equipBubbleSkin(skinId);
    return true;
  }

  Future<void> toggleAccessory(String accessoryId) async {
    final current = List<String>.from(state.currentUser.deco.accessories);
    if (current.contains(accessoryId)) {
      current.remove(accessoryId);
    } else {
      current.add(accessoryId);
    }
    await updateDeco(accessories: current);
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearStatus: true);
  }

  String _friendlyError(Object e) {
    if (e is JinhuanApiException) return e.message;
    return e.toString().replaceFirst('Exception: ', '');
  }
}

final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(
  SessionNotifier.new,
);
