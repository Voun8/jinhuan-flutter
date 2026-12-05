import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../data/models/chat_model.dart';
import '../../data/repositories/chat_repository.dart';
import 'draw_data.dart';
import 'draw_dialog.dart';
import 'draw_widgets.dart';

class DrawCardScreen extends ConsumerWidget {
  const DrawCardScreen({super.key, required this.id});

  final String id;

  static Future<void> open(BuildContext context, String id) =>
      showDrawDialog<void>(
        context,
        label: '卡牌详情',
        backgroundColor: const Color(0xfff7f4ec),
        builder: (_) => DrawCardScreen(id: id),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) => Theme(
    data: JinhuanTheme.light,
    child: Scaffold(
      backgroundColor: const Color(0xfff7f4ec),
      appBar: AppBar(
        backgroundColor: const Color(0xfff7f4ec),
        surfaceTintColor: Colors.transparent,
        title: const Text('卡牌详情'),
      ),
      body: SafeArea(
        top: false,
        child: DrawRemote(
          value: ref.watch(drawCardProvider(id)),
          retry: () => ref.invalidate(drawCardProvider(id)),
          builder: (data) {
            final card = DrawCard(data.object('card'));
            final holder = data.object('holder');
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                DrawCardDetails(card: card),
                if (holder.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Center(child: Text('持有者 ${holder.text('name')}')),
                  const SizedBox(height: 12),
                  _DrawCardActions(card: card),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}

class DrawCardDetails extends ConsumerWidget {
  const DrawCardDetails({super.key, required this.card});

  final DrawCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = drawStrings(
      ref.watch(drawCatalogProvider).value?['stat_names'],
    );
    final stats = drawInts(card.json['stats']);
    final quote = card.json.text('quote');
    final blurb = card.json.text('blurb');
    const statLabels = ['体魄', '心智', '快乐', '名望', '运气', '容貌'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: DrawCardFace(card: card),
          ),
        ),
        if (quote.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Text(
              '「$quote」',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        if (blurb.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(blurb)),
        if (stats.isNotEmpty) ...[
          const DrawHeading('卡牌属性'),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final (index, stat) in stats.indexed)
                if (index < names.length || index < statLabels.length)
                  Chip(
                    label: Text(
                      '${index < names.length ? names[index] : statLabels[index]} $stat',
                    ),
                  ),
            ],
          ),
        ],
        if (card.talents.isNotEmpty) ...[
          const DrawHeading('天赋'),
          for (final talent in card.talents)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(talent.text('name')),
              subtitle: Text(talent.text('desc')),
              trailing: Text(talent.text('rarity')),
            ),
        ],
      ],
    );
  }
}

class _DrawCardActions extends ConsumerStatefulWidget {
  const _DrawCardActions({required this.card});

  final DrawCard card;

  @override
  ConsumerState<_DrawCardActions> createState() => _DrawCardActionsState();
}

class _DrawCardActionsState extends ConsumerState<_DrawCardActions> {
  bool _busy = false;

  Future<void> _favorite() async {
    if (_busy) return;
    setState(() => _busy = true);
    final card = widget.card;
    try {
      await ref
          .read(jinhuanApiClientProvider)
          .setDrawCardFavorite(card.id, !card.favorite);
      if (!mounted) return;
      ref.invalidate(drawCardProvider(card.id));
      ref.invalidate(drawCollectionProvider);
    } on Object catch (error) {
      if (mounted) drawMessage(context, drawError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final api = ref.read(jinhuanApiClientProvider);
    try {
      final listing = await api.getChatGroups();
      if (!mounted || !identical(api, ref.read(jinhuanApiClientProvider))) {
        return;
      }
      if (listing.groups.isEmpty) {
        drawMessage(context, '你还没有加入群聊');
        return;
      }
      final group = await showCupertinoModalPopup<ChatGroup>(
        context: context,
        useRootNavigator: true,
        builder: (sheetCtx) => CupertinoActionSheet(
          title: const Text('晒卡到群聊'),
          actions: [
            for (final group in listing.groups)
              CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(sheetCtx, group),
                child: Text(group.name),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(sheetCtx),
            child: const Text('取消'),
          ),
        ),
      );
      if (group == null ||
          !mounted ||
          !identical(api, ref.read(jinhuanApiClientProvider))) {
        return;
      }
      final sent = await ref
          .read(chatProvider.notifier)
          .sendGroupMessage(group.id, widget.card.shareBody());
      if (!mounted) return;
      drawMessage(
        context,
        sent == null ? '晒卡发送失败，请检查群聊权限' : '已晒卡到「${group.name}」',
      );
    } on Object catch (error) {
      if (mounted) drawMessage(context, drawError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 12,
    children: [
      OutlinedButton(
        onPressed: _busy ? null : _favorite,
        child: Text(widget.card.favorite ? '取消收藏' : '收藏卡牌'),
      ),
      FilledButton(onPressed: _busy ? null : _share, child: const Text('晒卡')),
    ],
  );
}

class DrawCollectionTab extends ConsumerStatefulWidget {
  const DrawCollectionTab({super.key, required this.catalog});

  final DrawJson catalog;

  @override
  ConsumerState<DrawCollectionTab> createState() => _DrawCollectionTabState();
}

class _DrawCollectionTabState extends ConsumerState<DrawCollectionTab> {
  String _theme = '';
  String _rarity = '';
  bool _favorite = false;

  @override
  Widget build(BuildContext context) {
    final provider = drawCollectionProvider((
      theme: _theme.isEmpty ? null : _theme,
      rarity: _rarity.isEmpty ? null : _rarity,
      favorite: _favorite,
    ));
    final themes = widget.catalog.rows('themes');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            children: [
              DropdownButton<String>(
                value: themes.any((theme) => theme.text('key') == _theme)
                    ? _theme
                    : '',
                items: [
                  const DropdownMenuItem(value: '', child: Text('全部主题')),
                  for (final theme in themes)
                    DropdownMenuItem(
                      value: theme.text('key'),
                      child: Text(theme.text('name')),
                    ),
                ],
                onChanged: (value) => setState(() => _theme = value ?? ''),
              ),
              DropdownButton<String>(
                value: _rarity,
                items: [
                  const DropdownMenuItem(value: '', child: Text('全部稀有度')),
                  for (final rarity in drawStrings(widget.catalog['rarities']))
                    DropdownMenuItem(value: rarity, child: Text(rarity)),
                ],
                onChanged: (value) => setState(() => _rarity = value ?? ''),
              ),
              FilterChip(
                label: const Text('只看收藏'),
                selected: _favorite,
                onSelected: (value) => setState(() => _favorite = value),
              ),
            ],
          ),
        ),
        Expanded(
          child: DrawRemote(
            value: ref.watch(provider),
            retry: () => ref.invalidate(provider),
            builder: (data) {
              final cards = data.rows('cards');
              if (cards.isEmpty) return const Center(child: Text('没有符合条件的卡牌'));
              final binder = data.rows('binder');
              return RefreshIndicator(
                onRefresh: () => ref.refresh(provider.future),
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: Text(
                          '图鉴收录 ${binder.length} 种 · 当前显示 ${cards.length} 张',
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 200,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: .72,
                            ),
                        itemCount: cards.length,
                        itemBuilder: (context, index) {
                          final card = DrawCard(cards[index]);
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => DrawCardScreen.open(context, card.id),
                            child: DrawCardFace(card: card, compact: true),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
