import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../data/models/gallery_model.dart';
import '../network/jinhuan_api_client.dart';
import '../storage/app_preferences.dart';
import 'jinhuan_ui_kit.dart';


/// Registers a chat media bubble's Hero and tracks whether it is currently
/// visible inside the screen viewport (for WeChat-style return vs. fade out).
class JinhuanMediaHero extends StatefulWidget {
  const JinhuanMediaHero({
    super.key,
    required this.tag,
    required this.child,
  });

  final String tag;
  final Widget child;

  static final Map<String, BuildContext> _mountedContexts =
      <String, BuildContext>{};

  static bool isVisibleInViewport(BuildContext rootContext, String tag) {
    final ctx = _mountedContexts[tag];
    if (ctx == null || !ctx.mounted) return false;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return false;
    final screen = MediaQuery.sizeOf(rootContext);
    final rect = box.localToGlobal(Offset.zero) & box.size;
    return rect.overlaps(Offset.zero & screen);
  }

  @override
  State<JinhuanMediaHero> createState() => _JinhuanMediaHeroState();
}

class _JinhuanMediaHeroState extends State<JinhuanMediaHero> {
  @override
  void dispose() {
    if (JinhuanMediaHero._mountedContexts[widget.tag] == context) {
      JinhuanMediaHero._mountedContexts.remove(widget.tag);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    JinhuanMediaHero._mountedContexts[widget.tag] = context;
    return Hero(tag: widget.tag, child: widget.child);
  }
}

const _mediaSaveChannel = MethodChannel('jinhuan/media_save');

bool _isExtProxyWhitelistedHost(String host) {
  final lower = host.toLowerCase();
  return lower == 'linux.do' ||
      lower.endsWith('.linux.do') ||
      lower == 'ldstatic.com' ||
      lower.endsWith('.ldstatic.com');
}

const String kJinhuanBrowserUserAgent =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

Map<String, String>? buildJinhuanMediaHeaders(
  Uri? parsed,
  JinhuanApiClient api,
) {
  if (kIsWeb || parsed == null) return null;
  final headers = <String, String>{
    'User-Agent': kJinhuanBrowserUserAgent,
    'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
  };
  final cookie = api.sessionCookie;
  if (parsed.origin == api.serverOrigin) {
    headers['Referer'] = '${api.serverOrigin}/';
    final isSameOriginMedia =
        parsed.path.startsWith('/img/') ||
        parsed.path.startsWith('/stickers/') ||
        parsed.path.startsWith('/emoji/') ||
        parsed.path.startsWith('/api/dm/media/') ||
        parsed.path.startsWith('/api/autumn/leap/media/') ||
        parsed.path == '/ext';
    if (isSameOriginMedia && cookie != null && cookie.isNotEmpty) {
      headers['Cookie'] = cookie.contains('=') ? cookie : 'sid=$cookie';
    }
    return headers;
  }
  final isBiliCdn =
      parsed.host == 'hdslb.com' || parsed.host.endsWith('.hdslb.com');
  if (isBiliCdn) {
    headers['Referer'] = 'https://www.bilibili.com/';
  }
  return headers;
}

List<String> buildJinhuanImageCandidates(
  List<String?> sources,
  JinhuanApiClient api,
) {
  final urls = <String>{};
  for (final source in sources) {
    final url = resolveJinhuanMediaUrl(source, baseUrl: api.serverOrigin);
    if (url == null) continue;
    final parsed = Uri.tryParse(url);
    final lowerPath = parsed?.path.toLowerCase() ?? '';
    if (lowerPath.endsWith('.mp4') ||
        lowerPath.endsWith('.webm') ||
        lowerPath.endsWith('.mov') ||
        lowerPath.endsWith('.m4v')) {
      continue;
    }
    urls.add(url);
    if (parsed != null &&
        parsed.origin != api.serverOrigin &&
        parsed.scheme == 'https' &&
        _isExtProxyWhitelistedHost(parsed.host)) {
      urls.add(
        Uri.parse(api.serverOrigin)
            .replace(path: '/ext', queryParameters: {'u': url})
            .toString(),
      );
    }
  }
  return urls.toList();
}

/// Direct network image widget for chat/gallery media (intentionally NO disk cache).
class JinhuanMediaImage extends ConsumerStatefulWidget {
  const JinhuanMediaImage({
    super.key,
    required this.sources,
    this.fit = BoxFit.contain,
    this.allowHtml = true,
    this.allowRetry = true,
    this.decodeWidth,
    this.onLoaded,
  });

