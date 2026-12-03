import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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

  static ChatSkinArt? fromCss(String css, String origin) {
    final match = _url.firstMatch(css);
    if (match == null) return null;
    final url = match[1] ?? match[2] ?? match[3]!;
    if (!_source.hasMatch(url)) return null;
    if (url.startsWith('/')) {
      return ChatSkinArt.image(NetworkImage('$origin$url'));
    }
    try {
      final data = UriData.parse(url);
      return data.mimeType == 'image/svg+xml'
          ? ChatSkinArt._(svg: data.contentAsString(encoding: utf8))
          : ChatSkinArt.image(MemoryImage(data.contentAsBytes()));
    } on FormatException {
      return null;
    }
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
