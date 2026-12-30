import 'dart:async';
import 'dart:ui';

import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:video_player/video_player.dart';

import '../../../data/models/gallery_model.dart';
import '../../network/jinhuan_api_client.dart';
import '../../storage/app_preferences.dart';
import '../jinhuan_cached_image.dart';
import '../jinhuan_motion.dart';
import 'jinhuan_media_helpers.dart';

Widget _buildJinhuanMediaLoading(BuildContext context, {double? progress}) {
  final validProgress = progress != null && progress >= 0 && progress <= 1;
  return Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        JinhuanImageDotsLoading(
          showBackdrop: true,
          backdropColor: Colors.black.withValues(alpha: 0.16),
        ),
        if (validProgress) ...[
          const SizedBox(height: 7),
          Text(
            '${(progress * 100).round()}%',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    ),
  );
}

/// 注册聊天/图廊媒体气泡的 Hero，并追踪其当前是否仍在屏幕视口内
/// （用于微信式“在屏归位 / 离屏原地缩小淡出”决策）。
class JinhuanMediaHero extends StatefulWidget {
  const JinhuanMediaHero({super.key, required this.tag, required this.child});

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
  void didUpdateWidget(covariant JinhuanMediaHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tag != widget.tag &&
        JinhuanMediaHero._mountedContexts[oldWidget.tag] == context) {
      JinhuanMediaHero._mountedContexts.remove(oldWidget.tag);
    }
  }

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

/// 气泡/图廊内联媒体图组件（直连网络，不写主图磁盘缓存）。
///
/// - 静态 `.webp` 同样参与 `ResizeImage` 下采样，仅已知动图跳过下采样。
/// - 无封面视频（传入源全为视频地址或显式 `isVideo == true` 且无有效封面图）渲染优雅的视频占位态，
///   不显示“图片加载失败”字样。
/// - 实况照片（`isLivePhoto == true`）叠加“实况”角标。
class JinhuanMediaImage extends ConsumerStatefulWidget {
  const JinhuanMediaImage({
    super.key,
    required this.sources,
    this.fit = BoxFit.contain,
    this.allowHtml = true,
    this.allowRetry = true,
    this.decodeWidth,
    this.onLoaded,
    this.errorBuilder,
    this.placeholderBuilder,
    this.isVideo = false,
    this.isLivePhoto = false,
    this.isAnimated = false,
    this.useDiskCache = false,
  });

  final List<String?> sources;
  final BoxFit fit;
  final bool allowHtml;
  final bool allowRetry;
  final double? decodeWidth;
  final VoidCallback? onLoaded;
  final WidgetBuilder? placeholderBuilder;
  final ImageErrorWidgetBuilder? errorBuilder;
  final bool isVideo;
  final bool isLivePhoto;
  final bool isAnimated;

  /// 仅头像等轻量小图开启 `jinhuanAssetCacheV2` 磁盘缓存；主图保持直连内存缓存，避免冲掉小图缓存库。
  final bool useDiskCache;

  @override
  ConsumerState<JinhuanMediaImage> createState() => _JinhuanMediaImageState();
}

class _JinhuanMediaImageState extends ConsumerState<JinhuanMediaImage> {
  int _retryCount = 0;

  void _retry() {
    setState(() => _retryCount++);
  }

  bool _hasVideoSource(JinhuanApiClient api) {
    if (widget.isVideo) return true;
    for (final source in widget.sources) {
      final resolved = resolveJinhuanMediaUrl(
        source,
        baseUrl: api.serverOrigin,
      );
      if (isJinhuanVideoUrl(resolved)) return true;
    }
    return false;
  }

