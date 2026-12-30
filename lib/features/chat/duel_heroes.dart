// 斗D主武将、皮肤与本地皮肤偏好数据。
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/widgets/jinhuan_cached_image.dart';
import '../../core/widgets/jinhuan_loading.dart';

class DuelHeroSkin {
  const DuelHeroSkin(
    this.name,
    this.id,
    this.faceX,
    this.faceY,
    this.faceWidth,
  );
  final String name;
  final String id;
  final double faceX;
  final double faceY;
  final double faceWidth;
}

class DuelHeroSkill {
  const DuelHeroSkill(this.name, this.info);
  final String name;
  final String info;
}

class DuelHeroInfo {
  const DuelHeroInfo({
    required this.name,
    required this.group,
    required this.hp,
    required this.skills,
    this.lord = false,
  });
  final String name;
  final String group;
  final int hp;
  final List<DuelHeroSkill> skills;
  final bool lord;
}

const duelHeroSkins = <String, List<DuelHeroSkin>>{
  "黄盖": [
    DuelHeroSkin("第一款", "001", 0.6, 0.39, 0.44),
    DuelHeroSkin("第二款", "002", 0.49, 0.32, 0.46),
    DuelHeroSkin("第三款", "003", 0.57, 0.32, 0.5),
  ],
  "刘备": [
    DuelHeroSkin("第一款", "004", 0.53, 0.31, 0.44),
    DuelHeroSkin("第二款", "005", 0.52, 0.26, 0.44),
    DuelHeroSkin("第三款", "006", 0.58, 0.35, 0.56),
    DuelHeroSkin("第四款", "007", 0.55, 0.33, 0.44),
  ],
  "周仓": [DuelHeroSkin("第一款", "008", 0.56, 0.32, 0.42)],
  "周瑜": [
    DuelHeroSkin("第一款", "009", 0.46, 0.27, 0.42),
    DuelHeroSkin("第二款", "010", 0.43, 0.24, 0.36),
    DuelHeroSkin("第三款", "011", 0.58, 0.25, 0.38),
    DuelHeroSkin("第四款", "012", 0.67, 0.22, 0.42),
    DuelHeroSkin("第五款", "184", 0.565, 0.33, 0.56),
  ],
  "张角": [
    DuelHeroSkin("第一款", "013", 0.53, 0.33, 0.4),
    DuelHeroSkin("第二款", "014", 0.59, 0.36, 0.32),
    DuelHeroSkin("第三款", "015", 0.59, 0.35, 0.5),
    DuelHeroSkin("第四款", "016", 0.52, 0.32, 0.42),
  ],
  "司马懿": [
    DuelHeroSkin("第一款", "017", 0.45, 0.29, 0.52),
    DuelHeroSkin("第二款", "018", 0.61, 0.27, 0.38),
    DuelHeroSkin("第三款", "019", 0.33, 0.28, 0.4),
    DuelHeroSkin("第四款", "020", 0.5, 0.42, 0.42),
  ],
  "左慈": [
    DuelHeroSkin("第一款", "021", 0.54, 0.275, 0.42),
    DuelHeroSkin("第二款", "022", 0.52, 0.31, 0.38),
    DuelHeroSkin("第三款", "023", 0.56, 0.39, 0.36),
    DuelHeroSkin("第四款", "024", 0.4, 0.3, 0.36),
  ],
  "甄姬": [
    DuelHeroSkin("第一款", "025", 0.57, 0.3, 0.38),
    DuelHeroSkin("第二款", "026", 0.61, 0.18, 0.34),
    DuelHeroSkin("第三款", "027", 0.58, 0.15, 0.36),
    DuelHeroSkin("第四款", "028", 0.47, 0.21, 0.4),
    DuelHeroSkin("第五款", "029", 0.58, 0.34, 0.38),
  ],
  "邓艾": [
    DuelHeroSkin("第一款", "030", 0.5, 0.33, 0.42),
    DuelHeroSkin("第二款", "031", 0.51, 0.33, 0.58),
    DuelHeroSkin("第三款", "032", 0.5, 0.31, 0.58),
    DuelHeroSkin("第四款", "033", 0.43, 0.27, 0.38),
  ],
  "周泰": [
    DuelHeroSkin("第一款", "034", 0.6, 0.33, 0.44),
    DuelHeroSkin("第二款", "035", 0.43, 0.35, 0.56),
    DuelHeroSkin("第三款", "036", 0.62, 0.21, 0.6),
    DuelHeroSkin("第四款", "037", 0.49, 0.24, 0.56),
  ],
  "曹操": [
    DuelHeroSkin("第一款", "038", 0.48, 0.31, 0.46),
    DuelHeroSkin("第二款", "039", 0.46, 0.24, 0.38),
    DuelHeroSkin("第三款", "040", 0.47, 0.24, 0.38),
    DuelHeroSkin("第四款", "041", 0.54, 0.24, 0.36),
  ],
  "小乔": [
    DuelHeroSkin("第一款", "042", 0.48, 0.26, 0.5),
    DuelHeroSkin("第二款", "043", 0.62, 0.28, 0.4),
    DuelHeroSkin("第三款", "044", 0.51, 0.34, 0.4),
  ],
  "大乔": [
    DuelHeroSkin("第一款", "045", 0.46, 0.27, 0.44),
    DuelHeroSkin("第二款", "046", 0.5, 0.27, 0.36),
    DuelHeroSkin("第三款", "047", 0.53, 0.34, 0.46),
    DuelHeroSkin("第四款", "048", 0.53, 0.27, 0.4),
  ],
  "夏侯惇": [
    DuelHeroSkin("第一款", "049", 0.53, 0.27, 0.5),
    DuelHeroSkin("第二款", "050", 0.58, 0.26, 0.55),
    DuelHeroSkin("第三款", "051", 0.59, 0.25, 0.4),
  ],
  "张辽": [
    DuelHeroSkin("第一款", "052", 0.59, 0.24, 0.32),
    DuelHeroSkin("第二款", "053", 0.52, 0.24, 0.36),
    DuelHeroSkin("第三款", "054", 0.48, 0.27, 0.46),
  ],
  "许褚": [
    DuelHeroSkin("第一款", "055", 0.63, 0.25, 0.46),
    DuelHeroSkin("第二款", "056", 0.48, 0.27, 0.42),
    DuelHeroSkin("第三款", "057", 0.54, 0.34, 0.52),
  ],
  "郭嘉": [
    DuelHeroSkin("第一款", "058", 0.62, 0.29, 0.4),
    DuelHeroSkin("第二款", "059", 0.54, 0.22, 0.4),
    DuelHeroSkin("第三款", "060", 0.62, 0.24, 0.42),
  ],
  "曹仁": [
    DuelHeroSkin("第一款", "061", 0.52, 0.32, 0.44),
    DuelHeroSkin("第二款", "062", 0.53, 0.2, 0.34),
    DuelHeroSkin("第三款", "063", 0.59, 0.27, 0.46),
  ],
  "徐晃": [
    DuelHeroSkin("第一款", "064", 0.61, 0.21, 0.36),
    DuelHeroSkin("第二款", "065", 0.5, 0.35, 0.48),
    DuelHeroSkin("第三款", "066", 0.59, 0.34, 0.4),
  ],
  "夏侯渊": [
    DuelHeroSkin("第一款", "067", 0.4, 0.24, 0.32),
    DuelHeroSkin("第二款", "068", 0.45, 0.29, 0.45),
    DuelHeroSkin("第三款", "069", 0.57, 0.25, 0.36),
  ],
  "荀彧": [
    DuelHeroSkin("第一款", "070", 0.64, 0.27, 0.44),
    DuelHeroSkin("第二款", "071", 0.48, 0.26, 0.44),
    DuelHeroSkin("第三款", "072", 0.45, 0.27, 0.36),
  ],
  "典韦": [
    DuelHeroSkin("第一款", "073", 0.51, 0.32, 0.46),
    DuelHeroSkin("第二款", "074", 0.56, 0.25, 0.55),
    DuelHeroSkin("第三款", "075", 0.5, 0.25, 0.38),
  ],
  "曹丕": [
    DuelHeroSkin("第一款", "076", 0.52, 0.24, 0.38),
    DuelHeroSkin("第二款", "077", 0.52, 0.2, 0.4),
    DuelHeroSkin("第三款", "078", 0.56, 0.27, 0.45),
  ],
  "张郃": [
    DuelHeroSkin("第一款", "079", 0.43, 0.21, 0.42),
    DuelHeroSkin("第二款", "080", 0.53, 0.34, 0.4),
    DuelHeroSkin("第三款", "081", 0.45, 0.33, 0.44),
  ],
  "关羽": [
    DuelHeroSkin("第一款", "082", 0.44, 0.23, 0.38),
    DuelHeroSkin("第二款", "083", 0.5, 0.25, 0.38),
    DuelHeroSkin("第三款", "084", 0.45, 0.33, 0.42),
  ],
  "张飞": [
    DuelHeroSkin("第一款", "085", 0.39, 0.31, 0.36),
    DuelHeroSkin("第二款", "086", 0.56, 0.41, 0.46),
    DuelHeroSkin("第三款", "087", 0.38, 0.28, 0.38),
  ],
  "诸葛亮": [
    DuelHeroSkin("第一款", "088", 0.42, 0.26, 0.36),
    DuelHeroSkin("第二款", "089", 0.51, 0.31, 0.38),
    DuelHeroSkin("第三款", "090", 0.45, 0.33, 0.46),
  ],
  "赵云": [
    DuelHeroSkin("第一款", "091", 0.54, 0.17, 0.34),
    DuelHeroSkin("第二款", "092", 0.53, 0.3, 0.46),
    DuelHeroSkin("第三款", "093", 0.5, 0.23, 0.34),
  ],
  "马超": [
    DuelHeroSkin("第一款", "094", 0.51, 0.27, 0.42),
    DuelHeroSkin("第二款", "095", 0.53, 0.25, 0.36),
    DuelHeroSkin("第三款", "096", 0.41, 0.34, 0.36),
  ],
  "黄月英": [
    DuelHeroSkin("第一款", "097", 0.52, 0.33, 0.42),
    DuelHeroSkin("第二款", "098", 0.52, 0.28, 0.4),
    DuelHeroSkin("第三款", "099", 0.53, 0.39, 0.48),
  ],
  "黄忠": [
    DuelHeroSkin("第一款", "100", 0.4, 0.33, 0.48),
    DuelHeroSkin("第二款", "101", 0.47, 0.15, 0.28),
    DuelHeroSkin("第三款", "102", 0.52, 0.3, 0.52),
  ],
  "魏延": [
    DuelHeroSkin("第一款", "103", 0.46, 0.22, 0.4),
    DuelHeroSkin("第二款", "104", 0.6, 0.22, 0.34),
    DuelHeroSkin("第三款", "105", 0.52, 0.42, 0.56),
  ],
  "卧龙": [
    DuelHeroSkin("第一款", "106", 0.5, 0.35, 0.44),
    DuelHeroSkin("第二款", "107", 0.47, 0.4, 0.46),
    DuelHeroSkin("第三款", "108", 0.47, 0.19, 0.28),
  ],
  "庞统": [
    DuelHeroSkin("第一款", "109", 0.43, 0.33, 0.42),
    DuelHeroSkin("第二款", "110", 0.56, 0.36, 0.54),
    DuelHeroSkin("第三款", "111", 0.47, 0.35, 0.46),
  ],
  "孟获": [
    DuelHeroSkin("第一款", "112", 0.58, 0.34, 0.56),
    DuelHeroSkin("第二款", "113", 0.55, 0.29, 0.44),
    DuelHeroSkin("第三款", "114", 0.56, 0.34, 0.54),
  ],
  "祝融": [
    DuelHeroSkin("第一款", "115", 0.53, 0.33, 0.38),
    DuelHeroSkin("第二款", "116", 0.52, 0.42, 0.34),
    DuelHeroSkin("第三款", "117", 0.58, 0.28, 0.36),
  ],
  "姜维": [
    DuelHeroSkin("第一款", "118", 0.56, 0.31, 0.4),
    DuelHeroSkin("第二款", "119", 0.46, 0.31, 0.44),
    DuelHeroSkin("第三款", "120", 0.52, 0.27, 0.44),
  ],
  "刘禅": [
    DuelHeroSkin("第一款", "121", 0.56, 0.33, 0.46),
    DuelHeroSkin("第二款", "122", 0.5, 0.37, 0.6),
    DuelHeroSkin("第三款", "123", 0.5, 0.37, 0.56),
  ],
  "孙权": [
    DuelHeroSkin("第一款", "124", 0.59, 0.27, 0.36),
    DuelHeroSkin("第二款", "125", 0.36, 0.24, 0.36),
    DuelHeroSkin("第三款", "126", 0.55, 0.25, 0.4),
  ],
  "甘宁": [
    DuelHeroSkin("第一款", "127", 0.46, 0.33, 0.48),
    DuelHeroSkin("第二款", "128", 0.5, 0.31, 0.46),
    DuelHeroSkin("第三款", "129", 0.55, 0.28, 0.36),
  ],
  "吕蒙": [
    DuelHeroSkin("第一款", "130", 0.45, 0.27, 0.52),
    DuelHeroSkin("第二款", "131", 0.48, 0.24, 0.46),
    DuelHeroSkin("第三款", "132", 0.44, 0.24, 0.38),
  ],
  "陆逊": [
    DuelHeroSkin("第一款", "133", 0.57, 0.24, 0.38),
    DuelHeroSkin("第二款", "134", 0.47, 0.27, 0.38),
    DuelHeroSkin("第三款", "135", 0.42, 0.25, 0.38),
  ],
  "孙尚香": [
    DuelHeroSkin("第一款", "136", 0.48, 0.25, 0.36),
    DuelHeroSkin("第二款", "137", 0.52, 0.27, 0.4),
    DuelHeroSkin("第三款", "138", 0.56, 0.25, 0.42),
  ],
  "太史慈": [
    DuelHeroSkin("第一款", "139", 0.54, 0.29, 0.36),
    DuelHeroSkin("第二款", "140", 0.5, 0.31, 0.38),
    DuelHeroSkin("第三款", "141", 0.42, 0.3, 0.4),
  ],
  "鲁肃": [
    DuelHeroSkin("第一款", "142", 0.64, 0.39, 0.52),
    DuelHeroSkin("第二款", "143", 0.44, 0.27, 0.44),
    DuelHeroSkin("第三款", "144", 0.59, 0.25, 0.38),
  ],
  "孙坚": [
    DuelHeroSkin("第一款", "145", 0.47, 0.27, 0.36),
    DuelHeroSkin("第二款", "146", 0.46, 0.3, 0.46),
    DuelHeroSkin("第三款", "147", 0.51, 0.33, 0.6),
  ],
  "孙策": [
    DuelHeroSkin("第一款", "148", 0.44, 0.3, 0.44),
    DuelHeroSkin("第二款", "149", 0.6, 0.31, 0.36),
    DuelHeroSkin("第三款", "150", 0.52, 0.33, 0.4),
  ],
  "张昭张纮": [
    DuelHeroSkin("第一款", "151", 0.3, 0.38, 0.36),
    DuelHeroSkin("第二款", "152", 0.62, 0.26, 0.36),
    DuelHeroSkin("第三款", "153", 0.35, 0.31, 0.42),
  ],
  "华佗": [
    DuelHeroSkin("第一款", "154", 0.54, 0.33, 0.6),
    DuelHeroSkin("第二款", "155", 0.47, 0.35, 0.4),
    DuelHeroSkin("第三款", "156", 0.51, 0.31, 0.42),
  ],
  "吕布": [
    DuelHeroSkin("第一款", "157", 0.35, 0.32, 0.36),
    DuelHeroSkin("第二款", "158", 0.53, 0.34, 0.4),
    DuelHeroSkin("第三款", "159", 0.52, 0.21, 0.32),
  ],
  "貂蝉": [
    DuelHeroSkin("第一款", "160", 0.45, 0.31, 0.4),
    DuelHeroSkin("第二款", "161", 0.52, 0.33, 0.46),
    DuelHeroSkin("第三款", "162", 0.48, 0.22, 0.36),
  ],
  "庞德": [
    DuelHeroSkin("第一款", "163", 0.54, 0.41, 0.42),
    DuelHeroSkin("第二款", "164", 0.51, 0.27, 0.34),
    DuelHeroSkin("第三款", "165", 0.54, 0.24, 0.36),
  ],
  "于吉": [
    DuelHeroSkin("第一款", "166", 0.455, 0.25, 0.42),
    DuelHeroSkin("第二款", "167", 0.56, 0.37, 0.36),
    DuelHeroSkin("第三款", "168", 0.6, 0.19, 0.38),
  ],
  "颜良文丑": [
    DuelHeroSkin("第一款", "169", 0.33, 0.29, 0.36),
    DuelHeroSkin("第二款", "170", 0.36, 0.4, 0.42),
    DuelHeroSkin("第三款", "171", 0.65, 0.38, 0.44),
  ],
  "袁绍": [
    DuelHeroSkin("第一款", "172", 0.59, 0.35, 0.4),
    DuelHeroSkin("第二款", "173", 0.5, 0.27, 0.34),
    DuelHeroSkin("第三款", "174", 0.51, 0.27, 0.36),
  ],
  "董卓": [
    DuelHeroSkin("第一款", "175", 0.61, 0.28, 0.58),
    DuelHeroSkin("第二款", "176", 0.65, 0.31, 0.48),
    DuelHeroSkin("第三款", "177", 0.55, 0.3, 0.5),
  ],
  "贾诩": [
    DuelHeroSkin("第一款", "178", 0.54, 0.31, 0.4),
    DuelHeroSkin("第二款", "179", 0.58, 0.31, 0.38),
    DuelHeroSkin("第三款", "180", 0.5, 0.27, 0.46),
  ],
  "蔡文姬": [
    DuelHeroSkin("第一款", "181", 0.56, 0.28, 0.54),
    DuelHeroSkin("第二款", "182", 0.49, 0.24, 0.38),
    DuelHeroSkin("第三款", "183", 0.53, 0.22, 0.38),
  ],
  "神关羽": [DuelHeroSkin("第一款", "185", 0.44, 0.2, 0.4)],
  "神吕蒙": [DuelHeroSkin("第一款", "186", 0.37, 0.23, 0.4)],
  "神周瑜": [DuelHeroSkin("第一款", "187", 0.42, 0.23, 0.4)],
  "神诸葛亮": [DuelHeroSkin("第一款", "188", 0.55, 0.25, 0.4)],
  "神曹操": [DuelHeroSkin("第一款", "189", 0.52, 0.27, 0.4)],
  "神吕布": [DuelHeroSkin("第一款", "190", 0.56, 0.19, 0.4)],
  "神赵云": [DuelHeroSkin("第一款", "191", 0.41, 0.25, 0.4)],
  "神司马懿": [DuelHeroSkin("第一款", "192", 0.5, 0.21, 0.4)],
};

