import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../../data/models/user_model.dart';
import 'chat_skin_border_image.dart';
import 'chat_skin_css.dart';
import 'chat_skin_values.dart';

// Read only data declarations from the site's generated catalogs.
final _palettes = FutureProvider.family((ref, String file) async {
  final css = await ref.watch(jinhuanApiClientProvider).getOutfitStyles(file);
  return parseOutfitPalettes(css);
});

Map<String, Map<String, String>> parseOutfitPalettes(String css) {
  final result = <String, Map<String, String>>{};
  for (final rule in RegExp(
    r'\.(?:pt|ot|rt)-([a-z0-9_-]+)\s*\{([^{}]+)\}',
  ).allMatches(css)) {
    final props = result.putIfAbsent(rule[1]!, () => {});
    for (final declaration in splitSkinCss(rule[2]!, ';')) {
      final colon = declaration.indexOf(':');
      if (colon > 0 && declaration.startsWith('--')) {
        props[declaration.substring(0, colon)] = declaration
            .substring(colon + 1)
            .trim();
      }
    }
  }
  return result;
}

final _titles = FutureProvider((ref) async {
  final source = await ref.watch(jinhuanApiClientProvider).getTitleCollection();
  return parseTitleNames(source);
});

Map<String, String> parseTitleNames(String source) {
  final rows = RegExp(r'\["([a-z0-9_-]+)",\s*("(?:[^"\\]|\\.)*")');
  return {
    for (final match in rows.allMatches(source))
      match[1]!: jsonDecode(match[2]!.replaceAll(r'\x', r'\u00')) as String,
  };
}

final _rewards = Provider((ref) {
  final catalog = ref.watch(chatAppearanceCatalogProvider).value;
  return {
    for (final key in const [
      'official_titles',
      'guess_rewards',
      'rank_rewards',
      'luck_rewards',
      'activity_rewards',
    ])
      for (final row
          in (catalog?[key] as List? ?? const [])
              .whereType<Map<String, dynamic>>())
        if (row['id'] is String) row['id'] as String: row,
  };
});

String? _asset(String? value) {
  if (value == null) return null;
  return RegExp(
    r'''^url\(['"]?(/assets/[a-zA-Z0-9_/-]+\.(?:webp|svg|png))['"]?\)$''',
  ).firstMatch(value)?[1];
}

/// 与网页端 `official-titles.css:2-10` 同步的官方称号内置调色板兜底，
/// 确保 CSS 尚未拉取完成或离网首帧也能准确呈现止水（正人君子）等官方框色。
const Map<String, Map<String, String>> _officialFallbackPalettes = {
  'serene': {
    '--ot-ink': '#28786f',
    '--ot-soft': '#eefbf4',
    '--ot-edge': '#91cbb7',
    '--ot-accent': '#bedfc9',
    '--ot-shape': '18px 18px 7px 18px',
  },
  'gentleman': {
    '--ot-ink': '#ac315b',
    '--ot-soft': '#fff0f4',
    '--ot-edge': '#ec9aad',
    '--ot-accent': '#ffc1ca',
    '--ot-shape': '17px 7px 17px 7px',
  },
  'coder': {
    '--ot-ink': '#316652',
    '--ot-soft': '#e9f7ec',
    '--ot-edge': '#70a487',
    '--ot-accent': '#b5ddbe',
    '--ot-shape': '4px',
  },
  'banana': {
    '--ot-ink': '#856022',
    '--ot-soft': '#fff8d9',
    '--ot-edge': '#dcb962',
    '--ot-accent': '#efb9d6',
    '--ot-shape': '7px 20px 20px 7px',
  },
  'peach': {
    '--ot-ink': '#a75258',
    '--ot-soft': '#fff1e9',
    '--ot-edge': '#e7a69a',
    '--ot-accent': '#f9b9be',
    '--ot-shape': '20px 20px 12px 12px',
  },
  'oracle': {
    '--ot-ink': '#65528f',
    '--ot-soft': '#f1efff',
    '--ot-edge': '#aa9acb',
    '--ot-accent': '#a8cfed',
    '--ot-shape': '10px 3px 10px 3px',
  },
  'whale': {
    '--ot-ink': '#286986',
    '--ot-soft': '#eaf8ff',
    '--ot-edge': '#8cbed8',
    '--ot-accent': '#a4d9eb',
    '--ot-shape': '20px 20px 20px 5px',
  },
  'diver': {
    '--ot-ink': '#9edcd6',
    '--ot-soft': '#183f4b',
    '--ot-edge': '#467f89',
    '--ot-accent': '#295f6c',
    '--ot-shape': '13px 13px 5px 5px',
  },
  'reborn': {
    '--ot-ink': '#9d452f',
    '--ot-soft': '#fff3dc',
    '--ot-edge': '#d98a65',
    '--ot-accent': '#f5cf7e',
    '--ot-shape': '5px 15px 5px 15px',
  },
};

