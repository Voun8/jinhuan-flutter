import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/fish_valley_repository.dart';
import '../../data/repositories/session_repository.dart';
import 'butler_neighbors_tab.dart';
import 'craft_market_tab.dart';
import 'farm_barn_tab.dart';
import 'fishing_mine_tab.dart';
import 'valley_wood_widgets.dart';

class FishValleyScreen extends ConsumerStatefulWidget {
  const FishValleyScreen({super.key});

  @override
  ConsumerState<FishValleyScreen> createState() => _FishValleyScreenState();
}

class _FishValleyScreenState extends ConsumerState<FishValleyScreen> {
  int _tabIndex = 0;

  static const _tabs = [
    (emoji: '🌱', label: '农田牧场'),
    (emoji: '🎣', label: '垂钓矿洞'),
    (emoji: '⚒️', label: '工坊市场'),
    (emoji: '🏘️', label: '管家邻里'),
  ];

  @override
  Widget build(BuildContext context) {
    final valley = ref.watch(fishValleyProvider);
    final sessionCoins = ref.watch(
      sessionProvider.select((s) => s.currentUser.coins),
    );
    final notifier = ref.read(fishValleyProvider.notifier);

    return Scaffold(
      backgroundColor: const Color(0xFFEAD9B4),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ==================== Island Atmosphere Header ====================
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      JinhuanColors.valleyCream,
                      JinhuanColors.valleyWood,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: JinhuanColors.valleyBorder,
                    width: 2.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: JinhuanColors.valleyBorder,
                      offset: Offset(0, 3),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('🏝️', style: TextStyle(fontSize: 22)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    '鱼鱼谷',
                                    style: TextStyle(
                                      color: JinhuanColors.valleyInk,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: JinhuanColors.valleyGrass,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${valley.season.emoji} ${valley.season.label}季 · 第${valley.islandDay}岛日',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${valley.weather.emoji} ${valley.weather.label} · ${valley.weather.bonusText}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: JinhuanColors.valleyBorderSub,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        ValleyWoodButton(
                          icon: LucideIcons.sunMedium,
                          label: '推进一天',
                          compact: true,
                          topColor: const Color(0xFF5FA8D3),
                          bottomColor: JinhuanColors.valleyWater,
                          onPressed: () {
                            notifier.advanceIslandDay();
                            JinhuanToast.show(
                              context,
                              ref.read(fishValleyProvider).lastActionMessage ??
                                  '新的一天开始啦',
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    // Coins + Energy Row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                JinhuanColors.redPacketCoinTop,
                                JinhuanColors.redPacketCoinMid,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: JinhuanColors.valleyBorder,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            '🪙 ${formatValleyCoins(sessionCoins)} D币',
                            style: JinhuanTheme.tabular(
                              const TextStyle(
                                color: JinhuanColors.redPacketCoinInk,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ValleyEnergyBar(
                            energy: valley.energy,
                            maxEnergy: valley.maxEnergy,
                          ),
                        ),
                      ],
                    ),
                    // 1,000,000 D币 Welcome Gift Banner (when unclaimed)
                    if (!valley.welcomeGiftClaimed) ...[
                      const SizedBox(height: 9),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              JinhuanColors.redPacketCoral,
                              JinhuanColors.redPacketCoralDeep,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: JinhuanColors.redPacketShadow,
                            width: 1.6,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Text('🎁', style: TextStyle(fontSize: 18)),
                            const SizedBox(width: 7),
                            const Expanded(
                              child: Text(
                                '登岛新人礼：1,000,000 D币 启动资金待领取！',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            ValleyWoodButton(
                              label: '立即领取',
                              compact: true,
                              topColor: JinhuanColors.valleyEnergyTop,
                              bottomColor: JinhuanColors.valleyEnergyBottom,
                              textColor: JinhuanColors.valleyInk,
                              onPressed: () {
                                if (notifier.claimWelcomeGift()) {
                                  JinhuanToast.show(
                                    context,
                                    '🎉 +1,000,000 D币已存入钱包！',
                                    type: JinhuanToastType.success,
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ==================== Sub-Navigation Wood Pills ====================
            SizedBox(
              height: 44,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                scrollDirection: Axis.horizontal,
                itemCount: _tabs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final tab = _tabs[idx];
                  final active = _tabIndex == idx;
                  return Center(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => setState(() => _tabIndex = idx),
                        borderRadius: BorderRadius.circular(999),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? JinhuanColors.valleyBorder
                                : JinhuanColors.valleyCream,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: JinhuanColors.valleyBorder,
                              width: 1.8,
                            ),
                            boxShadow: active
                                ? null
                                : const [
                                    BoxShadow(
                                      color: JinhuanColors.valleyBorder,
                                      offset: Offset(0, 2),
                                      blurRadius: 0,
                                    ),
                                  ],
                          ),
                          child: Text(
                            '${tab.emoji} ${tab.label}',
                            style: TextStyle(
                              color: active
                                  ? JinhuanColors.valleyCream
                                  : JinhuanColors.valleyInk,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // ==================== Live Status Ticker ====================
            if (valley.lastActionMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: JinhuanColors.valleyCream.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: JinhuanColors.valleyBorderSub.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                  child: Text(
                    valley.lastActionMessage!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: JinhuanColors.valleyInk,
                    ),
                  ),
                ),
              ),

            // ==================== Active Tab Body ====================
            Expanded(
              child: IndexedStack(
                index: _tabIndex,
                children: const [
                  FarmBarnTab(),
                  FishingMineTab(),
                  CraftMarketTab(),
                  ButlerNeighborsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
