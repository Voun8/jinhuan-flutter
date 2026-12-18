import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/dio_transport.dart';
import '../network/jinhuan_api_client.dart';
import '../storage/app_preferences.dart';
import '../storage/sticker_preview_cache.dart';
import '../theme/jinhuan_theme.dart';
import 'jinhuan_cached_image.dart';

/// Official `52dmeme.com` sticker extension table (from live `app.js`).
const Map<String, String> kJinhuanStickerExt = {
  'bb': 'png',
  'bm': 'png',
  'tieba': 'png',
  'weibo': 'png',
  'qq': 'gif',
  'alu': 'png',
  'ld': 'png',
  'muscle': 'webp',
  'heartgif': 'webp',
  'touhou': 'webp',
  'nga': 'png',
  'ac': 'png',
};

const Map<String, String> kJinhuanFluentEmojiImg = {
  '❤️': 'heart',
  '👍': 'thumbsup',
  '😆': 'laughing',
  '😮': 'open_mouth',
  '👏': 'clap',
  '🎊': 'confetti_ball',
  '🤗': 'hugs',
};

/// Official Linux.DO / 52dmeme.com 10 picked reactions.
const List<String> kJinhuanPickedEmojis = [
  '❤️',
  '👍',
  '😆',
  '😮',
  '👏',
  '🎊',
  '🤗',
  'ld:distorted_face',
  'ld:tieba_087',
  'ld:bili_057',
];

/// Official 13 art-text quick one-line reply presets (`BOOST_PRESETS`).
const List<String> kJinhuanBoostPresets = [
  '善',
  '甚好',
  '欢欢',
  '妈妈',
  '666',
  '太地狱了',
  '神！',
  '挂！',
  '我去~',
  '大大大',
  '电！！',
  '不讲不讲',
  '魔了',
];

const Map<String, String> _kPackMerge = {
  'ld-bili': 'B站',
  'bb': 'B站',
  'bm': 'B站',
  'ld-tieba': '贴吧',
  'tieba': '贴吧',
  'ld-lark': '飞书',
  'ld-xhs': '小红书',
};

String jinhuanStickerUrl(
  String pack,
  String name, {
  String? extOverride,
  bool thumb = false,
  String? serverOrigin,
}) {
  final origin = serverOrigin ?? AppPreferencesState.defaultMainServerUrl;
  if (thumb && (pack == 'heartgif' || pack == 'touhou')) {
    return '$origin/stickers/$pack/thumbs/$name.webp';
  }
  final ext = extOverride ?? kJinhuanStickerExt[pack] ?? 'png';
  return '$origin/stickers/$pack/$name.$ext';
}

class EmojiTabGroup {
  const EmojiTabGroup({
    required this.key,
    required this.label,
    required this.items,
    required this.isPack,
  });

  final String key;
  final String label;
  final List<String> items;
  final bool isPack;
}

class EmojiCatalogData {
  const EmojiCatalogData({
    required this.unicodeTabs,
    required this.packTabs,
    required this.extMap,
  });

  final List<EmojiTabGroup> unicodeTabs;
  final List<EmojiTabGroup> packTabs;
  final Map<String, String> extMap;
}

const _emojiCatalogCachePrefix = 'emojiPickerCatalog:';

