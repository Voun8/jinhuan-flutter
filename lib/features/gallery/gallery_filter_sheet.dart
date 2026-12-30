import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/models/gallery_model.dart';
import '../../data/repositories/gallery_repository.dart';

typedef GalleryFilters = ({
  Set<String> tags,
  bool onlyUnseen,
  String? text,
  GalleryContentMode contentMode,
  GallerySortMode sortMode,
  bool compactGrid,
  bool blurAll,
  String? author,
  Map<String, String> authorNames,
});

class GalleryFilterSheet extends ConsumerStatefulWidget {
  const GalleryFilterSheet({
    super.key,
    required this.tags,
    required this.onlyUnseen,
    required this.text,
    this.sortMode = GallerySortMode.newest,
    this.compactGrid = false,
    this.blurAll = false,
    this.author,
    this.authorNames = const {},
  });

  final Set<String> tags;
  final bool onlyUnseen;
  final String? text;
  final GallerySortMode sortMode;
  final bool compactGrid;
  final bool blurAll;
  final String? author;
  final Map<String, String> authorNames;

  @override
  ConsumerState<GalleryFilterSheet> createState() => _GalleryFilterSheetState();
}

class _GalleryFilterSheetState extends ConsumerState<GalleryFilterSheet> {
  late final _tags = {...widget.tags};
  late bool _onlyUnseen = widget.onlyUnseen;
  late String? _text = widget.text;
  late GalleryContentMode _contentMode;
  late GallerySortMode _sortMode = widget.sortMode;
  late bool _compactGrid = widget.compactGrid;
  late bool _blurAll = widget.blurAll;
  late final Set<String> _authors = {
    if (widget.author != null && widget.author!.trim().isNotEmpty)
      ...widget.author!
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .take(20),
  };
  final Map<String, String> _authorNames = {};
  late Future<List<String>> _catalog;
  String _query = '';
  int _authorSeq = 0;
  List<Map<String, dynamic>> _authorOptions = const [];

  @override
  void initState() {
    super.initState();
    _authorNames.addAll(widget.authorNames);
    _contentMode = ref.read(appPreferencesProvider).galleryContentMode;
    _catalog = _getTags();
  }

  Future<List<String>> _getTags() => ref
      .read(jinhuanApiClientProvider)
      .getGalleryTags(nsfw: _contentMode.nsfw);

