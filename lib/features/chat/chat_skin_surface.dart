import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../../core/theme/jinhuan_theme.dart';
import 'chat_skin_art.dart';
import 'chat_skin_css.dart';
import 'chat_skin_paint.dart';
import 'chat_skin_values.dart';

class ChatSkinStyle {
  ChatSkinStyle(this.sheet, this.origin, {this.sessionCookie});

  final ChatSkinSheet sheet;
  final String origin;
  final String? sessionCookie;
  final _art = <String, ChatSkinArt?>{};

  ChatSkinArt? art(String source) => source.startsWith('url(')
      ? _art.putIfAbsent(
          source,
          () =>
              ChatSkinArt.fromCss(source, origin, sessionCookie: sessionCookie),
        )
      : null;

  Future<void> precache(BuildContext context, {required bool mine}) async {
    final cascade = sheet.cascade((
      dark: context.jinhuan.isDark,
      mine: mine,
      reduced: MediaQuery.disableAnimationsOf(context),
      width: MediaQuery.sizeOf(context).width,
    ));
    final urls = <(String, bool)>{
      for (var variant = 0; variant < cascade.viewportVariants; variant++)
        for (final layer in cascade.sample(0, variant: variant).values)
          for (final declaration in layer.entries)
            for (final source in ChatSkinArt.sources(declaration.value))
              (source, declaration.key.startsWith('border-image')),
    };
    await Future.wait([
      for (final (source, asBorder) in urls)
        if (art(source) case final asset?)
          asset.precache(context, asBorder: asBorder),
    ]);
  }
}

class ChatSkinSurface extends StatelessWidget {
  const ChatSkinSurface({
    super.key,
    required this.part,
    required this.child,
    this.style,
    this.image,
    this.slice,
    this.mine = false,
    this.compactReply = false,
  });