final emojiCatalogProvider = StreamProvider<EmojiCatalogData>((ref) async* {
  final preloadedPrefs = ref.watch(preloadedPrefsProvider);
  StickerResolvedExtStore.instance.hydrateSync(preloadedPrefs);
  scheduleLegacyStickerCacheCleanup(preloadedPrefs);

  final api = ref.watch(jinhuanApiClientProvider);
  final origin = api.serverOrigin;
  final cookie = api.sessionCookie;
  final cacheKey = '$_emojiCatalogCachePrefix$origin';

  final preferences = preloadedPrefs ?? await SharedPreferences.getInstance();
  final saved = preferences.getString(cacheKey);
  Map<String, dynamic>? cached;
  if (saved != null) {
    try {
      final json = jsonDecode(saved);
      if (json is Map<String, dynamic>) cached = json;
    } on FormatException {
      await preferences.remove(cacheKey);
    }
  }
  if (cached != null) yield _buildEmojiCatalog(cached);

  final dio = Dio(
    BaseOptions(
      baseUrl: origin,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 12),
      headers: kIsWeb
          ? null
          : {
              ...jinhuanMediaHeadersFor(
                '$origin/stickers/packs.json',
                serverOrigin: origin,
                sessionCookie: cookie,
              ),
              'Accept': 'application/json, text/plain, */*',
            },
    ),
  );
  configureKeepAliveDio(dio);
  ref.onDispose(dio.close);

  Future<Object?> fetch(String path) async {
    try {
      return (await dio.get<Object?>(path)).data;
    } on DioException catch (error) {
      debugPrint('拉取表情目录 $path 失败: ${error.message}');
      return null;
    }
  }

  final [me, packs, dupes] = await Future.wait([
    fetch('/api/me'),
    fetch('/stickers/packs.json'),
    fetch('/stickers/dupes.json'),
  ]);
  final groups = me is Map<String, dynamic> ? me['emoji_groups'] : null;
  final catalog = {
    'groups': groups is List ? groups : cached?['groups'],
    'packs': packs is List ? packs : cached?['packs'],
    'dupes': dupes is Map<String, dynamic> ? dupes : cached?['dupes'],
  };
  final updated = jsonEncode(catalog);
  if (cached == null || updated != saved) {
    yield _buildEmojiCatalog(catalog);
    if (catalog.values.any((part) => part != null)) {
      await preferences.setString(cacheKey, updated);
    }
  }
});

EmojiCatalogData _buildEmojiCatalog(Map<String, dynamic> catalog) {
  final extMap = Map<String, String>.from(kJinhuanStickerExt);
  final unicodeTabs = <EmojiTabGroup>[
    const EmojiTabGroup(
      key: 'recent',
      label: '常用',
      items: [
        '🤗',
        '😆',
        'ld:distorted_face',
        '😮',
        'ld:tieba_087',
        '⬆️',
        '⬇️',
        '⬅️',
        '➡️',
        '❤️',
        '👍',
        '👏',
        '🎊',
        'ld:bili_057',
        'bm:doge',
      ],
      isPack: false,
    ),
    const EmojiTabGroup(
      key: 'picked',
      label: '精选',
      items: kJinhuanPickedEmojis,
      isPack: false,
    ),
  ];

  if (catalog['groups'] case final List groups) {
    for (final g in groups.whereType<Map<String, dynamic>>()) {
      final label = (g['label'] ?? '').toString();
      final items = (g['items'] is List)
          ? (g['items'] as List).map((e) => e.toString()).toList()
          : const <String>[];
      if (label.isNotEmpty && items.isNotEmpty) {
        unicodeTabs.add(
          EmojiTabGroup(
            key: 'u:$label',
            label: label,
            items: items,
            isPack: false,
          ),
        );
      }
    }
  }

  final packTabs = <EmojiTabGroup>[];
  final dupes = catalog['dupes'];
  if (catalog['packs'] case final List packs) {
    final rawPacks = packs.whereType<Map<String, dynamic>>();
    final merged = <String, List<Map<String, dynamic>>>{};

    for (final p in rawPacks) {
      if (p['hidden'] == true) continue;
      final key = (p['key'] ?? '').toString();
      final ext = p['ext']?.toString();
      if (key.isNotEmpty && ext != null && ext.isNotEmpty) {
        // 服务端 packs.json 的格式声明优先覆盖本地默认映射。
        extMap[key] = ext;
      }
      final tabKey = (p['tab'] ?? key).toString();
      final rawLabel = (p['label'] ?? key).toString();
      final label = key == 'muscle'
          ? '💗'
          : (_kPackMerge[tabKey] ?? rawLabel.replaceFirst(RegExp(r'^L站·'), ''));
      merged.putIfAbsent(label, () => []).add(p);
    }

    final entries = merged.entries.toList()
      ..sort((a, b) {
        if (a.key == '💗') return -1;
        if (b.key == '💗') return 1;
        return 0;
      });

    for (final e in entries) {
      final seen = <String>{};
      final items = <String>[];
      for (final p in e.value) {
        final key = (p['key'] ?? '').toString();
        final rawItems = p['items'];
        if (rawItems is List) {
          for (final item in rawItems) {
            final token = '$key:$item';
            if ((dupes is! Map || !dupes.containsKey(token)) &&
                seen.add(token)) {
              items.add(token);
            }
          }
        }
      }
      if (items.isNotEmpty) {
        final tabKey = 'p:${e.key}';
        packTabs.add(
          EmojiTabGroup(
            key: tabKey,
            label: e.key,
            // 对齐网页端 app.js：💗 分组倒序展示，最新入库贴纸排在前面。
            items: tabKey == 'p:💗' ? items.reversed.toList() : items,
            isPack: true,
          ),
        );
      }
    }
  }

  return EmojiCatalogData(
    unicodeTabs: unicodeTabs,
    packTabs: packTabs,
    extMap: extMap,
  );
}

