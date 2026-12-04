import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/session_repository.dart';
import '../profile/auth_sheet.dart';
import 'draw_cards.dart';
import 'draw_data.dart';
import 'draw_dialog.dart';
import 'draw_market.dart';
import 'draw_reveal.dart';
import 'draw_widgets.dart';

class DrawScreen extends ConsumerWidget {
  const DrawScreen({super.key, this.cardId});

  final String? cardId;

  static Future<void> open(BuildContext context, {String? cardId}) =>
      showDrawDialog<void>(context, builder: (_) => DrawScreen(cardId: cardId));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(
      sessionProvider.select(
        (state) => state.isLoggedIn ? state.currentUser.id : null,
      ),
    );
    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('抽一下')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('登录后可抽卡、购买卡包和查看图鉴'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => showJinhuanAuthSheet(context),
                child: const Text('登录'),
              ),
            ],
          ),
        ),
      );
    }

    final api = ref.watch(jinhuanApiClientProvider);
    final accountKey = ValueKey((account, api));
    if (cardId case final id?) return DrawCardScreen(key: accountKey, id: id);
    return _DrawWorkspace(key: accountKey);
  }
}

enum _DrawSection {
  open('开包'),
  market('集市'),
  collection('图鉴'),
  leaderboard('榜单');

  const _DrawSection(this.label);
  final String label;
}

typedef _DrawAttempt = ({DrawPack pack, String id, bool useFree});

class _DrawWorkspace extends ConsumerStatefulWidget {
  const _DrawWorkspace({super.key});

  @override
  ConsumerState<_DrawWorkspace> createState() => _DrawWorkspaceState();
}

class _DrawWorkspaceState extends ConsumerState<_DrawWorkspace> {
  _DrawSection _section = _DrawSection.open;
  String? _selectedPack;
  bool _busy = false;
  _DrawAttempt? _pending;

  bool _ambiguous(Object error) {
    final status = error is JinhuanApiException ? error.statusCode : null;
    return status == null || status == 408 || status >= 500;
  }

  void _refreshDraw({bool wallet = false}) {
    ref.invalidate(drawHomeProvider);
    ref.invalidate(drawMarketProvider);
    ref.invalidate(drawCollectionProvider);
    ref.invalidate(drawLeaderboardProvider);
    if (wallet) {
      unawaited(ref.read(sessionProvider.notifier).refreshWalletBalance());
    }
  }

