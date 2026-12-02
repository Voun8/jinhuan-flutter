import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/mock_data/demo_seed.dart';
import '../../data/models/fish_valley_model.dart';
import '../../data/repositories/fish_valley_repository.dart';
import 'valley_wood_widgets.dart';

class CraftMarketTab extends ConsumerStatefulWidget {
  const CraftMarketTab({super.key});

  @override
  ConsumerState<CraftMarketTab> createState() => _CraftMarketTabState();
}

class _CraftMarketTabState extends ConsumerState<CraftMarketTab> {
  String _recipeCategory = '全部';

  @override
  Widget build(BuildContext context) {
    final valley = ref.watch(fishValleyProvider);
    final notifier = ref.read(fishValleyProvider.notifier);

    final recipes = _recipeCategory == '全部'
        ? DemoSeed.craftRecipes
        : DemoSeed.craftRecipes
              .where((r) => r.category == _recipeCategory)
              .toList();

    final ownedEntries = valley.inventory.entries
        .where((e) => e.value > 0)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        // ==================== Dynamic Market ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValleySectionTitle(
                emoji: '📈',
                title: '动态集市行情',
                subtitle: '随季节与供需每日波动 · 低买高卖，做鱼鱼谷华尔街之鱼',
                trailing: Text(
                  'B26 仓 ${valley.usedWarehouseSlots}/${valley.warehouseCapacity}',
                  style: JinhuanTheme.tabular(
                    const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: JinhuanColors.valleyBorder,
                    ),
                  ),
                ),
              ),
              // Quick supply store
              Row(
                children: [
                  Expanded(
                    child: ValleyWoodButton(
                      emoji: '🌾',
                      label: '饲料×5',
                      compact: true,
                      topColor: JinhuanColors.valleyEnergyTop,
                      bottomColor: JinhuanColors.valleyEnergyBottom,
                      textColor: JinhuanColors.valleyInk,
                      onPressed: () => JinhuanToast.show(
                        context,
                        notifier.buySupply('feed', 5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ValleyWoodButton(
                      emoji: '🪱',
                      label: '鱼饵×5',
                      compact: true,
                      topColor: const Color(0xFF5FA8D3),
                      bottomColor: JinhuanColors.valleyWater,
                      onPressed: () => JinhuanToast.show(
                        context,
                        notifier.buySupply('bait', 5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ValleyWoodButton(
                      emoji: '🧨',
                      label: '炸药×2',
                      compact: true,
                      topColor: JinhuanColors.redPacketCoral,
                      bottomColor: JinhuanColors.redPacketCoralDeep,
                      onPressed: () => JinhuanToast.show(
                        context,
                        notifier.buySupply('bomb', 2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...valley.marketItems.map((item) {
                final stock = valley.inventory[item.id] ?? 0;
                final up = item.changePercent >= 0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: ValleyCreamPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Text(item.emoji, style: const TextStyle(fontSize: 22)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    item.name,
                                    style: const TextStyle(
                                      color: JinhuanColors.valleyInk,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (up
                                              ? JinhuanColors.lightOk
                                              : JinhuanColors.lightErr)
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          up
                                              ? LucideIcons.trendingUp
                                              : LucideIcons.trendingDown,
                                          size: 10,
                                          color: up
                                              ? JinhuanColors.lightOk
                                              : JinhuanColors.lightErr,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          '${up ? '+' : ''}${item.changePercent}%',
                                          style: JinhuanTheme.tabular(
                                            TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: up
                                                  ? JinhuanColors.lightOk
                                                  : JinhuanColors.lightErr,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '现价 ${formatValleyCoins(item.currentPrice)} D币 · 库存 $stock',
                                style: JinhuanTheme.tabular(
                                  const TextStyle(
                                    fontSize: 11.5,
                                    color: JinhuanColors.valleyBorderSub,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        ValleyWoodButton(
                          label: stock > 0 ? '卖×1' : '无货',
                          compact: true,
                          enabled: stock > 0,
                          onPressed: () {
                            final msg = notifier.sellItem(item.id, 1);
                            JinhuanToast.show(
                              context,
                              msg,
                              type: JinhuanToastType.success,
                            );
                          },
                        ),
                        if (stock > 1) ...[
                          const SizedBox(width: 5),
                          ValleyWoodButton(
                            label: '全卖',
                            compact: true,
                            topColor: JinhuanColors.valleyEnergyTop,
                            bottomColor: JinhuanColors.valleyEnergyBottom,
                            textColor: JinhuanColors.valleyInk,
                            onPressed: () {
                              final msg = notifier.sellItem(item.id, stock);
                              JinhuanToast.show(
                                context,
                                msg,
                                type: JinhuanToastType.success,
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        // ==================== Craft Workbench (16 recipes) ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ValleySectionTitle(
                emoji: '⚒️',
                title: '岛屿加工坊 (16 种配方)',
                subtitle: '农产品/矿产精加工后售价提升 30%–42%',
              ),
              Wrap(
                spacing: 6,
                children: ['全部', '料理', '工坊', '珠宝'].map((cat) {
                  final selected = _recipeCategory == cat;
                  return ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    onSelected: (_) => setState(() => _recipeCategory = cat),
                    selectedColor: JinhuanColors.valleyGrass,
                    backgroundColor: JinhuanColors.valleyCream,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : JinhuanColors.valleyInk,
                    ),
                    visualDensity: VisualDensity.compact,
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              ...recipes.map(
                (recipe) => _CraftRecipeRow(
                  recipe: recipe,
                  inventory: valley.inventory,
                  onCraft: () {
                    final msg = notifier.craftItem(recipe.id);
                    JinhuanToast.show(
                      context,
                      msg,
                      type: msg.contains('成功')
                          ? JinhuanToastType.success
                          : JinhuanToastType.warning,
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        // ==================== B26 Warehouse Inventory ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValleySectionTitle(
                emoji: '📦',
                title: 'B26 囤货仓库',
                subtitle:
                    '已占 ${valley.usedWarehouseSlots}/${valley.warehouseCapacity} 格 · 点击任意囤货可按当前价单件出货',
              ),
              if (ownedEntries.isEmpty)
                const Text(
                  '仓库空空如也，去农田或码头收获一点宝贝吧！',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: JinhuanColors.valleyBorderSub,
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ownedEntries.map((entry) {
                    final meta = DemoSeed.itemMetaMap[entry.key];
                    return InkWell(
                      onTap: () {
                        if (entry.key == 'feed' ||
                            entry.key == 'bait' ||
                            entry.key == 'bomb') {
                          JinhuanToast.show(
                            context,
                            '${meta?.name ?? entry.key} 为补给品，请留作生产使用',
                          );
                          return;
                        }
                        final msg = notifier.sellItem(entry.key, 1);
                        JinhuanToast.show(
                          context,
                          msg,
                          type: JinhuanToastType.success,
                        );
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: JinhuanColors.valleyCream,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: JinhuanColors.valleyBorderSub,
                          ),
                        ),
                        child: Text(
                          '${meta?.emoji ?? '📦'} ${meta?.name ?? entry.key} ×${entry.value}',
                          style: JinhuanTheme.tabular(
                            const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: JinhuanColors.valleyInk,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CraftRecipeRow extends StatelessWidget {
  const _CraftRecipeRow({
    required this.recipe,
    required this.inventory,
    required this.onCraft,
  });

  final CraftRecipe recipe;
  final Map<String, int> inventory;
  final VoidCallback onCraft;

  @override
  Widget build(BuildContext context) {
    final canCraft = recipe.ingredients.entries.every(
      (req) => (inventory[req.key] ?? 0) >= req.value,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: ValleyCreamPanel(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            Text(recipe.emoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        recipe.name,
                        style: const TextStyle(
                          color: JinhuanColors.valleyInk,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '约 ${formatValleyCoins(recipe.outputPrice)} D (+${recipe.bonusPercent}%)',
                        style: JinhuanTheme.tabular(
                          const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: JinhuanColors.valleyConfirmBottom,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: recipe.ingredients.entries.map((req) {
                      final owned = inventory[req.key] ?? 0;
                      final ok = owned >= req.value;
                      final meta = DemoSeed.itemMetaMap[req.key];
                      return Text(
                        '${meta?.emoji ?? ''}${meta?.name ?? req.key} $owned/${req.value}',
                        style: JinhuanTheme.tabular(
                          TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: ok
                                ? JinhuanColors.valleyConfirmBottom
                                : JinhuanColors.lightErr,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            ValleyWoodButton(
              label: '加工',
              compact: true,
              enabled: canCraft,
              onPressed: onCraft,
            ),
          ],
        ),
      ),
    );
  }
}
