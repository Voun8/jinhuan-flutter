import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../data/repositories/session_repository.dart';
import '../profile/auth_sheet.dart';
import 'draw_cards.dart';
import 'draw_data.dart';
import 'draw_market.dart';
import 'draw_reveal.dart';
import 'draw_widgets.dart';

class DrawScreen extends ConsumerWidget {
  const DrawScreen({super.key, this.cardId});

  final String? cardId;

  static Future<void> open(BuildContext context, {String? cardId}) =>
      Navigator.of(context, rootNavigator: true).push<void>(
        CupertinoPageRoute<void>(
          builder: (_) => DrawScreen(cardId: cardId),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(
      sessionProvider.select(
        (state) => state.isLoggedIn ? state.currentUser.id : null,
      ),
    );
    if (account == null) {
      final p = context.jinhuan;
      return Scaffold(
        backgroundColor: p.bg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: p.text,
          title: const Text('抽一下'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '登录后可抽卡、购买卡包和查看图鉴',
                style: TextStyle(color: p.text),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => showJinhuanAuthSheet(context),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xffa7772f),
                  foregroundColor: Colors.white,
                ),
                child: const Text('登录'),
              ),
            ],
          ),
        ),
      );
    }

    final api = ref.watch(jinhuanApiClientProvider);
    final accountKey = ValueKey((account, api));
    if (cardId case final id?) return DrawCardScreen(key: accountKey, id: id);
    return _DrawWorkspace(key: accountKey);
  }
}

enum _DrawSection {
  open('开包', LucideIcons.sparkles),
  collection('图鉴', LucideIcons.bookOpen),
  market('集市', LucideIcons.store),
  leaderboard('榜单', LucideIcons.trophy);

  const _DrawSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

typedef _DrawAttempt = ({DrawPack pack, String id, bool useFree});

class _DrawWorkspace extends ConsumerStatefulWidget {
  const _DrawWorkspace({super.key});

  @override
  ConsumerState<_DrawWorkspace> createState() => _DrawWorkspaceState();
}

class _DrawWorkspaceState extends ConsumerState<_DrawWorkspace> {
  _DrawSection _section = _DrawSection.open;
  String? _selectedPack;
  bool _busy = false;
  _DrawAttempt? _pending;

  bool _ambiguous(Object error) {
    final status = error is JinhuanApiException ? error.statusCode : null;
    return status == null || status == 408 || status >= 500;
  }

  void _refreshDraw({bool wallet = false}) {
    ref.invalidate(drawHomeProvider);
    ref.invalidate(drawMarketProvider);
    ref.invalidate(drawCollectionProvider);
    ref.invalidate(drawLeaderboardProvider);
    if (wallet) {
      unawaited(ref.read(sessionProvider.notifier).refreshWalletBalance());
    }
  }

