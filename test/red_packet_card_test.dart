import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/widgets/red_packet_card.dart';

void main() {
  testWidgets(
    'red packet card distinguishes status and keeps actions separate',
    (tester) async {
      var details = 0;
      var quickRepeats = 0;

      Future<void> show(RedPacketStatus status, {bool busy = false}) =>
          tester.pumpWidget(
            MaterialApp(
              theme: JinhuanTheme.dark,
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
                child: Scaffold(
                  body: Center(
                    child: RedPacketCard(
                      width: 220,
                      prompt: '摸鱼大吉',
                      kind: RedPacketKind.phrase,
                      status: status,
                      amountLabel: '123,456 D币',
                      remainingText: '剩 3/8 份',
                      isQuickRepeating: busy,
                      onTap: () => details++,
                      onQuickRepeat: () => quickRepeats++,
                    ),
                  ),
                ),
              ),
            ),
          );

      await show(RedPacketStatus.active);
      expect(find.text('待领取'), findsOneWidget);
      await tester.tap(find.text('一键复读'));
      expect(quickRepeats, 1);
      expect(details, 0);
      await tester.tap(find.text('摸鱼大吉'));
      expect(details, 1);

      await show(RedPacketStatus.active, busy: true);
      await tester.tap(find.text('正在复读…'));
      expect(quickRepeats, 1);
      expect(details, 1);

      for (final (status, label) in [
        (RedPacketStatus.claimed, '已领取'),
        (RedPacketStatus.exhausted, '已领完'),
        (RedPacketStatus.expired, '已过期'),
      ]) {
        await show(status);
        expect(find.text(label), findsOneWidget);
        expect(find.text('一键复读'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