  void _reset() {
    Navigator.of(context).pop<GalleryFilters>((
      tags: <String>{},
      onlyUnseen: false,
      text: null,
      contentMode: _contentMode,
      sortMode: GallerySortMode.newest,
      compactGrid: false,
      blurAll: false,
      author: null,
      authorNames: const {},
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
              child: Row(
                children: [
                  Text(
                    '筛选与浏览',
                    style: TextStyle(
                      color: p.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      CupertinoIcons.xmark_circle_fill,
                      color: p.text3.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.line),
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    sliver: SliverList.list(
                      children: [
                        _FilterRow(
                          label: '排序',
                          child: _OptionGroup<GallerySortMode>(
                            value: _sortMode,
                            values: const [
                              GallerySortMode.newest,
                              GallerySortMode.hot,
                              GallerySortMode.featured,
                            ],
                            labels: const ['最新', '热门', '最早'],
                            onChanged: (value) =>
                                setState(() => _sortMode = value),
                          ),
                        ),
                        _FilterRow(
                          label: '范围',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _CheckOption(
                                label: '只看没看过的',
                                value: _onlyUnseen,
                                onChanged: (value) =>
                                    setState(() => _onlyUnseen = value),
                              ),
                              _CheckOption(
                                label: '只看精华',
                                value: _sortMode == GallerySortMode.featured,
                                onChanged: (value) => setState(() {
                                  if (value) {
                                    _sortMode = GallerySortMode.featured;
                                  } else if (_sortMode ==
                                      GallerySortMode.featured) {
                                    _sortMode = GallerySortMode.newest;
                                  }
                                }),
                              ),
                            ],
                          ),
                        ),
                        _FilterRow(
                          label: '内容显示',
                          child: _OptionGroup<GalleryContentMode>(
                            value: _contentMode,
                            values: GalleryContentMode.values,
                            labels: [
                              for (final mode in GalleryContentMode.values)
                                mode.label,
                            ],
                            onChanged: (value) => setState(() {
                              final before = _contentMode.nsfw;
                              _contentMode = value;
                              if (before != value.nsfw) _catalog = _getTags();
                            }),
                          ),
                        ),
                        _FilterRow(
                          label: '文字帖',
                          child: _OptionGroup<String?>(
                            value: _text,
                            values: const [null, 'only', '0'],
                            labels: const ['都看', '只看文字帖', '不看文字帖'],
                            onChanged: (value) => setState(() => _text = value),
                          ),
                        ),
                        _FilterRow(
                          label: '发图人',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_authors.isNotEmpty) ...[
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final username in _authors)
                                      InputChip(
                                        label: Text(
                                          _authorNames[username] ?? username,
                                        ),
                                        onDeleted: () => setState(
                                          () => _authors.remove(username),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                              ],
                              TextField(
                                decoration: InputDecoration(
                                  hintText: _authors.length >= 20
                                      ? '最多选择 20 位发图人'
                                      : '搜索并添加发图人',
                                  prefixIcon: const Icon(
                                    CupertinoIcons.person_2,
                                  ),
                                ),
                                onChanged: (value) async {
                                  final seq = ++_authorSeq;
                                  final q = value.trim();
                                  if (q.isEmpty) {
                                    setState(() => _authorOptions = const []);
                                    return;
                                  }
                                  try {
                                    final result = await ref
                                        .read(jinhuanApiClientProvider)
                                        .getGalleryAuthors(
                                          query: q,
                                          nsfw: _contentMode.nsfw,
                                        );
                                    if (mounted && seq == _authorSeq) {
                                      setState(
                                        () => _authorOptions = result
                                            .take(20)
                                            .toList(),
                                      );
                                    }
                                  } catch (_) {
                                    if (mounted && seq == _authorSeq) {
                                      setState(() => _authorOptions = const []);
                                    }
                                  }
                                },
                              ),
                              for (final option in _authorOptions)
                                Builder(
                                  builder: (_) {
                                    final username =
                                        option['username']?.toString() ?? '';
                                    final name =
                                        option['name']?.toString() ?? username;
                                    final picked = _authors.contains(username);
                                    return ListTile(
                                      dense: true,
                                      title: Text(name),
                                      subtitle: Text('@$username'),
                                      trailing: Icon(
                                        picked
                                            ? CupertinoIcons
                                                  .checkmark_circle_fill
                                            : CupertinoIcons.add_circled,
                                        size: 18,
                                        color: picked ? p.primary : p.text3,
                                      ),
                                      onTap: username.isEmpty
                                          ? null
                                          : () => setState(() {
                                              if (picked) {
                                                _authors.remove(username);
                                              } else if (_authors.length < 20) {
                                                _authors.add(username);
                                                _authorNames[username] = name;
                                              }
                                            }),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                        _FilterRow(
                          label: '一键模糊',
                          child: _CheckOption(
                            label: '所有图先模糊',
                            value: _blurAll,
                            onChanged: (value) =>
                                setState(() => _blurAll = value),
                          ),
                        ),
                        _FilterRow(
                          label: '列数',
                          child: _OptionGroup<bool>(
                            value: _compactGrid,
                            values: const [false, true],
                            labels: const ['单列', '双列'],
                            onChanged: (value) =>
                                setState(() => _compactGrid = value),
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          decoration: InputDecoration(
                            labelText: '搜索标签',
                            prefixIcon: const Icon(CupertinoIcons.search),
                            filled: true,
                            fillColor: p.surface2.withValues(alpha: 0.62),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: (value) => setState(() {
                            _query = value
                                .trim()
                                .replaceFirst(RegExp(r'^#'), '')
                                .toLowerCase();
                          }),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                  FutureBuilder<List<String>>(
                    future: _catalog,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.all(28),
                            child: Center(
                              child: JinhuanLoading(
                                size: JinhuanLoadingSize.sm,
                              ),
                            ),
                          ),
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
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: Text('没有匹配的标签')),
                          ),
                        );
                      }
                      return SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.builder(
                          itemCount: tags.length,
                          itemBuilder: (context, index) {
                            final tag = tags[index];
                            return CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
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
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _reset,
                        child: const Text('重置'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () =>
                            Navigator.of(context).pop<GalleryFilters>((
                              tags: _tags,
                              onlyUnseen: _onlyUnseen,
                              text: _text,
                              contentMode: _contentMode,
                              sortMode: _sortMode,
                              compactGrid: _compactGrid,
                              blurAll: _blurAll,
                              author: _authors.isEmpty
                                  ? null
                                  : _authors.join(','),
                              authorNames: _authorNames,
                            )),
                        child: const Text('应用筛选'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 68,
            child: Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _OptionGroup<T> extends StatelessWidget {
  const _OptionGroup({
    required this.value,
    required this.values,
    required this.labels,
    required this.onChanged,
  });

  final T value;
  final List<T> values;
  final List<String> labels;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < values.length; i++)
          ChoiceChip(
            label: Text(labels[i]),
            selected: values[i] == value,
            showCheckmark: false,
            onSelected: (_) => onChanged(values[i]),
          ),
      ],
    );
  }
}

class _CheckOption extends StatelessWidget {
  const _CheckOption({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: value,
              onChanged: (next) => onChanged(next ?? false),
            ),
            Text(label),
          ],
        ),
      ),
    );
  }
}