  Future<bool> _mutate(
    Future<Object?> Function() action, {
    String? success,
  }) async {
    if (_busy || _pending != null) return false;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return false;
      _refreshDraw(wallet: true);
      if (success != null) drawMessage(context, success);
      return true;
    } on Object catch (error) {
      if (!mounted) return false;
      _refreshDraw(wallet: _ambiguous(error));
      drawMessage(
        context,
        _ambiguous(error) ? '操作结果待确认。请核对余额和背包后再试。' : drawError(error),
      );
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPack(
    DrawPack pack, {
    required bool hasFree,
    required bool havePack,
  }) async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    var attempt = _pending;
    if (attempt == null) {
      final price = pack.price;
      if (price == null || price < 0) return;
      if (price > 0) {
        final resource = hasFree
            ? '优先使用免费次数。'
            : (havePack ? '优先使用背包里的卡包。' : '');
        final confirmed = await confirmDrawSpend(
          context,
          '打开「${pack.name}」',
          resource.isEmpty
              ? '当前卡包标价 $price D 币，确认后由服务端结算。'
              : '$resource如果次数或库存已用完，服务端将按卡包标价结算（当前 $price D 币）。',
        );
        if (!confirmed || !mounted || _busy) return;
      }
      attempt = (
        pack: pack,
        id: JinhuanApiClient.newRequestId(),
        useFree: pack.isBasic,
      );
    }

    setState(() {
      _busy = true;
      _pending = attempt;
    });
    try {
      final result = await ref
          .read(jinhuanApiClientProvider)
          .openDrawPack(
            packId: attempt.pack.id,
            requestId: attempt.id,
            useFree: attempt.useFree,
          );
      if (!mounted) return;
      final cards = result.rows('cards').map(DrawCard.new).toList();
      if (cards.isEmpty) throw const FormatException('Missing opened cards');
      setState(() {
        _pending = null;
        _busy = false;
      });
      _refreshDraw(wallet: true);
      await DrawRevealDialog.open(
        context,
        cards: cards,
        title: attempt.pack.name,
      );
    } on Object catch (error) {
      if (!mounted) return;
      if (!_ambiguous(error)) {
        setState(() => _pending = null);
        _refreshDraw();
        drawMessage(context, drawError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _redeemGift() async {
    final entered = await promptDrawInputSheet(
      context,
      title: '兑换礼物码',
      hintText: '输入礼物码',
      submitLabel: '兑换',
    );
    if (entered == null || entered.isEmpty || !mounted) return;
    DrawCard? card;
    final api = ref.read(jinhuanApiClientProvider);
    final ok = await _mutate(() async {
      final data = await api.redeemDrawGift(entered);
      card = DrawCard(data.object('card'));
      return data;
    });
    if (ok && mounted && card != null && card!.id.isNotEmpty) {
      DrawCardScreen.open(context, card!.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(drawCatalogProvider);
    final home = ref.watch(drawHomeProvider);
    final player = home.value?.object('player');

    final p = context.jinhuan;
    final isDark = p.isDark;
    final pillBg = isDark ? p.surface.withValues(alpha: 0.92) : Colors.white;
    final pillBorder = isDark ? p.line : Colors.transparent;
    final pillInk = isDark ? p.text : const Color(0xff3a3140);
    final titleInk = isDark ? p.text : const Color(0xff221b25);

    return PopScope<void>(
      canPop: !_busy,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: isDark ? p.bg : const Color(0xffefeee9)),
          IgnorePointer(child: _DrawDeskBackdrop(isDark: isDark)),
          Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                    child: Column(
                      children: [
                        // Minimal top navigation pill bar (`dr-pill-back` + section label)
                        Row(
                          children: [
                            GestureDetector(
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).maybePop(),
                              child: Container(
                                height: 34,
                                padding: const EdgeInsets.fromLTRB(
                                  9,
                                  0,
                                  13,
                                  0,
                                ),
                                decoration: BoxDecoration(
                                  color: pillBg,
                                  borderRadius: BorderRadius.circular(17),
                                  border: Border.all(color: pillBorder),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isDark ? 0.34 : 0.09,
                                      ),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.chevronLeft,
                                      size: 16,
                                      color: pillInk,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '返回',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: pillInk,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (_section != _DrawSection.open)
                              Text(
                                '抽一下 · ${_section.label}',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: titleInk,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            const Spacer(),
                            GestureDetector(
                              onTap: _busy || _pending != null
                                  ? null
                                  : _redeemGift,
                              child: Container(
                                height: 34,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: pillBg,
                                  borderRadius: BorderRadius.circular(17),
                                  border: Border.all(color: pillBorder),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isDark ? 0.34 : 0.09,
                                      ),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.gift,
                                      size: 14,
                                      color: isDark
                                          ? p.gold
                                          : const Color(0xffa7772f),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '礼物码',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: pillInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),

                        if (_busy)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: LinearProgressIndicator(
                              minHeight: 2,
                              color: isDark ? p.gold : const Color(0xffa7772f),
                              backgroundColor: Colors.transparent,
                            ),
                          ),

                        // Main Stage / Panel Content (`.dr-center`)
                        Expanded(
                          child: switch (_section) {
                            _DrawSection.open => DrawRemote(
                              value: catalog,
                              retry: () =>
                                  ref.invalidate(drawCatalogProvider),
                              builder: (data) => DrawRemote(
                                value: home,
                                retry: () => ref.invalidate(drawHomeProvider),
                                builder: (homeData) =>
                                    _buildHomeStage(context, data, homeData),
                              ),
                            ),
                            _DrawSection.market => DrawMarketTab(
                              busy: _busy || _pending != null,
                              mutate: _mutate,
                            ),
                            _DrawSection.collection => DrawRemote(
                              value: catalog,
                              retry: () =>
                                  ref.invalidate(drawCatalogProvider),
                              builder: (data) =>
                                  DrawCollectionTab(catalog: data),
                            ),
                            _DrawSection.leaderboard =>
                              const DrawLeaderboardTab(),
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            bottomNavigationBar: Builder(
              builder: (context) {
                final bottomInset = MediaQuery.paddingOf(context).bottom;
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    0,
                    12,
                    bottomInset > 0 ? 18 : 8,
                  ),
                  child: _buildBottomDock(context, player, home.value),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeStage(
    BuildContext context,
    DrawJson catalog,
    DrawJson home,
  ) {
    final p = context.jinhuan;
    final isDark = p.isDark;
    final titleInk = isDark ? p.text : const Color(0xff221b25);
    final mutedInk = isDark ? p.text2 : const Color(0xff7b7384);
    final emptySlotColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0x1f221b25);
    final player = home.object('player');
    final inventory = home.object('inventory');
    final packs = [
      ...catalog.rows('packs').map(DrawPack.new),
      ...catalog.rows('custom_packs').map(DrawPack.new),
    ];
    if (packs.isEmpty) {
      return Center(
        child: Text(
          '暂无可开的卡包',
          style: TextStyle(color: titleInk),
        ),
      );
    }

    final pack =
        _pending?.pack ??
        packs.where((p) => p.id == _selectedPack).firstOrNull ??
        packs.first;
    final selectedIndex = packs.indexWhere((p) => p.id == pack.id).clamp(
      0,
      packs.length - 1,
    );
    final level = player.number('level');
    final exp = player.number('exp');
    final nextExp = player.number('next_exp');
    final filledSegs = nextExp > 0
        ? ((exp / nextExp) * 10).round().clamp(0, 10)
        : 10;
    final freePacks = player.number('free_packs');
    final balance = player.number('balance');
    final useFree = pack.isBasic && freePacks > 0;
    final owned = inventory.number(pack.id);
    final price = pack.price;
    final openLabel = _pending != null
        ? '重试开包'
        : useFree
        ? '免费开包'
        : owned > 0
        ? '打开背包卡包'
        : '开包 · ${price ?? '—'} D 币';
    final available =
        _pending != null ||
        (price != null &&
            price >= 0 &&
            (useFree || owned > 0 || balance >= price));
    final levels = drawInts(player['claimable_milestones']);
    final api = ref.read(jinhuanApiClientProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compactHeight = constraints.maxHeight < 520;
        final stageHeight = (constraints.maxHeight * (compactHeight ? 0.44 : 0.48))
            .clamp(188.0, 330.0);

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // 1. Hero Title + Subtitle + Gold Diamond Rule (`.dr-hero`)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [
                              Color(0xff9a6a22),
                              Color(0xffd9a94e),
                              Color(0xffb98432),
                              Color(0xff8a5a1c),
                            ],
                            stops: [0.0, 0.40, 0.65, 1.0],
                          ).createShader(bounds),
                          child: Text(
                            '抽',
                            style: TextStyle(
                              fontSize: compactHeight ? 32 : 40,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.05,
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '一下',
                          style: TextStyle(
                            fontSize: compactHeight ? 32 : 40,
                            fontWeight: FontWeight.w900,
                            color: titleInk,
                            letterSpacing: 1.5,
                            height: 1.05,
                          ),
                        ),
                      ],
                    ),
                    if (!compactHeight) ...[
                      const SizedBox(height: 4),
                      Text(
                        '从尽欢群友、历史名人与二次元宇宙中抽一张',
                        style: TextStyle(
                          fontSize: 11.5,
                          letterSpacing: 2.0,
                          color: mutedInk,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 48,
                            height: 1,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  Color(0xbba7772f),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Transform.rotate(
                            angle: math.pi / 4,
                            child: Container(
                              width: 5,
                              height: 5,
                              color: const Color(0xbba7772f),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 48,
                            height: 1,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Color(0xbba7772f),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    // 2. Level 10-Segment Progress Bar + Enamel Chest (`.dr-level-row`)
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 290),
                      child: Row(
                        children: [
                          Text(
                            'LV $level',
                            style: JinhuanTheme.tabular(
                              TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: titleInk,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Row(
                              children: [
                                for (var i = 0; i < 10; i++) ...[
                                  Expanded(
                                    child: Container(
                                      height: 9,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(3),
                                        gradient: i < filledSegs
                                            ? const LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                colors: [
                                                  Color(0xff8fe07a),
                                                  Color(0xff35b04f),
                                                ],
                                              )
                                            : null,
                                        color: i < filledSegs
                                            ? null
                                            : emptySlotColor,
                                        boxShadow: i < filledSegs
                                            ? const [
                                                BoxShadow(
                                                  color: Color(0x665fd06a),
                                                  blurRadius: 4,
                                                ),
                                              ]
                                            : null,
                                      ),
                                    ),
                                  ),
                                  if (i < 9) const SizedBox(width: 2.5),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: levels.isEmpty || _busy || _pending != null
                                ? null
                                : () => _mutate(
                                    () => api.claimDrawMilestone(levels.first),
                                    success: '已领取 Lv ${levels.first} 里程碑宝箱！',
                                  ),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 28,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    gradient: levels.isNotEmpty
                                        ? const LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Color(0xfff6d470),
                                              Color(0xffb77a12),
                                            ],
                                          )
                                        : null,
                                    color: levels.isEmpty
                                        ? emptySlotColor
                                        : null,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: levels.isNotEmpty
                                          ? const Color(0xff8a5a1c)
                                          : (isDark
                                                ? Colors.white.withValues(
                                                    alpha: 0.18,
                                                  )
                                                : const Color(0x33221b25)),
                                    ),
                                  ),
                                  child: Icon(
                                    LucideIcons.packageOpen,
                                    size: 15,
                                    color: levels.isNotEmpty
                                        ? const Color(0xff3a2500)
                                        : (isDark
                                              ? p.text2
                                              : const Color(0xff8d8678)),
                                  ),
                                ),
                                if (levels.isNotEmpty)
                                  Positioned(
                                    right: -5,
                                    top: -5,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4.5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xffff3b30),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 1.4,
                                        ),
                                      ),
                                      child: Text(
                                        '${levels.length}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // 3. Center 3D Foil Pack Stage (`.dr-stage`)
                SizedBox(
                  height: stageHeight,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween(begin: 0.92, end: 1.0).animate(
                            CurvedAnimation(
                              parent: anim,
                              curve: Curves.easeOutCubic,
                            ),
                          ),
                          child: child,
                        ),
                      ),
                      child: DrawPackCover(
                        key: ValueKey(pack.id),
                        pack: pack,
                        onTap: _busy || !available
                            ? null
                            : () => _openPack(
                                pack,
                                hasFree: useFree,
                                havePack: owned > 0,
                              ),
                      ),
                    ),
                  ),
                ),

                // 4. Recessed Pack Tray (`.dr-tray-shell`)
                Container(
                  constraints: const BoxConstraints(maxWidth: 460),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? const [Color(0xff131c17), Color(0xff1b2721)]
                          : const [Color(0xffe0d8c8), Color(0xffefe9de)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark
                          ? const Color(0x40d9b46a)
                          : const Color(0xffd4c8b2),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.35)
                            : Colors.white,
                        blurRadius: isDark ? 12 : 0,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (idx, item) in packs.indexed) ...[
                          if (idx > 0) const SizedBox(width: 10),
                          _TrayPackButton(
                            pack: item,
                            index: idx,
                            selected: item.id == pack.id,
                            ownedCount: inventory.number(item.id),
                            freeAvailable: item.isBasic && freePacks > 0,
                            onTap: _busy || _pending != null
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    if (item.id == pack.id && available) {
                                      _openPack(
                                        pack,
                                        hasFree: useFree,
                                        havePack: owned > 0,
                                      );
                                    } else {
                                      setState(() => _selectedPack = item.id);
                                    }
                                  },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 5. Hint + Deep Plum-Gold Action Pill Button + Dots (`.dr-home-caption` + `.dr-home-verb-btn`)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!compactHeight)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          _pending != null
                              ? (_busy
                                    ? '正在打开卡包…'
                                    : '开包结果待确认，点「重试开包」恢复本次结果。')
                              : (!available && price != null && price >= 0
                                    ? 'D 币余额不足'
                                    : '${pack.name} · 右滑顶部封口或点击开包'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: !available && _pending == null
                                ? p.err
                                : mutedInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    _PlumGoldVerbButton(
                      label: openLabel,
                      isJinhuanTheme: pack.json.text('theme') == 'jinhuan',
                      onPressed: _busy || !available
                          ? null
                          : () => _openPack(
                              pack,
                              hasFree: useFree,
                              havePack: owned > 0,
                            ),
                    ),
                    if (packs.length > 1) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < packs.length; i++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              margin: const EdgeInsets.symmetric(
                                horizontal: 2.5,
                              ),
                              width: i == selectedIndex ? 18 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: i == selectedIndex
                                    ? (isDark
                                          ? p.gold
                                          : const Color(0xffa7772f))
                                    : (isDark
                                          ? Colors.white.withValues(alpha: 0.22)
                                          : const Color(0x26221b25)),
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Fixed Bottom Deep Plum-Gold Capsule Dock (`.dr-dock`) + Subbar (`.dr-subbar`).
  Widget _buildBottomDock(
    BuildContext context,
    DrawJson? player,
    DrawJson? home,
  ) {
    final p = context.jinhuan;
    final isDark = p.isDark;
    final subLabelColor = isDark ? p.text2 : const Color(0xff7b7384);
    final subValColor = isDark ? p.gold : const Color(0xff8a5a1c);
    final balance = player?.number('balance') ?? 0;
    final freePacks = player?.number('free_packs') ?? 0;
    final nextRefill = player?.number('next_refill_in') ?? 0;

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xff352c4e), Color(0xff1c1630)],
                ),
                border: Border.all(color: const Color(0x52d9b46a)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x441c1630),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    for (final (idx, sec) in _DrawSection.values.indexed) ...[
                      if (idx > 0)
                        Container(
                          width: 1,
                          height: 22,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Color(0x70d9b46a),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (!_busy && _section != sec) {
                              HapticFeedback.selectionClick();
                              setState(() => _section = sec);
                            }
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            margin: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: _section == sec
                                  ? const Color(0x18ffffff)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                              border: _section == sec
                                  ? Border.all(color: const Color(0x55d9b46a))
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  sec.icon,
                                  size: 16,
                                  color: _section == sec
                                      ? const Color(0xffffd68a)
                                      : const Color(0xffe6c27a),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  sec.label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                    color: _section == sec
                                        ? const Color(0xffffe9a6)
                                        : const Color(0xfff3ead6),
                                  ),
                                ),
                              ],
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
          if (player != null) ...[
            const SizedBox(height: 5),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 2,
              children: [
                Text.rich(
                  TextSpan(
                    text: '余额 ',
                    style: TextStyle(
                      fontSize: 11,
                      color: subLabelColor,
                    ),
                    children: [
                      TextSpan(
                        text: '$balance D 币',
                        style: TextStyle(
                          color: subValColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Text.rich(
                  TextSpan(
                    text: '免费包 ',
                    style: TextStyle(
                      fontSize: 11,
                      color: subLabelColor,
                    ),
                    children: [
                      TextSpan(
                        text: '$freePacks',
                        style: TextStyle(
                          color: subValColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                if (nextRefill > 0 && home != null)
                  DrawCountdown(
                    key: ObjectKey(home),
                    seconds: nextRefill,
                    label: '免费恢复',
                    onEnd: () => ref.invalidate(drawHomeProvider),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TrayPackButton extends StatelessWidget {
  const _TrayPackButton({
    required this.pack,
    required this.index,
    required this.selected,
    required this.ownedCount,
    required this.freeAvailable,
    required this.onTap,
  });

  final DrawPack pack;
  final int index;
  final bool selected;
  final int ownedCount;
  final bool freeAvailable;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tilt = selected ? 0.0 : (index.isEven ? -0.042 : 0.042);
    final badgeText = ownedCount > 0
        ? '×$ownedCount'
        : freeAvailable
        ? '免费'
        : '${pack.price ?? ''}';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            transform: Matrix4.identity()
              ..translateByDouble(0.0, selected ? -5.0 : 0.0, 0.0, 1.0)
              ..rotateZ(tilt)
              ..scaleByDouble(
                selected ? 1.06 : 1.0,
                selected ? 1.06 : 1.0,
                1.0,
                1.0,
              ),
            transformAlignment: Alignment.center,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                DrawMiniPackArt(pack: pack),
                if (badgeText.isNotEmpty)
                  Positioned(
                    top: -2,
                    right: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: ownedCount > 0 || freeAvailable
                              ? const [Color(0xff2d6b56), Color(0xff183e31)]
                              : const [Color(0xff3b3354), Color(0xff1d1830)],
                        ),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .35),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: selected ? 22 : 0,
            height: 3,
            decoration: BoxDecoration(
              color: const Color(0xffa7772f),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}

/// Web `.dr-home-verb-btn` deep plum / pine capsule button with gold inner rim.
class _PlumGoldVerbButton extends StatelessWidget {
  const _PlumGoldVerbButton({
    required this.label,
    required this.isJinhuanTheme,
    required this.onPressed,
  });

  final String label;
  final bool isJinhuanTheme;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: RadialGradient(
            center: const Alignment(0, -1.2),
            radius: 1.8,
            colors: isJinhuanTheme
                ? const [
                    Color(0xff2d6b56),
                    Color(0xff1d4a3b),
                    Color(0xff10241d),
                  ]
                : const [
                    Color(0xff4a4166),
                    Color(0xff2a2340),
                    Color(0xff17121f),
                  ],
            stops: const [0.0, 0.48, 1.0],
          ),
          border: Border.all(color: const Color(0x88d9b97a), width: 1.1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x441d1426),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: const Color(0xfff8f1e1),
            disabledForegroundColor: const Color(0xfff8f1e1),
            shadowColor: Colors.transparent,
            minimumSize: const Size(188, 44),
            padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.2,
            ),
          ),
        ),
      ),
    );
  }
}

/// Drafting-desk radial gradient + masked 36px grid adapting to Light & Dark mode.
class _DrawDeskBackdrop extends StatelessWidget {
  const _DrawDeskBackdrop({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DrawDeskGridPainter(isDark: isDark),
    );
  }
}

class _DrawDeskGridPainter extends CustomPainter {
  const _DrawDeskGridPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.85),
          radius: 1.35,
          colors: isDark
              ? const [Color(0xff1a2821), Color(0xff111a15), Color(0xff090e0c)]
              : const [Color(0xffffffff), Color(0xfff5f4f0), Color(0xffe3e1da)],
          stops: const [0.0, 0.44, 1.0],
        ).createShader(rect),
    );

    final cx = size.width * 0.5;
    final cy = size.height * 0.42;
    final maxDist = math.max(size.width, size.height) * 0.62;
    const step = 36.0;
    final paint = Paint()..strokeWidth = 1;
    final lineBase = isDark
        ? const Color(0xffd9b97a)
        : const Color(0xff221b25);
    final alphaFactor = isDark ? 0.06 : 0.048;

    for (double x = 0; x < size.width; x += step) {
      final fade = (1 - ((x - cx).abs() / maxDist)).clamp(0.0, 1.0);
      if (fade <= 0.05) continue;
      paint.color = lineBase.withValues(alpha: alphaFactor * fade);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      final fade = (1 - ((y - cy).abs() / maxDist)).clamp(0.0, 1.0);
      if (fade <= 0.05) continue;
      paint.color = lineBase.withValues(alpha: alphaFactor * fade);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_DrawDeskGridPainter old) => old.isDark != isDark;
}
