import 'dart:convert';

import 'package:flutter/foundation.dart';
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
    this.skinsSourceHash = '',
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

  /// 当前社区装扮目录的 `source` 哈希，用于对照 `/api/community-skins/status` 增量热更新。
  final String skinsSourceHash;
  final AuthConfig authConfig;

  String get mainServerUrl => AppPreferencesState.defaultMainServerUrl;
  String get guessServerUrl => AppPreferencesState.defaultGuessServerUrl;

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
    String? skinsSourceHash,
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
      skinsSourceHash: skinsSourceHash ?? this.skinsSourceHash,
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
      if (decoded is Map) {
        final user = JinhuanUser.fromJson(Map<String, dynamic>.from(decoded));
        if (user.id > 0) return user;
      }
    } catch (e) {
      debugPrint('SessionNotifier 解析本地用户快照失败: $e');
    }
    return null;
  }

  /// 直接序列化完整 `user.toJson()`，保留全部字段（发图/回应/评论/徽章/权限/新手门控等）。
  void _cacheUserSnapshot(JinhuanUser user) {
    try {
      final encoded = jsonEncode(user.toJson());
      ref.read(appPreferencesProvider.notifier).setCachedUserJson(encoded);
    } catch (e) {
      debugPrint('SessionNotifier 写入本地用户快照失败: $e');
    }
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

  /// 两阶段刷新会话：先等 `/api/me` 立即落稳登录态，再并发拉取配置、钱包、完整资料与社区装扮。
  Future<void> refreshSession() async {
    final silent = state.isLoggedIn;
    if (!silent) {
      state = state.copyWith(isBusy: true, clearError: true);
    }
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final configFuture = api.getAuthConfig().catchError((Object e) {
        debugPrint('读取认证配置失败: $e');
        return state.authConfig;
      });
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

      // 第一阶段：立即发布已登录态并落盘快照。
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
        api.getWalletBalance().catchError((Object e) {
          debugPrint('拉取 D币钱包失败: $e');
          return me.coins;
        }),
        api.getUserProfile(me.username).catchError((Object e) {
          debugPrint('拉取完整个人资料失败: $e');
          return null;
        }),
        _fetchSkinsIfChanged(api).catchError((Object e) {
          debugPrint('拉取社区装扮目录失败: $e');
          return (source: state.skinsSourceHash, skins: state.skinsCatalog);
        }),
      ]);
      if (!ref.mounted) return;

      final config = results[0] as AuthConfig;
      final realCoins = results[1] as int;
      final full = results[2] as JinhuanUser?;
      final skinsResult =
          results[3] as ({String source, List<CommunitySkinItem> skins});

      final enriched = _mergeFullProfile(me, full, realCoins);
      final latest = state.currentUser;
      final fullUser = enriched.copyWith(
        deco: latest.id == me.id ? latest.deco : enriched.deco,
      );
      _cacheUserSnapshot(fullUser);
      state = state.copyWith(
        currentUser: fullUser,
        isLoggedIn: true,
        isBusy: false,
        isHydrated: true,
        authConfig: config,
        skinsCatalog: skinsResult.skins,
        skinsSourceHash: skinsResult.source,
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

  /// 通过 `/api/community-skins/status` 对比 `source` 哈希，仅在目录变化或本地为空时拉取全量目录。
  Future<bool> syncCommunitySkins({bool force = false}) async {
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final result = await _fetchSkinsIfChanged(api, force: force);
      if (!ref.mounted) return false;
      final changed =
          force ||
          result.source != state.skinsSourceHash ||
          result.skins.length != state.skinsCatalog.length;
      state = state.copyWith(
        skinsCatalog: result.skins,
        skinsSourceHash: result.source,
      );
      return changed;
    } catch (e) {
      debugPrint('检查社区装扮更新失败: $e');
      return false;
    }
  }

  Future<({String source, List<CommunitySkinItem> skins})> _fetchSkinsIfChanged(
    JinhuanApiClient api, {
    bool force = false,
  }) async {
    final hasCorruptComponent = state.skinsCatalog.any(
      (skin) => skin.components.values.any(
        (component) =>
            (component.sha256 == null || component.sha256!.isEmpty) &&
            (component.styleSha256 == null || component.styleSha256!.isEmpty) &&
            (component.styleCss == null || component.styleCss!.isEmpty),
      ),
    );
    if (!force &&
        !hasCorruptComponent &&
        state.skinsCatalog.isNotEmpty &&
        state.skinsSourceHash.isNotEmpty) {
      try {
        final status = await api.getCommunitySkinsStatus();
        final remoteSource = (status['source'] ?? '').toString();
        if (remoteSource.isNotEmpty && remoteSource == state.skinsSourceHash) {
          return (source: state.skinsSourceHash, skins: state.skinsCatalog);
        }
      } catch (e) {
        debugPrint('查询社区装扮哈希失败，回退全量刷新: $e');
      }
    }
    return api.getCommunitySkinsCatalog();
  }

  JinhuanUser _mergeFullProfile(
    JinhuanUser me,
    JinhuanUser? full,
    int realCoins,
  ) {
    final base = full == null
        ? me
        : me.copyWith(
            postsCount: full.postsCount,
            repliesCount: full.repliesCount,
            commentsCount: full.commentsCount,
            bio: full.bio.isNotEmpty ? full.bio : me.bio,
          );
    return base.copyWith(coins: realCoins);
  }

  /// 校验 `sid` 后再落盘 Cookie 并完成用户与装扮水合，彻底避免未验先跳路由闪烁与双倍请求。
  Future<bool> _completeLoginWithSid(
    String sid, {
    required String successLabel,
    String invalidMessage = '登录未返回有效会话，请检查凭据后重试',
  }) async {
    final normalizedSid = sid.trim();
    if (normalizedSid.isEmpty) {
      state = state.copyWith(isBusy: false, errorMessage: invalidMessage);
      return false;
    }
    final serverUrl = ref.read(appPreferencesProvider).mainServerUrl;
    final authedApi = JinhuanApiClient(
      baseUrl: serverUrl,
      sessionCookie: normalizedSid,
    );
    final me = await authedApi.getMe();
    if (!ref.mounted) return false;
    if (me == null) {
      state = state.copyWith(isBusy: false, errorMessage: invalidMessage);
      return false;
    }

    // 校验通过后并发拉取钱包、完整资料与社区装扮，并先更新 `_lastLoadedCookie` 避免 build() 重复触发 refreshSession。
    final results = await Future.wait<Object?>([
      authedApi.getWalletBalance().catchError((Object e) {
        debugPrint('登录后拉取 D币余额失败: $e');
        return me.coins;
      }),
      authedApi.getUserProfile(me.username).catchError((Object e) {
        debugPrint('登录后拉取用户资料失败: $e');
        return null;
      }),
      authedApi.getCommunitySkinsCatalog().catchError((Object e) {
        debugPrint('登录后拉取社区装扮失败: $e');
        return (source: state.skinsSourceHash, skins: state.skinsCatalog);
      }),
    ]);
    if (!ref.mounted) return false;

    final realCoins = results[0] as int;
    final full = results[1] as JinhuanUser?;
    final skinsResult =
        results[2] as ({String source, List<CommunitySkinItem> skins});
    final fullUser = _mergeFullProfile(me, full, realCoins);

    _lastLoadedCookie = normalizedSid;
    _cacheUserSnapshot(fullUser);
    state = state.copyWith(
      isBusy: false,
      isLoggedIn: true,
      isHydrated: true,
      currentUser: fullUser,
      skinsCatalog: skinsResult.skins,
      skinsSourceHash: skinsResult.source,
      statusMessage: successLabel.replaceAll('{name}', fullUser.displayName),
      clearError: true,
    );
    await ref
        .read(appPreferencesProvider.notifier)
        .setSessionCookie(normalizedSid);
    return true;
  }

  /// 仅刷新真实 D币余额。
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
      final updated = state.currentUser.copyWith(coins: realCoins);
      _cacheUserSnapshot(updated);
      state = state.copyWith(currentUser: updated);
    } catch (e) {
      debugPrint('刷新 D币余额失败: $e');
    }
  }

  /// 纯原生尽欢登录名 + 密码登录（`POST /api/auth/password-login`，无需 Turnstile）。
  ///
  /// 若用户输入含 `@` 的邮箱且未提供 Turnstile 令牌，给出清晰原生引导而非静默报 400。
  Future<bool> loginWithAccountPassword({
    required String account,
    required String password,
    String? turnstile,
  }) async {
    final trimmed = account.trim();
    if (trimmed.isEmpty || password.isEmpty) {
      state = state.copyWith(errorMessage: '请输入尽欢登录名与密码');
      return false;
    }

    final isEmail = trimmed.contains('@');
    if (isEmail && (turnstile == null || turnstile.trim().isEmpty)) {
      state = state.copyWith(
        errorMessage:
            '邮箱登录需要网页端人机验证。请改用「尽欢登录名」（可在已登录网页端或客户端“我的 → 登录名与密码设置”中设置），或使用下方导入 sid Cookie 登录。',
      );
      return false;
    }

    if (!isEmail && (trimmed.length < 3 || trimmed.length > 24)) {
      state = state.copyWith(
        errorMessage: '登录名需为 3–24 位（字母、数字、下划线、点或短横线，且非纯数字）',
      );
      return false;
    }
    if (password.length < 8 || password.length > 128) {
      state = state.copyWith(errorMessage: '密码长度需在 8–128 位之间');
      return false;
    }

    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final sid = isEmail
          ? await api.loginWithPassword(
              account: trimmed,
              password: password,
              turnstile: turnstile,
            )
          : await api.loginWithPasswordLogin(
              login: trimmed,
              password: password,
            );
      if (sid == null || sid.isEmpty) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: '登录未返回有效会话，请检查登录名或密码',
        );
        return false;
      }
      return await _completeLoginWithSid(
        sid,
        successLabel: '已登录 {name}',
        invalidMessage: '会话校验未通过，请重新登录',
      );
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(isBusy: false, errorMessage: _friendlyError(e));
      return false;
    }
  }

  /// 校验邮件注册确认令牌并激活登录（`GET /api/auth/token/check` + `POST /api/auth/email/verify`）。
  Future<bool> verifyEmailSignupToken({
    required String token,
    String? invite,
  }) async {
    final cleanToken = token.trim().toLowerCase();
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(cleanToken)) {
      state = state.copyWith(errorMessage: '请输入邮件链接中的 64 位验证令牌');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final valid = await api.checkAuthToken(kind: 'signup', token: cleanToken);
      if (!valid) {
        state = state.copyWith(isBusy: false, errorMessage: '验证令牌无效或已过期');
        return false;
      }
      final sid = await api.verifyEmailSignup(
        token: cleanToken,
        invite: invite,
      );
      if (sid == null || sid.isEmpty) {
        state = state.copyWith(
          isBusy: false,
          statusMessage: '邮箱验证已完成，请使用登录名登录',
        );
        return true;
      }
      return await _completeLoginWithSid(
        sid,
        successLabel: '邮箱已验证，欢迎 {name}',
        invalidMessage: '邮箱验证已完成，但会话未建立，请重试登录',
      );
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(isBusy: false, errorMessage: _friendlyError(e));
      return false;
    }
  }

  /// 使用邮件中的 64 位重置令牌确认重置密码并直接登录（`GET /api/auth/token/check` + `POST /api/auth/reset/confirm`）。
  Future<bool> confirmPasswordReset({
    required String token,
    required String password,
  }) async {
    final cleanToken = token.trim().toLowerCase();
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(cleanToken)) {
      state = state.copyWith(errorMessage: '请输入邮件链接中的 64 位重置令牌');
      return false;
    }
    if (password.length < 8 || password.length > 128) {
      state = state.copyWith(errorMessage: '新密码长度需在 8–128 位之间');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final valid = await api.checkAuthToken(kind: 'reset', token: cleanToken);
      if (!valid) {
        state = state.copyWith(isBusy: false, errorMessage: '重置令牌无效或已过期');
        return false;
      }
      final sid = await api.confirmPasswordReset(
        token: cleanToken,
        password: password,
      );
      if (sid == null || sid.isEmpty) {
        state = state.copyWith(
          isBusy: false,
          statusMessage: '密码已重置，请使用新密码登录',
        );
        return true;
      }
      return await _completeLoginWithSid(
        sid,
        successLabel: '密码已重置并登录 {name}',
        invalidMessage: '密码已重置，请使用新密码重新登录',
      );
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(isBusy: false, errorMessage: _friendlyError(e));
      return false;
    }
  }

  /// 通过 `sid` Cookie 登录：先向 `/api/me` 验证有效后再落盘，防止无效 Cookie 导致路由闪跳。
  Future<bool> loginWithCookie(String rawCookie) async {
    final clean = rawCookie.trim();
    if (clean.isEmpty) {
      state = state.copyWith(errorMessage: '请输入有效的 sid Cookie');
      return false;
    }
    final sidMatch = RegExp(r'(?:^|;\s*)sid=([^;\s]+)').firstMatch(clean);
    final sidValue = sidMatch != null ? sidMatch.group(1)! : clean;
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      return await _completeLoginWithSid(
        sidValue,
        successLabel: '已通过会话同步登录 {name}',
        invalidMessage: 'sid Cookie 无效或已过期，请重新复制',
      );
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(isBusy: false, errorMessage: _friendlyError(e));
      return false;
    }
  }

  Future<void> logout() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await ref.read(jinhuanApiClientProvider).logout();
    } catch (e) {
      debugPrint('通知服务端退出登录失败（将继续清理本地会话）: $e');
    }
    final prefsNotifier = ref.read(appPreferencesProvider.notifier);
    _lastLoadedCookie = '';
    await prefsNotifier.clearSessions();
    await prefsNotifier.setGuestBrowsing(false);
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
    _cacheUserSnapshot(updated);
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

  Future<void> saveCommunityOutfit(UserDeco next) async {
    if (!state.isLoggedIn) throw const JinhuanApiException(message: '请先登录');
    final api = ref.read(jinhuanApiClientProvider);
    final id = state.currentUser.id;
    final response = await api.updateProfile(deco: next);
    if (!ref.mounted ||
        state.currentUser.id != id ||
        ref.read(jinhuanApiClientProvider) != api) {
      throw const JinhuanApiException(message: '登录状态已变化，请重新打开工坊');
    }
    if (!response.containsKey('deco')) {
      throw const JinhuanApiException(message: '服务器未确认装扮，请刷新后重试');
    }
    final saved = UserDeco.fromJson(
      response['deco'] as Map<String, dynamic>?,
      fancy: state.currentUser.deco.fancyName,
    );
    if (saved.community.length != next.community.length ||
        next.community.entries.any((e) => saved.community[e.key] != e.value)) {
      throw const JinhuanApiException(message: '装扮已变化，请刷新后重试');
    }
    final updatedUser = state.currentUser.copyWith(deco:saved);
    _cacheUserSnapshot(updatedUser);
    state = state.copyWith(
      currentUser: updatedUser,
      clearError: true,
    );
  }

  Future<void> equipSkin(String skinId) => equipBubbleSkin(skinId);

  Future<void> updateCustomTitle(String title) => updateDeco(title: title);

  Future<void> toggleFancyName([bool? enabled]) =>
      updateDeco(fancyName: enabled ?? !state.currentUser.deco.fancyName);

  /// 切换内置气泡皮肤，同时清空 `communityBubble` 以便内置皮肤立即生效。
  Future<void> equipBubbleSkin(String skinId) async {
    final nextDeco = state.currentUser.deco.copyWith(
      bubbleSkin: skinId,
      communityBubble: null,
    );
    await _applyAndSyncDeco(nextDeco, successMessage: '已切换气泡样式');
  }

  /// 装备或卸下社区装扮部件（支持 `bubble`/`frame`/`title`/`badge`/`reply` 任意 5 类独立切换）。
  Future<bool> setCommunitySkinPart({
    required String kind,
    String? skinId,
  }) async {
    final current = state.currentUser.deco;
    final nextDeco = switch (kind) {
      'bubble' => current.copyWith(communityBubble: skinId),
      'frame' => current.copyWith(communityFrame: skinId),
      'title' => current.copyWith(communityTitle: skinId),
      'badge' => current.copyWith(communityBadge: skinId),
      'reply' => current.copyWith(communityReply: skinId),
      _ => current,
    };
    return _applyAndSyncDeco(
      nextDeco,
      successMessage: skinId == null ? '已卸下社区装扮' : '已装备社区装扮',
    );
  }

  /// 一键将某个社区装扮包包含的全部部件装备到对应的 5 类槽位，或一键全部卸下。
  Future<bool> toggleCommunitySkinPack(
    CommunitySkinItem item, {
    required bool equip,
  }) async {
    final current = state.currentUser.deco;
    final has = item.components.containsKey;
    final nextDeco = current.copyWith(
      communityBubble: has('bubble')
          ? (equip ? item.id : (current.communityBubble == item.id ? null : current.communityBubble))
          : current.communityBubble,
      communityFrame: has('frame')
          ? (equip ? item.id : (current.communityFrame == item.id ? null : current.communityFrame))
          : current.communityFrame,
      communityTitle: has('title')
          ? (equip ? item.id : (current.communityTitle == item.id ? null : current.communityTitle))
          : current.communityTitle,
      communityBadge: has('badge')
          ? (equip ? item.id : (current.communityBadge == item.id ? null : current.communityBadge))
          : current.communityBadge,
      communityReply: has('reply')
          ? (equip ? item.id : (current.communityReply == item.id ? null : current.communityReply))
          : current.communityReply,
    );
    return _applyAndSyncDeco(
      nextDeco,
      successMessage: equip ? '已应用「${item.name}」' : '已卸下「${item.name}」',
    );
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
    await _applyAndSyncDeco(nextDeco, successMessage: '装扮已保存');
  }

  Future<bool> _applyAndSyncDeco(
    UserDeco nextDeco, {
    required String successMessage,
  }) async {
    final previousUser = state.currentUser;
    final updatedUser = previousUser.copyWith(deco: nextDeco);
    _cacheUserSnapshot(updatedUser);
    state = state.copyWith(
      currentUser: updatedUser,
      statusMessage: successMessage,
      clearError: true,
    );
    if (!state.isLoggedIn) return true;
    try {
      await ref.read(jinhuanApiClientProvider).updateProfile(deco: nextDeco);
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      // 服务端拒绝（如未解锁限定气泡）时回滚本地装扮并透传真实错误。
      _cacheUserSnapshot(previousUser);
      state = state.copyWith(
        currentUser: previousUser,
        errorMessage: _friendlyError(e),
        clearStatus: true,
      );
      return false;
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