const duelHeroGrades = <String, String>{};

const duelHeroAtlas = <String, DuelHeroInfo>{
  "曹操": DuelHeroInfo(
    name: "曹操",
    group: "魏",
    hp: 4,
    lord: true,
    skills: [
      DuelHeroSkill("奸雄", "当你受到伤害后，你可以获得对你造成伤害的牌。"),
      DuelHeroSkill(
        "护驾",
        "主公技，当你需要使用或打出一张【闪】时，你可以令其他魏势力角色选择是否打出一张【闪】。若有角色响应，则你视为使用或打出了一张【闪】。",
      ),
    ],
  ),
  "司马懿": DuelHeroInfo(
    name: "司马懿",
    group: "魏",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("反馈", "当你受到伤害后，你可以获得伤害来源的一张牌。"),
      DuelHeroSkill("鬼才", "一名角色的判定牌生效前，你可以打出一张手牌代替之。"),
    ],
  ),
  "夏侯惇": DuelHeroInfo(
    name: "夏侯惇",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill("刚烈", "当你受到伤害后，你可以判定。若结果不为红桃，则伤害来源须弃置两张手牌，否则其受到来自你的1点伤害。"),
    ],
  ),
  "张辽": DuelHeroInfo(
    name: "张辽",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [DuelHeroSkill("突袭", "摸牌阶段，你可以改为获得至多两名其他角色的各一张手牌。")],
  ),
  "许褚": DuelHeroInfo(
    name: "许褚",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill("裸衣", "摸牌阶段，你可以少摸一张牌。若如此做，当你本回合内使用【杀】或【决斗】造成伤害时，此伤害+1。"),
    ],
  ),
  "郭嘉": DuelHeroInfo(
    name: "郭嘉",
    group: "魏",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("天妒", "当你的判定牌生效后，你可以获得之。"),
      DuelHeroSkill("遗计", "当你受到1点伤害后，你可以观看牌堆顶的两张牌，然后将其分配给任意角色。"),
    ],
  ),
  "甄姬": DuelHeroInfo(
    name: "甄姬",
    group: "魏",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("洛神", "准备阶段，你可以判定。若结果为黑色，你获得判定牌。你可重复此流程，直到出现红色的判定结果。"),
      DuelHeroSkill("倾国", "你可以将一张黑色手牌当做【闪】使用或打出。"),
    ],
  ),
  "刘备": DuelHeroInfo(
    name: "刘备",
    group: "蜀",
    hp: 4,
    lord: true,
    skills: [
      DuelHeroSkill("仁德", "出牌阶段，你可以将任意张手牌交给其他角色。当你以此法于一回合内给出第二张牌时，你回复1点体力。"),
      DuelHeroSkill(
        "激将",
        "主公技，当你需要使用或打出【杀】时，你可以令其他蜀势力角色依次选择是否打出一张【杀】。若有角色响应，则你视为使用或打出了此【杀】。",
      ),
    ],
  ),
  "关羽": DuelHeroInfo(
    name: "关羽",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [DuelHeroSkill("武圣", "你可以将一张红色牌当做【杀】使用或打出。")],
  ),
  "张飞": DuelHeroInfo(
    name: "张飞",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [DuelHeroSkill("咆哮", "锁定技，出牌阶段，你使用【杀】没有数量限制。")],
  ),
  "诸葛亮": DuelHeroInfo(
    name: "诸葛亮",
    group: "蜀",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("观星", "准备阶段，你可以观看牌堆顶的X张牌，并将其以任意顺序置于牌堆顶或牌堆底（X为存活角色数且至多为5）。"),
      DuelHeroSkill("空城", "锁定技，当你没有手牌时，你不能成为【杀】或【决斗】的目标。"),
    ],
  ),
  "赵云": DuelHeroInfo(
    name: "赵云",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [DuelHeroSkill("龙胆", "你可以将【杀】当做【闪】，或将【闪】当做【杀】使用或打出。")],
  ),
  "马超": DuelHeroInfo(
    name: "马超",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill("马术", "锁定技，你计算与其他角色的距离时-1。"),
      DuelHeroSkill("铁骑", "当你使用【杀】指定目标后，你可以进行判定。若结果为红色，则此【杀】不可被闪避。"),
    ],
  ),
  "黄月英": DuelHeroInfo(
    name: "黄月英",
    group: "蜀",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("集智", "当你使用普通锦囊牌时，你可以摸一张牌。"),
      DuelHeroSkill("奇才", "锁定技，你使用锦囊牌无距离限制。"),
    ],
  ),
  "孙权": DuelHeroInfo(
    name: "孙权",
    group: "吴",
    hp: 4,
    lord: true,
    skills: [
      DuelHeroSkill("制衡", "出牌阶段限一次，你可以弃置任意张牌，然后摸等量的牌。"),
      DuelHeroSkill("救援", "主公技，锁定技，其他吴势力角色对你使用的【桃】的回复值+1。"),
    ],
  ),
  "甘宁": DuelHeroInfo(
    name: "甘宁",
    group: "吴",
    hp: 4,
    lord: false,
    skills: [DuelHeroSkill("奇袭", "你可以将一张黑色牌当做【过河拆桥】使用。")],
  ),
  "吕蒙": DuelHeroInfo(
    name: "吕蒙",
    group: "吴",
    hp: 4,
    lord: false,
    skills: [DuelHeroSkill("克己", "弃牌阶段开始时，若你于本回合的出牌阶段内没有使用或打出过【杀】，则你可以跳过此阶段。")],
  ),
  "黄盖": DuelHeroInfo(
    name: "黄盖",
    group: "吴",
    hp: 4,
    lord: false,
    skills: [DuelHeroSkill("苦肉", "出牌阶段，你可以失去1点体力，然后摸两张牌。")],
  ),
  "周瑜": DuelHeroInfo(
    name: "周瑜",
    group: "吴",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("英姿", "摸牌阶段，你可以多摸一张牌。"),
      DuelHeroSkill(
        "反间",
        "出牌阶段限一次。你可以令一名角色选择一种花色，然后其获得你的一张手牌。若其以此法选择的花色与其得到的牌花色不同，则你对其造成1点伤害。",
      ),
    ],
  ),
  "大乔": DuelHeroInfo(
    name: "大乔",
    group: "吴",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("国色", "你可以将一张方片牌当做【乐不思蜀】使用。"),
      DuelHeroSkill(
        "流离",
        "当你成为【杀】的目标时，你可以弃置一张牌并将此【杀】转移给攻击范围内的一名其他角色（不能是此【杀】的使用者）。",
      ),
    ],
  ),
  "陆逊": DuelHeroInfo(
    name: "陆逊",
    group: "吴",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("谦逊", "锁定技，你不能成为【顺手牵羊】和【乐不思蜀】的目标。"),
      DuelHeroSkill("连营", "当你失去最后的手牌时，你可以摸一张牌。"),
    ],
  ),
  "孙尚香": DuelHeroInfo(
    name: "孙尚香",
    group: "吴",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("枭姬", "当你失去一张装备区内的牌后，你可以摸两张牌。"),
      DuelHeroSkill("结姻", "出牌阶段限一次，你可以弃置两张手牌并选择一名已经受伤的男性角色。你与其各回复1点体力。"),
    ],
  ),
  "华佗": DuelHeroInfo(
    name: "华佗",
    group: "群",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("青囊", "出牌阶段限一次，你可以弃置一张手牌并令一名角色回复1点体力。"),
      DuelHeroSkill("急救", "你的回合外，你可以将一张红色牌当做【桃】使用。"),
    ],
  ),
  "吕布": DuelHeroInfo(
    name: "吕布",
    group: "群",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "无双",
        "锁定技，①当你使用【杀】指定一名角色为目标后，其需使用两张【闪】才能抵消；②当你使用【决斗】指定其他角色为目标后，或成为其他角色使用【决斗】的目标后，其每次响应需打出两张【杀】。",
      ),
    ],
  ),
  "貂蝉": DuelHeroInfo(
    name: "貂蝉",
    group: "群",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "离间",
        "出牌阶段限一次，你可以弃置一张牌，视为一名男性角色对另一名男性角色使用一张【决斗】（不可被【无懈可击】响应）。",
      ),
      DuelHeroSkill("闭月", "结束阶段，你可以摸一张牌。"),
    ],
  ),
  "黄忠": DuelHeroInfo(
    name: "黄忠",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "烈弓",
        "①你使用【杀】可以选择你距离不大于此【杀】点数的角色为目标。②当你使用【杀】指定一个目标后，你可以根据下列条件执行相应的效果：1.其手牌数小于等于你的手牌数，此【杀】不可被响应，2.其体力值大于等于你的体力值，此【杀】伤害+1。",
      ),
    ],
  ),
  "周泰": DuelHeroInfo(
    name: "周泰",
    group: "吴",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "不屈",
        "锁定技，①当你进入濒死状态时，你将牌堆顶的一张牌置于你的武将牌上，称为“创”。若此牌的点数与其他“创”均不同，你回复至1点体力；若有相同，将此牌置入弃牌堆。②若你有“创”，你的手牌上限等于“创”的数量。",
      ),
      DuelHeroSkill("奋激", "当一名角色的手牌被其他角色获得（赠予或交给除外）或弃置后，你可以失去1点体力，然后令其摸两张牌。"),
    ],
  ),
  "曹仁": DuelHeroInfo(
    name: "曹仁",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill("据守", "结束阶段，你可以翻面并摸四张牌，然后弃置一张手牌，若以此法弃置的是装备牌，则你改为使用之。"),
      DuelHeroSkill(
        "解围",
        "你可以将装备区里的牌当【无懈可击】使用；当你的武将牌从背面翻至正面时，你可以弃置一张牌，然后移动场上的一张牌。",
      ),
    ],
  ),
  "徐晃": DuelHeroInfo(
    name: "徐晃",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "断粮",
        "你可以将一张黑色基本牌或装备牌当做【兵粮寸断】使用；若一名角色的手牌数大于或等于你的手牌数，则你对其使用【兵粮寸断】没有距离限制。",
      ),
      DuelHeroSkill("截辎", "锁定技，其他角色跳过摸牌阶段后，你摸一张牌。"),
    ],
  ),
  "庞德": DuelHeroInfo(
    name: "庞德",
    group: "群",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill("马术", "锁定技，你计算与其他角色的距离时-1。"),
      DuelHeroSkill(
        "鞬出",
        "当你使用【杀】指定一名角色为目标后，你可以弃置其一张牌，若以此法弃置的牌为装备牌，此【杀】不可被【闪】响应，若不为装备牌，该角色获得此【杀】。",
      ),
    ],
  ),
  "夏侯渊": DuelHeroInfo(
    name: "夏侯渊",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "神速",
        "你可以选择一至三项：1. 跳过判定阶段和摸牌阶段；2. 跳过出牌阶段并弃置一张装备牌；3. 跳过弃牌阶段并将你的武将牌翻面。你每选择一项，视为你对一名其他角色使用一张没有距离限制的【杀】。",
      ),
    ],
  ),
  "魏延": DuelHeroInfo(
    name: "魏延",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill("狂骨", "当你造成1点伤害后，若受伤角色受到此伤害时你与其的距离不大于1，则你可以回复1点体力或摸一张牌。"),
      DuelHeroSkill(
        "奇谋",
        "限定技，出牌阶段，你可以失去任意点体力，然后直到回合结束，你计算与其他角色的距离时-X，且你可以多使用X张【杀】（X为你失去的体力值）。",
      ),
    ],
  ),
  "小乔": DuelHeroInfo(
    name: "小乔",
    group: "吴",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "天香",
        "当你受到伤害时，你可以弃置一张红桃手牌，防止此次伤害并选择一名其他角色，然后你选择一项：1.令其受到伤害来源对其造成的1点伤害，然后摸X张牌（X为其已损失体力值且至多为5）；2.令其失去1点体力，然后获得你弃置的牌。",
      ),
      DuelHeroSkill("红颜", "锁定技，你区域内的黑桃牌和黑桃判定牌均视为红桃。"),
    ],
  ),
  "张角": DuelHeroInfo(
    name: "张角",
    group: "群",
    hp: 3,
    lord: true,
    skills: [
      DuelHeroSkill(
        "雷击",
        "当你使用或打出一张【闪】时，你可令一名其他角色进行一次判定：若结果为梅花，你回复1点体力，并对其造成1点雷电伤害；若结果为黑桃，你对其造成2点雷电伤害。",
      ),
      DuelHeroSkill("鬼道", "一名角色的判定牌生效前，你可以打出一张黑色牌替换之。"),
      DuelHeroSkill("黄天", "主公技，其他群势力角色的出牌阶段限一次，其可以交给你一张【闪】或【闪电】。"),
    ],
  ),
  "于吉": DuelHeroInfo(
    name: "于吉",
    group: "群",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "蛊惑",
        "每回合限一次。你可以扣置一张手牌当做一张基本牌或普通锦囊牌使用或打出，其他角色依次选择是否质疑。当有角色质疑时，你终止质疑流程并展示此牌：若为假，此牌作废；若为真，该角色获得「缠怨」。",
      ),
    ],
  ),
  "卧龙": DuelHeroInfo(
    name: "卧龙",
    group: "蜀",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("八阵", "锁定技，若你的防具栏内没有牌且没有被废除，则你视为装备着【八卦阵】。"),
      DuelHeroSkill("火计", "你可以将一张红色手牌当作【火攻】使用。"),
      DuelHeroSkill("看破", "你可以将你的任意一张黑色手牌当做【无懈可击】使用。"),
    ],
  ),
  "庞统": DuelHeroInfo(
    name: "庞统",
    group: "蜀",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("连环", "你可以将♣手牌当作【铁索连环】使用或重铸。"),
      DuelHeroSkill(
        "涅槃",
        "限定技，当你处于濒死状态时，你可以弃置你区域内的所有牌并复原你的武将牌，然后摸三张牌并将体力回复至3点。",
      ),
    ],
  ),
  "荀彧": DuelHeroInfo(
    name: "荀彧",
    group: "魏",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "驱虎",
        "出牌阶段限一次，你可以与一名体力值大于你的角色拼点，若你赢，则该角色对其攻击范围内另一名由你指定的角色造成1点伤害。若你没赢，该角色对你造成1点伤害。",
      ),
      DuelHeroSkill("节命", "当你受到1点伤害后，你可令一名角色将手牌摸至X张（X为其体力上限且至多为5）。"),
    ],
  ),
  "典韦": DuelHeroInfo(
    name: "典韦",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "强袭",
        "出牌阶段限两次，你可以失去1点体力或弃置一张武器牌，然后对一名本阶段内未成为过此技能的目标的其他角色造成1点伤害。",
      ),
    ],
  ),
  "太史慈": DuelHeroInfo(
    name: "太史慈",
    group: "吴",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "天义",
        "出牌阶段限一次，你可以和一名其他角色拼点。若你赢，你获得以下技能效果直到回合结束：你使用【杀】没有距离限制；可额外使用一张【杀】；使用【杀】时可额外指定一个目标。若你没赢，你不能使用【杀】直到回合结束。",
      ),
    ],
  ),
  "颜良文丑": DuelHeroInfo(
    name: "颜良文丑",
    group: "群",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "双雄",
        "摸牌阶段，你可以改为进行一次判定：你获得此判定牌，且你可以于此回合内将任意一张与此判定牌不同颜色的手牌当做【决斗】使用。",
      ),
    ],
  ),
  "袁绍": DuelHeroInfo(
    name: "袁绍",
    group: "群",
    hp: 4,
    lord: true,
    skills: [
      DuelHeroSkill("乱击", "出牌阶段，你可以将任意两张相同花色的手牌当做【万箭齐发】使用。"),
      DuelHeroSkill("血裔", "主公技，锁定技，场上每有一名其他群雄角色存活，你的手牌上限便+2。"),
    ],
  ),
  "孟获": DuelHeroInfo(
    name: "孟获",
    group: "蜀",
    hp: 4,
    lord: true,
    skills: [
      DuelHeroSkill("祸首", "锁定技，【南蛮入侵】对你无效；你视为所有【南蛮入侵】的伤害来源。"),
      DuelHeroSkill(
        "再起",
        "摸牌阶段，若你已受伤，则你可以改为亮出牌堆顶的X张牌（X为你已损失的体力值+1），并回复X点体力（X为其中♥牌的数目）。然后你将这些♥牌置入弃牌堆，并获得其余的牌。",
      ),
    ],
  ),
  "祝融": DuelHeroInfo(
    name: "祝融",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill("巨象", "锁定技。①【南蛮入侵】对你无效。②其他角色使用的【南蛮入侵】结算结束后，你获得此牌对应的所有实体牌。"),
      DuelHeroSkill("烈刃", "当你使用【杀】造成伤害后，可与受到该伤害的角色进行拼点；若你赢，你获得对方的一张牌。"),
    ],
  ),
  "曹丕": DuelHeroInfo(
    name: "曹丕",
    group: "魏",
    hp: 3,
    lord: true,
    skills: [
      DuelHeroSkill("行殇", "当有角色死亡后，你可以获得该角色的所有牌。"),
      DuelHeroSkill("放逐", "当你受到伤害后，你可令一名其他角色摸X张牌（X为你已损失的体力值），然后该角色将武将牌翻面。"),
      DuelHeroSkill("颂威", "主公技，其他魏势力的角色的判定牌结果为黑色且生效后，其可以令你摸一张牌。"),
    ],
  ),
  "鲁肃": DuelHeroInfo(
    name: "鲁肃",
    group: "吴",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "好施",
        "摸牌阶段，你可以额外摸两张牌。若此时你的手牌数多于五张，你须将一半(向下取整)的手牌交给场上除你外手牌数最少的一名角色。",
      ),
      DuelHeroSkill("缔盟", "出牌阶段限一次，你可以选择其他两名角色，你弃置等同于这两名角色手牌数量之差的牌，然后交换他们的手牌。"),
    ],
  ),
  "孙坚": DuelHeroInfo(
    name: "孙坚",
    group: "吴",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "英魂",
        "准备阶段开始时，若你已受伤，你可令一名其他角色执行一项：摸X张牌，然后弃置一张牌；或摸一张牌，然后弃置X张牌（X为你已损失的体力值）。",
      ),
    ],
  ),
  "董卓": DuelHeroInfo(
    name: "董卓",
    group: "群",
    hp: 8,
    lord: true,
    skills: [
      DuelHeroSkill("酒池", "你可以将一张♠手牌当作【酒】使用。"),
      DuelHeroSkill("肉林", "锁定技，你对女性角色、女性角色对你使用【杀】时，都需连续使用两张【闪】才能抵消。"),
      DuelHeroSkill("崩坏", "锁定技，结束阶段，若你的体力不为全场最少，你失去1点体力或减1点体力上限。"),
      DuelHeroSkill("暴虐", "主公技，其他群雄角色造成伤害后，可进行一次判定，若为♠，你回复1点体力。"),
    ],
  ),
  "贾诩": DuelHeroInfo(
    name: "贾诩",
    group: "群",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "乱武",
        "限定技，出牌阶段，你可令除你外的所有角色依次对与其距离最近的另一名角色使用一张【杀】，否则失去1点体力。",
      ),
      DuelHeroSkill("完杀", "锁定技，你的回合内，除你以外，不处于濒死状态的角色不能使用【桃】。"),
      DuelHeroSkill("帷幕", "锁定技，你不能成为黑色锦囊牌的目标。"),
    ],
  ),
  "姜维": DuelHeroInfo(
    name: "姜维",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "挑衅",
        "出牌阶段限一次，你可以指定一名攻击范围内包含你的角色，该角色需对你使用一张【杀】，否则你弃置其一张牌。",
      ),
      DuelHeroSkill("志继", "觉醒技，准备阶段，若你没有手牌，你须回复1点体力或摸两张牌，然后减1点体力上限，并获得技能「观星」。"),
    ],
  ),
  "刘禅": DuelHeroInfo(
    name: "刘禅",
    group: "蜀",
    hp: 3,
    lord: true,
    skills: [
      DuelHeroSkill("享乐", "锁定技，当你成为一名角色使用【杀】的目标后，该角色需弃置一张基本牌，否则此【杀】对你无效。"),
      DuelHeroSkill("放权", "你可跳过你的出牌阶段，若如此做，回合结束时，你可以弃置一张手牌并令一名其他角色进行一个额外的回合。"),
      DuelHeroSkill(
        "若愚",
        "主公技，觉醒技，准备阶段，若你的体力是全场最少的(或之一)，你须增加1点体力上限并回复1点体力，然后获得技能「激将」。",
      ),
    ],
  ),
  "张郃": DuelHeroInfo(
    name: "张郃",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "巧变",
        "你可以弃置一张手牌并跳过自己的一个阶段（准备阶段和结束阶段除外）。若你以此法跳过了摸牌阶段，则你可以获得至多两名其他角色的各一张手牌；若你以此法跳过了出牌阶段，则你可以移动场上的一张牌。",
      ),
    ],
  ),
  "邓艾": DuelHeroInfo(
    name: "邓艾",
    group: "魏",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "屯田",
        "①当你于回合外失去牌后，你可以判定。若判定结果不为♥，则你将此牌置于你的武将牌上，称为“田”。②你计算与其他角色的距离时-X（X为你武将牌上“田”的数目）。",
      ),
      DuelHeroSkill("凿险", "觉醒技，准备阶段，若你武将牌上至少拥有三张“田”，则你减1点体力上限，并获得技能「急袭」。"),
    ],
  ),
  "孙策": DuelHeroInfo(
    name: "孙策",
    group: "吴",
    hp: 4,
    lord: true,
    skills: [
      DuelHeroSkill("激昂", "每当你使用（指定目标后）或被使用（成为目标后）一张【决斗】或红色的【杀】时，你可以摸一张牌。"),
      DuelHeroSkill("魂姿", "觉醒技，准备阶段，若你的体力值为1，你减1点体力上限，并获得技能「英姿」和「英魂」。"),
      DuelHeroSkill(
        "制霸",
        "主公技，其他吴势力角色的出牌阶段限一次，其可与你进行一次拼点。若该角色没赢，你可以获得双方拼点的牌。若你已发动过「魂姿」，你可以拒绝此拼点。",
      ),
    ],
  ),
  "张昭张纮": DuelHeroInfo(
    name: "张昭张纮",
    group: "吴",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("直谏", "出牌阶段，你可以将手牌中的一张装备牌置于一名其他角色装备区里（不得替换原装备），然后摸一张牌。"),
      DuelHeroSkill("固政", "其他角色的弃牌阶段结束时，你可以令其获得本阶段内进入弃牌堆的牌中的一张，然后你获得其余的牌。"),
    ],
  ),
  "蔡文姬": DuelHeroInfo(
    name: "蔡文姬",
    group: "群",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "悲歌",
        "当有角色受到【杀】造成的伤害后，你可以弃一张牌，并令其进行一次判定，若判定结果为：♥该角色回复1点体力；♦该角色摸两张牌；♣伤害来源弃两张牌；♠伤害来源将其武将牌翻面。",
      ),
      DuelHeroSkill("断肠", "锁定技，杀死你的角色失去当前的所有技能。"),
    ],
  ),
  "左慈": DuelHeroInfo(
    name: "左慈",
    group: "群",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "化身",
        "①游戏开始时，你随机将武将牌堆中的两张牌扣置于武将牌上（均称为“化身牌”），选择并亮出一张“化身牌”并声明该武将牌上的一个技能，你拥有该技能且同时将性别和势力属性变成与该武将相同直到该化身被替换（你不可声明限定技、觉醒技、隐匿技、使命技、主公技等特殊技能）。②回合开始时或回合结束时，你重新可以选择一张“化身牌”并声明该武将牌上的一个技能。",
      ),
      DuelHeroSkill("新生", "当你受到1点伤害后，你可以获得一张“化身牌”。"),
    ],
  ),
  "周仓": DuelHeroInfo(
    name: "周仓",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "忠勇",
        "当你使用的【杀】结算完毕后，你可以将此【杀】或目标角色使用的【闪】交给一名该角色以外的其他角色，以此法得到红色牌的角色可以对你攻击范围内的角色使用一张【杀】。",
      ),
    ],
  ),
  "神关羽": DuelHeroInfo(
    name: "神关羽",
    group: "神",
    hp: 5,
    lord: false,
    skills: [
      DuelHeroSkill("武神", "锁定技，①你的红桃手牌均视为【杀】。②你使用红桃【杀】无距离和次数限制且不可被响应。"),
      DuelHeroSkill(
        "武魂",
        "锁定技，当你受到伤害后，伤害来源获得X个“梦魇”标记（X为伤害点数）。当你死亡时，你选择一名“梦魇”标记数量最多的其他角色。该角色进行判定：若判定结果不为【桃】或【桃园结义】，则该角色死亡。",
      ),
    ],
  ),
  "神吕蒙": DuelHeroInfo(
    name: "神吕蒙",
    group: "神",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("涉猎", "摸牌阶段，你可以改为从牌堆顶亮出五张牌，然后获得不同花色的牌各一张。"),
      DuelHeroSkill("攻心", "出牌阶段限一次，你可以观看一名其他角色的手牌，并可以展示其中一张红桃牌，然后将其弃置或置于牌堆顶。"),
    ],
  ),
  "神周瑜": DuelHeroInfo(
    name: "神周瑜",
    group: "神",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "业炎",
        "限定技，出牌阶段，你可以对一至三名角色造成至多共3点火焰伤害。若你将对一名角色分配2点或更多的火焰伤害，你须先弃置四张不同花色的手牌再失去3点体力。",
      ),
      DuelHeroSkill(
        "琴音",
        "弃牌阶段结束时，若你于此阶段内弃置过两张或更多的牌，则你可以选择一项：1.令所有角色各回复1点体力；2.令所有角色各失去1点体力。",
      ),
    ],
  ),
  "神诸葛亮": DuelHeroInfo(
    name: "神诸葛亮",
    group: "神",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill(
        "七星",
        "游戏开始时，你将牌堆顶的七张牌置于你的武将牌上，称之为“星”。然后和每个摸牌阶段结束后，你可用任意数量的手牌等量交换这些“星”。",
      ),
      DuelHeroSkill("狂风", "结束阶段，你可以弃置一张“星”并指定一名角色：直到你的下回合开始，该角色受到火焰伤害时，此伤害+1。"),
      DuelHeroSkill(
        "大雾",
        "结束阶段，你可以弃置X张“星”并指定等量的角色：直到你的下回合开始，当这些角色受到非雷电伤害时，防止此伤害。",
      ),
    ],
  ),
  "神曹操": DuelHeroInfo(
    name: "神曹操",
    group: "神",
    hp: 3,
    lord: false,
    skills: [
      DuelHeroSkill("归心", "当你受到1点伤害后，你可以按照你选择的区域优先度随机获得每名其他角色区域里的一张牌，然后你翻面。"),
      DuelHeroSkill("飞影", "锁定技，其他角色计算与你的距离时+1。"),
    ],
  ),
  "神吕布": DuelHeroInfo(
    name: "神吕布",
    group: "神",
    hp: 5,
    lord: false,
    skills: [
      DuelHeroSkill("狂暴", "锁定技，游戏开始时，你获得两枚“暴怒”标记；当你造成或受到1点伤害后，你获得1枚“暴怒”标记。"),
      DuelHeroSkill("无谋", "锁定技，当你使用普通锦囊牌时，你选择一项：1.弃置1枚“暴怒”标记；2.失去1点体力。"),
      DuelHeroSkill(
        "无前",
        "出牌阶段，你可以弃置2枚“暴怒”标记并选择一名本回合内未选择过的其他角色，你获得技能「无双」并令其防具无效直到回合结束。",
      ),
      DuelHeroSkill(
        "神愤",
        "出牌阶段限一次，你可以弃置6枚“暴怒”标记，对所有其他角色各造成1点伤害。然后这些角色先各弃置其装备区里的牌，再各弃置四张手牌。最后你将你的武将牌翻面。",
      ),
    ],
  ),
  "神赵云": DuelHeroInfo(
    name: "神赵云",
    group: "神",
    hp: 2,
    lord: false,
    skills: [
      DuelHeroSkill("绝境", "锁定技，①你的手牌上限+2。②当你进入或脱离濒死状态时，你摸一张牌。"),
      DuelHeroSkill(
        "龙魂",
        "你可以将同花色的一至两张牌按下列规则使用或打出：红桃当【桃】，方块当【火杀】，梅花当【闪】，黑桃当【无懈可击】。若你以此法转化了两张：红色牌，则此牌回复值或伤害值+1；黑色牌，则你弃置当前回合角色一张牌。",
      ),
    ],
  ),
  "神司马懿": DuelHeroInfo(
    name: "神司马懿",
    group: "神",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill("忍戒", "锁定技，当你受到1点伤害后，你获得一枚“忍”标记；当你于弃牌阶段内弃置牌后，你获得等量的“忍”标记。"),
      DuelHeroSkill("拜印", "觉醒技，准备阶段开始时，若你的“忍”标记数不小于4，你减1点体力上限，然后获得「极略」。"),
      DuelHeroSkill("连破", "一名角色的回合结束时，若你本回合内杀死过角色，则你可以进行一个额外的回合。"),
    ],
  ),
  "势魏延": DuelHeroInfo(
    name: "势魏延",
    group: "蜀",
    hp: 4,
    lord: false,
    skills: [
      DuelHeroSkill(
        "忠傲",
        "使命技，①游戏开始时，你获得「狂骨·势」。②成功：你杀死一名角色后，「狂骨·势」升级为「狂骨·二级」，然后若「壮誓」的弃牌效果还有剩余，你摸一张牌；若「壮誓」的失去体力效果还有剩余，你回复1点体力（体力已满则改为摸一张牌）。③失败：你进入濒死状态，或出牌阶段开始时没有发动「壮誓」，你失去「壮誓」并获得「困奋」。",
      ),
      DuelHeroSkill(
        "壮誓",
        "出牌阶段开始时，你可以执行任意项：1.弃置任意张手牌，令你此阶段使用的前等量张牌无距离限制且不可被响应；2.失去任意点体力，令你此阶段使用的前等量张牌不计入次数限制。",
      ),
      DuelHeroSkill(
        "饮战",
        "锁定技，你使用【杀】对一名角色造成伤害时，若：1.你的体力值小于等于其，此伤害+1；2.你的手牌数小于等于其，你于此【杀】结算结束后弃置其一张牌。两项都满足，你回复1点体力，并获得弃置的牌。",
      ),
    ],
  ),
};

