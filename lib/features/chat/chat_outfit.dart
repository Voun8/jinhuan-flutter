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

class ChatOutfit {
  const ChatOutfit({
    required this.origin,
    this.name,
    this.level,
    this.palette = const {},
    this.badgePath,
    this.series,
  });
  final String origin;
  final String? name;
  final int? level;
  final String? badgePath;
  final String? series;
  final Map<String, String> palette;

  static ChatOutfit? resolve(WidgetRef ref, UserDeco deco) {
    final attrs = deco.attributes;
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
    Map<String, String> palette(String file, String id) =>
        ref.watch(_palettes(file)).value?[id] ?? const {};
    if (growth is String) {
      final entry = ref.watch(_rewards)[growth];
      if (entry != null) {
        return ChatOutfit(
          origin: origin,
          name: entry['name'],
          level: entry['level'],
          series: entry['series'] ?? 'guess',
        );
      }
    }
    if (personal != null) {
      if (personal.startsWith('pv2-')) return null;
      final colors = palette('personal-palettes', personal);
      return ChatOutfit(
        origin: origin,
        palette: colors,
        badgePath: _asset(colors['--pt-icon']),
      );
    }
    if (raffle is String && RegExp(r'^[a-z0-9_-]+$').hasMatch(raffle)) {
      final colors = palette('title-anime-palettes', raffle);
      final frame = palette('title-bubble-art', raffle);
      final title = ref.watch(_titles).value?[raffle];
      final level = (attrs['fn'] as num?)?.toInt() ?? 1;
      final badge = switch (raffle) {
        'claude' => '/shiguang/assets/shiguang-sticker.webp',
        'oldfarmer' => '/assets/farm-memorial/carrot-v3.svg',
        'muscle' => '/assets/raffle/muscle-tail-still.webp',
        'chickengun' => '/assets/raffle/bubble-growth-v8/chickengun-badge.webp',
        'whalebuddy' => '/assets/raffle/collection/whalebuddy-badge.webp',
        _ => '/assets/raffle/anime-v6/$raffle-badge.webp',
      };
      return ChatOutfit(
        origin: origin,
        name: title,
        level: level > 1 ? level : null,
        palette: {...colors, ...frame},
        badgePath: badge,
      );
    }
    if (official != null) {
      final entry = ref.watch(_rewards)[official];
      final colors = palette('official-titles', official);
      if (entry == null && colors.isEmpty) return null;
      return ChatOutfit(origin: origin, name: entry?['name'], palette: colors);
    }
    return null;
  }

  Widget decorate(BuildContext context, Widget child, {bool title = false}) {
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
    final paper =
        skinColor(palette['--pt-paper'] ?? palette['--ot-soft'], units) ??
        Color.lerp(
          dark ? const Color(0xff1e2024) : const Color(0xfffffdf7),
          accent,
          dark ? .22 : .09,
        )!;
    final ink =
        skinColor(palette['--ot-ink'], units) ??
        (paper.computeLuminance() > .35
            ? const Color(0xff293b4b)
            : const Color(0xfff8f4ee));
    final frame = title ? null : _asset(palette['--rt-frame']);
    final icon = title ? null : _asset(palette['--pt-icon']);
    final shape =
        palette['--ot-shape'] ??
        (title ? '8px 11px 7px 10px' : '4px 12px 12px 12px');
    final corners = units.edges(shape);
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
            color: paper,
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
                image: jinhuanCachedProvider('$origin$frame'),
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
          Positioned(right: 0, bottom: 0, child: outfitArt('$origin$icon')),
      ],
    );
  }
}

Widget outfitArt(String url) => url.endsWith('.svg')
    ? SvgPicture.network(
        url,
        width: 24,
        height: 24,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      )
    : Image(
        image: jinhuanCachedProvider(url),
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
