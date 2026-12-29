import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../../data/models/chat_model.dart';
import '../../data/models/skin_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/session_repository.dart';
import 'abyss_badge.dart';
import 'chat_outfit.dart';
import 'chat_skin_css.dart';
import 'chat_skin_surface.dart';
import 'personal_chat_skin.dart';

/// 社区装扮目录单一事实来源查表（O(1)）：直接消费 `sessionProvider.skinsCatalog`。
final communitySkinsByIdProvider = Provider<Map<String, CommunitySkinItem>>(
  (ref) => {
    for (final skin in ref.watch(sessionProvider.select((s) => s.skinsCatalog)))
      skin.id: skin,
  },
);

final communityCatalogProvider = FutureProvider.autoDispose(
  retry: (_, _) => null,
  (ref) async {
    final timer = Timer(const Duration(minutes: 1), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
    final api = ref.watch(jinhuanApiClientProvider);
    final source = ref.watch(sessionProvider.select((s) => s.skinsSourceHash));
    if (source.isNotEmpty) {
      await ref.read(sessionProvider.notifier).syncCommunitySkins();
      if (!ref.mounted) return <String, CommunitySkinItem>{};
      return ref.read(communitySkinsByIdProvider);
    }
    final skins = await api.getCommunitySkins();
    return {for (final skin in skins) skin.id: skin};
  },
);

final _personalNames = FutureProvider(
  (ref) => ref.watch(jinhuanApiClientProvider).getPersonalSkinNames(),
);

const _auroraPreset = 'aurora-preset';
final _chatPresets = FutureProvider((ref) async {
  final api = ref.watch(jinhuanApiClientProvider);
  final css = await api.getChatSkinPresets();
  return {
    for (final (part, selector) in const [
      (ChatSkinPart.bubble, '.cm-text.bb-aurora'),
      (ChatSkinPart.title, '.cskin-title-aurora-preset'),
      (ChatSkinPart.badge, '.cskin-badge-aurora-preset'),
      (ChatSkinPart.reply, '.cm-boost.cskin-reply-aurora-preset'),
    ])
      part: ChatSkinStyle(
        ChatSkinSheet.parse(css, part, _auroraPreset, selector: selector),
        api.serverOrigin,
        sessionCookie: api.sessionCookie,
      ),
  };
});

typedef _CssKey = ({String id, ChatSkinPart part, String hash, String? inline});

final _skinCss = FutureProvider.autoDispose.family<ChatSkinStyle, _CssKey>(
  retry: (_, _) => null,
  (ref, key) async {
    final api = ref.watch(jinhuanApiClientProvider);
    final css =
        key.inline ??
        await api.getCommunitySkinCss(key.id, key.part.name, key.hash);
    final sheet = ChatSkinSheet.parse(css, key.part, key.id);
    if (!sheet.hasRules) throw const JinhuanApiException(message: '未找到对应的装扮样式');
    return ChatSkinStyle(
      sheet,
      api.serverOrigin,
      sessionCookie: api.sessionCookie,
    );
  },
);

final _hash = RegExp(r'^[a-f0-9]{64}$');
final _skinId = RegExp(r'^[a-z0-9][a-z0-9-]{2,47}$');

class _SkinPart {
  const _SkinPart({this.ink, this.paper, this.edge});

  final Color? ink;
  final Color? paper;
  final Color? edge;
}

class _CommunityPart {
  const _CommunityPart(
    this.name,
    this.part,
    this.style,
    this.image,
    this.slice,
  );

  final String name;
  final ChatSkinPart part;
  final ChatSkinStyle? style;
  final ImageProvider? image;
  final List<int>? slice;

  Widget paint(Widget child, {bool mine = false}) => ChatSkinSurface(
    part: part,
    style: style,
    image: image,
    slice: slice,
    mine: mine,
    child: child,
  );
}

typedef _PartKey = ({String id, ChatSkinPart part});

final _communityPartProvider = FutureProvider.autoDispose
    .family<_CommunityPart?, _PartKey>(retry: (_, _) => null, (ref, key) async {
      final (:id, :part) = key;
      if (id == _auroraPreset && part != ChatSkinPart.frame) {
        final style = (await ref.watch(_chatPresets.future))[part];
        return style == null
            ? null
            : _CommunityPart('极光流转', part, style, null, null);
      }
      final api = ref.watch(jinhuanApiClientProvider);
      final origin = api.serverOrigin;
      final catalog = ref.watch(communitySkinsByIdProvider);
      final cached = catalog[id];
      final fresh = ref.watch(communityCatalogProvider);
      final skin = fresh.hasValue
          ? (fresh.value?[id])
          : cached?.components[part.name] != null
          ? cached
          : (await ref.watch(communityCatalogProvider.future))[id];
      if (!ref.mounted) return null;
      final component = skin?.components[part.name];
      if (skin == null || component == null) return null;
      final hash = component.sha256;
      final inline = component.styleCss;
      final cssHash = component.mimeType == 'text/css'
          ? hash
          : component.styleSha256;
      ChatSkinStyle? css;
      if (inline != null || (cssHash != null && _hash.hasMatch(cssHash))) {
        try {
          css = await ref.watch(
            _skinCss((id: id, part: part, hash: cssHash ?? '', inline: inline))
                .future,
          );
        } on JinhuanApiException {
          if (!ref.mounted) return null;
          final retry = Timer(const Duration(seconds: 15), () {
            ref.invalidate(
              _skinCss((
                id: id,
                part: part,
                hash: cssHash ?? '',
                inline: inline,
              )),
            );
          });
          ref.onDispose(retry.cancel);
          if (component.imageUrl == null) rethrow;
        }
      }
      final resolvedImageUrl =
          component.imageUrlFor(origin) != null &&
              hash != null &&
              _hash.hasMatch(hash)
          ? '$origin/api/community-skins/image/$hash'
          : null;
      final image = resolvedImageUrl != null
          ? jinhuanCachedProvider(
              resolvedImageUrl,
              headers: jinhuanMediaHeadersFor(
                resolvedImageUrl,
                serverOrigin: origin,
                sessionCookie: api.sessionCookie,
              ),
            )
          : null;
      if (css == null && image == null) return null;
      final slice = component.slice;
      final limit = math.min(component.width ?? 13, component.height ?? 13);
      final fallback = math.max(0, math.min(6, (limit - 1) ~/ 2));
      final valid =
          slice != null &&
          slice.length == 4 &&
          slice.every((value) => value >= 0 && value <= 64);
      return _CommunityPart(
        skin.name.trim(),
        part,
        css,
        image,
        valid ? slice : [fallback],
      );
    });

_CommunityPart? _communityPart(WidgetRef ref, String? id, ChatSkinPart part) {
  return id != null && _skinId.hasMatch(id)
      ? ref.watch(_communityPartProvider((id: id, part: part))).value
      : null;
}

class ChatMessageSkin {
  const ChatMessageSkin._(
    this._official, {
    required this.deco,
    this.titleText,
    this.outfit,
    this.rewardBadge,
    this._communityBubble,
    this._communityTitle,
    this._badge,
    this._frame,
    this._personal,
  });

  final UserDeco deco;
  final _SkinPart? _official;
  final String? titleText;
  final ChatOutfit? outfit;
  final Widget? rewardBadge;
  final _CommunityPart? _communityBubble;
  final _CommunityPart? _communityTitle;
  final _CommunityPart? _badge;
  final _CommunityPart? _frame;
  final PersonalChatSkin? _personal;

  static const avatarSize = 36.0;

  static AsyncValue<bool> partReady(
    WidgetRef ref,
    String id,
    ChatSkinPart part,
  ) => ref
      .watch(_communityPartProvider((id: id, part: part)))
      .whenData((value) => value != null);

  static void retryStyles(WidgetRef ref) {
    ref.invalidate(_skinCss);
  }

  static Future<void>? prepare(
    WidgetRef ref,
    Iterable<ChatMessage> messages, {
    required bool showBubbleSkins,
  }) {
    final parts = <(_PartKey, bool)>{};
    final personal = <String, Set<String>>{};
    var needsPersonalNames = false;
    void add(String? id, ChatSkinPart part, {bool mine = false}) {
      if (id != null && _skinId.hasMatch(id)) {
        parts.add(((id: id, part: part), mine));
      }
    }

    for (final message in messages) {
      if (message.deleted || message.isSystem) continue;
      final raw = message.sender.deco;
      final deco = raw.appliesInChat ? raw : const UserDeco();
      add(raw.communityFrame, ChatSkinPart.frame);
      add(deco.communityTitle, ChatSkinPart.title);
      if (deco.badgeMode != 'none') {
        add(deco.communityBadge, ChatSkinPart.badge);
      }
      if (showBubbleSkins) {
        add(deco.communityBubble, ChatSkinPart.bubble, mine: message.mine);
        if (deco.communityBubble == null && deco.bubbleSkin == 'aurora') {
          add(_auroraPreset, ChatSkinPart.bubble, mine: message.mine);
        }
      }
      for (final boost in message.boosts) {
        if (!boost.isAi && boost.deco.appliesInChat) {
          add(boost.deco.communityReply, ChatSkinPart.reply, mine: boost.mine);
        }
      }
      if (deco.personalTitle case final id?) {
        needsPersonalNames = true;
        if (PersonalChatSkin.supports(id)) {
          (personal[id] ??= {}).addAll([
            if (deco.communityTitle == null) 'title',
            if (deco.communityBadge == null &&
                deco.badgeMode != 'none' &&
                deco.badgeMode != 'custom')
              'badge',
            if (showBubbleSkins &&
                deco.bubbleSkin != 'aurora' &&
                deco.communityBubble == null) ...[
              'frame',
              'character',
            ],
          ]);
        }
      }
    }
    if (parts.isEmpty && !needsPersonalNames) return null;

    // 仅等待轻量级装扮目录与 CSS 元数据（带短超时兜底），不阻塞离线大图下载，
    // 兼顾首帧气泡样式零闪烁与不占满图片并发 Socket。
    return Future.wait<void>([
          for (final (key, _) in parts)
            ref.read(_communityPartProvider(key).future).then((_) {}),
          if (needsPersonalNames) ref.read(_personalNames.future).then((_) {}),
          if (personal.isNotEmpty)
            ref.read(personalSkinArtProvider.future).then((_) {}),
        ])
        .timeout(const Duration(seconds: 2), onTimeout: () => const <void>[])
        .catchError((Object _) => const <void>[]);
  }

  factory ChatMessageSkin.resolve(WidgetRef ref, JinhuanUser user) {
    final raw = user.deco;
    final deco = raw.appliesInChat ? raw : const UserDeco();
    final api = ref.watch(jinhuanApiClientProvider);
    final origin = api.serverOrigin;

    final outfit = ChatOutfit.resolve(ref, deco);
    final personal = outfit?.series == null ? deco.personalTitle : null;
    final personalSkin = personal != null && PersonalChatSkin.supports(personal)
        ? PersonalChatSkin(
            id: personal,
            origin: origin,
            titleY: ref.watch(personalSkinArtProvider).value?[personal] ?? .5,
            sessionCookie: api.sessionCookie,
          )
        : null;
    final personalName = personal == null
        ? null
        : ref.watch(_personalNames).value?[personal];
    const gentleman = _SkinPart(
      ink: Color(0xffac315b),
      paper: Color(0xfffff0f4),
      edge: Color(0xffec9aad),
    );
    final official = deco.officialTitle == 'gentleman' ? gentleman : null;
    final equippedTitle = _communityPart(
      ref,
      deco.communityTitle,
      ChatSkinPart.title,
    );
    final equippedBubble = _communityPart(
      ref,
      deco.communityBubble,
      ChatSkinPart.bubble,
    );
    final badgeScope = raw.raw['bs'];
    final badgeId = raw.badgeMode == 'custom'
        ? raw.badgeId
        : outfit?.series ??
              (personal == null && outfit?.badgePath == null
                  ? raw.badgeId
                  : null);
    return ChatMessageSkin._(
      official,
      outfit: outfit,
      rewardBadge:
          raw.badgeMode != 'none' &&
              badgeId != null &&
              (outfit?.series == badgeId ||
                  badgeScope == null ||
                  badgeScope == 'chat' ||
                  badgeScope == 'all')
          ? RewardBadge(
              id: badgeId,
              origin: origin,
              level: raw.badgeMode != 'custom' && outfit?.series != null
                  ? outfit!.level ?? 1
                  : raw.badgeTier,
            )
          : null,
      deco: deco,
      titleText:
          equippedTitle?.name ??
          outfit?.name ??
          personalName ??
          (official != null ? '正人君子' : null),
      communityBubble:
          equippedBubble ??
          (deco.bubbleSkin == 'aurora'
              ? _communityPart(ref, _auroraPreset, ChatSkinPart.bubble)
              : null),
      communityTitle: equippedTitle,
      badge: deco.badgeMode != 'none'
          ? _communityPart(ref, deco.communityBadge, ChatSkinPart.badge)
          : null,
      frame: _communityPart(ref, raw.communityFrame, ChatSkinPart.frame),
      personal: personalSkin,
    );
  }

  Widget avatar(JinhuanUser user, {required bool showBotBadge}) {
    final face = JinhuanAvatar(
      name: user.displayName,
      imageUrl: user.avatar,
      size: avatarSize,
      isOnline: showBotBadge,
      badgeEmoji: showBotBadge ? '🤖' : null,
    );
    return _frame?.paint(face) ?? face;
  }

  Widget identity(BuildContext context, JinhuanUser user) {
    final label = titleText;
    final personal = _personal;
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
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        if (user.abyssIdentity case final String identity)
          AbyssBadge(identity: identity, visits: user.abyssVisits),
        if ((label, _communityTitle) case (
          final String label,
          final _CommunityPart titlePart,
        ))
          titlePart.paint(
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          )
        else if (label != null && personal != null)
          personal.title(context, label)
        else if (label != null && outfit != null)
          outfit!.decorate(
            context,
            Text(
              outfit!.level == null ? label : '$label Lv.${outfit!.level}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            title: true,
          )
        else if (label != null)
          _SkinSurface(
            part: _official,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            radius: 6,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _official?.ink ?? p.text,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (_badge case final _CommunityPart badge)
          badge.paint(const SizedBox.shrink())
        else if (rewardBadge != null)
          rewardBadge!
        else if (outfit?.badgePath != null &&
            deco.badgeMode != 'none' &&
            deco.badgeMode != 'custom')
          outfitArt('${outfit!.origin}${outfit!.badgePath}')
        else if (personal != null &&
            deco.badgeMode != 'none' &&
            deco.badgeMode != 'custom')
          personal.badge(),
      ],
    );
  }

  Widget messageBubble({
    required bool mine,
    required double width,
    required Widget child,
    bool showSkin = true,
  }) {
    if (!showSkin) {
      return BubbleSkinBox(
        isMe: mine,
        constraints: BoxConstraints(maxWidth: width),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 14.5, height: 1.48),
          child: child,
        ),
      );
    }
    if (_communityBubble case final _CommunityPart bubble) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: bubble.paint(child, mine: mine),
      );
    }
    if (deco.bubbleSkin != 'aurora') {
      if (_personal case final PersonalChatSkin personal) {
        return personal.bubble(width, child);
      }
      if (outfit case final ChatOutfit active) {
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Builder(builder: (context) => active.decorate(context, child)),
        );
      }
    }
    child = DefaultTextStyle.merge(
      style: const TextStyle(fontSize: 14.5, height: 1.48),
      child: child,
    );
    final skin = deco.bubbleSkin == 'aurora' ? null : _official;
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: child,
      ),
    );
  }

  static Widget replyFrame(
    WidgetRef ref,
    UserDeco deco, {
    required Widget child,
    required Widget Function(Widget child) fallback,
    bool mine = false,
  }) {
    final skin = deco.appliesInChat
        ? _communityPart(ref, deco.communityReply, ChatSkinPart.reply)
        : null;
    return skin?.paint(child, mine: mine) ?? fallback(child);
  }
}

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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: part?.paper ?? p.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: part?.edge ?? p.line),
      ),
      child: Padding(
        padding: padding,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: part?.ink ?? p.text),
          child: child,
        ),
      ),
    );
  }
}