const duelLordSkills = <String>{
  "护驾",
  "激将",
  "救援",
  "黄天",
  "血裔",
  "颂威",
  "暴虐",
  "若愚",
  "制霸",
  "界激将",
};
const duelEasyHeroes = <String>{
  "张飞",
  "关羽",
  "赵云",
  "马超",
  "黄忠",
  "吕布",
  "许褚",
  "周瑜",
  "孙权",
  "黄月英",
  "甘宁",
  "华佗",
  "曹操",
};

final duelWornSkins = ValueNotifier<Map<String, String>>(<String, String>{});
const _duelSkinPrefsKey = 'duel_hero_skins_v1';
List<DuelHeroSkin> duelSkinsFor(String heroName) =>
    duelHeroSkins[heroName] ?? const <DuelHeroSkin>[];
DuelHeroInfo? duelHeroInfo(String heroName) => duelHeroAtlas[heroName];
DuelHeroSkin? duelSkinById(String heroName, String? id) {
  final list = duelSkinsFor(heroName);
  for (final skin in list) {
    if (skin.id == id) return skin;
  }
  return list.isEmpty ? null : list.first;
}

String duelSkinGrade(String heroName, DuelHeroSkin skin) {
  final explicit = duelHeroGrades[skin.id];
  if (explicit != null) return explicit;
  final list = duelSkinsFor(heroName);
  if (list.isNotEmpty && identical(list.first, skin)) {
    return duelHeroInfo(heroName)?.lord == true ? '史诗' : '稀有';
  }
  return '普通';
}

