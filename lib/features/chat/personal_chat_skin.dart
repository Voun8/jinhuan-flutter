import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import 'chat_skin_border_image.dart';
import 'chat_skin_values.dart';

final personalSkinArtProvider = FutureProvider((ref) async {
  final css = await ref.watch(jinhuanApiClientProvider).getPersonalSkinArt();
  return {
    for (final rule in _artRule.allMatches(css))
      if (_titleY.firstMatch(rule[2]!) case final Match offset)
        rule[1]!: double.parse(offset[1]!) / 100,
  };
});

final _artRule = RegExp(r'\.pt-(pv2-p\d{3}-(?:doodle|ssr))\s*\{([^}]+)\}');
final _titleY = RegExp(r'--pv-title-y\s*:\s*(\d+(?:\.\d+)?)%');

class PersonalChatSkin {
  const PersonalChatSkin({
    required this.id,
    required this.origin,
    required this.titleY,
    this.sessionCookie,
  });

  final String id;
  final String origin;
  final double titleY;
  final String? sessionCookie;

  static const _ink = Color(0xff304052);
  static final _id = RegExp(r'^pv2-p\d{3}-(?:doodle|ssr)$');

  static bool supports(String? id) => id != null && _id.hasMatch(id);

  ImageProvider _asset(String role) {
    final url = '$origin/assets/personal-v2/$id-$role.webp';
    return jinhuanCachedProvider(
      url,
      headers: jinhuanMediaHeadersFor(
        url,
        serverOrigin: origin,
        sessionCookie: sessionCookie,
      ),
    );
  }

  Future<void> precache(BuildContext context, Set<String> roles) async {
    await Future.wait([
      for (final role in roles)
        precacheImage(_asset(role), context, onError: (_, _) {}),
    ]);
  }

  Widget _art(String role, BoxFit fit) => Image(
    image: _asset(role),
    fit: fit,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );

  Widget title(BuildContext context, String label) {
    final narrow = MediaQuery.sizeOf(context).width <= 600;
    final height = narrow ? 24.0 : 26.0;
    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(child: _art('title', BoxFit.fill)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Transform.translate(
              offset: Offset(0, (titleY - .5) * height),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _ink,
                  fontSize: narrow ? 10.5 : 11,
                  fontWeight: FontWeight.w600,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget badge() =>
      SizedBox.square(dimension: 24, child: _art('badge', BoxFit.contain));

  Widget bubble(double width, Widget child) => Builder(
    builder: (context) {
      final viewport = MediaQuery.sizeOf(context);
      final narrow = viewport.width <= 600;
      final edge = EdgeInsets.symmetric(
        horizontal: narrow ? 12 : 14,
        vertical: 8,
      );
      final spriteWidth = narrow ? 24.0 : 28.0;
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned.fill(
                    child: SkinBorderArt(
                      image: _asset('frame'),
                      border: SkinBorderImage(
                        '',
                        '30% 18% 30% 18%',
                        edge,
                        fill: true,
                      ),
                      units: SkinUnits(viewport, 14.5),
                    ),
                  ),
                  Padding(
                    padding:
                        edge +
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 14.5,
                        height: 1.5,
                      ),
                      child: child,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: spriteWidth,
              height: spriteWidth + 4,
              child: _art('character', BoxFit.contain),
            ),
          ],
        ),
      );
    },
  );
}