/// 渲染 Unicode 表情、Fluent PNG 表情或 `52dmeme.com` 贴纸（`pack:name`），
/// 自动支持扩展名回退并持久化 `pack:name -> 实际后缀` 映射。
class JinhuanEmojiGlyph extends ConsumerWidget {
  const JinhuanEmojiGlyph({
    super.key,
    required this.emojiKey,
    this.size = 28,
    this.extMap,
    this.thumb = true,
  });

  final String emojiKey;
  final double size;
  final Map<String, String>? extMap;
  final bool thumb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preloadedPrefs = ref.watch(preloadedPrefsProvider);
    final api = ref.watch(jinhuanApiClientProvider);
    final origin = api.serverOrigin;
    final dynamicExtMap =
        extMap ?? ref.watch(emojiCatalogProvider).value?.extMap;
    final colonIdx = emojiKey.indexOf(':');
    if (colonIdx > 0) {
      final pack = emojiKey.substring(0, colonIdx);
      final name = emojiKey.substring(colonIdx + 1);
      final rememberedExt = StickerResolvedExtStore.instance.lookup(
        pack,
        name,
        preloadedPrefs: preloadedPrefs,
      );
      final primaryExt =
          rememberedExt ??
          dynamicExtMap?[pack] ??
          kJinhuanStickerExt[pack] ??
          'png';
      return _FallbackStickerImage(
        key: ValueKey((pack, name, primaryExt, thumb, origin)),
        pack: pack,
        name: name,
        primaryExt: primaryExt,
        size: size,
        thumb: thumb,
        api: api,
        preloadedPrefs: preloadedPrefs,
      );
    }

    final fluentName = kJinhuanFluentEmojiImg[emojiKey];
    if (fluentName != null) {
      return Image(
        image: _emojiImage(
          context,
          '$origin/emoji/$fluentName.png',
          size,
          api: api,
        ),
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Text(
          emojiKey,
          style: TextStyle(fontSize: size * 0.82, height: 1.0),
        ),
      );
    }

    return Text(
      emojiKey,
      style: TextStyle(fontSize: size * 0.82, height: 1.05),
    );
  }
}

ImageProvider<Object> _emojiImage(
  BuildContext context,
  String url,
  double size, {
  required JinhuanApiClient api,
}) {
  final headers = kIsWeb
      ? null
      : jinhuanMediaHeadersFor(
          url,
          serverOrigin: api.serverOrigin,
          sessionCookie: api.sessionCookie,
        );
  return jinhuanCachedImage(
    context,
    url,
    size,
    cacheManager: kIsWeb ? null : stickerPreviewCache,
    cacheKey: kIsWeb ? null : stickerPreviewCacheKey(url),
    headers: headers,
  );
}

class _FallbackStickerImage extends StatefulWidget {
  const _FallbackStickerImage({
    super.key,
    required this.pack,
    required this.name,
    required this.primaryExt,
    required this.size,
    required this.thumb,
    required this.api,
    this.preloadedPrefs,
  });

  final String pack;
  final String name;
  final String primaryExt;
  final double size;
  final bool thumb;
  final JinhuanApiClient api;
  final SharedPreferences? preloadedPrefs;

  @override
  State<_FallbackStickerImage> createState() => _FallbackStickerImageState();
}

class _FallbackStickerImageState extends State<_FallbackStickerImage> {
  static final _workingFallbacks = <String, String>{};

