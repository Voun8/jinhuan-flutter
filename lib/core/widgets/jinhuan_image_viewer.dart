import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/gallery_model.dart';
import '../network/jinhuan_api_client.dart';
import '../storage/app_preferences.dart';

class JinhuanMediaImage extends ConsumerWidget {
  const JinhuanMediaImage({
    super.key,
    required this.sources,
    this.fit = BoxFit.contain,
    this.allowHtml = true,
  });

  final List<String?> sources;
  final BoxFit fit;
  final bool allowHtml;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(jinhuanApiClientProvider);
    final urls = <String>{};
    for (final source in sources) {
      final url = resolveJinhuanMediaUrl(source, baseUrl: api.serverOrigin);
      if (url == null) continue;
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

    Widget load(int index) {
      if (index == candidates.length) {
        return const Center(child: Text('图片加载失败'));
      }
      final url = candidates[index];
      final cookie = api.sessionCookie;
      final headers =
          !kIsWeb &&
              Uri.parse(url).origin == api.serverOrigin &&
              cookie != null &&
              cookie.isNotEmpty &&
              Uri.parse(url).path.startsWith('/img/')
          ? {'Cookie': cookie.contains('=') ? cookie : 'sid=$cookie'}
          : null;
      return Image.network(
        url,
        headers: headers,
        webHtmlElementStrategy: allowHtml
            ? WebHtmlElementStrategy.fallback
            : WebHtmlElementStrategy.never,
        width: double.infinity,
        height: double.infinity,
        fit: fit,
        loadingBuilder: (_, child, progress) => progress == null
            ? child
            : const Center(child: CircularProgressIndicator()),
        errorBuilder: (_, _, _) => load(index + 1),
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
    MaterialPageRoute(
      builder: (_) => _ImageViewer(
        images: images,
        initialIndex: initialIndex,
        respectBlur: respectBlur,
        allowOriginal: allowOriginal,
        loadMore: loadMore,
      ),
    ),
  );
}

class _ImageViewer extends StatefulWidget {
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
  State<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<_ImageViewer> {
  late List<MemeMediaItem> _images = widget.images;
  late int _index = widget.initialIndex;
  late final _revealed = <int>{widget.initialIndex};
  String? _error;
  bool _showOriginal = false;

  void _changeImage(int index) => setState(() {
    _index = index;
    _showOriginal = false;
  });

  @override
  void initState() {
    super.initState();
    if (widget.loadMore != null) _loadImages();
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

  @override
  Widget build(BuildContext context) {
    final image = _images[_index];
    final blurred =
        widget.respectBlur && image.blurred && !_revealed.contains(_index);
    final canShowOriginal =
        widget.allowOriginal &&
        !image.viewOnly &&
        !blurred &&
        image.original?.isNotEmpty == true;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          _images.length > 1 ? '${_index + 1} / ${_images.length}' : '查看图片',
        ),
        actions: [
          if (canShowOriginal)
            TextButton(
              onPressed: () => setState(() => _showOriginal = !_showOriginal),
              child: Text(_showOriginal ? '看打码版' : '看原图'),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                key: ValueKey(_index),
                maxScale: 5,
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Colors.white),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: blurred
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: ImageFiltered(
                          enabled: blurred,
                          imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                          child: JinhuanMediaImage(
                            sources: [
                              if (_showOriginal && canShowOriginal)
                                image.original,
                              image.url,
                              image.thumbnail,
                            ],
                            allowHtml: !blurred,
                          ),
                        ),
                      ),
                      if (blurred)
                        Center(
                          child: FilledButton(
                            onPressed: () =>
                                setState(() => _revealed.add(_index)),
                            child: const Text('显示图片'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (_error != null)
              TextButton(
                onPressed: () {
                  setState(() => _error = null);
                  _loadImages();
                },
                child: Text('$_error，重试'),
              ),
            if (_images.length > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: _index > 0
                        ? () => _changeImage(_index - 1)
                        : null,
                    child: const Text('上一张'),
                  ),
                  TextButton(
                    onPressed: _index + 1 < _images.length
                        ? () => _changeImage(_index + 1)
                        : null,
                    child: const Text('下一张'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
