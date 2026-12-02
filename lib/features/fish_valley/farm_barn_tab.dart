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

class FarmBarnTab extends ConsumerWidget {
  const FarmBarnTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final valley = ref.watch(fishValleyProvider);
    final notifier = ref.read(fishValleyProvider.notifier);

    final readyCount = valley.plots.where((p) => !p.isEmpty && p.ready).length;
    final growingCount =
        valley.plots.where((p) => !p.isEmpty && !p.ready).length;
    final unlockedCount = valley.plots.where((p) => p.unlocked).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        // ==================== Crop Plots Card ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValleySectionTitle(
                emoji: '🌾',
                title: '肥鱼农田 ($unlockedCount/${valley.plots.length}块)',
                subtitle: '点击空地播种 · 生长中浇水提速 · 成熟即刻收割',
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: JinhuanColors.valleyGrass.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: JinhuanColors.valleyGrass),
                  ),
                  child: Text(
                    '洒水器 Lv${valley.sprinklerLevel}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: JinhuanColors.valleyInk,
                    ),
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ValleyWoodButton(
                    emoji: '🧺',
                    label: readyCount > 0 ? '一键收菜 ($readyCount)' : '一键收菜',
                    compact: true,
                    enabled: readyCount > 0,
                    onPressed: () {
                      final msg = notifier.harvestAllReady();
                      JinhuanToast.show(
                        context,
                        msg,
                        type: JinhuanToastType.success,
                      );
                    },
                  ),
                  ValleyWoodButton(
                    emoji: '💧',
                    label: growingCount > 0 ? '一键浇水 ($growingCount)' : '一键浇水',
                    compact: true,
                    enabled: growingCount > 0,
                    topColor: const Color(0xFF5FA8D3),
                    bottomColor: JinhuanColors.valleyWater,
                    onPressed: () {
                      final msg = notifier.waterAllPlots();
                      JinhuanToast.show(context, msg);
                    },
                  ),
                  ValleyWoodButton(
                    emoji: '🪓',
                    label: '开垦新地 5000',
                    compact: true,
                    enabled: unlockedCount < valley.plots.length,
                    topColor: JinhuanColors.valleyEnergyTop,
                    bottomColor: JinhuanColors.valleyEnergyBottom,
                    textColor: JinhuanColors.valleyInk,
                    onPressed: () {
                      final msg = notifier.expandPlot();
                      JinhuanToast.show(
                        context,
                        msg,
                        type: msg.contains('成功')
                            ? JinhuanToastType.success
                            : JinhuanToastType.warning,
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: valley.plots.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.94,
                ),
                itemBuilder: (context, index) {
                  final plot = valley.plots[index];
                  return _CropPlotTile(
                    plot: plot,
                    season: valley.season,
                    onTap: () => _handlePlotTap(context, ref, plot),
                  );
                },
              ),
            ],
          ),
        ),

        // ==================== Animal Barn Card ====================
        ValleyWoodCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValleySectionTitle(
                emoji: '🐄',
                title: '温馨牧场 (${valley.pens.where((p) => !p.isEmpty).length}/${valley.pens.length}栏)',
                subtitle: '投喂精饲料产出鸡蛋/牛奶/羊毛/黑松露，抚摸提心情翻倍产量',
                trailing: ValleyWoodButton(
                  emoji: '🐾',
                  label: '领养',
                  compact: true,
                  topColor: JinhuanColors.valleyEnergyTop,
                  bottomColor: JinhuanColors.valleyEnergyBottom,
                  textColor: JinhuanColors.valleyInk,
                  onPressed: () => _openAdoptAnimalSheet(context, ref),
                ),
              ),
              Row(
                children: [
                  Text(
                    '剩余精饲料：${valley.inventory['feed'] ?? 0} 份',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: JinhuanColors.valleyBorderSub,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      final msg = notifier.buySupply('feed', 5);
                      JinhuanToast.show(context, msg);
                    },
                    icon: const Icon(LucideIcons.shoppingBag, size: 14),
                    label: const Text('补货×5 (800 D币)'),
                    style: TextButton.styleFrom(
                      foregroundColor: JinhuanColors.valleyBorder,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ...valley.pens.map((pen) => _AnimalPenCard(pen: pen)),
            ],
          ),
        ),
      ],
    );
  }

  void _handlePlotTap(BuildContext context, WidgetRef ref, CropPlot plot) {
    final notifier = ref.read(fishValleyProvider.notifier);
    if (!plot.unlocked) {
      final msg = notifier.expandPlot();
      JinhuanToast.show(
        context,
        msg,
        type: msg.contains('成功')
            ? JinhuanToastType.success
            : JinhuanToastType.warning,
      );
      return;
    }
    if (plot.isEmpty) {
      _openSeedPicker(context, ref, plot.index);
      return;
    }
    if (plot.ready) {
      final msg = notifier.harvestPlot(plot.index);
      JinhuanToast.show(context, msg, type: JinhuanToastType.success);
      return;
    }
    final msg = notifier.waterPlot(plot.index);
    JinhuanToast.show(context, msg);
  }

  void _openSeedPicker(BuildContext context, WidgetRef ref, int plotIndex) {
    final valley = ref.read(fishValleyProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: JinhuanColors.valleyWood,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: JinhuanColors.valleyBorderSub,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '🌱 选择种子 · 第 ${plotIndex + 1} 块农田（当前${valley.season.label}季）',
                  style: const TextStyle(
                    color: JinhuanColors.valleyInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '当季作物长势更佳，草莓/番茄/玉米/葡萄可连续采收！',
                  style: TextStyle(
                    color: JinhuanColors.valleyBorderSub,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: DemoSeed.crops.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final crop = DemoSeed.crops[i];
                      final inSeason = crop.seasons.contains(valley.season);
                      return ValleyCreamPanel(
                        child: Row(
                          children: [
                            Text(
                              crop.emoji,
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
                                        crop.name,
                                        style: const TextStyle(
                                          color: JinhuanColors.valleyInk,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                        ),
                                      ),
                                      if (inSeason) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: JinhuanColors.valleyGrass,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: const Text(
                                            '当季',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (crop.regrows) ...[
                                        const SizedBox(width: 4),
                                        const Text(
                                          '♻️复收',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: JinhuanColors.valleyWater,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '种子 ${crop.seedCost} D币 · 基准售价 ${crop.sellPrice} D币 · ${crop.growMinutes}分',
                                    style: const TextStyle(
                                      color: JinhuanColors.valleyBorderSub,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ValleyWoodButton(
                              label: '种下',
                              compact: true,
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                final msg = ref
                                    .read(fishValleyProvider.notifier)
                                    .plantCrop(plotIndex, crop.id);
                                JinhuanToast.show(
                                  context,
                                  msg,
                                  type: msg.contains('已种下')
                                      ? JinhuanToastType.success
                                      : JinhuanToastType.warning,
                                );
                              },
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
        );
      },
    );
  }

  void _openAdoptAnimalSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: JinhuanColors.valleyWood,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '🐾 牧场领养站（5 种岛屿萌宠）',
                  style: TextStyle(
                    color: JinhuanColors.valleyInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                ...DemoSeed.animals.map(
                  (a) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ValleyCreamPanel(
                      child: Row(
                        children: [
                          Text(a.emoji, style: const TextStyle(fontSize: 28)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.name,
                                  style: const TextStyle(
                                    color: JinhuanColors.valleyInk,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  '产出 ${a.productEmoji}${a.productName}（约 ${a.basePrice} D币）',
                                  style: const TextStyle(
                                    color: JinhuanColors.valleyBorderSub,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ValleyWoodButton(
                            label: '${formatValleyCoins(a.buyCost)} D',
                            compact: true,
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              final msg = ref
                                  .read(fishValleyProvider.notifier)
                                  .buyAnimal(a.id);
                              JinhuanToast.show(
                                context,
                                msg,
                                type: msg.contains('领养')
                                    ? JinhuanToastType.success
                                    : JinhuanToastType.warning,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CropPlotTile extends StatelessWidget {
  const _CropPlotTile({
    required this.plot,
    required this.season,
    required this.onTap,
  });

  final CropPlot plot;
  final IslandSeason season;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final crop = plot.cropId != null
        ? DemoSeed.crops.where((c) => c.id == plot.cropId).firstOrNull
        : null;

    final Color bg;
    final Color border;
    if (!plot.unlocked) {
      bg = JinhuanColors.valleyWoodDark.withValues(alpha: 0.7);
      border = JinhuanColors.valleyBorderSub.withValues(alpha: 0.6);
    } else if (plot.isEmpty) {
      bg = const Color(0xFFD9B684);
      border = JinhuanColors.valleyBorderSub;
    } else if (plot.ready) {
      bg = const Color(0xFFE7F5CE);
      border = JinhuanColors.valleyConfirmBottom;
    } else {
      bg = JinhuanColors.valleyCream;
      border = plot.watered
          ? JinhuanColors.valleyWater
          : JinhuanColors.valleyBorderSub;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: plot.ready ? 2.2 : 1.5),
          ),
          child: !plot.unlocked
              ? const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.lock,
                      size: 18,
                      color: JinhuanColors.valleyBorderSub,
                    ),
                    SizedBox(height: 4),
                    Text(
                      '未开垦',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: JinhuanColors.valleyBorderSub,
                      ),
                    ),
                  ],
                )
              : plot.isEmpty
              ? const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.plusCircle,
                      size: 20,
                      color: JinhuanColors.valleyBorder,
                    ),
                    SizedBox(height: 4),
                    Text(
                      '点击播种',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: JinhuanColors.valleyInk,
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          plot.watered ? '💧' : '🏜️',
                          style: const TextStyle(fontSize: 11),
                        ),
                        if (plot.ready)
                          Text(
                            plot.quality == 2
                                ? '⭐'
                                : (plot.quality == 1 ? '✨' : '✅'),
                            style: const TextStyle(fontSize: 11),
                          ),
                      ],
                    ),
                    Text(
                      crop?.emoji ?? '🌱',
                      style: const TextStyle(fontSize: 26),
                    ),
                    Text(
                      crop?.name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: JinhuanColors.valleyInk,
                      ),
                    ),
                    if (plot.ready)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: JinhuanColors.valleyConfirmBottom,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '可收割',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      )
                    else
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: plot.progress,
                          minHeight: 5,
                          backgroundColor: JinhuanColors.valleyWoodDark,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            JinhuanColors.valleyGrass,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _AnimalPenCard extends ConsumerWidget {
  const _AnimalPenCard({required this.pen});

  final AnimalPen pen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(fishValleyProvider.notifier);
    if (pen.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ValleyCreamPanel(
          child: Row(
            children: [
              const Text('🏡', style: TextStyle(fontSize: 24)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '空置畜栏 #${pen.index + 1} · 可领养小鸡/奶牛/绵羊/小猪',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: JinhuanColors.valleyBorderSub,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final def = DemoSeed.animals.firstWhere((a) => a.id == pen.animalId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ValleyCreamPanel(
        child: Column(
          children: [
            Row(
              children: [
                Text(def.emoji, style: const TextStyle(fontSize: 30)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            pen.nickname,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: JinhuanColors.valleyInk,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            def.name,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: JinhuanColors.valleyBorderSub,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Text(
                            '心情 ${pen.mood}%',
                            style: JinhuanTheme.tabular(
                              const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: JinhuanColors.valleyInk,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            pen.productReady
                                ? '✨ ${def.productEmoji}${def.productName}已就绪'
                                : (pen.fed ? '已喂食 · 产蛋中' : '肚子饿了'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: pen.productReady
                                  ? JinhuanColors.valleyConfirmBottom
                                  : JinhuanColors.valleyBorderSub,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ValleyWoodButton(
                    emoji: '🌾',
                    label: '喂食',
                    compact: true,
                    topColor: JinhuanColors.valleyEnergyTop,
                    bottomColor: JinhuanColors.valleyEnergyBottom,
                    textColor: JinhuanColors.valleyInk,
                    onPressed: () {
                      final msg = notifier.feedAnimal(pen.index);
                      JinhuanToast.show(context, msg);
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ValleyWoodButton(
                    emoji: '💕',
                    label: '抚摸',
                    compact: true,
                    topColor: const Color(0xFFF6B0A0),
                    bottomColor: JinhuanColors.redPacketCoralDeep,
                    onPressed: () {
                      final msg = notifier.petAnimal(pen.index);
                      JinhuanToast.show(context, msg);
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ValleyWoodButton(
                    emoji: def.productEmoji,
                    label: '收取',
                    compact: true,
                    enabled: pen.productReady,
                    onPressed: () {
                      final msg = notifier.collectAnimal(pen.index);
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
          ],
        ),
      ),
    );
  }
}