  late final List<({String url, String ext, bool isThumb})> _entries =
      _buildEntries();
  late final String _fallbackKey =
      '${widget.api.serverOrigin}|${widget.pack}:${widget.name}|${widget.thumb ? 't' : 'f'}';
  late final List<({String url, String ext, bool isThumb})> _candidates =
      _orderCandidates();
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    unawaited(
      StickerResolvedExtStore.instance.ensureLoaded(widget.preloadedPrefs),
    );
  }

  List<({String url, String ext, bool isThumb})> _buildEntries() {
    final origin = widget.api.serverOrigin;
    final alts = ['png', 'webp', 'gif', 'jpg']
        .where((e) => e != widget.primaryExt)
        .toList();
    return [
      if (widget.thumb &&
          (widget.pack == 'heartgif' || widget.pack == 'touhou'))
        (
          url: jinhuanStickerUrl(
            widget.pack,
            widget.name,
            thumb: true,
            serverOrigin: origin,
          ),
          ext: 'webp',
          isThumb: true,
        ),
      (
        url: jinhuanStickerUrl(
          widget.pack,
          widget.name,
          extOverride: widget.primaryExt,
          serverOrigin: origin,
        ),
        ext: widget.primaryExt,
        isThumb: false,
      ),
      for (final ext in alts)
        (
          url: jinhuanStickerUrl(
            widget.pack,
            widget.name,
            extOverride: ext,
            serverOrigin: origin,
          ),
          ext: ext,
          isThumb: false,
        ),
    ];
  }

  List<({String url, String ext, bool isThumb})> _orderCandidates() {
    final preferredUrl = _workingFallbacks[_fallbackKey];
    if (preferredUrl == null) return _entries;
    final matched = _entries.where((e) => e.url == preferredUrl).firstOrNull;
    if (matched == null) return _entries;
    return [matched, ..._entries.where((e) => e.url != preferredUrl)];
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    if (attempt >= _candidates.length) {
      return Text(
        widget.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10, color: context.jinhuan.text3),
      );
    }
    final candidate = _candidates[attempt];
    final url = candidate.url;
    return Image(
      key: ValueKey(url),
      image: _emojiImage(
        context,
        url,
        widget.size,
        api: widget.api,
      ),
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      frameBuilder: (_, child, frame, _) {
        if (frame == 0 &&
            url != _entries.first.url &&
            _workingFallbacks[_fallbackKey] != url) {
          if (_workingFallbacks.length >= 256) {
            _workingFallbacks.remove(_workingFallbacks.keys.first);
          }
          _workingFallbacks[_fallbackKey] = url;
          // 持久化实际可用扩展名到 SharedPreferences，冷启动直接按真实后缀请求，
          // 杜绝把动图字节误写入 .png 缓存 key 引发静帧。
          if (!candidate.isThumb) {
            unawaited(
              StickerResolvedExtStore.instance.remember(
                widget.pack,
                widget.name,
                candidate.ext,
                preloadedPrefs: widget.preloadedPrefs,
              ),
            );
          }
        }
        return child;
      },
      errorBuilder: (_, _, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _attempt == attempt) setState(() => _attempt += 1);
        });
        return SizedBox(width: widget.size, height: widget.size);
      },
    );
  }
}

/// 渲染 Linux.DO `:shortcode:` 内联表情图片，加载失败自动回退为原始纯文本 `:code:`。
class _LinuxDoShortcodeGlyph extends StatelessWidget {
  const _LinuxDoShortcodeGlyph({
    required this.code,
    required this.size,
    this.fallbackStyle,
  });

  final String code;
  final double size;
  final TextStyle? fallbackStyle;

  @override
  Widget build(BuildContext context) {
    final url = 'https://cdn.ldstatic.com/images/emoji/twemoji/$code.png';
    return Image(
      key: ValueKey(url),
      image: jinhuanCachedImage(
        context,
        url,
        size,
        cacheManager: kIsWeb ? null : stickerPreviewCache,
        cacheKey: kIsWeb ? null : stickerPreviewCacheKey(url),
        headers: kIsWeb ? null : jinhuanMediaHeadersFor(url),
      ),
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => Text(':$code:', style: fallbackStyle),
    );
  }
}

