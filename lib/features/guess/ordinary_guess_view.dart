import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/guess_model.dart';
import '../../data/repositories/guess_repository.dart';
import '../../data/repositories/session_repository.dart';

enum _FeedFilter { all, guesses, yes, no }

/// Ordinary Guess (普通猜词) game view with Wordle character boxes,
/// animated 0–99% similarity thermometer, Yes/No mode, staged hints,
/// prediction betting, and modal sidebar chat.
class OrdinaryGuessView extends ConsumerStatefulWidget {
  const OrdinaryGuessView({super.key});

  @override
  ConsumerState<OrdinaryGuessView> createState() => _OrdinaryGuessViewState();
}

class _OrdinaryGuessViewState extends ConsumerState<OrdinaryGuessView> {
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocus = FocusNode();

  Timer? _clockTimer;
  bool _isQuestionMode = false;
  bool _hintsExpanded = true;
  bool _predictionExpanded = false;
  _FeedFilter _feedFilter = _FeedFilter.all;

  int? _selectedBetTargetId;
  int _selectedBetStake = 200;

  /// Keeps local non-yes/no question replies (e.g. `unknown` / `notQuestion`)
  /// so players always see immediate feedback in the feed.
  final List<GuessAttempt> _extraQuestionReplies = [];
  String? _lastRoundId;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _inputController.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _syncRoundReset(String roundId) {
    if (_lastRoundId != roundId) {
      _lastRoundId = roundId;
      _extraQuestionReplies.clear();
      _selectedBetTargetId = null;
    }
  }

  void _handleSubmit() {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    final notifier = ref.read(ordinaryGuessProvider.notifier);
    final attempt = notifier.submitInput(text, isQuestion: _isQuestionMode);
    _inputController.clear();

    if (_isQuestionMode &&
        attempt.verdict != GuessVerdict.yes &&
        attempt.verdict != GuessVerdict.no) {
      setState(() {
        _extraQuestionReplies.insert(0, attempt);
      });
    }

    if (attempt.verdict == GuessVerdict.win) {
      JinhuanToast.show(
        context,
        attempt.aiReply,
        type: JinhuanToastType.success,
        duration: const Duration(seconds: 3),
      );
    } else if (_isQuestionMode) {
      final toastType = switch (attempt.verdict) {
        GuessVerdict.yes => JinhuanToastType.success,
        GuessVerdict.no => JinhuanToastType.warning,
        _ => JinhuanToastType.info,
      };
      JinhuanToast.show(context, attempt.aiReply, type: toastType);
    }
  }