  Widget _buildVideoPlaceholder(bool isDark) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF1E2430), Color(0xFF11151C)]
              : const [Color(0xFF2B3442), Color(0xFF171D26)],
        ),
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.film, color: Colors.white70, size: 26),
            SizedBox(height: 6),
            Text(
              '视频内容',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(jinhuanApiClientProvider);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = computeJinhuanDecodeWidth(widget.decodeWidth, dpr);
    final candidates = buildJinhuanImageCandidates(widget.sources, api);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final placeholderColor = isDark
        ? const Color(0xFF1A1D21)
        : const Color(0xFFEDEEF2);
    final videoOnly = candidates.isEmpty && _hasVideoSource(api);

    Widget wrapBadges(Widget content) {
      if (!widget.isLivePhoto) return content;
      return Stack(
        fit: StackFit.expand,
        children: [
          content,
          Positioned(
            left: 8,
            top: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.56),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.28),
                  width: 0.8,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.circle_grid_hex,
                    size: 11,
                    color: Colors.white,
                  ),
                  SizedBox(width: 3),
                  Text(
                    '实况',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (videoOnly) {
      return wrapBadges(_buildVideoPlaceholder(isDark));
    }

    Widget load(int index) {
      if (index == candidates.length) {
        if (widget.errorBuilder != null) {
          return widget.errorBuilder!(context, 'image_load_failed', null);
        }
        if (_hasVideoSource(api)) {
          return _buildVideoPlaceholder(isDark);
        }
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
      final headers = buildJinhuanMediaHeaders(Uri.tryParse(url), api);
      final uri = Uri.parse(url);
      if (uri.origin == api.serverOrigin &&
          uri.path.toLowerCase().endsWith('.svg')) {
        return SvgPicture.network(
          url,
          headers: headers,
          fit: widget.fit,
          placeholderBuilder: widget.placeholderBuilder,
          errorBuilder: (_, _, _) => load(index + 1),
        );
      }
      final isAnimated = isKnownAnimatedImageUrl(
        url,
        forceAnimated: widget.isAnimated,
      );

      if (!kIsWeb) {
        final ImageProvider baseProvider = widget.useDiskCache
            ? jinhuanCachedProvider(url, headers: headers)
            : NetworkImage(url, headers: headers);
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
            if (widget.placeholderBuilder != null) {
              return widget.placeholderBuilder!(context);
            }
            return ColoredBox(
              color: placeholderColor,
              child: _buildJinhuanMediaLoading(context),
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
                child: _buildJinhuanMediaLoading(
                  context,
                  progress:
                      progress.expectedTotalBytes == null ||
                          progress.expectedTotalBytes == 0
                      ? null
                      : progress.cumulativeBytesLoaded /
                            progress.expectedTotalBytes!,
                ),
              ),
        errorBuilder: (_, _, _) => load(index + 1),
      );
    }

    return wrapBadges(load(0));
  }
}

/// 查看器内部图片页（支持缩放、双击快速缩放、零延迟单击关闭、防剧透遮罩、实况照片切换播放）。
class JinhuanViewerPhotoPage extends ConsumerStatefulWidget {
  const JinhuanViewerPhotoPage({
    super.key,
    required this.media,
    required this.showOriginal,
    required this.blurred,
    required this.onRevealBlur,
    required this.onSingleTap,
    required this.onLongPress,
    this.heroTag,
    this.thumbDecodeWidth,
    this.onPlayLivePhoto,
  });

  final MemeMediaItem media;
  final bool showOriginal;
  final bool blurred;
  final String? heroTag;
  final double? thumbDecodeWidth;
  final VoidCallback onRevealBlur;
  final VoidCallback onSingleTap;
  final VoidCallback onLongPress;
  final VoidCallback? onPlayLivePhoto;

  @override
  ConsumerState<JinhuanViewerPhotoPage> createState() =>
      _JinhuanViewerPhotoPageState();
}

class _JinhuanViewerPhotoPageState extends ConsumerState<JinhuanViewerPhotoPage>
    with SingleTickerProviderStateMixin {
  int _candidateIndex = 0;
  int _retryEpoch = 0;
  late final AnimationController _doubleTapAnim;
  Animation<double>? _doubleTapScale;
  VoidCallback? _doubleTapListener;

  // 自定义短窗口单击/双击判定（180ms 内第二次抬手触发双击，缩短单击响应延迟并避免竞技场冲突）。
  static const _doubleTapWindow = Duration(milliseconds: 180);
  Timer? _singleTapTimer;
  Offset? _lastTapUpPosition;
  ExtendedImageGestureState? _gestureState;

  @override
  void initState() {
    super.initState();
    _doubleTapAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  void didUpdateWidget(covariant JinhuanViewerPhotoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.media.url != widget.media.url ||
        oldWidget.media.original != widget.media.original ||
        oldWidget.media.thumbnail != widget.media.thumbnail ||
        oldWidget.showOriginal != widget.showOriginal) {
      _stopDoubleTapAnim();
      _candidateIndex = 0;
    }
  }

  void _stopDoubleTapAnim() {
    _singleTapTimer?.cancel();
    _singleTapTimer = null;
    if (_doubleTapListener != null) {
      _doubleTapScale?.removeListener(_doubleTapListener!);
      _doubleTapListener = null;
    }
    if (_doubleTapAnim.isAnimating) {
      _doubleTapAnim.stop();
    }
  }

  @override
  void dispose() {
    _stopDoubleTapAnim();
    _doubleTapAnim.dispose();
    super.dispose();
  }

  void _handleTapUp(TapUpDetails details) {
    if (widget.blurred) {
      widget.onRevealBlur();
      return;
    }
    final gestureState = _gestureState;
    if (gestureState == null || !gestureState.mounted) {
      widget.onSingleTap();
      return;
    }

    final tapPos = details.globalPosition;
    if (_singleTapTimer != null && _singleTapTimer!.isActive) {
      _singleTapTimer!.cancel();
      _singleTapTimer = null;
      final prev = _lastTapUpPosition;
      _lastTapUpPosition = null;
      if (prev != null && (prev - tapPos).distance <= 48) {
        _triggerDoubleTapZoom(gestureState, tapPos);
        return;
      }
    }

    _lastTapUpPosition = tapPos;
    _singleTapTimer = Timer(_doubleTapWindow, () {
      _singleTapTimer = null;
      _lastTapUpPosition = null;
      if (mounted) widget.onSingleTap();
    });
  }

  void _triggerDoubleTapZoom(
    ExtendedImageGestureState state,
    Offset tapPosition,
  ) {
    final begin = state.gestureDetails?.totalScale ?? 1.0;
    final end = begin > 1.2 ? 1.0 : 2.5;
    _stopDoubleTapAnim();
    _doubleTapAnim.reset();
    _doubleTapScale = Tween<double>(begin: begin, end: end).animate(
      CurvedAnimation(parent: _doubleTapAnim, curve: Curves.easeOutCubic),
    );
    _doubleTapListener = () {
      if (!mounted || !state.mounted) return;
      state.handleDoubleTap(
        scale: _doubleTapScale!.value,
        doubleTapPosition: tapPosition,
      );
    };
    _doubleTapScale!.addListener(_doubleTapListener!);
    _doubleTapAnim.forward();
  }

  Widget _buildThumbnailPlaceholder(
    BuildContext context,
    String thumbUrl,
    JinhuanApiClient api,
  ) {
    final headers = buildJinhuanMediaHeaders(Uri.tryParse(thumbUrl), api);
    final isAnimated = isKnownAnimatedImageUrl(
      thumbUrl,
      forceAnimated: widget.media.kind == 'g',
    );
    if (kIsWeb) {
      return Image.network(
        thumbUrl,
        headers: headers,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final logicalWidth =
        widget.thumbDecodeWidth ?? MediaQuery.sizeOf(context).width;
    final cacheWidth = computeJinhuanDecodeWidth(logicalWidth, dpr);
    final ImageProvider baseProvider = NetworkImage(thumbUrl, headers: headers);
    final ImageProvider provider = (cacheWidth != null && !isAnimated)
        ? ResizeImage(baseProvider, width: cacheWidth)
        : baseProvider;
    return Image(
      image: provider,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(jinhuanApiClientProvider);
    final candidates = buildJinhuanImageCandidates([
      if (widget.showOriginal) widget.media.original,
      widget.media.url,
      widget.media.thumbnail,
      if (!widget.media.viewOnly) widget.media.original,
    ], api);
    final resolvedThumb = resolveJinhuanMediaUrl(
      widget.media.thumbnail,
      baseUrl: api.serverOrigin,
    );
    final thumbUrl =
        (resolvedThumb != null && !isJinhuanVideoUrl(resolvedThumb))
        ? resolvedThumb
        : null;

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

    final currentCandidateIndex = _candidateIndex;
    final url = candidates[currentCandidateIndex];
    final headers = buildJinhuanMediaHeaders(Uri.tryParse(url), api);

    Widget img = ExtendedImage.network(
      url,
      key: ValueKey((url, _retryEpoch)),
      headers: headers,
      cache: false, // 聊天与图廊主图不写入磁盘缓存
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
                  _buildThumbnailPlaceholder(context, thumbUrl, api),
                _buildJinhuanMediaLoading(
                  context,
                  progress:
                      state.loadingProgress?.expectedTotalBytes == null ||
                          state.loadingProgress?.expectedTotalBytes == 0
                      ? null
                      : state.loadingProgress!.cumulativeBytesLoaded /
                            state.loadingProgress!.expectedTotalBytes!,
                ),
              ],
            );
          case LoadState.completed:
            return ExtendedImageGesture(
              state,
              imageBuilder: (image, {imageGestureState}) {
                _gestureState = imageGestureState;
                return image;
              },
            );
          case LoadState.failed:
            _gestureState = null;
            if (currentCandidateIndex + 1 < candidates.length) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _candidateIndex == currentCandidateIndex) {
                  setState(() => _candidateIndex = currentCandidateIndex + 1);
                }
              });
              return _buildJinhuanMediaLoading(context);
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
    } else if (widget.media.isLivePhoto && widget.onPlayLivePhoto != null) {
      img = Stack(
        fit: StackFit.expand,
        children: [
          img,
          Positioned(
            left: 16,
            bottom: 84,
            child: GestureDetector(
              onTap: widget.onPlayLivePhoto,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.56),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.play_circle_fill,
                      size: 14,
                      color: Colors.white,
                    ),
                    SizedBox(width: 5),
                    Text(
                      '实况 · 点击播放',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: _handleTapUp,
      onLongPress: widget.blurred ? null : widget.onLongPress,
      child: img,
    );
  }
}

/// 查看器内部视频/实况播放页。
///
/// - 尊重 `blurred` 防剧透遮罩（点击揭示后才初始化并播放）。
/// - 使用 `ExtendedImageSlidePageHandler.heroBuilderForSlidingPage` 配合封面占位，
///   消除 Hero 包裹在 handler 外侧导致的错位与闪黑。
/// - 进度条区域通过水平手势隔离避免与左右翻页冲突。
/// - `_initController` 具备重入保护与旧控制器安全释放，且监听 `videoUrl` 变化重初始化。
class JinhuanViewerVideoPage extends ConsumerStatefulWidget {
  const JinhuanViewerVideoPage({
    super.key,
    required this.media,
    required this.active,
    required this.blurred,
    required this.onRevealBlur,
    required this.onTapChrome,
    this.onLongPress,
    this.heroTag,
    this.isLivePhotoMode = false,
    this.onExitLivePhoto,
  });

  final MemeMediaItem media;
  final bool active;
  final bool blurred;
  final String? heroTag;
  final bool isLivePhotoMode;
  final VoidCallback onRevealBlur;
  final VoidCallback onTapChrome;
  final void Function(VoidCallback? changeSpeed)? onLongPress;
  final VoidCallback? onExitLivePhoto;

  @override
  ConsumerState<JinhuanViewerVideoPage> createState() =>
      _JinhuanViewerVideoPageState();
}

class _JinhuanViewerVideoPageState
    extends ConsumerState<JinhuanViewerVideoPage> {
  VideoPlayerController? _controller;
  String? _error;
  bool _muted = false;
  VideoPlayerController? _pending;
  int _initGeneration = 0;

  bool get _visible => widget.active && !widget.blurred;

  @override
  void initState() {
    super.initState();
    _muted = widget.isLivePhotoMode;
    if (_visible) unawaited(_initController());
  }

  @override
  void didUpdateWidget(covariant JinhuanViewerVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        oldWidget.media.videoUrl != widget.media.videoUrl ||
        oldWidget.media.original != widget.media.original ||
        oldWidget.media.url != widget.media.url ||
        oldWidget.isLivePhotoMode != widget.isLivePhotoMode;
    if (changed || widget.blurred) {
      _cancelInitialization();
      _controller?.dispose();
      _controller = null;
      _muted = widget.isLivePhotoMode;
      _error = null;
    }
    if (!_visible) {
      _cancelInitialization();
      if (_controller?.value.isPlaying ?? false) _controller?.pause();
    } else if (changed || !oldWidget.active || oldWidget.blurred) {
      if (_controller == null) {
        _error = null;
        unawaited(_initController());
      } else {
        _controller!.play();
      }
    }
  }

  void _cancelInitialization() {
    _initGeneration++;
    _pending?.dispose();
    _pending = null;
  }

  Future<void> _initController() async {
    final gen = ++_initGeneration;
    bool current() => mounted && gen == _initGeneration && _visible;
    final api = ref.read(jinhuanApiClientProvider);
    final candidates = buildJinhuanVideoCandidates([
      widget.media.videoUrl,
      if (isJinhuanVideoUrl(widget.media.url)) widget.media.url,
      if (isJinhuanVideoUrl(widget.media.original)) widget.media.original,
    ], api);
    for (final resolved in candidates) {
      final uri = Uri.parse(resolved);
      for (var attempt = 0; attempt < 2; attempt++) {
        if (!current()) return;
        final ctrl = VideoPlayerController.networkUrl(
          uri,
          httpHeaders:
              buildJinhuanMediaHeaders(uri, api, isVideo: true) ?? const {},
        );
        _pending = ctrl;
        try {
          await ctrl.initialize().timeout(const Duration(seconds: 12));
          if (!current()) return;
          await ctrl.setLooping(true);
          if (!current()) return;
          await ctrl.setVolume(_muted ? 0 : 1);
          if (!current()) return;
          await ctrl.play();
          if (!current()) return;
          _pending = null;
          setState(() => _controller = ctrl);
          return;
        } on Exception catch (error) {
          if (!current()) return;
          debugPrint('视频初始化失败 ($error)');
          _pending = null;
          // Native creation can fail before the plugin completes its disposal gate.
          unawaited(ctrl.dispose());
          if (attempt == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 240));
          }
        }
      }
    }
    if (current()) {
      setState(() => _error = candidates.isEmpty ? '无效的视频地址' : '视频加载失败');
    }
  }

  @override
  void dispose() {
    _cancelInitialization();
    _controller?.dispose();
    super.dispose();
  }

  Widget _buildPoster(BuildContext context) {
    final api = ref.watch(jinhuanApiClientProvider);
    final candidates = buildJinhuanImageCandidates([
      widget.media.thumbnail,
      widget.media.url,
    ], api);
    if (candidates.isEmpty) {
      return const ColoredBox(color: Colors.black);
    }
    final posterUrl = candidates.first;
    final headers = buildJinhuanMediaHeaders(Uri.tryParse(posterUrl), api);
    return Image(
      image: NetworkImage(posterUrl, headers: headers),
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
    );
  }

  String _speedLabel(double speed) =>
      '${speed.toString().replaceFirst(RegExp(r'\.0$'), '')}×';

  Future<void> _selectSpeed() async {
    final ctrl = _controller;
    if (!_visible || ctrl == null || widget.isLivePhotoMode) return;
    final speed = await showModalBottomSheet<double>(
      context: context,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final rate in const <double>[.5, .75, 1, 1.25, 1.5, 2])
                ListTile(
                  title: Text(_speedLabel(rate)),
                  selected: ctrl.value.playbackSpeed == rate,
                  trailing: ctrl.value.playbackSpeed == rate
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(sheet, rate),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || !_visible || ctrl != _controller || speed == null) return;
    final previous = ctrl.value.playbackSpeed;
    try {
      await ctrl.setPlaybackSpeed(speed);
    } on Exception {
      if (!mounted || ctrl != _controller) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('当前视频不支持此倍速')));
      try {
        await ctrl.setPlaybackSpeed(previous);
      } on Exception catch (error) {
        debugPrint('恢复播放速度失败：$error');
      }
    }
  }

  void _seekByFraction(VideoPlayerController ctrl, double dx, double width) {
    final duration = ctrl.value.duration;
    if (width <= 0 || duration <= Duration.zero) return;
    final ratio = (dx / width).clamp(0.0, 1.0);
    ctrl.seekTo(duration * ratio);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;

    Widget content;
    if (widget.blurred) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onRevealBlur,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: _buildPoster(context),
            ),
            Center(
              child: FilledButton(
                onPressed: widget.onRevealBlur,
                child: const Text('点击查看视频'),
              ),
            ),
          ],
        ),
      );
    } else if (_error != null) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTapChrome,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Opacity(opacity: 0.35, child: _buildPoster(context)),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      if (!_visible || _error == null) return;
                      setState(() => _error = null);
                      unawaited(_initController());
                    },
                    child: const Text(
                      '重试',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else if (ctrl == null || !ctrl.value.isInitialized) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTapChrome,
        child: Stack(
          fit: StackFit.expand,
          alignment: Alignment.center,
          children: [_buildPoster(context), _buildJinhuanMediaLoading(context)],
        ),
      );
    } else {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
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
                                icon: const Icon(
                                  CupertinoIcons.play_circle_fill,
                                ),
                                onPressed: ctrl.play,
                              ),
                      ),
                      if (widget.isLivePhotoMode &&
                          widget.onExitLivePhoto != null)
                        Positioned(
                          left: 12,
                          top: 12,
                          child: GestureDetector(
                            onTap: widget.onExitLivePhoto,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.56),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                              child: const Text(
                                '实况 · 查看静态图',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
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
                        // 拦截水平拖拽手势，避免拖动视频进度条时触发外层 PageView 左右翻页。
                        child: LayoutBuilder(
                          builder: (context, constraints) => GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragStart: (details) => _seekByFraction(
                              ctrl,
                              details.localPosition.dx,
                              constraints.maxWidth,
                            ),
                            onHorizontalDragUpdate: (details) =>
                                _seekByFraction(
                                  ctrl,
                                  details.localPosition.dx,
                                  constraints.maxWidth,
                                ),
                            onTapDown: (details) => _seekByFraction(
                              ctrl,
                              details.localPosition.dx,
                              constraints.maxWidth,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: VideoProgressIndicator(
                                ctrl,
                                allowScrubbing: false,
                                padding: EdgeInsets.zero,
                                colors: const VideoProgressColors(
                                  playedColor: Colors.white,
                                  bufferedColor: Colors.white38,
                                  backgroundColor: Colors.white24,
                                ),
                              ),
                            ),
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
                      if (!widget.isLivePhotoMode)
                        TextButton(
                          onPressed: _selectSpeed,
                          onLongPress: _selectSpeed,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          child: Text(
                            value.playbackSpeed == 1
                                ? '倍速'
                                : _speedLabel(value.playbackSpeed),
                          ),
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

    return ExtendedImageSlidePageHandler(
      heroBuilderForSlidingPage: widget.heroTag == null
          ? null
          : (Widget result) => Hero(tag: widget.heroTag!, child: result),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: widget.blurred || widget.onLongPress == null
            ? null
            : () => widget.onLongPress!(
                widget.isLivePhotoMode || ctrl == null ? null : _selectSpeed,
              ),
        child: content,
      ),
    );
  }
}