/// Renders text containing inline `[pack:name]` stickers AND styled official
/// `BOOST_PRESETS` art typography (matching `52dmeme.com`!).
class JinhuanReplyText extends StatefulWidget {
  const JinhuanReplyText({
    super.key,
    required this.text,
    this.style,
    this.stickerSize = 20,
    this.maxLines,
    this.stylePresets = true,
    this.onOpenLink,
  });

  final String text;
  final TextStyle? style;
  final double stickerSize;
  final int? maxLines;
  final bool stylePresets;
  final ValueChanged<Uri>? onOpenLink;

  @override
  State<JinhuanReplyText> createState() => _JinhuanReplyTextState();
}

const _stickerToken = r'\[([a-z0-9_-]+):([a-z0-9_.-]+)\]';
const _linuxDoShortcodeToken = r':([a-z0-9_+-]+):';
const jinhuanHttpLink = r'''https?://[^\s<>"'\x60）)\]】、，。；！？]+''';
final _stickerPattern = RegExp(_stickerToken);

/// 仅当整条消息完全由 `[pack:name]` 贴纸构成时返回贴纸键列表。
List<String> jinhuanStandaloneStickerKeys(String body) {
  if (!body.trimLeft().startsWith('[')) return const [];
  final keys = <String>[];
  var end = 0;
  for (final match in _stickerPattern.allMatches(body)) {
    if (body.substring(end, match.start).trim().isNotEmpty) return const [];
    keys.add('${match[1]}:${match[2]}');
    end = match.end;
  }
  return body.substring(end).trim().isEmpty ? keys : const [];
}

class _JinhuanReplyTextState extends State<JinhuanReplyText> {
  // 匹配顺序：链接优先于 :shortcode:，避免 URL 内的 `:port:` 或路径被误判为短码。
  static final _stickersAndShortcodes = RegExp(
    '$_stickerToken|$_linuxDoShortcodeToken',
  );
  static final _linksStickersAndShortcodes = RegExp(
    '($jinhuanHttpLink)|$_stickerToken|$_linuxDoShortcodeToken',
  );
  final _linkRecognizers = <String, TapGestureRecognizer>{};

  @override
  void didUpdateWidget(JinhuanReplyText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || widget.onOpenLink == null) {
      _clearLinks();
    }
  }

  @override
  void dispose() {
    _clearLinks();
    super.dispose();
  }

  void _clearLinks() {
    for (final recognizer in _linkRecognizers.values) {
      recognizer.dispose();
    }
    _linkRecognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    final maxLines = widget.maxLines;
    final presetIdx = kJinhuanBoostPresets.indexOf(text.trim());
    if (widget.stylePresets && presetIdx >= 0) {
      return JinhuanBoostArtText(text: text.trim(), presetIndex: presetIdx);
    }

    final hasLinks = widget.onOpenLink != null;
    final pattern = hasLinks
        ? _linksStickersAndShortcodes
        : _stickersAndShortcodes;
    final matches = pattern.allMatches(text).toList();
    if (matches.isEmpty) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: maxLines != null ? TextOverflow.ellipsis : null,
        style: widget.style,
      );
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, m.start)));
      }
      cursor = m.end;

      final String? linkAddress = hasLinks ? m.group(1) : null;
      final String? pack = hasLinks ? m.group(2) : m.group(1);
      final String? name = hasLinks ? m.group(3) : m.group(2);
      final String? shortcode = hasLinks ? m.group(4) : m.group(3);

      if (linkAddress != null) {
        final uri = Uri.tryParse(linkAddress);
        if (uri == null || uri.host.isEmpty) {
          spans.add(TextSpan(text: linkAddress));
          continue;
        }
        final recognizer = _linkRecognizers.putIfAbsent(
          linkAddress,
          () => TapGestureRecognizer()
            ..onTap = () => widget.onOpenLink?.call(uri),
        );
        spans.add(
          TextSpan(
            text: linkAddress,
            style: TextStyle(
              color: context.jinhuan.primary,
              decoration: TextDecoration.underline,
            ),
            recognizer: recognizer,
          ),
        );
        continue;
      }

      if (shortcode != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: _LinuxDoShortcodeGlyph(
                code: shortcode,
                size: widget.stickerSize,
                fallbackStyle: widget.style,
              ),
            ),
          ),
        );
        continue;
      }

      if (pack != null && name != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: JinhuanEmojiGlyph(
                emojiKey: '$pack:$name',
                size: widget.stickerSize,
                thumb: false,
              ),
            ),
          ),
        );
      }
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: widget.style, children: spans),
      maxLines: maxLines,
      overflow: maxLines != null ? TextOverflow.ellipsis : TextOverflow.clip,
    );
  }
}

