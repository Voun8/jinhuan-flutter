import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/main.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_image_viewer.dart';
import 'package:jinhuan_app/data/models/gallery_model.dart';
import 'package:jinhuan_app/features/profile/auth_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('tapping an enlarged picture returns to its previous page', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showJinhuanImageViewer(
                  context,
                  images: const [MemeMediaItem()],
                ),
                child: const Text('打开图片'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开图片'));
    await tester.pumpAndSettle();
    expect(find.text('查看图片'), findsOneWidget);
    await tester.tap(find.byType(InteractiveViewer));
    await tester.pumpAndSettle();
    expect(find.text('打开图片'), findsOneWidget);
  });

  testWidgets('swipes through images and pans the zoomed image', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showJinhuanImageViewer(
                  context,
                  images: const [
                    MemeMediaItem(),
                    MemeMediaItem(),
                    MemeMediaItem(),
                  ],
                  initialIndex: 1,
                ),
                child: const Text('打开图片'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开图片'));
    await tester.pumpAndSettle();
    final pages = find.byType(PageView);
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.fling(pages, const Offset(-250, 0), 700);
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    await tester.fling(pages, const Offset(250, 0), 700);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);

    final focused = find.byWidgetPredicate(
      (widget) =>
          widget is InteractiveViewer &&
          widget.transformationController != null,
    );
    final transform = tester
        .widget<InteractiveViewer>(focused)
        .transformationController!;
    transform.value = Matrix4.diagonal3Values(2, 2, 1);
    await tester.pump();
    await tester.fling(pages, const Offset(-225, 0), 700);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(transform.value.getTranslation().x, lessThan(0));

    await tester.tap(find.text('上一张'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    expect(Matrix4.identity(), transform.value);
  });

  testWidgets('account fields stay usable with the iOS keyboard inset', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: JinhuanTheme.light.copyWith(platform: TargetPlatform.iOS),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () => showJinhuanAuthSheet(context),
                  child: const Text('打开登录'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开登录'));
    await tester.pumpAndSettle();
    expect(find.byType(UiKitView), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));
    await tester.tap(find.byType(TextField).last);
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'some-password');
    expect(find.byType(TextField).last.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'JinhuanApp renders clean 4-tab Apple iOS 26 shell without Fish Valley or Boss Key',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const ProviderScope(child: JinhuanApp()));
      await tester.pump(const Duration(milliseconds: 300));

      // Tab 0: Gallery (Douyin-style vertical swipe default)
      expect(find.text('最新'), findsOneWidget);
      expect(find.text('最热'), findsOneWidget);
      expect(find.text('精选'), findsOneWidget);
      expect(find.text('图廊'), findsWidgets);
      expect(find.text('群聊'), findsWidgets);
      expect(find.text('猜词'), findsWidgets);
      expect(find.text('我的'), findsWidgets);

      // Ensure removed features are completely gone
      expect(find.text('鱼鱼谷'), findsNothing);
      expect(find.textContaining('老板键'), findsNothing);
      expect(find.textContaining('飞书'), findsNothing);
      expect(find.textContaining('演示模式'), findsNothing);

      // Switch across all 4 tabs cleanly
      await tester.tap(find.text('群聊').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('登录尽欢加入群聊'), findsOneWidget);

      await tester.tap(find.text('猜词').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('实时猜词'), findsOneWidget);
      expect(find.text('卧底画板'), findsOneWidget);

      await tester.tap(find.text('我的').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('社区装扮工坊'), findsOneWidget);
      expect(find.text('账号密码登录'), findsOneWidget);
      expect(find.text('连接模式与站点配置'), findsNothing);
    },
  );
}
