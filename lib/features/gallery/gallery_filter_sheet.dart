import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../../data/models/gallery_model.dart';

typedef GalleryFilters = ({
  Set<String> tags,
  bool onlyUnseen,
  String? text,
  GalleryContentMode contentMode,
});

class GalleryFilterSheet extends ConsumerStatefulWidget {
  const GalleryFilterSheet({
    super.key,
    required this.tags,
    required this.onlyUnseen,
    required this.text,
  });

  final Set<String> tags;
  final bool onlyUnseen;
  final String? text;

  @override
  ConsumerState<GalleryFilterSheet> createState() => _GalleryFilterSheetState();
}

class _GalleryFilterSheetState extends ConsumerState<GalleryFilterSheet> {
  late final _tags = {...widget.tags};
  late bool _onlyUnseen = widget.onlyUnseen;
  late String? _text = widget.text;
  late GalleryContentMode _contentMode;
  late Future<List<String>> _catalog;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _contentMode = ref.read(appPreferencesProvider).galleryContentMode;
    _catalog = _getTags();
  }

  Future<List<String>> _getTags() => ref
      .read(jinhuanApiClientProvider)
      .getGalleryTags(nsfw: _contentMode.nsfw);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.88,
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      children: [
                        const ListTile(title: Text('筛选图廊')),
                        SwitchListTile(
                          value: _onlyUnseen,
                          title: const Text('只看未看'),
                          onChanged: (value) =>
                              setState(() => _onlyUnseen = value),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final (value, label) in [
                                    (null, '全部帖子'),
                                    ('0', '不看文字帖'),
                                    ('only', '只看文字帖'),
                                  ])
                                    ChoiceChip(
                                      label: Text(label),
                                      selected: _text == value,
                                      onSelected: (_) =>
                                          setState(() => _text = value),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '内容显示',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final mode in GalleryContentMode.values)
                                    ChoiceChip(
                                      label: Text(mode.label),
                                      selected: mode == _contentMode,
                                      showCheckmark: false,
                                      onSelected: (_) => setState(() {
                                        final before = _contentMode.nsfw;
                                        _contentMode = mode;
                                        if (before != mode.nsfw) {
                                          _catalog = _getTags();
                                        }
                                      }),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                decoration: const InputDecoration(
                                  labelText: '搜索标签',
                                ),
                                onChanged: (value) => setState(
                                  () => _query = value
                                      .trim()
                                      .replaceFirst(RegExp(r'^#'), '')
                                      .toLowerCase(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  FutureBuilder<List<String>>(
                    future: _catalog,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const SliverToBoxAdapter(
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.hasError) {
                        return SliverToBoxAdapter(
                          child: Center(
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => _catalog = _getTags()),
                              child: const Text('标签加载失败，重试'),
                            ),
                          ),
                        );
                      }
                      final tags = {...widget.tags, ...snapshot.data!}
                          .where((tag) => tag.toLowerCase().contains(_query))
                          .toList();
                      if (tags.isEmpty) {
                        return const SliverToBoxAdapter(
                          child: Center(child: Text('没有匹配的标签')),
                        );
                      }
                      return SliverList.builder(
                        itemCount: tags.length,
                        itemBuilder: (context, index) {
                          final tag = tags[index];
                          return CheckboxListTile(
                            title: Text('#$tag'),
                            value: _tags.contains(tag),
                            onChanged: (checked) => setState(() {
                              if (checked == true) {
                                _tags.add(tag);
                              } else {
                                _tags.remove(tag);
                              }
                            }),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop<GalleryFilters>(context, (
                      tags: <String>{},
                      onlyUnseen: false,
                      text: null,
                      contentMode: _contentMode,
                    )),
                    child: const Text('清空筛选'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop<GalleryFilters>(context, (
                      tags: _tags,
                      onlyUnseen: _onlyUnseen,
                      text: _text,
                      contentMode: _contentMode,
                    )),
                    child: const Text('应用'),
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
