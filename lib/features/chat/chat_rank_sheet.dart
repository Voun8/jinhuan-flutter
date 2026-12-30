import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/models/chat_model.dart';

class ChatRankSheet extends ConsumerStatefulWidget {
  const ChatRankSheet({super.key, required this.group});

  final ChatGroup group;

  @override
  ConsumerState<ChatRankSheet> createState() => _ChatRankSheetState();
}

class _ChatRankSheetState extends ConsumerState<ChatRankSheet> {
  static const _periods = {'today': '今日', 'all': '总榜'};
  static const _metrics = {'count': '消息最多', 'early': '最早发言', 'late': '最晚发言'};

  String _period = 'today';
  String _metric = 'count';
  late Future<Map<String, dynamic>> _request;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _request = ref
        .read(jinhuanApiClientProvider)
        .getGroupActivity(widget.group.id, period: _period, metric: _metric);
  }

  String _value(Map<String, dynamic> row) {
    if (_metric == 'count') return '${row['messages']} 条';
    if (_period == 'all') return '${row['value']} 次前三';
    final seconds = row['value'] as num;
    final date = DateTime.fromMillisecondsSinceEpoch(
      seconds.toInt() * 1000,
      isUtc: true,
    ).add(const Duration(hours: 8));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  }

  String _description(Map<String, dynamic> data) {
    if (_period == 'today') {
      return '${data['today']} 04:00 至次日 04:00 · 北京时间';
    }
    if (widget.group.isAnonymous) return '匿名群总榜只显示成绩和你自己的名次';
    if (_metric == 'count') return '本站现存有效消息累计';
    return '累计每日进入前三的次数 · 每天北京时间 04:00 结算后更新';
  }

  Widget _options(
    BuildContext context,
    Map<String, String> options,
    String selected,
    ValueChanged<String> onSelect,
  ) {
    final p = context.jinhuan;
    return Wrap(
      spacing: 8,
      children: [
        for (final option in options.entries)
          Semantics(
            selected: option.key == selected,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.padded,
                visualDensity: VisualDensity.standard,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                backgroundColor: option.key == selected ? p.primary : p.surface,
                foregroundColor: option.key == selected ? p.primaryInk : p.text,
                side: BorderSide(
                  color: option.key == selected ? p.primary : p.line,
                ),
              ),
              onPressed: () => onSelect(option.key),
              child: Text(option.value),
            ),
          ),
      ],
    );
  }

  Widget _results(BuildContext context, Map<String, dynamic> data) {
    final p = context.jinhuan;
    final text = Theme.of(context).textTheme;
    final caption = text.bodySmall?.copyWith(color: p.text2);
    final mine = data['mine'];
    final mineRank = data['mineRank'];
    final rows = (data['leaders'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final emptyMessage = _period == 'all' && _metric != 'count'
        ? '尚无已结算的每日前三记录'
        : '本周期还没有有效发言';
    final mutedNumber = JinhuanTheme.tabular(
      text.bodyMedium!.copyWith(color: p.text2),
    );
    final score = JinhuanTheme.tabular(
      text.bodyMedium!.copyWith(fontWeight: FontWeight.w700),
    );
    final rankWidth = MediaQuery.textScalerOf(context).scale(24);

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: 1 + (rows.isEmpty ? 1 : rows.length),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_description(data), style: caption),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: p.surface2,
                  border: Border(left: BorderSide(color: p.primary, width: 3)),
                ),
                child: Text(
                  mineRank is num &&
                          mineRank > 0 &&
                          mine is Map<String, dynamic>
                      ? '我：${_value(mine)} · 第 $mineRank 名'
                      : '我：暂未上榜',
                  style: score,
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
            ],
          );
        }

        if (rows.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(emptyMessage, style: caption),
          );
        }

        final row = rows[index - 1];
        final name = row['name']?.toString() ?? '群友';
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.line, width: 0.5)),
          ),
          child: Row(
            spacing: 8,
            children: [
              SizedBox(
                width: rankWidth,
                child: Text('$index', style: mutedNumber),
              ),
              JinhuanAvatar(
                name: name,
                imageUrl: row['avatar']?.toString(),
                size: 26,
              ),
              Expanded(
                child: Text(
                  name,
                  style: text.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(_value(row), style: score),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.jinhuan;
    return FractionallySizedBox(
      heightFactor: 0.82,
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('水群榜', style: text.titleLarge),
                        Text(
                          widget.group.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: p.text2),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(_load),
                    child: const Text('刷新榜单'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _options(context, _periods, _period, (period) {
                    if (period == _period) return;
                    setState(() {
                      _period = period;
                      _load();
                    });
                  }),
                  _options(context, _metrics, _metric, (metric) {
                    if (metric == _metric) return;
                    setState(() {
                      _metric = metric;
                      _load();
                    });
                  }),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<Map<String, dynamic>>(
                future: _request,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: JinhuanLoading());
                  }
                  if (snapshot.hasError) {
                    final error = snapshot.error;
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          error is JinhuanApiException
                              ? error.message
                              : '榜单加载失败',
                          textAlign: TextAlign.center,
                          style: text.bodyMedium?.copyWith(color: p.err),
                        ),
                      ),
                    );
                  }
                  return _results(context, snapshot.data!);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