class ChatOutfit {
  const ChatOutfit({
    required this.origin,
    this.name,
    this.level,
    this.palette = const {},
    this.badgePath,
    this.series,
    this.isPersonal = false,
    this.sessionCookie,
    this.raffleId,
    this.displayLevel,
  });
  final String origin;
  final String? name;
  final int? level;
  final String? badgePath;
  final String? series;
  final Map<String, String> palette;
  final bool isPersonal;
  final String? sessionCookie;
  final String? raffleId;
  final int? displayLevel;

  /// 预加载该用户装扮关联的调色板样式表，避免首帧空白后再跳变。
  static Iterable<Future<void>> prefetch(WidgetRef ref, UserDeco deco) sync* {
    final attrs = deco.raw;
    if (deco.personalTitle != null && !deco.personalTitle!.startsWith('pv2-')) {
      yield ref.read(_palettes('personal-palettes').future).then((_) {});
    }
    if (attrs['ft'] is String) {
      yield ref.read(_palettes('title-anime-palettes').future).then((_) {});
      yield ref.read(_palettes('title-bubble-art').future).then((_) {});
      yield ref.read(_titles.future).then((_) {});
    }
    if (deco.officialTitle != null) {
      yield ref.read(_palettes('official-titles').future).then((_) {});
    }
  }

  static ChatOutfit? resolve(WidgetRef ref, UserDeco deco) {
    final attrs = deco.raw;
    final growth = attrs['gr'];
    final personal = deco.personalTitle;
    final raffle = attrs['ft'];
    final official = deco.officialTitle;
    if (growth == null &&
        personal == null &&
        raffle == null &&
        official == null) {
      return null;
    }
    final origin = ref.watch(jinhuanApiClientProvider).serverOrigin;
    final sessionCookie = ref.watch(jinhuanApiClientProvider).sessionCookie;
    Map<String, String> palette(String file, String id) =>
        ref.watch(_palettes(file)).value?[id] ?? const {};
    if (growth is String) {
      final entry = ref.watch(_rewards)[growth];
      if (entry != null) {
        return ChatOutfit(
          origin: origin,
          sessionCookie: sessionCookie,
          name: entry['name'],
          level: entry['level'],
          displayLevel: (entry['level'] as num?)?.toInt(),
          series: entry['series'] ?? 'guess',
        );
      }
      final fallbackSeries = growth.startsWith('luck_')
          ? growth
          : growth.startsWith('rank_')
          ? growth
          : growth.startsWith('guess')
          ? 'guess'
          : null;
      if (fallbackSeries != null) {
        return ChatOutfit(
          origin: origin,
          sessionCookie: sessionCookie,
          name: growth,
          level: 1,
          displayLevel: 1,
          series: fallbackSeries,
        );
      }
    }
    if (personal != null) {
      if (personal.startsWith('pv2-')) return null;
      final colors = palette('personal-palettes', personal);
      return ChatOutfit(
        origin: origin,
        sessionCookie: sessionCookie,
        palette: colors,
        badgePath: _asset(colors['--pt-icon']),
        isPersonal: true,
      );
    }
    if (raffle is String && RegExp(r'^[a-z0-9_-]+$').hasMatch(raffle)) {
      final colors = palette('title-anime-palettes', raffle);
      final frame = palette('title-bubble-art', raffle);
      final title = ref.watch(_titles).value?[raffle];
      final displayLevel = [attrs['fl'], attrs['fn'], attrs['fxp'], attrs['fp']]
              .whereType<num>()
              .map((value) => value.toInt())
              .fold<int>(1, (best, value) => value > best ? value : best);
      final badge = switch (raffle) {
        'claude' => '/shiguang/assets/shiguang-sticker.webp',
        'oldfarmer' => '/assets/farm-memorial/carrot-v3.svg',
        'muscle' => '/assets/raffle/muscle-tail-still.webp',
        'chickengun' => '/assets/raffle/bubble-growth-v8/chickengun-badge.webp',
        'whalebuddy' => '/assets/raffle/collection/whalebuddy-badge.webp',
        _ => '/assets/raffle/anime-v6/$raffle-badge.webp',
      };
      final special = switch (raffle) {
        'chickengun' => const {
            '--rt-paper': '#fffdf8',
            '--rt-paper-end': '#f8eadf',
            '--rt-color': '#c28c83',
            '--rt-edge': '#c28c83',
            '--rt-still': '/stickers/heartgif/thumbs/heartgif_013.webp',
          },
        'whalebuddy' => const {
            '--rt-paper': '#f5fbfc',
            '--rt-paper-end': '#d8eef1',
            '--rt-color': '#6ea9b5',
            '--rt-frame': '/assets/raffle/whale-motion/body-still.webp',
          },
        'railcannon' => const {
            '--rt-paper': '#f8f3ec',
            '--rt-paper-end': '#e6d8cc',
            '--rt-color': '#926b59',
            '--rt-still': '/assets/raffle/bubble-reading-v10/cannon.webp',
          },
        _ => const <String, String>{},
      };
      return ChatOutfit(
        origin: origin,
        sessionCookie: sessionCookie,
        raffleId: raffle,
        name: title,
        level: displayLevel > 1 ? displayLevel : null,
        displayLevel: displayLevel,
        palette: {...colors, ...frame, ...special},
        badgePath: badge,
      );
    }
    if (official != null) {
      final entry = ref.watch(_rewards)[official];
      final remote = palette('official-titles', official);
      final colors = remote.isNotEmpty
          ? remote
          : (_officialFallbackPalettes[official] ?? const {});
      if (entry == null && colors.isEmpty) return null;
      return ChatOutfit(
        origin: origin,
        sessionCookie: sessionCookie,
        name: entry?['name'],
        palette: colors,
      );
    }
    return null;
  }

