import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/features/draw/draw_data.dart';
import 'package:jinhuan_app/features/draw/draw_reveal.dart';

const _previewDirectory = String.fromEnvironment('DRAW_PREVIEW_DIR');
const _captureKey = ValueKey('draw-preview');

DrawCard _card(String rarity, {String id = 'card-1'}) => DrawCard({
  'id': id,
  'name': '$rarity 星河旅人',
  'rarity': rarity,
  'theme_name': '尽欢群像',
  'score': 98,
  'title': '星光与你 · 典藏形态',
  'is_new': true,
  'palette': ['#293858', '#12172b', '#e5c779'],
});

Future<void> _open(
  WidgetTester tester,
  List<DrawCard> cards, {
  bool reduceMotion = false,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      child: RepaintBoundary(
        key: _captureKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: Scaffold(
            backgroundColor: const Color(0xffece8f0),
            appBar: AppBar(title: const Text('尽欢群聊')),
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => DrawRevealDialog.open(
                    context,
                    cards: cards,
                    title: '传说棱镜包',
                  ),
                  child: const Text('打开结果'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开结果'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (_previewDirectory.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_previewDirectory/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    if (_previewDirectory.isEmpty) return;
    final font = File('C:/Windows/Fonts/msyh.ttc');
    if (!font.existsSync()) return;
    final bytes = ByteData.sublistView(font.readAsBytesSync());
    for (final family in ['Ahem', 'Roboto']) {
      await (FontLoader(family)..addFont(Future.value(bytes))).load();
    }
  });

  testWidgets(
    'SSR reveals in a modal, supports replay and safe early dismissal',
    (tester) async {
      await _open(tester, [_card('SSR')]);
      final route = ModalRoute.of(
        tester.element(find.byType(DrawRevealDialog)),
      );
      expect(route, isA<RawDialogRoute<void>>());
      expect(route!.opaque, isFalse);
      expect(find.text('SSR 星河旅人'), findsNothing);
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byKey(const ValueKey('draw-rarity-splash')), findsOneWidget);
      await _capture(tester, 'draw-ssr-charge');
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('SSR 星河旅人'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '完成'))
            .onPressed,
        isNotNull,
      );
      await _capture(tester, 'draw-ssr-reveal');
      await tester.tap(find.text('跳过动画'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重播演出'));
      await tester.pump();
      expect(find.text('SSR 星河旅人'), findsNothing);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 20));
      expect(find.text('打开结果').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'UR holds its hologram before landing and can skip to the next card',
    (tester) async {
      await _open(tester, [_card('UR'), _card('R', id: 'card-2')]);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const ValueKey('draw-rarity-splash')), findsOneWidget);
      await _capture(tester, 'draw-ur-charge');
      await tester.pump(const Duration(milliseconds: 3200));
      expect(find.text('UR 星河旅人'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '下一张'))
            .onPressed,
        isNull,
      );
      await _capture(tester, 'draw-ur-hologram');
      await tester.tap(find.text('跳过动画'));
      await tester.pumpAndSettle();
      await _capture(tester, 'draw-ur-reveal');
      await tester.tap(find.text('下一张'));
      await tester.pumpAndSettle();
      expect(find.text('R 星河旅人'), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('draw-reveal-stage')),
        const Offset(180, 0),
      );
      await tester.pump();
      expect(find.text('UR 星河旅人'), findsOneWidget);
      expect(find.text('重播演出'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion reveals every card immediately', (tester) async {
    await _open(tester, [
      _card('SSR'),
      _card('UR', id: 'card-2'),
    ], reduceMotion: true);
    expect(find.text('SSR 星河旅人'), findsOneWidget);
    expect(find.text('跳过动画'), findsNothing);
    await tester.tap(find.text('下一张'));
    await tester.pump();
    expect(find.text('UR 星河旅人'), findsOneWidget);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 1),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('打开结果').hitTestable(), findsOneWidget);
  });

  for (final size in [const Size(320, 568), const Size(844, 390)]) {
    testWidgets('reveal fits $size and larger text without overflow', (
      tester,
    ) async {
      await _open(
        tester,
        [_card('UR')],
        reduceMotion: true,
        size: size,
        textScale: 1.5,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('完成'));
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.byType(DrawRevealDialog), findsNothing);
    });
  }
}
