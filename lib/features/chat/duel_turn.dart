import 'package:flutter/material.dart';

import 'duel_heroes.dart';
import 'package:flutter/services.dart';

const _names = {
  'sha': '杀',
  'leisha': '雷杀',
  'huosha': '火杀',
  'shan': '闪',
  'tao': '桃',
  'jiu': '酒',
  'juedou': '决斗',
  'shunshou': '顺手牵羊',
  'guohe': '过河拆桥',
  'huogong': '火攻',
  'jiedao': '借刀杀人',
  'tiesuo': '铁索连环',
  'lebu': '乐不思蜀',
  'bingliang': '兵粮寸断',
  'shandian': '闪电',
  'wuxie': '无懈可击',
  'wugu': '五谷丰登',
  'taoyuan': '桃园结义',
  'nanman': '南蛮入侵',
  'wanjian': '万箭齐发',
  'wuzhong': '无中生有',
  'bagua': '八卦阵',
  'tengjia': '藤甲',
  'baiyin': '白银狮子',
  'renwang': '仁王盾',
  'muniu': '木牛流马',
  'chitu': '赤兔',
  'dawan': '大宛',
  'zixin': '紫骍',
  'jueying': '绝影',
  'dilu': '的卢',
  'zhuahuang': '爪黄飞电',
  'hualiu': '骅骝',
  'zhuge': '诸葛连弩',
  'qinggang': '青釭剑',
  'cixiong': '雌雄双股剑',
  'qinglong': '青龙偃月刀',
  'zhangba': '丈八蛇矛',
  'guanshi': '贯石斧',
  'fangtian': '方天画戟',
  'qilin': '麒麟弓',
  'hanbing': '寒冰剑',
  'guding': '古锭刀',
  'zhuque': '朱雀羽扇',
};
const _targeted = {
  'sha',
  'leisha',
  'huosha',
  'juedou',
  'shunshou',
  'guohe',
  'huogong',
  'jiedao',
  'tiesuo',
  'lebu',
  'bingliang',
};
const _skills = {
  '蛊惑': 'bluff',
  '结姻': 'jieyin',
  '反间': 'fanjian',
  '苦肉': 'kurou',
  '制衡': 'zhiheng',
  '青囊': 'qingnang',
  '仁德': 'rende',
  '离间': 'lijian',
  '强袭': 'qiangxi',
  '挑衅': 'tiaoxin',
  '乱武': 'luanwu',
  '天义': 'tianyi',
  '直谏': 'zhijian',
  '驱虎': 'quhu',
  '乱击': 'luanji',
  '丈八蛇矛': 'zhangba',
  '木牛流马': 'muniu',
  '激将': 'jijiang',
  '奇谋': 'qimou',
  '缔盟': 'dimeng',
  '攻心': 'gongxin',
  '业炎': 'yeyan',
  '无前': 'wuqian',
  '神愤': 'shenfen',
  '龙魂': 'longhun',
  '极略 · 制衡': 'jilueZhiheng',
  '极略 · 完杀': 'jilueWansha',
  '黄天': 'huangtian',
  '制霸': 'zhiba',
};
const _slots = ['weapon', 'armor', 'offense', 'defense', 'treasure'];

String duelCardLabel(dynamic card) {
  if (card is! Map) return card.toString();
  const suits = {'club': '♣', 'diamond': '♦', 'heart': '♥', 'spade': '♠'};
  const ranks = {1: 'A', 11: 'J', 12: 'Q', 13: 'K'};
  final suit = suits[card['suit']] ?? '';
  final rank = ranks[card['rank']] ?? card['rank'] ?? '';
  final name = _names[card['name']] ?? card['name'] ?? card['info'] ?? '暗牌';
  return '$suit$rank $name'.trim();
}

String duelCardName(dynamic card) {
  if (card is! Map) return card.toString();
  return (_names[card['name']] ?? card['name'] ?? card['info'] ?? '暗牌')
      .toString();
}

