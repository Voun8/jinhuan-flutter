import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/fish_valley_repository.dart';
import 'valley_wood_widgets.dart';

class ButlerNeighborsTab extends ConsumerWidget {
  const ButlerNeighborsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final valley = ref.watch(fishValleyProvider);
    final notifier = ref.read(fishValleyProvider.notifier);
    final butler = valley.butler;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        // ==================== Idle Butler Card ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValleySectionTitle(
                emoji: '🤖',
                title: '挂机巡岛管家',
                subtitle:
                    '离线期间自动巡视农田收菜与喂养牧场（手续费 ${butler.feePercent}%）',
                trailing: Switch.adaptive(
                  value: butler.hired,
                  activeThumbColor: JinhuanColors.valleyConfirmBottom,
                  onChanged: (_) => notifier.toggleButler(),
                ),
              ),
              ValleyCreamPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('💰', style: TextStyle(fontSize: 24)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '待领取离线收益：${formatValleyCoins(butler.pendingCoins)} D币',
                                style: JinhuanTheme.tabular(
                                  const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: JinhuanColors.valleyInk,
                                  ),
                                ),
                              ),
                              Text(
                                butler.pendingSummary,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: JinhuanColors.valleyBorderSub,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ValleyWoodButton(
                        emoji: '🧺',
                        label: butler.pendingCoins > 0
                            ? '一键收菜领收益 (+${formatValleyCoins(butler.pendingCoins)} D)'
                            : '当前已全部结算',
                        enabled: butler.pendingCoins > 0,
                        topColor: JinhuanColors.valleyEnergyTop,
                        bottomColor: JinhuanColors.valleyEnergyBottom,
                        textColor: JinhuanColors.valleyInk,
                        onPressed: () {
                          final msg = notifier.claimButlerRewards();
                          JinhuanToast.show(
                            context,
                            msg,
                            type: JinhuanToastType.success,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // ==================== Neighbor Islands ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ValleySectionTitle(
                emoji: '🏝️',
                title: '邻居串门与守家擂台',
                subtitle: '帮浇水涨好感拿答谢礼，或挑战大肥鱼守卫摸鱼偷菜！',
              ),
              ...valley.neighbors.map(
                (neighbor) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ValleyCreamPanel(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            JinhuanAvatar(
                              name: neighbor.name,
                              imageUrl: neighbor.avatar,
                              size: 44,
                              tier: neighbor.level >= 15
                                  ? 5
                                  : (neighbor.level >= 12 ? 4 : 3),
                              isOnline: true,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        neighbor.name,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          color: JinhuanColors.valleyInk,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: JinhuanColors.valleyGrass
                                              .withValues(alpha: 0.2),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          'Lv.${neighbor.level}',
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: JinhuanColors.valleyInk,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${neighbor.specialty} · 成熟 ${neighbor.matureCount} 份 · 守卫战力 ${neighbor.guardPower}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: JinhuanColors.valleyBorderSub,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '❤️ ${neighbor.affinity}',
                                  style: JinhuanTheme.tabular(
                                    const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: JinhuanColors.lightLike,
                                    ),
                                  ),
                                ),
                                const Text(
                                  '好感度',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: JinhuanColors.valleyBorderSub,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ValleyWoodButton(
                                emoji: '💧',
                                label: neighbor.helpedToday
                                    ? '今日已帮浇水'
                                    : '帮浇水 (互助)',
                                compact: true,
                                enabled: !neighbor.helpedToday,
                                topColor: const Color(0xFF5FA8D3),
                                bottomColor: JinhuanColors.valleyWater,
                                onPressed: () {
                                  final msg = notifier
                                      .visitNeighborHelp(neighbor.userId);
                                  JinhuanToast.show(
                                    context,
                                    msg,
                                    type: JinhuanToastType.success,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ValleyWoodButton(
                                emoji: '🐟',
                                label: '摸鱼偷菜 (擂台!)',
                                compact: true,
                                enabled: neighbor.matureCount > 0,
                                topColor: JinhuanColors.redPacketCoral,
                                bottomColor: JinhuanColors.redPacketCoralDeep,
                                onPressed: () {
                                  final msg = notifier
                                      .visitNeighborSteal(neighbor.userId);
                                  JinhuanToast.show(
                                    context,
                                    msg,
                                    type: msg.contains('胜利')
                                        ? JinhuanToastType.success
                                        : JinhuanToastType.warning,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
