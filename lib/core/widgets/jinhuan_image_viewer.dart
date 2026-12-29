import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/models/gallery_model.dart';
import '../network/jinhuan_api_client.dart';
import '../storage/app_preferences.dart';
import '../storage/jinhuan_media_cache.dart';
import 'jinhuan_ui_kit.dart';

const _mediaSaveChannel = MethodChannel('jinhuan/media_save');

class JinhuanMediaImage extends ConsumerStatefulWidget {
  const JinhuanMediaImage({
    super.key,
    required this.sources,
    this.fit = BoxFit.contain,
    this.allowHtml = true,
    this.allowRetry = true,
    this.decodeWidth,
    this.onLoaded,
    this.placeholderBuilder,
    this.errorBuilder,
  });

  final List<String?> sources;
  final BoxFit fit;
  final bool allowHtml;
  final bool allowRetry;
  final double? decodeWidth;
  final VoidCallback? onLoaded;
  final WidgetBuilder? placeholderBuilder;
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;

  @override
  ConsumerState<JinhuanMediaImage> createState() => _JinhuanMediaImageState();
}

class _JinhuanMediaImageState extends ConsumerState<JinhuanMediaImage> {
  int _retryCount = 0;

  void _retry(List<String> candidates) {
    for (final url in candidates) {
      jinhuanMediaCache.removeFile(url);
    }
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
    final urls = <String>{};
    for (final source in widget.sources) {
      final url = resolveJinhuanMediaUrl(source, baseUrl: api.serverOrigin);
      if (url == null) continue;
      final lowerPath = Uri.tryParse(url)?.path.toLowerCase() ?? '';
      if (lowerPath.endsWith('.mp4') ||
          lowerPath.endsWith('.webm') ||
          lowerPath.endsWith('.mov') ||
          lowerPath.endsWith('.m4v')) {
        continue;
      }
      urls.add(url);
      if (Uri.parse(url).origin != api.serverOrigin) {
        urls.add(
          Uri.parse(api.serverOrigin)
              .replace(path: '/ext', queryParameters: {'u': url})
              .toString(),
        );
      }
    }
    final candidates = urls.toList();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final placeholderColor = isDark
        ? const Color(0xFF1A1D21)
        : const Color(0xFFEDEEF2);

    Widget load(int index) {
      if (index == candidates.length) {
        if (widget.errorBuilder != null) {
          return widget.errorBuilder!(context, 'image_load_failed', null);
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
                    onPressed: () => _retry(candidates),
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
      final cookie = api.sessionCookie;
      final isSiteImg =
          parsed != null &&
          parsed.origin == api.serverOrigin &&
          parsed.path.startsWith('/img/');
      final isBiliCdn =
          parsed != null &&
          (parsed.host == 'hdslb.com' || parsed.host.endsWith('.hdslb.com'));
      final headers = !kIsWeb
          ? (isSiteImg && cookie != null && cookie.isNotEmpty
                ? {'Cookie': cookie.contains('=') ? cookie : 'sid=$cookie'}
                : isBiliCdn
                ? const {'Referer': 'https://www.bilibili.com/'}
                : null)
          : null;
      if (parsed != null &&
          parsed.origin == api.serverOrigin &&
          parsed.path.toLowerCase().endsWith('.svg')) {
        return SvgPicture.network(
          url,
          headers: headers,
          fit: widget.fit,
          placeholderBuilder: widget.placeholderBuilder,
          errorBuilder: (_, _, _) => load(index + 1),
        );
      }
      if (!kIsWeb) {
        final ImageProvider baseProvider = CachedNetworkImageProvider(
          url,
          cacheManager: jinhuanMediaCache,
          headers: headers,
        );
        final isAnimated =
            parsed?.path.toLowerCase().endsWith('.gif') ?? false;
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
            return widget.placeholderBuilder?.call(context) ??
                ColoredBox(color: placeholderColor);
          },
          errorBuilder: (context, error, stackTrace) =>
              index + 1 == candidates.length && widget.errorBuilder != null
              ? widget.errorBuilder!(context, error, stackTrace)
              : load(index + 1),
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
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : widget.placeholderBuilder?.call(context) ??
                  ColoredBox(color: placeholderColor),
        errorBuilder: (context, error, stackTrace) =>
            index + 1 == candidates.length && widget.errorBuilder != null
            ? widget.errorBuilder!(context, error, stackTrace)
            : load(index + 1),
      );
    }

    return load(0);
  }
}

Future<void> showJinhuanImageViewer(
  BuildContext context, {
  required List<MemeMediaItem> images,
  int initialIndex = 0,
  bool respectBlur = false,
  bool allowOriginal = true,
  Future<List<MemeMediaItem>> Function()? loadMore,
}) {
  if (images.isEmpty) return Future.value();
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, _, _) => _ImageViewer(
        images: images,
        initialIndex: initialIndex,
        respectBlur: respectBlur,
        allowOriginal: allowOriginal,
        loadMore: loadMore,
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
            scale: Tween<double>(begin: 0.93, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class _ImageViewer extends ConsumerStatefulWidget {
  const _ImageViewer({
    required this.images,
    required this.initialIndex,
    required this.respectBlur,
    required this.allowOriginal,
    required this.loadMore,
  });

  final List<MemeMediaItem> images;
  final int initialIndex;
  final bool respectBlur;
  final bool allowOriginal;
  final Future<List<MemeMediaItem>> Function()? loadMore;

  @override
  ConsumerState<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends ConsumerState<_ImageViewer> {
  late List<MemeMediaItem> _images = widget.images;
  late int _index = widget.initialIndex.clamp(0, _images.length - 1);
  late final Set<int> _revealed;
  late final _pages = PageController(initialPage: _index);
  final _transform = TransformationController();
  String? _error;
  bool _showOriginal = false;
  bool _zoomed = false;
  bool _saving = false;
  double _dismissOffsetY = 0;
  bool _dismissDragging = false;

  void _updateZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  void _changeImage(int index) {
    if (_index == index) return;
    _transform.value = Matrix4.identity();
    setState(() {
      _index = index;
      _showOriginal = false;
    });
  }

  void _goToPage(int index) {
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    _revealed = {_index};
    _transform.addListener(_updateZoom);
    if (widget.loadMore != null) _loadImages();
  }

  @override
  void dispose() {
    _pages.dispose();
    _transform.dispose();
    super.dispose();
  }

  Future<void> _loadImages() async {
    try {
      final images = await widget.loadMore!();
      if (mounted && images.length > _images.length) {
        setState(() => _images = images);
      }
    } catch (_) {
      if (mounted) setState(() => _error = '其余图片加载失败');
    }
  }

  bool _isBlurred(int index) =>
      widget.respectBlur &&
      _images[index].blurred &&
      !_revealed.contains(index);

  bool _canShowOriginal(int index) =>
      widget.allowOriginal &&
      !_images[index].viewOnly &&
      !_isBlurred(index) &&
      _images[index].original?.isNotEmpty == true;

  Future<void> _showSaveMenu(int index) async {
    if (kIsWeb || _saving) return;
    HapticFeedback.mediumImpact();
    final save = await showCupertinoModalPopup<bool>(
      context: context,
      useRootNavigator: true,
      builder: (sheetCtx) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheetCtx, true),
            child: const Text('保存到相册'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(sheetCtx, false),
          child: const Text('取消'),
        ),
      ),
    );
    if (save != true || !mounted) return;
    await _saveImageToGallery(index);
  }

  Future<void> _saveImageToGallery(int index) async {
    if (_saving || index < 0 || index >= _images.length) return;
    setState(() => _saving = true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final image = _images[index];
      final sources = [
        if (_showOriginal && _canShowOriginal(index)) image.original,
        image.url,
        image.thumbnail,
      ];
      final urls = <String>[];
      for (final src in sources) {
        final url = resolveJinhuanMediaUrl(src, baseUrl: api.serverOrigin);
        if (url != null && !urls.contains(url)) urls.add(url);
      }
      if (urls.isEmpty) {
        if (mounted) {
          JinhuanToast.show(context, '暂无可保存的图片地址', type: JinhuanToastType.error);
        }
        return;
      }

      Uint8List? bytes;
      String? resolvedUrl;
      final cookie = api.sessionCookie;
      for (final url in urls) {
        try {
          final parsed = Uri.tryParse(url);
          final isSiteImg =
              parsed != null &&
              parsed.origin == api.serverOrigin &&
              parsed.path.startsWith('/img/');
          final headers =
              isSiteImg && cookie != null && cookie.isNotEmpty
              ? {'Cookie': cookie.contains('=') ? cookie : 'sid=$cookie'}
              : null;
          final file = await jinhuanMediaCache.getSingleFile(
            url,
            headers: headers,
          );
          final data = await file.readAsBytes();
          if (data.isNotEmpty) {
            bytes = data;
            resolvedUrl = url;
            break;
          }
        } catch (_) {}
      }
      if (bytes == null || resolvedUrl == null) {
        if (mounted) {
          JinhuanToast.show(context, '图片下载失败，请重试', type: JinhuanToastType.error);
        }
        return;
      }

      final path = Uri.tryParse(resolvedUrl)?.path.toLowerCase() ?? '';
      final ext = path.endsWith('.png')
          ? 'png'
          : path.endsWith('.gif')
          ? 'gif'
          : path.endsWith('.webp')
          ? 'webp'
          : 'jpg';
      final mime = switch (ext) {
        'png' => 'image/png',
        'gif' => 'image/gif',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      await _mediaSaveChannel.invokeMethod<bool>('saveImage', {
        'bytes': bytes,
        'filename': 'jinhuan_${DateTime.now().millisecondsSinceEpoch}.$ext',
        'mime': mime,
      });
      if (mounted) {
        JinhuanToast.show(context, '已保存到相册', type: JinhuanToastType.success);
      }
    } on PlatformException catch (e) {
      if (mounted) {
        JinhuanToast.show(
          context,
          e.message ?? '保存失败',
          type: JinhuanToastType.error,
        );
      }
    } catch (_) {
      if (mounted) {
        JinhuanToast.show(context, '保存失败，请重试', type: JinhuanToastType.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _imagePage(BuildContext context, int index) {
    final image = _images[index];
    final blurred = _isBlurred(index);
    final current = index == _index;
    return InteractiveViewer(
      transformationController: current ? _transform : null,
      panEnabled: current && _zoomed,
      maxScale: 5,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: blurred ? null : () => Navigator.of(context).pop(),
              onLongPress: blurred ? null : () => _showSaveMenu(index),
              child: ImageFiltered(
                enabled: blurred,
                imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: JinhuanMediaImage(
                  sources: [
                    if (current && _showOriginal && _canShowOriginal(index))
                      image.original,
                    image.url,
                    image.thumbnail,
                    if (_canShowOriginal(index)) image.original,
                  ],
                  allowHtml: !blurred,
                  allowRetry: false,
                ),
              ),
            ),
            if (blurred)
              Center(
                child: FilledButton(
                  onPressed: () => setState(() => _revealed.add(index)),
                  child: const Text('显示图片'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dismissProgress = (_dismissOffsetY.abs() / 220).clamp(0.0, 1.0);
    final bgAlpha = (0.94 * (1 - dismissProgress * 0.72)).clamp(0.2, 0.94);
    final blurSigma = 14.0 * (1 - dismissProgress);
    final dragScale = 1.0 - dismissProgress * 0.14;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
      child: Material(
        color: Colors.black.withValues(alpha: bgAlpha),
        child: Stack(
        fit: StackFit.expand,
        children: [
          // Full-bleed floating image stage with swipe-down-to-dismiss
          GestureDetector(
            onVerticalDragStart: _zoomed
                ? null
                : (_) => setState(() => _dismissDragging = true),
            onVerticalDragUpdate: _zoomed
                ? null
                : (details) => setState(() {
                    _dismissOffsetY += details.delta.dy;
                  }),
            onVerticalDragEnd: _zoomed
                ? null
                : (details) {
                    final velocity = details.primaryVelocity ?? 0;
                    if (_dismissOffsetY.abs() > 105 || velocity.abs() > 750) {
                      Navigator.of(context).pop();
                    } else {
                      setState(() {
                        _dismissDragging = false;
                        _dismissOffsetY = 0;
                      });
                    }
                  },
            onVerticalDragCancel: () => setState(() {
              _dismissDragging = false;
              _dismissOffsetY = 0;
            }),
            child: AnimatedContainer(
              duration: _dismissDragging
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              transform: Matrix4.identity()
                ..translateByDouble(0.0, _dismissOffsetY, 0.0, 1.0)
                ..scaleByDouble(dragScale, dragScale, 1.0, 1.0),
              transformAlignment: Alignment.center,
              child: PageView.builder(
                controller: _pages,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                onPageChanged: _changeImage,
                itemCount: _images.length,
                itemBuilder: _imagePage,
              ),
            ),
          ),

          // Floating top controls (fade out while dragging down)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: _dismissDragging,
              child: Opacity(
                opacity: (1 - dismissProgress * 2.5).clamp(0.0, 1.0),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                    child: Row(
                      children: [
                        _ViewerPillButton(
                          onTap: () => Navigator.of(context).pop(),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.48),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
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
                        if (_canShowOriginal(_index))
                          _ViewerPillButton(
                            onTap: () => setState(
                              () => _showOriginal = !_showOriginal,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            child: Text(
                              _showOriginal ? '看打码版' : '看原图',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        else
                          const SizedBox(width: 38),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Floating bottom navigation / error pills
          if (_error != null || _images.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                ignoring: _dismissDragging,
                child: Opacity(
                  opacity: (1 - dismissProgress * 2.5).clamp(0.0, 1.0),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _ViewerPillButton(
                                onTap: () {
                                  setState(() => _error = null);
                                  _loadImages();
                                },
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                child: Text(
                                  '$_error，重试',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ),
                          if (_images.length > 1)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _ViewerPillButton(
                                  onTap: _index > 0
                                      ? () => _goToPage(_index - 1)
                                      : null,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    '上一张',
                                    style: TextStyle(
                                      color: _index > 0
                                          ? Colors.white
                                          : Colors.white38,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                _ViewerPillButton(
                                  onTap: _index + 1 < _images.length
                                      ? () => _goToPage(_index + 1)
                                      : null,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    '下一张',
                                    style: TextStyle(
                                      color: _index + 1 < _images.length
                                          ? Colors.white
                                          : Colors.white38,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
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
}

class _ViewerPillButton extends StatelessWidget {
  const _ViewerPillButton({
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.all(8),
  });

  final VoidCallback? onTap;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.48),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: child,
      ),
    );
  }
}