  final ChatSkinPart part;
  final Widget child;
  final ChatSkinStyle? style;
  final ImageProvider? image;
  final List<int>? slice;
  final bool mine;
  final bool compactReply;
  static const _imageSource = 'url(component-image)';

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final viewportSize = MediaQuery.sizeOf(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final imageBorder = <String, String>{
      if (image != null &&
          part != ChatSkinPart.badge &&
          part != ChatSkinPart.frame) ...{
        'border': '6px solid transparent',
        'border-image-source': _imageSource,
        'border-image-slice': slice?.join(' ') ?? '6',
        'border-image-width': '6px',
      },
    };
    final cascade = style?.sheet.cascade((
      dark: p.isDark,
      mine: mine,
      reduced: disableAnimations,
      width: viewportSize.width,
    ));
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : viewportSize.width;
        Widget buildFrame(double seconds, Widget child, {int variant = 0}) =>
            _frame(
              p.text,
              p.surface,
              viewportSize,
              width,
              cascade?.sample(
                seconds,
                boxImportant: imageBorder,
                variant: variant,
              ),
              imageBorder,
              child,
            );

        Widget render(int variant, Widget child) =>
            cascade?.animated == true && !disableAnimations
            ? _SkinTicker(
                builder: (seconds, child) =>
                    buildFrame(seconds, child, variant: variant),
                child: child,
              )
            : buildFrame(0, child, variant: variant);

        return (cascade?.viewportVariants ?? 1) > 1
            ? _ViewportSkinVariant(builder: render, child: child)
            : render(0, child);
      },
    );
  }

  Widget _frame(
    Color text,
    Color surface,
    Size viewport,
    double width,
    Map<ChatSkinLayer, Map<String, String>>? sampled,
    Map<String, String> imageBorder,
    Widget child,
  ) {
    final hasImage = image != null;
    final isFrame = part == ChatSkinPart.frame;
    final isBadge = part == ChatSkinPart.badge;
    final isTitle = part == ChatSkinPart.title;
    final isBubble = part == ChatSkinPart.bubble;
    final source = image;
    ChatSkinArt? art(String url) => url == _imageSource && source != null
        ? ChatSkinArt.image(source)
        : style?.art(url);

    final box = <String, String>{
      if (isBadge) ...{
        'width': '24px',
        'height': '24px',
        if (hasImage) 'background': '$_imageSource center / contain no-repeat',
      },
      if (isBubble) ...{'padding': '9px 12px', 'border-radius': '12px'},
      if (isTitle) ...{'padding': '3px 7px', 'border-radius': '6px'},
      if (part == ChatSkinPart.reply) 'border-radius': '11px',
      ...sampled?[ChatSkinLayer.box] ?? imageBorder,
    };
    final before = sampled?[ChatSkinLayer.before] ?? const <String, String>{};
    final after = <String, String>{
      if (isFrame && hasImage) ...{
        'content': '""',
        'position': 'absolute',
        'inset': '-18%',
        'background': '$_imageSource center / contain no-repeat',
        'z-index': '1',
      },
      ...?sampled?[ChatSkinLayer.after],
    };
    if (box['display'] == 'none') return const SizedBox.shrink();
    final defaults = TextStyle(
      color: text,
      fontSize: isTitle
          ? 10.5
          : isBubble
          ? 14.5
          : 12.5,
      fontWeight: isTitle ? FontWeight.w700 : FontWeight.w400,
      height: isBubble ? 1.48 : null,
    );
    final baseUnits = SkinUnits(viewport, defaults.fontSize!);
    final type = _textStyle(box, baseUnits, defaults);
    final units = SkinUnits(viewport, type.fontSize!);
    final ink = type.color ?? text;
    final paint = SkinPaint(box, units, ink, art);
    final rawPadding = _padding(box, units, width);
    final isCompactReply = part == ChatSkinPart.reply && compactReply;
    final effectivePadding = isCompactReply
        ? EdgeInsets.fromLTRB(
            rawPadding.left > 36 ? rawPadding.left * 0.74 : rawPadding.left,
            math.min(rawPadding.top, 4.0),
            rawPadding.right > 36 ? rawPadding.right * 0.74 : rawPadding.right,
            math.min(rawPadding.bottom, 4.0),
          )
        : rawPadding;
    final padding = effectivePadding + paint.border;
    final fallback = sampled == null && !isFrame && !isBadge
        ? surface
        : Colors.transparent;

    if (isTitle) {
      final label = sampled?[ChatSkinLayer.label] ?? const <String, String>{};
      final labelStyle = _textStyle(label, units, type);
      child = label['display'] == 'none' || labelStyle.fontSize == 0
          ? const SizedBox.shrink()
          : DefaultTextStyle.merge(style: labelStyle, child: child);
    } else if (!isFrame && !isBadge) {
      child = DefaultTextStyle.merge(style: type, child: child);
    }

    final perspective = units.read(box['perspective']);
    final layers = [
      for (final css in [before, after])
        if ((skinContent(css['content']) != null ||
                (css['content']?.startsWith('url(') ?? false)) &&
            css['display'] != 'none')
          _SkinPseudo(css, units, type, art, perspective, box['border-radius']),
    ];
    final flow = [
      for (final layer in layers)
        if (!layer.absolute) layer,
    ];
    if (flow.isNotEmpty) {
      final widgets = [
        if (flow.contains(layers.first) && identical(layers.first.css, before))
          layers.first.inline(basisWidth: width),
        isTitle ? Flexible(child: child) : child,
        for (final layer in flow)
          if (!identical(layer.css, before)) layer.inline(basisWidth: width),
      ];
      child = isTitle
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: units.read(box['gap'], basis: width) ?? 0,
              children: widgets,
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: widgets,
            );
    }

    final fixedWidth = isFrame
        ? null
        : _length(box, units, 'width', 'inline-size', width);
    var fixedHeight = isFrame
        ? null
        : _length(box, units, 'height', 'block-size', viewport.height);
    final minWidth =
        _length(box, units, 'min-width', 'min-inline-size', width) ?? 0;
    var minHeight =
        _length(box, units, 'min-height', 'min-block-size', viewport.height) ??
        0;
    if (part == ChatSkinPart.reply && compactReply) {
      minHeight = math.min(minHeight, 30.0);
      if (fixedHeight != null) fixedHeight = math.min(fixedHeight, 32.0);
    }
    final margin = units.edges(box['margin'], basis: width);
    double marginSide(String logical, String physical, double fallback) =>
        math.max(
          0,
          units.read(box[logical] ?? box[physical], basis: width) ?? fallback,
        );
    final outside = EdgeInsets.only(
      left: marginSide('margin-inline-start', 'margin-left', margin.left),
      right: marginSide('margin-inline-end', 'margin-right', margin.right),
      // In the web message's column these are outside the box. They reserve
      // room for art that extends above the bubble into the reply preview.
      top: isBubble
          ? marginSide('margin-block-start', 'margin-top', margin.top)
          : 0,
      bottom: isBubble
          ? marginSide('margin-block-end', 'margin-bottom', margin.bottom)
          : 0,
    );
    final maxWidth = math.min(
      _length(box, units, 'max-width', 'max-inline-size', width) ?? width,
      math.max(0.0, width - outside.horizontal),
    );
    child = Padding(padding: padding, child: child);
    if (fixedHeight != null || fixedWidth != null || minHeight > 0) {
      child = Align(
        alignment: isBadge || isTitle ? Alignment.center : Alignment.centerLeft,
        widthFactor: fixedWidth == null ? 1 : null,
        heightFactor: fixedHeight == null ? 1 : null,
        child: child,
      );
    }
    final content = Stack(
      clipBehavior: Clip.none,
      children: [
        if (layers.any((layer) => layer.absolute && layer.z <= 0))
          _positionedLayers(
            layers.where((layer) => layer.absolute && layer.z <= 0),
            paint.border,
          ),
        child,
        if (layers.any((layer) => layer.absolute && layer.z > 0))
          _positionedLayers(
            layers.where((layer) => layer.absolute && layer.z > 0),
            paint.border,
          ),
      ],
    );
    Widget result = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: math.min(minWidth, maxWidth),
        maxWidth: maxWidth,
        minHeight: minHeight,
      ),
      child: SizedBox(width: fixedWidth, height: fixedHeight, child: content),
    );
    result = paint.draw(result, color: fallback, decorate: !isFrame);
    if (box['overflow'] == 'hidden') result = ClipRect(child: result);
    result = paint.effects(
      result,
      Size(fixedWidth ?? maxWidth, fixedHeight ?? minHeight),
    );
    return outside == EdgeInsets.zero
        ? result
        : Padding(padding: outside, child: result);
  }

  Widget _positionedLayers(Iterable<_SkinPseudo> layers, EdgeInsets border) =>
      Positioned.fill(
        left: border.left,
        top: border.top,
        right: border.right,
        bottom: border.bottom,
        child: IgnorePointer(
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              clipBehavior: Clip.none,
              children: [
                for (final layer in layers)
                  layer.positioned(constraints.biggest),
              ],
            ),
          ),
        ),
      );
}