  Widget decorate(
    BuildContext context,
    Widget child, {
    bool title = false,
    bool replyFrame = false,
  }) {
    const units = SkinUnits(Size.zero, 14);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent =
        skinColor(
          palette['--pt-ink'] ?? palette['--ot-edge'] ?? palette['--rt-color'],
          units,
        ) ??
        switch (series) {
          'luck_last' => const Color(0xff8962bc),
          'guess' => const Color(0xffba9656),
          final String key when key.startsWith('rank_') => const Color(
            0xff377cad,
          ),
          _ => const Color(0xffc45867),
        };
    final shadowAccent = skinColor(palette['--ot-accent'], units);
    final paper =
        skinColor(palette['--rt-paper'] ?? palette['--pt-paper'] ?? palette['--ot-soft'], units) ??
        Color.lerp(
          dark ? const Color(0xff1e2024) : const Color(0xfffffdf7),
          accent,
          dark ? .22 : .09,
        )!;
    final ink =
        skinColor(palette['--ot-ink'], units) ??
        (isPersonal
            ? const Color(0xff293b4b)
            : (paper.computeLuminance() > .35
                  ? const Color(0xff293b4b)
                  : const Color(0xfff8f4ee)));
    if (replyFrame) {
      // 严格对齐网页端 official-titles.css (.ot-frame/.rt-frame)、personal.css (.pt-frame) 与 .guess-boost。
      final borderRadius = isPersonal
          ? BorderRadius.circular(11)
          : series != null
          ? BorderRadius.circular(7)
          : (() {
              final rawShape = palette['--ot-shape'] ?? '11px';
              final c = units.edges(rawShape);
              return BorderRadius.only(
                topLeft: Radius.circular(c.top),
                topRight: Radius.circular(c.right),
                bottomRight: Radius.circular(c.bottom),
                bottomLeft: Radius.circular(c.left),
              );
            })();
      return Container(
        padding: const EdgeInsets.fromLTRB(3, 2, 8, 2),
        decoration: BoxDecoration(
          color: paper,
          borderRadius: borderRadius,
          border: Border.all(
            color: accent,
            width: isPersonal || series != null ? 1.0 : 1.5,
          ),
          boxShadow: (!isPersonal && series == null && shadowAccent != null)
              ? [BoxShadow(color: shadowAccent, offset: const Offset(1, 2))]
              : null,
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: ink, fontSize: 12.5, height: 1.25),
          child: child,
        ),
      );
    }
    final frame = title ? null : _asset(palette['--rt-frame']);
    final icon = title ? null : _asset(palette['--pt-icon']);
    final still = title ? null : _asset(palette['--rt-still']);
    final shape =
        palette['--ot-shape'] ??
        (title ? '8px 11px 7px 10px' : '4px 12px 12px 12px');
    final corners = units.edges(shape);
    final paperEnd = skinColor(palette['--rt-paper-end'], units);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          margin: icon == null ? null : const EdgeInsets.only(right: 22),
          padding: title
              ? const EdgeInsets.symmetric(horizontal: 7, vertical: 3)
              : EdgeInsets.symmetric(
                  horizontal: frame == null ? 12 : 18,
                  vertical: 9,
                ),
          decoration: BoxDecoration(
            gradient: paperEnd == null
                ? null
                : LinearGradient(colors: [paper, paperEnd]),
            color: paperEnd == null ? paper : null,
            border: Border.all(color: accent),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(corners.top),
              topRight: Radius.circular(corners.right),
              bottomRight: Radius.circular(corners.bottom),
              bottomLeft: Radius.circular(corners.left),
            ),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              color: ink,
              fontSize: title ? 11 : 14.5,
              height: title ? 1.2 : 1.48,
            ),
            child: child,
          ),
        ),
        if (frame != null)
          Positioned.fill(
            child: IgnorePointer(
              child: SkinBorderArt(
                image: jinhuanCachedProvider(
                  '$origin$frame',
                  headers: jinhuanMediaHeadersFor(
                    '$origin$frame',
                    serverOrigin: origin,
                    sessionCookie: sessionCookie,
                  ),
                ),
                units: units,
                border: SkinBorderImage(
                  frame,
                  palette['--rt-slice'] ?? '35 140 20 140',
                  EdgeInsets.fromLTRB(
                    14,
                    14 *
                        (double.tryParse(palette['--rt-top-ratio'] ?? '') ??
                            .76),
                    14,
                    14 *
                        (double.tryParse(palette['--rt-bottom-ratio'] ?? '') ??
                            .76),
                  ),
                ),
              ),
            ),
          ),
        if (icon != null)
          Positioned(
            right: 0,
            bottom: 0,
            child: outfitArt(
              '$origin$icon',
              origin: origin,
              sessionCookie: sessionCookie,
            ),
          ),
        if (still != null)
          Positioned(
            right: -4,
            bottom: -6,
            child: Image(
              image: jinhuanCachedProvider(
                '$origin$still',
                headers: jinhuanMediaHeadersFor(
                  '$origin$still',
                  serverOrigin: origin,
                  sessionCookie: sessionCookie,
                ),
              ),
              width: 30,
              height: 30,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }
}

