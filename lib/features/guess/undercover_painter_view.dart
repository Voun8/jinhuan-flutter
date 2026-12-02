import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/guess_model.dart';
import '../../data/repositories/guess_repository.dart';

Color _parseHexColor(String hex) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final val = int.tryParse('FF$cleaned', radix: 16);
    if (val != null) return Color(val);
  }
  return const Color(0xFF2563EB);
}

/// Undercover Painter (卧底画家) game view with lobby setup, hold-to-peek
/// secret word card, 5:3 normalized `[0,1]` drawing canvas, bot stroke
/// animation, voting/runoff phase, and final reveal celebration.
class UndercoverPainterView extends ConsumerStatefulWidget {
  const UndercoverPainterView({
    super.key,
    this.isActive = true,
  });

  final bool isActive;

  @override
  ConsumerState<UndercoverPainterView> createState() =>
      _UndercoverPainterViewState();
}

class _UndercoverPainterViewState extends ConsumerState<UndercoverPainterView>
    with SingleTickerProviderStateMixin {
  // Lobby setup options
  bool _passAndPlay = false;
  int _playerCount = 5;
  int _spyCount = 1;
  bool _includeBlank = false;
  int _drawSeconds = 20;

  // Hold-to-peek local override
  bool _holdingPeek = false;

  // Locks outer ListView scrolling while actively sketching on the 5:3 canvas
  bool _isSketching = false;

  // Live in-progress user stroke in normalized [0, 1] coordinates
  final List<StrokePoint> _activeStroke = [];

  // Smooth progressive reveal for bot strokes
  late final AnimationController _botStrokeAnim;
  final Set<String> _seenStrokeIds = {};
  Set<String> _animatingStrokeIds = {};
  String? _lastRoomId;

  // Turn countdown & smooth bot auto-advance timers
  Timer? _tickTimer;
  Timer? _botAdvanceTimer;
  String? _scheduledBotTurnKey;

  @override
  void initState() {
    super.initState();
    _botStrokeAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    );
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !widget.isActive) return;
      final game = ref.read(undercoverPainterProvider);
      if (game.phase == UndercoverPhase.drawing) {
        // Let bot turns advance via the brisk bot timer rather than waiting 20s.
        if (game.currentPlayer?.isBot == true && !game.passAndPlay) return;
        ref.read(undercoverPainterProvider.notifier).tickSecond();
      } else if (game.phase == UndercoverPhase.vote) {
        ref.read(undercoverPainterProvider.notifier).tickSecond();
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _botAdvanceTimer?.cancel();
    _botStrokeAnim.dispose();
    super.dispose();
  }

  bool get _canToggleBlank {
    if (_playerCount <= 4) return false;
    final effectiveSpies = _spyCount.clamp(1, 2);
    return effectiveSpies + 1 < _playerCount - effectiveSpies - 1;
  }

  void _syncGameEffects(UndercoverPainterState game) {
    if (_lastRoomId != game.roomId) {
      _lastRoomId = game.roomId;
      _seenStrokeIds.clear();
      _animatingStrokeIds = {};
      _activeStroke.clear();
      _holdingPeek = false;
      _botAdvanceTimer?.cancel();
      _scheduledBotTurnKey = null;
    }

    // Detect newly added bot strokes so we can animate them drawing smoothly.
    final newBotIds = <String>{};
    for (final s in game.strokes) {
      if (!_seenStrokeIds.contains(s.id)) {
        _seenStrokeIds.add(s.id);
        if (s.id.startsWith('bot_')) {
          newBotIds.add(s.id);
        }
      }
    }
    if (newBotIds.isNotEmpty) {
      _animatingStrokeIds = newBotIds;
      _botStrokeAnim.forward(from: 0);
    }

    // Auto-advance bot turns after their stroke animation finishes.
    final cur = game.currentPlayer;
    if (widget.isActive &&
        game.phase == UndercoverPhase.drawing &&
        !game.passAndPlay &&
        cur != null &&
        cur.isBot) {
      final key = '${game.roomId}_${game.round}_${game.turnIndex}';
      if (_scheduledBotTurnKey != key) {
        _scheduledBotTurnKey = key;
        _botAdvanceTimer?.cancel();
        _botAdvanceTimer = Timer(const Duration(milliseconds: 2000), () {
          if (!mounted || !widget.isActive) return;
          final latest = ref.read(undercoverPainterProvider);
          final latestCur = latest.currentPlayer;
          if (latest.phase == UndercoverPhase.drawing &&
              !latest.passAndPlay &&
              latestCur != null &&
              latestCur.isBot) {
            ref.read(undercoverPainterProvider.notifier).nextTurn();
          }
        });
      }
    } else {
      _botAdvanceTimer?.cancel();
      _scheduledBotTurnKey = null;
    }
  }

  void _startGame() {
    final effectiveSpies = _playerCount <= 4 ? 1 : _spyCount;
    final effectiveBlank = _canToggleBlank ? _includeBlank : false;
    ref.read(undercoverPainterProvider.notifier).startNewGame(
          playerCount: _playerCount,
          spies: effectiveSpies,
          blank: effectiveBlank,
          passAndPlay: _passAndPlay,
          drawSeconds: _drawSeconds,
        );
  }

  void _commitActiveStroke() {
    if (_activeStroke.isEmpty) {
      if (_isSketching) setState(() => _isSketching = false);
      return;
    }
    final pts = List<StrokePoint>.from(_activeStroke);
    if (pts.length == 1) {
      final only = pts.first;
      pts.add(
        StrokePoint(
          (only.x + 0.004).clamp(0.0, 1.0),
          (only.y + 0.004).clamp(0.0, 1.0),
        ),
      );
    }
    setState(() {
      _activeStroke.clear();
      _isSketching = false;
    });
    ref.read(undercoverPainterProvider.notifier).addStroke(pts);
  }

  @override
  Widget build(BuildContext context) {
    final game = ref.watch(undercoverPainterProvider);
    _syncGameEffects(game);

    return switch (game.phase) {
      UndercoverPhase.lobby => _buildLobby(context, game),
      UndercoverPhase.handoff => _buildHandoff(context, game),
      UndercoverPhase.drawing => _buildDrawingPhase(context, game),
      UndercoverPhase.vote => _buildVotePhase(context, game),
      UndercoverPhase.finished => _buildFinishedPhase(context, game),
    };
  }

  // ---------------------------------------------------------------------------
  // 1. Lobby / Setup View
  // ---------------------------------------------------------------------------
  Widget _buildLobby(BuildContext context, UndercoverPainterState game) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;
    final effectiveSpies = _playerCount <= 4 ? 1 : _spyCount;
    final effectiveBlank = _canToggleBlank && _includeBlank;
    final ordinaryCount =
        _playerCount - effectiveSpies - (effectiveBlank ? 1 : 0);

    final bottomClearance =
        math.max(MediaQuery.paddingOf(context).bottom, 74.0) + 28.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(14, 12, 14, bottomClearance),
      children: [
        // Hero Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: p.isDark
                  ? const [Color(0xFF1F3B31), Color(0xFF283447)]
                  : const [Color(0xFFEAF5EB), Color(0xFFFFF4E4)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: p.isDark
                  ? JinhuanColors.guessBorderDark
                  : JinhuanColors.guessBorderLight,
            ),
            boxShadow: [p.cardShadow],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: p.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  LucideIcons.palette,
                  size: 24,
                  color: p.primaryInk,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '卧底画家 · 共画推理',
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '每人固定专属画笔颜色，在同一张 5:3 画布轮流落笔。第 1–3 轮投票仅看风向，第 4 轮起票出卧底！',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: p.text2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Mode Selection Card
        JinhuanSurfaceCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('游玩模式', style: textTheme.titleSmall),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: _SelectableModeCard(
                      selected: !_passAndPlay,
                      icon: LucideIcons.bot,
                      title: '单人 AI 对战',
                      subtitle: 'AI 画手实时接力落笔',
                      onTap: () => setState(() => _passAndPlay = false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SelectableModeCard(
                      selected: _passAndPlay,
                      icon: LucideIcons.smartphone,
                      title: '同机传玩',
                      subtitle: 'Pass-and-Play 聚会神器',
                      onTap: () => setState(() => _passAndPlay = true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Players / Spies / Blank / Timer Configuration
        JinhuanSurfaceCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('玩家人数', style: textTheme.titleSmall),
                  const Spacer(),
                  for (final count in const [4, 5, 6]) ...[
                    JinhuanTagChip(
                      label: '$count 人局',
                      selected: _playerCount == count,
                      onTap: () => setState(() {
                        _playerCount = count;
                        if (_playerCount <= 4) {
                          _spyCount = 1;
                          _includeBlank = false;
                        } else if (!_canToggleBlank) {
                          _includeBlank = false;
                        }
                      }),
                    ),
                    if (count != 6) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('卧底数量', style: textTheme.titleSmall),
                      if (_playerCount <= 4)
                        Text(
                          '4 人局固定 1 名卧底',
                          style: TextStyle(fontSize: 11, color: p.text3),
                        ),
                    ],
                  ),
                  const Spacer(),
                  JinhuanTagChip(
                    label: '1 名卧底',
                    selected: effectiveSpies == 1,
                    onTap: () => setState(() => _spyCount = 1),
                  ),
                  const SizedBox(width: 6),
                  JinhuanTagChip(
                    label: '2 名卧底',
                    selected: effectiveSpies == 2,
                    color: p.err,
                    onTap: _playerCount <= 4
                        ? null
                        : () => setState(() {
                              _spyCount = 2;
                              if (!_canToggleBlank) _includeBlank = false;
                            }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: p.line),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('开启白板词（无词挑战）', style: textTheme.titleSmall),
                        Text(
                          _canToggleBlank
                              ? '1 名玩家拿到「白板」，全靠观察画布推理'
                              : '需 5–6 人局且仅 1 名卧底时才满足阵营平衡',
                          style: TextStyle(fontSize: 11.5, color: p.text3),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: effectiveBlank,
                    onChanged: _canToggleBlank
                        ? (v) => setState(() => _includeBlank = v)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('单回合时长', style: textTheme.titleSmall),
                  const Spacer(),
                  for (final secs in const [15, 20, 30]) ...[
                    JinhuanTagChip(
                      label: '${secs}s',
                      selected: _drawSeconds == secs,
                      compact: true,
                      onTap: () => setState(() => _drawSeconds = secs),
                    ),
                    if (secs != 30) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.users, size: 15, color: p.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '阵营配比：平民 $ordinaryCount · 卧底 $effectiveSpies'
                        '${effectiveBlank ? ' · 白板 1' : ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(_playerCount, (idx) {
                        final col = _parseHexColor(
                          UndercoverPainterState.drawColors[idx],
                        );
                        return Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.only(left: 4),
                          decoration: BoxDecoration(
                            color: col,
                            shape: BoxShape.circle,
                            border: Border.all(color: p.surface, width: 1.5),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Big Start Game CTA
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _startGame,
            icon: const Icon(LucideIcons.play, size: 18),
            label: Text(
              _passAndPlay ? '开始同机传玩（$_playerCount 人）' : '开始游戏（$_playerCount 人）',
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Pass-and-Play Handoff Interstitial
  // ---------------------------------------------------------------------------
  Widget _buildHandoff(BuildContext context, UndercoverPainterState game) {
    final p = context.jinhuan;
    final cur = game.currentPlayer;
    if (cur == null) return const SizedBox.shrink();
    final seatColor = _parseHexColor(cur.colorHex);

    final bottomClearance =
        math.max(MediaQuery.paddingOf(context).bottom, 74.0) + 20.0;

    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, bottomClearance),
        child: JinhuanSurfaceCard(
          padding: const EdgeInsets.all(24),
          borderRadius: 22,
          borderColor: seatColor.withValues(alpha: 0.55),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: seatColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '第 ${game.round} 轮 · 同机传玩隐私保护',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: seatColor,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: seatColor, width: 3),
                ),
                child: JinhuanAvatar(
                  name: cur.name,
                  imageUrl: cur.avatar,
                  size: 64,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '请将手机交给 ${cur.name}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                '专属画笔 #${cur.seatNumber} · 确认周围无人偷看后点击下方开始作画',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: p.text2),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: () {
                    setState(() => _holdingPeek = false);
                    ref
                        .read(undercoverPainterProvider.notifier)
                        .confirmHandoff();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: seatColor,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(LucideIcons.brush, size: 17),
                  label: Text('我是 ${cur.name}，准备作画'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Interactive Drawing Phase
  // ---------------------------------------------------------------------------
  Widget _buildDrawingPhase(BuildContext context, UndercoverPainterState game) {
    final p = context.jinhuan;
    final notifier = ref.read(undercoverPainterProvider.notifier);
    final cur = game.currentPlayer;
    final viewer = game.passAndPlay ? cur : game.humanPlayer;
    final seatColor =
        cur != null ? _parseHexColor(cur.colorHex) : p.primary;
    final canDraw = game.isMyTurn;
    final showWord = _holdingPeek || game.wordRevealed;

    final bottomClearance =
        math.max(MediaQuery.paddingOf(context).bottom, 74.0) + 28.0;

    return ListView(
      physics: _isSketching
          ? const NeverScrollableScrollPhysics()
          : const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(14, 10, 14, bottomClearance),
      children: [
        // Secret Word Hold-to-Peek Card
        _SecretWordPeekCard(
          playerName: viewer?.name ?? '你',
          secretWord: viewer?.word,
          round: game.round,
          revealed: showWord,
          passAndPlay: game.passAndPlay,
          onHoldStart: () => setState(() => _holdingPeek = true),
          onHoldEnd: () => setState(() => _holdingPeek = false),
          onToggleLock: notifier.toggleWordVisibility,
        ),
        const SizedBox(height: 10),

        // Last vote result banner if any
        if (game.lastVoteResult != null) ...[
          _VoteResultBanner(
            result: game.lastVoteResult!,
            players: game.players,
          ),
          const SizedBox(height: 10),
        ],

        // Current Drawer Badge + Countdown Header
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: seatColor.withValues(alpha: p.isDark ? 0.24 : 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: seatColor.withValues(alpha: 0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: seatColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    cur != null
                        ? (canDraw
                            ? '轮到 ${cur.name} 作画'
                            : '${cur.name} (AI) 正在绘制...')
                        : '准备中',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: seatColor,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            if (!canDraw && cur?.isBot == true)
              TextButton.icon(
                onPressed: notifier.nextTurn,
                icon: const Icon(LucideIcons.fastForward, size: 13),
                label: const Text('跳过等待'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            const SizedBox(width: 6),
            _TurnCountdownPill(
              seconds: game.remainingSeconds,
              totalSeconds: game.drawSeconds,
              accent: seatColor,
            ),
          ],
        ),
        const SizedBox(height: 8),

        // 5:3 Interactive Drawing Canvas (strict normalized [0,1] coords)
        _DrawingCanvasCard(
          strokes: game.strokes,
          activeStroke: _activeStroke,
          activeColor: seatColor,
          activeWidth: game.selectedBrushWidth,
          canDraw: canDraw,
          botAnim: _botStrokeAnim,
          animatingStrokeIds: _animatingStrokeIds,
          onStartStroke: (pt) {
            if (!canDraw) return;
            setState(() {
              _isSketching = true;
              _activeStroke
                ..clear()
                ..add(pt);
            });
          },
          onUpdateStroke: (pt) {
            if (!canDraw) return;
            if (_activeStroke.isNotEmpty) {
              final last = _activeStroke.last;
              final dx = pt.x - last.x;
              final dy = pt.y - last.y;
              if (dx * dx + dy * dy < 0.00003) return;
            }
            setState(() => _activeStroke.add(pt));
          },
          onEndStroke: _commitActiveStroke,
        ),
        const SizedBox(height: 10),

        // Fixed 8-Player Color Palette Pills + Brush Width Slider
        JinhuanSurfaceCard(
          padding: const EdgeInsets.all(12),
          borderRadius: 15,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '8 色玩家画笔',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.text2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '（每人锁定专属座次色）',
                    style: TextStyle(fontSize: 11, color: p.text3),
                  ),
                  const Spacer(),
                  Text(
                    '${game.strokes.length} / 500 笔',
                    style: JinhuanTheme.tabular(
                      TextStyle(fontSize: 11, color: p.text3),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(
                    UndercoverPainterState.drawColors.length,
                    (idx) {
                      final hex = UndercoverPainterState.drawColors[idx];
                      final color = _parseHexColor(hex);
                      final seatPlayer = idx < game.players.length
                          ? game.players[idx]
                          : null;
                      final isCurrent =
                          seatPlayer != null && seatPlayer.id == cur?.id;
                      final isEliminated =
                          seatPlayer != null && !seatPlayer.alive;

                      return Container(
                        margin: const EdgeInsets.only(right: 7),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? color.withValues(alpha: p.isDark ? 0.3 : 0.16)
                              : p.surface2,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isCurrent
                                ? color
                                : (seatPlayer != null
                                    ? color.withValues(alpha: 0.35)
                                    : p.line),
                            width: isCurrent ? 1.8 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: isEliminated
                                    ? color.withValues(alpha: 0.3)
                                    : color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              seatPlayer != null
                                  ? (isEliminated
                                      ? '${seatPlayer.seatNumber}号(出局)'
                                      : '#${seatPlayer.seatNumber} ${seatPlayer.name}')
                                  : '#${idx + 1}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isCurrent
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: isEliminated
                                    ? p.text3
                                    : (isCurrent ? color : p.text2),
                                decoration: isEliminated
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Brush width slider (1..12)
              Row(
                children: [
                  Icon(LucideIcons.pencil, size: 15, color: p.text2),
                  const SizedBox(width: 6),
                  Text(
                    '笔触',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.text2,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Center(
                      child: Container(
                        width: (game.selectedBrushWidth * 1.4).clamp(4.0, 18.0),
                        height:
                            (game.selectedBrushWidth * 1.4).clamp(4.0, 18.0),
                        decoration: BoxDecoration(
                          color: seatColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: game.selectedBrushWidth.toDouble(),
                      min: 1,
                      max: 12,
                      divisions: 11,
                      activeColor: seatColor,
                      onChanged: (v) => notifier.setBrushWidth(v.round()),
                    ),
                  ),
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${game.selectedBrushWidth}',
                      textAlign: TextAlign.right,
                      style: JinhuanTheme.tabular(
                        TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Action Buttons: Undo, Clear, Finish Turn, Start Vote
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: canDraw ? notifier.undoMyLastStroke : null,
                    icon: const Icon(LucideIcons.undo2, size: 14),
                    label: const Text('撤销'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      minimumSize: Size.zero,
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    onPressed: canDraw && game.strokes.isNotEmpty
                        ? notifier.clearCanvas
                        : null,
                    icon: const Icon(LucideIcons.eraser, size: 14),
                    label: const Text('清空'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      minimumSize: Size.zero,
                    ),
                  ),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: notifier.startVote,
                    icon: const Icon(LucideIcons.vote, size: 14),
                    label: const Text('投票'),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.warnSoft,
                      foregroundColor: p.warn,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      minimumSize: Size.zero,
                    ),
                  ),
                  const SizedBox(width: 6),
                  FilledButton.icon(
                    onPressed: canDraw ? notifier.nextTurn : null,
                    icon: const Icon(LucideIcons.check, size: 14),
                    label: const Text('画完了'),
                    style: FilledButton.styleFrom(
                      backgroundColor: seatColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 9,
                      ),
                      minimumSize: Size.zero,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              onPressed: notifier.finishGame,
              icon: Icon(LucideIcons.flag, size: 14, color: p.text3),
              label: Text(
                '结束本局并公布真相',
                style: TextStyle(fontSize: 12, color: p.text3),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Voting & Elimination Phase
  // ---------------------------------------------------------------------------
  Widget _buildVotePhase(BuildContext context, UndercoverPainterState game) {
    final p = context.jinhuan;
    final notifier = ref.read(undercoverPainterProvider.notifier);
    final isInformational = game.round < 4;
    final isRunoff = game.voteRun > 1;

    // Determine who is casting a vote right now (supports Pass-and-Play!)
    final UndercoverPlayer? activeVoter = game.passAndPlay
        ? game.alivePlayers
            .where((pl) => !game.votes.containsKey(pl.id))
            .firstOrNull
        : game.humanPlayer;

    // Count votes received so far per player
    final liveTallies = <int, int>{};
    for (final targetId in game.votes.values) {
      liveTallies[targetId] = (liveTallies[targetId] ?? 0) + 1;
    }

    final bottomClearance =
        math.max(MediaQuery.paddingOf(context).bottom, 74.0) + 28.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(14, 12, 14, bottomClearance),
      children: [
        // Round Rule Banner (Rounds 1–3 info vs Round >=4 elimination / runoff)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isRunoff
                ? p.errSoft
                : (isInformational ? p.infoSoft : p.warnSoft),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: (isRunoff
                      ? p.err
                      : (isInformational ? p.info : p.warn))
                  .withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: [
              Icon(
                isRunoff
                    ? LucideIcons.swords
                    : (isInformational ? LucideIcons.info : LucideIcons.gavel),
                size: 20,
                color: isRunoff
                    ? p.err
                    : (isInformational ? p.info : p.warn),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isRunoff
                          ? '第 ${game.round} 轮 · 平票加投 (Runoff)'
                          : (isInformational
                              ? '第 ${game.round} 轮 · 风向投票（不淘汰）'
                              : '第 ${game.round} 轮 · 淘汰投票（最高票出局）'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isRunoff
                          ? '请从平票候选人中再次指认最可疑的卧底画家！'
                          : (isInformational
                              ? '规则：前 3 轮仅公开票数线索，第 4 轮起开启正式淘汰'
                              : '点击下方你怀疑的画手卡片进行投票，平票将进入加投'),
                      style: TextStyle(fontSize: 12, color: p.text2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _TurnCountdownPill(
                seconds: game.voteSeconds,
                totalSeconds: 20,
                accent: isRunoff
                    ? p.err
                    : (isInformational ? p.info : p.warn),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Mini Canvas Reference Snapshot so voters can inspect strokes!
        _DrawingCanvasCard(
          strokes: game.strokes,
          activeStroke: const [],
          activeColor: p.primary,
          activeWidth: 4,
          canDraw: false,
          botAnim: _botStrokeAnim,
          animatingStrokeIds: const {},
          onStartStroke: (_) {},
          onUpdateStroke: (_) {},
          onEndStroke: () {},
        ),
        const SizedBox(height: 12),

        // Voter prompt header
        Row(
          children: [
            Icon(LucideIcons.vote, size: 16, color: p.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                activeVoter != null
                    ? (game.passAndPlay
                        ? '请 ${activeVoter.name} 点击指认卧底画家'
                        : '点击指认你怀疑的卧底画家')
                    : '所有存活玩家已完成投票',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Text(
              '已投 ${game.votes.length}/${game.alivePlayers.length}',
              style: JinhuanTheme.tabular(
                TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Player Avatar Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: game.players.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.48,
          ),
          itemBuilder: (context, idx) {
            final player = game.players[idx];
            final seatColor = _parseHexColor(player.colorHex);
            final isCandidate =
                player.alive && game.voteCandidates.contains(player.id);
            final votesCount = liveTallies[player.id] ?? 0;
            final strokeCount =
                game.strokes.where((s) => s.userId == player.id).length;

            return Opacity(
              opacity: isCandidate ? 1.0 : 0.45,
              child: JinhuanSurfaceCard(
                padding: const EdgeInsets.all(11),
                borderRadius: 15,
                borderColor: votesCount > 0
                    ? p.err.withValues(alpha: 0.6)
                    : seatColor.withValues(alpha: 0.4),
                onTap: (isCandidate && activeVoter != null)
                    ? () {
                        notifier.castVote(
                          player.id,
                          voterUserId: activeVoter.id,
                        );
                      }
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            JinhuanAvatar(
                              name: player.name,
                              imageUrl: player.avatar,
                              size: 36,
                            ),
                            Positioned(
                              right: -2,
                              bottom: -2,
                              child: Container(
                                width: 13,
                                height: 13,
                                decoration: BoxDecoration(
                                  color: seatColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: p.surface,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                player.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: p.text,
                                ),
                              ),
                              Text(
                                '#${player.seatNumber} · $strokeCount 笔',
                                style: JinhuanTheme.tabular(
                                  TextStyle(fontSize: 11, color: p.text3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: !player.alive
                                ? p.surface3
                                : (isCandidate
                                    ? seatColor.withValues(alpha: 0.14)
                                    : p.surface2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            !player.alive
                                ? '已出局'
                                : (isCandidate ? '点击投 TA' : '非候选'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: !player.alive
                                  ? p.text3
                                  : (isCandidate ? seatColor : p.text3),
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (votesCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: p.errSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$votesCount 票',
                              style: JinhuanTheme.tabular(
                                TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: p.err,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 5. Final Victory & True Role Reveal
  // ---------------------------------------------------------------------------
  Widget _buildFinishedPhase(BuildContext context, UndercoverPainterState game) {
    final p = context.jinhuan;
    final notifier = ref.read(undercoverPainterProvider.notifier);

    final (String headline, String subtitle, Color accent, IconData icon) =
        switch (game.winner) {
      'ordinary' => (
          '平民阵营大获全胜！',
          '所有卧底画家已被成功识破',
          p.ok,
          LucideIcons.trophy,
        ),
      'undercover' => (
          '卧底阵营逆袭获胜！',
          '神级画技完美混入平民之中',
          p.err,
          LucideIcons.drama,
        ),
      _ => (
          '本局真相已揭晓',
          '看看谁一直在浑水摸鱼画偏题吧',
          p.gold,
          LucideIcons.sparkles,
        ),
    };

    final bottomClearance =
        math.max(MediaQuery.paddingOf(context).bottom, 74.0) + 28.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(14, 12, 14, bottomClearance),
      children: [
        // Victory Hero Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accent.withValues(alpha: p.isDark ? 0.28 : 0.16),
                p.surface,
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.4),
            boxShadow: [p.cardShadow],
          ),
          child: Column(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 26, color: Colors.white),
              ),
              const SizedBox(height: 10),
              Text(
                headline,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(fontSize: 13, color: p.text2),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _WordRevealPill(
                      label: '平民词',
                      word: game.ordinaryWord,
                      accent: p.ok,
                      bg: p.okSoft,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _WordRevealPill(
                      label: '卧底词',
                      word: game.spyWord,
                      accent: p.err,
                      bg: p.errSoft,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Final 5:3 Canvas Artwork Showcase
        _DrawingCanvasCard(
          strokes: game.strokes,
          activeStroke: const [],
          activeColor: p.primary,
          activeWidth: 4,
          canDraw: false,
          botAnim: _botStrokeAnim,
          animatingStrokeIds: const {},
          onStartStroke: (_) {},
          onUpdateStroke: (_) {},
          onEndStroke: () {},
        ),
        const SizedBox(height: 14),

        const JinhuanSectionHeader(
          title: '全员身份与词语揭晓',
          icon: LucideIcons.users,
          padding: EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        ),
        ...game.players.map((pl) {
          final seatColor = _parseHexColor(pl.colorHex);
          final (Color roleColor, Color roleBg) = switch (pl.role) {
            UndercoverRole.ordinary => (p.ok, p.okSoft),
            UndercoverRole.spy => (p.err, p.errSoft),
            UndercoverRole.blank => (p.warn, p.warnSoft),
          };
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: JinhuanSurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              borderRadius: 14,
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: seatColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  JinhuanAvatar(
                    name: pl.name,
                    imageUrl: pl.avatar,
                    size: 34,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              pl.name,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: p.text,
                              ),
                            ),
                            if (!pl.alive) ...[
                              const SizedBox(width: 6),
                              Text(
                                '已出局',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: p.text3,
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          pl.word != null ? '词语：${pl.word}' : '词语：白板（无词）',
                          style: TextStyle(fontSize: 12, color: p.text2),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: roleBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      pl.roleLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: roleColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: notifier.returnToLobby,
                icon: const Icon(LucideIcons.settings2, size: 15),
                label: const Text('修改设置'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _startGame,
                icon: const Icon(LucideIcons.rotateCcw, size: 15),
                label: const Text('再来一局'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// Sub-widgets & 5:3 Normalized CustomPainter
// =============================================================================

class _SelectableModeCard extends StatelessWidget {
  const _SelectableModeCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? p.primarySoft : p.surface2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? p.primary : p.line,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 19,
              color: selected ? p.primary : p.text2,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: selected ? p.primary : p.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: p.text3),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecretWordPeekCard extends StatelessWidget {
  const _SecretWordPeekCard({
    required this.playerName,
    required this.secretWord,
    required this.round,
    required this.revealed,
    required this.passAndPlay,
    required this.onHoldStart,
    required this.onHoldEnd,
    required this.onToggleLock,
  });

  final String playerName;
  final String? secretWord;
  final int round;
  final bool revealed;
  final bool passAndPlay;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;
  final VoidCallback onToggleLock;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final wordText = secretWord ?? '白板（无词）';

    return GestureDetector(
      onTapDown: (_) => onHoldStart(),
      onTapUp: (_) => onHoldEnd(),
      onTapCancel: onHoldEnd,
      onLongPressStart: (_) => onHoldStart(),
      onLongPressEnd: (_) => onHoldEnd(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: p.isDark
              ? JinhuanColors.guessPaperDark
              : JinhuanColors.guessPaperLight,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: p.isDark
                ? JinhuanColors.guessBorderDark
                : JinhuanColors.guessBorderLight,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: p.primarySoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                revealed ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 16,
                color: p.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '$playerName 的秘密词',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.text2,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.surface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '第 $round 轮',
                          style: JinhuanTheme.tabular(
                            TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: p.text2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: revealed
                        ? Text(
                            wordText,
                            key: ValueKey('shown_$wordText'),
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: secretWord == null ? p.warn : p.primary,
                              letterSpacing: 1,
                            ),
                          )
                        : Text(
                            passAndPlay
                                ? '按住此卡片偷看秘密词（松手自动隐藏）'
                                : '已隐藏 · 按住偷看或点右侧切换',
                            key: const ValueKey('hidden'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.text3,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onToggleLock,
              tooltip: revealed ? '隐藏词语' : '常显词语',
              icon: Icon(
                revealed ? LucideIcons.lockOpen : LucideIcons.lock,
                size: 16,
                color: p.text2,
              ),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

class _TurnCountdownPill extends StatelessWidget {
  const _TurnCountdownPill({
    required this.seconds,
    required this.totalSeconds,
    required this.accent,
  });

  final int seconds;
  final int totalSeconds;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final low = seconds <= 5;
    final fg = low ? p.err : accent;
    final progress = totalSeconds > 0
        ? (seconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    return LiquidGlassCapsule(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      blurSigma: 20,
      tintColor: fg,
      tintOpacity: low ? (p.isDark ? 0.30 : 0.18) : (p.isDark ? 0.18 : 0.10),
      elevation: 0.5,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 2.2,
              color: fg,
              backgroundColor: fg.withValues(alpha: 0.18),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '${seconds}s',
            style: JinhuanTheme.tabular(
              TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VoteResultBanner extends StatelessWidget {
  const _VoteResultBanner({
    required this.result,
    required this.players,
  });

  final UndercoverVoteResult result;
  final List<UndercoverPlayer> players;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final accent = result.eliminatedUserId != null ? p.err : p.info;
    final entries = result.tallies.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: result.eliminatedUserId != null ? p.errSoft : p.infoSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accent.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                result.eliminatedUserId != null
                    ? LucideIcons.userX
                    : LucideIcons.barChart2,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.summary,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
              ),
            ],
          ),
          if (entries.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: entries.map((e) {
                final pl =
                    players.where((item) => item.id == e.key).firstOrNull;
                final dotColor = pl != null
                    ? _parseHexColor(pl.colorHex)
                    : accent;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface.withValues(alpha: p.isDark ? 0.65 : 0.9),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: dotColor.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${pl?.name ?? '玩家'} ${e.value}票',
                        style: JinhuanTheme.tabular(
                          TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.text2,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _WordRevealPill extends StatelessWidget {
  const _WordRevealPill({
    required this.label,
    required this.word,
    required this.accent,
    required this.bg,
  });

  final String label;
  final String word;
  final Color accent;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            word,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawingCanvasCard extends StatelessWidget {
  const _DrawingCanvasCard({
    required this.strokes,
    required this.activeStroke,
    required this.activeColor,
    required this.activeWidth,
    required this.canDraw,
    required this.botAnim,
    required this.animatingStrokeIds,
    required this.onStartStroke,
    required this.onUpdateStroke,
    required this.onEndStroke,
  });

  final List<DrawingStroke> strokes;
  final List<StrokePoint> activeStroke;
  final Color activeColor;
  final int activeWidth;
  final bool canDraw;
  final Animation<double> botAnim;
  final Set<String> animatingStrokeIds;
  final ValueChanged<StrokePoint> onStartStroke;
  final ValueChanged<StrokePoint> onUpdateStroke;
  final VoidCallback onEndStroke;

  StrokePoint _normalize(Offset local, Size size) {
    final x = size.width > 0 ? (local.dx / size.width).clamp(0.0, 1.0) : 0.0;
    final y = size.height > 0 ? (local.dy / size.height).clamp(0.0, 1.0) : 0.0;
    return StrokePoint(x, y);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final paperColor =
        p.isDark ? const Color(0xFFD4DDD5) : const Color(0xFFFDFDF9);

    return Container(
      decoration: BoxDecoration(
        color: paperColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: canDraw ? activeColor.withValues(alpha: 0.65) : p.line,
          width: canDraw ? 1.8 : 1.2,
        ),
        boxShadow: [p.cardShadow],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: AspectRatio(
          aspectRatio: 5 / 3,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: canDraw
                    ? (ev) => onStartStroke(_normalize(ev.localPosition, size))
                    : null,
                onPointerMove: canDraw
                    ? (ev) => onUpdateStroke(_normalize(ev.localPosition, size))
                    : null,
                onPointerUp: canDraw ? (_) => onEndStroke() : null,
                onPointerCancel: canDraw ? (_) => onEndStroke() : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: canDraw ? (_) {} : null,
                  child: AnimatedBuilder(
                    animation: botAnim,
                    builder: (context, _) {
                      return CustomPaint(
                        size: size,
                        painter: _NormalizedCanvasPainter(
                          strokes: strokes,
                          activeStroke: activeStroke,
                          activeColor: activeColor,
                          activeWidth: activeWidth,
                          animatingStrokeIds: animatingStrokeIds,
                          botProgress: botAnim.value,
                        ),
                        child: strokes.isEmpty && activeStroke.isEmpty && canDraw
                            ? Center(
                                child: IgnorePointer(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons.penTool,
                                        size: 24,
                                        color:
                                            Colors.black.withValues(alpha: 0.16),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '在 5:3 画布上画出你的线索（别画太直白哦）',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.black
                                              .withValues(alpha: 0.28),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : null,
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Renders all committed [DrawingStroke]s and the live user stroke using
/// strictly normalized `[0, 1]` coordinates scaled to any 5:3 canvas size.
class _NormalizedCanvasPainter extends CustomPainter {
  _NormalizedCanvasPainter({
    required this.strokes,
    required this.activeStroke,
    required this.activeColor,
    required this.activeWidth,
    required this.animatingStrokeIds,
    required this.botProgress,
  });

  final List<DrawingStroke> strokes;
  final List<StrokePoint> activeStroke;
  final Color activeColor;
  final int activeWidth;
  final Set<String> animatingStrokeIds;
  final double botProgress;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle sketchpad dot grid
    final dotPaint = Paint()
      ..color = const Color(0xFF172D25).withValues(alpha: 0.07)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    const cols = 15;
    const rows = 9;
    for (var r = 1; r < rows; r++) {
      for (var c = 1; c < cols; c++) {
        canvas.drawCircle(
          Offset(size.width * c / cols, size.height * r / rows),
          0.9,
          dotPaint,
        );
      }
    }

    // Scale brush width smoothly relative to a 360px logical reference width
    final widthScale = (size.width / 360.0).clamp(0.75, 1.8);

    // Draw committed strokes
    final animList = animatingStrokeIds.toList();
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      double fraction = 1.0;
      if (animatingStrokeIds.contains(stroke.id) && animList.isNotEmpty) {
        final idx = animList.indexOf(stroke.id);
        final segLen = 1.0 / animList.length;
        final segStart = idx * segLen;
        fraction = ((botProgress - segStart) / segLen).clamp(0.0, 1.0);
        if (fraction <= 0.0) continue;
      }

      _drawNormalizedPolyline(
        canvas,
        size,
        stroke.points,
        _parseHexColor(stroke.colorHex),
        stroke.width * widthScale,
        fraction,
      );
    }

    // Draw live user stroke
    if (activeStroke.isNotEmpty) {
      _drawNormalizedPolyline(
        canvas,
        size,
        activeStroke,
        activeColor,
        activeWidth * widthScale,
        1.0,
      );
    }
  }

  void _drawNormalizedPolyline(
    Canvas canvas,
    Size size,
    List<StrokePoint> points,
    Color color,
    double strokeWidth,
    double fraction,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    if (points.length == 1) {
      final pt = Offset(points.first.x * size.width, points.first.y * size.height);
      canvas.drawCircle(pt, strokeWidth / 2, paint..style = PaintingStyle.fill);
      return;
    }

    final visibleCount = math.max(
      2,
      (points.length * fraction).ceil().clamp(2, points.length),
    );
    final path = Path()
      ..moveTo(points.first.x * size.width, points.first.y * size.height);

    for (var i = 1; i < visibleCount; i++) {
      final prev = points[i - 1];
      final curr = points[i];
      final midX = ((prev.x + curr.x) * 0.5) * size.width;
      final midY = ((prev.y + curr.y) * 0.5) * size.height;
      path.quadraticBezierTo(
        prev.x * size.width,
        prev.y * size.height,
        midX,
        midY,
      );
    }
    final last = points[visibleCount - 1];
    path.lineTo(last.x * size.width, last.y * size.height);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _NormalizedCanvasPainter oldDelegate) {
    return oldDelegate.strokes != strokes ||
        oldDelegate.activeStroke.length != activeStroke.length ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.activeWidth != activeWidth ||
        oldDelegate.botProgress != botProgress;
  }
}
