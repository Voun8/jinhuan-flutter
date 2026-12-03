import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/session_repository.dart';

final _communitySkins = Provider(
  (ref) => {
    for (final skin in ref.watch(sessionProvider.select((s) => s.skinsCatalog)))
      skin.id: skin,
  },
);

final _personalNames = FutureProvider.autoDispose(
  (ref) => ref.watch(jinhuanApiClientProvider).getPersonalSkinNames(),
);

typedef _CssKey = ({String id, String kind, String hash});

final _skinCss = FutureProvider.autoDispose.family<_SkinCss, _CssKey>((
  ref,
  key,
) async {
  final api = ref.watch(jinhuanApiClientProvider);
  final css = await api.getCommunitySkinCss(key.id, key.kind, key.hash);
  return _SkinCss.parse(css, api.serverOrigin);
});

final _hash = RegExp(r'^[a-f0-9]{64}$');
final _skinId = RegExp(r'^[a-z0-9][a-z0-9-]{2,47}$');
final _personalV2 = RegExp(r'^pv2-p\d{3}-(?:doodle|ssr)$');
final _cssImage = RegExp(
  r'''url\(\s*["']?(data:image/(?:webp|png|gif|jpeg);base64,[A-Za-z0-9+/=]+|/api/community-skins/image/[a-f0-9]{64})["']?\s*\)''',
);
final _hex = RegExp(r'#[a-f0-9]{6}(?![a-f0-9])', caseSensitive: false);

class _SkinCss {
  const _SkinCss({this.image, this.ink, this.paper, this.edge});

  final ImageProvider? image;
  final Color? ink;
  final Color? paper;
  final Color? edge;

  factory _SkinCss.parse(String css, String origin) {
    final source = _cssImage.firstMatch(css)?[1];
    ImageProvider? image;
    if (source != null) {
      if (source.startsWith('/')) {
        image = NetworkImage('$origin$source');
      } else {
        final bytes = UriData.parse(source).contentAsBytes();
        image = MemoryImage(bytes);
      }
    }

    Color? color(String names, String property) {
      final variable = RegExp('(?:--[\\w-]+-)(?:$names)\\s*:\\s*([^;{}]+)')
          .firstMatch(css)?[1];
      final literal = RegExp('(?:^|[;{\\s])$property\\s*:\\s*([^;{}]+)')
          .firstMatch(css)?[1];
      final value =
          _hex.firstMatch(variable ?? '')?[0] ??
          _hex.firstMatch(literal ?? '')?[0];
      return value == null
          ? null
          : Color(0xff000000 | int.parse(value.substring(1), radix: 16));
    }

    return _SkinCss(
      image: image,
      ink: color('ink|text|fg', 'color'),
      paper: color('paper|surface|bg', 'background(?:-color)?'),
      edge: color('edge|border|line', 'border(?:-color)?'),
    );
  }
}

class _SkinPart {
  const _SkinPart({this.art, this.css, this.sideArt, this.centerSlice});

  final ImageProvider? art;
  final _SkinCss? css;
  final ImageProvider? sideArt;
  final Rect? centerSlice;

  ImageProvider? get picture => art ?? css?.image;
}

class ChatMessageSkin {
  const ChatMessageSkin._(
    this._bubble,
    this._title, {
    required this.deco,
    this.titleText,
    this.badge,
    this.frame,
  });

  final UserDeco deco;
  final _SkinPart? _bubble;
  final _SkinPart? _title;
  final String? titleText;
  final ImageProvider? badge;
  final ImageProvider? frame;

  factory ChatMessageSkin.resolve(WidgetRef ref, JinhuanUser user) {
    final raw = user.deco;
    final deco = raw.appliesInChat ? raw : const UserDeco();
    final skins = ref.watch(_communitySkins);
    final origin = ref.watch(jinhuanApiClientProvider).serverOrigin;

    _SkinPart? part(String? id, String kind) {
      final component = skins[id]?.components[kind];
      if (id == null || component == null || !_skinId.hasMatch(id)) return null;
      final hash = component.sha256;
      final cssHash = component.mimeType == 'text/css'
          ? hash
          : component.styleSha256;
      final css = cssHash != null && _hash.hasMatch(cssHash)
          ? ref.watch(_skinCss((id: id, kind: kind, hash: cssHash))).value
          : null;
      if (component.imageUrl == null || hash == null || !_hash.hasMatch(hash)) {
        return css == null ? null : _SkinPart(css: css);
      }
      final width = component.width ?? 0;
      final height = component.height ?? 0;
      final slice = component.slice;
      final fallback = math.max(
        0,
        math.min(6, (math.min(width, height) - 1) ~/ 2),
      );
      final [top, right, bottom, left] =
          slice != null &&
              slice.length == 4 &&
              slice.every((value) => value >= 0 && value <= 64)
          ? slice
          : List.filled(4, fallback);
      final sliced =
          (kind == 'bubble' || kind == 'title') &&
          width > left + right &&
          height > top + bottom;
      final scale = sliced
          ? math.max(1.0, math.max(top + bottom, left + right) / 6)
          : 1.0;
      return _SkinPart(
        art: NetworkImage(
          '$origin/api/community-skins/image/$hash',
          scale: scale,
        ),
        css: css,
        centerSlice: sliced
            ? Rect.fromLTRB(
                left / scale,
                top / scale,
                (width - right) / scale,
                (height - bottom) / scale,
              )
            : null,
      );
    }

    final personal = deco.personalTitle;
    final isV2 = personal != null && _personalV2.hasMatch(personal);
    final personalName = personal == null
        ? null
        : ref.watch(_personalNames).value?[personal];
    ImageProvider personalArt(String type) =>
        NetworkImage('$origin/assets/personal-v2/$personal-$type.webp');
    const personalCss = _SkinCss(
      ink: Color(0xff304052),
      paper: Color(0xfff8f5ef),
    );
    const gentleman = _SkinPart(
      css: _SkinCss(
        ink: Color(0xffac315b),
        paper: Color(0xfffff0f4),
        edge: Color(0xffec9aad),
      ),
    );
    final official = deco.officialTitle == 'gentleman' ? gentleman : null;
    final titleSkin = skins[deco.communityTitle];
    final equippedTitle = part(deco.communityTitle, 'title');
    final personalTitle = isV2
        ? _SkinPart(art: personalArt('title'), css: personalCss)
        : null;
    final showsBadge = deco.badgeMode != 'none' && deco.badgeMode != 'custom';

    return ChatMessageSkin._(
      part(deco.communityBubble, 'bubble') ??
          (isV2
              ? _SkinPart(
                  art: personalArt('frame'),
                  css: personalCss,
                  sideArt: personalArt('character'),
                )
              : official),
      equippedTitle ?? personalTitle ?? official,
      deco: deco,
      titleText: titleSkin?.components.containsKey('title') == true
          ? titleSkin!.name
          : personalName ?? (official != null ? '正人君子' : null),
      badge: showsBadge
          ? part(deco.communityBadge, 'badge')?.picture ??
                (isV2 ? personalArt('badge') : null)
          : null,
      frame: part(raw.communityFrame, 'frame')?.picture,
    );
  }