String duelHeroArtUrl(String serverOrigin, String skinId) =>
    '$serverOrigin/chat-duel/heroes/$skinId.webp';
String duelHeroFaceUrl(String serverOrigin, String skinId) =>
    '$serverOrigin/chat-duel/heroes/$skinId-face.webp';
Future<void> loadDuelWornSkins() async {
  final prefs = await SharedPreferences.getInstance();
  final stored = prefs.getStringList(_duelSkinPrefsKey) ?? const <String>[];
  final next = <String, String>{};
  for (final item in stored) {
    final split = item.split('=');
    if (split.length == 2 && duelSkinById(split[0], split[1])?.id == split[1]) {
      next[split[0]] = split[1];
    }
  }
  duelWornSkins.value = next;
}

DuelHeroSkin? resolveDuelHeroSkin(String heroName, {String? serverSkinId}) {
  final id = duelWornSkins.value[heroName] ?? serverSkinId;
  return duelSkinById(heroName, id);
}

Future<void> saveDuelHeroSkin(String heroName, String? skinId) async {
  final next = Map<String, String>.from(duelWornSkins.value);
  if (skinId == null || duelSkinById(heroName, skinId) == null) {
    next.remove(heroName);
  } else {
    next[heroName] = skinId;
  }
  duelWornSkins.value = next;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(
    _duelSkinPrefsKey,
    next.entries.map((entry) => '${entry.key}=${entry.value}').toList(),
  );
}

