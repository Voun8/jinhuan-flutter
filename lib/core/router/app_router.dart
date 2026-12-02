import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/repositories/chat_repository.dart';
import '../../features/chat/chat_hub_screen.dart';
import '../../features/fish_valley/fish_valley_screen.dart';
import '../../features/gallery/gallery_screen.dart';
import '../../features/guess/guess_hub_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/skins/skins_studio_screen.dart';
import '../theme/jinhuan_colors.dart';
import '../theme/jinhuan_theme.dart';
import '../widgets/jinhuan_ui_kit.dart';

abstract final class AppRoutes {
  static const String gallery = '/gallery';
  static const String chat = '/chat';
  static const String guess = '/guess';
  static const String valley = '/valley';
  static const String profile = '/profile';
  static const String skins = '/skins';
}

GoRouter createAppRouter({String initialLocation = AppRoutes.gallery}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return JinhuanAppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.gallery,
                builder: (context, state) => const GalleryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.chat,
                builder: (context, state) => const ChatHubScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.guess,
                builder: (context, state) => const GuessHubScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.valley,
                builder: (context, state) => const FishValleyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.skins,
        builder: (context, state) => const SkinsStudioScreen(),
      ),
    ],
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = createAppRouter();
  ref.onDispose(router.dispose);
  return router;
});

class JinhuanAppShell extends ConsumerWidget {
  const JinhuanAppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _items = [
    (label: '图廊', icon: LucideIcons.layoutGrid),
    (label: '聊一聊', icon: LucideIcons.messageCircle),
    (label: '猜词', icon: LucideIcons.sparkles),
    (label: '鱼鱼谷', icon: LucideIcons.fish),
    (label: '我的', icon: LucideIcons.user),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;
    final unreadChatCount = ref.watch(
      chatProvider.select((s) => s.totalUnreadCount),
    );
    final currentIndex = navigationShell.currentIndex;

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.28 : 0.06),
              blurRadius: 18,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: JinhuanGlassBar(
          showTopBorder: true,
          blurSigma: 18,
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 58,
              child: Row(
                children: List.generate(_items.length, (index) {
                  final item = _items[index];
                  final selected = index == currentIndex;
                  final badge = index == 1 ? unreadChatCount : 0;

                  return Expanded(
                    child: _NavTabItem(
                      key: Key('nav_tab_$index'),
                      label: item.label,
                      icon: item.icon,
                      selected: selected,
                      badgeCount: badge,
                      onTap: () {
                        navigationShell.goBranch(
                          index,
                          initialLocation: index == currentIndex,
                        );
                      },
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.badgeCount,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final fg = selected ? p.primary : p.text3;

    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: EdgeInsets.symmetric(
                      horizontal: selected ? 14 : 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? p.primarySoft : Colors.transparent,
                      borderRadius: BorderRadius.circular(
                        JinhuanColors.radiusPill,
                      ),
                    ),
                    child: Icon(icon, size: 20, color: fg),
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -4,
                      top: -3,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: p.like,
                          borderRadius: BorderRadius.circular(
                            JinhuanColors.radiusPill,
                          ),
                          border: Border.all(color: p.surface, width: 1.4),
                        ),
                        child: Center(
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            style: JinhuanTheme.tabular(
                              const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
