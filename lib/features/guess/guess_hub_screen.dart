import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/liquid_glass.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/repositories/guess_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../profile/auth_sheet.dart';
import 'ordinary_guess_view.dart';
import 'undercover_painter_view.dart';

class GuessHubScreen extends ConsumerStatefulWidget {
  const GuessHubScreen({super.key});

  @override
  ConsumerState<GuessHubScreen> createState() => _GuessHubScreenState();
}

class _GuessHubScreenState extends ConsumerState<GuessHubScreen> {
  int _modeIndex = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 16, 10),
              child: Row(
                children: [
                  if (Navigator.of(context).canPop()) ...[
                    LiquidGlassCapsule(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      isInteractive: true,
                      onTap: () => Navigator.of(context).pop(),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.chevron_left,
                            size: 15,
                            color: p.text,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '返回',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: p.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    '猜词',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: p.text,
                    ),
                  ),
                  const Spacer(),
                  if (session.isLoggedIn)
                    LiquidGlassIconButton(
                      icon: CupertinoIcons.refresh,
                      size: 36,
                      iconSize: 17,
                      onPressed: () => ref
                          .read(ordinaryGuessProvider.notifier)
                          .refreshLiveRoom(),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: LiquidGlassSegmentedControl<int>(
                selected: _modeIndex,
                onChanged: (v) => setState(() => _modeIndex = v),
                segments: const [
                  LiquidGlassSegment(value: 0, label: '实时猜词'),
                  LiquidGlassSegment(value: 1, label: '卧底画板'),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _modeIndex,
                children: [
                  if (!session.isLoggedIn)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.sparkles,
                              size: 46,
                              color: p.text3,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '登录后参与实时猜词',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: p.text,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '同步 52dmeme.com 主群实时猜词题目与奖池',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 14, color: p.text2),
                            ),
                            const SizedBox(height: 20),
                            CupertinoButton.filled(
                              borderRadius: BorderRadius.circular(999),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                                vertical: 12,
                              ),
                              onPressed: () => showJinhuanAuthSheet(context),
                              child: const Text('账号密码登录'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    const OrdinaryGuessView(),
                  UndercoverPainterView(isActive: _modeIndex == 1),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