Color duelGroupColor(String group) => switch (group) {
  '魏' => const Color(0xff4e9fc4),
  '蜀' => const Color(0xffc95745),
  '吴' => const Color(0xff56a878),
  _ => const Color(0xffb58a4a),
};

/// 武将原画或头像，服务端图片不可用时回退到势力色底图。
class DuelHeroPortrait extends StatelessWidget {
  const DuelHeroPortrait({
    super.key,
    required this.heroName,
    required this.serverOrigin,
    this.skinId,
    this.sessionCookie,
    this.face = false,
    this.width = 88,
    this.height = 122,
    this.onTap,
  });

  final String heroName;
  final String serverOrigin;
  final String? skinId;
  final String? sessionCookie;
  final bool face;
  final double width;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final skin = resolveDuelHeroSkin(heroName, serverSkinId: skinId);
    final info = duelHeroInfo(heroName);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [duelGroupColor(info?.group ?? '群'), const Color(0xff102124)],
        ),
      ),
      child: Center(
        child: Text(
          heroName,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xfffff0c8),
            fontFamily: 'STKaiti',
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
    if (skin == null) {
      return GestureDetector(
        onTap: onTap,
        child: SizedBox(width: width, height: height, child: fallback),
      );
    }
    final url = face
        ? duelHeroFaceUrl(serverOrigin, skin.id)
        : duelHeroArtUrl(serverOrigin, skin.id);
    final provider = jinhuanCachedImage(
      context,
      url,
      width > height ? width : height,
      headers: jinhuanMediaHeadersFor(
        url,
        serverOrigin: serverOrigin,
        sessionCookie: sessionCookie,
      ),
    );
    final image = Image(
      image: provider,
      fit: BoxFit.cover,
      alignment: face
          ? Alignment.center
          : Alignment((skin.faceX - .5) * 2, (skin.faceY - .5) * 2),
      errorBuilder: (_, _, _) => fallback,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const Center(
          child: JinhuanLoading(
            size: JinhuanLoadingSize.sm,
            color: Color(0xfff2d397),
          ),
        );
      },
    );
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(width: width, height: height, child: image),
      ),
    );
  }
}