  final List<String?> sources;
  final BoxFit fit;
  final bool allowHtml;
  final bool allowRetry;
  final double? decodeWidth;
  final VoidCallback? onLoaded;

  @override
  ConsumerState<JinhuanMediaImage> createState() => _JinhuanMediaImageState();
}

class _JinhuanMediaImageState extends ConsumerState<JinhuanMediaImage> {
  int _retryCount = 0;

  void _retry() {
    setState(() => _retryCount++);
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(jinhuanApiClientProvider);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth =
        !kIsWeb && widget.decodeWidth != null && widget.decodeWidth! > 0
        ? (((widget.decodeWidth! * dpr).ceil() + 63) ~/ 64).clamp(2, 24) * 64
        : null;
    final candidates = buildJinhuanImageCandidates(widget.sources, api);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final placeholderColor = isDark
        ? const Color(0xFF1A1D21)
        : const Color(0xFFEDEEF2);

    Widget load(int index) {
      if (index == candidates.length) {
        return ColoredBox(
          color: placeholderColor,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('图片加载失败', style: TextStyle(fontSize: 12)),
                if (widget.allowRetry && candidates.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _retry,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('重试', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ],
            ),
          ),
        );
      }
      final url = candidates[index];
      final parsed = Uri.tryParse(url);
      final headers = buildJinhuanMediaHeaders(parsed, api);
      final lowerPath = parsed?.path.toLowerCase() ?? '';
      final isAnimated =
          lowerPath.endsWith('.gif') ||
          lowerPath.endsWith('.apng') ||
          lowerPath.endsWith('.webp');

      if (!kIsWeb) {
        final ImageProvider baseProvider = NetworkImage(url, headers: headers);
        final ImageProvider provider = (cacheWidth != null && !isAnimated)
            ? ResizeImage(baseProvider, width: cacheWidth)
            : baseProvider;
        return Image(
          key: ValueKey((url, _retryCount)),
          image: provider,
          width: double.infinity,
          height: double.infinity,
          fit: widget.fit,
          gaplessPlayback: true,
          filterQuality: FilterQuality.low,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (frame == 0 && widget.onLoaded != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) widget.onLoaded?.call();
              });
            }
            if (wasSynchronouslyLoaded || frame != null) return child;
            return ColoredBox(
              color: placeholderColor,
              child: const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          },
          errorBuilder: (_, _, _) => load(index + 1),
        );
      }

      return Image.network(
        url,
        key: ValueKey((url, _retryCount)),
        headers: headers,
        webHtmlElementStrategy: widget.allowHtml
            ? WebHtmlElementStrategy.fallback
            : WebHtmlElementStrategy.never,
        width: double.infinity,
        height: double.infinity,
        fit: widget.fit,
        gaplessPlayback: true,
        frameBuilder: widget.onLoaded == null
            ? null
            : (context, child, frame, _) {
                if (frame == 0) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) widget.onLoaded?.call();
                  });
                }
                return child;
              },
        loadingBuilder: (_, child, progress) => progress == null
            ? child
            : ColoredBox(
                color: placeholderColor,
                child: const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
        errorBuilder: (_, _, _) => load(index + 1),
      );
    }

    return load(0);
  }
}

/// Opens the WeChat-style fullscreen media viewer (images + videos).
///
/// When [heroTags] and [isHeroVisible] are supplied:
/// - Opening zooms smoothly from the exact tapped bubble rect (via Hero).
/// - Closing checks [isHeroVisible] for the active slide: if still in the
///   current viewport, shrinks back into its chat bubble; otherwise fades and
///   scales out gently in place.
Future<void> showJinhuanImageViewer(
  BuildContext context, {
  required List<MemeMediaItem> images,
  int initialIndex = 0,
  bool respectBlur = false,
  bool allowOriginal = true,
  Future<List<MemeMediaItem>> Function()? loadMore,
  List<String?>? heroTags,
  bool Function(String tag)? isHeroVisible,
}) {
  if (images.isEmpty) return Future<void>.value();
  final safeInitial = initialIndex.clamp(0, images.length - 1);
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => _JinhuanMediaViewer(
        images: images,
        initialIndex: safeInitial,
        respectBlur: respectBlur,
        allowOriginal: allowOriginal,
        loadMore: loadMore,
        heroTags: heroTags,
        isHeroVisible: isHeroVisible,
      ),
      transitionsBuilder: (_, animation, _, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    ),
  );
}

