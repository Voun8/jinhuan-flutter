enum IslandSeason {
  spring('春', '🌸'),
  summer('夏', '☀️'),
  autumn('秋', '🍁'),
  winter('冬', '❄️');

  const IslandSeason(this.label, this.emoji);
  final String label;
  final String emoji;
}

enum IslandWeather {
  sunny('晴', '☀️', '作物心情舒畅，适合出岛采风'),
  rainy('雨', '🌧️', '自动浇水 · 稀有鱼权重 ×1.5'),
  windy('风', '🍃', '蟹笼产量翻倍 · 集市波动加剧'),
  snowy('雪', '❄️', '冬季专属 · 矿洞高价宝石 ×1.6');

  const IslandWeather(this.label, this.emoji, this.bonusText);
  final String label;
  final String emoji;
  final String bonusText;
}

class CropDef {
  const CropDef({
    required this.id,
    required this.name,
    required this.emoji,
    required this.seedCost,
    required this.sellPrice,
    required this.growMinutes,
    required this.seasons,
    this.regrows = false,
    this.energyRestore = 12,
  });

  final String id;
  final String name;
  final String emoji;
  final int seedCost;
  final int sellPrice;
  final int growMinutes;
  final List<IslandSeason> seasons;
  final bool regrows;
  final int energyRestore;
}

class CropPlot {
  const CropPlot({
    required this.index,
    this.unlocked = true,
    this.cropId,
    this.plantedAt,
    this.progress = 0.0,
    this.watered = false,
    this.quality = 0,
    this.ready = false,
  });

  final int index;
  final bool unlocked;
  final String? cropId;
  final DateTime? plantedAt;
  final double progress; // 0.0..1.0
  final bool watered;
  final int quality; // 0 normal, 1 silver, 2 gold
  final bool ready;

  bool get isEmpty => cropId == null;

  CropPlot copyWith({
    int? index,
    bool? unlocked,
    String? cropId,
    bool clearCrop = false,
    DateTime? plantedAt,
    double? progress,
    bool? watered,
    int? quality,
    bool? ready,
  }) {
    return CropPlot(
      index: index ?? this.index,
      unlocked: unlocked ?? this.unlocked,
      cropId: clearCrop ? null : (cropId ?? this.cropId),
      plantedAt: clearCrop ? null : (plantedAt ?? this.plantedAt),
      progress: progress ?? this.progress,
      watered: watered ?? this.watered,
      quality: quality ?? this.quality,
      ready: ready ?? this.ready,
    );
  }
}

class AnimalDef {
  const AnimalDef({
    required this.id,
    required this.name,
    required this.emoji,
    required this.buyCost,
    required this.productId,
    required this.productName,
    required this.productEmoji,
    required this.basePrice,
  });

  final String id;
  final String name;
  final String emoji;
  final int buyCost;
  final String productId;
  final String productName;
  final String productEmoji;
  final int basePrice;
}

class AnimalPen {
  const AnimalPen({
    required this.index,
    this.unlocked = true,
    this.animalId,
    this.nickname = '',
    this.mood = 80,
    this.fed = false,
    this.petted = false,
    this.productReady = false,
  });

  final int index;
  final bool unlocked;
  final String? animalId;
  final String nickname;
  final int mood; // 0..100
  final bool fed;
  final bool petted;
  final bool productReady;

  bool get isEmpty => animalId == null;

  AnimalPen copyWith({
    int? index,
    bool? unlocked,
    String? animalId,
    bool clearAnimal = false,
    String? nickname,
    int? mood,
    bool? fed,
    bool? petted,
    bool? productReady,
  }) {
    return AnimalPen(
      index: index ?? this.index,
      unlocked: unlocked ?? this.unlocked,
      animalId: clearAnimal ? null : (animalId ?? this.animalId),
      nickname: nickname ?? this.nickname,
      mood: mood ?? this.mood,
      fed: fed ?? this.fed,
      petted: petted ?? this.petted,
      productReady: productReady ?? this.productReady,
    );
  }
}

class FishDef {
  const FishDef({
    required this.id,
    required this.name,
    required this.emoji,
    required this.rarity,
    required this.basePrice,
    this.minRodLevel = 1,
    this.rainBonus = false,
  });

  final String id;
  final String name;
  final String emoji;
  final String rarity; // '普通' | '稀有' | '史诗' | '传说'
  final int basePrice;
  final int minRodLevel;
  final bool rainBonus;
}

class FishCatch {
  const FishCatch({
    required this.fishId,
    required this.name,
    required this.emoji,
    required this.rarity,
    required this.weightKg,
    required this.price,
    required this.caughtAt,
    this.isRecord = false,
  });

  final String fishId;
  final String name;
  final String emoji;
  final String rarity;
  final double weightKg;
  final int price;
  final DateTime caughtAt;
  final bool isRecord;
}

class OreDef {
  const OreDef({
    required this.id,
    required this.name,
    required this.emoji,
    required this.minFloor,
    required this.basePrice,
  });

