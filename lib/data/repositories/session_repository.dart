import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../mock_data/demo_seed.dart';
import '../models/skin_model.dart';
import '../models/user_model.dart';

class SessionState {
  const SessionState({
    required this.currentUser,
    this.isLoggedIn = true,
    this.connectionMode = ConnectionMode.demo,
    this.mainServerUrl = AppPreferencesState.defaultMainServerUrl,
    this.guessServerUrl = AppPreferencesState.defaultGuessServerUrl,
    this.isBusy = false,
    this.statusMessage,
    this.errorMessage,
    this.allUsers = const [],
    this.skinsCatalog = const [],
    this.authConfig = const AuthConfig(),
  });

  final JinhuanUser currentUser;
  final bool isLoggedIn;
  final ConnectionMode connectionMode;
  final String mainServerUrl;
  final String guessServerUrl;
  final bool isBusy;
  final String? statusMessage;
  final String? errorMessage;
  final List<JinhuanUser> allUsers;
  final List<CommunitySkinItem> skinsCatalog;
  final AuthConfig authConfig;

  bool get isDemoMode => connectionMode == ConnectionMode.demo;

  SessionState copyWith({
    JinhuanUser? currentUser,
    bool? isLoggedIn,
    ConnectionMode? connectionMode,
    String? mainServerUrl,
    String? guessServerUrl,
    bool? isBusy,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
    List<JinhuanUser>? allUsers,
    List<CommunitySkinItem>? skinsCatalog,
    AuthConfig? authConfig,
  }) {
    return SessionState(
      currentUser: currentUser ?? this.currentUser,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      connectionMode: connectionMode ?? this.connectionMode,
      mainServerUrl: mainServerUrl ?? this.mainServerUrl,
      guessServerUrl: guessServerUrl ?? this.guessServerUrl,
      isBusy: isBusy ?? this.isBusy,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      allUsers: allUsers ?? this.allUsers,
      skinsCatalog: skinsCatalog ?? this.skinsCatalog,
      authConfig: authConfig ?? this.authConfig,
    );
  }
}

class SessionNotifier extends Notifier<SessionState> {
  @override
  SessionState build() {
    final prefs = ref.watch(appPreferencesProvider);
    final seeded = DemoSeed.currentUser;
    final hydratedUser = seeded.copyWith(
      bio: prefs.userBio.isNotEmpty ? prefs.userBio : seeded.bio,
      deco: seeded.deco.copyWith(
        bubbleSkin: prefs.equippedSkinId,
        title: prefs.customTitle,
        fancyName: prefs.fancyNameEnabled,
        accessories: prefs.equippedAccessories,
      ),
    );
    return SessionState(
      currentUser: hydratedUser,
      isLoggedIn: prefs.isDemoMode || (prefs.sessionCookie?.isNotEmpty ?? false),
      connectionMode: prefs.connectionMode,
      mainServerUrl: prefs.mainServerUrl,
      guessServerUrl: prefs.guessServerUrl,
      allUsers: DemoSeed.allUsers,
      skinsCatalog: DemoSeed.buildSkinsCatalog(),
    );
  }

  Future<void> switchConnectionMode(ConnectionMode mode) async {
    await ref.read(appPreferencesProvider.notifier).setConnectionMode(mode);
    if (mode == ConnectionMode.demo) {
      state = state.copyWith(
        connectionMode: mode,
        isLoggedIn: true,
        clearError: true,
        statusMessage: '已切换至离线体验模式（全部功能立即可玩）',
      );
      return;
    }

    state = state.copyWith(
      connectionMode: mode,
      isBusy: true,
      clearError: true,
      statusMessage: '正在探测尽欢服务器...',
    );
    await probeLiveServer();
  }

  Future<void> updateServerUrls({
    String? mainServerUrl,
    String? guessServerUrl,
  }) async {
    final prefsNotifier = ref.read(appPreferencesProvider.notifier);
    if (mainServerUrl != null) {
      await prefsNotifier.setMainServerUrl(mainServerUrl);
    }
    if (guessServerUrl != null) {
      await prefsNotifier.setGuessServerUrl(guessServerUrl);
    }
    state = state.copyWith(
      mainServerUrl: mainServerUrl ?? state.mainServerUrl,
      guessServerUrl: guessServerUrl ?? state.guessServerUrl,
      statusMessage: '服务器地址已保存',
      clearError: true,
    );
  }

