import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/red_packet_card.dart';
import '../../data/models/chat_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import 'chat_formatters.dart';

/// Preset choices in [SendRedPacketSheet].
enum _SendPacketType {
  lucky(
    label: '拼手气 D币红包',
    shortLabel: '拼手气',
    desc: '手气随机瓜分，抢完揭晓手气王',
    kind: 'random',
    mode: 'open',
    emoji: '🧧',
  ),
  normal(
    label: '普通等额',
    shortLabel: '普通等额',
    desc: '每人平均分得相同 D币',
    kind: 'fixed',
    mode: 'open',
    emoji: '💰',
  ),
  phrase(
    label: '口令红包',
    shortLabel: '口令红包',
    desc: '输入指定口令即可拆开领奖',
    kind: 'random',
    mode: 'phrase',
    emoji: '🗣️',
  ),
  cipher(
    label: '密语红包',
    shortLabel: '密语红包',
    desc: '藏一段神秘暗号或祝福给有缘人',
    kind: 'random',
    mode: 'cipher',
    emoji: '🔮',
  );

  const _SendPacketType({
    required this.label,
    required this.shortLabel,
    required this.desc,
    required this.kind,
    required this.mode,
    required this.emoji,
  });

  final String label;
  final String shortLabel;
  final String desc;
  final String kind;
  final String mode;
  final String emoji;
}

