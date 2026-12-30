import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/repositories/chat_repository.dart';
import 'duel_landscape.dart';
import 'duel_heroes.dart';
import 'duel_turn.dart';

const _gold = Color(0xfff2d397);
const _ink = Color(0xff101c1e);

class DuelBoard extends StatefulWidget {
  const DuelBoard({
    super.key,
    required this.groupId,
    required this.frame,
    required this.log,
    required this.onCommand,
    required this.onBack,
    required this.disabled,
    required this.syncing,
    required this.serverOrigin,
    required this.sessionCookie,
  });
  final int groupId;
  final Map<String, dynamic> frame;
  final List<String> log;
  final ValueChanged<Map<String, dynamic>> onCommand;
  final VoidCallback onBack;
  final bool disabled;
  final bool syncing;
  final String serverOrigin;
  final String? sessionCookie;
  @override
  State<DuelBoard> createState() => _DuelBoardState();
}

class _DuelBoardState extends State<DuelBoard> {
  bool _side = true;
  bool _drawer = false;
  bool _targeting = false;
  int? _target;
  final _draft = TextEditingController();
  Map get game => widget.frame['game'];
  List get players => game['players'];
  int get seat => widget.frame['seat'];
  bool get ended => widget.frame['state'] == 'ended';

  @override
  void initState() {
    super.initState();
    loadDuelWornSkins();
  }