class _ViewportSkinVariant extends StatefulWidget {
  const _ViewportSkinVariant({required this.builder, required this.child});

  final Widget Function(int variant, Widget child) builder;
  final Widget child;

  @override
  State<_ViewportSkinVariant> createState() => _ViewportSkinVariantState();
}

class _ViewportSkinVariantState extends State<_ViewportSkinVariant> {
  static final _random = math.Random();
  int _variant = _random.nextInt(1 << 30);
  ScrollPosition? _position;
  bool _checkPending = false;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkVisibility();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (_position != next) {
      _position?.removeListener(_onScrollPosition);
      _position?.isScrollingNotifier.removeListener(_onScrollStateChanged);
      _position = next;
      _position?.addListener(_onScrollPosition);
      _position?.isScrollingNotifier.addListener(_onScrollStateChanged);
    }
  }

  void _onScrollPosition() {
    // Handle programmatic jumpTo when isScrollingNotifier stays false, while
    // skipping per-frame layout checks during active touch/momentum scrolls.
    if (_position?.isScrollingNotifier.value == false) {
      _checkVisibility();
    }
  }

  void _onScrollStateChanged() {
    if (_position?.isScrollingNotifier.value == false) {
      _checkVisibility();
    }
  }

  void _checkVisibility() {
    if (_position == null || _checkPending) return;
    _checkPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPending = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final RenderObject? viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport is! RenderBox || !viewport.hasSize) return;
      final bounds = MatrixUtils.transformRect(
        box.getTransformTo(viewport),
        Offset.zero & box.size,
      );
      final visible = bounds.overlaps(viewport.paintBounds);
      if (_visible && !visible) setState(() => _variant++);
      _visible = visible;
    });
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(_variant, widget.child);
  }

  @override
  void dispose() {
    _position?.removeListener(_onScrollPosition);
    _position?.isScrollingNotifier.removeListener(_onScrollStateChanged);
    super.dispose();
  }
}

