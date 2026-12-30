import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import 'duel_board.dart';
import 'duel_landscape.dart';
import 'duel_turn.dart';

const _duelBg = Color(0xFF0A1518);
const _duelInk = Color(0xFF0B1719);
const _duelGold = Color(0xFFF2D397);
const _duelGoldBright = Color(0xFFF3DFAE);
const _duelMuted = Color(0xFFB9B295);
const _duelRed = Color(0xFFC0402C);
const _duelRedDark = Color(0xFF8F2114);

class DuelScreen extends ConsumerStatefulWidget {
  const DuelScreen({super.key, required this.groupId, this.tableId});

  final int groupId;
  final String? tableId;

  @override
  ConsumerState<DuelScreen> createState() => _DuelScreenState();
}

class _DuelScreenState extends ConsumerState<DuelScreen> {
  late final AppLifecycleListener _lifecycle;
  late final JinhuanApiClient _api;
  String? _table;
  Map<String, dynamic>? _frame;
  CancelToken? _poll;
  bool _paused = false;
  bool _sending = false;
  bool _tableGone = false;
  String? _error;
  final _log = <String>[];

  @override
  void initState() {
    super.initState();
    _api = ref.read(jinhuanApiClientProvider);
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _paused = true;
        _poll?.cancel();
      },
      onResume: () {
        _paused = false;
        if (!_sending) _refresh();
      },
    );
    final id = widget.tableId;
    _table = id != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ? id : null;
    if (_table != null) {
      unawaited(_send({'do': 'sit'}));
    } else {
      _refresh();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _poll?.cancel();
    super.dispose();
  }

  void _open(String? id) {
    setState(() {
      _table = id;
      _frame = null;
      _error = null;
      _tableGone = false;
      _log.clear();
    });
    _refresh();
  }

  void _refresh() {
    _poll?.cancel();
    if (_paused) return;
    final token = _poll = CancelToken();
    unawaited(_watch(token));
  }

  Future<void> _watch(CancelToken token) async {
    var revision = 0;
    while (!token.isCancelled) {
      try {
        final data = await _api.watchDuel(
          widget.groupId,
          tableId: _table,
          revision: revision,
          cancelToken: token,
          after: _frame?['game']?['seq'] as int?,
          epoch: _frame?['epoch'] as String?,
        );
        if (token.isCancelled) return;
        if (data['rev'] is! int ||
            (_table == null ? data['tables'] : data['seats']) is! List) {
          setState(() => _error = '服务器返回的牌桌信息不完整');
          return;
        }
        revision = data['rev'];
        setState(() {
          if (_frame?['epoch'] != data['epoch']) _log.clear();
          final game = data['game'];
          if (game != null) {
            for (final entry in game['log'] as List? ?? const []) {
              if (entry['fx'] != null) continue;
              final from = entry['from'];
              final name = from == null
                  ? ''
                  : '${game['players'][from]['name']} ';
              final detail =
                  entry['text'] ??
                  (entry['card'] == null ? null : duelCardLabel(entry['card']));
              if (detail != null) _log.add('$name$detail');
            }
            if (_log.length > 30) _log.removeRange(0, _log.length - 30);
          }
          _frame = data;
          _error = null;
        });
        if (data['state'] == 'ended' && data['seat'] == -1) return;
      } on JinhuanApiException catch (error) {
        if (token.isCancelled) return;
        if (error.statusCode == 404 || error.message.contains('这桌已经散了')) {
          if (mounted) {
            setState(() {
              _tableGone = true;
              _error = error.message.contains('这桌已经散了')
                  ? error.message
                  : '这桌已经散了';
            });
          }
          return;
        }
        final retry =
            error.statusCode == null ||
            error.isRateLimited ||
            error.statusCode == 502 ||
            error.statusCode == 504;
        setState(() => _error = retry ? '连接中断，正在重连…' : error.message);
        if (!retry) return;
        revision = 0;
        await Future<void>.delayed(
          Duration(seconds: error.retryAfterSeconds ?? 3),
        );
      }
    }
  }

  Future<void> _send(Map<String, dynamic> body, {String? join}) async {
    if (body['do'] == 'skin') {
      final table = _table;
      if (table != null) {
        try {
          await _api.sendDuelCommand(widget.groupId, table, body);
        } catch (_) {}
      }
      return;
    }
    if (_sending) return;
    setState(() => _sending = true);
    _poll?.cancel();
    try {
      if (body['do'] == 'create' || body['do'] == 'practice') {
        final id = await _api.openChatDuelTable(widget.groupId);
        if (!mounted) return;
        if (body['do'] == 'practice') {
          _table = id;
          _frame = null;
          await _api.sendDuelCommand(widget.groupId, id, {
            'do': 'bot',
            'seat': 'all',
          });
          if (!mounted) return;
          await _api.sendDuelCommand(widget.groupId, id, {'do': 'start'});
        }
        if (mounted) _open(id);
        return;
      }
      final id = join ?? _table!;
      await _api.sendDuelCommand(widget.groupId, id, body);
      if (!mounted) return;
      if (body['do'] == 'call') JinhuanToast.show(context, '已发送群邀请');
      if (body['do'] == 'leave') {
        _open(null);
        return;
      }
      if (join != null) {
        _open(join);
        return;
      }
    } on JinhuanApiException catch (error) {
      if (!mounted) return;
      if (body['do'] == 'sit' && error.statusCode == 404) {
        _open(null);
        JinhuanToast.show(context, '牌桌已解散');
        return;
      }
      if (error.statusCode == 404 || error.message.contains('这桌已经散了')) {
        if (body['do'] == 'leave') {
          _open(null);
          JinhuanToast.show(context, '牌桌已解散');
          return;
        }
        setState(() {
          _tableGone = true;
          _error = error.message.contains('这桌已经散了')
              ? error.message
              : '这桌已经散了';
        });
        return;
      }
      JinhuanToast.show(context, error.message, type: JinhuanToastType.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(jinhuanApiClientProvider, (_, _) {
      _poll?.cancel();
      Navigator.of(context).pop();
    });
    final frame = _frame;
    final playing = frame?['game'] != null && frame?['broken'] == null;
    return PopScope(
      canPop: _table == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && (!_sending || _error != null || _tableGone)) {
          _open(null);
        }
      },
      child: Theme(
        data: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: Colors.transparent,
          colorScheme: const ColorScheme.dark(
            surface: _duelInk,
            primary: _duelGold,
            onPrimary: _duelBg,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const RepaintBoundary(child: CustomPaint(painter: DuelLandscape())),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0x660A1518), _duelBg],
                  stops: [0, .55, 1],
                ),
              ),
            ),
            Scaffold(
              backgroundColor: Colors.transparent,
              appBar: playing ? null : _topBar(frame),
              body: SafeArea(
                top: playing,
                child: Column(
                  children: [
                    if (_error != null)
                      _errorBanner(),
                    if (frame == null && _error == null)
                      const Expanded(
                        child: Center(
                          child: JinhuanLoading(
                            size: JinhuanLoadingSize.lg,
                            color: _duelGold,
                          ),
                        ),
                      ),
                    if (frame != null)
                      Expanded(
                        child: playing
                            ? DuelBoard(
                                groupId: widget.groupId,
                                frame: frame,
                                log: _log,
                                onCommand: (command) => _send(command),
                                onBack: () => _open(null),
                                disabled: _sending || _error != null,
                                syncing: _sending,
                                serverOrigin: _api.serverOrigin,
                                sessionCookie: _api.sessionCookie,
                              )
                            : AbsorbPointer(
                                absorbing: _sending || _error != null,
                                child: ListView(
                                  key: ValueKey((_table, frame['state'])),
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    10,
                                    14,
                                    26,
                                  ),
                                  children: _table == null
                                      ? _lobby(frame)
                                      : _room(frame),
                                ),
                              ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _topBar(Map<String, dynamic>? frame) {
    final inRoom = _table != null;
    return AppBar(
      backgroundColor: const Color(0xCC0B2022),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        tooltip: inRoom ? '返回大厅' : '返回',
        onPressed: _sending ? null : () => inRoom ? _open(null) : Navigator.of(context).pop(),
        icon: const Icon(Icons.chevron_left, color: _duelGold, size: 28),
      ),
      title: Text(
        inRoom ? '斗D主 · 等人开局' : '斗D主 · 青绿牌桌',
        style: const TextStyle(
          color: _duelGoldBright,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: .8,
          fontFamily: 'STKaiti',
        ),
      ),
      actions: [
        if (_sending)
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: JinhuanLoadingPill(
              text: '同步中',
              backgroundColor: Color(0x66304749),
              borderColor: Color(0x66C9A35A),
              textColor: _duelGold,
              iconColor: _duelGold,
            ),
          ),
        if (inRoom && (frame?['seat'] ?? -1) >= 0)
          TextButton(
            onPressed: () => _send({'do': 'leave'}),
            style: TextButton.styleFrom(foregroundColor: _duelGold),
            child: Text(frame?['state'] == 'playing' ? '托管离桌' : '离桌'),
          ),
      ],
    );
  }

  Widget _errorBanner() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xCC2A1A1B),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x66D88968)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off, size: 16, color: _duelGold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(color: _duelMuted, fontSize: 12),
            ),
          ),
          if (_table != null)
            TextButton(
              onPressed: () => _open(null),
              style: TextButton.styleFrom(foregroundColor: _duelRed),
              child: const Text('返回大厅'),
            ),
          if (!_tableGone)
            TextButton(
              onPressed: _refresh,
              style: TextButton.styleFrom(foregroundColor: _duelGold),
              child: const Text('重试'),
            ),
        ],
      ),
    );
  }

  List<Widget> _lobby(Map<String, dynamic> frame) {
    final tables = (frame['tables'] as List)
        .where((t) => t['options']?['mode'] == 'landlord')
        .toList();
    final seated = (frame['tables'] as List).any(
      (t) => t['seat'] >= 0 && t['left'] != true,
    );
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xB80B1719), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x47C9A35A))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('三人斗D主', style: TextStyle(color: _duelGoldBright, fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'STKaiti')),
          const SizedBox(height: 6),
          const Text('一名地主对两名农民。开桌后群里会收到邀请，人不够可补电脑，其余群友可旁观。', style: TextStyle(color: _duelMuted, fontSize: 13, height: 1.55)),
          const SizedBox(height: 12),
           SizedBox(
             width: double.infinity,
             height: 50,
             child: DecoratedBox(
               decoration: BoxDecoration(
                 gradient: const LinearGradient(colors: [_duelRed, _duelRedDark]),
                 borderRadius: BorderRadius.circular(9),
                 border: Border.all(color: const Color(0xB3FFD9A0)),
               ),
               child: ElevatedButton(
                 onPressed: seated ? null : () => _send({'do': 'create'}),
                 style: ElevatedButton.styleFrom(
                   backgroundColor: Colors.transparent,
                   shadowColor: Colors.transparent,
                   disabledBackgroundColor: Colors.transparent,
                   foregroundColor: const Color(0xFFFFF0C8),
                   disabledForegroundColor: const Color(0xFFFFF0C8).withValues(alpha: 0.45),
                 ),
                 child: const Text('开一桌，叫群友来'),
               ),
             ),
           ),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: seated ? null : () => _send({'do': 'practice'}), icon: const Icon(Icons.smart_toy_outlined, color: _duelGold), label: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('和电脑开局', style: TextStyle(color: Color(0xFFF3E2B6), fontSize: 15, fontWeight: FontWeight.w700)), Text('自动补齐电脑，立刻练手', style: TextStyle(color: _duelMuted, fontSize: 12))]), style: OutlinedButton.styleFrom(backgroundColor: const Color(0xE61A2829), side: const BorderSide(color: Color(0x66C9A35A)), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))))),
        ]),
      ),
      const SizedBox(height: 18),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('正在进行的牌桌', style: TextStyle(color: _duelGoldBright, fontSize: 15, fontWeight: FontWeight.w700)), Text('${tables.length} 桌', style: const TextStyle(color: _duelGold, fontSize: 12))]),
      const SizedBox(height: 10),
      if (tables.isEmpty) Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 26), decoration: BoxDecoration(color: const Color(0x9E0B1719), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x3DC9A35A))), child: const Column(children: [Icon(Icons.style_outlined, color: _duelGold, size: 30), SizedBox(height: 8), Text('现在没人开桌，你来开第一桌吧', style: TextStyle(color: Color(0xFFFFF0C8), fontSize: 14)), SizedBox(height: 4), Text('点击上方开桌，群里会自动发出牌桌邀请', style: TextStyle(color: _duelMuted, fontSize: 12))])) else for (final t in tables) _tableRow(t, seated),
    ];
  }

  Widget _tableRow(Map<String, dynamic> table, bool seated) {
    final id = table['id'] as String;
    final mine = table['seat'] >= 0;
    final free = (table['seats'] as List).where((s) => s == null).length;
    final playing = table['state'] == 'playing';
    final join = !mine && !seated && !playing && free > 0;
     return Container(
       margin: const EdgeInsets.only(bottom: 10),
       padding: const EdgeInsets.all(12),
       decoration: BoxDecoration(
         color: const Color(0xB80B1719),
         borderRadius: BorderRadius.circular(12),
         border: Border.all(color: const Color(0x47C9A35A)),
       ),
       child: Row(
         children: [
           Expanded(
             child: Column(
               crossAxisAlignment: CrossAxisAlignment.start,
               children: [
                 Text('${table['host']} 的桌', style: const TextStyle(color: Color(0xFFFFF0C8), fontSize: 15, fontWeight: FontWeight.w700)),
                 const SizedBox(height: 3),
                 Text(playing ? '第 ${table['round']} 轮' : '等待开局 · 还差 $free 人', style: const TextStyle(color: _duelMuted, fontSize: 12)),
                 const SizedBox(height: 8),
                 Row(
                   children: [
                     for (final s in table['seats']) ...[
                       Container(
                         width: 28, height: 28,
                         decoration: BoxDecoration(
                           color: s == null ? Colors.transparent : (s['bot'] == true ? const Color(0xFF2F4648) : null),
                           borderRadius: BorderRadius.circular(7),
                           border: s == null ? Border.all(color: const Color(0x55C9A35A)) : null,
                         ),
                         child: s == null ? null : s['bot'] == true
                             ? const Center(child: Text('电', style: TextStyle(color: _duelGold, fontSize: 13)))
                             : JinhuanAvatar(name: s['name']?.toString() ?? '群友', imageUrl: s['avatar']?.toString(), size: 28),
                       ),
                       const SizedBox(width: 6),
                     ],
                   ],
                 ),
               ],
             ),
           ),
           const SizedBox(width: 8),
           TextButton(
             onPressed: () {
               if (join) {
                 _send({'do': 'sit'}, join: id);
               } else if (mine && table['left'] == true) {
                 _send({'do': 'auto', 'on': false}, join: id);
               } else {
                 _open(id);
               }
             },
             style: TextButton.styleFrom(
               backgroundColor: (mine || join) ? _duelRed : const Color(0xE61A2829),
               foregroundColor: (mine || join) ? const Color(0xFFFFF0C8) : _duelGold,
               side: BorderSide(color: (mine || join) ? const Color(0xB3FFD9A0) : const Color(0x66C9A35A)),
               padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
               shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
             ),
             child: Text(mine ? '返回牌桌' : join ? '加入' : '旁观'),
           ),
         ],
       ),
     );
  }

  List<Widget> _room(Map<String, dynamic> frame) {
    final seats = frame['seats'] as List;
    final seat = frame['seat'] as int;
    final mine = seat >= 0 ? seats[seat] : null;
    final host = seat >= 0 && frame['host'] == seat;
    final free = seats.where((s) => s == null).length;
    if (frame['broken'] != null) return [Container(width: double.infinity, padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: const Color(0xB80B1719), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x66C9A35A))), child: Text(frame['broken'].toString(), style: const TextStyle(color: _duelMuted)))];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, s) in seats.indexed) ...[
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: s == null
                      ? const Color(0x550B1719)
                      : i == seat
                      ? const Color(0xCC2B3A2F)
                      : const Color(0xB80B1719),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: s?['ready'] == true
                        ? const Color(0xFF57B67D)
                        : const Color(0x47C9A35A),
                    width: s?['ready'] == true ? 1.4 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    s == null
                        ? Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: const Color(0x14FFFFFF),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: Text(
                                '空位',
                                style: TextStyle(
                                  color: _duelMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          )
                        : s['bot'] == true
                        ? Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: const Color(0xFF2F4648),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: Text(
                                '电',
                                style: TextStyle(
                                  color: _duelGold,
                                  fontSize: 20,
                                ),
                              ),
                            ),
                          )
                        : JinhuanAvatar(
                            name: s['name']?.toString() ?? '群友',
                            imageUrl: s['avatar']?.toString(),
                            size: 48,
                          ),
                    const SizedBox(height: 6),
                    Text(
                      s == null ? '空位' : '${s['name']}${i == seat ? '（我）' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFFFF0C8),
                        fontSize: 12,
                      ),
                    ),
                    if (s != null)
                      Text(
                        s['bot'] == true
                            ? '电脑'
                            : i == frame['host']
                            ? '房主'
                            : s['ready'] == true
                            ? '已准备'
                            : '等待准备',
                        style: TextStyle(
                          color: s['ready'] == true
                              ? const Color(0xFF8FD8AB)
                              : _duelMuted,
                          fontSize: 11,
                        ),
                      ),
                    if (host && s?['bot'] == true)
                      TextButton(
                        onPressed: () => _send({'do': 'bot', 'seat': i}),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 24),
                        ),
                        child: const Text(
                          '移除电脑',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    if (s == null)
                      TextButton(
                        onPressed: frame['kicked'] == true
                            ? null
                            : () => _send(
                                host
                                    ? {'do': 'bot', 'seat': i}
                                    : {'do': 'sit', 'seat': i},
                              ),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 24),
                        ),
                        child: Text(
                          host
                              ? '＋ 电脑'
                              : mine == null
                              ? '入座'
                              : '换座',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (i != seats.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
      const SizedBox(height: 18),
      Center(child: Text(free > 0 ? '还差 $free 人，可邀请群友或补电脑开局' : '人齐了，准备就绪即可开局', style: const TextStyle(color: _duelMuted, fontSize: 13))),
      const SizedBox(height: 10),
      SizedBox(width: double.infinity, height: 50, child: ElevatedButton(onPressed: host ? (seats.every((s) => s?['ready'] == true) ? () => _send({'do': 'start'}) : null) : mine != null ? () => _send({'do': 'ready', 'on': mine['ready'] != true}) : null, style: ElevatedButton.styleFrom(backgroundColor: host || mine?['ready'] != true ? _duelRed : const Color(0xE61A2829), foregroundColor: const Color(0xFFFFF0C8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))), child: Text(host ? '开始对局' : mine?['ready'] == true ? '取消准备' : '准备'))),
      if (mine != null && seats.contains(null))
        SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => _send({'do': 'call'}),
                style: OutlinedButton.styleFrom(backgroundColor: const Color(0xE61A2829), foregroundColor: _duelGoldBright, side: const BorderSide(color: Color(0x66C9A35A)), padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))),
                child: const Text('再喊一次群友'),
              ),
            ],
          ),
        ),
    ];
  }
}
