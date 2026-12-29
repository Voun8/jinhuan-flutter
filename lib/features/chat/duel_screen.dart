import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import 'duel_turn.dart';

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
        _refresh();
      },
    );
    final id = widget.tableId;
    _table = id != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ? id : null;
    _refresh();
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
    if (_sending) return;
    setState(() => _sending = true);
    _poll?.cancel();
    try {
      if (body['do'] == 'create') {
        final id = await _api.openChatDuelTable(widget.groupId);
        if (mounted) _open(id);
        return;
      }
      final id = join ?? _table!;
      await _api.sendDuelCommand(widget.groupId, id, body);
      if (!mounted) return;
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
    return PopScope(
      canPop: _table == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_sending) _open(null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_table == null ? '斗D主 · 群牌桌' : '斗D主'),
          actions: [
            if (_table != null && (frame?['seat'] ?? -1) >= 0)
              TextButton(
                onPressed: _sending ? null : () => _send({'do': 'leave'}),
                child: Text(frame?['state'] == 'playing' ? '托管离桌' : '离桌'),
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_sending) const LinearProgressIndicator(),
              if (_error != null)
                TextButton(onPressed: _refresh, child: Text('$_error · 重试')),
              if (frame == null && _error == null)
                const Expanded(
                  child: Center(child: CircularProgressIndicator.adaptive()),
                ),
              if (frame != null)
                Expanded(
                  child: AbsorbPointer(
                    absorbing: _sending || _error != null,
                    child: ListView(
                      key: ValueKey((_table, frame['state'])),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: _table == null ? _lobby(frame) : _room(frame),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _lobby(Map<String, dynamic> frame) {
    final tables = (frame['tables'] as List)
        .where((t) => t['options']?['mode'] == 'landlord')
        .toList();
    final seated = tables.any((t) => t['seat'] >= 0 && t['left'] != true);
    return [
      Text('三人斗D主', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 6),
      const Text('一名地主对两名农民。可等群友入座，也可用电脑补齐空位。'),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: seated ? null : () => _send({'do': 'create'}),
        child: const Text('创建三人牌桌'),
      ),
      const SizedBox(height: 16),
      if (tables.isEmpty) const Center(child: Text('群里还没有斗D主牌桌')),
      for (final t in tables) _tableRow(t, seated),
    ];
  }

  Widget _tableRow(Map<String, dynamic> table, bool seated) {
    final id = table['id'] as String;
    final mine = table['seat'] >= 0;
    final free = (table['seats'] as List).where((s) => s == null).length;
    final playing = table['state'] == 'playing';
    final join = !mine && !seated && !playing && free > 0;
    return Card(
      child: ListTile(
        title: Text('${table['host']} 的牌桌'),
        subtitle: Text(playing ? '第 ${table['round']} 回合' : '等待开局 · $free 个空位'),
        trailing: TextButton(
          onPressed: () {
            if (join) {
              _send({'do': 'sit'}, join: id);
            } else if (mine && table['left'] == true) {
              _send({'do': 'auto', 'on': false}, join: id);
            } else {
              _open(id);
            }
          },
          child: Text(
            mine
                ? '返回牌桌'
                : join
                ? '加入'
                : '旁观',
          ),
        ),
      ),
    );
  }

  List<Widget> _room(Map<String, dynamic> frame) {
    final seats = frame['seats'] as List;
    final seat = frame['seat'] as int;
    final mine = seat >= 0 ? seats[seat] : null;
    final host = seat >= 0 && frame['host'] == seat;
    if (frame['broken'] != null) return [Text(frame['broken'])];
    if (frame['game'] != null) {
      final game = frame['game'];
      final players = game['players'] as List;
      final player = seat >= 0 ? players[seat] : null;
      final auto = player?['auto'] == true;
      final ended = frame['state'] == 'ended';
      final round = game['round'];
      final heading = ended
          ? (game['result']?['text'] ?? '已结束').toString()
          : game['phase'] == 'hero'
          ? '选择武将'
          : '第 $round 回合';
      return [
        Row(
          children: [
            Expanded(
              child: Text(
                heading,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (player != null && !ended)
              TextButton(
                onPressed: () => _send({'do': 'auto', 'on': !auto}),
                child: Text(auto ? '取消托管' : '托管'),
              ),
            if (player != null && ended)
              FilledButton(
                onPressed: () => _send({'do': 'again'}),
                child: const Text('再来一局'),
              ),
          ],
        ),
        for (final (i, p) in players.indexed)
          DuelPlayerTile(
            player: p,
            mine: i == seat,
            active: !ended && game['turn'] == i,
          ),
        if (_log.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              _log.last,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            children: [
              for (final line in _log.reversed)
                Align(alignment: Alignment.centerLeft, child: Text(line)),
            ],
          ),
        if (player != null && !ended)
          DuelTurn(
            key: ValueKey((frame['epoch'], game['pending']?['id'])),
            player: player,
            players: players,
            pending: game['pending'],
            remaining: frame['left'],
            onMove: (move) => _send({'do': 'act', 'move': move}),
          ),
        if (player == null) const Text('正在旁观'),
      ];
    }
    return [
      for (final (i, s) in seats.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            s == null ? '空位' : '${s['name']}${i == seat ? '（我）' : ''}',
          ),
          subtitle: s == null
              ? null
              : Text(
                  s['bot'] == true
                      ? '电脑'
                      : i == frame['host']
                      ? '房主'
                      : s['ready'] == true
                      ? '已准备'
                      : '等待准备',
                ),
          trailing: host && (s == null || s['bot'] == true)
              ? TextButton(
                  onPressed: () => _send({'do': 'bot', 'seat': i}),
                  child: Text(s == null ? '添加电脑' : '移除电脑'),
                )
              : s == null && frame['kicked'] != true
              ? TextButton(
                  onPressed: () => _send({'do': 'sit', 'seat': i}),
                  child: Text(mine == null ? '入座' : '换座'),
                )
              : null,
        ),
      if (mine != null && seats.contains(null))
        OutlinedButton(
          onPressed: () => _send({'do': 'call'}),
          child: const Text('发群消息邀请好友'),
        ),
      if (host)
        FilledButton(
          onPressed: seats.every((s) => s?['ready'] == true)
              ? () => _send({'do': 'start'})
              : null,
          child: const Text('开始对局'),
        )
      else if (mine != null)
        FilledButton(
          onPressed: () => _send({'do': 'ready', 'on': mine['ready'] != true}),
          child: Text(mine['ready'] == true ? '取消准备' : '准备'),
        ),
    ];
  }
}