class _SkinTicker extends StatefulWidget {
  const _SkinTicker({required this.builder, required this.child});
  final Widget Function(double seconds, Widget child) builder;
  final Widget child;

  @override
  State<_SkinTicker> createState() => _SkinTickerState();
}

class _SkinTickerState extends State<_SkinTicker>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  ScrollPosition? _scrollPosition;
  var _seconds = 0.0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final seconds = elapsed.inMilliseconds / 1000;
      if (seconds - _seconds >= 1 / 30) setState(() => _seconds = seconds);
    })..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (_scrollPosition != next) {
      _scrollPosition?.isScrollingNotifier.removeListener(_onScrollState);
      _scrollPosition = next;
      _scrollPosition?.isScrollingNotifier.addListener(_onScrollState);
      _onScrollState();
    }
  }

  void _onScrollState() {
    final scrolling = _scrollPosition?.isScrollingNotifier.value ?? false;
    // Pause animated CSS skin resampling while scrolling to keep 120fps fluid.
    _ticker.muted = scrolling;
  }

  @override
  void dispose() {
    _scrollPosition?.isScrollingNotifier.removeListener(_onScrollState);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: widget.builder(_seconds, widget.child));
}

double? _length(
  Map<String, String> css,
  SkinUnits units,
  String key,
  String alias,
  double span,
) {
  final value = units.read(css[alias] ?? css[key], basis: span);
  return value == null ? null : math.max(0, value);
}

EdgeInsets _padding(Map<String, String> css, SkinUnits units, double basis) {
  final base = units.edges(css['padding'], basis: basis);
  final horizontal = skinCssWords(css['padding-inline'] ?? '');
  final vertical = skinCssWords(css['padding-block'] ?? '');
  double? read(String? raw) => units.read(raw, basis: basis);
  return EdgeInsets.fromLTRB(
    math.max(
      0,
      read(
            css['padding-inline-start'] ??
                css['padding-left'] ??
                horizontal.firstOrNull,
          ) ??
          base.left,
    ),
    math.max(
      0,
      read(
            css['padding-block-start'] ??
                css['padding-top'] ??
                vertical.firstOrNull,
          ) ??
          base.top,
    ),
    math.max(
      0,
      read(
            css['padding-inline-end'] ??
                css['padding-right'] ??
                horizontal.lastOrNull,
          ) ??
          base.right,
    ),
    math.max(
      0,
      read(
            css['padding-block-end'] ??
                css['padding-bottom'] ??
                vertical.lastOrNull,
          ) ??
          base.bottom,
    ),
  );
}

