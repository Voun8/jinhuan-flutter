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

final communityCatalogProvider = FutureProvider<Map<String, CommunitySkinItem>>(
  retry: (_, _) => null,
  (ref) async {
    final api = ref.watch(jinhuanApiClientProvider);
    final source = ref.watch(sessionProvider.select((s) => s.skinsSourceHash));
    Map<String, CommunitySkinItem> catalog;
    if (source.isNotEmpty) {
      await ref.read(sessionProvider.notifier).syncCommunitySkins();
      catalog = ref.mounted ? ref.read(communitySkinsByIdProvider) : const {};
      if (ref.mounted && catalog.isEmpty) {
        final skins = await api.getCommunitySkins();
        catalog = {for (final skin in skins) skin.id: skin};
      }
    } else {
      final skins = await api.getCommunitySkins();
      catalog = {for (final skin in skins) skin.id: skin};
    }
    if (catalog.isEmpty) {
      throw const JinhuanApiException(message: '社区装扮目录为空');
    }
    final timer = Timer(const Duration(minutes: 1), () {
      if (ref.mounted) ref.invalidateSelf();
    });
    ref.onDispose(timer.cancel);
    return catalog;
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

final _skinCss = FutureProvider.family<ChatSkinStyle, _CssKey>(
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

bool _hasUsableComponent(SkinComponentSpec? component) =>
    component != null &&
    ((component.sha256?.isNotEmpty ?? false) ||
        (component.styleSha256?.isNotEmpty ?? false) ||
        (component.styleCss?.isNotEmpty ?? false));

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

  Widget paint(
    Widget child, {
    bool mine = false,
    bool compactReply = false,
  }) => ChatSkinSurface(
    part: part,
    style: style,
    image: image,
    slice: slice,
    mine: mine,
    compactReply: compactReply,
    child: child,
  );
}

typedef _PartKey = ({String id, ChatSkinPart part});
typedef _PartCacheKey = ({String origin, String id, ChatSkinPart part});

/// 进程内社区皮肤部件同步快取，保证切换回群聊首帧即出皮肤不闪烁。
final Map<_PartCacheKey, _CommunityPart> _partMemoryCache = {};

final _communityPartProvider = FutureProvider.family<_CommunityPart?, _PartKey>(
    retry: (_, _) => null, (ref, key) async {
      final (:id, :part) = key;
      final api = ref.watch(jinhuanApiClientProvider);
      final origin = api.serverOrigin;
      if (id == _auroraPreset && part != ChatSkinPart.frame) {
        final style = (await ref.watch(_chatPresets.future))[part];
        if (style == null) return null;
        final built = _CommunityPart('极光流转', part, style, null, null);
        _partMemoryCache[(origin: origin, id: id, part: part)] = built;
        return built;
      }
      final catalog = ref.watch(communitySkinsByIdProvider);
      final cached = catalog[id];
      final fresh = ref.watch(communityCatalogProvider);
      final skin = fresh.hasValue
          ? (fresh.value?[id] ?? cached)
          : _hasUsableComponent(cached?.components[part.name])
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
        } catch (_) {
          if (!ref.mounted) return null;
          final retry = Timer(const Duration(seconds: 15), () {
            if (!ref.mounted) return;
            ref.invalidate(
              _skinCss((
                id: id,
                part: part,
                hash: cssHash ?? '',
                inline: inline,
              )),
            );
            ref.invalidateSelf();
          });
          ref.onDispose(retry.cancel);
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
      final built = _CommunityPart(
        skin.name.trim(),
        part,
        css,
        image,
        valid ? slice : [fallback],
      );
      _partMemoryCache[(origin: origin, id: id, part: part)] = built;
      return built;
    });

_CommunityPart? _communityPart(WidgetRef ref, String? id, ChatSkinPart part) {
  if (id == null || !_skinId.hasMatch(id)) return null;
  final origin = ref.watch(jinhuanApiClientProvider).serverOrigin;
  return ref.watch(_communityPartProvider((id: id, part: part))).value ??
      _partMemoryCache[(origin: origin, id: id, part: part)];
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
    this.ascentCrown = false,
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
  final bool ascentCrown;

  static const avatarSize = 36.0;

  static AsyncValue<bool> partReady(
    WidgetRef ref,
    String id,
    ChatSkinPart part,
  ) => ref
      .watch(_communityPartProvider((id: id, part: part)))
      .whenData((value) => value != null);

  static void retryStyles(WidgetRef ref) {
    _partMemoryCache.clear();
    ref.invalidate(_skinCss);
    ref.invalidate(_communityPartProvider);
  }

  static Future<void>? prepare(
    WidgetRef ref,
    Iterable<ChatMessage> messages, {
    required bool showBubbleSkins,
  }) {
    final parts = <(_PartKey, bool)>{};
    final personal = <String, Set<String>>{};
    final outfitPrefetches = <Future<void>>[];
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
          outfitPrefetches.addAll(ChatOutfit.prefetch(ref, boost.deco));
        }
      }
      outfitPrefetches.addAll(ChatOutfit.prefetch(ref, deco));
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
    if (parts.isEmpty && !needsPersonalNames && outfitPrefetches.isEmpty) {
      return null;
    }

    // 仅等待轻量级装扮目录与 CSS 元数据（带短超时兜底），不阻塞离线大图下载，
    // 兼顾首帧气泡样式零闪烁与不占满图片并发 Socket。
    return Future.wait<void>([
          ref.read(chatAppearanceCatalogProvider.future).then((_) {}),
          for (final (key, _) in parts)
            ref.read(_communityPartProvider(key).future).then((_) {}),
          if (needsPersonalNames) ref.read(_personalNames.future).then((_) {}),
          if (personal.isNotEmpty)
            ref.read(personalSkinArtProvider.future).then((_) {}),
          ...outfitPrefetches,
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
      ascentCrown: user.ascentCrown,
      titleText:
          equippedTitle?.name ??
          outfit?.name ??
          personalName ??
          (user.ascentCrown ? '♛ 高塔征服者' : null) ??
          (deco.raw['rt'] == 'guangjie' ? '✿ 广结善缘' : null) ??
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

  Widget identity(
    BuildContext context,
    JinhuanUser user, {
    bool compact = false,
  }) {
    final label = titleText;
    final personal = _personal;
    final p = context.jinhuan;
    final nameWidget = FancyNameText(
      name: user.displayName,
      deco: deco.toJson()..remove('t'),
      fancyName: user.isAdmin || deco.fancyName,
      title: label == null ? deco.title : null,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: compact ? 12.5 : 14,
        fontWeight: FontWeight.w600,
      ),
    );
    final Widget? abyssWidget = switch (user.abyssIdentity) {
      final String identity => AbyssBadge(
        identity: identity,
        visits: user.abyssVisits,
      ),
      _ => null,
    };
    final Widget? titleWidget = switch ((label, _communityTitle)) {
      (final String label, final _CommunityPart titlePart) => titlePart.paint(
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      _ when label != null && personal != null => personal.title(context, label),
      _ when label != null && outfit != null => outfit!.decorate(
        context,
        Text(
          outfit!.level == null ? label : '$label Lv.${outfit!.level}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        title: true,
      ),
      _ when label != null && ascentCrown => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xff201630), Color(0xff492344), Color(0xff281834)]),
          border: Border.all(color: const Color(0xffce9c56)),
          borderRadius: BorderRadius.circular(7),
          boxShadow: const [BoxShadow(color: Color(0xffce9c56), offset: Offset(2, 2))],
        ),
        child: Text(label, style: const TextStyle(color: Color(0xffffe9af), fontSize: 10.5, fontWeight: FontWeight.w700)),
      ),
      _ when label != null => _SkinSurface(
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
      _ => null,
    };
    final Widget? badgeWidget = switch (_badge) {
      final _CommunityPart badge => badge.paint(const SizedBox.shrink()),
      _ when rewardBadge != null => rewardBadge,
      _ when outfit?.badgePath != null &&
          deco.badgeMode != 'none' &&
          deco.badgeMode != 'custom' =>
        outfitArt('${outfit!.origin}${outfit!.badgePath}'),
      _ when personal != null &&
          deco.badgeMode != 'none' &&
          deco.badgeMode != 'custom' =>
        personal.badge(),
      _ => null,
    };

    if (compact) {
      Widget shrink(Widget child, {double? maxWidth}) {
        final scaled = SizedBox(
          height: 18,
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        );
        return maxWidth == null
            ? scaled
            : ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: scaled,
              );
      }

      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(child: nameWidget),
          if (abyssWidget != null) ...[
            const SizedBox(width: 4),
            shrink(abyssWidget, maxWidth: 64),
          ],
          if (titleWidget != null) ...[
            const SizedBox(width: 4),
            shrink(titleWidget, maxWidth: 112),
          ],
          if (badgeWidget != null) ...[
            const SizedBox(width: 4),
            shrink(badgeWidget, maxWidth: 28),
          ],
        ],
      );
    }

    return Wrap(
      spacing: 5,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        nameWidget,
        ?abyssWidget,
        ?titleWidget,
        ?badgeWidget,
      ],
    );
  }

  Widget messageBubble({
    required bool mine,
    required double width,
    required Widget child,
    bool showSkin = true,
  }) {
    if (ascentCrown) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xff201630), Color(0xff492344), Color(0xff281834)]),
            border: Border.all(color: const Color(0xffce9c56)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Color(0xffffe9af), fontSize: 14.5, height: 1.48),
            child: child,
          ),
        ),
      );
    }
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
    bool compact = true,
  }) {
    if (!deco.appliesInChat) return fallback(child);
    final communitySkin = _communityPart(
      ref,
      deco.communityReply,
      ChatSkinPart.reply,
    );
    if (communitySkin != null) {
      return communitySkin.paint(
        child,
        mine: mine,
        compactReply: compact,
      );
    }
    final outfit = ChatOutfit.resolve(ref, deco);
    if (outfit != null) {
      return Builder(
        builder: (context) => outfit.decorate(
          context,
          child,
          replyFrame: true,
        ),
      );
    }
    if (PersonalChatSkin.supports(deco.personalTitle)) {
      // 对齐网页端 personal-v2.css:25 (.pt-frame.pt-v2)。
      return Container(
        padding: const EdgeInsets.fromLTRB(3, 2, 8, 2),
        decoration: BoxDecoration(
          color: const Color(0xfff5f8fb),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xffa4b5c7), width: 1),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(
            color: Color(0xff304052),
            fontSize: 12.5,
            height: 1.25,
          ),
          child: child,
        ),
      );
    }
    return fallback(child);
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