  Future<void> probeLiveServer() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final config = await api.getAuthConfig();
      final me = await api.getMe();
      state = state.copyWith(
        isBusy: false,
        authConfig: config,
        currentUser: me ?? state.currentUser,
        isLoggedIn: me != null,
        statusMessage: me != null
            ? '已连接服务器：${me.displayName}'
            : '服务器可达，请选择登录方式',
      );
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: '无法连接 ${state.mainServerUrl}：$e（可切回离线体验模式）',
      );
    }
  }

  Future<bool> loginDev({
    required String key,
    required String username,
    int trustLevel = 3,
    bool isAdmin = false,
  }) async {
    if (state.isDemoMode) {
      final updated = state.currentUser.copyWith(
        username: username.trim().isEmpty ? state.currentUser.username : username.trim(),
        name: username.trim().isEmpty ? state.currentUser.name : username.trim(),
        trustLevel: trustLevel,
        isAdmin: isAdmin,
      );
      state = state.copyWith(
        currentUser: updated,
        isLoggedIn: true,
        statusMessage: 'Demo 身份已更新为 ${updated.displayName}',
        clearError: true,
      );
      return true;
    }

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final sid = await api.devLogin(
        key: key,
        username: username,
        trustLevel: trustLevel,
        isAdmin: isAdmin,
      );
      if (sid != null) {
        await ref.read(appPreferencesProvider.notifier).setSessionCookie(sid);
      }
      final refreshedApi = ref.read(jinhuanApiClientProvider);
      final me = await refreshedApi.getMe();
      state = state.copyWith(
        isBusy: false,
        isLoggedIn: true,
        currentUser: me ?? state.currentUser.copyWith(username: username, name: username),
        statusMessage: '开发口令登录成功',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: '开发登录失败：$e',
      );
      return false;
    }
  }

  Future<bool> loginEmail({
    required String email,
    required String password,
  }) async {
    if (state.isDemoMode) {
      state = state.copyWith(
        isLoggedIn: true,
        statusMessage: '离线模式下已保持登录',
        clearError: true,
      );
      return true;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final sid = await api.emailLogin(email: email, password: password);
      if (sid != null) {
        await ref.read(appPreferencesProvider.notifier).setSessionCookie(sid);
      }
      final me = await ref.read(jinhuanApiClientProvider).getMe();
      state = state.copyWith(
        isBusy: false,
        isLoggedIn: true,
        currentUser: me ?? state.currentUser,
        statusMessage: '邮箱登录成功',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: '邮箱登录失败：$e',
      );
      return false;
    }
  }

  Future<void> loginWithSessionCookie(String rawCookie) async {
    await ref.read(appPreferencesProvider.notifier).setSessionCookie(rawCookie);
    if (!state.isDemoMode) {
      await probeLiveServer();
    } else {
      state = state.copyWith(statusMessage: 'Session Cookie 已保存');
    }
  }

  Future<void> logout() async {
    if (!state.isDemoMode) {
      try {
        await ref.read(jinhuanApiClientProvider).logout();
      } catch (_) {}
      await ref.read(appPreferencesProvider.notifier).clearSessions();
      state = state.copyWith(
        isLoggedIn: false,
        statusMessage: '已退出登录',
      );
      return;
    }
    state = state.copyWith(
      statusMessage: '当前为离线 Demo 模式，已刷新本地体验身份',
    );
  }

  Future<void> equipSkin(String skinId) async {
    final skin = state.skinsCatalog.where((s) => s.id == skinId).firstOrNull;
    if (skin != null && !skin.unlocked) {
      state = state.copyWith(errorMessage: '请先使用 D币 解锁「${skin.name}」');
      return;
    }
    final nextDeco = state.currentUser.deco.copyWith(bubbleSkin: skinId);
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(deco: nextDeco),
      statusMessage: '已装备气泡皮肤：${skin?.name ?? skinId}',
      clearError: true,
    );
    await ref.read(appPreferencesProvider.notifier).setEquippedSkinId(skinId);
    await _syncProfileIfLive(deco: nextDeco);
  }

  Future<bool> unlockSkin(String skinId) async {
    final idx = state.skinsCatalog.indexWhere((s) => s.id == skinId);
    if (idx < 0) return false;
    final item = state.skinsCatalog[idx];
    if (item.unlocked) return true;
    if (state.currentUser.coins < item.priceCoins) {
      state = state.copyWith(
        errorMessage: 'D币不足，需要 ${item.priceCoins} D币',
      );
      return false;
    }
    final updatedCatalog = [...state.skinsCatalog];
    updatedCatalog[idx] = item.copyWith(unlocked: true);
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(
        coins: state.currentUser.coins - item.priceCoins,
      ),
      skinsCatalog: updatedCatalog,
      statusMessage: '已解锁「${item.name}」（-${item.priceCoins} D币）',
      clearError: true,
    );
    return true;
  }

  Future<void> updateCustomTitle(String title) async {
    final trimmed = title.trim();
    final clipped = trimmed.length > 8 ? trimmed.substring(0, 8) : trimmed;
    final nextDeco = state.currentUser.deco.copyWith(title: clipped);
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(deco: nextDeco),
      statusMessage: clipped.isEmpty ? '已清除自定义称号' : '称号已更新为「$clipped」',
      clearError: true,
    );
    await ref.read(appPreferencesProvider.notifier).setCustomTitle(clipped);
    await _syncProfileIfLive(deco: nextDeco);
  }

  Future<void> toggleFancyName(bool enabled) async {
    final nextDeco = state.currentUser.deco.copyWith(fancyName: enabled);
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(deco: nextDeco),
      statusMessage: enabled ? '已开启炫彩昵称 ✨' : '已关闭炫彩昵称',
      clearError: true,
    );
    await ref.read(appPreferencesProvider.notifier).setFancyNameEnabled(enabled);
    await _syncProfileIfLive(deco: nextDeco);
  }

  Future<void> toggleAccessory(String accessoryId) async {
    final current = List<String>.from(state.currentUser.deco.accessories);
    if (current.contains(accessoryId)) {
      current.remove(accessoryId);
    } else {
      current.add(accessoryId);
    }
    final nextDeco = state.currentUser.deco.copyWith(accessories: current);
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(deco: nextDeco),
      clearError: true,
    );
    await ref
        .read(appPreferencesProvider.notifier)
        .setEquippedAccessories(current);
    await _syncProfileIfLive(deco: nextDeco);
  }

  Future<void> updateProfile({String? name, String? bio}) async {
    final nextUser = state.currentUser.copyWith(
      name: (name != null && name.trim().isNotEmpty) ? name.trim() : null,
      bio: bio?.trim(),
    );
    state = state.copyWith(
      currentUser: nextUser,
      statusMessage: '个人资料已更新',
      clearError: true,
    );
    if (bio != null) {
      await ref.read(appPreferencesProvider.notifier).setUserBio(bio.trim());
    }
    await _syncProfileIfLive(nick: nextUser.name, bio: nextUser.bio);
  }

  void adjustCoins(int delta) {
    final nextCoins = (state.currentUser.coins + delta).clamp(0, 999999999);
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(coins: nextCoins),
    );
  }

  void setCoins(int coins) {
    state = state.copyWith(
      currentUser: state.currentUser.copyWith(
        coins: coins.clamp(0, 999999999),
      ),
    );
  }

  Future<void> _syncProfileIfLive({
    String? nick,
    String? bio,
    UserDeco? deco,
  }) async {
    if (state.isDemoMode) return;
    try {
      await ref.read(jinhuanApiClientProvider).updateProfile(
        nick: nick,
        bio: bio,
        deco: deco,
      );
    } catch (_) {
      // Keep optimistic local state when server unreachable.
    }
  }
}

final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(
  SessionNotifier.new,
);
