import 'dart:async';

import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_image_viewer.dart';
import 'package:jinhuan_app/core/widgets/viewer/jinhuan_viewer_pages.dart';
import 'package:jinhuan_app/data/models/gallery_model.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _Player extends VideoPlayerPlatform {
  int failures = 1;
  final sources = <String?>[];
  final played = <int>[];
  final disposed = <int>[];
  double speed = 1;

  @override
  Future<void> init() async {}
  @override
  Future<int> createWithOptions(VideoCreationOptions options) async {
    sources.add(options.dataSource.uri);
    return sources.length;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final events = StreamController<VideoEvent>();
    events.onCancel = () async {
      events.close();
    };
    if (playerId <= failures) {
      events.addError(
        PlatformException(code: 'VideoError', message: 'offline'),
      );
    } else {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          size: const Size(80, 60),
          duration: const Duration(seconds: 12),
        ),
      );
    }
    return events.stream;
  }

  @override
  Future<void> dispose(int playerId) async => disposed.add(playerId);
  @override
  Future<void> play(int playerId) async => played.add(playerId);
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async =>
      this.speed = speed;
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();
}

void main() {
  late _Player player;
  setUp(() {
    final original = VideoPlayerPlatform.instance;
    addTearDown(() => VideoPlayerPlatform.instance = original);
    player = _Player();
    VideoPlayerPlatform.instance = player;
  });

  final api = JinhuanApiClient(baseUrl: 'https://52dmeme.com');
  Widget page({
    bool active = true,
    bool live = false,
    bool blurred = false,
    String path = '/one.mp4',
  }) => ProviderScope(
    overrides: [jinhuanApiClientProvider.overrideWithValue(api)],
    child: MaterialApp(
      home: Scaffold(
        body: ExtendedImageSlidePage(
          child: JinhuanViewerVideoPage(
            media: MemeMediaItem(kind: 'v', videoUrl: path),
            isLivePhotoMode: live,
            active: active,
            blurred: blurred,
            onRevealBlur: () {},
            onTapChrome: () {},
          ),
        ),
      ),
    ),
  );

  testWidgets('video speed can be changed from the button or long-press menu', (
    tester,
  ) async {
    player.failures = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [jinhuanApiClientProvider.overrideWithValue(api)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showJinhuanImageViewer(
                  context,
                  images: const [MemeMediaItem(kind: 'v', videoUrl: '/a.mp4')],
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsNothing);
    expect(find.text('在浏览器打开'), findsNothing);
    await tester.tap(find.text('倍速'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5×'));
    await tester.pumpAndSettle();
    expect(player.speed, 1.5);
    await tester.longPress(find.text('1.5×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0.75×'));
    await tester.pumpAndSettle();
    expect(player.speed, .75);
    await tester.longPress(find.byType(JinhuanViewerVideoPage));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    expect(find.text('在浏览器打开'), findsOneWidget);
    await tester.tap(find.text('播放倍速'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2×'));
    await tester.pumpAndSettle();
    expect(player.speed, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('live photos do not offer playback speed', (tester) async {
    player.failures = 0;
    await tester.pumpWidget(page(live: true));
    await tester.pumpAndSettle();
    expect(player.played, [1]);
    expect(find.text('倍速'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'first failure retries automatically and only plays the current URL',
    (tester) async {
      await tester.pumpWidget(page(active: false));
      await tester.pumpWidget(page(blurred: true));
      expect(player.sources, isEmpty);
      await tester.pumpWidget(page());
      await tester.pump();
      expect(player.disposed, [1]);
      expect(find.text('重试'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(player.played, [2]);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(player.disposed, [1, 2]);
    },
  );

  testWidgets('a source change cancels an old retry', (tester) async {
    await tester.pumpWidget(page());
    await tester.pumpWidget(page(path: '/two.mp4'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(player.sources, [
      'https://52dmeme.com/one.mp4',
      'https://52dmeme.com/two.mp4',
    ]);
    expect(player.played, [2]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('persistent errors stop retrying and allow manual recovery', (
    tester,
  ) async {
    player.failures = 2;
    await tester.pumpWidget(page());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(player.disposed, [1, 2]);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(player.played, [3]);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
