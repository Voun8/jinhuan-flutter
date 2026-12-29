import 'package:flutter/material.dart';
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
  });
  final Map<String, dynamic> player;
  final List players;
  final Map<String, dynamic>? pending;
  final int? remaining;
  final ValueChanged<Map<String, dynamic>> onMove;
  final void Function(bool, int?) onTargeting;
  final int? target;

  @override
  State<DuelTurn> createState() => _DuelTurnState();
}

class _DuelTurnState extends State<DuelTurn> {
  final _selected = <int>[];
  int? get _target => widget.target;
  int? _top;
  Map? _card;
  String? _use;

  void _move(Map<String, dynamic> move) {
    widget.onMove({'id': widget.pending!['id'], ...move});
  }

  @override
  Widget build(BuildContext context) {
    final prompt = widget.pending;
    final kind = prompt?['kind'];
    final choices = prompt?['choices'] as List? ?? const [];
    final remaining = widget.remaining;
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
                } else {
                  if (max == 1) _selected.clear();
                  if (_selected.length < max) _selected.add(index);
                }
              }),
            ),
        ],
      ),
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
