import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/bottles_model.dart';
import '../../data/repositories/session_repository.dart';
import 'bottle_compose_screen.dart';
import 'bottle_detail_screen.dart';
import 'bottle_widgets.dart';
import 'bottles_controller.dart';

/// 漂流瓶主页面（纯原生实现，路由 `/bottles`）。
class BottlesScreen extends ConsumerStatefulWidget {
  const BottlesScreen({super.key});

  @override
  ConsumerState<BottlesScreen> createState() => _BottlesScreenState();
}

class _BottlesScreenState extends ConsumerState<BottlesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  static const _mineTabs = <(String key, String label)>[
    ('thrown', '我扔的'),
    ('kept', '我留的'),
    ('replied', '我回的'),
    ('drawn', '今天捞的'),
    ('liked', '我喜欢的'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && _tabController.index == 1) {
        final st = ref.read(bottlesProvider);
        if (!st.mineItems.containsKey(st.mineTab)) {
          ref.read(bottlesProvider.notifier).loadMineTab(st.mineTab, refresh: true);
        }
      }
    });
    Future<void>.microtask(() => ref.read(bottlesProvider.notifier).loadHome());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _handleDraw() async {
    final notifier = ref.read(bottlesProvider.notifier);
    final home = ref.read(bottlesProvider).home;
    int? price = home?.drawPrice;
    if (price == null && home != null) {
      _showToast('今天的捞瓶子次数已用完，明天再来吧');
      return;
    }
    if (price != null && price > 0) {
      final ok = await _confirmPaidDraw(price);
      if (!ok) return;
    }
    try {
      final bottle = await notifier.drawOne(confirmedPrice: price);
      if (!mounted) return;
      if (bottle == null) {
        _showToast('海里暂时没有符合条件的新瓶子了，换个心情试试吧');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BottleDetailScreen(
            bottleId: bottle.id,
            initialBottle: bottle,
            justDrawn: true,
          ),
        ),
      );
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('捞瓶子失败：$e');
    }
  }

  Future<bool> _confirmPaidDraw(int price) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认付费捞瓶子'),
        content: Text('今日免费捞瓶子次数已用完，本次需要支付 $price D币。确定继续吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('支付 $price D币'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _openCompose() async {
    final thrown = await Navigator.of(context).push<BottleItem>(
      MaterialPageRoute<BottleItem>(builder: (_) => const BottleComposeScreen()),
    );
    if (thrown != null && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              BottleDetailScreen(bottleId: thrown.id, initialBottle: thrown),
        ),
      );
    }
  }

  Future<void> _openDetail(BottleItem bottle) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            BottleDetailScreen(bottleId: bottle.id, initialBottle: bottle),
      ),
    );
  }

  Future<void> _toggleReaction(
    BottleItem bottle,
    String action,
    bool current,
  ) async {
    try {
      final updated = await ref
          .read(jinhuanApiClientProvider)
          .toggleBottleReaction(id: bottle.id, action: action, on: !current);
      ref.read(bottlesProvider.notifier).updateBottleInLists(updated);
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bottlesProvider);
    final session = ref.watch(sessionProvider);
    final newbieLocked = state.isNewbieLocked || session.currentUser.newbie;

    return Scaffold(
      appBar: AppBar(
        title: const Text('漂流瓶'),
        actions: [
          if (!newbieLocked)
            IconButton(
              onPressed: _openCompose,
              icon: const Icon(LucideIcons.penLine, size: 20),
              tooltip: '扔一个',
            ),
        ],
        bottom: newbieLocked
            ? null
            : TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: '海边捞瓶'),
                  Tab(text: '我的瓶子'),
                ],
              ),
      ),
      body: newbieLocked
          ? NewbieGateNotice(
              moduleName: '漂流瓶',
              serverMessage: state.errorMessage,
              onRetry: () => ref.read(bottlesProvider.notifier).loadHome(),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildSeaTab(context, state),
                _buildMineTab(context, state),
              ],
            ),
    );
  }

  Widget _buildSeaTab(BuildContext context, BottlesState state) {
    final p = context.jinhuan;
    final home = state.home;

    if (state.isLoadingHome && home == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.errorMessage != null && home == null) {
      return JinhuanEmptyState(
        title: '漂流瓶暂时打不开',
        subtitle: state.errorMessage,
        icon: LucideIcons.waves,
        actionLabel: '重试',
        onAction: () => ref.read(bottlesProvider.notifier).loadHome(),
      );
    }

    final moods =
        home?.moods ?? const ['平静', '开心', '想念', '难过', '迷茫', '期待', '疲惫', '感悟'];
    final drawPrice = home?.drawPrice ?? 0;

    return RefreshIndicator(
      onRefresh: () => ref.read(bottlesProvider.notifier).loadHome(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          LiquidGlassSurface(
            borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: p.primarySoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(LucideIcons.waves, color: p.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '海面有风，捞一封陌生来信',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          if (home != null)
                            Text(
                              '今日免费捞 ${home.drawLeft} 次 · 免费扔 ${home.throwLeft} 次 · 余额 ${home.balance} D币',
                              style: TextStyle(fontSize: 12, color: p.text2),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '按心情筛选',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.text3,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    JinhuanTagChip(
                      label: '随便',
                      compact: true,
                      selected: state.selectedMood.isEmpty,
                      onTap: () =>
                          ref.read(bottlesProvider.notifier).selectMood(''),
                    ),
                    for (final m in moods)
                      JinhuanTagChip(
                        label: m,
                        compact: true,
                        selected: state.selectedMood == m,
                        onTap: () =>
                            ref.read(bottlesProvider.notifier).selectMood(m),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: state.isDrawing ? null : _handleDraw,
                        icon: state.isDrawing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(LucideIcons.anchor, size: 17),
                        label: Text(
                          state.isDrawing
                              ? '正在打捞…'
                              : (drawPrice > 0
                                    ? '捞一个 ($drawPrice D币)'
                                    : '捞一个'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _openCompose,
                      icon: const Icon(LucideIcons.send, size: 16),
                      label: const Text('扔一个'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          JinhuanSectionHeader(
            title: '今日已捞',
            subtitle: '今天捞到的瓶子会暂时留在这里',
            padding: const EdgeInsets.symmetric(vertical: 6),
          ),
          if (state.drawnToday.isEmpty)
            const JinhuanEmptyState(
              compact: true,
              title: '今天还没有捞到瓶子',
              subtitle: '有人把心里的话装进了瓶子，点上面「捞一个」看看吧。',
              icon: LucideIcons.mailOpen,
            )
          else
            for (final bottle in state.drawnToday) ...[
              BottleCard(
                bottle: bottle,
                onTap: () => _openDetail(bottle),
                onToggleLike: () =>
                    _toggleReaction(bottle, 'like', bottle.liked),
                onTogglePoop: () =>
                    _toggleReaction(bottle, 'poop', bottle.pooped),
                onToggleKeep: () =>
                    _toggleReaction(bottle, 'keep', bottle.kept),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }

  Widget _buildMineTab(BuildContext context, BottlesState state) {
    final items = state.currentMineItems;
    final hasMore = state.currentMineCursor != null;

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              for (final (key, label) in _mineTabs) ...[
                JinhuanTagChip(
                  label: label,
                  selected: state.mineTab == key,
                  onTap: () =>
                      ref.read(bottlesProvider.notifier).selectMineTab(key),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref
                .read(bottlesProvider.notifier)
                .loadMineTab(state.mineTab, refresh: true),
            child: state.isLoadingMine && items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                ? ListView(
                    children: [
                      JinhuanEmptyState(
                        title: '这个列表还是空的',
                        subtitle: '去海边捞一捞，或者扔出一个新瓶子吧。',
                        icon: LucideIcons.inbox,
                        actionLabel: '扔一个瓶子',
                        onAction: _openCompose,
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                    itemCount: items.length + (hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      if (index == items.length) {
                        return Center(
                          child: OutlinedButton(
                            onPressed: state.isLoadingMine
                                ? null
                                : () => ref
                                      .read(bottlesProvider.notifier)
                                      .loadMineTab(state.mineTab),
                            child: Text(
                              state.isLoadingMine ? '加载中…' : '加载更早的瓶子',
                            ),
                          ),
                        );
                      }
                      final bottle = items[index];
                      return BottleCard(
                        bottle: bottle,
                        onTap: () => _openDetail(bottle),
                        onToggleLike: () =>
                            _toggleReaction(bottle, 'like', bottle.liked),
                        onTogglePoop: () =>
                            _toggleReaction(bottle, 'poop', bottle.pooped),
                        onToggleKeep: () =>
                            _toggleReaction(bottle, 'keep', bottle.kept),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