String duelCardDescription(dynamic card) {
  if (card is! Map) return '这张牌暂时没有可用的规则说明。';
  return switch (card['name']?.toString()) {
    'sha' => '出牌阶段，对一名其他角色使用。目标需要使用闪响应，否则受到 1 点伤害。',
    'leisha' => '雷属性杀。出牌阶段，对一名其他角色使用，造成 1 点雷属性伤害。',
    'huosha' => '火属性杀。出牌阶段，对一名其他角色使用，造成 1 点火属性伤害。',
    'shan' => '当你成为杀的目标时使用，抵消这张杀。',
    'tao' => '出牌阶段使用，令一名角色回复 1 点体力。濒死时也可以使用。',
    'jiu' => '出牌阶段使用，本回合下一张杀造成的伤害加 1。濒死时使用可以回复 1 点体力。',
    'juedou' => '出牌阶段，对一名其他角色使用。双方轮流打出杀，无法打出者受到 1 点伤害。',
    'shunshou' => '出牌阶段，对距离 1 以内的一名其他角色使用，获得其一张牌。',
    'guohe' => '出牌阶段，对一名其他角色使用，弃置其区域内的一张牌。',
    'huogong' => '出牌阶段，对一名有手牌的角色使用。展示其一张手牌并造成 1 点火属性伤害。',
    'jiedao' => '出牌阶段，对装备武器的一名角色使用，令其对指定目标使用杀，否则你获得其武器。',
    'tiesuo' => '重铸此牌，摸一张牌。也可以对至多两名角色使用，横置或重置其武将牌。',
    'lebu' => '延时锦囊。判定不为红桃时，跳过其出牌阶段。',
    'bingliang' => '延时锦囊。判定不为梅花时，跳过其摸牌阶段。',
    'wuxie' => '在锦囊牌生效前使用，抵消该锦囊牌对一名角色产生的效果。',
    'wugu' => '所有角色各选择并获得一张亮出的牌。',
    'taoyuan' => '所有角色各回复 1 点体力。',
    'nanman' => '所有其他角色依次打出一张杀，否则受到 1 点伤害。',
    'wanjian' => '所有其他角色依次打出一张闪，否则受到 1 点伤害。',
    'wuzhong' => '摸两张牌。',
    'bagua' => '防具。需要使用闪时，可以进行判定，红色视为打出闪。',
    'tengjia' => '防具。普通杀和南蛮入侵对你无效。受到火焰伤害时，伤害加 1。',
    'baiyin' => '防具。你受到的伤害大于 1 时，将其减至 1。失去后回复 1 点体力。',
    'renwang' => '防具。黑色杀对你无效。',
    'muniu' => '宝物。可以将牌置于木牛流马下，并将其移动给其他角色。',
    'zhuge' => '武器。出牌阶段，你可以使用任意张杀。',
    'qinggang' => '武器。你使用杀指定目标后，无视其防具。',
    'cixiong' => '武器。你使用杀指定异性目标后，可以弃置一张牌，令其选择弃牌或失去 1 点体力。',
    'qinglong' => '武器。杀被闪避后，可以对同一目标继续使用杀。',
    'zhangba' => '武器。可以将两张手牌当杀使用。',
    'guanshi' => '武器。杀被闪避后，可以弃置两张牌令该杀继续生效。',
    'fangtian' => '武器。使用最后一张手牌作为杀时，可以指定至多三名目标。',
    'qilin' => '武器。杀命中后，可以弃置目标装备区的一张牌。',
    'hanbing' => '武器。杀命中后，可以改为弃置目标两张牌，防止伤害。',
    'guding' => '武器。杀对没有手牌的目标造成的伤害加 1。',
    'zhuque' => '武器。可以将普通杀当火杀使用。',
    _ => '这张牌可以在当前阶段按照牌面规则使用。点击“用作”可以查看可转换的用法。',
  };
}

String duelCardType(dynamic card) {
  if (card is! Map) return '卡牌';
  final name = card['name']?.toString();
  if ({'sha', 'leisha', 'huosha', 'shan', 'tao', 'jiu'}.contains(name)) {
    return '基本牌';
  }
  if ({
    'juedou',
    'shunshou',
    'guohe',
    'huogong',
    'jiedao',
    'tiesuo',
    'wuxie',
    'wugu',
    'taoyuan',
    'nanman',
    'wanjian',
    'wuzhong',
  }.contains(name)) {
    return '锦囊牌';
  }
  if ({'lebu', 'bingliang', 'shandian'}.contains(name)) return '延时锦囊';
  return '装备牌';
}

