import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/chat_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import 'chat_formatters.dart';

export 'chat_redpack_bag_sheet.dart';

/// 发红包面板可选的 4 种玩法类型。
enum _SendPacketType {
  lucky(
    label: '拼手气 D币',
    desc: '手气随机瓜分，领完或到期揭晓手气王与手气亡',
    kind: 'random',
    mode: 'open',
    emoji: '🧧',
  ),
  normal(
    label: '普通等额',
    desc: '每人平均分得相同 D币（总额需能整除份数）',
    kind: 'fixed',
    mode: 'open',
    emoji: '💰',
  ),
  phrase(
    label: '复读口令',
    desc: '在群里发送完整口令自动拆包领取 D币奖励',
    kind: 'random',
    mode: 'phrase',
    emoji: '🗣️',
  ),
  cipher(
    label: '字谜红包',
    desc: '设置 6–18 字谜底与加密玩法，解谜后领取 D币奖励',
    kind: 'random',
    mode: 'cipher',
    emoji: '🔮',
  );

  const _SendPacketType({
    required this.label,
    required this.desc,
    required this.kind,
    required this.mode,
    required this.emoji,
  });

  final String label;
  final String desc;
  final String kind;
  final String mode;
  final String emoji;
}

/// 群聊发红包底部弹窗：对齐 500 万 D币上限、100 份上限、1–1440 分钟有效期、
/// 口令 `ldc_reward` 协议与字谜 `secret`/`game` 协议，真正 await 服务端响应。
class SendRedPacketSheet extends ConsumerStatefulWidget {
  const SendRedPacketSheet({
    super.key,
    required this.groupId,
    required this.groupName,
  });

  final int groupId;
  final String groupName;

  static Future<bool?> show(
    BuildContext context, {
    required int groupId,
    required String groupName,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SendRedPacketSheet(
        groupId: groupId,
        groupName: groupName,
      ),
    );
  }

  @override
  ConsumerState<SendRedPacketSheet> createState() => _SendRedPacketSheetState();
}

class _SendRedPacketSheetState extends ConsumerState<SendRedPacketSheet> {
  _SendPacketType _type = _SendPacketType.lucky;
  String _rewardKind = 'random';
  String _cipherGame = 'reverse';
  final _amountController = TextEditingController(text: '1000');
  final _countController = TextEditingController(text: '5');
  final _minutesController = TextEditingController(
    text: '${RedPacketRules.defaultMinutes}',
  );
  final _promptController = TextEditingController();
  final _phraseController = TextEditingController();
  final _secretController = TextEditingController();
  String? _errorText;
  bool _submitting = false;
  String? _pendingNonce;

  static const _quickAmounts = [200, 1000, 5000, 50000, 500000];
  static const _quickCounts = [1, 5, 10, 20, 50];
  static const _quickMinutes = [
    (label: '10分', minutes: 10),
    (label: '1小时', minutes: 60),
    (label: '6小时', minutes: 360),
    (label: '24小时', minutes: 1440),
  ];

  @override
  void dispose() {
    _amountController.dispose();
    _countController.dispose();
    _minutesController.dispose();
    _promptController.dispose();
    _phraseController.dispose();
    _secretController.dispose();
    super.dispose();
  }

  int get _parsedAmount => int.tryParse(_amountController.text.trim()) ?? 0;
  int get _parsedCount => int.tryParse(_countController.text.trim()) ?? 0;
  int get _parsedMinutes => int.tryParse(_minutesController.text.trim()) ?? 0;

  String get _effectiveKind =>
      _type == _SendPacketType.phrase || _type == _SendPacketType.cipher
      ? _rewardKind
      : _type.kind;

  void _resetInputState() {
    _errorText = null;
    _pendingNonce = null;
  }

  /// 校验是否包含换行或 Unicode 控制字符（与服务端 `[\p{Cc}\p{Cf}]` 对齐）。
  static final _controlCharPattern = RegExp(r'[\x00-\x1F\x7F\u200B-\u200F\u202A-\u202E]');

