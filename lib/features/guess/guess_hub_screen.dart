import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../data/repositories/guess_repository.dart';
import '../../data/repositories/session_repository.dart';
import 'ordinary_guess_view.dart';
import 'undercover_painter_view.dart';

enum _GuessHubMode { ordinary, undercover }

/// Main entry screen for the Jinhuan (尽欢) Guess & Undercover Painter hub.
class GuessHubScreen extends ConsumerStatefulWidget {
  const GuessHubScreen({super.key});

  @override
  ConsumerState<GuessHubScreen> createState() => _GuessHubScreenState();
}

class _GuessHubScreenState extends ConsumerState<GuessHubScreen> {
  _GuessHubMode _mode = _GuessHubMode.ordinary;

  String _formatCoins(int coins) {
    final str = coins.toString();
    final buf = StringBuffer();
    for (var i = 0; i < str.length; i++) {
      final posFromEnd = str.length - i;
      buf.write(str[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buf.write(',');
      }
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final room = ref.watch(ordinaryGuessProvider);
    final user = ref.watch(sessionProvider).currentUser;

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _HubTopBar(
              mode: _mode,
              onlineCount: room.onlineCount,
              coinsFormatted: _formatCoins(user.coins),
              onModeChanged: (next) {
                if (next == _mode) return;
                setState(() => _mode = next);
              },
            ),
            Expanded(
              child: IndexedStack(
                index: _mode == _GuessHubMode.ordinary ? 0 : 1,
                children: [
                  const OrdinaryGuessView(),
                  UndercoverPainterView(
                    isActive: _mode == _GuessHubMode.undercover,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HubTopBar extends StatelessWidget {
  const _HubTopBar({
    required this.mode,
    required this.onlineCount,
    required this.coinsFormatted,
    required this.onModeChanged,
  });

  final _GuessHubMode mode;
  final int onlineCount;
  final String coinsFormatted;
  final ValueChanged<_GuessHubMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: p.bg,
        border: Border(bottom: BorderSide(color: p.line.withValues(alpha: 0.7))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      p.primary,
                      p.isDark
                          ? JinhuanColors.guessPrimaryDark
                          : JinhuanColors.guessPrimaryLight,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: [
                    BoxShadow(
                      color: p.primary.withValues(alpha: 0.24),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  mode == _GuessHubMode.ordinary
                      ? LucideIcons.sparkles
                      : LucideIcons.palette,
                  size: 18,
                  color: p.primaryInk,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '猜词大厅',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      mode == _GuessHubMode.ordinary
                          ? '语义热力猜词 · 是非问答'
                          : '5:3 共画推理 · 揪出卧底画家',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(color: p.text3),
                    ),
                  ],
                ),
              ),
              _OnlinePresencePill(count: onlineCount),
              const SizedBox(width: 8),
              _CoinBalanceBadge(formattedCoins: coinsFormatted),
            ],
          ),
          const SizedBox(height: 11),
          _ModeSegmentedPills(mode: mode, onChanged: onModeChanged),
        ],
      ),
    );
  }
}

class _OnlinePresencePill extends StatefulWidget {
  const _OnlinePresencePill({required this.count});

  final int count;

  @override
  State<_OnlinePresencePill> createState() => _OnlinePresencePillState();
}

class _OnlinePresencePillState extends State<_OnlinePresencePill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: p.okSoft,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
        border: Border.all(color: p.ok.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) {
              return Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: p.ok,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: p.ok.withValues(alpha: 0.25 + _pulse.value * 0.45),
                      blurRadius: 4 + _pulse.value * 4,
                      spreadRadius: _pulse.value * 1.4,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 5),
          Text(
            '${widget.count} 在线',
            style: JinhuanTheme.tabular(
              TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: p.ok,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoinBalanceBadge extends StatelessWidget {
  const _CoinBalanceBadge({required this.formattedCoins});

  final String formattedCoins;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: p.goldSoft,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
        border: Border.all(color: p.gold.withValues(alpha: 0.38)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.coins, size: 13.5, color: p.gold),
          const SizedBox(width: 4),
          Text(
            formattedCoins,
            style: JinhuanTheme.tabular(
              TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: p.gold,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(width: 2),
          Text(
            'D币',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: p.gold.withValues(alpha: 0.85),
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeSegmentedPills extends StatelessWidget {
  const _ModeSegmentedPills({
    required this.mode,
    required this.onChanged,
  });

  final _GuessHubMode mode;
  final ValueChanged<_GuessHubMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
        border: Border.all(color: p.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModePillButton(
              selected: mode == _GuessHubMode.ordinary,
              icon: LucideIcons.flame,
              label: '普通猜词',
              tag: '热力匹配',
              onTap: () => onChanged(_GuessHubMode.ordinary),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ModePillButton(
              selected: mode == _GuessHubMode.undercover,
              icon: LucideIcons.brush,
              label: '卧底画家',
              tag: '共画推理',
              onTap: () => onChanged(_GuessHubMode.undercover),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModePillButton extends StatelessWidget {
  const _ModePillButton({
    required this.selected,
    required this.icon,
    required this.label,
    required this.tag,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final String tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? p.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: p.primary.withValues(alpha: 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? p.primaryInk : p.text2,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? p.primaryInk : p.text2,
                height: 1.1,
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: selected
                    ? p.primaryInk.withValues(alpha: 0.16)
                    : p.surface.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                tag,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: selected ? p.primaryInk : p.text3,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
