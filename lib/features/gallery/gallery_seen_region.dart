import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/gallery_repository.dart';

class GallerySeenRegion extends ConsumerStatefulWidget {
  const GallerySeenRegion({
    super.key,
    required this.postId,
    required this.unseen,
    required this.waitForImage,
    required this.builder,
  });

  final int postId;
  final bool unseen;
  final bool waitForImage;
  final Widget Function(Key? imageKey, VoidCallback? onImageLoaded) builder;

  @override
  ConsumerState<GallerySeenRegion> createState() => _GallerySeenRegionState();
}

class _GallerySeenRegionState extends ConsumerState<GallerySeenRegion>
    with WidgetsBindingObserver {
  ScrollPosition? _position;
  final _imageKey = GlobalKey();
  Timer? _timer;
  bool _framePending = false;
  bool _imageReady = false;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final position = Scrollable.maybeOf(context)?.position;
    if (_position != position) {
      _position?.removeListener(_checkAfterLayout);
      _position = position?..addListener(_checkAfterLayout);
    }
    _checkAfterLayout();
  }

  @override
  void didUpdateWidget(GallerySeenRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.postId != widget.postId ||
        oldWidget.unseen != widget.unseen ||
        oldWidget.waitForImage != widget.waitForImage) {
      _timer?.cancel();
      _timer = null;
    }
    if (oldWidget.postId != widget.postId ||
        oldWidget.waitForImage != widget.waitForImage) {
      _imageReady = false;
    }
    _checkAfterLayout();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    _timer = null;
    if (state == AppLifecycleState.resumed) _checkAfterLayout();
  }

  @override
  void didChangeMetrics() => _checkAfterLayout();

  void _checkAfterLayout() {
    if (!_canMark) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_framePending) return;
    _framePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _framePending = false;
      if (!mounted) return;
      if (!_visible()) {
        _timer?.cancel();
        _timer = null;
      } else {
        _timer ??= Timer(const Duration(milliseconds: 800), () {
          _timer = null;
          if (_visible()) {
            ref.read(galleryProvider.notifier).markSeen(widget.postId);
          }
        });
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool get _canMark =>
      _active && widget.unseen && (!widget.waitForImage || _imageReady);

  bool _visible() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!_canMark ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return false;
    }
    final card = context.findRenderObject();
    if (card is! RenderBox || !card.hasSize) return false;
    final viewport = RenderAbstractViewport.maybeOf(card) as RenderBox?;
    if (viewport == null || !viewport.hasSize) return false;
    final target = widget.waitForImage
        ? _imageKey.currentContext?.findRenderObject()
        : card;
    if (target is! RenderBox || !target.hasSize) return false;
    final bounds =
        target.localToGlobal(Offset.zero, ancestor: viewport) & target.size;
    final padding = MediaQuery.paddingOf(context);
    final visible = Rect.fromLTRB(
      padding.left,
      padding.top + kToolbarHeight,
      viewport.size.width - padding.right,
      viewport.size.height - padding.bottom,
    );
    final intersection = bounds.intersect(visible);
    final width = math.min(visible.width, bounds.width);
    final height = math.min(visible.height, bounds.height);
    final heightRatio = bounds.height > visible.height ? 0.85 : 0.97;
    return !intersection.isEmpty &&
        intersection.width >= width * 0.97 &&
        intersection.height >= height * heightRatio;
  }

  void _imageLoaded() {
    if (!mounted || _imageReady) return;
    setState(() => _imageReady = true);
    _checkAfterLayout();
  }

  @override
  void dispose() {
    _position?.removeListener(_checkAfterLayout);
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    widget.waitForImage ? _imageKey : null,
    widget.waitForImage && !_imageReady ? _imageLoaded : null,
  );
}

class GalleryUnseenDot extends StatelessWidget {
  const GalleryUnseenDot({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: '未看',
    child: Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary,
        shape: BoxShape.circle,
      ),
    ),
  );
}