  void _openNewRoundSheet(GuessRoomState room) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _NewRoundBottomSheet(
        onQuickNext: () {
          Navigator.of(ctx).pop();
          ref.read(ordinaryGuessProvider.notifier).startNewRound();
          JinhuanToast.show(
            context,
            '已为你换好新题，快来猜猜看！',
            type: JinhuanToastType.success,
          );
        },
        onCreateCustom: ({
          required String answer,
          required List<String> hints,
          required GuessResponseMode mode,
          required int rewardCoins,
        }) {
          Navigator.of(ctx).pop();
          ref.read(ordinaryGuessProvider.notifier).startNewRound(
                customAnswer: answer.isEmpty ? null : answer,
                customHints: hints.isEmpty ? null : hints,
                responseMode: mode,
                rewardCoins: rewardCoins,
              );
          JinhuanToast.show(
            context,
            answer.isEmpty ? '新一局欢欢出词已开启！' : '自定义新局已开启！',
            type: JinhuanToastType.success,
          );
        },
      ),
    );
  }

  void _openSidebarChatSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _GuessSidebarChatSheet(),
    );
  }

  List<GuessAttempt> _buildFeedItems(GuessRoomState room) {
    final questions = [
      ...room.facts,
      ...room.negatives,
      ..._extraQuestionReplies,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return switch (_feedFilter) {
      _FeedFilter.guesses => room.attempts,
      _FeedFilter.yes => room.facts,
      _FeedFilter.no => room.negatives,
      _FeedFilter.all => [
          ...room.attempts,
          ...questions,
        ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(ordinaryGuessProvider);
    final me = ref.watch(sessionProvider).currentUser;
    _syncRoundReset(room.roundId);

    final feedItems = _buildFeedItems(room);
    final totalQuestions =
        room.facts.length + room.negatives.length + _extraQuestionReplies.length;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              _RoundHeroCard(
                room: room,
                onNewRound: () => _openNewRoundSheet(room),
                onRevealLetter: () {
                  ref.read(ordinaryGuessProvider.notifier).revealNextLetter();
                },
                onRevealAll: () {
                  ref
                      .read(ordinaryGuessProvider.notifier)
                      .revealAndCloseRound();
                },
              ),
              if (!room.isOpen && room.revealedAnswer != null) ...[
                const SizedBox(height: 12),
                _WinCelebrationCard(
                  room: room,
                  onNextRound: () {
                    ref.read(ordinaryGuessProvider.notifier).startNewRound();
                    JinhuanToast.show(
                      context,
                      '下一题已就绪，开始猜词吧！',
                      type: JinhuanToastType.success,
                    );
                  },
                ),
              ],
              const SizedBox(height: 12),
              _HintsPanel(
                room: room,
                expanded: _hintsExpanded,
                onToggleExpanded: () =>
                    setState(() => _hintsExpanded = !_hintsExpanded),
                onUnlockNext: () {
                  final hint =
                      ref.read(ordinaryGuessProvider.notifier).requestHint();
                  if (hint == null) {
                    JinhuanToast.show(
                      context,
                      '本局预设线索已全部公开啦',
                      type: JinhuanToastType.info,
                    );
                  } else {
                    JinhuanToast.show(
                      context,
                      '新线索已解锁：$hint',
                      type: JinhuanToastType.success,
                    );
                  }
                },
              ),
              const SizedBox(height: 10),
              _PredictionPanel(
                room: room,
                myUserId: me.id,
                expanded: _predictionExpanded,
                selectedTargetId: _selectedBetTargetId,
                selectedStake: _selectedBetStake,
                onToggleExpanded: () =>
                    setState(() => _predictionExpanded = !_predictionExpanded),
                onSelectTarget: (id) =>
                    setState(() => _selectedBetTargetId = id),
                onSelectStake: (stake) =>
                    setState(() => _selectedBetStake = stake),
                onPlaceBet: (targetId, stake) {
                  final msg = ref
                      .read(ordinaryGuessProvider.notifier)
                      .placePrediction(
                        targetId: targetId,
                        stakeCoins: stake,
                      );
                  final ok = msg.startsWith('已下注');
                  JinhuanToast.show(
                    context,
                    msg,
                    type: ok
                        ? JinhuanToastType.success
                        : JinhuanToastType.warning,
                  );
                },
              ),
              const SizedBox(height: 14),
              _FeedFilterStrip(
                filter: _feedFilter,
                allCount: room.attempts.length + totalQuestions,
                guessCount: room.attempts.length,
                yesCount: room.facts.length,
                noCount: room.negatives.length,
                onChanged: (next) => setState(() => _feedFilter = next),
              ),
              const SizedBox(height: 10),
              if (feedItems.isEmpty)
                const JinhuanEmptyState(
                  compact: true,
                  icon: LucideIcons.search,
                  title: '还没有猜词记录',
                  subtitle: '在下方输入词语测测相关度，或切换到「问是非」套取线索吧！',
                )
              else
                ...feedItems.map(
                  (attempt) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _GuessAttemptCard(
                      attempt: attempt,
                      isMine: attempt.userId == me.id,
                    ),
                  ),
                ),
            ],
          ),
        ),
        _BottomInputBar(
          controller: _inputController,
          focusNode: _inputFocus,
          isOpen: room.isOpen,
          isQuestionMode: _isQuestionMode,
          sidebarCount: room.sidebarMessages.length,
          onToggleMode: (isQ) => setState(() => _isQuestionMode = isQ),
          onSubmit: _handleSubmit,
          onOpenSidebarChat: _openSidebarChatSheet,
        ),
      ],
    );
  }
}

class _RoundHeroCard extends StatelessWidget {
  const _RoundHeroCard({
    required this.room,
    required this.onNewRound,
    required this.onRevealLetter,
    required this.onRevealAll,
  });

  final GuessRoomState room;
  final VoidCallback onNewRound;
  final VoidCallback onRevealLetter;
  final VoidCallback onRevealAll;

