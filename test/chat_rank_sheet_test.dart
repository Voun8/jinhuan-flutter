import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/data/models/chat_model.dart';
import 'package:jinhuan_app/features/chat/chat_rank_sheet.dart';

class _RankApi extends JinhuanApiClient {
  _RankApi(this.result) : super(baseUrl: 'https://52dmeme.com');

  final Map<String, dynamic> Function(String period, String metric) result;

  @override
  Future<Map<String, dynamic>> getGroupActivity(
    int groupId, {
    required String period,
    required String metric,
  }) async => result(period, metric);
}

Future<void> _openRank(WidgetTester tester, _RankApi api) async {
  await tester.binding.setSurfaceSize(const Size(320, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [jinhuanApiClientProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: JinhuanTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) =>
                    const ChatRankSheet(group: ChatGroup(id: 1, name: '测试群')),
              ),
              child: const Text('打开水群榜'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开水群榜'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('keeps nickname and score columns aligned on a narrow screen', (
    tester,
  ) async {
    const longName = '很长很长的群聊昵称用于验证单行截断效果';
    await _openRank(
      tester,
      _RankApi(
        (period, metric) => {
          'today': '2026-12-03',
          'mineRank': 10,
          'mine': {'messages': 2},
          'leaders': [
            for (var rank = 1; rank <= 10; rank++)
              {
                'name': rank == 9 ? longName : '群友 $rank',
                'messages': rank == 10 ? 2 : 12009 - rank,
              },
          ],
        },
      ),
    );

    expect(find.text('2026-12-03 04:00 至次日 04:00 · 北京时间'), findsOneWidget);
    expect(find.text('我：2 条 · 第 10 名'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -260));
    await tester.pumpAndSettle();

    final ninth = find.text(longName).hitTestable();
    final tenth = find.text('群友 10').hitTestable();
    expect(tester.getTopLeft(ninth).dx, tester.getTopLeft(tenth).dx);
    expect(tester.widget<Text>(ninth).maxLines, 1);
    expect(tester.widget<Text>(ninth).overflow, TextOverflow.ellipsis);
    expect(
      tester.getTopRight(find.text('12000 条').hitTestable()).dx,
      tester.getTopRight(find.text('2 条').hitTestable()).dx,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('formats daily times and cumulative top-three counts', (
    tester,
  ) async {
    final requests = <(String, String)>[];
    final time = DateTime.utc(2026, 12, 2, 22, 3, 4);
    await _openRank(
      tester,
      _RankApi((period, metric) {
        requests.add((period, metric));
        return {
          'today': '2026-12-03',
          'mineRank': 0,
          'leaders': [
            if (metric == 'early')
              {
                'name': '群友',
                'value': period == 'today'
                    ? time.millisecondsSinceEpoch ~/ 1000
                    : 8,
              },
          ],
        };
      }),
    );

    expect(find.text('本周期还没有有效发言'), findsOneWidget);
    await tester.tap(find.text('最早发言'));
    await tester.pumpAndSettle();
    expect(find.text('06:03:04'), findsOneWidget);

    await tester.tap(find.text('总榜'));
    await tester.pumpAndSettle();
    expect(find.text('累计每日进入前三的次数 · 每天北京时间 04:00 结算后更新'), findsOneWidget);
    expect(find.text('8 次前三'), findsOneWidget);
    expect(find.text('我：暂未上榜'), findsOneWidget);

    await tester.tap(find.text('最晚发言'));
    await tester.pumpAndSettle();
    expect(find.text('尚无已结算的每日前三记录'), findsOneWidget);
    expect(requests, [
      ('today', 'count'),
      ('today', 'early'),
      ('all', 'early'),
      ('all', 'late'),
    ]);
  });
}