class DuelCardInfoPanel extends StatelessWidget {
  const DuelCardInfoPanel({
    super.key,
    required this.card,
    this.compact = false,
  });

  final Map card;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final red = card['suit'] == 'heart' || card['suit'] == 'diamond';
    final label = duelCardLabel(card);
    final p = Theme.of(context).colorScheme;
    final rank = card['suit'] == null ? '' : label.split(' ').first;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(12, compact ? 8 : 10, 12, compact ? 8 : 10),
      decoration: BoxDecoration(
        color: const Color(0x6620373a),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x66f2d397)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: compact ? 46 : 52,
            height: compact ? 64 : 72,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xfff7efd9),
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black45,
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$rank\n${duelCardName(card)}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: red
                      ? const Color(0xffae3428)
                      : const Color(0xff232825),
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  height: 1.08,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        duelCardName(card),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.primary.withValues(alpha: .22),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        child: Text(
                          duelCardType(card),
                          style: TextStyle(
                            color: p.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  duelCardDescription(card),
                  style: const TextStyle(
                    color: Color(0xffd8e7dd),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DuelCardFace extends StatelessWidget {
  const DuelCardFace({
    super.key,
    required this.card,
    this.selected = false,
    this.onTap,
  });
  final Map card;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final red = card['suit'] == 'heart' || card['suit'] == 'diamond';
    final label = duelCardLabel(card);
    final name = (_names[card['name']] ?? card['name'] ?? card['info'] ?? '暗牌')
        .toString();
    final mark = label.endsWith(name)
        ? label.substring(0, label.length - name.length).trim()
        : '';
    final ink = red ? const Color(0xffae3428) : const Color(0xff232825);
    return Semantics(
      label: label,
      button: onTap != null,
      selected: selected,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          transform: Matrix4.translationValues(0, selected ? -16 : 0, 0),
          width: 60,
          height: 86,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xfff7efd9),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected
                  ? const Color(0xffffce54)
                  : const Color(0xffae9363),
              width: selected ? 2.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: selected ? const Color(0x99ffba2a) : Colors.black45,
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                mark,
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  height: 1,
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    name.characters.join('\n'),
                    style: TextStyle(
                      fontSize: 22,
                      color: ink,
                      fontWeight: FontWeight.w900,
                      height: 1.05,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Icon(
                  red ? Icons.local_fire_department : Icons.shield_outlined,
                  size: 13,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DuelTurn extends StatefulWidget {
  const DuelTurn({
    super.key,
    required this.player,
    required this.players,
    required this.pending,
    required this.onMove,
    required this.onTargeting,
    required this.target,
    required this.remaining,
    required this.serverOrigin,
    required this.sessionCookie,
    this.onSkinSelected,
  });
  final Map<String, dynamic> player;
  final List players;
  final Map<String, dynamic>? pending;
  final int? remaining;
  final ValueChanged<Map<String, dynamic>> onMove;
  final void Function(bool, int?) onTargeting;
  final int? target;
  final String serverOrigin;
  final String? sessionCookie;
  final ValueChanged<String>? onSkinSelected;

  @override
  State<DuelTurn> createState() => _DuelTurnState();
}

class _DuelTurnState extends State<DuelTurn> {
  final _selected = <int>[];
  int? get _target => widget.target;
  int? _top;
  Map? _card;
  Map? _choiceInfo;
  String? _use;
  int? _pickedHeroIndex;

  void _move(Map<String, dynamic> move) {
    widget.onMove({'id': widget.pending!['id'], ...move});
  }

  @override
  Widget build(BuildContext context) {
    final prompt = widget.pending;
    final kind = prompt?['kind'];
    final choices = prompt?['choices'] as List? ?? const [];
    final remaining = widget.remaining;
    if (kind == 'hero' && prompt != null) {
      return _heroPick(prompt, choices);
    }
    if (kind == 'hero' && prompt != null) {
      return _heroPick(prompt, choices);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (prompt != null) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  prompt['label'] ?? '请选择',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (remaining != null)
                TweenAnimationBuilder<double>(
                  key: ValueKey(remaining),
                  tween: Tween(begin: remaining / 1000, end: 0),
                  duration: Duration(milliseconds: remaining),
                  builder: (_, seconds, _) => Text('${seconds.ceil()} 秒'),
                ),
            ],
          ),
          for (final look in prompt['looks'] ?? const [])
            Text(
              '${look[0]} · ${(look[1] as List).map(duelCardLabel).join('、')}',
            ),
          if (prompt['gift'] is List)
            Text((prompt['gift'] as List).map(duelCardLabel).join('、')),
          if (kind == 'cards' || kind == 'sort')
            ..._chooseCards(prompt, choices)
          else if (kind == 'pick')
            _pick(prompt['groups'])
          else if (kind == 'hero')
            _heroPick(prompt, choices)
          else if (kind != 'play')
            Wrap(
              spacing: 8,
              children: [
                for (final (i, choice) in choices.indexed)
                  FilledButton.tonal(
                    onPressed: () =>
                        _move({'pick': kind == 'players' ? choice : i}),
                    child: Text(
                      kind == 'players'
                          ? widget.players[choice]['name']
                          : choice.toString(),
                    ),
                  ),
              ],
            ),
          for (final (i, extra)
              in (prompt['extras'] as List? ?? const []).indexed)
            OutlinedButton(
              onPressed: () => _move({'extra': i}),
              child: Text(extra[1]),
            ),
        ],
        if (kind != 'hero' && kind != 'cards') ..._hand(kind == 'play'),
        if (kind != 'play' && prompt?['skip'] is String)
          OutlinedButton(
            onPressed: () => _move({'skip': true}),
            child: Text(prompt!['skip']),
          ),
      ],
    );
  }

  Widget _heroPick(Map<String, dynamic> prompt, List choices) {
    final identity = widget.player['identity']?.toString();
    final tip = identity == null || identity.isEmpty
        ? '选一名武将'
        : '你是$identity · 选一名武将';
    final lordExtra = identity == '地主'
        ? '，地主再加 1'
        : identity == '主公'
            ? '，主公再加 1'
            : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tip,
                style: const TextStyle(
                  color: Color(0xfffff0c8),
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (widget.remaining != null)
              _countdownPill(widget.remaining!),
          ],
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Text(
            '点立绘可看原画与换皮肤',
            style: TextStyle(color: Color(0xff9dd8bc), fontSize: 11),
          ),
        ),
        Expanded(
          child: ValueListenableBuilder<Map<String, String>>(
            valueListenable: duelWornSkins,
            builder: (context, _, _) => ListView.separated(
              primary: false,
              itemCount: choices.length,
              separatorBuilder: (_, _) => const SizedBox(height: 7),
              itemBuilder: (context, index) {
                final heroName = choices[index].toString();
                final info = duelHeroInfo(heroName);
                final selected = _pickedHeroIndex == index;
                final skins = duelSkinsFor(heroName);
                return GestureDetector(
                  onTap: () => setState(() => _pickedHeroIndex = index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xff6b2d22)
                          : const Color(0xff132326),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? const Color(0xffffd56b)
                            : const Color(0x66c9a35a),
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 88,
                          height: 122,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              DuelHeroPortrait(
                                heroName: heroName,
                                serverOrigin: widget.serverOrigin,
                                sessionCookie: widget.sessionCookie,
                                onTap: () => showDuelHeroSkinSheet(
                                  context,
                                  heroName: heroName,
                                  serverOrigin: widget.serverOrigin,
                                  sessionCookie: widget.sessionCookie,
                                  selectedSkinId: duelWornSkins.value[heroName],
                                  onSkinSelected: widget.onSkinSelected,
                                ),
                              ),
                              Positioned(
                                left: 3,
                                right: 3,
                                bottom: 3,
                                child: DecoratedBox(
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [Colors.transparent, Color(0xdd081315)],
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Text(
                                      heroName,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Color(0xfffff0c8),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 2,
                                top: 2,
                                child: DecoratedBox(
                                  decoration: const BoxDecoration(
                                    color: Color(0xcc173c3a),
                                    borderRadius: BorderRadius.all(Radius.circular(5)),
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                    child: Text(
                                      '原画 · ${skins.length}款',
                                      style: TextStyle(color: Color(0xffd2f2dc), fontSize: 10),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${info?.group ?? '群'} · ${info?.hp ?? 0} 体力$lordExtra',
                                style: const TextStyle(
                                  color: Color(0xff9dd8bc),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (duelEasyHeroes.contains(heroName))
                                const Padding(
                                  padding: EdgeInsets.only(top: 3),
                                  child: Text(
                                    '好上手',
                                    style: TextStyle(
                                      color: Color(0xff73e0b2),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              for (final skill in info?.skills ?? const <DuelHeroSkill>[])
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '${skill.name}  ',
                                          style: const TextStyle(
                                            color: Color(0xffffd56b),
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        TextSpan(
                                          text: duelLordSkills.contains(skill.name) && identity != '主公'
                                              ? '主公才有的技能'
                                              : skill.info,
                                          style: const TextStyle(
                                            color: Color(0xffd8e7dd),
                                            fontSize: 11,
                                            height: 1.3,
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
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _pickedHeroIndex == null
              ? null
              : () => _move({'pick': _pickedHeroIndex}),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xffb43b29),
            foregroundColor: const Color(0xfffff0c8),
            disabledBackgroundColor: const Color(0xff3b3530),
          ),
          child: Text(
            _pickedHeroIndex == null
                ? '点选一名武将'
                : '就用 ${choices[_pickedHeroIndex!]}',
          ),
        ),
      ],
    );
  }

  Widget _pick(List groups) {
    final labels = <String>[];
    for (final group in groups) {
      final cards = group[1];
      if (cards is int) {
        for (var i = 1; i <= cards; i++) {
          labels.add('${group[0]} $i');
        }
      } else {
        for (final card in cards) {
          labels.add('${group[0]} · ${duelCardLabel(card)}');
        }
      }
    }
    return Wrap(
      spacing: 8,
      children: [
        for (final (i, label) in labels.indexed)
          OutlinedButton(
            onPressed: () => _move({'pick': i}),
            child: Text(label),
          ),
      ],
    );
  }

  List<Widget> _chooseCards(Map prompt, List choices) {
    final sort = prompt['kind'] == 'sort';
    final max = sort ? choices.length : prompt['max'] ?? 1;
    final min = sort ? max : prompt['min'] ?? 1;
    final top = prompt['keep'] ?? _top ?? choices.length;
    return [
      if (sort)
        Text('依次点选全部牌 · ${prompt['piles']?.join(' / ') ?? '牌堆顶 / 牌堆底'}'),
      Wrap(
        spacing: 6,
        children: [
          for (final (index, card) in choices.indexed)
            FilterChip(
              selected: _selected.contains(index),
              label: Text(
                '${sort && _selected.contains(index) ? '${_selected.indexOf(index) + 1}. ' : ''}${duelCardLabel(card)}',
              ),
              onSelected: (on) => setState(() {
                if (!on) {
                  _selected.remove(index);
                  if (_choiceInfo == card) _choiceInfo = null;
                } else {
                  if (max == 1) _selected.clear();
                  if (_selected.length < max) _selected.add(index);
                  _choiceInfo = card;
                }
              }),
            ),
        ],
      ),
      if (_choiceInfo != null) ...[
        const SizedBox(height: 8),
        DuelCardInfoPanel(card: _choiceInfo!, compact: true),
      ],
      if (sort && prompt['keep'] == null)
        DropdownButton<int>(
          value: top,
          items: [
            for (var i = 0; i <= choices.length; i++)
              DropdownMenuItem(value: i, child: Text('顶部 $i 张')),
          ],
          onChanged: (v) => setState(() => _top = v),
        ),
      FilledButton(
        onPressed:
            _selected.isNotEmpty &&
                _selected.length >= min &&
                _selected.length <= max
            ? () => _move({'pick': _selected.toList(), if (sort) 'top': top})
            : null,
        child: Text(prompt['verb'] ?? '确认选择'),
      ),
    ];
  }

  List<Widget> _hand(bool playing) {
    final player = widget.player;
    final skills = <String>{
      ...?(player['skills'] as List?)?.cast<String>(),
      for (final slot in ['weapon', 'treasure'])
        if (player[slot] != null) _names[player[slot]['name']] ?? '',
    };
    if (skills.contains('极略')) skills.addAll(['极略 · 制衡', '极略 · 完杀']);
    final cards = [
      ...?player['hand'] as List?,
      ...?player['cargo'] as List?,
      if (playing) ...[
        if (skills.contains('急袭')) ...?player['fields'] as List?,
        if (skills.intersection({'武圣', '奇袭', '国色', '断粮', '龙魂'}).isNotEmpty)
          for (final slot in _slots)
            if (player[slot] != null) player[slot],
      ],
    ];
    final card = _card;
    final needTarget = _targeted.contains(_use);
    return [
      if (playing)
        Row(
          children: [
            if (card != null)
              Expanded(
                child: FilledButton(
                  onPressed: needTarget && _target == null
                      ? null
                      : () => _move({
                          'card': card['no'],
                          'name': _use,
                          if (needTarget) 'target': _target,
                        }),
                  child: Text(needTarget && _target == null ? '点选上方目标' : '出牌'),
                ),
              ),
            if (widget.pending?['skip'] is String)
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _move({'skip': true}),
                  child: Text(widget.pending!['skip']),
                ),
              ),
          ],
        ),
      if (cards.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(top: 18, bottom: 4),
          child: Row(
            spacing: 6,
            children: [
              for (final item in cards)
                DuelCardFace(
                  card: item,
                  selected: card != null && card['no'] == item['no'],
                  onTap: !playing
                      ? null
                      : () {
                          final on = card == null || card['no'] != item['no'];
                          HapticFeedback.selectionClick();
                          setState(() {
                            _card = on ? item : null;
                            _use = on ? item['name'] : null;
                          });
                          widget.onTargeting(_targeted.contains(_use), null);
                        },
                ),
            ],
          ),
        ),
      if (card != null) ...[
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          switchInCurve: Curves.easeOutCubic,
          child: DuelCardInfoPanel(
            key: ValueKey(card['no'] ?? duelCardLabel(card)),
            card: card,
            compact: true,
          ),
        ),
      ],
      if (playing && card != null) ...[
        Wrap(
          spacing: 6,
          children: [
            for (final way in _forms(skills, card))
              ChoiceChip(
                label: Text('用作${_names[way] ?? way}'),
                selected: _use == way,
                onSelected: (_) {
                  setState(() => _use = way);
                  widget.onTargeting(_targeted.contains(way), null);
                },
              ),
            if (_use == 'tiesuo')
              TextButton(
                onPressed: () => _move({'card': card['no'], 'recast': true}),
                child: const Text('重铸'),
              ),
          ],
        ),
      ],
      if (skills.isNotEmpty) Text(skills.join(' · ')),
      if (playing)
        Wrap(
          spacing: 6,
          children: [
            for (final skill in skills)
              if (_skills.containsKey(skill))
                TextButton(
                  onPressed: () => _move({'skill': _skills[skill]}),
                  child: Text('发动$skill'),
                ),
          ],
        ),
    ];
  }

  Widget _countdownPill(int remaining) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x99233538),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x88c9a35a)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: TweenAnimationBuilder<double>(
          key: ValueKey(remaining),
          tween: Tween(begin: remaining / 1000, end: 0),
          duration: Duration(milliseconds: remaining),
          builder: (_, seconds, _) => Text(
            '${seconds.ceil()} 秒',
            style: const TextStyle(
              color: Color(0xfff2d397),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Set<String> _forms(Set<String> skills, Map card) {
    final suit = card['suit'];
    final red = suit == 'diamond' || suit == 'heart';
    const soul = {
      'diamond': 'huosha',
      'heart': 'tao',
      'spade': 'wuxie',
      'club': 'shan',
    };
    return {
      card['name'],
      if (skills.contains('龙胆') && card['name'] == 'shan' ||
          skills.contains('武圣') && red ||
          skills.contains('武神') && suit == 'heart')
        'sha',
      if (skills.contains('奇袭') && !red) 'guohe',
      if (skills.contains('国色') && suit == 'diamond') 'lebu',
      if (skills.contains('断粮') && !red) 'bingliang',
      if (skills.contains('火计') && red) 'huogong',
      if (skills.contains('连环') && suit == 'club') 'tiesuo',
      if (skills.contains('酒池') && suit == 'spade') 'jiu',
      if (skills.contains('双雄')) 'juedou',
      if (skills.contains('龙魂') && soul.containsKey(suit)) soul[suit]!,
      if (skills.contains('急袭')) 'shunshou',
    };
  }
}
