import 'package:extended_image/extended_image.dart';
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/storage/app_preferences.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_image_viewer.dart';
import 'package:jinhuan_app/data/models/gallery_model.dart';
import 'package:jinhuan_app/data/repositories/gallery_repository.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:jinhuan_app/features/gallery/gallery_seen_region.dart';
import 'package:jinhuan_app/features/gallery/gallery_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _GuestSession extends SessionNotifier {
  @override
  SessionState build() =>
      const SessionState(currentUser: SessionState.guestUser);
}

class _ReadGallery extends GalleryNotifier {
  @override
  GalleryState build() => GalleryState(
    posts: [
      MemePost.fromJson({'id': 7, 'kind': 'image'}),
    ],
  );

  @override
  void markSeen(int postId) {
    if (postId == 7) {
      state = state.copyWith(posts: [state.posts.single.copyWith(seen: true)]);
    }
  }
}

class _ScrollingGallery extends GalleryNotifier {
  int pageRequests = 0;

  @override
  GalleryState build() => GalleryState(
    hasMore: true,
    posts: [
      for (var id = 1; id <= 60; id++)
        MemePost.fromJson({
          'id': id,
          'title': '图片 $id',
          'thumb': '/img/gallery-$id.jpg',
          'width': 500,
          'height': 500,
          'seen': true,
        }),
    ],
  );

  @override
  Future<void> loadMore() async => pageRequests++;
}