  final String id;
  final String name;
  final String emoji;
  final int minFloor;
  final int basePrice;
}

class MineFloorState {
  const MineFloorState({
    this.currentFloor = 1,
    this.maxUnlockedFloor = 5,
    this.maxAllowedFloor = 16,
    this.pickaxeLevel = 2,
    this.minesToday = 8,
    this.maxMinesPerDay = 100,
    this.bombsToday = 1,
    this.maxBombsPerDay = 10,
    this.ladderFound = true,
    this.recentFinds = const [],
  });

  final int currentFloor;
  final int maxUnlockedFloor;
  final int maxAllowedFloor; // Lv1:8, Lv2:16, Lv3:24, Lv4:30
  final int pickaxeLevel;
  final int minesToday;
  final int maxMinesPerDay;
  final int bombsToday;
  final int maxBombsPerDay;
  final bool ladderFound;
  final List<String> recentFinds;

  MineFloorState copyWith({
    int? currentFloor,
    int? maxUnlockedFloor,
    int? maxAllowedFloor,
    int? pickaxeLevel,
    int? minesToday,
    int? maxMinesPerDay,
    int? bombsToday,
    int? maxBombsPerDay,
    bool? ladderFound,
    List<String>? recentFinds,
  }) {
    return MineFloorState(
      currentFloor: currentFloor ?? this.currentFloor,
      maxUnlockedFloor: maxUnlockedFloor ?? this.maxUnlockedFloor,
      maxAllowedFloor: maxAllowedFloor ?? this.maxAllowedFloor,
      pickaxeLevel: pickaxeLevel ?? this.pickaxeLevel,
      minesToday: minesToday ?? this.minesToday,
      maxMinesPerDay: maxMinesPerDay ?? this.maxMinesPerDay,
      bombsToday: bombsToday ?? this.bombsToday,
      maxBombsPerDay: maxBombsPerDay ?? this.maxBombsPerDay,
      ladderFound: ladderFound ?? this.ladderFound,
      recentFinds: recentFinds ?? this.recentFinds,
    );
  }
}

class CraftRecipe {
  const CraftRecipe({
    required this.id,
    required this.name,
    required this.emoji,
    required this.category,
    required this.ingredients,
    required this.outputId,
    required this.outputPrice,
    this.bonusPercent = 30,
  });

  final String id;
  final String name;
  final String emoji;
  final String category; // '料理' | '工坊' | '珠宝'
  final Map<String, int> ingredients;
  final String outputId;
  final int outputPrice;
  final int bonusPercent;
}

class MarketItem {
  const MarketItem({
    required this.id,
    required this.name,
    required this.emoji,
    required this.category,
    required this.basePrice,
    required this.currentPrice,
    required this.changePercent,
    this.trend = const [],
  });

  final String id;
  final String name;
  final String emoji;
  final String category; // '作物' | '畜产' | '渔获' | '矿产' | '加工品'
  final int basePrice;
  final int currentPrice;
  final int changePercent;
  final List<int> trend;

  MarketItem copyWith({
    int? currentPrice,
    int? changePercent,
    List<int>? trend,
  }) {
    return MarketItem(
      id: id,
      name: name,
      emoji: emoji,
      category: category,
      basePrice: basePrice,
      currentPrice: currentPrice ?? this.currentPrice,
      changePercent: changePercent ?? this.changePercent,
      trend: trend ?? this.trend,
    );
  }
}

class NeighborIsland {
  const NeighborIsland({
    required this.userId,
    required this.name,
    this.avatar,
    required this.level,
    required this.guardPower,
    required this.matureCount,
    this.canSteal = true,
    this.helpedToday = false,
    this.affinity = 20,
    this.specialty = '草莓园',
  });

  final int userId;
  final String name;
  final String? avatar;
  final int level;
  final int guardPower;
  final int matureCount;
  final bool canSteal;
  final bool helpedToday;
  final int affinity;
  final String specialty;

  NeighborIsland copyWith({
    int? matureCount,
    bool? canSteal,
    bool? helpedToday,
    int? affinity,
  }) {
    return NeighborIsland(
      userId: userId,
      name: name,
      avatar: avatar,
      level: level,
      guardPower: guardPower,
      matureCount: matureCount ?? this.matureCount,
      canSteal: canSteal ?? this.canSteal,
      helpedToday: helpedToday ?? this.helpedToday,
      affinity: affinity ?? this.affinity,
      specialty: specialty,
    );
  }
}

class IdleButlerState {
  const IdleButlerState({
    this.hired = true,
    this.feePercent = 8,
    this.pendingCoins = 4280,
    this.pendingSummary = '自动收菜 6 份 · 代喂牧场 3 次',
    this.autoHarvest = true,
    this.autoFeed = true,
    this.autoSell = false,
  });

  final bool hired;
  final int feePercent;
  final int pendingCoins;
  final String pendingSummary;
  final bool autoHarvest;
  final bool autoFeed;
  final bool autoSell;