  Widget avatar(JinhuanUser user, {required bool showBotBadge}) {
    final face = JinhuanAvatar(
      name: user.displayName,
      imageUrl: user.avatar,
      size: 36,
      isOnline: showBotBadge,
      badgeEmoji: showBotBadge ? '🤖' : null,
    );
    final overlay = frame;
    if (overlay == null) return face;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        face,
        Positioned(
          top: -6,
          bottom: -6,
          left: -6,
          right: -6,
          child: _image(overlay, BoxFit.contain),
        ),
      ],
    );
  }

  Widget identity(BuildContext context, JinhuanUser user) {
    final label = titleText;
    final title = _title;
    final p = context.jinhuan;
    return Wrap(
      spacing: 5,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FancyNameText(
          name: user.displayName,
          deco: deco.toJson()..remove('t'),
          fancyName: user.isAdmin || deco.fancyName,
          title: label == null ? deco.title : null,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
        if (label != null)
          _SkinSurface(
            part: title,
            padding: EdgeInsets.fromLTRB(
              title?.css?.image != null
                  ? 26
                  : title?.art != null
                  ? 13
                  : 7,
              3,
              title?.art != null ? 13 : 7,
              3,
            ),
            radius: 6,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: title?.css?.ink ?? p.text,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (badge case final ImageProvider image)
          SizedBox.square(dimension: 22, child: _image(image, BoxFit.contain)),
      ],
    );
  }

  Widget messageBubble({
    required bool mine,
    required double width,
    required Widget child,
  }) {
    final skin = _bubble;
    if (skin == null) {
      return BubbleSkinBox(
        skinId: deco.bubbleSkin,
        isMe: mine,
        constraints: BoxConstraints(maxWidth: width),
        child: child,
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: _SkinSurface(
        part: skin,
        padding: EdgeInsets.fromLTRB(
          skin.art != null
              ? 16
              : skin.css?.image != null
              ? 46
              : 12,
          9,
          12,
          9,
        ),
        child: child,
      ),
    );
  }
}

Widget _image(ImageProvider image, BoxFit fit, {Rect? centerSlice}) => Image(
  image: image,
  fit: fit,
  centerSlice: centerSlice,
  excludeFromSemantics: true,
  errorBuilder: (_, _, _) => const SizedBox.shrink(),
);

class _SkinSurface extends StatelessWidget {
  const _SkinSurface({
    required this.part,
    required this.padding,
    required this.child,
    this.radius = 12,
  });

  final _SkinPart? part;
  final EdgeInsets padding;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final css = part?.css;
    final art = part?.art;
    final portrait = css?.image;
    final sideArt = part?.sideArt;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: css?.paper ?? p.surface,
        borderRadius: BorderRadius.circular(radius),
        border: art == null ? Border.all(color: css?.edge ?? p.line) : null,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (art != null)
            Positioned.fill(
              child: _image(art, BoxFit.fill, centerSlice: part?.centerSlice),
            ),
          if (portrait != null)
            Positioned(
              top: 1,
              bottom: 1,
              left: 3,
              width: padding.left - 4,
              child: _image(portrait, BoxFit.contain),
            ),
          if (sideArt != null)
            Positioned(
              top: 2,
              bottom: 2,
              right: -30,
              width: 28,
              child: _image(sideArt, BoxFit.contain),
            ),
          Padding(
            padding: padding,
            child: DefaultTextStyle.merge(
              style: TextStyle(color: css?.ink ?? p.text),
              child: child,
            ),
          ),
        ],
      ),
    );
    return sideArt == null
        ? surface
        : Padding(padding: const EdgeInsets.only(right: 30), child: surface);
  }
}