/// 展示原画、品质和玩家详情，并在选择皮肤后立即保存本地偏好。
Future<void> showDuelHeroSkinSheet(
  BuildContext context, {
  required String heroName,
  required String serverOrigin,
  String? sessionCookie,
  Map? player,
  String? selectedSkinId,
  ValueChanged<String>? onSkinSelected,
}) async {
  final info = duelHeroInfo(heroName);
  final skins = duelSkinsFor(heroName);
  var selected =
      resolveDuelHeroSkin(heroName, serverSkinId: selectedSkinId) ??
      (skins.isEmpty ? null : skins.first);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xff0c1b1e),
    showDragHandle: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheet) {
        void choose(DuelHeroSkin skin) {
          setSheet(() => selected = skin);
          saveDuelHeroSkin(heroName, skin.id);
          onSkinSelected?.call(skin.id);
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          heroName,
                          style: const TextStyle(
                            color: Color(0xfffff0c8),
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'STKaiti',
                          ),
                        ),
                      ),
                      if (info != null)
                        Text(
                          '${info.group} · ${info.hp} 体力',
                          style: const TextStyle(
                            color: Color(0xff9dd8bc),
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (selected != null)
                    GestureDetector(
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) => Dialog.fullscreen(
                          backgroundColor: Colors.black,
                          child: InteractiveViewer(
                            child: Center(
                              child: DuelHeroPortrait(
                                heroName: heroName,
                                serverOrigin: serverOrigin,
                                sessionCookie: sessionCookie,
                                skinId: selected!.id,
                                width: MediaQuery.sizeOf(context).width,
                                height: MediaQuery.sizeOf(context).height,
                              ),
                            ),
                          ),
                        ),
                      ),
                      child: AspectRatio(
                        aspectRatio: 2 / 3,
                        child: DuelHeroPortrait(
                          heroName: heroName,
                          serverOrigin: serverOrigin,
                          sessionCookie: sessionCookie,
                          skinId: selected!.id,
                          width: double.infinity,
                          height: double.infinity,
                        ),
                      ),
                    ),
                  if (selected != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        duelSkinGrade(heroName, selected!),
                        style: const TextStyle(
                          color: Color(0xffffd56b),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  if (skins.length > 1)
                    SizedBox(
                      height: 98,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: skins.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, index) {
                          final skin = skins[index];
                          final active = skin.id == selected?.id;
                          return GestureDetector(
                            onTap: () => choose(skin),
                            child: Container(
                              width: 86,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: active
                                    ? const Color(0xff284946)
                                    : const Color(0xff15292b),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: active
                                      ? const Color(0xffffd56b)
                                      : const Color(0x557c9f88),
                                  width: active ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: DuelHeroPortrait(
                                      heroName: heroName,
                                      serverOrigin: serverOrigin,
                                      sessionCookie: sessionCookie,
                                      skinId: skin.id,
                                      face: true,
                                      width: 76,
                                      height: 54,
                                    ),
                                  ),
                                  Text(
                                    skin.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xfffff0c8),
                                      fontSize: 11,
                                    ),
                                  ),
                                  Text(
                                    duelSkinGrade(heroName, skin),
                                    style: const TextStyle(
                                      color: Color(0xffffd56b),
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  if (player != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _DuelHeroPlayerDetails(player: player, info: info),
                    ),
                  if (info != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final skill in info.skills)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: skill.name,
                                      style: const TextStyle(
                                        color: Color(0xffffd56b),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    TextSpan(
                                      text: '  ${skill.info}',
                                      style: const TextStyle(
                                        color: Color(0xffd8e7dd),
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _DuelHeroPlayerDetails extends StatelessWidget {
  const _DuelHeroPlayerDetails({required this.player, required this.info});

  final Map player;
  final DuelHeroInfo? info;

  @override
  Widget build(BuildContext context) {
    final hand = player['hand'];
    final count = hand is List ? hand.length : hand ?? 0;
    final skills = player['skills'] is List
        ? (player['skills'] as List).join(' · ')
        : '';
    final equipment = [
      for (final slot in ['weapon', 'armor', 'offense', 'defense', 'treasure'])
        if (player[slot] != null) player[slot]['name'] ?? '',
      for (final card in player['judge'] ?? const []) card['name'] ?? '',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${player['identity'] ?? ''} · ${info?.group ?? ''} · 体力 '
          '${player['hp'] ?? 0}/${player['maxHp'] ?? info?.hp ?? 0} · 手牌 $count 张',
          style: const TextStyle(color: Color(0xff9dd8bc), fontSize: 12),
        ),
        Text(
          '装备/判定：$equipment',
          style: const TextStyle(color: Color(0xffd8e7dd), fontSize: 12),
        ),
        if (skills.isNotEmpty)
          Text(
            '技能：$skills',
            style: const TextStyle(color: Color(0xffd8e7dd), fontSize: 12),
          ),
      ],
    );
  }
}