  IdleButlerState copyWith({
    bool? hired,
    int? feePercent,
    int? pendingCoins,
    String? pendingSummary,
    bool? autoHarvest,
    bool? autoFeed,
    bool? autoSell,
  }) {
    return IdleButlerState(
      hired: hired ?? this.hired,
      feePercent: feePercent ?? this.feePercent,
      pendingCoins: pendingCoins ?? this.pendingCoins,
      pendingSummary: pendingSummary ?? this.pendingSummary,
      autoHarvest: autoHarvest ?? this.autoHarvest,
      autoFeed: autoFeed ?? this.autoFeed,
      autoSell: autoSell ?? this.autoSell,
    );
  }
}

class FishValleyState {
  const FishValleyState({
    this.rev = 1,
    this.islandDay = 7,
    this.season = IslandSeason.spring,
    this.weather = IslandWeather.sunny,
    this.energy = 118,
    this.maxEnergy = 140,
    this.coins = 1280520,
    this.welcomeGiftClaimed = false,
    this.coffeeUsedToday = 0,
    this.houseLevel = 2,
    this.rodLevel = 2,
    this.pickaxeLevel = 2,
    this.sprinklerLevel = 1,
    this.warehouseLevel = 2,
    this.warehouseCapacity = 18,
    this.plots = const [],
    this.pens = const [],
    this.inventory = const {},
    this.recentCatches = const [],
    this.mine = const MineFloorState(),
    this.marketItems = const [],
    this.neighbors = const [],
    this.butler = const IdleButlerState(),
    this.fishToday = 6,
    this.maxFishPerDay = 80,
    this.lastActionMessage,
  });

  final int rev;
  final int islandDay; // 1..12 per season
  final IslandSeason season;
  final IslandWeather weather;
  final int energy;
  final int maxEnergy;
  final int coins;
  final bool welcomeGiftClaimed;
  final int coffeeUsedToday;
  final int houseLevel;
  final int rodLevel;
  final int pickaxeLevel;
  final int sprinklerLevel;
  final int warehouseLevel;
  final int warehouseCapacity;
  final List<CropPlot> plots;
  final List<AnimalPen> pens;
  final Map<String, int> inventory;
  final List<FishCatch> recentCatches;
  final MineFloorState mine;
  final List<MarketItem> marketItems;
  final List<NeighborIsland> neighbors;
  final IdleButlerState butler;
  final int fishToday;
  final int maxFishPerDay;
  final String? lastActionMessage;

  int get usedWarehouseSlots =>
      inventory.values.where((qty) => qty > 0).length;

  FishValleyState copyWith({
    int? rev,
    int? islandDay,
    IslandSeason? season,
    IslandWeather? weather,
    int? energy,
    int? maxEnergy,
    int? coins,
    bool? welcomeGiftClaimed,
    int? coffeeUsedToday,
    int? houseLevel,
    int? rodLevel,
    int? pickaxeLevel,
    int? sprinklerLevel,
    int? warehouseLevel,
    int? warehouseCapacity,
    List<CropPlot>? plots,
    List<AnimalPen>? pens,
    Map<String, int>? inventory,
    List<FishCatch>? recentCatches,
    MineFloorState? mine,
    List<MarketItem>? marketItems,
    List<NeighborIsland>? neighbors,
    IdleButlerState? butler,
    int? fishToday,
    int? maxFishPerDay,
    String? lastActionMessage,
  }) {
    return FishValleyState(
      rev: rev ?? this.rev,
      islandDay: islandDay ?? this.islandDay,
      season: season ?? this.season,
      weather: weather ?? this.weather,
      energy: energy ?? this.energy,
      maxEnergy: maxEnergy ?? this.maxEnergy,
      coins: coins ?? this.coins,
      welcomeGiftClaimed: welcomeGiftClaimed ?? this.welcomeGiftClaimed,
      coffeeUsedToday: coffeeUsedToday ?? this.coffeeUsedToday,
      houseLevel: houseLevel ?? this.houseLevel,
      rodLevel: rodLevel ?? this.rodLevel,
      pickaxeLevel: pickaxeLevel ?? this.pickaxeLevel,
      sprinklerLevel: sprinklerLevel ?? this.sprinklerLevel,
      warehouseLevel: warehouseLevel ?? this.warehouseLevel,
      warehouseCapacity: warehouseCapacity ?? this.warehouseCapacity,
      plots: plots ?? this.plots,
      pens: pens ?? this.pens,
      inventory: inventory ?? this.inventory,
      recentCatches: recentCatches ?? this.recentCatches,
      mine: mine ?? this.mine,
      marketItems: marketItems ?? this.marketItems,
      neighbors: neighbors ?? this.neighbors,
      butler: butler ?? this.butler,
      fishToday: fishToday ?? this.fishToday,
      maxFishPerDay: maxFishPerDay ?? this.maxFishPerDay,
      lastActionMessage: lastActionMessage ?? this.lastActionMessage,
    );
  }
}