void main() {
  testWidgets('gallery builds ahead without creating all masonry images', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gallery = _ScrollingGallery();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          galleryProvider.overrideWith(() => gallery),
          sessionProvider.overrideWith(_GuestSession.new),
          jinhuanApiClientProvider.overrideWithValue(
            JinhuanApiClient(baseUrl: 'https://52dmeme.com'),
          ),
        ],
        child: MaterialApp(
          theme: JinhuanTheme.light,
          home: const GalleryScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('切换瀑布流'));
    await tester.pump();

    final media = find.byType(JinhuanMediaImage, skipOffstage: false);
    expect(media.evaluate().length, inInclusiveRange(1, 30));
    expect(
      media
          .evaluate()
          .map((e) => e.renderObject)
          .whereType<RenderBox>()
          .any((box) => box.localToGlobal(Offset.zero).dy > 844),
      isTrue,
    );
    final controller = tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!;
    expect(gallery.pageRequests, 0);
    controller.jumpTo(controller.position.maxScrollExtent - 1050);
    expect(gallery.pageRequests, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'only starts the 800ms timer when loaded media is nearly all visible',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      VoidCallback? loadImage;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [galleryProvider.overrideWith(_ReadGallery.new)],
          child: MaterialApp(
            home: Scaffold(
              body: ListView(
                controller: controller,
                children: [
                  const SizedBox(height: 70),
                  Consumer(
                    builder: (context, ref, _) {
                      final unseen = !ref
                          .watch(galleryProvider)
                          .posts
                          .single
                          .seen;
                      return GallerySeenRegion(
                        postId: 7,
                        unseen: unseen,
                        waitForImage: true,
                        builder: (imageKey, onLoaded) {
                          loadImage = onLoaded;
                          return Column(
                            children: [
                              SizedBox(key: imageKey, width: 320, height: 220),
                              const SizedBox(height: 260),
                              if (unseen) const GalleryUnseenDot(),
                              const SizedBox(height: 300),
                            ],
                          );
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 650),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GalleryUnseenDot), findsOneWidget);
      loadImage!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      controller.jumpTo(100);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GalleryUnseenDot), findsOneWidget);
      controller.jumpTo(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 799));
      expect(find.byType(GalleryUnseenDot), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(GalleryUnseenDot), findsNothing);
    },
  );

  testWidgets(
    'keeps an opened post in the feed until the unseen query reloads',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final browseRequests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              final query = options.queryParameters;
              final offset = query['offset'];
              final unseen = query['unseen'] == 1;
              final snapshot = options.data is Map
                  ? (options.data as Map)['seen'] as List
                  : const [];
              final data = options.path.endsWith('/memes')
                  ? <String, dynamic>{
                      'items': [
                        if (offset == 0 && !snapshot.contains(7))
                          {
                            'id': 7,
                            'title': '打开的大图',
                            'image': '/img/large.png',
                            'width': 360,
                            'height': 220,
                          },
                        if (offset == 1 || snapshot.contains(7))
                          {
                            'id': 8,
                            'kind': 'text',
                            'title': '下一张',
                            'content': '下一张的正文',
                          },
                      ],
                      'offset': offset,
                      'anchor': 1234,
                      'more': unseen && offset == 0 && snapshot.isEmpty,
                    }
                  : <String, dynamic>{'days': []};
              if (options.path.endsWith('/memes')) browseRequests.add(options);
              handler.resolve(
                Response(requestOptions: options, data: data, statusCode: 200),
              );
            },
          ),
        );
      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(_GuestSession.new),
          jinhuanApiClientProvider.overrideWithValue(
            JinhuanApiClient(baseUrl: 'https://52dmeme.com', dio: dio),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(dio.close);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: JinhuanTheme.light,
            home: const GalleryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(galleryProvider).onlyUnseen, isFalse);
      expect(find.text('打开的大图'), findsOneWidget);
      final notifier = container.read(galleryProvider.notifier);
      notifier.toggleOnlyUnseen();
      await tester.pumpAndSettle();
      expect(find.byType(GalleryUnseenDot), findsOneWidget);

      await tester.tap(find.byType(JinhuanMediaImage));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('查看图片'), findsOneWidget);
      await tester.tap(find.byType(ExtendedImageGesturePageView));
      await tester.pumpAndSettle();
      expect(find.text('打开的大图'), findsOneWidget);
      expect(find.byType(GalleryUnseenDot), findsNothing);
      expect(container.read(galleryProvider).posts.single.seen, isTrue);

      final loadMore = notifier.loadMore();
      await tester.pumpAndSettle();
      await loadMore;
      final nextPage = browseRequests.last;
      expect(nextPage.path, '/api/memes');
      expect(nextPage.queryParameters, containsPair('offset', 1));
      expect(nextPage.queryParameters, containsPair('before', 1234));
      expect(container.read(galleryProvider).posts.map((post) => post.id), [
        7,
        8,
      ]);

      final refresh = notifier.refresh();
      await tester.pumpAndSettle();
      await refresh;
      expect(browseRequests.last.path, '/api/browse/memes');
      expect(browseRequests.last.data, containsPair('seen', [7]));
      expect(find.text('打开的大图'), findsNothing);
      expect(find.text('下一张'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('jh_gallery_guest_seen'), ['7']);

      notifier.toggleOnlyUnseen();
      await tester.pumpAndSettle();
      expect(container.read(galleryProvider).posts.single.seen, isTrue);
      expect(find.text('打开的大图'), findsOneWidget);
      expect(find.byType(GalleryUnseenDot), findsNothing);
    },
  );

  test('applies website filter parameters and ignores older results', () async {
    SharedPreferences.setMockInitialValues({});
    final oldStarted = Completer<void>();
    final oldResponse = Completer<void>();
    Map<String, dynamic>? newQuery;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            final query = options.queryParameters;
            final tag = query['tag'];
            var data = <String, dynamic>{'days': []};
            if (options.path == '/api/memes') {
              if (tag == '旧标签') {
                oldStarted.complete();
                await oldResponse.future;
              }
              if (tag == '新标签,梗图') newQuery = query;
              data = {
                'items': [
                  {'id': tag == '旧标签' ? 1 : 2, 'kind': 'text'},
                ],
              };
            }
            handler.resolve(
              Response(requestOptions: options, data: data, statusCode: 200),
            );
          },
        ),
      );
    final api = JinhuanApiClient(baseUrl: 'https://52dmeme.com', dio: dio);
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(_GuestSession.new),
        jinhuanApiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(() => dio.close());
    final notifier = container.read(galleryProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    final old = notifier.applyFilters(
      tags: {'旧标签'},
      onlyUnseen: false,
      text: null,
    );
    await oldStarted.future;
    await notifier.applyFilters(
      tags: {'新标签', '梗图'},
      onlyUnseen: true,
      text: 'only',
    );
    oldResponse.complete();
    await old;

    final gallery = container.read(galleryProvider);
    expect(gallery.posts.single.id, 2);
    expect(gallery.selectedTag, '新标签,梗图');
    expect(gallery.textFilter, 'only');
    expect(gallery.onlyUnseen, isTrue);
    expect(newQuery, containsPair('tag', '新标签,梗图'));
    expect(newQuery, containsPair('unseen', 1));
    expect(newQuery, containsPair('text', 'only'));
    expect(newQuery, containsPair('nsfw', '0'));

    await notifier.applyFilters(
      tags: {'新标签', '梗图'},
      onlyUnseen: false,
      text: null,
      contentMode: GalleryContentMode.only,
    );
    await Future<void>.delayed(Duration.zero);
    expect(newQuery, containsPair('nsfw', 'only'));
    expect(
      container.read(appPreferencesProvider).galleryContentMode,
      GalleryContentMode.only,
    );
  });
}
