import 'dart:async';
import 'dart:ui';

import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/gallery_model.dart';
import '../network/jinhuan_api_client.dart';
import '../storage/app_preferences.dart';
import 'jinhuan_ui_kit.dart';
import 'viewer/jinhuan_media_helpers.dart';
import 'viewer/jinhuan_viewer_pages.dart';

export 'jinhuan_cached_image.dart'
    show kJinhuanBrowserUserAgent, jinhuanMediaHeadersFor;
export 'viewer/jinhuan_media_helpers.dart'
    show buildJinhuanMediaHeaders, buildJinhuanImageCandidates;
export 'viewer/jinhuan_viewer_pages.dart'
    show JinhuanMediaHero, JinhuanMediaImage;

/// 打开微信风格全屏媒体查看器（支持图片、视频与实况照片）。
///
/// 当提供 [heroTags] 与 [isHeroVisible] 时：
/// - 打开时平滑从点击气泡位置 Hero 放大。
/// - 关闭或系统返回时按当前页检测 [isHeroVisible]：在屏则 Hero 归位；
///   离屏则关闭 Hero 并原地缩放（0.92 -> 1.0）叠加淡出。
Future<void> showJinhuanImageViewer(
  BuildContext context, {
  required List<MemeMediaItem> images,
  int initialIndex = 0,
  bool respectBlur = false,
  bool allowOriginal = true,
  Future<List<MemeMediaItem>> Function()? loadMore,
  List<String?>? heroTags,
  bool Function(String tag)? isHeroVisible,
  double? thumbDecodeWidth,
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
        thumbDecodeWidth: thumbDecodeWidth,
      ),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
            child: child,
          ),
        );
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
    this.thumbDecodeWidth,
  });

  final List<MemeMediaItem> images;
  final int initialIndex;
  final bool respectBlur;
  final bool allowOriginal;
  final Future<List<MemeMediaItem>> Function()? loadMore;
  final List<String?>? heroTags;
  final bool Function(String tag)? isHeroVisible;
  final double? thumbDecodeWidth;

  @override
  ConsumerState<_JinhuanMediaViewer> createState() =>
      _JinhuanMediaViewerState();
}

class _JinhuanMediaViewerState extends ConsumerState<_JinhuanMediaViewer> {
  late final ExtendedPageController _pageController;
  late List<MemeMediaItem> _images;
  late int _index;
  bool _showOriginal = false;
  bool _showChrome = true;
  bool _chromeBeforeSlide = true;
  bool _wasSliding = false;
  bool _saving = false;
  bool _disableHeroOnPop = false;
  bool _allowSystemPop = false;
  final Set<int> _revealedIndices = <int>{};
  final Set<int> _livePlayingIndices = <int>{};

  @override
  void initState() {
    super.initState();
    _images = List<MemeMediaItem>.of(widget.images);
    _index = widget.initialIndex;
    _pageController = ExtendedPageController(initialPage: _index);
    final loader = widget.loadMore;
    if (loader != null) {
      unawaited(_loadMoreMedia(loader));
    }
  }

