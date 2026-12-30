import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../features/autumn/autumn_screen.dart';
import '../../features/bottles/bottles_screen.dart';
import '../../features/chat/chat_hub_screen.dart';
import '../../features/gallery/gallery_screen.dart';
import '../../features/guess/guess_hub_screen.dart';
import '../../features/profile/login_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/road/road_screen.dart';
import '../../features/skins/skins_studio_screen.dart';
import '../storage/app_preferences.dart';
import '../update/app_update_dialog.dart';
import '../widgets/liquid_glass.dart';

abstract final class JinhuanRoutes {
  static const String login = '/login';
  static const String gallery = '/gallery';
  static const String chat = '/chat';
  static const String guess = '/guess';
  static const String profile = '/profile';
  static const String skins = '/skins';
  static const String bottles = '/bottles';
  static const String road = '/road';
  static const String autumn = '/autumn';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final galleryBranchKey = GlobalKey<NavigatorState>(debugLabel: 'gallery');
  final chatBranchKey = GlobalKey<NavigatorState>(debugLabel: 'chat');
  final profileBranchKey = GlobalKey<NavigatorState>(debugLabel: 'profile');

  final authRefresh = ValueNotifier<int>(0);
  ref.listen<bool>(sessionProvider.select((s) => s.isLoggedIn), (_, _) {
    authRefresh.value++;
  });
  ref.listen<String?>(
    appPreferencesProvider.select((p) => p.sessionCookie),
    (_, _) {
      authRefresh.value++;
    },
  );
  ref.listen<bool>(appPreferencesProvider.select((p) => p.guestBrowsing), (_, _) {
    authRefresh.value++;
  });
  ref.listen<bool>(appPreferencesProvider.select((p) => p.loaded), (_, _) {
    authRefresh.value++;
  });

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    observers: [jinhuanRootRouteObserver],
    refreshListenable: authRefresh,
    initialLocation: JinhuanRoutes.gallery,
    redirect: (context, state) {
      final prefs = ref.read(appPreferencesProvider);
      final session = ref.read(sessionProvider);
      if (!prefs.loaded) return null;
      final hasSession =
          session.isLoggedIn || (prefs.sessionCookie?.isNotEmpty == true);
      final goingLogin = state.matchedLocation == JinhuanRoutes.login;
      if (!hasSession && !prefs.guestBrowsing) {
        return goingLogin ? null : JinhuanRoutes.login;
      }
      if (hasSession && goingLogin) {
        return JinhuanRoutes.gallery;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: JinhuanRoutes.login,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const LoginScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return JinhuanAppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            navigatorKey: galleryBranchKey,
            routes: [
              GoRoute(
                path: JinhuanRoutes.gallery,
                builder: (context, state) => const GalleryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: chatBranchKey,
            routes: [
              GoRoute(
                path: JinhuanRoutes.chat,
                builder: (context, state) => const ChatHubScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: profileBranchKey,
            routes: [
              GoRoute(
                path: JinhuanRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: JinhuanRoutes.guess,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const GuessHubScreen(),
      ),
      GoRoute(
        path: JinhuanRoutes.skins,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SkinsStudioScreen(),
      ),
      GoRoute(
        path: JinhuanRoutes.bottles,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const BottlesScreen(),
      ),
      GoRoute(
        path: JinhuanRoutes.road,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const RoadScreen(),
      ),
      GoRoute(
        path: JinhuanRoutes.autumn,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const AutumnScreen(),
      ),
    ],
  );

  ref.onDispose(() {
    authRefresh.dispose();
    router.dispose();
  });
  return router;
});

/// Clean 4-tab iOS 26 shell backed by a real native `UITabBar` Liquid Glass dock
/// on iOS, and a minimalist floating glass pill on Android/Web/macOS.
class JinhuanAppShell extends ConsumerWidget {
  const JinhuanAppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    scheduleStartupUpdateCheck(context, ref);
    final unreadChatCount = ref.watch(
      chatProvider.select((s) => s.totalUnread),
    );

    final items = <NativeLiquidTabItem>[
      const NativeLiquidTabItem(
        label: '图廊',
        sfSymbol: 'photo.on.rectangle.angled',
        selectedSfSymbol: 'photo.fill.on.rectangle.fill',
        fallbackIcon: LucideIcons.layoutGrid,
      ),
      NativeLiquidTabItem(
        label: '群聊',
        sfSymbol: 'bubble.left.and.bubble.right',
        selectedSfSymbol: 'bubble.left.and.bubble.right.fill',
        fallbackIcon: LucideIcons.messageCircle,
        badgeCount: unreadChatCount,
      ),
      const NativeLiquidTabItem(
        label: '我的',
        sfSymbol: 'person.crop.circle',
        selectedSfSymbol: 'person.crop.circle.fill',
        fallbackIcon: CupertinoIcons.person_crop_circle,
      ),
    ];

    return Scaffold(
      extendBody: true,
      body: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        switchInCurve: const Cubic(0.22, 1.0, 0.36, 1.0),
        transitionBuilder: (child, animation) {
          final offset = Tween<Offset>(
            begin: const Offset(0.012, 0),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        child: KeyedSubtree(
          key: ValueKey<int>(navigationShell.currentIndex),
          child: navigationShell,
        ),
      ),
      bottomNavigationBar: NativeIosLiquidTabBar(
        items: items,
        selectedIndex: navigationShell.currentIndex,
        onSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
      ),
    );
  }
}
