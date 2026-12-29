import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/road_model.dart';
import '../bottles/bottle_widgets.dart';
import 'road_controller.dart';
import 'road_detail_screen.dart';

/// 社区共建主页面（纯原生实现，路由 `/road`）。
///
/// 包含三个子视图：
/// 1. 建议与路线图（`/api/road` 列表、筛选排序、投票、提交与评论详情）
/// 2. 装扮动态（`/api/community-skins/updates` + 一键跳转皮肤工坊）
/// 3. 社区推荐（`/api/community-promos/feed` + 点击上报 `/click`）
class RoadScreen extends ConsumerStatefulWidget {
  const RoadScreen({super.key});

  @override
  ConsumerState<RoadScreen> createState() => _RoadScreenState();
}

class _RoadScreenState extends ConsumerState<RoadScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  static const _statusOptions = <(String key, String label)>[
    ('', '全部状态'),
    ('open', '讨论中'),
    ('planned', '已规划'),
    ('doing', '开发中'),
    ('done', '已上线'),
    ('declined', '暂不采纳'),
  ];

  static const _kindOptions = <(String key, String label)>[
    ('', '全部类型'),
    ('feature', '功能建议'),
    ('bug', '问题反馈'),
    ('idea', '想法讨论'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    Future<void>.microtask(() => ref.read(roadProvider.notifier).loadAll());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openCreateSheet() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String selectedKind = 'feature';
    bool submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                MediaQuery.viewInsetsOf(ctx).bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('提出新建议', style: Theme.of(ctx).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (k, label) in const [
                        ('feature', '功能建议'),
                        ('bug', '问题反馈'),
                        ('idea', '想法讨论'),
                      ])
                        JinhuanTagChip(
                          label: label,
                          selected: selectedKind == k,
                          onTap: () => setModalState(() => selectedKind = k),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      labelText: '标题（2-60字）',
                      hintText: '一句话说清你的想法或遇到的问题',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: bodyCtrl,
                    maxLines: 5,
                    minLines: 3,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: '详细说明（可选）',
                      hintText: '补充使用场景、预期效果或复现步骤',
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: submitting
                          ? null
                          : () async {
                              final title = titleCtrl.text.trim();
                              if (title.length < 2) {
                                _showToast('标题至少需要 2 个字');
                                return;
                              }
                              setModalState(() => submitting = true);
                              try {
                                await ref
                                    .read(roadProvider.notifier)
                                    .createItem(
                                      kind: selectedKind,
                                      title: title,
                                      body: bodyCtrl.text.trim(),
                                    );
                                if (ctx.mounted) Navigator.of(ctx).pop();
                                _showToast('建议已提交');
                              } on JinhuanApiException catch (e) {
                                _showToast(e.message);
                                if (ctx.mounted) {
                                  setModalState(() => submitting = false);
                                }
                              } catch (e) {
                                _showToast('提交失败：$e');
                                if (ctx.mounted) {
                                  setModalState(() => submitting = false);
                                }
                              }
                            },
                      child: Text(submitting ? '提交中…' : '提交建议'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _openPromo(CommunityPromoItem promo) async {
    final uri = Uri.tryParse(promo.url);
    if (uri == null) return;
    // 上报点击，失败不阻断用户访问外链。
    ref
        .read(jinhuanApiClientProvider)
        .recordCommunityPromoClick(id: promo.id, revision: promo.revision)
        .ignore();
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatDate(int? epoch) {
    if (epoch == null || epoch <= 0) return '';
    final ms = epoch > 1000000000000 ? epoch : epoch * 1000;
    final dt = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roadProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('社区共建'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push(JinhuanRoutes.skins),
            icon: const Icon(LucideIcons.palette, size: 16),
            label: const Text('装扮工坊'),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: '路线图与建议'),
            Tab(text: '装扮动态'),
            Tab(text: '社区推荐'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateSheet,
        icon: const Icon(LucideIcons.plus, size: 18),
        label: const Text('提建议'),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildFeedbackTab(context, state),
          _buildSkinUpdatesTab(context, state),
          _buildPromosTab(context, state),
        ],
      ),
    );
  }

  Widget _buildFeedbackTab(BuildContext context, RoadState state) {
    final p = context.jinhuan;
    final notifier = ref.read(roadProvider.notifier);

    if (state.isNewbieLocked) {
      return NewbieGateNotice(
        moduleName: '社区共建',
        serverMessage: state.roadError,
        onRetry: () => notifier.loadRoad(),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              JinhuanTagChip(
                label: '按热度',
                compact: true,
                selected: state.sort == 'hot',
                onTap: () => notifier.loadRoad(sort: 'hot'),
              ),
              const SizedBox(width: 8),
              JinhuanTagChip(
                label: '最新提出',
                compact: true,
                selected: state.sort == 'new',
                onTap: () => notifier.loadRoad(sort: 'new'),
              ),
              const Spacer(),
              DropdownButton<String>(
                value: state.kind,
                underline: const SizedBox.shrink(),
                style: TextStyle(fontSize: 12.5, color: p.text2),
                items: [
                  for (final (k, label) in _kindOptions)
                    DropdownMenuItem(value: k, child: Text(label)),
                ],
                onChanged: (v) {
                  if (v != null) notifier.loadRoad(kind: v);
                },
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              for (final (k, label) in _statusOptions) ...[
                JinhuanTagChip(
                  label: label,
                  compact: true,
                  selected: state.status == k,
                  onTap: () => notifier.loadRoad(status: k),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => notifier.loadRoad(),
            child: state.isLoadingRoad && state.items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : state.roadError != null && state.items.isEmpty
                ? JinhuanEmptyState(
                    title: '加载建议列表失败',
                    subtitle: state.roadError,
                    icon: LucideIcons.compass,
                    actionLabel: '重试',
                    onAction: () => notifier.loadRoad(),
                  )
                : state.items.isEmpty
                ? ListView(
                    children: [
                      JinhuanEmptyState(
                        title: '当前筛选下暂无建议',
                        subtitle: '点击右下角「提建议」写下你的想法吧。',
                        icon: LucideIcons.lightbulb,
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                    itemCount: state.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = state.items[index];
                      return _buildRoadCard(context, item);
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildRoadCard(BuildContext context, RoadItem item) {
    final p = context.jinhuan;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => RoadDetailScreen(item: item),
            ),
          );
        },
        borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
            border: Border.all(color: p.line),
            boxShadow: [p.cardShadow],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 左侧投票柱
              GestureDetector(
                onTap: () async {
                  try {
                    await ref.read(roadProvider.notifier).vote(item, 1);
                  } on JinhuanApiException catch (e) {
                    _showToast(e.message);
                  }
                },
                child: Container(
                  width: 46,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: item.myVote == 1 ? p.primarySoft : p.surface2,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: item.myVote == 1
                          ? p.primary.withValues(alpha: 0.45)
                          : p.line,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.chevronUp,
                        size: 18,
                        color: item.myVote == 1 ? p.primary : p.text2,
                      ),
                      Text(
                        '${item.score}',
                        style: JinhuanTheme.tabular(
                          TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: item.myVote == 1 ? p.primary : p.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        RoadKindBadge(kind: item.kind),
                        RoadStatusBadge(status: item.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: p.text2,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          item.authorName,
                          style: TextStyle(fontSize: 12, color: p.text3),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatDate(item.createdAt),
                          style: TextStyle(fontSize: 12, color: p.text3),
                        ),
                        const Spacer(),
                        Icon(
                          LucideIcons.messageSquare,
                          size: 13,
                          color: p.text3,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${item.comments}',
                          style: TextStyle(fontSize: 12, color: p.text3),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSkinUpdatesTab(BuildContext context, RoadState state) {
    final p = context.jinhuan;
    final notifier = ref.read(roadProvider.notifier);
    final feed = state.skinUpdates;

    if (state.isLoadingSkinUpdates && feed == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.skinUpdatesError != null && feed == null) {
      return JinhuanEmptyState(
        title: '无法读取装扮更新',
        subtitle: state.skinUpdatesError,
        icon: LucideIcons.sparkles,
        actionLabel: '重试',
        onAction: notifier.loadSkinUpdates,
      );
    }

    final published = feed?.updates ?? const <CommunitySkinUpdateItem>[];
    final pending = feed?.pending ?? const <CommunitySkinUpdateItem>[];

    return RefreshIndicator(
      onRefresh: notifier.loadSkinUpdates,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          LiquidGlassSurface(
            borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(LucideIcons.palette, color: p.primary, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '社区装扮工坊',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                      Text(
                        '查看并实时试穿所有社区投稿气泡、称号、徽章与头像框',
                        style: TextStyle(fontSize: 12, color: p.text2),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: () => context.push(JinhuanRoutes.skins),
                  child: const Text('去试穿'),
                ),
              ],
            ),
          ),
          if (pending.isNotEmpty) ...[
            const SizedBox(height: 16),
            const JinhuanSectionHeader(
              title: '待主站同步',
              padding: EdgeInsets.symmetric(vertical: 6),
            ),
            for (final u in pending) ...[
              _buildSkinUpdateTile(context, u, pending: true),
              const SizedBox(height: 8),
            ],
          ],
          const SizedBox(height: 16),
          const JinhuanSectionHeader(
            title: '已上线装扮变更',
            padding: EdgeInsets.symmetric(vertical: 6),
          ),
          if (published.isEmpty)
            const JinhuanEmptyState(
              compact: true,
              title: '暂无装扮变更记录',
              icon: LucideIcons.palette,
            )
          else
            for (final u in published) ...[
              _buildSkinUpdateTile(context, u, pending: false),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _buildSkinUpdateTile(
    BuildContext context,
    CommunitySkinUpdateItem item, {
    required bool pending,
  }) {
    final p = context.jinhuan;
    final badgeColor = switch (item.kind) {
      'added' => p.ok,
      'removed' => p.err,
      'renamed' => p.warn,
      _ => p.primary,
    };
    return InkWell(
      onTap: pending || item.kind == 'removed'
          ? null
          : () => context.push(JinhuanRoutes.skins),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.line),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                item.kindLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: badgeColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.displayTitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                    ),
                  ),
                  if (item.publishedAt != null)
                    Text(
                      _formatDate(item.publishedAt),
                      style: TextStyle(fontSize: 11.5, color: p.text3),
                    ),
                ],
              ),
            ),
            if (!pending && item.kind != 'removed')
              Icon(LucideIcons.chevronRight, size: 16, color: p.text3),
          ],
        ),
      ),
    );
  }

  Widget _buildPromosTab(BuildContext context, RoadState state) {
    final p = context.jinhuan;
    final notifier = ref.read(roadProvider.notifier);
    final promos = state.promos?.items ?? const <CommunityPromoItem>[];

    if (state.isLoadingPromos && state.promos == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.promosError != null && state.promos == null) {
      return JinhuanEmptyState(
        title: '无法加载社区推荐',
        subtitle: state.promosError,
        icon: LucideIcons.megaphone,
        actionLabel: '重试',
        onAction: notifier.loadPromos,
      );
    }

    return RefreshIndicator(
      onRefresh: notifier.loadPromos,
      child: promos.isEmpty
          ? ListView(
              children: const [
                JinhuanEmptyState(
                  title: '暂无社区推荐项目',
                  subtitle: '社区友链与接入应用会展示在这里。',
                  icon: LucideIcons.megaphone,
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              itemCount: promos.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final promo = promos[index];
                return InkWell(
                  onTap: () => _openPromo(promo),
                  borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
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
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: JinhuanMediaImage(
                            sources: [promo.displayImagePath],
                            fit: BoxFit.cover,
                            decodeWidth: 420,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  JinhuanTagChip(
                                    label: promo.kind == 'oauth'
                                        ? '尽欢应用'
                                        : '社区友链',
                                    compact: true,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      promo.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: p.text,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    LucideIcons.externalLink,
                                    size: 15,
                                    color: p.text3,
                                  ),
                                ],
                              ),
                              if (promo.description.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  promo.description,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: p.text2,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Text(
                                '${promo.url} · ${promo.clicks} 次访问',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: p.text3),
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
    );
  }
}
