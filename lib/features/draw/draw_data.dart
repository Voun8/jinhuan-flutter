import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';

typedef DrawJson = Map<String, dynamic>;
typedef DrawFilter = ({String? theme, String? rarity, bool favorite});

DrawJson drawObject(Object? value) =>
    value is DrawJson ? value : const <String, dynamic>{};

List<DrawJson> drawRows(Object? value) =>
    value is List ? value.whereType<DrawJson>().toList() : const [];

List<String> drawStrings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

List<int> drawInts(Object? value) =>
    value is List ? value.whereType<int>().toList() : const [];

extension DrawFields on DrawJson {
  String text(String key) => (this[key] as String?) ?? '';
  int number(String key) => (this[key] as num?)?.toInt() ?? 0;
  DrawJson object(String key) => drawObject(this[key]);
  List<DrawJson> rows(String key) => drawRows(this[key]);
}

extension type DrawPack(DrawJson json) {
  String get id => json.text('id');
  String get name => json.text('name');
  int? get price => (json['price'] as num?)?.toInt();
  int get count => json.number('count');
  String get guarantee => json.text('guarantee');
  List<String> get colors => drawStrings(json['colors']);
  bool get isBasic => id == 'mix-basic';
}

extension type DrawCard(DrawJson json) {
  String get id => json.text('id');
  String get name => json.text('name');
  String get rarity => json.text('rarity');
  int get score => (json['score'] as num?)?.round() ?? 0;
  bool get favorite => json['favorite'] == true;
  List<DrawJson> get talents => json.rows('talents');

  String shareBody() {
    String line(String value, int max) {
      final text = value.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
      if (text.length <= max) return text;
      final end = text.codeUnitAt(max - 1);
      return text.substring(0, end >= 0xd800 && end <= 0xdbff ? max - 1 : max);
    }

    final form = json.text('form_label');
    final theme = json.text('theme');
    final era = json.text('era');
    final themeName = json.text('theme_name');
    final talentNames = line(
      talents.map((t) => "[${t.text('rarity')}]${t.text('name')}").join(' · '),
      200,
    );
    return [
      '[draw-card:v1:$id:$rarity:$theme:$score]',
      line(form.isEmpty ? name : '$name · $form', 120),
      line(
        [
          themeName.isEmpty ? theme : themeName,
          if (era.isNotEmpty) era,
        ].join(' · '),
        140,
      ),
      talentNames.isEmpty ? '抽一下典藏' : talentNames,
    ].join('\n');
  }
}

final drawCatalogProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(jinhuanApiClientProvider).getDrawCatalog(),
);
final drawHomeProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(jinhuanApiClientProvider).getDrawHome(),
);
final drawMarketProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(jinhuanApiClientProvider).getDrawMarket(),
);
final drawCollectionProvider = FutureProvider.autoDispose
    .family<DrawJson, DrawFilter>(
      (ref, filter) => ref
          .watch(jinhuanApiClientProvider)
          .getDrawCollection(
            theme: filter.theme,
            rarity: filter.rarity,
            favorite: filter.favorite,
          ),
    );
final drawCardProvider = FutureProvider.autoDispose.family<DrawJson, String>(
  (ref, id) => ref.watch(jinhuanApiClientProvider).getDrawCard(id),
  retry: (_, _) => null,
);
final drawLeaderboardProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(jinhuanApiClientProvider).getDrawLeaderboard(),
);

String drawError(Object error) =>
    error is JinhuanApiException ? error.message : '「抽一下」暂时无法加载，请重试';

typedef DrawMutation = Future<bool> Function(
  Future<Object?> Function() action, {
  String? success,
});