class _JinhuanMediaViewer extends ConsumerStatefulWidget {
  const _JinhuanMediaViewer({
    required this.images,
    required this.initialIndex,
    required this.respectBlur,
    this.allowOriginal = true,
    this.loadMore,
    this.heroTags,
    this.isHeroVisible,
  });

  final List<MemeMediaItem> images;
  final int initialIndex;
  final bool respectBlur;
  final bool allowOriginal;
  final Future<List<MemeMediaItem>> Function()? loadMore;
  final List<String?>? heroTags;
  final bool Function(String tag)? isHeroVisible;

  @override
  ConsumerState<_JinhuanMediaViewer> createState() =>
      _JinhuanMediaViewerState();
}

class _JinhuanMediaViewerState extends ConsumerState<_JinhuanMediaViewer> {
  final _slidePageKey = GlobalKey<ExtendedImageSlidePageState>();
  late final ExtendedPageController _pageController;
  late List<MemeMediaItem> _images;
  late int _index;
  bool _showOriginal = false;
  bool _showChrome = true;
  bool _saving = false;
  bool _disableHeroOnPop = false;
  final Set<int> _revealedIndices = <int>{};

  @override
  void initState() {
    super.initState();
    _images = List<MemeMediaItem>.of(widget.images);
    _index = widget.initialIndex;
    _pageController = ExtendedPageController(initialPage: _index);
    final loader = widget.loadMore;
    if (loader != null) {
      loader().then((more) {
        if (!mounted || more.length <= _images.length) return;
        setState(() => _images = List<MemeMediaItem>.of(more));
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String? _heroTagAt(int i) {
    final tags = widget.heroTags;
    if (tags == null || i < 0 || i >= tags.length) return null;
    return tags[i];
  }

  bool _canHeroReturn(int i) {
    if (_disableHeroOnPop) return false;
    final tag = _heroTagAt(i);
    if (tag == null) return false;
    return widget.isHeroVisible?.call(tag) ?? true;
  }

  void _closeViewer() {
    final canHero = _canHeroReturn(_index);
    if (!canHero && !_disableHeroOnPop) {
      setState(() => _disableHeroOnPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return;
    }
    Navigator.of(context).maybePop();
  }

  bool _canShowOriginal(int i) {
    if (!widget.allowOriginal) return false;
    final item = _images[i];
    final orig = item.original?.trim() ?? '';
    return orig.isNotEmpty && orig != (item.url?.trim() ?? '');
  }

  Future<void> _saveCurrentImage() async {
    if (_saving || kIsWeb) return;
    final item = _images[_index];
    if (item.isVideo) {
      JinhuanToast.show(context, '视频暂不支持直接保存，可点击浏览器打开');
      return;
    }
    final api = ref.read(jinhuanApiClientProvider);
    final candidates = buildJinhuanImageCandidates([
      if (_showOriginal && _canShowOriginal(_index)) item.original,
      item.url,
      item.thumbnail,
    ], api);
    if (candidates.isEmpty) return;

    setState(() => _saving = true);
    try {
      final dio = Dio();
      Uint8List? bytes;
      for (final url in candidates) {
        try {
          final headers = buildJinhuanMediaHeaders(Uri.tryParse(url), api);
          final res = await dio.get<List<int>>(
            url,
            options: Options(
              responseType: ResponseType.bytes,
              headers: headers,
            ),
          );
          if (res.data != null && res.data!.isNotEmpty) {
            bytes = Uint8List.fromList(res.data!);
            break;
          }
        } catch (_) {}
      }
      dio.close();
      if (bytes == null) {
        if (mounted) JinhuanToast.show(context, '下载失败，请稍后重试');
        return;
      }
      await _mediaSaveChannel.invokeMethod<void>('saveImage', {
        'bytes': bytes,
        'name': 'jinhuan_${DateTime.now().millisecondsSinceEpoch}.jpg',
      });
      if (mounted) JinhuanToast.show(context, '已保存到相册');
    } catch (_) {
      if (mounted) JinhuanToast.show(context, '保存失败');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openInBrowser() async {
    final item = _images[_index];
    final api = ref.read(jinhuanApiClientProvider);
    final raw = item.isVideo
        ? item.videoUrl
        : (_showOriginal && _canShowOriginal(_index)
              ? item.original
              : item.url ?? item.thumbnail);
    final resolved = resolveJinhuanMediaUrl(raw, baseUrl: api.serverOrigin);
    if (resolved == null) return;
    await launchUrl(Uri.parse(resolved), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final item = _images[_index];
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return ExtendedImageSlidePage(
      key: _slidePageKey,
      slideAxis: SlideAxis.vertical,
      slideType: SlideType.onlyImage,
      slidePageBackgroundHandler: (Offset offset, Size pageSize) {
        final progress = (offset.dy.abs() / (pageSize.height * 0.45)).clamp(
          0.0,
          1.0,
        );
        return Colors.black.withValues(alpha: (1 - progress * 0.85) * 0.96);
      },
      onSlidingPage: (state) {
        if (state.isSliding && _showChrome) {
          setState(() => _showChrome = false);
        }
        if (state.isSliding && !_canHeroReturn(_index) && !_disableHeroOnPop) {
          setState(() => _disableHeroOnPop = true);
        }
      },
      child: Material(
        color: Colors.transparent,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExtendedImageGesturePageView.builder(
              controller: _pageController,
              itemCount: _images.length,
              onPageChanged: (i) {
                setState(() {
                  _index = i;
                  _showOriginal = false;
                });
              },
              itemBuilder: (context, i) {
                final media = _images[i];
                final blurred =
                    widget.respectBlur &&
                    media.blurred &&
                    !_revealedIndices.contains(i);
                final tag = _heroTagAt(i);
                final useHero = tag != null && !_disableHeroOnPop;

                Widget pageChild;
                if (media.isVideo) {
                  final videoSlide = ExtendedImageSlidePageHandler(
                    child: _ViewerVideoPage(
                      media: media,
                      active: i == _index,
                      onTapChrome: () =>
                          setState(() => _showChrome = !_showChrome),
                    ),
                  );
                  pageChild = useHero
                      ? Hero(tag: tag, child: videoSlide)
                      : videoSlide;
                } else {
                  pageChild = _ViewerPhotoPage(
                    media: media,
                    showOriginal: i == _index && _showOriginal,
                    blurred: blurred,
                    heroTag: useHero ? tag : null,
                    slidePageKey: _slidePageKey,
                    onRevealBlur: () =>
                        setState(() => _revealedIndices.add(i)),
                    onSingleTap: _closeViewer,
                    onLongPress: _saveCurrentImage,
                  );
                }
                return pageChild;
              },
            ),
            // Top glass bar
            Positioned(
              top: topPad + 10,
              left: 14,
              right: 14,
              child: IgnorePointer(
                ignoring: !_showChrome,
                child: AnimatedOpacity(
                  opacity: _showChrome ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Row(
                    children: [
                      _GlassPill(
                        child: Text(
                          _images.length > 1
                              ? '${_index + 1} / ${_images.length}'
                              : '查看图片',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Spacer(),
                      _GlassPill(
                        onTap: _closeViewer,
                        padding: const EdgeInsets.all(8),
                        child: const Icon(
                          CupertinoIcons.xmark,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Bottom glass toolbar
            Positioned(
              left: 16,
              right: 16,
              bottom: bottomPad + 18,
              child: IgnorePointer(
                ignoring: !_showChrome,
                child: AnimatedOpacity(
                  opacity: _showChrome ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Center(
                    child: _GlassPill(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!item.isVideo && _canShowOriginal(_index)) ...[
                            _ToolbarAction(
                              icon: CupertinoIcons.arrow_up_left_arrow_down_right,
                              label: _showOriginal ? '已看原图' : '看原图',
                              onTap: () => setState(
                                () => _showOriginal = !_showOriginal,
                              ),
                            ),
                            _toolbarDivider(),
                          ],
                          if (!kIsWeb && !item.isVideo) ...[
                            _ToolbarAction(
                              icon: CupertinoIcons.arrow_down_to_line,
                              label: _saving ? '保存中…' : '保存',
                              onTap: _saving ? null : _saveCurrentImage,
                            ),
                            _toolbarDivider(),
                          ],
                          _ToolbarAction(
                            icon: CupertinoIcons.compass,
                            label: '浏览器打开',
                            onTap: _openInBrowser,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolbarDivider() => Container(
    width: 1,
    height: 14,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    color: Colors.white24,
  );
}

class _ViewerPhotoPage extends ConsumerStatefulWidget {
  const _ViewerPhotoPage({
    required this.media,
    required this.showOriginal,
    required this.blurred,
    required this.slidePageKey,
    required this.onRevealBlur,
    required this.onSingleTap,
    required this.onLongPress,
    this.heroTag,
  });

  final MemeMediaItem media;
  final bool showOriginal;
  final bool blurred;
  final String? heroTag;
  final GlobalKey<ExtendedImageSlidePageState> slidePageKey;
  final VoidCallback onRevealBlur;
  final VoidCallback onSingleTap;
  final VoidCallback onLongPress;

  @override
  ConsumerState<_ViewerPhotoPage> createState() => _ViewerPhotoPageState();
}

class _ViewerPhotoPageState extends ConsumerState<_ViewerPhotoPage>
    with SingleTickerProviderStateMixin {
  int _candidateIndex = 0;
  int _retryEpoch = 0;
  late final AnimationController _doubleTapAnim;
  Animation<double>? _doubleTapScale;
  VoidCallback? _doubleTapListener;

  @override
  void initState() {
    super.initState();
    _doubleTapAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  void didUpdateWidget(covariant _ViewerPhotoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.media.url != widget.media.url ||
        oldWidget.showOriginal != widget.showOriginal) {
      _candidateIndex = 0;
    }
  }

  @override
  void dispose() {
    if (_doubleTapListener != null) {
      _doubleTapScale?.removeListener(_doubleTapListener!);
    }
    _doubleTapAnim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(jinhuanApiClientProvider);
    final candidates = buildJinhuanImageCandidates([
      if (widget.showOriginal) widget.media.original,
      widget.media.url,
      widget.media.thumbnail,
    ], api);
    final thumbUrl = resolveJinhuanMediaUrl(
      widget.media.thumbnail,
      baseUrl: api.serverOrigin,
    );

    if (candidates.isEmpty || _candidateIndex >= candidates.length) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSingleTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.exclamationmark_circle,
                    color: Colors.white70,
                    size: 32,
                  ),
                  SizedBox(height: 8),
                  Text(
                    '图片加载失败',
                    style: TextStyle(color: Colors.white70, fontSize: 13.5),
                  ),
                ],
              ),
            ),
            Align(
              alignment: const Alignment(0, 0.25),
              child: TextButton(
                onPressed: () => setState(() {
                  _candidateIndex = 0;
                  _retryEpoch++;
                }),
                child: const Text('重试', style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      );
    }

    final url = candidates[_candidateIndex];
    final headers = buildJinhuanMediaHeaders(Uri.tryParse(url), api);
    final thumbHeaders = thumbUrl == null
        ? null
        : buildJinhuanMediaHeaders(Uri.tryParse(thumbUrl), api);

    Widget img = ExtendedImage.network(
      url,
      key: ValueKey((url, _retryEpoch)),
      headers: headers,
      cache: false, // Intentionally NO disk cache for chat/gallery images
      fit: BoxFit.contain,
      enableSlideOutPage: true,
      mode: ExtendedImageMode.gesture,
      initGestureConfigHandler: (state) => GestureConfig(
        inPageView: true,
        initialScale: 1.0,
        minScale: 0.9,
        maxScale: 4.5,
        animationMinScale: 0.7,
        animationMaxScale: 5.0,
        speed: 1.0,
        inertialSpeed: 100.0,
        initialAlignment: InitialAlignment.center,
      ),
      onDoubleTap: (ExtendedImageGestureState state) {
        final pointerDownPosition = state.pointerDownPosition;
        final begin = state.gestureDetails?.totalScale ?? 1.0;
        final end = begin > 1.2 ? 1.0 : 2.5;
        if (_doubleTapListener != null) {
          _doubleTapScale?.removeListener(_doubleTapListener!);
        }
        _doubleTapAnim.stop();
        _doubleTapAnim.reset();
        _doubleTapScale = Tween<double>(begin: begin, end: end).animate(
          CurvedAnimation(parent: _doubleTapAnim, curve: Curves.easeOutCubic),
        );
        _doubleTapListener = () {
          state.handleDoubleTap(
            scale: _doubleTapScale!.value,
            doubleTapPosition: pointerDownPosition,
          );
        };
        _doubleTapScale!.addListener(_doubleTapListener!);
        _doubleTapAnim.forward();
      },
      heroBuilderForSlidingPage: widget.heroTag == null
          ? null
          : (Widget result) => Hero(tag: widget.heroTag!, child: result),
      loadStateChanged: (ExtendedImageState state) {
        switch (state.extendedImageLoadState) {
          case LoadState.loading:
            return Stack(
              fit: StackFit.expand,
              alignment: Alignment.center,
              children: [
                if (thumbUrl != null && thumbUrl != url)
                  Image.network(
                    thumbUrl,
                    headers: thumbHeaders,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ],
            );
          case LoadState.completed:
            return null;
          case LoadState.failed:
            if (_candidateIndex + 1 < candidates.length) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _candidateIndex++);
              });
              return const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white60,
                  ),
                ),
              );
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.exclamationmark_circle,
                        color: Colors.white70,
                        size: 32,
                      ),
                      SizedBox(height: 8),
                      Text(
                        '图片加载失败',
                        style: TextStyle(color: Colors.white70, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: const Alignment(0, 0.25),
                  child: TextButton(
                    onPressed: () => setState(() {
                      _candidateIndex = 0;
                      _retryEpoch++;
                    }),
                    child: const Text(
                      '重试',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            );
        }
      },
    );

    if (widget.blurred) {
      img = Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: img,
          ),
          Center(
            child: FilledButton(
              onPressed: widget.onRevealBlur,
              child: const Text('点击查看原图'),
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.blurred ? widget.onRevealBlur : widget.onSingleTap,
      onLongPress: widget.onLongPress,
      child: img,
    );
  }
}

class _ViewerVideoPage extends ConsumerStatefulWidget {
  const _ViewerVideoPage({
    required this.media,
    required this.active,
    required this.onTapChrome,
  });

  final MemeMediaItem media;
  final bool active;
  final VoidCallback onTapChrome;

  @override
  ConsumerState<_ViewerVideoPage> createState() => _ViewerVideoPageState();
}

class _ViewerVideoPageState extends ConsumerState<_ViewerVideoPage> {
  VideoPlayerController? _controller;
  String? _error;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant _ViewerVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active && (_controller?.value.isPlaying ?? false)) {
      _controller?.pause();
    }
  }

  Future<void> _initController() async {
    final api = ref.read(jinhuanApiClientProvider);
    final resolved = resolveJinhuanMediaUrl(
      widget.media.videoUrl,
      baseUrl: api.serverOrigin,
    );
    if (resolved == null) {
      if (mounted) setState(() => _error = '无效的视频地址');
      return;
    }
    final uri = Uri.parse(resolved);
    final headers = buildJinhuanMediaHeaders(uri, api) ?? const <String, String>{};
    final ctrl = VideoPlayerController.networkUrl(uri, httpHeaders: headers);
    try {
      await ctrl.initialize();
      await ctrl.setLooping(true);
      if (widget.active) await ctrl.play();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _controller = ctrl);
    } catch (_) {
      await ctrl.dispose();
      if (mounted) setState(() => _error = '视频加载失败');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                setState(() => _error = null);
                _initController();
              },
              child: const Text('重试', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    }

    if (ctrl == null || !ctrl.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          color: Colors.white70,
        ),
      );
    }

    return GestureDetector(
      onTap: widget.onTapChrome,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: AspectRatio(
                aspectRatio: ctrl.value.aspectRatio > 0
                    ? ctrl.value.aspectRatio
                    : 16 / 9,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    VideoPlayer(ctrl),
                    ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: ctrl,
                      builder: (_, value, _) => value.isPlaying
                          ? const SizedBox.shrink()
                          : IconButton(
                              iconSize: 54,
                              color: Colors.white.withValues(alpha: 0.9),
                              icon: const Icon(CupertinoIcons.play_circle_fill),
                              onPressed: ctrl.play,
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: ctrl,
                builder: (_, value, _) => Row(
                  children: [
                    IconButton(
                      color: Colors.white,
                      icon: Icon(
                        value.isPlaying
                            ? CupertinoIcons.pause_fill
                            : CupertinoIcons.play_fill,
                        size: 20,
                      ),
                      onPressed: () =>
                          value.isPlaying ? ctrl.pause() : ctrl.play(),
                    ),
                    Expanded(
                      child: VideoProgressIndicator(
                        ctrl,
                        allowScrubbing: true,
                        colors: const VideoProgressColors(
                          playedColor: Colors.white,
                          bufferedColor: Colors.white38,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    ),
                    IconButton(
                      color: Colors.white,
                      icon: Icon(
                        _muted
                            ? CupertinoIcons.volume_off
                            : CupertinoIcons.volume_up,
                        size: 20,
                      ),
                      onPressed: () {
                        setState(() => _muted = !_muted);
                        ctrl.setVolume(_muted ? 0 : 1);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final pill = ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.48),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: child,
        ),
      ),
    );
    return onTap == null ? pill : GestureDetector(onTap: onTap, child: pill);
  }
}

class _ToolbarAction extends StatelessWidget {
  const _ToolbarAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
