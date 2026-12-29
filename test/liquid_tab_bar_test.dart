import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/widgets/liquid_glass.dart';

void main() {
  testWidgets('floating tabs respect safe area, badges and reduced motion', (
    tester,
  ) async {
    var selected = 0;
    for (final dark in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? JinhuanTheme.dark : JinhuanTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              viewPadding: EdgeInsets.only(bottom: 34),
              textScaler: TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: 320,
                child: StatefulBuilder(
                  builder: (context, update) => NativeIosLiquidTabBar(
                    items: [
                      for (final label in ['图廊', '群聊', '猜词', '我的'])
                        NativeLiquidTabItem(
                          label: label,
                          sfSymbol: 'circle',
                          selectedSfSymbol: 'circle.fill',
                          fallbackIcon: Icons.circle,
                          badgeCount: label == '群聊' ? 105 : 0,
                        ),
                    ],
                    selectedIndex: selected,
                    onSelected: (index) => update(() => selected = index),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('99+'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.byType(NativeIosLiquidTabBar)).dy -
            tester.getBottomLeft(find.byType(BackdropFilter)).dy,
        44,
      );
      await tester.tap(find.text(dark ? '我的' : '群聊'));
      await tester.pump();
      expect(selected, dark ? 3 : 1);
      expect(
        tester.widget<AnimatedAlign>(find.byType(AnimatedAlign)).duration,
        Duration.zero,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