/// Bottom sheet for composing and sending a Jinhuan D币 Red Packet in a group.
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
  final _amountController = TextEditingController(text: '1000');
  final _countController = TextEditingController(text: '5');
  final _promptController = TextEditingController();
  final _phraseController = TextEditingController();
  String? _errorText;

  static const _quickAmounts = [200, 500, 1000, 2000, 5000];
  static const _quickCounts = [3, 5, 8, 10];

  @override
  void dispose() {
    _amountController.dispose();
    _countController.dispose();
    _promptController.dispose();
    _phraseController.dispose();
    super.dispose();
  }

  int get _parsedAmount => int.tryParse(_amountController.text.trim()) ?? 0;
  int get _parsedCount => int.tryParse(_countController.text.trim()) ?? 0;

  void _submit() {
    final amount = _parsedAmount;
    final count = _parsedCount;
    final balance = ref.read(sessionProvider).currentUser.coins;

    if (amount <= 0 || count <= 0) {
      setState(() => _errorText = '请输入有效的 D币总额和红包份数');
      return;
    }
    if (count > 50) {
      setState(() => _errorText = '单次最多发 50 份红包');
      return;
    }
    if (amount < count) {
      setState(() => _errorText = '每份红包至少需要 1 D币');
      return;
    }
    if (amount > balance) {
      setState(() => _errorText = 'D币余额不足，当前可用 ${ChatFormatters.formatCoins(balance)} D币');
      return;
    }

    final phrase = _phraseController.text.trim();
    if (_type == _SendPacketType.phrase && phrase.isEmpty) {
      setState(() => _errorText = '口令红包请先设置一个趣味口令');
      return;
    }

    final rawPrompt = _promptController.text.trim();
    final effectivePrompt = switch (_type) {
      _SendPacketType.phrase =>
        rawPrompt.isNotEmpty ? rawPrompt : '喊出口号：$phrase',
      _SendPacketType.cipher =>
        rawPrompt.isNotEmpty
            ? rawPrompt
            : (phrase.isNotEmpty ? '密语线索：$phrase' : '解开密语，带走好运！'),
      _ => rawPrompt.isNotEmpty ? rawPrompt : '恭喜发财，摸鱼尽欢！',
    };

    final result = ref.read(chatProvider.notifier).sendRedPacket(
          groupId: widget.groupId,
          totalAmount: amount,
          count: count,
          kind: _type.kind,
          mode: _type.mode,
          prompt: effectivePrompt,
          phrase: _type == _SendPacketType.phrase ? phrase : null,
        );

    if (!result.success) {
      setState(() => _errorText = result.message);
      return;
    }

    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(true);
    JinhuanToast.show(
      context,
      result.message,
      type: JinhuanToastType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final me = ref.watch(sessionProvider).currentUser;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final perSharePreview = (_parsedAmount > 0 && _parsedCount > 0)
        ? (_type.kind == 'fixed'
            ? '每份固定 ${ChatFormatters.formatCoins(_parsedAmount ~/ _parsedCount)} D币'
            : '共 $_parsedCount 份 · 均约 ${ChatFormatters.formatCoins(_parsedAmount ~/ _parsedCount)} D币/份')
        : '请输入总额与份数';

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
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
              // Drag handle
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
              // Coral-Gold Header Banner
              Container(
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
                            '当前钱包余额：${ChatFormatters.formatCoins(me.coins)} D币',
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
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: const Icon(
                        LucideIcons.x,
                        size: 18,
                        color: JinhuanColors.redPacketInk,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: JinhuanColors.redPacketPaperLight.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Type selector (4 modes)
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
                    onTap: () => setState(() {
                      _type = t;
                      _errorText = null;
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
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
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
                _type.desc,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: p.text3),
              ),
              const SizedBox(height: 14),

              // Amount & Count Row
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '总金额 (D币)',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _amountController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (_) => setState(() => _errorText = null),
                          style: JinhuanTheme.tabular(
                            Theme.of(context).textTheme.titleMedium!,
                          ),
                          decoration: InputDecoration(
                            hintText: '如 1000',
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
                          '红包份数',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _countController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (_) => setState(() => _errorText = null),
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

              // Quick amount & count presets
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
                          onTap: () {
                            _amountController.text = '$amt';
                            setState(() => _errorText = null);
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
                          onTap: () {
                            _countController.text = '$cnt';
                            setState(() => _errorText = null);
                          },
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Passphrase / Cipher input if applicable
              if (_type == _SendPacketType.phrase ||
                  _type == _SendPacketType.cipher) ...[
                Text(
                  _type == _SendPacketType.phrase ? '设置口令（必填）' : '密语线索 / 暗号',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _phraseController,
                  maxLength: 24,
                  onChanged: (_) => setState(() => _errorText = null),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: _type == _SendPacketType.phrase
                        ? '例如：摸鱼万岁'
                        : '例如：鱼鱼谷今天下雨吗？',
                    prefixIcon: Icon(
                      _type == _SendPacketType.phrase
                          ? LucideIcons.keyRound
                          : LucideIcons.sparkles,
                      size: 16,
                      color: p.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Greeting text
              Text(
                '红包封面祝福语',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _promptController,
                maxLength: 36,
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

              // Preview & Submit Button
              Row(
                children: [
                  Icon(LucideIcons.sparkles, size: 14, color: p.text3),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      perSharePreview,
                      style: JinhuanTheme.tabular(
                        Theme.of(context)
                            .textTheme
                            .bodySmall!
                            .copyWith(color: p.text2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _submit,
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
                  child: Text(
                    _parsedAmount > 0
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Celebratory coral-gold dialog to open a Red Packet and view the claim leaderboard.
class RedPacketOpenDialog extends ConsumerStatefulWidget {
  const RedPacketOpenDialog({
    super.key,
    required this.groupId,
    required this.messageId,
  });

  final int groupId;
  final int messageId;

  static Future<void> show(
    BuildContext context, {
    required int groupId,
    required int messageId,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭红包弹窗',
      barrierColor: Colors.black.withValues(alpha: 0.58),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (context, animation, secondaryAnimation) =>
          RedPacketOpenDialog(groupId: groupId, messageId: messageId),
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
  ConsumerState<RedPacketOpenDialog> createState() => _RedPacketOpenDialogState();
}

class _RedPacketOpenDialogState extends ConsumerState<RedPacketOpenDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController;
  final _phraseController = TextEditingController();
  bool _opening = false;
  String? _inlineError;
  String? _justClaimedBanner;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(chatProvider.notifier).fetchRedPacketDetail(
            groupId: widget.groupId,
            messageId: widget.messageId,
          );
    });
  }

  @override
  void dispose() {
    _flipController.dispose();
    _phraseController.dispose();
    super.dispose();
  }

  Future<void> _handleQuickRepeat(RedPacketInfo rp) async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _inlineError = null;
    });
    HapticFeedback.mediumImpact();

    final animFuture = _flipController.forward(from: 0);
    final result = await ref.read(chatProvider.notifier).quickRepeatRedPacket(
          groupId: widget.groupId,
          messageId: widget.messageId,
        );
    await animFuture;
    if (!mounted) return;

    setState(() {
      _opening = false;
      if (!result.success) {
        _inlineError = result.message;
      } else {
        _justClaimedBanner = result.message;
      }
    });
  }

  Future<void> _handleOpen(RedPacketInfo rp) async {
    if (_opening) return;
    if (rp.mode == 'cipher' && _phraseController.text.trim().isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() {
        _inlineError = '请先输入密语答案再拆包';
      });
      return;
    }

    setState(() {
      _opening = true;
      _inlineError = null;
    });
    HapticFeedback.mediumImpact();

    final animFuture = _flipController.forward(from: 0);
    final result = await ref.read(chatProvider.notifier).openRedPacketAsync(
          groupId: widget.groupId,
          messageId: widget.messageId,
          phraseAnswer: _phraseController.text.trim().isEmpty
              ? null
              : _phraseController.text.trim(),
        );
    await animFuture;
    if (!mounted) return;

    setState(() {
      _opening = false;
      if (!result.success) {
        _inlineError = result.message;
      } else {
        _justClaimedBanner = result.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);
    final messages = chatState.messagesForGroup(widget.groupId);
    final msg = messages.where((m) => m.id == widget.messageId).firstOrNull;
    final rp = msg?.redPacket;

    if (msg == null || rp == null) {
      return const SizedBox.shrink();
    }

    final showUnopened = rp.isOpenable;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: math.min(MediaQuery.of(context).size.width - 36, 360),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.82,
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
                  ? _buildUnopenedEnvelope(context, msg, rp)
                  : _buildOpenedResult(context, msg, rp),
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
  ) {
    final kind = ChatFormatters.redPacketKind(rp);
    final isPhrase = rp.mode == 'phrase';

    return SingleChildScrollView(
      key: const ValueKey('unopened'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Coral Curved Body
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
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
                  size: 56,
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
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: JinhuanColors.redPacketPaperLight.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '总计 ${ChatFormatters.formatCoins(rp.totalAmount)} D币 · 剩 ${rp.remainingCount}/${rp.totalCount} 份',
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
            ),
          ),

          // Lower parchment area with passphrase + big golden 開 seal
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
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
                        color: JinhuanColors.redPacketShadow.withValues(alpha: 0.45),
                        width: 1.4,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '复读口令',
                          style: TextStyle(
                            color: JinhuanColors.redPacketInk.withValues(alpha: 0.55),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          (rp.phrase != null && rp.phrase!.isNotEmpty)
                              ? '「${rp.phrase!}」'
                              : '正在读取口令...',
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
                                '正在一键复读并拆包...',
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
                ] else if (rp.mode == 'cipher' || rp.mode == 'image') ...[
                  if (rp.clue != null && rp.clue!.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: JinhuanColors.redPacketGold.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '线索：${rp.clue!}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: JinhuanColors.redPacketCoinInk,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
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
                      hintText: '输入谜底拆开红包',
                      hintStyle: TextStyle(
                        color: JinhuanColors.redPacketInk.withValues(alpha: 0.4),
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

                // Animated golden 開 seal button
                GestureDetector(
                  onTap: () => _handleOpen(rp),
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
                  _opening ? '正在拆开好运...' : '轻触金印拆开领 D币',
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

  Widget _buildOpenedResult(
    BuildContext context,
    ChatMessage msg,
    RedPacketInfo rp,
  ) {
    final claimedCount = rp.totalCount - rp.remainingCount;
    final sortedClaims = [...rp.claims]
      ..sort((a, b) => b.amount.compareTo(a.amount));

    return Column(
      key: const ValueKey('opened'),
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top Coral Header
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
                      '+${ChatFormatters.formatCoins(rp.myClaimAmount ?? 0)}',
                      style: JinhuanTheme.tabular(
                        const TextStyle(
                          color: JinhuanColors.redPacketSeal,
                          fontSize: 36,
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
                    const SizedBox(width: 6),
                    const Text(
                      'D币',
                      style: TextStyle(
                        color: JinhuanColors.redPacketSeal,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _justClaimedBanner ?? '已自动存入你的尽欢钱包',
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
                    color: JinhuanColors.redPacketPaperLight.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    rp.isExpired ? '红包已过期' : '手慢了，红包已被抢完',
                    style: const TextStyle(
                      color: JinhuanColors.redPacketInk,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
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
                      color: JinhuanColors.redPacketShadow.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    rp.secret!,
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

        // Progress strip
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
                  '已领取 $claimedCount/${rp.totalCount} 份 · 共 ${ChatFormatters.formatCoins(rp.totalAmount)} D币',
                  style: JinhuanTheme.tabular(
                    const TextStyle(
                      color: JinhuanColors.redPacketInk,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (rp.remainingCount > 0)
                Text(
                  '剩 ${rp.remainingCount} 份',
                  style: JinhuanTheme.tabular(
                    const TextStyle(
                      color: JinhuanColors.redPacketCoralDeep,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Claim leaderboard
        Flexible(
          child: sortedClaims.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    '暂无领取记录',
                    style: TextStyle(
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
                              : JinhuanColors.redPacketShadow
                                  .withValues(alpha: 0.2),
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
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: const Text(
                                          '👑 手气王',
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
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: const Text(
                                          '🫠 手气亡',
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
                            '${ChatFormatters.formatCoins(claim.amount)} D币',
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
      ],
    );
  }
}

/// Group (or cross-group) Red Packet Bag listing all active/unclaimed & settled packets.
class RedPacketBagSheet extends ConsumerWidget {
  const RedPacketBagSheet({
    super.key,
    this.groupId,
    this.groupName,
    this.onSendRedPacket,
  });

  /// When null, aggregates all red packets across every group in [ChatState].
  final int? groupId;
  final String? groupName;
  final VoidCallback? onSendRedPacket;

  static Future<void> show(
    BuildContext context, {
    int? groupId,
    String? groupName,
    VoidCallback? onSendRedPacket,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RedPacketBagSheet(
        groupId: groupId,
        groupName: groupName,
        onSendRedPacket: onSendRedPacket,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;
    final chatState = ref.watch(chatProvider);

    final entries = <({ChatGroup group, ChatMessage message})>[];
    final targetGroups = groupId == null
        ? chatState.groups
        : chatState.groups.where((g) => g.id == groupId);

    for (final g in targetGroups) {
      for (final m in chatState.messagesForGroup(g.id)) {
        if (m.redPacket != null) {
          entries.add((group: g, message: m));
        }
      }
    }

    // Active & openable packets first, then newest first.
    entries.sort((a, b) {
      final aOpen = a.message.redPacket!.isOpenable ? 0 : 1;
      final bOpen = b.message.redPacket!.isOpenable ? 0 : 1;
      if (aOpen != bOpen) return aOpen.compareTo(bOpen);
      return b.message.createdAt.compareTo(a.message.createdAt);
    });

    final openableEntries =
        entries.where((e) => e.message.redPacket!.isOpenable).toList();
    final settledEntries =
        entries.where((e) => !e.message.redPacket!.isOpenable).toList();
    final totalActiveCoins = openableEntries.fold<int>(
      0,
      (sum, e) => sum + e.message.redPacket!.remainingAmount,
    );

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: p.line, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: p.line,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: JinhuanColors.redPacketCoral,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: JinhuanColors.redPacketShadow,
                      width: 1.8,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: JinhuanColors.redPacketShadow,
                        offset: Offset(1.5, 2),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text('🧧', style: TextStyle(fontSize: 18)),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        groupName != null ? '$groupName · 红包袋' : '全站群聊红包袋',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        openableEntries.isNotEmpty
                            ? '还有 ${openableEntries.length} 个可拆红包 · 待领 ${ChatFormatters.formatCoins(totalActiveCoins)} D币'
                            : '当前全部红包已拆完或已领完',
                        style: JinhuanTheme.tabular(
                          Theme.of(context).textTheme.bodySmall!.copyWith(
                                color: openableEntries.isNotEmpty
                                    ? JinhuanColors.redPacketCoralDeep
                                    : p.text3,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (onSendRedPacket != null)
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      onSendRedPacket!();
                    },
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: const Text('发红包'),
                    style: FilledButton.styleFrom(
                      backgroundColor: JinhuanColors.redPacketGold,
                      foregroundColor: JinhuanColors.redPacketInk,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: p.line),
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: JinhuanEmptyState(
                compact: true,
                icon: LucideIcons.gift,
                title: '红包袋空空如也',
                subtitle: '发个 D币拼手气红包活跃一下气氛吧~',
              ),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
                children: [
                  if (openableEntries.isNotEmpty) ...[
                    _BagSectionLabel(
                      label: '可立即拆开 (${openableEntries.length})',
                      accent: JinhuanColors.redPacketCoralDeep,
                    ),
                    const SizedBox(height: 8),
                    ...openableEntries.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _BagPacketRow(
                          group: item.group,
                          message: item.message,
                          showGroupTag: groupId == null,
                        ),
                      ),
                    ),
                  ],
                  if (settledEntries.isNotEmpty) ...[
                    if (openableEntries.isNotEmpty) const SizedBox(height: 6),
                    _BagSectionLabel(
                      label: '已领取 / 已领完 (${settledEntries.length})',
                      accent: p.text3,
                    ),
                    const SizedBox(height: 8),
                    ...settledEntries.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _BagPacketRow(
                          group: item.group,
                          message: item.message,
                          showGroupTag: groupId == null,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BagSectionLabel extends StatelessWidget {
  const _BagSectionLabel({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 12,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          style: TextStyle(
            color: accent,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _BagPacketRow extends ConsumerStatefulWidget {
  const _BagPacketRow({
    required this.group,
    required this.message,
    required this.showGroupTag,
  });

  final ChatGroup group;
  final ChatMessage message;
  final bool showGroupTag;

  @override
  ConsumerState<_BagPacketRow> createState() => _BagPacketRowState();
}

class _BagPacketRowState extends ConsumerState<_BagPacketRow> {
  bool _repeating = false;

  Future<void> _quickRepeat() async {
    if (_repeating) return;
    setState(() => _repeating = true);
    HapticFeedback.mediumImpact();
    final res = await ref.read(chatProvider.notifier).quickRepeatRedPacket(
          groupId: widget.group.id,
          messageId: widget.message.id,
        );
    if (!mounted) return;
    setState(() => _repeating = false);
    JinhuanToast.show(
      context,
      res.message,
      type: res.success ? JinhuanToastType.success : JinhuanToastType.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final group = widget.group;
    final message = widget.message;
    final showGroupTag = widget.showGroupTag;
    final rp = message.redPacket!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Row(
            children: [
              JinhuanAvatar(
                name: message.sender.displayName,
                imageUrl: message.sender.avatar,
                size: 20,
                tier: message.sender.deco.badgeTier,
              ),
              const SizedBox(width: 6),
              Text(
                rp.senderName,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: p.text, fontWeight: FontWeight.w700),
              ),
              if (showGroupTag) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    group.name,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: p.primary,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                ChatFormatters.formatRelativeTime(message.createdAt),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        RedPacketCard(
          width: double.infinity,
          prompt: rp.prompt,
          kind: ChatFormatters.redPacketKind(rp),
          status: ChatFormatters.redPacketStatus(rp),
          subtitle: ChatFormatters.redPacketSubtitle(rp),
          amountLabel: rp.totalAmount > 0
              ? '${ChatFormatters.formatCoins(rp.totalAmount)} D币'
              : null,
          remainingText: ChatFormatters.redPacketRemainingText(rp),
          isQuickRepeating: _repeating,
          onQuickRepeat:
              rp.mode == 'phrase' && rp.isOpenable ? _quickRepeat : null,
          onTap: () => RedPacketOpenDialog.show(
            context,
            groupId: group.id,
            messageId: message.id,
          ),
        ),
      ],
    );
  }
}