  Future<void> _loadMoreMedia(
    Future<List<MemeMediaItem>> Function() loader,
  ) async {
    try {
      final more = await loader();
      if (!mounted || more.length <= _images.length) return;
      setState(() => _images = List<MemeMediaItem>.of(more));
    } on Exception catch (error) {
      debugPrint('查看器追加加载更多媒体失败: $error');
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

  bool _isHeroVisibleAt(int i) {
    final tag = _heroTagAt(i);
    if (tag == null) return false;
    return widget.isHeroVisible?.call(tag) ?? true;
  }

  void _popWithHeroCheck() {
    if (_allowSystemPop) return;
    final visible = _isHeroVisibleAt(_index);
    if (!visible) {
      setState(() {
        _disableHeroOnPop = true;
        _allowSystemPop = true;
      });
      // 等待一帧让 Hero 节点卸载后再 pop，确保离屏退场走缩放+淡出动画而非飞向屏外。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
      return;
    }
    setState(() {
      _disableHeroOnPop = false;
      _allowSystemPop = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  bool _canShowOriginal(int i) {
    if (!widget.allowOriginal) return false;
    final item = _images[i];
    final orig = item.original?.trim() ?? '';
    return orig.isNotEmpty && orig != (item.url?.trim() ?? '');
  }

  Future<void> _saveCurrentMedia() async {
    if (_saving || kIsWeb) return;
    final item = _images[_index];
    final api = ref.read(jinhuanApiClientProvider);

    setState(() => _saving = true);
    try {
      final result = await saveJinhuanMediaToAlbum(
        item: item,
        api: api,
        preferOriginal: _showOriginal && _canShowOriginal(_index),
      );
      if (mounted) {
        JinhuanToast.show(context, result.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openInBrowser() async {
    final item = _images[_index];
    final api = ref.read(jinhuanApiClientProvider);
    final raw = (item.isVideo || _livePlayingIndices.contains(_index))
        ? item.videoUrl
        : (_showOriginal && _canShowOriginal(_index)
              ? item.original
              : item.url ?? item.thumbnail);
    final resolved = resolveJinhuanMediaUrl(raw, baseUrl: api.serverOrigin);
    if (resolved == null) return;
    try {
      if (await launchUrl(
        Uri.parse(resolved),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } on Exception catch (error) {
      debugPrint('浏览器打开失败：$error');
    }
    if (mounted) JinhuanToast.show(context, '无法打开浏览器');
  }

  Future<void> _showMediaActions([VoidCallback? changeSpeed]) async {
    final index = _index;
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (changeSpeed != null)
                ListTile(
                  leading: const Icon(Icons.speed),
                  title: const Text('播放倍速'),
                  onTap: () => Navigator.pop(sheet, changeSpeed),
                ),
              if (!kIsWeb)
                ListTile(
                  leading: const Icon(CupertinoIcons.arrow_down_to_line),
                  title: Text(_saving ? '保存中…' : '保存'),
                  enabled: !_saving,
                  onTap: () =>
                      Navigator.pop<VoidCallback>(sheet, _saveCurrentMedia),
                ),
              ListTile(
                leading: const Icon(CupertinoIcons.compass),
                title: const Text('在浏览器打开'),
                onTap: () => Navigator.pop<VoidCallback>(sheet, _openInBrowser),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && index == _index) action?.call();
  }

  String _viewerTitle(MemeMediaItem item) {
    if (_images.length > 1) return '${_index + 1} / ${_images.length}';
    if (item.isVideo) return '查看视频';
    if (item.isLivePhoto) return '实况照片';
    return '查看图片';
  }

  @override
  Widget build(BuildContext context) {
    final item = _images[_index];
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final playingLive =
        item.isLivePhoto && _livePlayingIndices.contains(_index);
    final showOriginalAction =
        !item.isVideo && !playingLive && _canShowOriginal(_index);

    return PopScope(
      canPop: _allowSystemPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _popWithHeroCheck();
      },
      child: ExtendedImageSlidePage(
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
          final sliding = state.isSliding && state.offset != Offset.zero;
          if (sliding && !_wasSliding) {
            _wasSliding = true;
            _chromeBeforeSlide = _showChrome;
            final shouldDisableHero = !_isHeroVisibleAt(_index);
            if (_showChrome || _disableHeroOnPop != shouldDisableHero) {
              setState(() {
                _showChrome = false;
                _disableHeroOnPop = shouldDisableHero;
              });
            }
          } else if (!sliding && _wasSliding) {
            // 取消下拉并复位到 Offset.zero 时，恢复顶底栏与当前页的 Hero 在屏判定。
            _wasSliding = false;
            final shouldDisableHero = !_isHeroVisibleAt(_index);
            if (_showChrome != _chromeBeforeSlide ||
                _disableHeroOnPop != shouldDisableHero) {
              setState(() {
                _showChrome = _chromeBeforeSlide;
                _disableHeroOnPop = shouldDisableHero;
              });
            }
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
                    // 切页后按新页面重新评估 Hero 是否在屏，避免被前页锁死。
                    _disableHeroOnPop = !_isHeroVisibleAt(i);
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
                  final showAsVideo =
                      media.isVideo ||
                      (media.isLivePhoto && _livePlayingIndices.contains(i));

                  if (showAsVideo) {
                    return JinhuanViewerVideoPage(
                      media: media,
                      active: i == _index,
                      blurred: blurred,
                      heroTag: useHero ? tag : null,
                      isLivePhotoMode: media.isLivePhoto,
                      onLongPress: _showMediaActions,
                      onRevealBlur: () =>
                          setState(() => _revealedIndices.add(i)),
                      onTapChrome: () =>
                          setState(() => _showChrome = !_showChrome),
                      onExitLivePhoto: media.isLivePhoto
                          ? () => setState(() => _livePlayingIndices.remove(i))
                          : null,
                    );
                  }

                  return JinhuanViewerPhotoPage(
                    media: media,
                    showOriginal: i == _index && _showOriginal,
                    blurred: blurred,
                    heroTag: useHero ? tag : null,
                    thumbDecodeWidth: widget.thumbDecodeWidth,
                    onRevealBlur: () => setState(() => _revealedIndices.add(i)),
                    onSingleTap: _popWithHeroCheck,
                    onLongPress: _showMediaActions,
                    onPlayLivePhoto: media.isLivePhoto
                        ? () => setState(() => _livePlayingIndices.add(i))
                        : null,
                  );
                },
              ),
              // 顶部毛玻璃导航栏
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
                            _viewerTitle(item),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        _GlassPill(
                          onTap: _popWithHeroCheck,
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
              // 底部毛玻璃工具栏
              if (item.isLivePhoto || showOriginalAction)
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
                              if (item.isLivePhoto) ...[
                                _ToolbarAction(
                                  icon: playingLive
                                      ? CupertinoIcons.photo
                                      : CupertinoIcons.play_circle,
                                  label: playingLive ? '看静态图' : '播放实况',
                                  onTap: () => setState(() {
                                    if (playingLive) {
                                      _livePlayingIndices.remove(_index);
                                    } else {
                                      _livePlayingIndices.add(_index);
                                    }
                                  }),
                                ),
                                if (showOriginalAction) _toolbarDivider(),
                              ],
                              if (showOriginalAction) ...[
                                _ToolbarAction(
                                  icon: CupertinoIcons
                                      .arrow_up_left_arrow_down_right,
                                  label: _showOriginal ? '已看原图' : '看原图',
                                  onTap: () => setState(
                                    () => _showOriginal = !_showOriginal,
                                  ),
                                ),
                              ],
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