TextStyle _textStyle(
  Map<String, String> css,
  SkinUnits units,
  TextStyle initial,
) {
  final font = skinCssWords(css['font'] ?? '');
  final weight =
      css['font-weight'] ??
      font.where((word) => int.tryParse(word) != null).firstOrNull;
  final sizeAndHeight = font
      .where(
        (word) =>
            word == '0' ||
            word.startsWith('0/') ||
            word.contains('px') ||
            word.contains('rem'),
      )
      .firstOrNull
      ?.split('/');
  final size = math.max(
    0.0,
    units.read(
          css['font-size'] ?? sizeAndHeight?.firstOrNull,
          basis: units.fontSize,
        ) ??
        initial.fontSize!,
  );
  final computed = SkinUnits(units.viewport, size);
  final height = css['line-height'] ?? sizeAndHeight?.elementAtOrNull(1);
  final line = height == null || size == 0
      ? null
      : double.tryParse(height) ??
            (computed.read(height, basis: size) ?? size) / size;
  final roundedWeight = (int.tryParse(weight ?? '') ?? 0) / 100;
  final ink = skinColor(css['color'], units, initial.color) ?? initial.color!;
  final shadows = [
    for (final shadow in splitSkinCss(css['text-shadow'] ?? '', ','))
      if (_textShadow(shadow, units, ink) case final Shadow value) value,
  ];
  return initial.copyWith(
    color: ink,
    fontSize: size,
    height: line != null && line > 0 ? line : null,
    fontWeight: weight == 'bold'
        ? FontWeight.w700
        : weight == 'normal'
        ? FontWeight.w400
        : roundedWeight > 0
        ? FontWeight.values[roundedWeight.round().clamp(1, 9) - 1]
        : null,
    fontStyle: css['font-style'] == 'italic' ? FontStyle.italic : null,
    letterSpacing: computed.read(css['letter-spacing'], basis: size),
    shadows: shadows.isNotEmpty ? shadows : null,
  );
}

Shadow? _textShadow(String expression, SkinUnits units, Color ink) {
  final terms = skinCssWords(expression);
  final values = terms.map(units.read).whereType<double>().toList();
  if (values.length < 2) return null;
  return Shadow(
    color:
        terms
            .map((word) => skinColor(word, units, ink))
            .whereType<Color>()
            .firstOrNull ??
        ink,
    offset: Offset(values[0], values[1]),
    blurRadius: math.max(0, values.elementAtOrNull(2) ?? 0),
  );
}

class _SkinPseudo {
  const _SkinPseudo(
    this.css,
    this.parentUnits,
    this.parentText,
    this.art,
    this.perspective,
    this.parentRadius,
  );
  final Map<String, String> css;
  final SkinUnits parentUnits;
  final TextStyle parentText;
  final SkinArtLookup art;
  final double? perspective;
  final String? parentRadius;

  bool get absolute => css['position'] == 'absolute';
  int get z => int.tryParse(css['z-index'] ?? '') ?? 0;

