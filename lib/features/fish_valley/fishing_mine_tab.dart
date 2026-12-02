import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/mock_data/demo_seed.dart';
import '../../data/models/fish_valley_model.dart';
import '../../data/repositories/fish_valley_repository.dart';
import 'valley_wood_widgets.dart';

class FishingMineTab extends ConsumerStatefulWidget {
  const FishingMineTab({super.key});

  @override
  ConsumerState<FishingMineTab> createState() => _FishingMineTabState();
}

class _FishingMineTabState extends ConsumerState<FishingMineTab> {
  bool _useBait = false;
  bool _casting = false;

  @override
  Widget build(BuildContext context) {
    final valley = ref.watch(fishValleyProvider);
    final notifier = ref.read(fishValleyProvider.notifier);
    final mine = valley.mine;
    final latestCatch =
        valley.recentCatches.isNotEmpty ? valley.recentCatches.first : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        // ==================== Cozy Fishing Pier ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValleySectionTitle(
                emoji: '🎣',
                title: '海风钓鱼码头 (鱼竿 Lv${valley.rodLevel})',
                subtitle:
                    '今日已钓 ${valley.fishToday}/${valley.maxFishPerDay} 竿 · ${valley.weather == IslandWeather.rainy ? '雨天稀有鱼 ×1.5！' : '升级鱼竿解锁深海鲸鱼'}',
              ),
              // Scenic water surface box
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _casting
                        ? const [Color(0xFF2B6CB0), Color(0xFF63B3ED)]
                        : const [
                            JinhuanColors.valleySeaDeep,
                            JinhuanColors.valleyWater,
                          ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: JinhuanColors.valleyBorder,
                    width: 2,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${valley.weather.emoji} ${valley.weather.label}天水域',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        FilterChip(
                          label: Text(
                            '🪱 挂鱼饵 (${valley.inventory['bait'] ?? 0})',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          selected: _useBait,
                          onSelected: (v) => setState(() => _useBait = v),
                          selectedColor: JinhuanColors.valleyEnergyTop,
                          backgroundColor: JinhuanColors.valleyCream,
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (latestCatch != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: JinhuanColors.valleyCream,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: JinhuanColors.valleyBorder,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              latestCatch.emoji,
                              style: const TextStyle(fontSize: 28),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        latestCatch.name,
                                        style: const TextStyle(
                                          color: JinhuanColors.valleyInk,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      _RarityChip(rarity: latestCatch.rarity),
                                    ],
                                  ),
                                  Text(
                                    '最新渔获 · ${latestCatch.weightKg} kg · 估值 ${latestCatch.price} D币',
                                    style: const TextStyle(
                                      color: JinhuanColors.valleyBorderSub,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ValleyWoodButton(
                        emoji: _casting ? '🌊' : '🎣',
                        label: _casting ? '收竿中...' : '甩竿垂钓 (-6 体力)',
                        topColor: JinhuanColors.valleyEnergyTop,
                        bottomColor: JinhuanColors.valleyEnergyBottom,
                        textColor: JinhuanColors.valleyInk,
                        onPressed: () async {
                          setState(() => _casting = true);
                          await Future<void>.delayed(
                            const Duration(milliseconds: 220),
                          );
                          if (!mounted) return;
                          final catchRes =
                              notifier.goFishing(useBait: _useBait);
                          setState(() => _casting = false);
                          if (catchRes != null && context.mounted) {
                            JinhuanToast.show(
                              context,
                              '钓获 [${catchRes.rarity}] ${catchRes.emoji}${catchRes.name} (${catchRes.weightKg}kg)',
                              type: JinhuanToastType.success,
                            );
                          } else if (context.mounted) {
                            JinhuanToast.show(
                              context,
                              ref.read(fishValleyProvider).lastActionMessage ??
                                  '体力不足',
                              type: JinhuanToastType.warning,
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '鱼类图鉴（8 种岛屿渔获）',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: JinhuanColors.valleyInk,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: DemoSeed.fishCatalog.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final f = DemoSeed.fishCatalog[idx];
                    final stock = valley.inventory[f.id] ?? 0;
                    final unlocked = f.minRodLevel <= valley.rodLevel;
                    return Container(
                      width: 82,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: unlocked
                            ? JinhuanColors.valleyCream
                            : JinhuanColors.valleyWoodDark,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: stock > 0
                              ? JinhuanColors.valleyWater
                              : JinhuanColors.valleyBorderSub,
                          width: 1.4,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            unlocked ? f.emoji : '❓',
                            style: const TextStyle(fontSize: 22),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            f.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: JinhuanColors.valleyInk,
                            ),
                          ),
                          Text(
                            stock > 0 ? '库存 $stock' : 'Lv${f.minRodLevel}',
                            style: const TextStyle(
                              fontSize: 9.5,
                              color: JinhuanColors.valleyBorderSub,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        // ==================== 30-Floor Mine Explorer ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValleySectionTitle(
                emoji: '⛏️',
                title: '深渊矿洞 (B${mine.currentFloor} / 30层)',
                subtitle:
                    '矿镐 Lv${valley.pickaxeLevel} 最深可探 ${mine.maxAllowedFloor} 层 · 今日挖矿 ${mine.minesToday}/${mine.maxMinesPerDay}',
                trailing: ValleyWoodButton(
                  emoji: '☕',
                  label: '咖啡 +60',
                  compact: true,
                  topColor: const Color(0xFFD99B66),
                  bottomColor: const Color(0xFF9C5E31),
                  onPressed: () {
                    final msg = notifier.drinkCoffee();
                    JinhuanToast.show(context, msg);
                  },
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: ValleyWoodButton(
                      emoji: '⛏️',
                      label: '挖矿 (-5⚡)',
                      compact: true,
                      onPressed: () {
                        final msg = notifier.mineOre();
                        JinhuanToast.show(
                          context,
                          msg,
                          type: msg.contains('挖到')
                              ? JinhuanToastType.success
                              : JinhuanToastType.warning,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ValleyWoodButton(
                      emoji: '🧨',
                      label: '炸药 (${valley.inventory['bomb'] ?? 0})',
                      compact: true,
                      topColor: JinhuanColors.redPacketCoral,
                      bottomColor: JinhuanColors.redPacketCoralDeep,
                      onPressed: () {
                        final msg = notifier.mineOre(useBomb: true);
                        JinhuanToast.show(context, msg);
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ValleyWoodButton(
                      emoji: '🪜',
                      label: '下探一层',
                      compact: true,
                      topColor: const Color(0xFF5FA8D3),
                      bottomColor: JinhuanColors.valleyWater,
                      onPressed: () {
                        final msg = notifier.descendMineFloor();
                        JinhuanToast.show(context, msg);
                      },
                    ),
                  ),
                ],
              ),
              if (mine.recentFinds.isNotEmpty) ...[
                const SizedBox(height: 10),
                ValleyCreamPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '最近探矿记录',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: JinhuanColors.valleyBorderSub,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...mine.recentFinds.take(3).map(
                        (f) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '• $f',
                            style: const TextStyle(
                              fontSize: 12,
                              color: JinhuanColors.valleyInk,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              // 8-Ore Tally
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: DemoSeed.ores.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 1.05,
                ),
                itemBuilder: (context, idx) {
                  final ore = DemoSeed.ores[idx];
                  final qty = valley.inventory[ore.id] ?? 0;
                  final reached = ore.minFloor <= mine.maxUnlockedFloor;
                  return Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: reached
                          ? JinhuanColors.valleyCream
                          : JinhuanColors.valleyWoodDark,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: qty > 0
                            ? JinhuanColors.valleyBorder
                            : JinhuanColors.valleyBorderSub.withValues(
                                alpha: 0.6,
                              ),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(ore.emoji, style: const TextStyle(fontSize: 18)),
                        Text(
                          ore.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: JinhuanColors.valleyInk,
                          ),
                        ),
                        Text(
                          qty > 0 ? '×$qty' : 'B${ore.minFloor}+',
                          style: JinhuanTheme.tabular(
                            const TextStyle(
                              fontSize: 9.5,
                              color: JinhuanColors.valleyBorderSub,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              // Tool Upgrades Bar
              const Text(
                '🔧 装备工坊升级（每级 18,000 D币）',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: JinhuanColors.valleyInk,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ValleyWoodButton(
                    emoji: '🎣',
                    label: '鱼竿 Lv${valley.rodLevel}',
                    compact: true,
                    enabled: valley.rodLevel < 4,
                    onPressed: () =>
                        JinhuanToast.show(context, notifier.upgradeTool('rod')),
                  ),
                  ValleyWoodButton(
                    emoji: '⛏️',
                    label: '矿镐 Lv${valley.pickaxeLevel}',
                    compact: true,
                    enabled: valley.pickaxeLevel < 4,
                    onPressed: () => JinhuanToast.show(
                      context,
                      notifier.upgradeTool('pick'),
                    ),
                  ),
                  ValleyWoodButton(
                    emoji: '💦',
                    label: '洒水器 Lv${valley.sprinklerLevel}',
                    compact: true,
                    enabled: valley.sprinklerLevel < 3,
                    onPressed: () =>
                        JinhuanToast.show(context, notifier.upgradeTool('spr')),
                  ),
                  ValleyWoodButton(
                    emoji: '🏠',
                    label: '木屋 Lv${valley.houseLevel}',
                    compact: true,
                    enabled: valley.houseLevel < 4,
                    onPressed: () => JinhuanToast.show(
                      context,
                      notifier.upgradeTool('house'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RarityChip extends StatelessWidget {
  const _RarityChip({required this.rarity});

  final String rarity;

  @override
  Widget build(BuildContext context) {
    final color = switch (rarity) {
      '传说' => const Color(0xFFD97706),
      '史诗' => const Color(0xFF7C3AED),
      '稀有' => const Color(0xFF2563EB),
      _ => JinhuanColors.valleyGrass,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        rarity,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