/// Authentic `52dmeme.com` art-text preset styles (`.bz-0` ~ `.bz-12`).
class JinhuanBoostArtText extends StatelessWidget {
  const JinhuanBoostArtText({
    super.key,
    required this.text,
    required this.presetIndex,
    this.fontSize = 14.5,
  });

  final String text;
  final int presetIndex;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return switch (presetIndex) {
      // 0: 善 (Red seal stamp)
      0 => Transform.rotate(
          angle: -0.08,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFE03131), width: 1.6),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                color: const Color(0xFFE03131),
                height: 1.1,
              ),
            ),
          ),
        ),
      // 1: 甚好 (Warm antique amber)
      1 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFD97706),
            fontFamilyFallback: const ['Songti SC', 'serif'],
          ),
        ),
      // 2: 欢欢 (3D layered pink/white)
      2 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w900,
            color: const Color(0xFFFF66B2),
            shadows: const [
              Shadow(color: Colors.white, offset: Offset(-1.5, -1)),
              Shadow(color: Color(0xFFFF2E93), offset: Offset(1.5, 1)),
            ],
          ),
        ),
      // 3: 妈妈 (Warm glowing coral-orange)
      3 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFFF8A4C),
            shadows: [
              Shadow(
                color: const Color(0xFFFF6B35).withValues(alpha: 0.55),
                blurRadius: 6,
              ),
            ],
          ),
        ),
      // 4: 666 (Gradient bold italic)
      4 => ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [Color(0xFFFF4D4F), Color(0xFFF59E0B), Color(0xFF22C55E)],
          ).createShader(bounds),
          child: Text(
            text,
            style: TextStyle(
              fontSize: fontSize + 1,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: Colors.white,
            ),
          ),
        ),
      // 5: 太地狱了 (Soft coral pink)
      5 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFF28B82),
          ),
        ),
      // 6: 神！ (Golden italic glow)
      6 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize + 0.5,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            color: const Color(0xFFFACC15),
            shadows: [
              Shadow(
                color: const Color(0xFFEAB308).withValues(alpha: 0.45),
                blurRadius: 6,
              ),
            ],
          ),
        ),
      // 7: 挂！ (Yellow-black caution badge)
      7 => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
          decoration: BoxDecoration(
            color: const Color(0xFFFACC15),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: Colors.black87, width: 1.2),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: fontSize - 0.5,
              fontWeight: FontWeight.w900,
              color: Colors.black87,
              height: 1.1,
            ),
          ),
        ),
      // 8: 我去~ (Sky blue italic)
      8 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
            color: const Color(0xFF38BDF8),
          ),
        ),
      // 9: 大大大 (Green double shadow)
      9 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize + 1,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF4ADE80),
            shadows: const [
              Shadow(color: Color(0xFF15803D), offset: Offset(2, 1.5)),
            ],
          ),
        ),
      // 10: 电！！ (Electric cyan italic)
      10 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
            color: const Color(0xFF67E8F9),
          ),
        ),
      // 11: 不讲不讲 (Purple wavy strikethrough)
      11 => Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF9CA3AF),
            decoration: TextDecoration.lineThrough,
            decorationColor: const Color(0xFFA855F7),
            decorationStyle: TextDecorationStyle.wavy,
            decorationThickness: 2.0,
          ),
        ),
      // 12: 魔了 (Purple-blue gradient)
      _ => ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [Color(0xFFA855F7), Color(0xFF38BDF8)],
          ).createShader(bounds),
          child: Text(
            text,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
    };
  }
}