  Widget positioned(Size bounds) {
    final units = SkinUnits(parentUnits.viewport, parentText.fontSize!);
    final horizontal = units.edges(css['inset'], basis: bounds.width);
    final vertical = units.edges(css['inset'], basis: bounds.height);
    double? edge(String key, String logical, double basis, double inset) =>
        units.read(css[logical] ?? css[key], basis: basis) ??
        (css.containsKey('inset') ? inset : null);
    final left = edge(
      'left',
      'inset-inline-start',
      bounds.width,
      horizontal.left,
    );
    final right = edge(
      'right',
      'inset-inline-end',
      bounds.width,
      horizontal.right,
    );
    final top = edge('top', 'inset-block-start', bounds.height, vertical.top);
    final bottom = edge(
      'bottom',
      'inset-block-end',
      bounds.height,
      vertical.bottom,
    );
    final ratio = units.read(css['aspect-ratio']);
    var width = _length(css, units, 'width', 'inline-size', bounds.width);
    var height = _length(css, units, 'height', 'block-size', bounds.height);
    if (width == null && left != null && right != null) {
      width = math.max(0, bounds.width - left - right);
    }
    if (height == null && top != null && bottom != null) {
      height = math.max(0, bounds.height - top - bottom);
    }
    if (ratio != null && ratio > 0) {
      width ??= height == null ? null : height * ratio;
      height ??= width == null ? null : width / ratio;
    }

    final margin = units.edges(css['margin'], basis: bounds.width);
    final dx =
        (units.read(css['margin-left'], basis: bounds.width) ?? margin.left) -
        (units.read(css['margin-right'], basis: bounds.width) ?? margin.right);
    final dy =
        (units.read(css['margin-top'], basis: bounds.width) ?? margin.top) -
        (units.read(css['margin-bottom'], basis: bounds.width) ??
            margin.bottom);
    return Positioned(
      left: left == null ? (right == null ? 0 : null) : left + dx,
      top: top == null ? (bottom == null ? 0 : null) : top + dy,
      right: left == null && right != null ? right - dx : null,
      bottom: top == null && bottom != null ? bottom - dy : null,
      width: width,
      height: height,
      child: _widget(Size(width ?? bounds.width, height ?? bounds.height)),
    );
  }

  Widget inline({double? basisWidth}) {
    final basis = basisWidth ?? parentUnits.viewport.width;
    final width = _length(css, parentUnits, 'width', 'inline-size', basis);
    final height = _length(
      css,
      parentUnits,
      'height',
      'block-size',
      parentUnits.viewport.height,
    );
    final margin = parentUnits.edges(css['margin'], basis: basis);
    final logicalStart = parentUnits.read(
      css['margin-inline-start'],
      basis: basis,
    );
    final logicalEnd = parentUnits.read(css['margin-inline-end'], basis: basis);
    final blockStart = parentUnits.read(
      css['margin-block-start'],
      basis: basis,
    );
    final blockEnd = parentUnits.read(css['margin-block-end'], basis: basis);
    final outer = EdgeInsets.fromLTRB(
      logicalStart ?? margin.left,
      blockStart ?? margin.top,
      logicalEnd ?? margin.right,
      blockEnd ?? margin.bottom,
    );
    final result = SizedBox(
      width: width,
      height: height,
      child: _widget(Size(width ?? 0, height ?? 0)),
    );
    return outer == EdgeInsets.zero
        ? result
        : Padding(padding: outer, child: result);
  }

  Widget _widget(Size size) {
    final type = _textStyle(css, parentUnits, parentText);
    final units = SkinUnits(parentUnits.viewport, type.fontSize!);
    final paint = SkinPaint(
      css['border-radius'] == 'inherit'
          ? {...css, 'border-radius': parentRadius ?? '0'}
          : css,
      units,
      type.color!,
      art,
    );
    final contentSource = css['content'];
    final artwork = contentSource != null && contentSource.startsWith('url(')
        ? art(contentSource)
        : null;
    final content = skinContent(contentSource) ?? '';
    final padding = _padding(css, units, size.width) + paint.border;
    final multiline =
        css['white-space'] != 'nowrap' &&
        (content.contains('\n') ||
            (css['display'] == 'block' && content.trim().isNotEmpty));
    final label = artwork != null
        ? artwork.paint(BoxFit.contain)
        : content.isEmpty || type.fontSize == 0
        ? const SizedBox.shrink()
        : Align(
            alignment: css['text-align'] == 'center'
                ? Alignment.topCenter
                : Alignment.topLeft,
            widthFactor: css['text-align'] == 'center' && size.width > 0
                ? null
                : 1,
            heightFactor: 1,
            child: Text(
              content,
              maxLines: multiline ? null : 1,
              overflow: TextOverflow.clip,
              style: type,
            ),
          );
    Widget result = paint.draw(
      Padding(padding: padding, child: label),
      color: Colors.transparent,
    );
    if (css['overflow'] == 'hidden') result = ClipRect(child: result);
    return paint.effects(result, size, perspective: perspective);
  }
}
