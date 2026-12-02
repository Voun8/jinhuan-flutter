import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/theme/theme_provider.dart';
import 'package:jinhuan_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpMobileApp(
    WidgetTester tester, {
    ProviderContainer? container,
  }) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    if (container != null) {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const JinhuanApp(),
        ),
      );
    } else {
      await tester.pumpWidget(const ProviderScope(child: JinhuanApp()));
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('All 5 mobile tabs render cleanly at 390x844 without overflow', (
    WidgetTester tester,
  ) async {
    await pumpMobileApp(tester);

    // Tab 0: Gallery (图廊)
    expect(find.byKey(const Key('nav_tab_0')), findsOneWidget);
    expect(find.text('图廊'), findsWidgets);
    expect(find.text('周一早会精神状态实拍'), findsWidgets);

    // Tab 1: Chat (聊一聊)
    await tester.tap(find.byKey(const Key('nav_tab_1')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('迷友群'), findsOneWidget);

    // Tab 2: Guess (猜词)
    await tester.tap(find.byKey(const Key('nav_tab_2')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('猜词大厅'), findsOneWidget);
    expect(find.text('普通猜词'), findsOneWidget);
    expect(find.text('卧底画家'), findsOneWidget);

    // Tab 3: Fish Valley (鱼鱼谷)
    await tester.tap(find.byKey(const Key('nav_tab_3')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('鱼鱼谷'), findsWidgets);
    expect(find.textContaining('农田牧场'), findsOneWidget);

    // Tab 4: Profile (我的)
    await tester.tap(find.byKey(const Key('nav_tab_4')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('摸鱼小欢'), findsWidgets);
    expect(find.textContaining('装扮工坊'), findsWidgets);

    expect(tester.takeException(), isNull);
  });

  testWidgets('Demo Mode interactions: Chat room, Fish Valley gift, Boss Key, Skins Studio', (
    WidgetTester tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await pumpMobileApp(tester, container: container);

    // 1. Open Chat tab -> open 迷友群 chat room
    await tester.tap(find.byKey(const Key('nav_tab_1')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('迷友群'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('站长发福利啦'), findsWidgets);

    // Navigate back to Chat hub
    final navState = tester.state<NavigatorState>(find.byType(Navigator).last);
    navState.pop();
    await tester.pump(const Duration(milliseconds: 300));

    // 2. Open Fish Valley tab -> claim 1,000,000 D币 welcome gift
    await tester.tap(find.byKey(const Key('nav_tab_3')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('立即领取'), findsOneWidget);
    await tester.tap(find.text('立即领取'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('立即领取'), findsNothing);

    // 3. Toggle Boss Key -> Feishu disguise renders and can be dismissed
    container.read(bossKeyProvider.notifier).enable();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('工作文档 / 飞书项目周报'), findsOneWidget);
    container.read(bossKeyProvider.notifier).disable();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('工作文档 / 飞书项目周报'), findsNothing);

    // 4. Toggle Dark Theme via themeModeProvider
    await container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
    await tester.pump(const Duration(milliseconds: 200));
    expect(container.read(themeModeProvider), ThemeMode.dark);

    // 5. Open Profile -> tap into Skins Studio
    await tester.tap(find.byKey(const Key('nav_tab_4')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final skinsEntry = find.textContaining('社区装扮工坊').first;
    await tester.ensureVisible(skinsEntry);
    await tester.pump();
    await tester.tap(skinsEntry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('气泡皮肤'), findsWidgets);

    expect(tester.takeException(), isNull);
  });
}