  Future<void> _submit() async {
    if (_submitting) return;
    final amount = _parsedAmount;
    final count = _parsedCount;
    final minutes = _parsedMinutes;
    final balance = ref.read(sessionProvider).currentUser.coins;

    if (amount < RedPacketRules.minDcoinAmount ||
        amount > RedPacketRules.maxDcoinAmount) {
      setState(
        () => _errorText =
            '总额需为 ${RedPacketRules.minDcoinAmount} 至 ${ChatFormatters.formatCoins(RedPacketRules.maxDcoinAmount)} 的整数 D币',
      );
      return;
    }
    if (count < RedPacketRules.minCount || count > RedPacketRules.maxCount) {
      setState(
        () => _errorText =
            '红包份数需为 ${RedPacketRules.minCount} 至 ${RedPacketRules.maxCount} 份',
      );
      return;
    }
    if (amount < count) {
      setState(() => _errorText = '每份红包至少需要 1 D币');
      return;
    }
    if (_effectiveKind == 'fixed' && amount % count != 0) {
      setState(() => _errorText = '普通等额红包总额需能整除份数');
      return;
    }
    if (minutes < RedPacketRules.minMinutes ||
        minutes > RedPacketRules.maxMinutes) {
      setState(
        () => _errorText =
            '有效期需为 ${RedPacketRules.minMinutes} 分钟至 ${RedPacketRules.maxMinutes} 分钟（最长 24 小时）',
      );
      return;
    }
    if (amount > balance) {
      setState(
        () => _errorText =
            'D币余额不足，当前可用 ${ChatFormatters.formatCoins(balance)} D币',
      );
      return;
    }

    final phrase = _phraseController.text.trim();
    if (_type == _SendPacketType.phrase) {
      final phraseRunes = phrase.runes.length;
      if (phrase.isEmpty ||
          phraseRunes > RedPacketRules.maxPhraseLength ||
          _controlCharPattern.hasMatch(phrase)) {
        setState(() => _errorText = '复读口令需为 1–1000 个字符，不能包含换行或控制字符');
        return;
      }
    }

    final secret = _secretController.text.trim();
    if (_type == _SendPacketType.cipher) {
      final secretRunes = secret.runes.length;
      if (secretRunes < RedPacketRules.minCipherSecretLength ||
          secretRunes > RedPacketRules.maxCipherSecretLength ||
          _controlCharPattern.hasMatch(secret)) {
        setState(() => _errorText = '字谜谜底需为 6–18 个字符，不能包含换行或控制字符');
        return;
      }
    }

    final rawPrompt = _promptController.text.trim();
    if (rawPrompt.runes.length > RedPacketRules.maxPromptLength) {
      setState(() => _errorText = '祝福语/线索提示最多 120 个字符');
      return;
    }
    if (_type == _SendPacketType.cipher &&
        _cipherGame == 'tiles' &&
        rawPrompt.isEmpty) {
      setState(() => _errorText = '弹幕拼字玩法需要填写一句线索提示');
      return;
    }

    final effectivePrompt = switch (_type) {
      _SendPacketType.phrase => rawPrompt,
      _SendPacketType.cipher =>
        rawPrompt.isNotEmpty ? rawPrompt : '解开字谜，带走好运！',
      _ => rawPrompt.isNotEmpty ? rawPrompt : '恭喜发财，摸鱼尽欢！',
    };

    // 同一表单重试复用同一 nonce，防止弱网重试重复扣款。
    final nonce =
        _pendingNonce ??=
            'jh-${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(999999).toString().padLeft(6, '0')}';

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await ref
          .read(chatProvider.notifier)
          .sendRedPacket(
            groupId: widget.groupId,
            totalAmount: amount,
            count: count,
            kind: _effectiveKind,
            mode: _type.mode,
            minutes: minutes,
            prompt: effectivePrompt,
            phrase: _type == _SendPacketType.phrase ? phrase : null,
            game: _type == _SendPacketType.cipher ? _cipherGame : null,
            secret: _type == _SendPacketType.cipher ? secret : null,
            includeDcoinReward: true,
            nonce: nonce,
          );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
      JinhuanToast.show(
        context,
        '红包已发出（${ChatFormatters.formatCoins(amount)} D币）',
        type: JinhuanToastType.success,
      );
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = '发红包失败，请稍后重试（重试沿用原单号不会重复扣款）';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final me = ref.watch(sessionProvider).currentUser;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final perSharePreview = (_parsedAmount > 0 && _parsedCount > 0)
        ? (_effectiveKind == 'fixed'
              ? '每份固定 ${ChatFormatters.formatCoins(_parsedAmount ~/ _parsedCount)} D币 · 有效 $_parsedMinutes 分钟'
              : '共 $_parsedCount 份 · 均约 ${ChatFormatters.formatCoins(_parsedAmount ~/ _parsedCount)} D币/份 · 有效 $_parsedMinutes 分钟')
        : '上限 5,000,000 D币 · 1–100 份 · 最长 24 小时';

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: p.line, width: 1)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: p.line,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              _buildHeaderBanner(me.coins),
              const SizedBox(height: 16),
              Text(
                '选择红包玩法',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _SendPacketType.values.map((t) {
                  final selected = _type == t;
                  return InkWell(
                    onTap: _submitting
                        ? null
                        : () => setState(() {
                            _type = t;
                            _resetInputState();
                          }),
                    borderRadius: BorderRadius.circular(12),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? JinhuanColors.redPacketGold.withValues(
                                alpha: p.isDark ? 0.25 : 0.72,
                              )
                            : p.surface2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? JinhuanColors.redPacketCoralDeep
                              : p.line,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(t.emoji, style: const TextStyle(fontSize: 14)),
                          const SizedBox(width: 5),
                          Text(
                            t.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? (p.isDark
                                        ? JinhuanColors.redPacketGold
                                        : JinhuanColors.redPacketInk)
                                  : p.text2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),
              Text(
                '${_type.desc}；不能领取自己发出的 D币红包，过期余款自动退回钱包。',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.text3),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '总金额 (1–5,000,000 D币)',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _amountController,
                          enabled: !_submitting,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(7),
                          ],
                          onChanged: (_) => setState(_resetInputState),
                          style: JinhuanTheme.tabular(
                            Theme.of(context).textTheme.titleMedium!,
                          ),
                          decoration: InputDecoration(
                            hintText: '1–5000000',
                            prefixIcon: Icon(
                              LucideIcons.coins,
                              size: 16,
                              color: p.gold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '份数 (1–100)',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _countController,
                          enabled: !_submitting,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(3),
                          ],
                          onChanged: (_) => setState(_resetInputState),
                          style: JinhuanTheme.tabular(
                            Theme.of(context).textTheme.titleMedium!,
                          ),
                          decoration: const InputDecoration(
                            hintText: '5',
                            suffixText: '份',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ..._quickAmounts.map((amt) {
                      final active = _parsedAmount == amt;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: JinhuanTagChip(
                          label: '${ChatFormatters.formatCoins(amt)} D',
                          compact: true,
                          selected: active,
                          color: p.gold,
                          onTap: _submitting
                              ? null
                              : () {
                                  _amountController.text = '$amt';
                                  setState(_resetInputState);
                                },
                        ),
                      );
                    }),
                    Container(
                      width: 1,
                      height: 16,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      color: p.line,
                    ),
                    ..._quickCounts.map((cnt) {
                      final active = _parsedCount == cnt;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: JinhuanTagChip(
                          label: '$cnt份',
                          compact: true,
                          selected: active,
                          onTap: _submitting
                              ? null
                              : () {
                                  _countController.text = '$cnt';
                                  setState(_resetInputState);
                                },
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_type == _SendPacketType.phrase ||
                  _type == _SendPacketType.cipher) ...[
                Text(
                  '奖励分配方式',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    JinhuanTagChip(
                      label: '拼手气',
                      compact: true,
                      selected: _rewardKind == 'random',
                      color: JinhuanColors.redPacketCoralDeep,
                      onTap: _submitting
                          ? null
                          : () => setState(() {
                              _rewardKind = 'random';
                              _resetInputState();
                            }),
                    ),
                    const SizedBox(width: 8),
                    JinhuanTagChip(
                      label: '均分等额',
                      compact: true,
                      selected: _rewardKind == 'fixed',
                      color: JinhuanColors.redPacketCoralDeep,
                      onTap: _submitting
                          ? null
                          : () => setState(() {
                              _rewardKind = 'fixed';
                              _resetInputState();
                            }),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '有效期 · 分钟 (1–1440)',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _minutesController,
                          enabled: !_submitting,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          onChanged: (_) => setState(_resetInputState),
                          style: JinhuanTheme.tabular(
                            Theme.of(context).textTheme.titleMedium!,
                          ),
                          decoration: const InputDecoration(
                            hintText: '1440',
                            suffixText: '分',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '快捷时限',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _quickMinutes.map((preset) {
                            final selected = _parsedMinutes == preset.minutes;
                            return JinhuanTagChip(
                              label: preset.label,
                              compact: true,
                              selected: selected,
                              onTap: _submitting
                                  ? null
                                  : () {
                                      _minutesController.text =
                                          '${preset.minutes}';
                                      setState(_resetInputState);
                                    },
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_type == _SendPacketType.phrase) ...[
                Text(
                  '复读口令（必填，1–1000 字）',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _phraseController,
                  enabled: !_submitting,
                  maxLength: RedPacketRules.maxPhraseLength,
                  onChanged: (_) => setState(_resetInputState),
                  decoration: InputDecoration(
                    hintText: '领取者在群里发送完整口令即可自动开包',
                    prefixIcon: Icon(
                      LucideIcons.keyRound,
                      size: 16,
                      color: p.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_type == _SendPacketType.cipher) ...[
                Text(
                  '字谜玩法',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: RedPacketRules.cipherGames.entries.map((entry) {
                    final selected = _cipherGame == entry.key;
                    return JinhuanTagChip(
                      label: entry.value.title,
                      compact: true,
                      selected: selected,
                      color: p.primary,
                      onTap: _submitting
                          ? null
                          : () => setState(() {
                              _cipherGame = entry.key;
                              _resetInputState();
                            }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
                Text(
                  RedPacketRules.cipherGames[_cipherGame]?.hint ?? '',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.text3),
                ),
                const SizedBox(height: 10),
                Text(
                  '字谜谜底（必填，6–18 个字符）',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _secretController,
                  enabled: !_submitting,
                  maxLength: RedPacketRules.maxCipherSecretLength,
                  onChanged: (_) => setState(_resetInputState),
                  decoration: InputDecoration(
                    hintText: '例如：今天也要开心摸鱼',
                    prefixIcon: Icon(
                      LucideIcons.sparkles,
                      size: 16,
                      color: p.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                _type == _SendPacketType.cipher
                    ? (_cipherGame == 'tiles' ? '字谜线索提示（弹幕拼字必填）' : '祝福语 / 线索提示')
                    : '红包封面祝福语（选填，最多 120 字）',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _promptController,
                enabled: !_submitting,
                maxLength: RedPacketRules.maxPromptLength,
                onChanged: (_) => setState(_resetInputState),
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: '恭喜发财，摸鱼尽欢！',
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: p.errSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.circleAlert, size: 15, color: p.err),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _errorText!,
                          style: TextStyle(
                            color: p.err,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(LucideIcons.sparkles, size: 14, color: p.text3),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      perSharePreview,
                      style: JinhuanTheme.tabular(
                        Theme.of(
                          context,
                        ).textTheme.bodySmall!.copyWith(color: p.text2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _submitting ? null : _submit,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 140),
                  opacity: _submitting ? 0.72 : 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          JinhuanColors.redPacketCoral,
                          JinhuanColors.redPacketCoralDeep,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: JinhuanColors.redPacketShadow,
                        width: 2,
                      ),
                      boxShadow: const [JinhuanColors.hardComicShadow],
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_submitting) ...[
                          const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: JinhuanColors.redPacketInk,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          _submitting
                              ? '正在发送红包…'
                              : _parsedAmount > 0
                              ? '塞进红包 · ${ChatFormatters.formatCoins(_parsedAmount)} D币'
                              : '塞进红包',
                          style: JinhuanTheme.tabular(
                            const TextStyle(
                              color: JinhuanColors.redPacketInk,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBanner(int coins) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            JinhuanColors.redPacketCoral,
            JinhuanColors.redPacketCoralDeep,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: JinhuanColors.redPacketShadow,
          width: 2,
        ),
        boxShadow: const [JinhuanColors.hardComicShadow],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: JinhuanColors.redPacketSeal,
              shape: BoxShape.circle,
              border: Border.all(
                color: JinhuanColors.redPacketShadow,
                width: 1.8,
              ),
            ),
            alignment: Alignment.center,
            child: const Text(
              '发',
              style: TextStyle(
                color: Color(0xFF9A3412),
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '给「${widget.groupName}」发红包',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: JinhuanColors.redPacketInk,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '当前钱包余额：${ChatFormatters.formatCoins(coins)} D币',
                  style: JinhuanTheme.tabular(
                    TextStyle(
                      color: JinhuanColors.redPacketInk.withValues(alpha: 0.82),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
            icon: const Icon(
              LucideIcons.x,
              size: 18,
              color: JinhuanColors.redPacketInk,
            ),
            style: IconButton.styleFrom(
              backgroundColor: JinhuanColors.redPacketPaperLight.withValues(
                alpha: 0.65,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 拆红包与手气榜弹窗：支持禁止自领提示、结构化字谜线索（text/tiles/rails/stairs）与手气王/手气亡展示。
class RedPacketOpenDialog extends ConsumerStatefulWidget {
  const RedPacketOpenDialog({
    super.key,
    required this.groupId,
    required this.messageId,
    this.initialMessage,
    this.initialBanner,
  });

  final int groupId;
  final int messageId;

  /// 当红包来自红包袋历史分页（未必在当前主时间线窗口）时提供初始消息快照。
  final ChatMessage? initialMessage;
  final String? initialBanner;

  static Future<void> show(
    BuildContext context, {
    required int groupId,
    required int messageId,
    ChatMessage? initialMessage,
    String? initialBanner,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭红包弹窗',
      barrierColor: Colors.black.withValues(alpha: 0.58),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (context, animation, secondaryAnimation) =>
          RedPacketOpenDialog(
            groupId: groupId,
            messageId: messageId,
            initialMessage: initialMessage,
            initialBanner: initialBanner,
          ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  ConsumerState<RedPacketOpenDialog> createState() =>
      _RedPacketOpenDialogState();
}

class _RedPacketOpenDialogState extends ConsumerState<RedPacketOpenDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController;
  final _phraseController = TextEditingController();
  final List<int> _pickedTileIndices = [];
  bool _opening = false;
  bool _loadingDetail = false;
  String? _inlineError;
  String? _justClaimedBanner;
  RedPacketInfo? _remotePacket;

  @override
  void initState() {
    super.initState();
    _justClaimedBanner = widget.initialBanner;
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshDetail();
    });
  }

  @override
  void dispose() {
    _flipController.dispose();
    _phraseController.dispose();
    super.dispose();
  }

  Future<void> _refreshDetail() async {
    if (_loadingDetail) return;
    setState(() => _loadingDetail = true);
    try {
      final detailed = await ref
          .read(chatProvider.notifier)
          .fetchRedPacketDetail(
            groupId: widget.groupId,
            messageId: widget.messageId,
            fallbackMessage: widget.initialMessage,
          );
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        if (detailed != null) {
          _remotePacket = detailed;
        }
      });
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _inlineError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _inlineError = '读取红包详情失败，请点击重试';
      });
    }
  }

  Future<void> _handleQuickRepeat(RedPacketInfo rp) async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _inlineError = null;
    });
    HapticFeedback.mediumImpact();

    final animFuture = _flipController.forward(from: 0);
    final result = await ref
        .read(chatProvider.notifier)
        .quickRepeatRedPacket(
          groupId: widget.groupId,
          messageId: widget.messageId,
          fallbackMessage: widget.initialMessage,
        );
    await animFuture;
    if (!mounted) return;

    setState(() {
      _opening = false;
      if (result.packet != null) {
        _remotePacket = result.packet;
      }
      if (!result.success) {
        _inlineError = result.message;
      } else {
        _justClaimedBanner = result.message;
      }
    });
  }

  Future<void> _handleOpen(RedPacketInfo rp, int currentUserId) async {
    if (_opening) return;
    if (rp.isSelfClaimBlockedFor(currentUserId)) {
      setState(() => _inlineError = '不能领取自己发出的 D币红包');
      return;
    }
    final answer = _phraseController.text.trim();
    if ((rp.mode == 'cipher' || rp.mode == 'image') && answer.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => _inlineError = '请先输入谜底再拆包');
      return;
    }

    setState(() {
      _opening = true;
      _inlineError = null;
    });
    HapticFeedback.mediumImpact();

    final animFuture = _flipController.forward(from: 0);
    final result = await ref
        .read(chatProvider.notifier)
        .openRedPacketAsync(
          groupId: widget.groupId,
          messageId: widget.messageId,
          phraseAnswer: answer.isEmpty ? null : answer,
          fallbackMessage: widget.initialMessage,
        );
    await animFuture;
    if (!mounted) return;

    setState(() {
      _opening = false;
      if (result.packet != null) {
        _remotePacket = result.packet;
      }
      if (!result.success) {
        _inlineError = result.message;
      } else {
        _justClaimedBanner = result.message;
      }
    });
  }

  void _syncTilesAnswer(List<String> tiles) {
    final text = _pickedTileIndices.map((idx) => tiles[idx]).join();
    _phraseController.text = text;
    _inlineError = null;
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);
    final currentUserId = ref.watch(sessionProvider).currentUser.id;
    final messages = chatState.messagesForGroup(widget.groupId);
    final msg =
        messages.where((m) => m.id == widget.messageId).firstOrNull ??
        widget.initialMessage;
    final rp = _remotePacket ?? msg?.redPacket;

    if (msg == null || rp == null) {
      return const SizedBox.shrink();
    }

    final selfBlocked = rp.isSelfClaimBlockedFor(currentUserId);
    final showUnopened = !selfBlocked && rp.canOpenFor(currentUserId);

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: math.min(MediaQuery.of(context).size.width - 36, 368),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.84,
          ),
          decoration: BoxDecoration(
            color: JinhuanColors.redPacketPaperLight,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: JinhuanColors.redPacketShadow,
              width: 2.5,
            ),
            boxShadow: const [
              BoxShadow(
                color: JinhuanColors.redPacketShadow,
                blurRadius: 0,
                offset: Offset(4, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(21),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              child: showUnopened
                  ? _buildUnopenedEnvelope(context, msg, rp, currentUserId)
                  : _buildOpenedResult(context, msg, rp, selfBlocked),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUnopenedEnvelope(
    BuildContext context,
    ChatMessage msg,
    RedPacketInfo rp,
    int currentUserId,
  ) {
    final kind = ChatFormatters.redPacketKind(rp);
    final isPhrase = rp.mode == 'phrase';
    final isCipher = rp.mode == 'cipher' || rp.mode == 'image';
    final clueData = rp.clueData;
    final tiles = clueData?.tiles ?? const <String>[];
    final rows = clueData?.rows ?? const <List<String?>>[];
    final gameMeta = RedPacketRules.cipherGames[rp.game];

    return SingleChildScrollView(
      key: const ValueKey('unopened'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  JinhuanColors.redPacketCoral,
                  JinhuanColors.redPacketCoralDeep,
                ],
              ),
              border: Border(
                bottom: BorderSide(
                  color: JinhuanColors.redPacketShadow,
                  width: 2,
                ),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: JinhuanColors.redPacketGold,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: JinhuanColors.redPacketShadow,
                          width: 1.2,
                        ),
                      ),
                      child: Text(
                        '${kind.label}红包',
                        style: const TextStyle(
                          color: JinhuanColors.redPacketInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        LucideIcons.x,
                        size: 18,
                        color: JinhuanColors.redPacketInk,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                JinhuanAvatar(
                  name: msg.sender.displayName,
                  imageUrl: msg.sender.avatar,
                  size: 54,
                  tier: msg.sender.deco.badgeTier,
                ),
                const SizedBox(height: 10),
                Text(
                  '${rp.senderName} 发出的红包',
                  style: TextStyle(
                    color: JinhuanColors.redPacketInk.withValues(alpha: 0.85),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  rp.prompt,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: JinhuanColors.redPacketInk,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    height: 1.3,
                  ),
                ),
                if (rp.totalAmount > 0 || rp.hasCountLimit) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: JinhuanColors.redPacketPaperLight.withValues(
                        alpha: 0.45,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      rp.totalAmount > 0
                          ? '总计 ${ChatFormatters.formatCoins(rp.totalAmount)} ${rp.currency} · 剩 ${rp.remainingCount}/${rp.totalCount} 份'
                          : '剩 ${rp.remainingCount}/${rp.totalCount} 份',
                      style: JinhuanTheme.tabular(
                        const TextStyle(
                          color: JinhuanColors.redPacketInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
            child: Column(
              children: [
                if (isPhrase) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: JinhuanColors.redPacketShadow.withValues(
                          alpha: 0.45,
                        ),
                        width: 1.4,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '复读口令',
                          style: TextStyle(
                            color: JinhuanColors.redPacketInk.withValues(
                              alpha: 0.55,
                            ),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          (rp.phrase != null && rp.phrase!.isNotEmpty)
                              ? '「${rp.phrase!}」'
                              : (_loadingDetail ? '正在读取口令…' : '暂无口令内容'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: JinhuanColors.redPacketInk,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: GestureDetector(
                      onTap: _opening ? null : () => _handleQuickRepeat(rp),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              JinhuanColors.redPacketCoinTop,
                              JinhuanColors.redPacketGold,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: JinhuanColors.redPacketShadow,
                            width: 2,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: JinhuanColors.redPacketShadow,
                              offset: Offset(1.5, 2.5),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_opening) ...[
                              const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF9A3412),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                '正在一键复读并拆包…',
                                style: TextStyle(
                                  color: Color(0xFF9A3412),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ] else ...[
                              const Icon(
                                Icons.repeat_rounded,
                                size: 18,
                                color: Color(0xFF9A3412),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                '一键复读并拆开',
                                style: TextStyle(
                                  color: Color(0xFF9A3412),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ] else if (isCipher) ...[
                  if (gameMeta != null) ...[
                    Text(
                      gameMeta.title,
                      style: const TextStyle(
                        color: JinhuanColors.redPacketInk,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      gameMeta.hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: JinhuanColors.redPacketInk.withValues(alpha: 0.7),
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (clueData?.text != null && clueData!.text!.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: JinhuanColors.redPacketGold.withValues(
                          alpha: 0.45,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SelectableText(
                        clueData.text!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: JinhuanColors.redPacketCoinInk,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (rows.isNotEmpty) ...[
                    _CipherRowsBoard(rows: rows),
                    const SizedBox(height: 10),
                  ],
                  if (tiles.isNotEmpty) ...[
                    _buildTilesPuzzle(tiles),
                    const SizedBox(height: 12),
                  ] else ...[
                    TextField(
                      controller: _phraseController,
                      textAlign: TextAlign.center,
                      onChanged: (_) {
                        if (_inlineError != null) {
                          setState(() => _inlineError = null);
                        }
                      },
                      style: const TextStyle(
                        color: JinhuanColors.redPacketInk,
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        hintText: rp.secretLength != null
                            ? '${rp.secretLength} 个字符，输入完整谜底'
                            : '输入谜底拆开红包',
                        hintStyle: TextStyle(
                          color: JinhuanColors.redPacketInk.withValues(
                            alpha: 0.4,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: JinhuanColors.redPacketShadow,
                            width: 1.5,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: JinhuanColors.redPacketCoralDeep,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
                if (_inlineError != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _inlineError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: JinhuanColors.lightErr,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                GestureDetector(
                  onTap: _opening
                      ? null
                      : () => _handleOpen(rp, currentUserId),
                  child: AnimatedBuilder(
                    animation: _flipController,
                    builder: (context, child) {
                      final t = _flipController.value;
                      final angle = t * math.pi * 2;
                      final scale = 1.0 + math.sin(t * math.pi) * 0.14;
                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0018)
                          ..rotateY(angle)
                          ..scaleByDouble(scale, scale, scale, 1.0),
                        child: child,
                      );
                    },
                    child: Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            JinhuanColors.redPacketCoinTop,
                            JinhuanColors.redPacketGold,
                            JinhuanColors.redPacketSeal,
                          ],
                        ),
                        border: Border.all(
                          color: JinhuanColors.redPacketShadow,
                          width: 2.6,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: JinhuanColors.redPacketShadow,
                            blurRadius: 0,
                            offset: Offset(2.5, 4),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFD99A3B),
                            width: 1.6,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          '開',
                          style: TextStyle(
                            color: Color(0xFF9A3412),
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _opening ? '正在拆开好运…' : '轻触金印拆开领 ${rp.currency}',
                  style: TextStyle(
                    color: JinhuanColors.redPacketInk.withValues(alpha: 0.72),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTilesPuzzle(List<String> tiles) {
    final assembled = _pickedTileIndices.map((idx) => tiles[idx]).join();
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: JinhuanColors.redPacketShadow),
          ),
          child: Text(
            assembled.isEmpty ? '点击下方字块拼出谜底' : assembled,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: assembled.isEmpty
                  ? JinhuanColors.redPacketInk.withValues(alpha: 0.45)
                  : JinhuanColors.redPacketInk,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: List.generate(tiles.length, (index) {
            final used = _pickedTileIndices.contains(index);
            final ch = tiles[index] == ' ' ? '␣' : tiles[index];
            return InkWell(
              onTap: used
                  ? null
                  : () => setState(() {
                      _pickedTileIndices.add(index);
                      _syncTilesAnswer(tiles);
                    }),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 120),
                opacity: used ? 0.35 : 1,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: JinhuanColors.redPacketGold.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: JinhuanColors.redPacketShadow,
                      width: 1.2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    ch,
                    style: const TextStyle(
                      color: JinhuanColors.redPacketInk,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed: _pickedTileIndices.isEmpty
                  ? null
                  : () => setState(() {
                      _pickedTileIndices.removeLast();
                      _syncTilesAnswer(tiles);
                    }),
              child: const Text('退一个字'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: _pickedTileIndices.isEmpty
                  ? null
                  : () => setState(() {
                      _pickedTileIndices.clear();
                      _syncTilesAnswer(tiles);
                    }),
              child: const Text('重新拼'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOpenedResult(
    BuildContext context,
    ChatMessage msg,
    RedPacketInfo rp,
    bool selfBlocked,
  ) {
    final claimedCount = rp.hasCountLimit
        ? (rp.totalCount - rp.remainingCount).clamp(0, rp.totalCount)
        : rp.claims.length;
    final sortedClaims = [...rp.rankedClaims]
      ..sort((a, b) => b.amountValue.compareTo(a.amountValue));

    return Column(
      key: const ValueKey('opened'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 18),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                JinhuanColors.redPacketCoral,
                JinhuanColors.redPacketCoralDeep,
              ],
            ),
            border: Border(
              bottom: BorderSide(
                color: JinhuanColors.redPacketShadow,
                width: 2,
              ),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: JinhuanColors.redPacketGold,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: JinhuanColors.redPacketShadow,
                        width: 1.2,
                      ),
                    ),
                    child: Text(
                      rp.typeBadge,
                      style: const TextStyle(
                        color: JinhuanColors.redPacketInk,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '刷新记录',
                    onPressed: _loadingDetail ? null : _refreshDetail,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      LucideIcons.refreshCw,
                      size: 16,
                      color: JinhuanColors.redPacketInk,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      LucideIcons.x,
                      size: 18,
                      color: JinhuanColors.redPacketInk,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  JinhuanAvatar(
                    name: msg.sender.displayName,
                    imageUrl: msg.sender.avatar,
                    size: 32,
                    tier: msg.sender.deco.badgeTier,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${rp.senderName} 的红包',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: JinhuanColors.redPacketInk,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                rp.prompt,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: JinhuanColors.redPacketInk.withValues(alpha: 0.8),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              if (rp.claimedByMe) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      rp.myClaimAmount != null && rp.myClaimAmount! > 0
                          ? '+${ChatFormatters.formatCoins(rp.myClaimAmount!)}'
                          : '已拆开',
                      style: JinhuanTheme.tabular(
                        const TextStyle(
                          color: JinhuanColors.redPacketSeal,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          height: 1.05,
                          shadows: [
                            Shadow(
                              color: JinhuanColors.redPacketShadow,
                              offset: Offset(1.5, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (rp.myClaimAmount != null && rp.myClaimAmount! > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        rp.currency,
                        style: const TextStyle(
                          color: JinhuanColors.redPacketSeal,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _justClaimedBanner ??
                      (rp.rewardError?.isNotEmpty == true
                          ? rp.rewardError!
                          : '已自动存入你的尽欢钱包'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: JinhuanColors.redPacketInk.withValues(alpha: 0.85),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: JinhuanColors.redPacketPaperLight.withValues(
                      alpha: 0.72,
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    selfBlocked
                        ? '这是你发出的 D币红包，不能自己领取'
                        : rp.isExpired
                        ? '红包已过期'
                        : '手慢了，红包已被抢完',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: JinhuanColors.redPacketInk,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (selfBlocked && rp.isExpired) ...[
                  const SizedBox(height: 6),
                  Text(
                    rp.refundedAt != null
                        ? '未领余款已自动退回钱包'
                        : '未领余款正在自动退回，请稍后查看账本',
                    style: TextStyle(
                      color: JinhuanColors.redPacketInk.withValues(alpha: 0.8),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
              if (rp.claimedByMe &&
                  rp.secret != null &&
                  rp.secret!.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: JinhuanColors.redPacketPaperLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: JinhuanColors.redPacketShadow.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  ),
                  child: Text(
                    '谜底：${rp.secret!}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: JinhuanColors.redPacketCoinInk,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: JinhuanColors.redPacketOpened.withValues(alpha: 0.55),
            border: Border(
              bottom: BorderSide(
                color: JinhuanColors.redPacketShadow.withValues(alpha: 0.2),
              ),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                LucideIcons.trophy,
                size: 14,
                color: JinhuanColors.redPacketCoinInk,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  rp.totalCount > 0
                      ? '已领取 $claimedCount/${rp.totalCount} 份${rp.totalAmount > 0 ? ' · 共 ${ChatFormatters.formatCoins(rp.totalAmount)} ${rp.currency}' : ''}'
                      : '已拆开 ${rp.openedCount} 人',
                  style: JinhuanTheme.tabular(
                    const TextStyle(
                      color: JinhuanColors.redPacketInk,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (rp.remainingCount > 0 && !rp.isSettled)
                Text(
                  '剩 ${rp.remainingCount} 份',
                  style: JinhuanTheme.tabular(
                    const TextStyle(
                      color: JinhuanColors.redPacketCoralDeep,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else if (rp.isSettled)
                const Text(
                  '已结算',
                  style: TextStyle(
                    color: JinhuanColors.redPacketCoinInk,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
        if (_inlineError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              _inlineError!,
              style: const TextStyle(
                color: JinhuanColors.lightErr,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Flexible(
          child: sortedClaims.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: Text(
                    _loadingDetail ? '正在加载领取记录…' : '暂无领取记录',
                    style: const TextStyle(
                      color: JinhuanColors.redPacketInk,
                      fontSize: 13,
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                  itemCount: sortedClaims.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final claim = sortedClaims[index];
                    final isKing = claim.isKing;
                    final isLast = claim.isLast;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isKing
                            ? JinhuanColors.redPacketGold.withValues(alpha: 0.72)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isKing
                              ? const Color(0xFFD99A3B)
                              : JinhuanColors.redPacketShadow.withValues(
                                  alpha: 0.2,
                                ),
                          width: isKing ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          JinhuanAvatar(
                            name: claim.name,
                            imageUrl: claim.avatar,
                            size: 34,
                            tier: isKing ? 3 : 0,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        claim.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: JinhuanColors.redPacketInk,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (isKing) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFFF59E0B),
                                              Color(0xFFFDE047),
                                            ],
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: const Text(
                                          '手气王',
                                          style: TextStyle(
                                            color: Color(0xFF451A03),
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ] else if (isLast) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFECE4DC),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: const Text(
                                          '手气亡',
                                          style: TextStyle(
                                            color: JinhuanColors.redPacketInk,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  ChatFormatters.formatClock(claim.claimedAt),
                                  style: JinhuanTheme.tabular(
                                    TextStyle(
                                      color: JinhuanColors.redPacketInk
                                          .withValues(alpha: 0.55),
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${ChatFormatters.formatCoins(claim.amount)} ${rp.currency}',
                            style: JinhuanTheme.tabular(
                              TextStyle(
                                color: isKing
                                    ? const Color(0xFFB45309)
                                    : JinhuanColors.redPacketCoinInk,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (rp.kind == 'random' && !rp.isSettled && sortedClaims.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              '领完或到期后自动揭晓手气王与手气亡',
              style: TextStyle(
                color: JinhuanColors.redPacketInk.withValues(alpha: 0.65),
                fontSize: 11.5,
              ),
            ),
          ),
      ],
    );
  }
}

/// 展示 `rails`（双轨密码）或 `stairs`（回廊字阵）的结构化二维字格矩阵。
class _CipherRowsBoard extends StatelessWidget {
  const _CipherRowsBoard({required this.rows});

  final List<List<String?>> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: JinhuanColors.redPacketGold.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: JinhuanColors.redPacketShadow.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        children: rows.map((row) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              alignment: WrapAlignment.center,
              children: row.map((cell) {
                final isEmpty = cell == null || cell.isEmpty;
                return Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isEmpty
                        ? Colors.white.withValues(alpha: 0.25)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: JinhuanColors.redPacketShadow.withValues(
                        alpha: isEmpty ? 0.15 : 0.45,
                      ),
                    ),
                  ),
                  child: Text(
                    isEmpty ? '' : cell,
                    style: const TextStyle(
                      color: JinhuanColors.redPacketInk,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                );
              }).toList(),
            ),
          );
        }).toList(),
      ),
    );
  }
}