  Future<bool> _mutate(
    Future<Object?> Function() action, {
    String? success,
  }) async {
    if (_busy || _pending != null) return false;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return false;
      _refreshDraw(wallet: true);
      if (success != null) drawMessage(context, success);
      return true;
    } on Object catch (error) {
      if (!mounted) return false;
      _refreshDraw(wallet: _ambiguous(error));
      drawMessage(
        context,
        _ambiguous(error) ? '操作结果待确认。请核对余额和背包后再试。' : drawError(error),
      );
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPack(
    DrawPack pack, {
    required bool hasFree,
    required bool havePack,
  }) async {
    if (_busy) return;
    var attempt = _pending;
    if (attempt == null) {
      final price = pack.price;
      if (price == null || price < 0) return;
      if (price > 0) {
        final resource = hasFree
            ? '优先使用免费次数。'
            : (havePack ? '优先使用背包里的卡包。' : '');
        final confirmed = await confirmDrawSpend(
          context,
          '打开「${pack.name}」',
          resource.isEmpty
              ? '当前卡包标价 $price D 币，确认后由服务端结算。'
              : '$resource如果次数或库存已用完，服务端将按卡包标价结算（当前 $price D 币）。',
        );
        if (!confirmed || !mounted || _busy) return;
      }
      attempt = (
        pack: pack,
        id: JinhuanApiClient.newRequestId(),
        useFree: pack.isBasic,
      );
    }

    setState(() {
      _busy = true;
      _pending = attempt;
    });
    try {
      final result = await ref
          .read(jinhuanApiClientProvider)
          .openDrawPack(
            packId: attempt.pack.id,
            requestId: attempt.id,
            useFree: attempt.useFree,
          );
      if (!mounted) return;
      final cards = result.rows('cards').map(DrawCard.new).toList();
      if (cards.isEmpty) throw const FormatException('Missing opened cards');
      setState(() {
        _pending = null;
        _busy = false;
      });
      _refreshDraw(wallet: true);
      await DrawRevealDialog.open(
        context,
        cards: cards,
        title: attempt.pack.name,
      );
    } on Object catch (error) {
      if (!mounted) return;
      if (!_ambiguous(error)) {
        setState(() => _pending = null);
        _refreshDraw();
        drawMessage(context, drawError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _redeemGift() async {
    var code = '';
    final entered = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('兑换礼物码'),
        content: TextField(
          autofocus: true,
          maxLength: 64,
          decoration: const InputDecoration(hintText: '输入礼物码'),
          onChanged: (value) => code = value.trim(),
          onSubmitted: (_) => Navigator.pop(context, code),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, code),
            child: const Text('兑换'),
          ),
        ],
      ),
    );
    if (entered == null || entered.isEmpty || !mounted) return;
    DrawCard? card;
    final api = ref.read(jinhuanApiClientProvider);
    final ok = await _mutate(() async {
      final data = await api.redeemDrawGift(entered);
      card = DrawCard(data.object('card'));
      return data;
    });
    if (ok && mounted && card != null && card!.id.isNotEmpty) {
      DrawCardScreen.open(context, card!.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(drawCatalogProvider);
    final home = _section == _DrawSection.open
        ? ref.watch(drawHomeProvider)
        : null;
    return PopScope<void>(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('抽一下'),
          actions: [
            TextButton(
              onPressed: _busy || _pending != null ? null : _redeemGift,
              child: const Text('礼物码'),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 630),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: LiquidGlassSegmentedControl<_DrawSection>(
                      selected: _section,
                      onChanged: (value) {
                        if (!_busy) setState(() => _section = value);
                      },
                      segments: [
                        for (final section in _DrawSection.values)
                          LiquidGlassSegment(
                            value: section,
                            label: section.label,
                          ),
                      ],
                    ),
                  ),
                  if (_busy) const LinearProgressIndicator(),
                  Expanded(
                    child: switch (_section) {
                      _DrawSection.open => DrawRemote(
                        value: catalog,
                        retry: () => ref.invalidate(drawCatalogProvider),
                        builder: (data) => DrawRemote(
                          value: home!,
                          retry: () => ref.invalidate(drawHomeProvider),
                          builder: (player) => _buildHome(data, player),
                        ),
                      ),
                      _DrawSection.market => DrawMarketTab(
                        busy: _busy || _pending != null,
                        mutate: _mutate,
                      ),
                      _DrawSection.collection => DrawRemote(
                        value: catalog,
                        retry: () => ref.invalidate(drawCatalogProvider),
                        builder: (data) => DrawCollectionTab(catalog: data),
                      ),
                      _DrawSection.leaderboard => const DrawLeaderboardTab(),
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHome(DrawJson catalog, DrawJson home) {
    final player = home.object('player');
    final inventory = home.object('inventory');
    final packs = [
      ...catalog.rows('packs').map(DrawPack.new),
      ...catalog.rows('custom_packs').map(DrawPack.new),
    ];
    if (packs.isEmpty) return const Center(child: Text('暂无可开的卡包'));

    final pack =
        _pending?.pack ??
        packs.where((pack) => pack.id == _selectedPack).firstOrNull ??
        packs.first;
    final freePacks = player.number('free_packs');
    final balance = player.number('balance');
    final useFree = pack.isBasic && freePacks > 0;
    final owned = inventory.number(pack.id);
    final price = pack.price;
    final openLabel = _pending != null
        ? '重试开包'
        : useFree
        ? '免费开包'
        : owned > 0
        ? '打开背包卡包'
        : '开包 · ${price ?? '—'} D 币';
    final available =
        _pending != null ||
        (price != null &&
            price >= 0 &&
            (useFree || owned > 0 || balance >= price));
    final recent = home.rows('recent');
    final levels = drawInts(player['claimable_milestones']);
    final api = ref.read(jinhuanApiClientProvider);
    final colors = context.jinhuan;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(drawHomeProvider.future),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Lv ${player.number('level')} · $balance D 币'),
                  ),
                  Text('免费包 $freePacks'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButton<String>(
            isExpanded: true,
            value: packs.any((p) => p.id == pack.id) ? pack.id : null,
            onChanged: _busy || _pending != null
                ? null
                : (id) => setState(() => _selectedPack = id),
            items: [
              for (final item in packs)
                DropdownMenuItem(
                  value: item.id,
                  child: Text(
                    inventory.number(item.id) > 0
                        ? '${item.name} ×${inventory.number(item.id)}'
                        : item.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Center(child: DrawPackCover(pack: pack)),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy || !available
                ? null
                : () => _openPack(pack, hasFree: useFree, havePack: owned > 0),
            child: Text(openLabel),
          ),
          if (_pending != null)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(
                _busy ? '正在打开卡包…' : '开包结果待确认，点「重试开包」恢复本次结果。',
                textAlign: TextAlign.center,
              ),
            )
          else if (!available && price != null && price >= 0)
            const Text('D 币余额不足', textAlign: TextAlign.center),
          if (player.number('next_refill_in') > 0)
            Center(
              child: DrawCountdown(
                key: ObjectKey(home),
                seconds: player.number('next_refill_in'),
                label: '下次恢复免费包',
                onEnd: () => ref.invalidate(drawHomeProvider),
              ),
            ),
          for (final level in levels)
            Card(
              child: ListTile(
                title: Text('Lv $level 里程碑宝箱'),
                trailing: FilledButton.tonal(
                  onPressed: _busy || _pending != null
                      ? null
                      : () => _mutate(
                          () => api.claimDrawMilestone(level),
                          success: '已领取宝箱',
                        ),
                  child: const Text('领取'),
                ),
              ),
            ),
          if (recent.isNotEmpty) ...[
            const DrawHeading('最近获得'),
            SizedBox(
              height: 146,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: recent.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final card = DrawCard(recent[index]);
                  return SizedBox(
                    width: 114,
                    child: GestureDetector(
                      onTap: () => DrawCardScreen.open(context, card.id),
                      child: DrawCardFace(card: card, compact: true),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
