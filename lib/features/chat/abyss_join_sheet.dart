import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/chat_repository.dart';

Future<int?> showAbyssJoinSheet(BuildContext context) {
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => const _AbyssJoinSheet(),
  );
}

class _AbyssJoinSheet extends ConsumerStatefulWidget {
  const _AbyssJoinSheet();

  @override
  ConsumerState<_AbyssJoinSheet> createState() => _AbyssJoinSheetState();
}

class _AbyssJoinSheetState extends ConsumerState<_AbyssJoinSheet> {
  late Future<Map<String, dynamic>> _request;
  bool _acknowledged = false;
  bool _joining = false;

  Timer? _reset;

  Future<Map<String, dynamic>> _status() async {
    final data = await ref.read(jinhuanApiClientProvider).getAbyssStatus();
    if (mounted && data['resets_at'] is int) {
      final untilReset = DateTime.fromMillisecondsSinceEpoch(
        data['resets_at'] * 1000,
      ).difference(DateTime.now());
      _reset?.cancel();
      _reset = Timer(
        untilReset.isNegative ? const Duration(minutes: 1) : untilReset,
        () {
          setState(() {
            _acknowledged = false;
            _request = _status();
          });
        },
      );
    }
    if (mounted && data['joined'] == true) {
      await _join(data);
    }
    return data;
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _request = _status();
  }

  Future<void> _join(Map<String, dynamic> status) async {
    final groupId = (status['id'] as num?)?.toInt() ?? 0;
    final joined = status['joined'] == true;
    if (groupId < 1 || (!joined && !_acknowledged) || _joining) return;
    setState(() => _joining = true);
    try {
      final notifier = ref.read(chatProvider.notifier);
      if (!joined) {
        final result = await ref
            .read(jinhuanApiClientProvider)
            .joinAbyss(groupId);
        if (result['joined'] != true) {
          throw const JinhuanApiException(message: '未确认入群，请刷新后重试');
        }
      }
      if (!mounted) return;
      await notifier.refreshAll();
      if (mounted) Navigator.of(context).pop(groupId);
    } catch (error) {
      if (!mounted) return;
      setState(() => _joining = false);
      JinhuanToast.show(
        context,
        error is JinhuanApiException ? error.message : '加入失败，请重试',
        type: JinhuanToastType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return FractionallySizedBox(
      heightFactor: 0.7,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: FutureBuilder<Map<String, dynamic>>(
          future: _request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator.adaptive());
            }
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(() {
                    _request = _status();
                  }),
                  child: const Text('读取失败，点击重试'),
                ),
              );
            }
            final status = snapshot.data ?? const <String, dynamic>{};
            final visits = (status['visits'] as num?)?.toInt() ?? 0;
            final loginDays = (status['login_days'] as num?)?.toInt() ?? 0;
            final messages = (status['messages'] as num?)?.toInt() ?? 0;
            final joined = status['joined'] == true;
            final open = status['open'] == true;
            final eligible = open && loginDays >= 15 && messages >= 252;
            final identity = status['identity']?.toString();
            return ListView(
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.flame, color: p.err, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      '地狱修罗',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    Text('累计 $visits 天', style: TextStyle(color: p.text3)),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '北京时间每天 00:00 清空成员和消息。每天首次入群会随机获得身份，累计等级加 1。',
                  style: TextStyle(color: p.text2, height: 1.45),
                ),
                const SizedBox(height: 16),
                _AbyssMetric(
                  label: '累计登录',
                  value: loginDays,
                  requiredValue: 15,
                  unit: '天',
                ),
                const SizedBox(height: 8),
                _AbyssMetric(
                  label: '群聊发言',
                  value: messages,
                  requiredValue: 252,
                  unit: '条',
                ),
                if (identity != null && identity.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    '今日身份 · $identity  Lv.$visits',
                    style: TextStyle(color: p.err),
                  ),
                ],
                const SizedBox(height: 20),
                if (joined)
                  FilledButton(
                    onPressed: _joining ? null : () => _join(status),
                    child: const Text('进入今日地狱修罗'),
                  )
                else if (!open)
                  const Text('暂未开放申请', textAlign: TextAlign.center)
                else ...[
                  CheckboxListTile(
                    value: _acknowledged,
                    onChanged: _joining
                        ? null
                        : (value) =>
                              setState(() => _acknowledged = value ?? false),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('我已成年，了解清空规则，自愿加入'),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                  FilledButton.icon(
                    onPressed: eligible && _acknowledged && !_joining
                        ? () => _join(status)
                        : null,
                    icon: _joining
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.flame, size: 17),
                    label: Text(eligible ? '加入今天的地狱修罗' : '需要达到基础 3 级'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AbyssMetric extends StatelessWidget {
  const _AbyssMetric({
    required this.label,
    required this.value,
    required this.requiredValue,
    required this.unit,
  });

  final String label;
  final int value;
  final int requiredValue;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final passed = value >= requiredValue;
    return Row(
      children: [
        Icon(
          passed ? LucideIcons.circleCheck : LucideIcons.circle,
          size: 18,
          color: passed ? p.primary : p.text3,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(label)),
        Text('$value / $requiredValue $unit', style: TextStyle(color: p.text2)),
      ],
    );
  }
}