  String _formatRemaining(Duration d) {
    final totalSecs = d.inSeconds.clamp(0, 3599);
    final m = (totalSecs ~/ 60).toString().padLeft(2, '0');
    final s = (totalSecs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final paperBg =
        p.isDark ? JinhuanColors.guessPaperDark : JinhuanColors.guessPaperLight;
    final paperBorder = p.isDark
        ? JinhuanColors.guessBorderDark
        : JinhuanColors.guessBorderLight;
    final accent = p.isDark
        ? JinhuanColors.guessPrimaryDark
        : JinhuanColors.guessPrimaryLight;

    final hiddenRemaining =
        room.maskedLetters.where((ch) => ch == null).length;
    final canRevealMore = room.isOpen && hiddenRemaining > 1;
    final remaining = room.remainingTime;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: paperBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: paperBorder, width: 1.2),
        boxShadow: [p.cardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top pills row: reward pool + luckybag + timer + new round
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _MiniBadge(
                icon: LucideIcons.trophy,
                label: 'D币奖池 ${room.rewardCoins}',
                fg: p.gold,
                bg: p.goldSoft,
                border: p.gold.withValues(alpha: 0.35),
              ),
              if (room.luckybag.active)
                _MiniBadge(
                  icon: LucideIcons.gift,
                  label: room.luckybag.settled
                      ? '福袋已开 +${room.luckybag.myPayout ?? 0}'
                      : '30% 幸运福袋 ${room.luckybag.totalCoins}',
                  fg: JinhuanColors.redPacketCoralDeep,
                  bg: p.isDark
                      ? const Color(0xFF3A2420)
                      : const Color(0xFFFFEFEA),
                  border: JinhuanColors.redPacketCoral.withValues(alpha: 0.5),
                ),
              _MiniBadge(
                icon: LucideIcons.clock,
                label: room.isOpen ? _formatRemaining(remaining) : '已结束',
                fg: remaining.inSeconds < 120 && room.isOpen ? p.err : accent,
                bg: p.surface.withValues(alpha: p.isDark ? 0.65 : 0.9),
                border: paperBorder,
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Word length slots + action button row
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          room.responseMode == GuessResponseMode.similarity
                              ? '谜底词槽 · 共 ${room.answerLength} 字'
                              : '是非问答局 · 字数保密',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.text2,
                          ),
                        ),
                        Text(
                          '题主 ${room.ownerName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: p.text3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: List.generate(room.maskedLetters.length, (idx) {
                        final ch = room.maskedLetters[idx];
                        final revealed = ch != null;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutBack,
                          width: 40,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: revealed
                                ? p.ok.withValues(alpha: p.isDark ? 0.24 : 0.14)
                                : p.surface,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: revealed
                                  ? p.ok.withValues(alpha: 0.7)
                                  : paperBorder,
                              width: revealed ? 1.6 : 1.2,
                            ),
                            boxShadow: revealed
                                ? [
                                    BoxShadow(
                                      color: p.ok.withValues(alpha: 0.18),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Text(
                            revealed ? ch : '?',
                            style: TextStyle(
                              fontSize: revealed ? 19 : 17,
                              fontWeight: FontWeight.w800,
                              color: revealed ? p.ok : p.text3,
                              height: 1,
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: onNewRound,
                    icon: const Icon(LucideIcons.shuffle, size: 14),
                    label: const Text('换一题'),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.primary,
                      foregroundColor: p.primaryInk,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (room.isOpen) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (canRevealMore)
                          _TinyTextAction(
                            icon: LucideIcons.eye,
                            label: '半程揭字',
                            color: accent,
                            onTap: onRevealLetter,
                          ),
                        if (canRevealMore) const SizedBox(width: 6),
                        _TinyTextAction(
                          icon: LucideIcons.flag,
                          label: '揭晓',
                          color: p.text3,
                          onTap: onRevealAll,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (room.latestBanner != null && room.latestBanner!.isNotEmpty) ...[
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: p.isDark
                      ? const [Color(0xFF244C43), Color(0xFF3E3824)]
                      : const [Color(0xFFDDF3E9), Color(0xFFFFF0D2)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.radio, size: 13.5, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      room.latestBanner!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.isDark
                            ? const Color(0xFFEDF4DE)
                            : const Color(0xFF234A3E),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '已猜 ${room.guessCount} · 问答 ${room.questionCount}',
                    style: JinhuanTheme.tabular(
                      TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: p.text3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WinCelebrationCard extends StatelessWidget {
  const _WinCelebrationCard({
    required this.room,
    required this.onNextRound,
  });

  final GuessRoomState room;
  final VoidCallback onNextRound;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final winAttempt = room.attempts
        .where((a) => a.verdict == GuessVerdict.win)
        .firstOrNull;
    final rewardEarned = winAttempt != null
        ? (room.rewardCoins * 0.6).round() + (room.luckybag.myPayout ?? 0)
        : 0;
    final answer = room.revealedAnswer ?? '';
    final chars = answer.runes.map(String.fromCharCode).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: p.isDark
              ? const [Color(0xFF1E3F31), Color(0xFF39321C)]
              : const [Color(0xFFE7F7EE), Color(0xFFFFF3D9)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: winAttempt != null
              ? p.ok.withValues(alpha: 0.6)
              : p.gold.withValues(alpha: 0.5),
          width: 1.4,
        ),
        boxShadow: [p.cardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (winAttempt != null ? p.ok : p.gold)
                      .withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  winAttempt != null
                      ? LucideIcons.partyPopper
                      : LucideIcons.sparkles,
                  size: 20,
                  color: winAttempt != null ? p.ok : p.gold,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      winAttempt != null ? '太强了！恭喜猜中谜底' : '本局谜底已揭晓',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: p.text,
                      ),
                    ),
                    Text(
                      '共尝试 ${room.guessCount + room.questionCount} 次'
                      '${rewardEarned > 0 ? ' · 累计入账 +$rewardEarned D币' : ''}',
                      style: JinhuanTheme.tabular(
                        TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: winAttempt != null ? p.ok : p.text2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: onNextRound,
                icon: const Icon(LucideIcons.arrowRight, size: 15),
                label: const Text('下一题'),
                style: FilledButton.styleFrom(
                  backgroundColor: p.ok,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: chars
                .map(
                  (c) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: p.ok,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      c,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          if (room.explanation != null && room.explanation!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              room.explanation!,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: p.text2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HintsPanel extends StatelessWidget {
  const _HintsPanel({
    required this.room,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onUnlockNext,
  });

  final GuessRoomState room;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onUnlockNext;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final bg = p.isDark
        ? const Color(0xFF2D2B1F)
        : JinhuanColors.guessHintBgLight;
    final border = p.isDark
        ? const Color(0xFF5D5333)
        : const Color(0xFFE5C98B);
    final ink = p.isDark ? const Color(0xFFF6E1A4) : const Color(0xFF68470D);
    final remainingUntilAuto =
        (room.nextHintAt - (room.guessCount + room.questionCount)).clamp(0, 99);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 1),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onToggleExpanded,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(LucideIcons.lightbulb, size: 16, color: ink),
                  const SizedBox(width: 7),
                  Text(
                    '阶段线索',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '已公开 ${room.hints.length}',
                      style: JinhuanTheme.tabular(
                        TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (room.isOpen)
                    GestureDetector(
                      onTap: onUnlockNext,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: ink,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.sparkles,
                              size: 11.5,
                              color: p.isDark
                                  ? const Color(0xFF2D2B1F)
                                  : Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '解锁下一条',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.isDark
                                    ? const Color(0xFF2D2B1F)
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Icon(
                    expanded
                        ? LucideIcons.chevronUp
                        : LucideIcons.chevronDown,
                    size: 16,
                    color: ink,
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (room.hints.isEmpty)
                    Text(
                      '暂未解锁线索，点击右上角「解锁下一条」获取灵感。',
                      style: TextStyle(fontSize: 12.5, color: ink),
                    )
                  else
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: room.hints.map((h) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: p.surface.withValues(
                              alpha: p.isDark ? 0.55 : 0.85,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: border.withValues(alpha: 0.75),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: ink.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  '#${h.ordinal}',
                                  style: JinhuanTheme.tabular(
                                    TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  h.text,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: p.text,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  if (room.isOpen && remainingUntilAuto > 0) ...[
                    const SizedBox(height: 7),
                    Text(
                      '再互动 $remainingUntilAuto 次自动触发下一条线索，也可手动点击解锁',
                      style: TextStyle(
                        fontSize: 11,
                        color: ink.withValues(alpha: 0.78),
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

class _PredictionPanel extends StatelessWidget {
  const _PredictionPanel({
    required this.room,
    required this.myUserId,
    required this.expanded,
    required this.selectedTargetId,
    required this.selectedStake,
    required this.onToggleExpanded,
    required this.onSelectTarget,
    required this.onSelectStake,
    required this.onPlaceBet,
  });

  final GuessRoomState room;
  final int myUserId;
  final bool expanded;
  final int? selectedTargetId;
  final int selectedStake;
  final VoidCallback onToggleExpanded;
  final ValueChanged<int> onSelectTarget;
  final ValueChanged<int> onSelectStake;
  final void Function(int targetId, int stakeCoins) onPlaceBet;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final pred = room.prediction;
    if (!pred.enabled) return const SizedBox.shrink();

    final contenders = room.players.isNotEmpty
        ? room.players
        : [
            GuessPlayerRank(
              userId: myUserId,
              name: '本轮速通',
              bestScore: 0,
            ),
          ];
    final effectiveTarget = selectedTargetId ??
        pred.myTargetId ??
        contenders.first.userId;
    final myBetTargetName = contenders
            .where((c) => c.userId == pred.myTargetId)
            .firstOrNull
            ?.name ??
        '已选玩家';

    return JinhuanSurfaceCard(
      padding: EdgeInsets.zero,
      borderRadius: 14,
      child: Column(
        children: [
          InkWell(
            onTap: onToggleExpanded,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: p.goldSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      LucideIcons.trendingUp,
                      size: 14,
                      color: p.gold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '胜负预测下注',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: p.text,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '奖池 ${pred.totalPool} D币 · ${pred.betCount} 注',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: JinhuanTheme.tabular(
                                  TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.gold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          pred.myTargetId != null
                              ? '已押「$myBetTargetName」${pred.myStake} D币 · 预计 ${pred.oddsFor(pred.myTargetId!).toStringAsFixed(1)}x'
                              : pred.closed
                                  ? '本局预测已封盘'
                                  : '预测谁能最快猜中，零抽水按池瓜分 D币',
                          style: TextStyle(
                            fontSize: 11,
                            color: p.text3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pred.myTargetId != null
                          ? p.okSoft
                          : p.surface2,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      pred.myTargetId != null
                          ? '已下注'
                          : (expanded ? '收起' : '去下注'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: pred.myTargetId != null ? p.ok : p.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(height: 1, color: p.line),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '选择本轮首杀候选人',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.text2,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: contenders.map((player) {
                      final selected = effectiveTarget == player.userId;
                      final odds = pred.oddsFor(player.userId);
                      return JinhuanTagChip(
                        label:
                            '${player.name} (${player.bestScore}% · ${odds.toStringAsFixed(1)}x)',
                        selected: selected,
                        compact: true,
                        color: p.gold,
                        onTap: pred.closed || pred.myTargetId != null
                            ? null
                            : () => onSelectTarget(player.userId),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final amount in const [100, 200, 500])
                            JinhuanTagChip(
                              label: '$amount D币',
                              selected: selectedStake == amount,
                              compact: true,
                              onTap: pred.closed || pred.myTargetId != null
                                  ? null
                                  : () => onSelectStake(amount),
                            ),
                        ],
                      ),
                      FilledButton(
                        onPressed: (!room.isOpen ||
                                pred.closed ||
                                pred.myTargetId != null)
                            ? null
                            : () =>
                                onPlaceBet(effectiveTarget, selectedStake),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.gold,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(
                          pred.myTargetId != null ? '已锁定' : '押 TA 速通',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FeedFilterStrip extends StatelessWidget {
  const _FeedFilterStrip({
    required this.filter,
    required this.allCount,
    required this.guessCount,
    required this.yesCount,
    required this.noCount,
    required this.onChanged,
  });

  final _FeedFilter filter;
  final int allCount;
  final int guessCount;
  final int yesCount;
  final int noCount;
  final ValueChanged<_FeedFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          JinhuanTagChip(
            label: '全部动态',
            count: allCount,
            selected: filter == _FeedFilter.all,
            compact: true,
            onTap: () => onChanged(_FeedFilter.all),
          ),
          const SizedBox(width: 7),
          JinhuanTagChip(
            label: '相关度热榜',
            icon: LucideIcons.flame,
            count: guessCount,
            selected: filter == _FeedFilter.guesses,
            compact: true,
            color: JinhuanColors.redPacketCoralDeep,
            onTap: () => onChanged(_FeedFilter.guesses),
          ),
          const SizedBox(width: 7),
          JinhuanTagChip(
            label: '已确认 · 是',
            icon: LucideIcons.check,
            count: yesCount,
            selected: filter == _FeedFilter.yes,
            compact: true,
            color: p.ok,
            onTap: () => onChanged(_FeedFilter.yes),
          ),
          const SizedBox(width: 7),
          JinhuanTagChip(
            label: '已排除 · 否',
            icon: LucideIcons.x,
            count: noCount,
            selected: filter == _FeedFilter.no,
            compact: true,
            color: p.err,
            onTap: () => onChanged(_FeedFilter.no),
          ),
        ],
      ),
    );
  }
}

class _GuessAttemptCard extends StatelessWidget {
  const _GuessAttemptCard({
    required this.attempt,
    required this.isMine,
  });

  final GuessAttempt attempt;
  final bool isMine;

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// Shifts thermometer color from cool -> teal -> warm amber -> blazing coral/green.
  List<Color> _thermometerGradient(int score, bool isWin, JinhuanPalette p) {
    if (isWin || score >= 100) {
      return [p.ok, const Color(0xFF34D399)];
    }
    if (score >= 80) {
      return const [Color(0xFFF97316), Color(0xFFEF4444), Color(0xFF10B981)];
    }
    if (score >= 60) {
      return const [Color(0xFFF59E0B), Color(0xFFF97316)];
    }
    if (score >= 35) {
      return const [Color(0xFF0EA5E9), Color(0xFF14B8A6)];
    }
    return const [Color(0xFF64748B), Color(0xFF60A5FA)];
  }

  Color _scoreBadgeColor(int score, bool isWin, JinhuanPalette p) {
    if (isWin || score >= 100) return p.ok;
    if (score >= 80) return const Color(0xFFE5484D);
    if (score >= 60) return p.warn;
    if (score >= 35) return p.info;
    return p.text3;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final isWin = attempt.verdict == GuessVerdict.win;

    return JinhuanSurfaceCard(
      padding: const EdgeInsets.all(12),
      borderRadius: 15,
      borderColor: isWin
          ? p.ok.withValues(alpha: 0.65)
          : (isMine ? p.primary.withValues(alpha: 0.42) : p.line),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              JinhuanAvatar(
                name: attempt.userName,
                imageUrl: attempt.userAvatar,
                size: 26,
                tier: isWin ? 3 : (isMine ? 1 : 0),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        attempt.userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                    ),
                    if (isMine) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.primarySoft,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          '我',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: p.primary,
                          ),
                        ),
                      ),
                    ],
                    if (attempt.reviewStatus == 'verified') ...[
                      const SizedBox(width: 5),
                      Icon(LucideIcons.badgeCheck, size: 13.5, color: p.ok),
                    ],
                  ],
                ),
              ),
              Text(
                _formatTime(attempt.createdAt),
                style: TextStyle(fontSize: 11, color: p.text3),
              ),
            ],
          ),
          const SizedBox(height: 9),
          if (attempt.isQuestion)
            _buildYesNoBody(p)
          else
            _buildSimilarityBody(p, isWin),
        ],
      ),
    );
  }

  Widget _buildYesNoBody(JinhuanPalette p) {
    final (String pillText, Color fg, Color bg, IconData icon) =
        switch (attempt.verdict) {
      GuessVerdict.yes => ('是', p.ok, p.okSoft, LucideIcons.circleCheck),
      GuessVerdict.no => ('否', p.err, p.errSoft, LucideIcons.circleX),
      _ => ('相关 / 待明', p.warn, p.warnSoft, LucideIcons.circleHelp),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: fg.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 12.5, color: fg),
                  const SizedBox(width: 4),
                  Text(
                    pillText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  attempt.text,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (attempt.aiReply.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            attempt.aiReply,
            style: TextStyle(fontSize: 12, color: p.text2),
          ),
        ],
      ],
    );
  }

  Widget _buildSimilarityBody(JinhuanPalette p, bool isWin) {
    final score = attempt.score.clamp(0, 100);
    final badgeColor = _scoreBadgeColor(score, isWin, p);
    final gradientColors = _thermometerGradient(score, isWin, p);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: attempt.charMatches.isNotEmpty
                  ? Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: attempt.charMatches.map((m) {
                        final (Color tileBg, Color tileBorder, Color tileText) =
                            switch (m.status) {
                          GuessCharStatus.correct => (
                              p.isDark
                                  ? const Color(0xFF1F5D3A)
                                  : const Color(0xFF20783D),
                              p.isDark
                                  ? const Color(0xFF73D895)
                                  : const Color(0xFF196030),
                              Colors.white,
                            ),
                          GuessCharStatus.present => (
                              p.isDark
                                  ? const Color(0xFF5D4412)
                                  : const Color(0xFFD98A00),
                              p.isDark
                                  ? const Color(0xFFF6CF50)
                                  : const Color(0xFFB07000),
                              Colors.white,
                            ),
                          GuessCharStatus.none => (
                              p.surface2,
                              p.line,
                              p.text2,
                            ),
                        };
                        return Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tileBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: tileBorder, width: 1.1),
                          ),
                          child: Text(
                            m.char,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: tileText,
                              height: 1.1,
                            ),
                          ),
                        );
                      }).toList(),
                    )
                  : Text(
                      attempt.text,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: p.isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: badgeColor.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isWin
                        ? LucideIcons.trophy
                        : (score >= 75
                            ? LucideIcons.flame
                            : LucideIcons.thermometer),
                    size: 13,
                    color: badgeColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isWin ? '100% 猜中' : '$score%',
                    style: JinhuanTheme.tabular(
                      TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        // Animated 0–99% (or 100%) similarity thermometer progress bar
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 7,
            color: p.surface2,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (score / 100).clamp(0.03, 1.0)),
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: value,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: gradientColors),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (attempt.aiReply.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            attempt.aiReply,
            style: TextStyle(fontSize: 12, color: p.text2),
          ),
        ],
      ],
    );
  }
}

class _BottomInputBar extends StatelessWidget {
  const _BottomInputBar({
    required this.controller,
    required this.focusNode,
    required this.isOpen,
    required this.isQuestionMode,
    required this.sidebarCount,
    required this.onToggleMode,
    required this.onSubmit,
    required this.onOpenSidebarChat,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isOpen;
  final bool isQuestionMode;
  final int sidebarCount;
  final ValueChanged<bool> onToggleMode;
  final VoidCallback onSubmit;
  final VoidCallback onOpenSidebarChat;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return JinhuanGlassBar(
      showTopBorder: true,
      padding: EdgeInsets.fromLTRB(12, 8, 12, bottomInset > 0 ? bottomInset : 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Dual-mode toggle: 猜词 vs 问是非 (Yes/No)
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _InputModeToggleChip(
                      label: '猜词',
                      icon: LucideIcons.sparkles,
                      selected: !isQuestionMode,
                      onTap: () => onToggleMode(false),
                    ),
                    _InputModeToggleChip(
                      label: '问是非',
                      icon: LucideIcons.circleHelp,
                      selected: isQuestionMode,
                      onTap: () => onToggleMode(true),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Guess Sidebar Chat sheet trigger
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onOpenSidebarChat,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: p.primary.withValues(alpha: 0.32),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.messageCircle,
                          size: 14,
                          color: p.primary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '猜词闲聊',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.primary,
                          ),
                        ),
                        if (sidebarCount > 0) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5.5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: p.primary,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$sidebarCount',
                              style: JinhuanTheme.tabular(
                                TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: p.primaryInk,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: isOpen,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSubmit(),
                  decoration: InputDecoration(
                    hintText: !isOpen
                        ? '本局已结束，点击上方「下一题」继续'
                        : isQuestionMode
                            ? '问是非题（如：有鹿字吗？是动物吗？）'
                            : '输入猜测词语（如：长颈鹿、斑马）',
                    prefixIcon: Icon(
                      isQuestionMode
                          ? LucideIcons.circleHelp
                          : LucideIcons.search,
                      size: 17,
                      color: p.text3,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: isOpen ? onSubmit : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                child: Text(isQuestionMode ? '提问' : '猜词'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InputModeToggleChip extends StatelessWidget {
  const _InputModeToggleChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? p.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? p.primaryInk : p.text2,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? p.primaryInk : p.text2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal bottom sheet for the isolated Guess Sidebar Chat (独立侧边猜词聊天).
class _GuessSidebarChatSheet extends ConsumerStatefulWidget {
  const _GuessSidebarChatSheet();

  @override
  ConsumerState<_GuessSidebarChatSheet> createState() =>
      _GuessSidebarChatSheetState();
}

class _GuessSidebarChatSheetState
    extends ConsumerState<_GuessSidebarChatSheet> {
  final TextEditingController _msgController = TextEditingController();

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  void _send() {
    final body = _msgController.text.trim();
    if (body.isEmpty) return;
    ref.read(ordinaryGuessProvider.notifier).sendSidebarMessage(body);
    _msgController.clear();
  }

  String _formatClock(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final room = ref.watch(ordinaryGuessProvider);
    final me = ref.watch(sessionProvider).currentUser;
    final viewInsets = MediaQuery.of(context).viewInsets;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.68,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
              child: Row(
                children: [
                  Icon(LucideIcons.messageSquare, size: 18, color: p.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '猜词闲聊区',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '独立侧边频道 · 讨论思路与战报不占猜词次数',
                          style: TextStyle(fontSize: 11.5, color: p.text3),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${room.onlineCount} 人在线',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.ok,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.line),
            Expanded(
              child: room.sidebarMessages.isEmpty
                  ? const JinhuanEmptyState(
                      compact: true,
                      icon: LucideIcons.messageCircle,
                      title: '来发第一条弹幕吧',
                      subtitle: '分享你的脑洞推理或给房友打气！',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: room.sidebarMessages.length,
                      itemBuilder: (context, index) {
                        final msg = room.sidebarMessages[index];
                        if (msg.isSystem) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: p.goldSoft,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: p.gold.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  LucideIcons.megaphone,
                                  size: 14,
                                  color: p.gold,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    msg.body,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: p.text,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        final mine = msg.userId == me.id;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: mine
                                ? MainAxisAlignment.end
                                : MainAxisAlignment.start,
                            children: [
                              if (!mine) ...[
                                JinhuanAvatar(
                                  name: msg.userName,
                                  imageUrl: msg.userAvatar,
                                  size: 30,
                                ),
                                const SizedBox(width: 8),
                              ],
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: mine
                                      ? CrossAxisAlignment.end
                                      : CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          msg.userName,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: p.text2,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          _formatClock(msg.createdAt),
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: p.text3,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: mine ? p.primary : p.surface2,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(
                                        msg.body,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          color: mine ? p.primaryInk : p.text,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (mine) ...[
                                const SizedBox(width: 8),
                                JinhuanAvatar(
                                  name: msg.userName,
                                  imageUrl: msg.userAvatar,
                                  size: 30,
                                  tier: 1,
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Divider(height: 1, color: p.line),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _msgController,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: '发一条猜词闲聊...',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _send,
                      child: const Text('发送'),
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
}

class _NewRoundBottomSheet extends StatefulWidget {
  const _NewRoundBottomSheet({
    required this.onQuickNext,
    required this.onCreateCustom,
  });

  final VoidCallback onQuickNext;
  final void Function({
    required String answer,
    required List<String> hints,
    required GuessResponseMode mode,
    required int rewardCoins,
  }) onCreateCustom;

  @override
  State<_NewRoundBottomSheet> createState() => _NewRoundBottomSheetState();
}

class _NewRoundBottomSheetState extends State<_NewRoundBottomSheet> {
  final _answerCtrl = TextEditingController();
  final _hintCtrl = TextEditingController();
  GuessResponseMode _mode = GuessResponseMode.similarity;
  int _rewardCoins = 2000;

  @override
  void dispose() {
    _answerCtrl.dispose();
    _hintCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final viewInsets = MediaQuery.of(context).viewInsets;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '换一题 / 新开一局',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '立即切换下一道欢欢精选词库，或自定义谜底邀请大家来猜',
              style: TextStyle(fontSize: 12.5, color: p.text3),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: widget.onQuickNext,
              icon: const Icon(LucideIcons.sparkles, size: 16),
              label: const Text('随机换一题（欢欢自动出词）'),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Divider(color: p.line)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    '或自定义出题',
                    style: TextStyle(fontSize: 11.5, color: p.text3),
                  ),
                ),
                Expanded(child: Divider(color: p.line)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _answerCtrl,
              decoration: const InputDecoration(
                labelText: '自定义谜底（留空则从词库抽取）',
                hintText: '例如：冰美式、极光、萨摩耶',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _hintCtrl,
              decoration: const InputDecoration(
                labelText: '阶段线索（用逗号分隔，可选）',
                hintText: '例如：提神饮品, 冰块, 咖啡豆',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '判定模式',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.text2,
                  ),
                ),
                const Spacer(),
                JinhuanTagChip(
                  label: '相关度 0–99%',
                  selected: _mode == GuessResponseMode.similarity,
                  compact: true,
                  onTap: () =>
                      setState(() => _mode = GuessResponseMode.similarity),
                ),
                const SizedBox(width: 6),
                JinhuanTagChip(
                  label: '纯是非问答',
                  selected: _mode == GuessResponseMode.yesno,
                  compact: true,
                  onTap: () => setState(() => _mode = GuessResponseMode.yesno),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  'D币奖池',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.text2,
                  ),
                ),
                const Spacer(),
                for (final coins in const [1000, 2000, 5000]) ...[
                  JinhuanTagChip(
                    label: '$coins',
                    selected: _rewardCoins == coins,
                    compact: true,
                    color: p.gold,
                    onTap: () => setState(() => _rewardCoins = coins),
                  ),
                  if (coins != 5000) const SizedBox(width: 6),
                ],
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () {
                final hints = _hintCtrl.text
                    .split(RegExp(r'[,，\n]'))
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList();
                widget.onCreateCustom(
                  answer: _answerCtrl.text.trim(),
                  hints: hints,
                  mode: _mode,
                  rewardCoins: _rewardCoins,
                );
              },
              icon: const Icon(LucideIcons.play, size: 15),
              label: const Text('以此配置开启新局'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.icon,
    required this.label,
    required this.fg,
    required this.bg,
    required this.border,
  });

  final IconData icon;
  final String label;
  final Color fg;
  final Color bg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: JinhuanTheme.tabular(
              TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TinyTextAction extends StatelessWidget {
  const _TinyTextAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
