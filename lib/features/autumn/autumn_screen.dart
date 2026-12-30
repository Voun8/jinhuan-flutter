import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/autumn_model.dart';
import '../../data/repositories/session_repository.dart';
import '../bottles/bottle_widgets.dart';
import 'autumn_controller.dart';
import 'autumn_leap_screen.dart';

/// 死如秋叶主页面（纯原生实现，路由 `/autumn`）。
///
/// 无 `autumn_access` 或服务端返回 403 时展示访问门槛说明页；
/// 有权限时呈现「好久不见」（缅怀墙、点亮想念与 D 币送礼）、「跃进」（经验/资源帖）与「标签图片」（关联图集）。
class AutumnScreen extends ConsumerStatefulWidget {
  const AutumnScreen({super.key});

  @override
  ConsumerState<AutumnScreen> createState() => _AutumnScreenState();
}

class _AutumnScreenState extends ConsumerState<AutumnScreen>
    with TickerProviderStateMixin {
  TabController? _tabController;
  List<String> _tabKeys = const [];
  final Set<int> _revealedTaggedIds = {};

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      final user = ref.read(sessionProvider).currentUser;
      // 即使本地缓存暂未同步 autumnAccess，也以服务端 `/api/autumn/home` 为准实时探测一次。
      if (user.id > 0) {
        ref.read(autumnProvider.notifier).loadHome();
      }
    });
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  void _syncTabController(AutumnState state) {
    final keys = state.home?.boards.map((e) => e.$1).toList() ?? const <String>[];
    if (keys.isEmpty || keys.length == _tabKeys.length &&
        _tabKeys.asMap().entries.every((e) => e.value == keys[e.key])) {
      return;
    }
    final oldKey = _tabController == null || _tabKeys.isEmpty
        ? null
        : _tabKeys[_tabController!.index.clamp(0, _tabKeys.length - 1)];
    _tabController?.dispose();
    _tabKeys = keys;
    var index = oldKey == null ? 0 : _tabKeys.indexOf(oldKey);
    if (index < 0) index = 0;
    _tabController = TabController(length: _tabKeys.length, vsync: this, initialIndex: index);
    _tabController!.addListener(() {
      if (_tabController!.indexIsChanging || _tabController!.index >= _tabKeys.length) return;
      final key = _tabKeys[_tabController!.index];
      final notifier = ref.read(autumnProvider.notifier);
      if (key == 'miss') {
        notifier.loadMissWall();
      } else if (key == 'tagged') {
        notifier.ensureTaggedLoaded();
      } else {
        notifier.ensureBoardLoaded(key);
      }
    });
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPersonSheet(
    AutumnMissPerson person,
    List<AutumnGiftOption> gifts,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final p = ctx.jinhuan;
            final wall = sheetRef.watch(autumnProvider).missWall;
            final current = wall?.people.firstWhere(
              (e) => e.id == person.id,
              orElse: () => person,
            ) ?? person;
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      BottleAvatar(
                        avatarUrl: current.avatar,
                        fallbackText: current.name,
                        size: 56,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              current.name,
                              style: Theme.of(ctx).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${current.joined} 来到尽欢 · 一起热闹过 ${current.days} 天',
                              style: TextStyle(fontSize: 12, color: p.text2),
                            ),
                            Text(
                              '已被想念 ${current.misses} 次',
                              style: TextStyle(fontSize: 12, color: p.primary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.surface2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '“${current.words}”',
                      style: TextStyle(
                        fontSize: 14,
                        fontStyle: FontStyle.italic,
                        color: p.text,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final g in gifts)
                        if ((current.gifts[g.key] ?? 0) > 0)
                          JinhuanTagChip(
                            label: '${g.glyph} ${g.name} ×${current.gifts[g.key]}',
                            compact: true,
                          ),
                      if (current.totalGifts == 0)
                        Text(
                          '还没有人送过礼物',
                          style: TextStyle(fontSize: 12.5, color: p.text3),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: current.missed
                              ? null
                              : () async {
                                  try {
                                    await ref
                                        .read(autumnProvider.notifier)
                                        .sayHello(current);
                                    _showToast('已点亮今日想念');
                                  } on JinhuanApiException catch (e) {
                                    _showToast(e.message);
                                  }
                                },
                          icon: const Icon(LucideIcons.heart, size: 16),
                          label: Text(current.missed ? '今天说过了' : '说声想你'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _openGiftSheet(current, gifts);
                          },
                          icon: const Icon(LucideIcons.gift, size: 16),
                          label: const Text('D币献礼'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openGiftSheet(
    AutumnMissPerson person,
    List<AutumnGiftOption> gifts,
  ) async {
    if (gifts.isEmpty) return;
    final noteCtrl = TextEditingController();
    AutumnGiftOption selected = gifts.first;
    String nonce = JinhuanApiClient.newRequestId();
    int? balance;
    bool busy = false;
    String? tip;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        var initialized = false;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final p = ctx.jinhuan;
            if (!initialized) {
              initialized = true;
              ref
                  .read(jinhuanApiClientProvider)
                  .getAutumnMissWalletBalance()
                  .then((b) {
                    if (ctx.mounted) setModalState(() => balance = b);
                  })
                  .catchError((Object e) {
                    if (ctx.mounted) setModalState(() => tip = '读取余额失败：$e');
                  });
            }
            final insufficient = balance != null && balance! < selected.price;
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                MediaQuery.viewInsetsOf(ctx).bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '送份礼物给 ${person.name}',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      balance == null ? '正在读取 D 币余额…' : '我的余额：$balance D币',
                      style: TextStyle(fontSize: 12.5, color: p.text2),
                    ),
                    const SizedBox(height: 12),
                    for (final g in gifts) ...[
                      InkWell(
                        onTap: busy
                            ? null
                            : () => setModalState(() => selected = g),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: selected.key == g.key
                                ? p.primarySoft
                                : p.surface2,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected.key == g.key
                                  ? p.primary
                                  : p.line,
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(g.glyph, style: const TextStyle(fontSize: 20)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      g.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: p.text,
                                      ),
                                    ),
                                    Text(
                                      g.text,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: p.text2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${g.price} D币',
                                style: JinhuanTheme.tabular(
                                  TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: p.gold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    const SizedBox(height: 6),
                    TextField(
                      controller: noteCtrl,
                      maxLength: 80,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: '留言（可选，仅 TA 回来后可见）',
                      ),
                    ),
                    if (tip != null) ...[
                      const SizedBox(height: 6),
                      Text(tip!, style: TextStyle(fontSize: 12, color: p.err)),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: busy || balance == null || insufficient
                            ? null
                            : () async {
                                setModalState(() {
                                  busy = true;
                                  tip = null;
                                });
                                try {
                                  final res = await ref
                                      .read(jinhuanApiClientProvider)
                                      .sendAutumnMissGift(
                                        userId: person.id,
                                        giftKey: selected.key,
                                        price: selected.price,
                                        note: noteCtrl.text.trim(),
                                        nonce: nonce,
                                      );
                                  ref
                                      .read(autumnProvider.notifier)
                                      .recordGiftSent(person.id, selected.key);
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  _showToast(
                                    '${selected.glyph} ${selected.name}已寄出，余额 ${res.balance} D币',
                                  );
                                } on JinhuanApiException catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() {
                                      busy = false;
                                      tip = e.message;
                                      nonce = JinhuanApiClient.newRequestId();
                                    });
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() {
                                      busy = false;
                                      tip = '送礼失败：$e';
                                    });
                                  }
                                }
                              },
                        child: Text(
                          busy
                              ? '正在寄出…'
                              : insufficient
                              ? 'D币余额不足'
                              : '确认支付 ${selected.price} D币并寄出',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    noteCtrl.dispose();
  }

  Future<void> _openMyGiftsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _AutumnMyGiftsSheet(
        onSeen: () => ref.read(autumnProvider.notifier).clearFreshGifts(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(autumnProvider);
    final user = ref.watch(sessionProvider).currentUser;
    _syncTabController(state);

    // 明确无权限：服务端返回 403 / autumn_members_only，或本地已知未登录且无权限。
    final showGate = state.accessDenied || (!user.autumnAccess && state.home == null && !state.isLoadingHome && state.homeError == null);

    return Scaffold(
      appBar: AppBar(
        title: const Text('死如秋叶'),
        actions: [
          if (state.home != null)
            TextButton.icon(
              onPressed: _openMyGiftsSheet,
              icon: const Icon(LucideIcons.gift, size: 16),
              label: Text(
                state.home!.freshGifts > 0
                    ? '寄给我的 (${state.home!.freshGifts})'
                    : '寄给我的',
              ),
            ),
        ],
        bottom: state.home == null || _tabController == null
            ? null
            : TabBar(
                controller: _tabController!,
                isScrollable: state.home!.boards.length > 4,
                labelColor: _autumnAccent(context),
                indicatorColor: _autumnAccent(context),
                tabs: [for (final board in state.home!.boards) Tab(text: board.$2)],
              ),
      ),
      body: state.isLoadingHome && state.home == null
          ? const Center(child: CircularProgressIndicator())
          : showGate
          ? _buildAccessGate(context, state.accessDeniedReason)
          : state.homeError != null && state.home == null
          ? JinhuanEmptyState(
              title: '死如秋叶暂时打不开',
              subtitle: state.homeError,
              icon: LucideIcons.leaf,
              actionLabel: '重试',
              onAction: () => ref.read(autumnProvider.notifier).loadHome(),
            )
          : _tabController == null
          ? const SizedBox.shrink()
          : TabBarView(
              controller: _tabController!,
              children: [
                for (final board in state.home!.boards)
                  board.$1 == 'miss'
                      ? _buildMissTab(context, state)
                      : board.$1 == 'tagged'
                      ? _buildTaggedTab(context, state)
                      : _buildBoardTab(context, state, board.$1, board.$2),
              ],
            ),
    );
  }

  Widget _buildAccessGate(BuildContext context, String? reason) {
    final p = context.jinhuan;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
            border: Border.all(color: p.line),
            boxShadow: [p.cardShadow],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(LucideIcons.leaf, color: p.primary, size: 28),
              ),
              const SizedBox(height: 16),
              Text(
                '「死如秋叶」需要特定权限',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                reason?.isNotEmpty == true
                    ? reason!
                    : '该板块仅对加入「天上人间」群的成员开放，包含「好久不见」纪念墙、「跃进」经验与资源分享以及「标签图片」私密图集。',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.text2, height: 1.55),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => ref.read(autumnProvider.notifier).loadHome(),
                icon: const Icon(LucideIcons.refreshCw, size: 16),
                label: const Text('重新检查权限'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMissTab(BuildContext context, AutumnState state) {
    final p = context.jinhuan;
    final wall = state.missWall;
    final home = state.home;

    if (state.isLoadingMiss && wall == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.missError != null && wall == null) {
      return JinhuanEmptyState(
        title: '无法加载好久不见',
        subtitle: state.missError,
        icon: LucideIcons.leaf,
        actionLabel: '重试',
        onAction: () => ref.read(autumnProvider.notifier).loadMissWall(),
      );
    }

    final people = wall?.people ?? const <AutumnMissPerson>[];
    final gifts = wall?.gifts ?? const <AutumnGiftOption>[];

    return RefreshIndicator(
      onRefresh: () => ref.read(autumnProvider.notifier).loadMissWall(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          LiquidGlassSurface(
            borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '好久不见',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  people.isEmpty
                      ? '朋友们都在，真好。'
                      : '正在想念 ${people.length} 位超过 ${wall?.idleDays ?? 15} 天没露面的老朋友，点击卡片说声想你或留份小礼物。',
                  style: TextStyle(fontSize: 13, color: p.text2, height: 1.5),
                ),
                if (home != null) ...[
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: home.optOut,
                    onChanged: (v) async {
                      try {
                        await ref.read(autumnProvider.notifier).setOptOut(v);
                        _showToast(v ? '以后不会在墙上展示你' : '已恢复默认展示');
                      } on JinhuanApiException catch (e) {
                        _showToast(e.message);
                      }
                    },
                    title: const Text(
                      '以后不在好久不见墙展示我',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (people.isEmpty)
            const JinhuanEmptyState(
              compact: true,
              title: '墙上暂时空空的',
              subtitle: '常来的朋友一旦回归就会自动取下照片。',
              icon: LucideIcons.sparkles,
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: people.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.92,
              ),
              itemBuilder: (context, index) {
                final person = people[index];
                return InkWell(
                  onTap: () => _openPersonSheet(person, gifts),
                  borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(
                        JinhuanColors.radiusCard,
                      ),
                      border: Border.all(color: p.line),
                      boxShadow: [p.cardShadow],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        BottleAvatar(
                          avatarUrl: person.avatar,
                          fallbackText: person.name,
                          size: 62,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          person.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: p.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          person.words,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: p.text3),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.heart,
                              size: 12.5,
                              color: person.missed ? p.like : p.text3,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${person.misses}',
                              style: TextStyle(fontSize: 12, color: p.text2),
                            ),
                            if (person.totalGifts > 0) ...[
                              const SizedBox(width: 10),
                              Icon(LucideIcons.gift, size: 12.5, color: p.gold),
                              const SizedBox(width: 3),
                              Text(
                                '${person.totalGifts}',
                                style: TextStyle(fontSize: 12, color: p.text2),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Color _autumnAccent(BuildContext context) =>
      context.jinhuan.isDark ? const Color(0xFFE89A5A) : const Color(0xFFA8431F);

  Color _autumnCategoryColor(BuildContext context, String category) {
    final dark = context.jinhuan.isDark;
    return switch (category) {
      'biz' => dark ? const Color(0xFFE6A75C) : const Color(0xFFB4661A),
      'love' => dark ? const Color(0xFFF0909F) : const Color(0xFFB83A52),
      'study' => dark ? const Color(0xFF83C0DE) : const Color(0xFF2F6F8F),
      'life' => dark ? const Color(0xFFA5CF8C) : const Color(0xFF4D7A3A),
      'res' => dark ? const Color(0xFFBFAEF0) : const Color(0xFF6A55A5),
      _ => _autumnAccent(context),
    };
  }

  String _formatAutumnTime(int epoch, {required bool dateOnly}) {
    if (epoch <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(epoch * 1000).toLocal();
    final now = DateTime.now();
    if (dateOnly &&
        dt.year == now.year &&
        dt.month == now.month &&
        dt.day == now.day) {
      return '今天';
    }
    final ymd =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    if (dateOnly) return ymd;
    return '$ymd ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildSubtagDropdown(
    BuildContext context, {
    required List<AutumnSubtag> subtags,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    final p = context.jinhuan;
    final current = subtags.any((e) => e.id == value) ? value : '';
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.line),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: current,
          isDense: true,
          style: TextStyle(fontSize: 12.5, color: p.text),
          icon: Icon(LucideIcons.chevronDown, size: 15, color: p.text2),
          items: [
            const DropdownMenuItem<String>(
              value: '',
              child: Text('全部细分标签'),
            ),
            for (final tag in subtags)
              DropdownMenuItem<String>(
                value: tag.id,
                child: Text(tag.name),
              ),
          ],
          onChanged: (next) => onChanged(next ?? ''),
        ),
      ),
    );
  }

  Widget _buildBoardTab(
    BuildContext context,
    AutumnState state,
    String boardKey,
    String boardLabel,
  ) {
    final p = context.jinhuan;
    final accent = _autumnAccent(context);
    final user = ref.watch(sessionProvider).currentUser;
    final notifier = ref.read(autumnProvider.notifier);
    final board = state.boardState(boardKey);
    final config = board.config;

    if (board.isLoading && board.posts.isEmpty && config == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (board.error != null && board.posts.isEmpty && config == null) {
      return JinhuanEmptyState(
        title: '无法加载$boardLabel栏目',
        subtitle: board.error,
        icon: LucideIcons.bookOpen,
        actionLabel: '重试',
        onAction: () => notifier.loadBoard(boardKey, refresh: true),
      );
    }

    // 严格栏目（如 XP）18+ 门禁确认
    if (config != null &&
        config.isStrict &&
        !state.strictConfirmedUserIds.contains(user.id)) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 460),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.line),
              boxShadow: [p.cardShadow],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.leaf, color: accent, size: 36),
                const SizedBox(height: 10),
                Text(
                  config.label,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  '请先确认下面的内容。',
                  style: TextStyle(fontSize: 13.5, color: p.text2),
                ),
                const SizedBox(height: 12),
                for (final rule in config.rules)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('· ', style: TextStyle(color: accent)),
                        Expanded(
                          child: Text(
                            rule,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: p.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        child: const Text('离开'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: accent),
                        onPressed: () {
                          notifier.confirmStrictGate(user.id);
                          notifier.ensureBoardLoaded(boardKey);
                        },
                        child: const Text('我已年满 18 周岁'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final strict = config?.isStrict == true;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  config?.intro.isNotEmpty == true
                      ? config!.intro
                      : boardLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: p.text2),
                ),
              ),
              if (config?.mod == true) ...[
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AutumnBoardReportsScreen(
                          boardKey: boardKey,
                          boardLabel: config!.label,
                        ),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text('处理举报', style: TextStyle(fontSize: 12.5)),
                ),
              ],
              if (config != null) ...[
                const SizedBox(width: 6),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.primary,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () async {
                    final pid = await Navigator.of(context).push<String>(
                      MaterialPageRoute<String>(
                        builder: (_) => AutumnLeapComposeScreen(
                          boardKey: boardKey,
                          config: config,
                        ),
                      ),
                    );
                    if (pid != null && pid.isNotEmpty && context.mounted) {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AutumnLeapDetailScreen(
                            boardKey: boardKey,
                            pid: pid,
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(LucideIcons.penLine, size: 14),
                  label: const Text('写一篇', style: TextStyle(fontSize: 12.5)),
                ),
              ],
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Row(
            children: [
              _buildAutumnChip(
                context,
                label: '全部',
                selected: board.category.isEmpty && !board.mineOnly,
                accent: accent,
                onTap: () => notifier.loadBoard(
                  boardKey,
                  category: '',
                  mineOnly: false,
                  refresh: true,
                ),
              ),
              const SizedBox(width: 6),
              if (config != null)
                for (final (k, label) in config.categories) ...[
                  _buildAutumnChip(
                    context,
                    label: label,
                    selected: board.category == k,
                    accent: accent,
                    onTap: () => notifier.loadBoard(
                      boardKey,
                      category: k,
                      mineOnly: false,
                      refresh: true,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
              _buildAutumnChip(
                context,
                label: '我发的',
                selected: board.mineOnly,
                accent: accent,
                onTap: () => notifier.loadBoard(
                  boardKey,
                  category: '',
                  mineOnly: !board.mineOnly,
                  refresh: true,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              _buildSubtagDropdown(
                context,
                subtags: state.subtags,
                value: board.subtag,
                onChanged: (nextSubtag) => notifier.loadBoard(
                  boardKey,
                  subtag: nextSubtag,
                  refresh: true,
                ),
              ),
              const Spacer(),
              if (board.isLoading && board.posts.isNotEmpty)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.metrics.pixels >=
                      notification.metrics.maxScrollExtent - 320 &&
                  board.next != null &&
                  !board.isLoading) {
                notifier.loadBoard(boardKey);
              }
              return false;
            },
            child: RefreshIndicator(
              onRefresh: () => notifier.loadBoard(boardKey, refresh: true),
              child: board.posts.isEmpty
                  ? ListView(
                      children: [
                        JinhuanEmptyState(
                          title: '这里还没有落笔',
                          subtitle: board.mineOnly
                              ? '你还没有在这个栏目发过内容。'
                              : '写下第一篇吧。',
                          icon: LucideIcons.feather,
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      itemCount:
                          board.posts.length + (board.next != null ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        if (index == board.posts.length) {
                          return Center(
                            child: OutlinedButton(
                              onPressed: board.isLoading
                                  ? null
                                  : () => notifier.loadBoard(boardKey),
                              child: Text(
                                board.isLoading ? '加载中…' : '再看一些',
                              ),
                            ),
                          );
                        }
                        final post = board.posts[index];
                        final catLabel =
                            config?.categoryLabel(post.category) ??
                            post.category;
                        final catColor = _autumnCategoryColor(
                          context,
                          post.category,
                        );
                        return InkWell(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AutumnLeapDetailScreen(
                                  boardKey: boardKey,
                                  pid: post.pid,
                                  initialPost: post,
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(
                            JinhuanColors.radiusCard,
                          ),
                          child: Container(
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(
                                JinhuanColors.radiusCard,
                              ),
                              border: Border.all(color: p.line),
                              boxShadow: [p.cardShadow],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (post.cover != null)
                                  AspectRatio(
                                    aspectRatio: 16 / 9,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        strict
                                            ? ClipRect(
                                                child: ImageFiltered(
                                                  imageFilter:
                                                      ui.ImageFilter.blur(
                                                        sigmaX: 16,
                                                        sigmaY: 16,
                                                      ),
                                                  child: Transform.scale(
                                                    scale: 1.08,
                                                    child: JinhuanMediaImage(
                                                      sources: [post.cover!.u],
                                                      fit: BoxFit.cover,
                                                      decodeWidth: 360,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : JinhuanMediaImage(
                                                sources: [post.cover!.u],
                                                fit: BoxFit.cover,
                                                decodeWidth: 360,
                                              ),
                                        if (strict)
                                          ColoredBox(
                                            color: Colors.black.withValues(
                                              alpha: 0.14,
                                            ),
                                            child: const Center(
                                              child: Text(
                                                '点击查看',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  shadows: [
                                                    Shadow(
                                                      blurRadius: 6,
                                                      color: Colors.black54,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (post.mediaCount > 1)
                                          Positioned(
                                            right: 8,
                                            bottom: 8,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(
                                                  alpha: 0.6,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                '${post.mediaCount} 图',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          if (catLabel.isNotEmpty)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(
                                                  width: 3,
                                                  height: 12,
                                                  decoration: BoxDecoration(
                                                    color: catColor,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          2,
                                                        ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  catLabel,
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: catColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          for (final t in post.autumnTags)
                                            JinhuanTagChip(
                                              label: t.name,
                                              compact: true,
                                              selected: board.subtag == t.id,
                                              onTap: () => notifier.loadBoard(
                                                boardKey,
                                                subtag: board.subtag == t.id
                                                    ? ''
                                                    : t.id,
                                                refresh: true,
                                              ),
                                            ),
                                          if (post.linkCount > 0)
                                            JinhuanTagChip(
                                              label: '${post.linkCount} 个资源',
                                              compact: true,
                                              icon: LucideIcons.link2,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        post.title,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: p.text,
                                        ),
                                      ),
                                      if (post.excerpt != null &&
                                          post.excerpt!.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          post.excerpt!,
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            height: 1.45,
                                            color: p.text2,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          if (post.author != null) ...[
                                            BottleAvatar(
                                              avatarUrl: post.author!.avatar,
                                              fallbackText: post.author!.name,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 6),
                                          ] else ...[
                                            Container(
                                              width: 20,
                                              height: 20,
                                              decoration: BoxDecoration(
                                                color: accent.withValues(
                                                  alpha: 0.14,
                                                ),
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                LucideIcons.leaf,
                                                size: 11,
                                                color: accent,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          Flexible(
                                            child: Text(
                                              post.author?.name ?? '匿名',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: p.text2,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _formatAutumnTime(
                                              post.at,
                                              dateOnly: post.anon,
                                            ),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: p.text3,
                                            ),
                                          ),
                                          const Spacer(),
                                          Icon(
                                            LucideIcons.heart,
                                            size: 13,
                                            color: p.text3,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${post.likes}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: p.text3,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Icon(
                                            LucideIcons.messageCircle,
                                            size: 13,
                                            color: p.text3,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${post.comments}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: p.text3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAutumnChip(
    BuildContext context, {
    required String label,
    required bool selected,
    required Color accent,
    required VoidCallback onTap,
  }) {
    final p = context.jinhuan;
    return Material(
      color: selected ? accent : p.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? accent : p.line),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6.5),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Colors.white : p.text2,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTaggedTab(BuildContext context, AutumnState state) {
    final p = context.jinhuan;
    final accent = _autumnAccent(context);
    final notifier = ref.read(autumnProvider.notifier);
    final tags = state.home?.imageTags ?? const ['死如秋叶', '生如夏花'];
    final viewerItems = state.taggedItems
        .map((e) => e.toMemeMediaItem())
        .toList();

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              _buildAutumnChip(
                context,
                label: '全部',
                selected: state.taggedFilter.isEmpty,
                accent: accent,
                onTap: () => notifier.loadTagged(tag: '', refresh: true),
              ),
              const SizedBox(width: 8),
              for (final t in tags) ...[
                _buildAutumnChip(
                  context,
                  label: t,
                  selected: state.taggedFilter == t,
                  accent: accent,
                  onTap: () => notifier.loadTagged(tag: t, refresh: true),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              _buildSubtagDropdown(
                context,
                subtags: state.subtags,
                value: state.taggedSubtag,
                onChanged: (nextSubtag) =>
                    notifier.loadTagged(subtag: nextSubtag, refresh: true),
              ),
              const Spacer(),
              if (state.isLoadingTagged && state.taggedItems.isNotEmpty)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.metrics.pixels >=
                      notification.metrics.maxScrollExtent - 320 &&
                  state.taggedNext != null &&
                  !state.isLoadingTagged) {
                notifier.loadTagged();
              }
              return false;
            },
            child: RefreshIndicator(
              onRefresh: () => notifier.loadTagged(refresh: true),
              child: state.isLoadingTagged && state.taggedItems.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : state.taggedError != null && state.taggedItems.isEmpty
                  ? JinhuanEmptyState(
                      title: '标签图片加载失败',
                      subtitle: state.taggedError,
                      icon: LucideIcons.images,
                      actionLabel: '重试',
                      onAction: () => notifier.loadTagged(refresh: true),
                    )
                  : state.taggedItems.isEmpty
                  ? ListView(
                      children: const [
                        JinhuanEmptyState(
                          title: '还没有带这个标签的图片帖',
                          icon: LucideIcons.images,
                        ),
                      ],
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      itemCount:
                          state.taggedItems.length +
                          (state.taggedNext != null ? 1 : 0),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 0.74,
                          ),
                      itemBuilder: (context, index) {
                        if (index == state.taggedItems.length) {
                          return Center(
                            child: OutlinedButton(
                              onPressed: state.isLoadingTagged
                                  ? null
                                  : () => notifier.loadTagged(),
                              child: Text(
                                state.isLoadingTagged ? '加载中…' : '加载更多',
                              ),
                            ),
                          );
                        }
                        final item = state.taggedItems[index];
                        final revealed = _revealedTaggedIds.contains(item.id);
                        return Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    if (!revealed) {
                                      setState(
                                        () => _revealedTaggedIds.add(item.id),
                                      );
                                      return;
                                    }
                                    showJinhuanImageViewer(
                                      context,
                                      images: viewerItems,
                                      initialIndex: index,
                                      allowOriginal: false,
                                    );
                                  },
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      revealed
                                          ? JinhuanMediaImage(
                                              sources: [item.image],
                                              fit: BoxFit.cover,
                                              decodeWidth: 240,
                                            )
                                          : ClipRect(
                                              child: ImageFiltered(
                                                imageFilter:
                                                    ui.ImageFilter.blur(
                                                      sigmaX: 16,
                                                      sigmaY: 16,
                                                    ),
                                                child: Transform.scale(
                                                  scale: 1.08,
                                                  child: JinhuanMediaImage(
                                                    sources: [item.image],
                                                    fit: BoxFit.cover,
                                                    decodeWidth: 240,
                                                  ),
                                                ),
                                              ),
                                            ),
                                      if (!revealed)
                                        Container(
                                          color: Colors.black.withValues(
                                            alpha: 0.25,
                                          ),
                                          alignment: Alignment.center,
                                          child: const Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                LucideIcons.eyeOff,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                              SizedBox(height: 4),
                                              Text(
                                                '点击查看图片',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.displayTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: p.text,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${item.tags.map((t) => '#$t').join(' ')}'
                                      '${item.createdAt > 0 ? ' · ${_formatAutumnTime(item.createdAt, dateOnly: true)}' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: p.text3,
                                      ),
                                    ),
                                    if (item.autumnTags.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 4,
                                        runSpacing: 3,
                                        children: [
                                          for (final t in item.autumnTags)
                                            JinhuanTagChip(
                                              label: t.name,
                                              compact: true,
                                              selected:
                                                  state.taggedSubtag == t.id,
                                              onTap: () => notifier.loadTagged(
                                                subtag:
                                                    state.taggedSubtag == t.id
                                                    ? ''
                                                    : t.id,
                                                refresh: true,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 寄给我的 / 我送出的礼物记录底部弹窗。
class _AutumnMyGiftsSheet extends ConsumerStatefulWidget {
  const _AutumnMyGiftsSheet({required this.onSeen});

  final VoidCallback onSeen;

  @override
  ConsumerState<_AutumnMyGiftsSheet> createState() =>
      _AutumnMyGiftsSheetState();
}

class _AutumnMyGiftsSheetState extends ConsumerState<_AutumnMyGiftsSheet> {
  AutumnMissMineData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final mine = await api.getAutumnMissMine();
      if (!mounted) return;
      setState(() {
        _data = mine;
        _loading = false;
      });
      if (mine.received.any((g) => g.fresh)) {
        await api.markAutumnMissGiftsSeen();
        widget.onSeen();
      }
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '读取礼物记录失败：$e';
      });
    }
  }

  Future<void> _hideGift(String id) async {
    try {
      await ref.read(jinhuanApiClientProvider).hideAutumnReceivedGift(id);
      if (!mounted || _data == null) return;
      setState(() {
        _data = AutumnMissMineData(
          misses: _data!.misses,
          received: _data!.received.where((g) => g.id != id).toList(),
          sent: _data!.sent,
        );
      });
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      builder: (ctx, scrollCtrl) {
        if (_loading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_error != null || _data == null) {
          return JinhuanEmptyState(
            title: '无法读取礼物记录',
            subtitle: _error,
            actionLabel: '重试',
            onAction: _load,
          );
        }
        final data = _data!;
        return ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            Text('寄给我的', style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              data.misses > 0 || data.received.isNotEmpty
                  ? '你不在的时候，大家想了你 ${data.misses} 次，寄来 ${data.received.length} 份礼物。'
                  : '还没有收到。你一直在，大家还没来得及想你。',
              style: TextStyle(fontSize: 13, color: p.text2),
            ),
            const SizedBox(height: 12),
            for (final g in data.received) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: g.fresh ? p.primarySoft : p.surface2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          g.giftName,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: p.text,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '来自 ${g.personName}',
                          style: TextStyle(fontSize: 12, color: p.text2),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => _hideGift(g.id),
                          style: TextButton.styleFrom(
                            minimumSize: Size.zero,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            '收起',
                            style: TextStyle(fontSize: 12, color: p.text3),
                          ),
                        ),
                      ],
                    ),
                    if (g.note.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        g.note,
                        style: TextStyle(fontSize: 13.5, color: p.text),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 16),
            Text('我送出的', style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (data.sent.isEmpty)
              Text('还没有送过礼物', style: TextStyle(color: p.text3))
            else
              for (final g in data.sent) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surface2,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            g.giftName,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: p.text,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '送给 ${g.personName}',
                            style: TextStyle(fontSize: 12, color: p.text2),
                          ),
                          const Spacer(),
                          if (g.price != null)
                            Text(
                              '${g.price} D币',
                              style: TextStyle(fontSize: 12, color: p.gold),
                            ),
                        ],
                      ),
                      if (g.note.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          g.note,
                          style: TextStyle(fontSize: 13.5, color: p.text),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
          ],
        );
      },
    );
  }
}
