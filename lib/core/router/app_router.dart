import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/repositories/chat_repository.dart';
import '../../features/chat/chat_hub_screen.dart';
import '../../features/gallery/gallery_screen.dart';
import '../../features/guess/guess_hub_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/skins/skins_studio_screen.dart';
import '../update/app_update_dialog.dart';
import '../widgets/liquid_glass.dart';

abstract final class JinhuanRoutes {
  static const String gallery = '/gallery';
  static const String chat = '/chat';
  static const String guess = '/guess';
  static const String profile = '/profile';
  static const String skins = '/skins';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final galleryBranchKey = GlobalKey<NavigatorState>(debugLabel: 'gallery');
  final chatBranchKey = GlobalKey<NavigatorState>(debugLabel: 'chat');
  final guessBranchKey = GlobalKey<NavigatorState>(debugLabel: 'guess');
  final profileBranchKey = GlobalKey<NavigatorState>(debugLabel: 'profile');

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    observers: [jinhuanRootRouteObserver],
    initialLocation: JinhuanRoutes.gallery,
    routes: [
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
            navigatorKey: guessBranchKey,
            routes: [
              GoRoute(
                path: JinhuanRoutes.guess,
                builder: (context, state) => const GuessHubScreen(),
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
        path: JinhuanRoutes.skins,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SkinsStudioScreen(),
      ),
    ],
  );

  ref.onDispose(router.dispose);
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
        label: '猜词',
        sfSymbol: 'sparkles',
        selectedSfSymbol: 'sparkles',
        fallbackIcon: LucideIcons.sparkles,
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
      body: navigationShell,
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