  @override
  void didUpdateWidget(DuelBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frame['epoch'] != widget.frame['epoch'] ||
        oldWidget.frame['game']['pending']?['id'] != game['pending']?['id']) {
      _target = null;
      _targeting = false;
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: JinhuanTheme.dark.copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _gold,
            foregroundColor: _ink,
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: _gold),
        ),
      ),
      child: Material(
        color: _ink,
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 760;
            final visible = wide ? _side : _drawer;
            void toggle() => setState(() {
              if (wide) {
                _side = !_side;
              } else {
                _drawer = !_drawer;
              }
            });
            final chat = _DuelChat(
              groupId: widget.groupId,
              log: widget.log,
              draft: _draft,
              onClose: toggle,
            );
            return Stack(
              children: [
                Row(
                  children: [
                    if (wide && visible) SizedBox(width: 320, child: chat),
                    Expanded(child: _arena(box.maxHeight, toggle)),
                  ],
                ),
                if (!wide && visible) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: toggle,
                      child: const ColoredBox(color: Colors.black45),
                    ),
                  ),
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: box.maxHeight < 430 ? 1 : .76,
                        widthFactor: 1,
                        child: chat,
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _arena(double height, VoidCallback toggle) {
    final mine = seat < 0 ? null : players[seat];
    final auto = mine?['auto'] == true;
    final turn = game['turn'];
    final current = turn is int && turn >= 0 && turn < players.length
        ? players[turn]['name']
        : null;
    final picking = game['phase'] == 'hero';
    final status = ended
        ? (game['result']?['text'] ?? '本局结束')
        : picking
        ? '选择武将'
        : current == null
        ? '等待行动'
        : '$current 的回合';
    final pending = game['pending'];
    final compact = height < 540;
    final heading = picking ? '选将' : '第 ${game['round'] ?? 1} 轮';
    return Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(child: CustomPaint(painter: DuelLandscape())),
        Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: '返回大厅',
                  onPressed: widget.onBack,
                  icon: const Icon(
                    LucideIcons.chevronLeft,
                    color: _gold,
                    size: 19,
                  ),
                ),
                Expanded(
                  child: Text(
                    seat < 0 ? '$heading · 旁观' : heading,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _gold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.syncing)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: JinhuanLoadingPill(
                      text: '同步中',
                      backgroundColor: Color(0x66304749),
                      borderColor: Color(0x66C9A35A),
                      textColor: _gold,
                      iconColor: _gold,
                    ),
                  ),
                TextButton(onPressed: toggle, child: const Text('聊天')),
                if (mine != null && !ended)
                  TextButton(
                    onPressed: () =>
                        widget.onCommand({'do': 'auto', 'on': !auto}),
                    child: Text(auto ? '取消托管' : '托管'),
                  ),
                if (mine != null)
                  IconButton(
                    tooltip: ended ? '离桌' : '托管离桌',
                    onPressed: () => widget.onCommand({'do': 'leave'}),
                    icon: const Icon(
                      LucideIcons.logOut,
                      size: 18,
                      color: _gold,
                    ),
                  ),
              ],
            ),
            if (height >= 220)
              ValueListenableBuilder<Map<String, String>>(
                valueListenable: duelWornSkins,
                builder: (context, _, _) => SizedBox(
                  height: compact ? 82 : 124,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (index, player) in players.indexed)
                          _seat(index, player, compact),
                      ],
                    ),
                  ),
                ),
              ),
            if (!(picking && pending?['kind'] == 'hero'))
              Expanded(
                child: AbsorbPointer(
                  absorbing: widget.disabled,
                  child: _table(),
                ),
              ),
            if (height >= 150)
              if (picking && pending?['kind'] == 'hero')
                Expanded(
                  child: AbsorbPointer(
                    absorbing: widget.disabled,
                    child: Padding(
                      key: ValueKey((widget.frame['epoch'], pending?['id'])),
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      child: DuelTurn(
                        player: mine!,
                        players: players,
                        pending: pending,
                        remaining: widget.frame['left'],
                        target: _target,
                        serverOrigin: widget.serverOrigin,
                        sessionCookie: widget.sessionCookie,
                        onSkinSelected: (skinId) => widget.onCommand({
                          'do': 'skin',
                          'skin': skinId,
                        }),
                        onTargeting: (choosing, index) => setState(() {
                          _targeting = choosing;
                          _target = index;
                        }),
                        onMove: (move) => widget.onCommand({
                          'do': 'act',
                          'move': move,
                        }),
                      ),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: height * (compact ? 0.42 : 0.41),
                  ),
                  child: AbsorbPointer(
                    absorbing: widget.disabled,
                    child: SingleChildScrollView(
                      key: ValueKey((widget.frame['epoch'], pending?['id'])),
                      primary: false,
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (pending == null || ended || mine == null)
                            Text(
                              status,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (mine != null && ended)
                            FilledButton(
                              onPressed: () =>
                                  widget.onCommand({'do': 'again'}),
                              child: const Text('再来一局'),
                            ),
                          if (mine != null && !ended)
                            DuelTurn(
                              player: mine,
                              players: players,
                              pending: pending,
                              remaining: widget.frame['left'],
                              target: _target,
                              serverOrigin: widget.serverOrigin,
                              sessionCookie: widget.sessionCookie,
                              onSkinSelected: (skinId) => widget.onCommand({
                                'do': 'skin',
                                'skin': skinId,
                              }),
                              onTargeting: (choosing, index) => setState(() {
                                _targeting = choosing;
                                _target = index;
                              }),
                              onMove: (move) => widget.onCommand({
                                'do': 'act',
                                'move': move,
                              }),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ],
    );
  }

  Widget _seat(int index, Map player, bool compact) {
    final dead = player['dead'] == true;
    final active = !ended && game['turn'] == index;
    final selected = _target == index;
    final hand = player['hand'];
    final count = hand is List ? hand.length : hand ?? 0;
    final identity = player['identity'] ?? '';
    final name = player['name'] ?? '群友';
    final role = player['role']?.toString();
    final avatar = widget.frame['seats'][index]?['avatar'];
    final hp = player['hp'] ?? 0;
    final maxHp = player['maxHp'] ?? 0;
    final detail = [
      if (player['auto'] == true) '托管',
      if (player['linked'] == true) '连环',
      if (player['facedown'] == true) '翻面',
      for (final slot in ['weapon', 'armor', 'offense', 'defense', 'treasure'])
        if (player[slot] != null) duelCardLabel(player[slot]),
      for (final card in player['judge'] ?? const [])
        '判定 ${duelCardLabel(card)}',
    ].join(' · ');
    final canPick =
        (_targeting ||
            game['pending']?['kind'] == 'players' &&
                game['pending']['choices'].contains(index)) &&
        !dead;
    final canInspect = role != null && role.isNotEmpty && !_targeting;
    final border = selected
        ? Colors.amberAccent
        : active
        ? const Color(0xffff946d)
        : _gold;
    return GestureDetector(
      onTap: canPick || canInspect
          ? () {
              if (_targeting) {
                setState(() => _target = index);
              } else if (canPick) {
                widget.onCommand({
                  'do': 'act',
                  'move': {'id': game['pending']['id'], 'pick': index},
                });
              } else if (role != null) {
                showDuelHeroSkinSheet(
                  context,
                  heroName: role,
                  serverOrigin: widget.serverOrigin,
                  sessionCookie: widget.sessionCookie,
                  player: player,
                  selectedSkinId: duelWornSkins.value[role],
                  onSkinSelected: index == seat
                      ? (skinId) => widget.onCommand({
                            'do': 'skin',
                            'skin': skinId,
                          })
                      : null,
                );
              }
            }
          : null,
      child: Opacity(
        opacity: dead ? 0.45 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: SizedBox(
            width: compact ? 82 : 92,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 92,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      height: 84,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0xff22363a),
                            identity == '地主'
                                ? const Color(0xff862e22)
                                : const Color(0xff195049),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: border,
                          width: active || selected ? 2 : 1,
                        ),
                        boxShadow: active || selected
                            ? [
                                BoxShadow(
                                  color: border.withValues(alpha: .48),
                                  blurRadius: 9,
                                ),
                              ]
                            : null,
                      ),
                      child: Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          if (role != null && role.isNotEmpty)
                            Positioned(
                              top: 2,
                              left: 2,
                              right: 2,
                              height: 58,
                              child: DuelHeroPortrait(
                                heroName: role,
                                serverOrigin: widget.serverOrigin,
                                sessionCookie: widget.sessionCookie,
                                face: false,
                                width: 88,
                                height: 58,
                              ),
                            )
                          else
                            Positioned(
                              top: 5,
                              child: JinhuanAvatar(
                                name: name,
                                imageUrl: avatar,
                                size: 34,
                              ),
                            ),
                          Positioned(
                            left: 0,
                            child: ColoredBox(
                              color: identity == '地主'
                                  ? const Color(0xffb23f29)
                                  : const Color(0xff375450),
                              child: Text(
                                ' $identity ',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            child: ColoredBox(
                              color: _gold,
                              child: Text(
                                ' $count ',
                                style: const TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 40,
                            left: 2,
                            right: 2,
                            child: Text(
                              role ?? '选将中',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 2,
                            child: Text(
                              dead
                                  ? '已离场'
                                  : maxHp == 0
                                  ? ''
                                  : '♥ $hp/$maxHp',
                              style: const TextStyle(
                                color: Color(0xff92f4c2),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      index == seat ? '$name · 我' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    if (detail.isNotEmpty)
                      Tooltip(
                        message: detail,
                        child: Text(
                          detail,
                          style: const TextStyle(
                            color: Color(0xff93e2bd),
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _table() {
    final table = game['table'] as List? ?? const [];
    final cards = table.where((play) => play['card'] is Map).toList();
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(scale: animation, child: child),
          ),
          child: cards.isEmpty
              ? const SizedBox(key: ValueKey('empty-table'), height: 1)
              : Container(
                  key: ValueKey(
                    cards.map((play) => play['card']['no']).join(','),
                  ),
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  decoration: BoxDecoration(
                    color: const Color(0x32102024),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x55f2d397)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x55000000),
                        blurRadius: 18,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.sparkles, color: _gold, size: 13),
                          SizedBox(width: 5),
                          Text(
                            '出牌区',
                            style: TextStyle(
                              color: _gold,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        reverse: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            for (final play in cards)
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    DuelCardFace(
                                      card: play['card'],
                                      onTap: () => _showCardDetails(
                                        play['card'],
                                        owner:
                                            play['by'] is int &&
                                                play['by'] < players.length
                                            ? players[play['by']]['name']
                                                  ?.toString()
                                            : null,
                                      ),
                                    ),
                                    if (play['by'] is int)
                                      SizedBox(
                                        width: 76,
                                        child: Text(
                                          players[play['by']]['name'],
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.white,
                                            backgroundColor: Colors.black54,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  void _showCardDetails(Map card, {String? owner}) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xff102124),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (owner != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '$owner 打出的牌',
                    style: const TextStyle(
                      color: Color(0xffd8e7dd),
                      fontSize: 12,
                    ),
                  ),
                ),
              DuelCardInfoPanel(card: card),
            ],
          ),
        ),
      ),
    );
  }
}

class _DuelChat extends ConsumerStatefulWidget {
  const _DuelChat({
    required this.groupId,
    required this.log,
    required this.draft,
    required this.onClose,
  });
  final int groupId;
  final List<String> log;
  final TextEditingController draft;
  final VoidCallback onClose;
  @override
  ConsumerState<_DuelChat> createState() => _DuelChatState();
}

class _DuelChatState extends ConsumerState<_DuelChat> {
  bool _busy = false;
  Future<void> _send() async {
    final body = widget.draft.text;
    if (_busy || body.trim().isEmpty) return;
    setState(() => _busy = true);
    final sent = await ref
        .read(chatProvider.notifier)
        .sendGroupMessage(widget.groupId, body);
    if (!mounted) return;
    if (sent != null && widget.draft.text == body) widget.draft.clear();
    if (sent == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请在群聊确认发送结果')));
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref
        .watch(chatProvider.select((s) => s.messagesForGroup(widget.groupId)))
        .reversed
        .where((m) => !m.deleted && !m.isSystem && m.body.isNotEmpty)
        .take(50)
        .toList();
    return Container(
      decoration: const BoxDecoration(
        color: _ink,
        border: Border(right: BorderSide(color: Color(0x55c9a35a))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '聊天和记录',
                  style: TextStyle(color: _gold, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                onPressed: widget.onClose,
                tooltip: '收起聊天',
                icon: const Icon(LucideIcons.x, size: 18),
              ),
            ],
          ),
          if (widget.log.isNotEmpty)
            Expanded(
              child: ListView.builder(
                reverse: true,
                primary: false,
                itemCount: widget.log.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(
                    widget.log[widget.log.length - 1 - i],
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: _gold),
                  ),
                ),
              ),
            ),
          const Divider(height: 1),
          Expanded(
            flex: 2,
            child: ListView.builder(
              reverse: true,
              primary: false,
              itemCount: messages.length,
              itemBuilder: (_, i) {
                final m = messages[i];
                final user = m.sender;
                final name = user.anon == null
                    ? user.displayName
                    : user.anon?['name']?.toString() ?? '群友';
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      JinhuanAvatar(
                        name: name,
                        imageUrl: user.anon == null ? user.avatar : null,
                        size: 26,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '$name  ',
                                style: const TextStyle(color: _gold),
                              ),
                              TextSpan(text: m.body),
                            ],
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TextField(
              controller: widget.draft,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: '发到群聊',
                suffixIcon: IconButton(
                  tooltip: '发送到群聊',
                  onPressed: _busy ? null : _send,
                  icon: const Icon(LucideIcons.send, size: 18),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
