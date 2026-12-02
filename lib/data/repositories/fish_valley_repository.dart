import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../mock_data/demo_seed.dart';
import '../models/fish_valley_model.dart';
import 'session_repository.dart';

class FishValleyNotifier extends Notifier<FishValleyState> {
  final Random _rng = Random();

  @override
  FishValleyState build() {
    final initial = DemoSeed.buildInitialFishValley();
    final sessionCoins = ref.read(sessionProvider).currentUser.coins;
    return initial.copyWith(coins: sessionCoins);
  }

  /// One-time 1,000,000 D币 welcome gift (`POST /api/pet/world/welcome`).
  bool claimWelcomeGift() {
    if (state.welcomeGiftClaimed) return false;
    const gift = 1000000;
    ref.read(sessionProvider.notifier).adjustCoins(gift);
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins + gift,
      welcomeGiftClaimed: true,
      lastActionMessage: '🎉 恭喜领取 1,000,000 D币新人礼！鱼鱼谷起飞！',
    );
    return true;
  }

  // ==================== Crops (农田) ====================

  String plantCrop(int plotIndex, String cropId) {
    if (plotIndex < 0 || plotIndex >= state.plots.length) return '地块无效';
    final plot = state.plots[plotIndex];
    if (!plot.unlocked) return '该地块尚未开垦';
    if (!plot.isEmpty) return '该地块已有作物';

    final crop = DemoSeed.crops.where((c) => c.id == cropId).firstOrNull;
    if (crop == null) return '未知作物';
    if (state.energy < 4) return '体力不足（需要 4 点体力），喝杯咖啡回回血吧 ☕';
    if (state.coins < crop.seedCost) return 'D币不足以购买种子';

    final autoWater =
        state.weather == IslandWeather.rainy || plotIndex < state.sprinklerLevel * 8;
    ref.read(sessionProvider.notifier).adjustCoins(-crop.seedCost);

    final nextPlots = [...state.plots];
    nextPlots[plotIndex] = plot.copyWith(
      cropId: crop.id,
      plantedAt: DateTime.now(),
      progress: autoWater ? 0.45 : 0.25,
      watered: autoWater,
      ready: false,
      quality: 0,
    );

    final msg = '已种下 ${crop.emoji} ${crop.name}${autoWater ? '（已自动浇水）' : ''}';
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins - crop.seedCost,
      energy: state.energy - 4,
      plots: nextPlots,
      lastActionMessage: msg,
    );
    return msg;
  }

  String waterPlot(int plotIndex) {
    if (plotIndex < 0 || plotIndex >= state.plots.length) return '地块无效';
    final plot = state.plots[plotIndex];
    if (plot.isEmpty || plot.ready) return '该地块暂无需浇水';
    if (state.energy < 2) return '体力不足（需要 2 点体力）';

    final nextProgress = (plot.progress + 0.45).clamp(0.0, 1.0);
    final isReady = nextProgress >= 1.0;
    final quality = isReady
        ? (_rng.nextDouble() < 0.25 ? 2 : (_rng.nextDouble() < 0.55 ? 1 : 0))
        : plot.quality;

    final nextPlots = [...state.plots];
    nextPlots[plotIndex] = plot.copyWith(
      watered: true,
      progress: nextProgress,
      ready: isReady,
      quality: quality,
    );

    final msg = isReady ? '💧 浇水加速成功，作物已成熟可收割！' : '💧 浇水成功，生长速度提升 25%';
    state = state.copyWith(
      rev: state.rev + 1,
      energy: state.energy - 2,
      plots: nextPlots,
      lastActionMessage: msg,
    );
    return msg;
  }

  String waterAllPlots() {
    var count = 0;
    final nextPlots = [...state.plots];
    var energy = state.energy;
    for (var i = 0; i < nextPlots.length; i++) {
      final p = nextPlots[i];
      if (!p.isEmpty && !p.ready && energy >= 2) {
        final nextProgress = (p.progress + 0.45).clamp(0.0, 1.0);
        final isReady = nextProgress >= 1.0;
        nextPlots[i] = p.copyWith(
          watered: true,
          progress: nextProgress,
          ready: isReady,
          quality: isReady ? (_rng.nextDouble() < 0.3 ? 2 : 1) : p.quality,
        );
        energy -= 2;
        count += 1;
      }
    }
    if (count == 0) return '目前没有需要浇水的作物';
    final msg = '💧 一键浇水完成，照料了 $count 块农田！';
    state = state.copyWith(
      rev: state.rev + 1,
      energy: energy,
      plots: nextPlots,
      lastActionMessage: msg,
    );
    return msg;
  }

  String harvestPlot(int plotIndex) {
    if (plotIndex < 0 || plotIndex >= state.plots.length) return '地块无效';
    final plot = state.plots[plotIndex];
    if (plot.isEmpty || !plot.ready) return '作物还没成熟哦';

    final crop = DemoSeed.crops.firstWhere((c) => c.id == plot.cropId);
    final doubleYield = plot.watered && _rng.nextDouble() < 0.35;
    final qty = doubleYield ? 2 : 1;

    final nextInv = Map<String, int>.from(state.inventory);
    nextInv[crop.id] = (nextInv[crop.id] ?? 0) + qty;

    final nextPlots = [...state.plots];
    if (crop.regrows) {
      nextPlots[plotIndex] = plot.copyWith(
        progress: 0.45,
        ready: false,
        watered: state.weather == IslandWeather.rainy,
      );
    } else {
      nextPlots[plotIndex] = plot.copyWith(
        clearCrop: true,
        progress: 0,
        watered: false,
        ready: false,
        quality: 0,
      );
    }

    final star = plot.quality == 2
        ? '⭐金星'
        : plot.quality == 1
        ? '✨银星'
        : '';
    final msg =
        '收获 $star${crop.emoji}${crop.name} ×$qty${crop.regrows ? '（可继续采收）' : ''}';
    state = state.copyWith(
      rev: state.rev + 1,
      plots: nextPlots,
      inventory: nextInv,
      lastActionMessage: msg,
    );
    return msg;
  }

  String harvestAllReady() {
    var total = 0;
    final nextPlots = [...state.plots];
    final nextInv = Map<String, int>.from(state.inventory);

    for (var i = 0; i < nextPlots.length; i++) {
      final p = nextPlots[i];
      if (!p.isEmpty && p.ready && p.cropId != null) {
        final crop = DemoSeed.crops.firstWhere((c) => c.id == p.cropId);
        final qty = (p.watered && _rng.nextDouble() < 0.35) ? 2 : 1;
        nextInv[crop.id] = (nextInv[crop.id] ?? 0) + qty;
        total += qty;
        if (crop.regrows) {
          nextPlots[i] = p.copyWith(progress: 0.45, ready: false);
        } else {
          nextPlots[i] = p.copyWith(
            clearCrop: true,
            progress: 0,
            watered: false,
            ready: false,
            quality: 0,
          );
        }
      }
    }
    if (total == 0) return '暂时还没有成熟的作物';
    final msg = '🧺 一键收菜完成！共收获 $total 份农作物存入仓库';
    state = state.copyWith(
      rev: state.rev + 1,
      plots: nextPlots,
      inventory: nextInv,
      lastActionMessage: msg,
    );
    return msg;
  }

  String expandPlot() {
    final lockedIdx = state.plots.indexWhere((p) => !p.unlocked);
    if (lockedIdx < 0) return '农田已全部开垦完毕！';
    const cost = 5000;
    if (state.coins < cost) return 'D币不足（开垦新地块需要 $cost D币）';
    ref.read(sessionProvider.notifier).adjustCoins(-cost);
    final nextPlots = [...state.plots];
    nextPlots[lockedIdx] = nextPlots[lockedIdx].copyWith(unlocked: true);
    final msg = '🌱 成功开垦第 ${lockedIdx + 1} 块农田！';
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins - cost,
      plots: nextPlots,
      lastActionMessage: msg,
    );
    return msg;
  }

  // ==================== Barn Animals (牧场) ====================

  String feedAnimal(int penIndex) {
    if (penIndex < 0 || penIndex >= state.pens.length) return '栏位无效';
    final pen = state.pens[penIndex];
    if (pen.isEmpty) return '该畜栏为空';
    final feedQty = state.inventory['feed'] ?? 0;
    if (feedQty <= 0) return '饲料不足，请先在集市补货';

    final nextInv = Map<String, int>.from(state.inventory)
      ..['feed'] = feedQty - 1;
    final nextPens = [...state.pens];
    nextPens[penIndex] = pen.copyWith(
      fed: true,
      mood: (pen.mood + 10).clamp(0, 100),
      productReady: true,
    );
    final msg = '🌾 已投喂 ${pen.nickname}，产出已就绪！';
    state = state.copyWith(
      rev: state.rev + 1,
      inventory: nextInv,
      pens: nextPens,
      lastActionMessage: msg,
    );
    return msg;
  }

  String petAnimal(int penIndex) {
    if (penIndex < 0 || penIndex >= state.pens.length) return '栏位无效';
    final pen = state.pens[penIndex];
    if (pen.isEmpty) return '该畜栏为空';
    final nextPens = [...state.pens];
    nextPens[penIndex] = pen.copyWith(
      petted: true,
      mood: (pen.mood + 12).clamp(0, 100),
    );
    final msg = '💕 抚摸了 ${pen.nickname}，心情值升至 ${nextPens[penIndex].mood}%！';
    state = state.copyWith(
      rev: state.rev + 1,
      pens: nextPens,
      lastActionMessage: msg,
    );
    return msg;
  }

  String collectAnimal(int penIndex) {
    if (penIndex < 0 || penIndex >= state.pens.length) return '栏位无效';
    final pen = state.pens[penIndex];
    if (pen.isEmpty || !pen.productReady) return '暂时还没有可收取的产物';
    final def = DemoSeed.animals.firstWhere((a) => a.id == pen.animalId);
    final qty = pen.mood >= 90 ? 2 : 1;

    final nextInv = Map<String, int>.from(state.inventory);
    nextInv[def.productId] = (nextInv[def.productId] ?? 0) + qty;
    final nextPens = [...state.pens];
    nextPens[penIndex] = pen.copyWith(productReady: false, fed: false);

    final msg = '🧺 收取了 ${def.productEmoji} ${def.productName} ×$qty！';
    state = state.copyWith(
      rev: state.rev + 1,
      inventory: nextInv,
      pens: nextPens,
      lastActionMessage: msg,
    );
    return msg;
  }

  String buyAnimal(String animalId) {
    final emptyIdx = state.pens.indexWhere((p) => p.unlocked && p.isEmpty);
    if (emptyIdx < 0) return '牧场栏位已满！';
    final def = DemoSeed.animals.where((a) => a.id == animalId).firstOrNull;
    if (def == null) return '未知动物';
    if (state.coins < def.buyCost) return 'D币不足（需要 ${def.buyCost} D币）';

    ref.read(sessionProvider.notifier).adjustCoins(-def.buyCost);
    final nextPens = [...state.pens];
    nextPens[emptyIdx] = nextPens[emptyIdx].copyWith(
      animalId: def.id,
      nickname: '${def.name}#${emptyIdx + 1}',
      mood: 80,
      fed: true,
      productReady: false,
    );
    final msg = '🎉 领养了 ${def.emoji} ${def.name}！';
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins - def.buyCost,
      pens: nextPens,
      lastActionMessage: msg,
    );
    return msg;
  }

  // ==================== Fishing (码头钓鱼) ====================

  FishCatch? goFishing({bool useBait = false}) {
    if (state.energy < 6) {
      state = state.copyWith(lastActionMessage: '体力不足（钓鱼需 6 点体力）');
      return null;
    }
    if (state.fishToday >= state.maxFishPerDay) {
      state = state.copyWith(lastActionMessage: '今日钓鱼已达 80 竿上限，明日再来！');
      return null;
    }

    final nextInv = Map<String, int>.from(state.inventory);
    var baitBonus = 1.0;
    if (useBait && (nextInv['bait'] ?? 0) > 0) {
      nextInv['bait'] = (nextInv['bait'] ?? 1) - 1;
      baitBonus = 1.4;
    }

    final eligible = DemoSeed.fishCatalog
        .where((f) => f.minRodLevel <= state.rodLevel)
        .toList();
    final isRain = state.weather == IslandWeather.rainy;

    // Weighted random pick favoring rarer fish with rain & bait
    final weights = eligible.map((f) {
      var w = switch (f.rarity) {
        '普通' => 50.0,
        '稀有' => 24.0 * baitBonus,
        '史诗' => 10.0 * baitBonus,
        _ => 4.0 * baitBonus,
      };
      if (isRain && f.rainBonus) w *= 1.5;
      return w;
    }).toList();
    final totalW = weights.reduce((a, b) => a + b);
    var roll = _rng.nextDouble() * totalW;
    var picked = eligible.first;
    for (var i = 0; i < eligible.length; i++) {
      roll -= weights[i];
      if (roll <= 0) {
        picked = eligible[i];
        break;
      }
    }

    final weightKg =
        double.parse((0.8 + _rng.nextDouble() * 14.0).toStringAsFixed(1));
    final price = (picked.basePrice * (0.9 + _rng.nextDouble() * 0.35)).round();
    final catchItem = FishCatch(
      fishId: picked.id,
      name: picked.name,
      emoji: picked.emoji,
      rarity: picked.rarity,
      weightKg: weightKg,
      price: price,
      caughtAt: DateTime.now(),
      isRecord: picked.rarity == '史诗' || picked.rarity == '传说',
    );

    nextInv[picked.id] = (nextInv[picked.id] ?? 0) + 1;
    final catches = [catchItem, ...state.recentCatches].take(12).toList();
    state = state.copyWith(
      rev: state.rev + 1,
      energy: state.energy - 6,
      fishToday: state.fishToday + 1,
      inventory: nextInv,
      recentCatches: catches,
      lastActionMessage:
          '🎣 钓到 [${picked.rarity}] ${picked.emoji}${picked.name}（${weightKg}kg，约 $price D币）',
    );
    return catchItem;
  }

  // ==================== Mining (矿洞挖矿 30层) ====================

  String mineOre({bool useBomb = false}) {
    final mine = state.mine;
    final energyCost = useBomb ? 4 : 5;
    if (state.energy < energyCost) return '体力不足（挖矿需 $energyCost 点体力）';
    if (!useBomb && mine.minesToday >= mine.maxMinesPerDay) {
      return '今日挖矿已达 100 次上限';
    }
    if (useBomb && mine.bombsToday >= mine.maxBombsPerDay) {
      return '今日炸药已达 10 次上限';
    }

    final nextInv = Map<String, int>.from(state.inventory);
    if (useBomb) {
      if ((nextInv['bomb'] ?? 0) <= 0) return '仓库里没有矿洞炸药，先去加工坊合成吧！';
      nextInv['bomb'] = (nextInv['bomb'] ?? 1) - 1;
    }

    final eligible = DemoSeed.ores
        .where((o) => o.minFloor <= mine.currentFloor)
        .toList();
    final hits = useBomb ? 3 : 1;
    final finds = <String>[];
    for (var i = 0; i < hits; i++) {
      // Deeper floors & snowy weather boost rare gems
      final pickIdx = (state.weather == IslandWeather.snowy && _rng.nextDouble() < 0.45)
          ? eligible.length - 1
          : _rng.nextInt(eligible.length);
      final ore = eligible[pickIdx];
      final qty = 1 + (_rng.nextDouble() < 0.35 ? 1 : 0);
      nextInv[ore.id] = (nextInv[ore.id] ?? 0) + qty;
      finds.add('${ore.emoji} ${ore.name} ×$qty');
    }

    final foundLadder = mine.ladderFound ||
        (mine.currentFloor < mine.maxAllowedFloor &&
            _rng.nextDouble() < (useBomb ? 0.85 : 0.42));
    if (foundLadder && !mine.ladderFound) {
      finds.add('🪜 发现通往第 ${mine.currentFloor + 1} 层的梯子！');
    }

    final nextMine = mine.copyWith(
      minesToday: mine.minesToday + (useBomb ? 0 : 1),
      bombsToday: mine.bombsToday + (useBomb ? 1 : 0),
      ladderFound: foundLadder,
      maxUnlockedFloor: foundLadder
          ? max(mine.maxUnlockedFloor, min(30, mine.currentFloor + 1))
          : mine.maxUnlockedFloor,
      recentFinds: [...finds, ...mine.recentFinds].take(8).toList(),
    );

    final msg = '${useBomb ? '💥 炸矿收获' : '⛏️ 第 ${mine.currentFloor} 层挖到'}：${finds.join('、')}';
    state = state.copyWith(
      rev: state.rev + 1,
      energy: state.energy - energyCost,
      inventory: nextInv,
      mine: nextMine,
      lastActionMessage: msg,
    );
    return msg;
  }

  String descendMineFloor() {
    final mine = state.mine;
    if (mine.currentFloor >= mine.maxAllowedFloor) {
      return '当前镐子 Lv${state.pickaxeLevel} 最深支持 ${mine.maxAllowedFloor} 层，升级镐子可继续下潜！';
    }
    if (!mine.ladderFound && mine.currentFloor >= mine.maxUnlockedFloor) {
      return '请先在本层挖出梯子 🪜';
    }
    final nextFloor = mine.currentFloor + 1;
    state = state.copyWith(
      rev: state.rev + 1,
      mine: mine.copyWith(
        currentFloor: nextFloor,
        maxUnlockedFloor: max(mine.maxUnlockedFloor, nextFloor),
        ladderFound: nextFloor < mine.maxUnlockedFloor,
      ),
      lastActionMessage: '🪜 已下潜至矿洞第 $nextFloor 层',
    );
    return '已下潜至矿洞第 $nextFloor 层';
  }

  // ==================== Crafting & Market (加工坊 & 动态集市) ====================

  String craftItem(String recipeId) {
    final recipe =
        DemoSeed.craftRecipes.where((r) => r.id == recipeId).firstOrNull;
    if (recipe == null) return '未知配方';
    final nextInv = Map<String, int>.from(state.inventory);

    for (final req in recipe.ingredients.entries) {
      if ((nextInv[req.key] ?? 0) < req.value) {
        final meta = DemoSeed.itemMetaMap[req.key];
        return '材料不足：需要 ${meta?.name ?? req.key} ×${req.value}';
      }
    }
    for (final req in recipe.ingredients.entries) {
      nextInv[req.key] = (nextInv[req.key] ?? 0) - req.value;
    }
    nextInv[recipe.outputId] = (nextInv[recipe.outputId] ?? 0) + 1;

    final msg = '✨ 加工成功：获得 ${recipe.emoji} ${recipe.name}（溢价 +${recipe.bonusPercent}%）';
    state = state.copyWith(
      rev: state.rev + 1,
      inventory: nextInv,
      lastActionMessage: msg,
    );
    return msg;
  }

  String sellItem(String itemId, int qty) {
    final owned = state.inventory[itemId] ?? 0;
    if (qty <= 0 || owned < qty) return '库存不足';
    final marketItem =
        state.marketItems.where((m) => m.id == itemId).firstOrNull;
    final meta = DemoSeed.itemMetaMap[itemId];
    final unitPrice = marketItem?.currentPrice ?? meta?.basePrice ?? 300;
    final earn = unitPrice * qty;

    final nextInv = Map<String, int>.from(state.inventory);
    nextInv[itemId] = owned - qty;
    if (nextInv[itemId] == 0) nextInv.remove(itemId);

    ref.read(sessionProvider.notifier).adjustCoins(earn);
    final msg = '💰 卖出 ${meta?.emoji ?? ''}${meta?.name ?? itemId} ×$qty，入账 $earn D币';
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins + earn,
      inventory: nextInv,
      lastActionMessage: msg,
    );
    return msg;
  }

  String buySupply(String supplyId, int qty) {
    final meta = DemoSeed.itemMetaMap[supplyId];
    if (meta == null || qty <= 0) return '未知补给品';
    final cost = meta.basePrice * qty;
    if (state.coins < cost) return 'D币不足（需要 $cost D币）';

    ref.read(sessionProvider.notifier).adjustCoins(-cost);
    final nextInv = Map<String, int>.from(state.inventory);
    nextInv[supplyId] = (nextInv[supplyId] ?? 0) + qty;
    final msg = '🛒 购入 ${meta.emoji}${meta.name} ×$qty（-$cost D币）';
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins - cost,
      inventory: nextInv,
      lastActionMessage: msg,
    );
    return msg;
  }

  // ==================== Energy, Upgrades, Butler & Neighbors ====================

  String drinkCoffee() {
    if (state.coffeeUsedToday >= 3) return '今天已经喝满 3 杯咖啡啦，注意心跳 ☕';
    const cost = 15000;
    if (state.coins < cost) return 'D币不足（15,000 D币/杯）';
    ref.read(sessionProvider.notifier).adjustCoins(-cost);
    final nextEnergy = (state.energy + 60).clamp(0, state.maxEnergy);
    final msg = '☕ 吨吨吨喝下一杯冰美式，体力恢复至 $nextEnergy/${state.maxEnergy}';
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins - cost,
      energy: nextEnergy,
      coffeeUsedToday: state.coffeeUsedToday + 1,
      lastActionMessage: msg,
    );
    return msg;
  }

  String upgradeTool(String toolKind) {
    const cost = 18000;
    if (state.coins < cost) return 'D币不足（升级需要 $cost D币）';

    switch (toolKind) {
      case 'rod':
        if (state.rodLevel >= 4) return '鱼竿已满级 Lv4';
        ref.read(sessionProvider.notifier).adjustCoins(-cost);
        final lv = state.rodLevel + 1;
        state = state.copyWith(
          rev: state.rev + 1,
          coins: state.coins - cost,
          rodLevel: lv,
          lastActionMessage: '🎣 鱼竿升级至 Lv$lv，解锁更稀有鱼种！',
        );
        return state.lastActionMessage!;
      case 'pick':
        if (state.pickaxeLevel >= 4) return '矿镐已满级 Lv4';
        ref.read(sessionProvider.notifier).adjustCoins(-cost);
        final lv = state.pickaxeLevel + 1;
        final maxDepth = [8, 16, 24, 30][lv - 1];
        state = state.copyWith(
          rev: state.rev + 1,
          coins: state.coins - cost,
          pickaxeLevel: lv,
          mine: state.mine.copyWith(
            pickaxeLevel: lv,
            maxAllowedFloor: maxDepth,
          ),
          lastActionMessage: '⛏️ 矿镐升级至 Lv$lv，最深可下潜 $maxDepth 层！',
        );
        return state.lastActionMessage!;
      case 'spr':
        if (state.sprinklerLevel >= 3) return '洒水器已满级 Lv3';
        ref.read(sessionProvider.notifier).adjustCoins(-cost);
        final lv = state.sprinklerLevel + 1;
        state = state.copyWith(
          rev: state.rev + 1,
          coins: state.coins - cost,
          sprinklerLevel: lv,
          lastActionMessage: '💦 洒水器升级至 Lv$lv，自动覆盖前 ${lv * 8} 块农田！',
        );
        return state.lastActionMessage!;
      case 'house':
        if (state.houseLevel >= 4) return '海景木屋已满级 Lv4';
        ref.read(sessionProvider.notifier).adjustCoins(-cost);
        final lv = state.houseLevel + 1;
        final maxEn = 100 + 20 * lv;
        state = state.copyWith(
          rev: state.rev + 1,
          coins: state.coins - cost,
          houseLevel: lv,
          maxEnergy: maxEn,
          energy: maxEn,
          lastActionMessage: '🏠 海景木屋升级至 Lv$lv，体力上限提升至 $maxEn！',
        );
        return state.lastActionMessage!;
      default:
        return '未知升级项目';
    }
  }

  void toggleButler() {
    final next = !state.butler.hired;
    state = state.copyWith(
      butler: state.butler.copyWith(hired: next),
      lastActionMessage: next ? '🤖 挂机管家已上岗巡岛' : '挂机管家已休假',
    );
  }

  String claimButlerRewards() {
    final pending = state.butler.pendingCoins;
    if (pending <= 0) return '管家暂时没有新的结算收益';
    ref.read(sessionProvider.notifier).adjustCoins(pending);
    final msg = '🤖 已领取管家代收收益 +$pending D币！';
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins + pending,
      butler: state.butler.copyWith(
        pendingCoins: 0,
        pendingSummary: '本轮收益已结清，正在继续巡岛',
      ),
      lastActionMessage: msg,
    );
    return msg;
  }

  String visitNeighborHelp(int neighborId) {
    final idx = state.neighbors.indexWhere((n) => n.userId == neighborId);
    if (idx < 0) return '找不到这位邻居';
    final n = state.neighbors[idx];
    if (n.helpedToday) return '今天已经帮 ${n.name} 照料过啦';

    const bonus = 880;
    ref.read(sessionProvider.notifier).adjustCoins(bonus);
    final nextNeighbors = [...state.neighbors];
    nextNeighbors[idx] = n.copyWith(
      helpedToday: true,
      affinity: n.affinity + 5,
    );
    final msg = '🤝 帮 ${n.name} 浇水除草，好感度 +5，获赠答谢礼 $bonus D币！';
    state = state.copyWith(
      rev: state.rev + 1,
      coins: state.coins + bonus,
      neighbors: nextNeighbors,
      lastActionMessage: msg,
    );
    return msg;
  }

  String visitNeighborSteal(int neighborId) {
    final idx = state.neighbors.indexWhere((n) => n.userId == neighborId);
    if (idx < 0) return '找不到这位邻居';
    final n = state.neighbors[idx];
    if (n.matureCount <= 0) return '${n.name} 的成熟作物已经被搬空啦';

    final winBattle = _rng.nextInt(100) + 35 > n.guardPower;
    final nextNeighbors = [...state.neighbors];
    if (winBattle) {
      final loot = 1400 + _rng.nextInt(1800);
      ref.read(sessionProvider.notifier).adjustCoins(loot);
      nextNeighbors[idx] = n.copyWith(matureCount: n.matureCount - 1);
      final msg = '🐟 大肥鱼擂台胜利！顺走 ${n.name} 的成熟草莓折现 +$loot D币！';
      state = state.copyWith(
        rev: state.rev + 1,
        coins: state.coins + loot,
        neighbors: nextNeighbors,
        lastActionMessage: msg,
      );
      return msg;
    } else {
      final msg = '🛡️ 偷菜被 ${n.name} 的守家大肥鱼发现并劝退，下次强化装备再来！';
      state = state.copyWith(lastActionMessage: msg);
      return msg;
    }
  }

  /// Advance to next Island Day (4h cycle): rotates season/weather, grows crops, fluctuates market.
  void advanceIslandDay() {
    var nextDay = state.islandDay + 1;
    var nextSeason = state.season;
    if (nextDay > 12) {
      nextDay = 1;
      final seasons = IslandSeason.values;
      nextSeason = seasons[(seasons.indexOf(state.season) + 1) % seasons.length];
    }
    final weathers = nextSeason == IslandSeason.winter
        ? IslandWeather.values
        : [IslandWeather.sunny, IslandWeather.rainy, IslandWeather.windy];
    final nextWeather = weathers[_rng.nextInt(weathers.length)];

    // Grow planted crops and refresh market prices
    final nextPlots = state.plots.map((p) {
      if (p.isEmpty || p.ready) return p;
      final nextProgress = (p.progress + 0.55).clamp(0.0, 1.0);
      return p.copyWith(
        progress: nextProgress,
        ready: nextProgress >= 1.0,
        watered: nextWeather == IslandWeather.rainy ? true : p.watered,
      );
    }).toList();

    final nextMarket = state.marketItems.map((m) {
      final deltaPct = -18 + _rng.nextInt(44); // -18% .. +25%
      final nextPrice = max(50, (m.basePrice * (100 + deltaPct) / 100).round());
      final nextTrend = [...m.trend.skip(1), nextPrice];
      return m.copyWith(
        currentPrice: nextPrice,
        changePercent: deltaPct,
        trend: nextTrend,
      );
    }).toList();

    final nextButler = state.butler.hired
        ? state.butler.copyWith(
            pendingCoins: state.butler.pendingCoins + 1850 + _rng.nextInt(1400),
            pendingSummary: '第 $nextDay 岛日巡岛完成，点击一键结算',
          )
        : state.butler;

    state = state.copyWith(
      rev: state.rev + 1,
      islandDay: nextDay,
      season: nextSeason,
      weather: nextWeather,
      energy: state.maxEnergy,
      coffeeUsedToday: 0,
      fishToday: 0,
      plots: nextPlots,
      marketItems: nextMarket,
      butler: nextButler,
      mine: state.mine.copyWith(minesToday: 0, bombsToday: 0),
      lastActionMessage:
          '🌅 进入 ${nextSeason.label}季第 $nextDay 岛日 · 天气：${nextWeather.emoji}${nextWeather.label}（体力已回满）',
    );
  }
}

final fishValleyProvider =
    NotifierProvider<FishValleyNotifier, FishValleyState>(
      FishValleyNotifier.new,
    );