Widget outfitArt(String url, {String? origin, String? sessionCookie}) => url.endsWith('.svg')
    ? SvgPicture.network(
        url,
        headers: jinhuanMediaHeadersFor(
          url,
          serverOrigin: origin ?? Uri.parse(url).origin,
          sessionCookie: sessionCookie,
        ),
        width: 24,
        height: 24,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      )
    : Image(
        image: jinhuanCachedProvider(
          url,
          headers: jinhuanMediaHeadersFor(
            url,
            serverOrigin: origin ?? Uri.parse(url).origin,
            sessionCookie: sessionCookie,
          ),
        ),
        width: 24,
        height: 24,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );

class RewardBadge extends StatelessWidget {
  const RewardBadge({
    super.key,
    required this.id,
    required this.origin,
    required this.level,
  });
  final String id;
  final String origin;
  final int level;

  Map<String, String> get _headers => jinhuanMediaHeadersFor(
        origin,
        serverOrigin: origin,
      );

  @override
  Widget build(BuildContext context) {
    const tiles = {
      'guess': 0,
      'luck_king': 1,
      'luck_last': 2,
      'guide': 3,
      'newbie': 4,
      'moyu_god': 5,
      'sese': 6,
      'water': 7,
      'react': 8,
      'night': 9,
      'elder': 17,
      'post_god': 18,
      'post_pro': 19,
      'moyu_pro': 20,
      'guess_pressure': 38,
      'guess_tormentor': 39,
      'guess_firstshot': 40,
      'guess_easy': 41,
      'chunse': 43,
    };
    const boards = [
      'guess',
      'guess_winrate',
      'sender_count',
      'sender_paid',
      'chat_count',
      'chat_early',
      'chat_late',
    ];
    final rank = RegExp(r'^rank_(.+)_(all|day)$').firstMatch(id);
    final tile = rank != null && boards.contains(rank[1])
        ? (rank[2] == 'all' ? 24 : 31) + boards.indexOf(rank[1]!)
        : tiles[id];
    if (!RegExp(r'^[a-z0-9_-]+$').hasMatch(id)) return const SizedBox.shrink();
    final art = tile == null
        ? outfitArt(
            id == 'resource_respect'
                ? '$origin/assets/badges/resource-respect.svg'
                : '$origin/assets/badges/v5/$id.svg',
            origin: origin,
          )
        : ClipRect(
            child: OverflowBox(
              minWidth: 144,
              maxWidth: 144,
              minHeight: 192,
              maxHeight: 192,
              alignment: Alignment((tile % 6) / 2.5 - 1, (tile ~/ 6) / 3.5 - 1),
              child: Image(
            image: jinhuanCachedProvider(
                  '$origin/assets/badges/v4/atlas.webp',
              headers: _headers,
                ),
                fit: BoxFit.fill,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          );
    return Tooltip(
      message: 'Lv.$level',
      child: SizedBox.square(
        dimension: 24,
        child: Stack(
          fit: StackFit.expand,
          children: [
            art,
            Align(
              alignment: Alignment.bottomCenter,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 1,
                children: [
                  for (var i = 0; i < level.clamp(1, 5); i++)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0xffffc34d),
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(dimension: 3),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
