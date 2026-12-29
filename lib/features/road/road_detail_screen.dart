import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/road_model.dart';
import '../../data/repositories/session_repository.dart';
import 'road_controller.dart';

/// 社区共建建议详情与评论页。
class RoadDetailScreen extends ConsumerStatefulWidget {
  const RoadDetailScreen({super.key, required this.item});

  final RoadItem item;

  @override
  ConsumerState<RoadDetailScreen> createState() => _RoadDetailScreenState();
}

class _RoadDetailScreenState extends ConsumerState<RoadDetailScreen> {
  final _commentController = TextEditingController();
  List<RoadComment> _comments = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadComments);
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(jinhuanApiClientProvider)
          .getRoadComments(widget.item.id);
      if (!mounted) return;
      setState(() {
        _comments = list;
        _loading = false;
      });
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
        _error = '加载评论失败：$e';
      });
    }
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(jinhuanApiClientProvider)
          .postRoadComment(widget.item.id, text);
      ref.read(roadProvider.notifier).incrementCommentCount(widget.item.id);
      _commentController.clear();
      await _loadComments();
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('发表评论失败：$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _deleteItem(RoadItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这条建议？'),
        content: const Text('删除后将从社区共建列表隐藏。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(roadProvider.notifier).deleteItem(item.id);
      if (!mounted) return;
      _showToast('已删除');
      Navigator.of(context).pop();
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

  String _formatEpoch(int seconds) {
    if (seconds <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal();
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}-$mm-$dd $hh:$mi';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final state = ref.watch(roadProvider);
    final currentUser = ref.watch(sessionProvider).currentUser;
    final item = state.items.firstWhere(
      (e) => e.id == widget.item.id,
      orElse: () => widget.item,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('建议详情'),
        actions: [
          if (item.mine || currentUser.isAdmin)
            IconButton(
              onPressed: () => _deleteItem(item),
              icon: Icon(LucideIcons.trash2, size: 19, color: p.err),
              tooltip: '删除',
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadComments,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(
                        JinhuanColors.radiusCard,
                      ),
                      border: Border.all(color: p.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            RoadKindBadge(kind: item.kind),
                            RoadStatusBadge(status: item.status),
                            if (item.githubIssue != null)
                              GestureDetector(
                                onTap: () {
                                  final url = item.githubUrl;
                                  if (url != null && url.isNotEmpty) {
                                    launchUrl(
                                      Uri.parse(url),
                                      mode: LaunchMode.externalApplication,
                                    );
                                  }
                                },
                                child: JinhuanTagChip(
                                  label: 'Issue #${item.githubIssue}',
                                  compact: true,
                                  icon: LucideIcons.externalLink,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          item.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${item.authorName} · ${_formatEpoch(item.createdAt)}',
                          style: TextStyle(fontSize: 12, color: p.text3),
                        ),
                        if (item.body.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          JinhuanReplyText(
                            text: item.body,
                            stylePresets: false,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.6,
                              color: p.text,
                            ),
                          ),
                        ],
                        if (item.media.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (var i = 0; i < item.media.length; i++)
                                GestureDetector(
                                  onTap: () {
                                    showJinhuanImageViewer(
                                      context,
                                      images: item.media,
                                      initialIndex: i,
                                    );
                                  },
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 100,
                                      height: 100,
                                      child: JinhuanMediaImage(
                                        sources: [
                                          item.media[i].thumbnail,
                                          item.media[i].url,
                                        ],
                                        fit: BoxFit.cover,
                                        decodeWidth: 160,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (item.reply != null &&
                            item.reply!.trim().isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: p.primarySoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '站点回复',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: p.primary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.reply!,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.5,
                                    color: p.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(roadProvider.notifier)
                                      .vote(item, 1);
                                } on JinhuanApiException catch (e) {
                                  _showToast(e.message);
                                }
                              },
                              icon: Icon(
                                LucideIcons.arrowBigUp,
                                size: 17,
                                color: item.myVote == 1 ? p.primary : p.text2,
                              ),
                              label: Text(
                                '赞同 (${item.score})',
                                style: TextStyle(
                                  color: item.myVote == 1 ? p.primary : p.text2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(roadProvider.notifier)
                                      .vote(item, -1);
                                } on JinhuanApiException catch (e) {
                                  _showToast(e.message);
                                }
                              },
                              icon: Icon(
                                LucideIcons.arrowBigDown,
                                size: 17,
                                color: item.myVote == -1 ? p.err : p.text2,
                              ),
                              label: Text(
                                item.myVote == -1 ? '已反对' : '反对',
                                style: TextStyle(
                                  color: item.myVote == -1 ? p.err : p.text2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  JinhuanSectionHeader(
                    title: '评论讨论 (${_comments.length})',
                    padding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    JinhuanEmptyState(
                      compact: true,
                      title: '评论加载失败',
                      subtitle: _error,
                      actionLabel: '重试',
                      onAction: _loadComments,
                    )
                  else if (_comments.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          '还没有评论，来聊聊你的看法吧。',
                          style: TextStyle(color: p.text3),
                        ),
                      ),
                    )
                  else
                    for (final c in _comments) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  c.authorName,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: p.text,
                                  ),
                                ),
                                if (c.authorIsAdmin) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.primarySoft,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '管理',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: p.primary,
                                      ),
                                    ),
                                  ),
                                ],
                                const Spacer(),
                                Text(
                                  _formatEpoch(c.createdAt),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: p.text3,
                                  ),
                                ),
                              ],
                            ),
                            if (c.body.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              JinhuanReplyText(
                                text: c.body,
                                stylePresets: false,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.5,
                                  color: p.text,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border(top: BorderSide(color: p.line)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      maxLines: 3,
                      minLines: 1,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        hintText: '写下你的评论…',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _sending ? null : _submitComment,
                    child: Text(_sending ? '…' : '发送'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 社区共建类型徽章。
class RoadKindBadge extends StatelessWidget {
  const RoadKindBadge({super.key, required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final (label, color) = switch (kind) {
      'feature' => ('功能建议', p.primary),
      'bug' => ('问题反馈', p.err),
      _ => ('想法讨论', p.info),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// 社区共建状态徽章。
class RoadStatusBadge extends StatelessWidget {
  const RoadStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final (label, color) = switch (status) {
      'planned' => ('已规划', p.info),
      'doing' => ('开发中', p.warn),
      'done' => ('已上线', p.ok),
      'declined' => ('暂不采纳', p.text3),
      _ => ('讨论中', p.text2),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
