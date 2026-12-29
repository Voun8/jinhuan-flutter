import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:xml/xml.dart';

import '../../core/widgets/jinhuan_cached_image.dart';

class ChatSkinArt {
  ChatSkinArt._({this.image, this.svg});

  final ImageProvider? image;
  final String? svg;
  late final ImageProvider? borderImage =
      image ?? (svg == null ? null : _SvgBorderImage(svg!));

  static final _url = RegExp(
    r'''url\(\s*(?:"([^"]+)"|'([^']+)'|([^\s)]+))\s*\)''',
  );
  static final _source = RegExp(
    r'^(?:data:image/(?:svg\+xml|webp|png|gif|jpeg)[;,]|/api/community-skins/image/[a-f0-9]{64}$)',
  );

  factory ChatSkinArt.image(ImageProvider image) => ChatSkinArt._(image: image);

  static Iterable<String> sources(String value) =>
      _url.allMatches(value).map((match) => match[0]!);

  Future<void> precache(BuildContext context, {required bool asBorder}) async {
    final provider = asBorder ? borderImage : image;
    if (provider != null) {
      await precacheImage(provider, context, onError: (_, _) {});
    } else if (svg case final source?) {
      await SvgStringLoader(source).loadBytes(context);
    }
  }

  static ChatSkinArt? fromCss(String css, String origin) {
    final match = _url.firstMatch(css);
    if (match == null) return null;
    final raw = match[1] ?? match[2] ?? match[3]!;
    final url = raw.startsWith('$origin/api/community-skins/image/')
        ? raw.substring(origin.length)
        : raw;
    if (!_source.hasMatch(url)) return null;
    if (url.startsWith('/')) {
      return ChatSkinArt.image(jinhuanCachedProvider('$origin$url'));
    }
    try {
      final data = UriData.parse(url);
      return data.mimeType == 'image/svg+xml'
          ? ChatSkinArt._(
              svg: _normalizeGradients(data.contentAsString(encoding: utf8)),
            )
          : ChatSkinArt.image(MemoryImage(data.contentAsBytes()));
    } on FormatException {
      return null;
    } on XmlException {
      return null;
    }
  }

  static String _normalizeGradients(String source) {
    final document = XmlDocument.parse(source);
    final gradients = document.descendants
        .whereType<XmlElement>()
        .where(
          (e) =>
              e.name.local == 'linearGradient' ||
              e.name.local == 'radialGradient',
        )
        .toList();
    var changed = false;
    for (final gradient in gradients) {
      final stops = gradient.findElements('stop').toList();
      if (stops.length >= 2) continue;

      // Impeller assumes at least two stops. Preserve SVG semantics: no
      // stops paint nothing, and a single stop paints a solid color.
      changed = true;
      if (stops.isEmpty) {
        final inherits = gradient.attributes.any(
          (attr) => attr.name.local == 'href' && attr.value.startsWith('#'),
        );
        gradient.children.clear();
        if (inherits) {
          // The SVG decoder only inherits stops from a self-closing gradient.
          gradient.isSelfClosing = true;
        } else {
          for (final offset in ['0', '1']) {
            gradient.children.add(
              XmlElement.tag(
                'stop',
                attributes: [
                  XmlAttribute(const XmlName.parts('offset'), offset),
                  XmlAttribute(const XmlName.parts('stop-opacity'), '0'),
                ],
              ),
            );
          }
        }
      } else {
        final stop = stops.single;
        stop.setAttribute('offset', '0');
        gradient.children.add(stop.copy()..setAttribute('offset', '1'));
      }
    }
    return changed ? document.toXmlString() : source;
  }

  Widget paint(BoxFit fit, {ImageRepeat repeat = ImageRepeat.noRepeat}) {
    final vector = svg;
    return vector != null
        ? SvgPicture.string(
            vector,
            fit: fit,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          )
        : Image(
            image: image!,
            fit: fit,
            repeat: repeat,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
  }
}

class _SvgBorderImage extends ImageProvider<_SvgBorderImage> {
  const _SvgBorderImage(this.source);

  final String source;

  @override
  Future<_SvgBorderImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _SvgBorderImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(key._rasterize());

  Future<ImageInfo> _rasterize() async {
    final art = await vg.loadPicture(SvgStringLoader(source), null);
    try {
      final image = await art.picture.toImage(
        art.size.width.ceil(),
        art.size.height.ceil(),
      );
      return ImageInfo(image: image);
    } finally {
      art.picture.dispose();
    }
  }
}