/// Authentic `52dmeme.com` 2-row Emoji & Sticker Pack Picker
/// (表情: 常用/精选/笑脸/手势/动物/吃喝/符号 + 表情包: 💗/东方/B站/贴吧/飞书/小红书/微博/QQ/阿鲁/AC娘).
class JinhuanEmojiPickerBoard extends ConsumerStatefulWidget {
  const JinhuanEmojiPickerBoard({
    super.key,
    required this.onPick,
    this.height = 290,
  });

  /// Returns raw Unicode emoji OR `[pack:name]` token for site stickers.
  final ValueChanged<String> onPick;
  final double height;

  @override
  ConsumerState<JinhuanEmojiPickerBoard> createState() =>
      _JinhuanEmojiPickerBoardState();
}

class _JinhuanEmojiPickerBoardState
    extends ConsumerState<JinhuanEmojiPickerBoard> {
  final _searchCtrl = TextEditingController();
  String _selectedTabKey = 'recent';
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final asyncCatalog = ref.watch(emojiCatalogProvider);

    return SizedBox(
      height: widget.height,
      child: asyncCatalog.when(
        loading: () => const Center(child: CupertinoActivityIndicator()),
        error: (_, _) => const Center(child: Text('表情库加载失败')),
        data: (catalog) {
          final allTabs = [...catalog.unicodeTabs, ...catalog.packTabs];
          final activeTab = allTabs
              .where((t) => t.key == _selectedTabKey)
              .firstOrNull ??
              catalog.unicodeTabs.first;

          List<String> displayed;
          if (_query.trim().isNotEmpty) {
            final q = _query.trim().toLowerCase();
            final seen = <String>{};
            displayed = [
              for (final t in allTabs)
                for (final item in t.items)
                  if ((item.toLowerCase().contains(q) ||
                          t.label.toLowerCase().contains(q)) &&
                      seen.add(item))
                    item,
            ].take(120).toList();
          } else {
            displayed = activeTab.items.take(120).toList();
          }

          final isBigGrid = _query.trim().isEmpty && activeTab.isPack;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Search input
              CupertinoSearchTextField(
                controller: _searchCtrl,
                placeholder: '搜索表情或表情包（如 bili / doge / 贴吧）',
                style: TextStyle(color: p.text, fontSize: 13.5),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 8),

              // Row 1: Unicode tabs (表情)
              _TabRow(
                prefix: '表情',
                tabs: catalog.unicodeTabs,
                selectedKey: _selectedTabKey,
                onSelect: (k) => setState(() {
                  _selectedTabKey = k;
                  _query = '';
                  _searchCtrl.clear();
                }),
              ),
              const SizedBox(height: 5),

              // Row 2: Sticker packs (表情包)
              if (catalog.packTabs.isNotEmpty)
                _TabRow(
                  prefix: '表情包',
                  tabs: catalog.packTabs,
                  selectedKey: _selectedTabKey,
                  onSelect: (k) => setState(() {
                    _selectedTabKey = k;
                    _query = '';
                    _searchCtrl.clear();
                  }),
                ),
              const SizedBox(height: 6),
              Divider(height: 0.5, thickness: 0.5, color: p.line),

              // Grid
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 8),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: isBigGrid ? 6 : 8,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemCount: displayed.length,
                  itemBuilder: (ctx, i) {
                    final key = displayed[i];
                    return GestureDetector(
                      onTap: () {
                        final token = key.contains(':') ? '[$key]' : key;
                        widget.onPick(token);
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: JinhuanEmojiGlyph(
                          emojiKey: key,
                          size: isBigGrid ? 36 : 26,
                          extMap: catalog.extMap,
                          thumb: true,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TabRow extends StatelessWidget {
  const _TabRow({
    required this.prefix,
    required this.tabs,
    required this.selectedKey,
    required this.onSelect,
  });

  final String prefix;
  final List<EmojiTabGroup> tabs;
  final String selectedKey;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          SizedBox(
            width: 42,
            child: Text(
              prefix,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: p.text3,
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: tabs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 4),
              itemBuilder: (ctx, i) {
                final t = tabs[i];
                final active = t.key == selectedKey;
                return GestureDetector(
                  onTap: () => onSelect(t.key),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: active ? p.primarySoft : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      t.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? p.primary : p.text2,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
