import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import 'draw_data.dart';
import 'draw_widgets.dart';

class DrawMarketTab extends ConsumerWidget {
  const DrawMarketTab({super.key, required this.busy, required this.mutate});

  final bool busy;
  final DrawMutation mutate;

  Future<void> _buy(
    BuildContext context,
    JinhuanApiClient api,
    DrawPack pack,
    int? slot,
  ) async {
    final price = pack.price;
    if (price == null || price < 0) return;
    if (!await confirmDrawSpend(
      context,
      '购买卡包',
      '花费 $price D 币购买「${pack.name}」，卡包将放入背包。',
    )) {
      return;
    }
    if (!context.mounted) return;
    await mutate(
      () => api.buyDrawPack(pack.id, slot: slot),
      success: '已收入卡包背包',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(jinhuanApiClientProvider);
    return DrawRemote(
      value: ref.watch(drawMarketProvider),
      retry: () => ref.invalidate(drawMarketProvider),
      builder: (market) {
        final shelf = market.object('shelf');
        final basic = market.object('basic_pack');
        final legend = market.object('legend_reward');
        final currentBalance = market.number('balance');
        final refreshCost = shelf['refresh_cost'] as int?;
        final offer = DrawPack(basic.object('pack'));
        final legendPack = DrawPack(legend.object('pack'));
        return RefreshIndicator(
          onRefresh: () => ref.refresh(drawMarketProvider.future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '余额 $currentBalance D 币',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (offer.id.isNotEmpty)
                _DrawOffer(
                  pack: offer,
                  available:
                      !busy &&
                      currentBalance >= (offer.price ?? currentBalance + 1),
                  onBuy: () => _buy(context, api, offer, null),
                ),
              for (final level in drawInts(legend['claimable_levels']))
                Builder(
                  builder: (context) {
                    final p = context.jinhuan;
                    return Container(
                      margin: const EdgeInsets.only(top: 10),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? const Color(0xff241f15)
                            : const Color(0xfffff8e8),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: p.isDark
                              ? const Color(0x66dfbe78)
                              : const Color(0xffdfbe78),
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        leading: SizedBox(
                          width: 42,
                          height: 60,
                          child: DrawMiniPackArt(pack: legendPack),
                        ),
                        title: Text(
                          legendPack.name,
                          style: TextStyle(
                            color: p.text,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          'Lv $level 等级奖励',
                          style: TextStyle(color: p.text2),
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: busy
                              ? null
                              : () => mutate(
                                  () => api.claimDrawLegend(level),
                                  success: '已领取到背包',
                                ),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xffa7772f),
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('免费领取'),
                        ),
                      ),
                    );
                  },
                ),
              const DrawHeading('集市货架'),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 14,
                children: [
                  DrawCountdown(
                    key: ObjectKey(market),
                    seconds: shelf.number('next_refresh_in'),
                    label: '自动刷新',
                    onEnd: () => ref.invalidate(drawMarketProvider),
                  ),
                  if (refreshCost != null && refreshCost >= 0)
                    OutlinedButton(
                      onPressed: busy || currentBalance < refreshCost
                          ? null
                          : () async {
                              if (!await confirmDrawSpend(
                                context,
                                '刷新集市',
                                '花费 $refreshCost D 币更换本轮货架。',
                              )) {
                                return;
                              }
                              if (!context.mounted) return;
                              await mutate(
                                api.refreshDrawMarket,
                                success: '已刷新集市',
                              );
                            },
                      child: Text('立即刷新 · $refreshCost D 币'),
                    ),
                ],
              ),
              for (final slot in shelf.rows('slots'))
                _DrawOffer(
                  pack: DrawPack(slot.object('pack')),
                  bought: slot['bought'] == true,
                  available:
                      !busy &&
                      slot['slot_idx'] is int &&
                      currentBalance >=
                          (DrawPack(slot.object('pack')).price ??
                              currentBalance + 1),
                  onBuy: () => _buy(
                    context,
                    api,
                    DrawPack(slot.object('pack')),
                    slot['slot_idx'] as int?,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DrawOffer extends StatelessWidget {
  const _DrawOffer({
    required this.pack,
    required this.available,
    required this.onBuy,
    this.bought = false,
  });

  final DrawPack pack;
  final bool available;
  final VoidCallback onBuy;
  final bool bought;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final isDark = p.isDark;
    final guarantee = pack.guarantee;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: isDark ? p.surface : const Color(0xfffffdf8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? p.line : const Color(0xffe3d8c3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: SizedBox(
          width: 42,
          height: 60,
          child: DrawMiniPackArt(pack: pack),
        ),
        title: Text(
          pack.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: isDark ? p.text : const Color(0xff221b25),
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(
          '${pack.count} 张${guarantee.isEmpty ? '' : ' · 保底 $guarantee+'}',
          style: TextStyle(
            color: isDark ? p.text2 : const Color(0xff726878),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: FilledButton.tonal(
          onPressed: available && !bought ? onBuy : null,
          style: FilledButton.styleFrom(
            backgroundColor: bought
                ? (isDark ? p.surface2 : const Color(0xffe6e0d4))
                : const Color(0xff2c2440),
            foregroundColor: bought
                ? (isDark ? p.text3 : const Color(0xff7d7482))
                : const Color(0xffffe6a6),
          ),
          child: Text(bought ? '已购买' : '${pack.price ?? '—'} D 币'),
        ),
      ),
    );
  }
}

enum _Leaderboard {
  bestCards('卡牌', 'best_cards'),
  collectors('收藏', 'collectors'),
  levels('等级', 'levels'),
  luck('欧气', 'luck');

  const _Leaderboard(this.label, this.field);
  final String label;
  final String field;
}

class DrawLeaderboardTab extends ConsumerStatefulWidget {
  const DrawLeaderboardTab({super.key});

  @override
  ConsumerState<DrawLeaderboardTab> createState() => _DrawLeaderboardTabState();
}

class _DrawLeaderboardTabState extends ConsumerState<DrawLeaderboardTab> {
  _Leaderboard _section = _Leaderboard.bestCards;

  @override
  Widget build(BuildContext context) => DrawRemote(
    value: ref.watch(drawLeaderboardProvider),
    retry: () => ref.invalidate(drawLeaderboardProvider),
    builder: (data) {
      final rows = data.rows(_section.field);
      return RefreshIndicator(
        onRefresh: () => ref.refresh(drawLeaderboardProvider.future),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final section in _Leaderboard.values)
                  ChoiceChip(
                    selected: section == _section,
                    label: Text(section.label),
                    onSelected: (_) => setState(() => _section = section),
                  ),
              ],
            ),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: Text('暂无排行')),
              ),
            for (final (index, row) in rows.indexed) _rankRow(index, row),
          ],
        ),
      );
    },
  );

  Widget _rankRow(int index, DrawJson row) {
    final card = DrawCard(row.object('card'));
    final name = _section == _Leaderboard.bestCards
        ? row.object('holder').text('name')
        : row.text('name');
    final score = switch (_section) {
      _Leaderboard.bestCards => '${card.score} 分',
      _Leaderboard.collectors => '${row.number('unique_count')} 种',
      _Leaderboard.levels => 'Lv ${row.number('level')}',
      _Leaderboard.luck => '${row.number('total_ur')} UR',
    };
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: SizedBox(
        width: 30,
        child: Text('${index + 1}', textAlign: TextAlign.center),
      ),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: _section == _Leaderboard.bestCards
          ? Text('${card.rarity} · ${card.name}')
          : null,
      trailing: Text(score),
    );
  }
}
