import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/autumn_model.dart';
import 'autumn_controller.dart';

/// 跃进帖子详情页（含正文、资源链接、私密图集预览、点赞、删除与评论区）。
class AutumnLeapDetailScreen extends ConsumerStatefulWidget {
  const AutumnLeapDetailScreen({
    super.key,
    this.boardKey = 'leap',
    required this.pid,
    this.initialPost,
  });

  final String boardKey;
  final String pid;
  final AutumnLeapPost? initialPost;

  @override
  ConsumerState<AutumnLeapDetailScreen> createState() =>
      _AutumnLeapDetailScreenState();
}

class _AutumnLeapDetailScreenState
    extends ConsumerState<AutumnLeapDetailScreen> {
  final _commentCtrl = TextEditingController();
  final Set<int> _revealedMedia = {};
  AutumnLeapPost? _post;
  List<AutumnLeapComment> _comments = const [];
  String? _nextCommentAfter;
  bool _loading = true;
  bool _loadingMore = false;
  bool _sendingComment = false;
  String? _error;
  late String _commentRid;

  @override
  void initState() {
    super.initState();
    _post = widget.initialPost;
    _commentRid = JinhuanApiClient.newRequestId();
    Future<void>.microtask(_loadAll);
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final results = await Future.wait([
        api.getAutumnLeapPostDetail(widget.pid, boardKey: widget.boardKey),
        api.getAutumnLeapComments(widget.pid, boardKey: widget.boardKey),
      ]);
      final post = results[0] as AutumnLeapPost;
      final commentPage = results[1] as AutumnLeapCommentsPage;
      if (!mounted) return;
      setState(() {
        _post = post;
        _comments = commentPage.items;
        _nextCommentAfter = commentPage.next;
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
        _error = '读取帖子失败：$e';
      });
    }
  }

  Future<void> _loadMoreComments() async {
    final after = _nextCommentAfter;
    if (after == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await ref
          .read(jinhuanApiClientProvider)
          .getAutumnLeapComments(
            widget.pid,
            boardKey: widget.boardKey,
            after: after,
          );
      if (!mounted) return;
      setState(() {
        _comments = [..._comments, ...page.items];
        _nextCommentAfter = page.next;
        _loadingMore = false;
      });
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      _showToast(e.message);
    }
  }

  Future<void> _toggleLike() async {
    final post = _post;
    if (post == null) return;
    try {
      final res = await ref
          .read(jinhuanApiClientProvider)
          .setAutumnLeapPostLike(post.pid, !post.liked, boardKey: widget.boardKey);
      final updated = post.copyWith(liked: res.liked, likes: res.likes);
      if (!mounted) return;
      setState(() => _post = updated);
      ref
          .read(autumnProvider.notifier)
          .updateBoardPostInList(widget.boardKey, updated);
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  Future<void> _deletePost() async {
    final post = _post;
    if (post == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这篇跃进帖？'),
        content: const Text('附带的图片会一并删除，删除后无法恢复。'),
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
      await ref
          .read(jinhuanApiClientProvider)
          .deleteAutumnLeapPost(post.pid, boardKey: widget.boardKey);
      ref
          .read(autumnProvider.notifier)
          .removeBoardPostFromList(widget.boardKey, post.pid);
      if (!mounted) return;
      _showToast('已删除');
      Navigator.of(context).pop();
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  Future<void> _submitComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty || _sendingComment) return;
    setState(() => _sendingComment = true);
    try {
      await ref
          .read(jinhuanApiClientProvider)
          .postAutumnLeapComment(
            boardKey: widget.boardKey,
            pid: widget.pid,
            requestId: _commentRid,
            body: text,
          );
      _commentRid = JinhuanApiClient.newRequestId();
      _commentCtrl.clear();
      await _loadAll();
      if (_post != null) {
        ref
            .read(autumnProvider.notifier)
            .updateBoardPostInList(widget.boardKey, _post!);
      }
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } finally {
      if (mounted) setState(() => _sendingComment = false);
    }
  }

  Future<void> _deleteComment(AutumnLeapComment comment) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这条评论？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(jinhuanApiClientProvider)
          .deleteAutumnLeapComment(
            widget.pid,
            comment.cid,
            boardKey: widget.boardKey,
          );
      await _loadAll();
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  String _formatTime(int epoch, {required bool dateOnly}) {
    if (epoch <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(epoch * 1000).toLocal();
    final ymd =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    if (dateOnly) return ymd;
    return '$ymd ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openReportDialog(AutumnLeapConfig config, {String? cid}) async {
    if (config.reasons.isEmpty) {
      _showToast('当前栏目暂未配置举报原因');
      return;
    }
    String? selectedReason;
    final noteCtrl = TextEditingController();
    bool submitting = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(cid == null ? '举报这篇' : '举报评论'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (key, label) in config.reasons)
                  InkWell(
                    onTap: submitting
                        ? null
                        : () => setDialogState(() => selectedReason = key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            selectedReason == key
                                ? LucideIcons.circleDot
                                : LucideIcons.circle,
                            size: 17,
                            color: selectedReason == key
                                ? ctx.jinhuan.primary
                                : ctx.jinhuan.text3,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(label)),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    labelText: '补充说明（可选）',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: selectedReason == null || submitting
                  ? null
                  : () async {
                      setDialogState(() => submitting = true);
                      try {
                        final hidden = await ref
                            .read(jinhuanApiClientProvider)
                            .reportAutumnBoardItem(
                              boardKey: widget.boardKey,
                              pid: widget.pid,
                              reason: selectedReason!,
                              note: noteCtrl.text.trim(),
                              cid: cid,
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        _showToast(
                          hidden ? '已举报，内容已先隐藏等待处理' : '已举报，管理员会处理',
                        );
                        if (hidden && cid == null && mounted) {
                          ref
                              .read(autumnProvider.notifier)
                              .removeBoardPostFromList(
                                widget.boardKey,
                                widget.pid,
                              );
                          Navigator.of(context).pop();
                        }
                      } on JinhuanApiException catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() => submitting = false);
                        }
                        _showToast(e.message);
                      }
                    },
              child: Text(submitting ? '提交中…' : '提交举报'),
            ),
          ],
        ),
      ),
    );
    noteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final config = ref.watch(autumnProvider).boardState(widget.boardKey).config;
    final post = _post;

    return Scaffold(
      appBar: AppBar(
        title: Text(config?.label ?? '跃进'),
        actions: [
          if (post?.canDelete == true)
            IconButton(
              onPressed: _deletePost,
              icon: Icon(LucideIcons.trash2, size: 19, color: p.err),
              tooltip: '删除',
            ),
        ],
      ),
      body: _loading && post == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && post == null
          ? JinhuanEmptyState(
              title: '打不开这篇帖子',
              subtitle: _error,
              actionLabel: '重试',
              onAction: _loadAll,
            )
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadAll,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      children: [
                        if (post != null) _buildPostBody(context, post, config),
                        const SizedBox(height: 16),
                        JinhuanSectionHeader(
                          title: '评论 (${_comments.length})',
                          padding: const EdgeInsets.symmetric(vertical: 6),
                        ),
                        if (_comments.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Text(
                                '还没有评论，说说你的想法吧。',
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
                                        c.author?.name ??
                                            (c.op ? '匿名楼主' : '匿名'),
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: p.text,
                                        ),
                                      ),
                                      if (c.op && !c.anon) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.primarySoft,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            '楼主',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: p.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(width: 8),
                                      Text(
                                        _formatTime(c.at, dateOnly: c.anon),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: p.text3,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (!c.mine && config != null)
                                        TextButton(
                                          onPressed: () => _openReportDialog(
                                            config,
                                            cid: c.cid,
                                          ),
                                          style: TextButton.styleFrom(
                                            minimumSize: Size.zero,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                            ),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          child: Text(
                                            '举报',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: p.text3,
                                            ),
                                          ),
                                        ),
                                      if (c.canDelete)
                                        TextButton(
                                          onPressed: () => _deleteComment(c),
                                          style: TextButton.styleFrom(
                                            minimumSize: Size.zero,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                            ),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          child: Text(
                                            '删除',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: p.err,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    c.body,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.55,
                                      color: p.text,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        if (_nextCommentAfter != null)
                          Center(
                            child: OutlinedButton(
                              onPressed: _loadingMore
                                  ? null
                                  : _loadMoreComments,
                              child: Text(_loadingMore ? '加载中…' : '更多评论'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (post != null)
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
                              controller: _commentCtrl,
                              maxLines: 3,
                              minLines: 1,
                              maxLength: 2000,
                              decoration: InputDecoration(
                                hintText: post.mine && post.anon
                                    ? '将以「匿名楼主」身份回复…'
                                    : '说说你的想法…',
                                counterText: '',
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _sendingComment ? null : _submitComment,
                            child: Text(_sendingComment ? '…' : '发表'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildPostBody(
    BuildContext context,
    AutumnLeapPost post,
    AutumnLeapConfig? config,
  ) {
    final p = context.jinhuan;
    final catLabel = config?.categoryLabel(post.category) ?? post.category;
    final viewerItems = post.media.map((m) => m.toMemeMediaItem()).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              JinhuanTagChip(label: catLabel, compact: true, selected: true),
              for (final tag in post.autumnTags)
                JinhuanTagChip(label: tag.name, compact: true, showHash: true),
            ],
          ),
          const SizedBox(height: 10),
          Text(post.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            '${post.author?.name ?? '匿名'} · ${_formatTime(post.at, dateOnly: post.anon)}'
            '${post.mine && post.anon ? ' · 你的匿名帖' : ''}',
            style: TextStyle(fontSize: 12, color: p.text3),
          ),
          if (post.body != null && post.body!.isNotEmpty) ...[
            const SizedBox(height: 14),
            SelectableText(
              post.body!,
              style: TextStyle(fontSize: 15, height: 1.65, color: p.text),
            ),
          ],
          if (post.media.isNotEmpty) ...[
            const SizedBox(height: 14),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: post.media.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: post.media.length == 1 ? 1 : 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: post.media.length == 1 ? 1.4 : 1,
              ),
              itemBuilder: (context, index) {
                final m = post.media[index];
                final masked =
                    config?.isStrict == true && !_revealedMedia.contains(index);
                return GestureDetector(
                  onTap: () {
                    if (masked) {
                      setState(() => _revealedMedia.add(index));
                      return;
                    }
                    showJinhuanImageViewer(
                      context,
                      images: viewerItems,
                      initialIndex: index,
                      allowOriginal: false,
                    );
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        masked
                            ? ClipRect(
                                child: ImageFiltered(
                                  imageFilter: ui.ImageFilter.blur(
                                    sigmaX: 16,
                                    sigmaY: 16,
                                  ),
                                  child: Transform.scale(
                                    scale: 1.08,
                                    child: JinhuanMediaImage(
                                      sources: [m.u],
                                      fit: BoxFit.cover,
                                      decodeWidth: 320,
                                    ),
                                  ),
                                ),
                              )
                            : JinhuanMediaImage(
                                sources: [m.u],
                                fit: BoxFit.cover,
                                decodeWidth: 320,
                              ),
                        if (masked)
                          ColoredBox(
                            color: Colors.black.withValues(alpha: 0.2),
                            child: const Center(
                              child: Text(
                                '点击查看',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
          if (post.links.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              '附带资源',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final link in post.links) ...[
              InkWell(
                onTap: () {
                  final uri = Uri.tryParse(link.url);
                  if (uri != null) {
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.surface2,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.line),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.link2, size: 16, color: p.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              link.title,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: p.text,
                              ),
                            ),
                            if (link.note.isNotEmpty)
                              Text(
                                link.note,
                                style: TextStyle(fontSize: 12, color: p.text2),
                              ),
                            Text(
                              link.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: p.text3),
                            ),
                          ],
                        ),
                      ),
                      Icon(LucideIcons.externalLink, size: 14, color: p.text3),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ],
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _toggleLike,
                icon: Icon(
                  LucideIcons.heart,
                  size: 16,
                  color: post.liked ? p.like : p.text2,
                ),
                label: Text(
                  '${post.likes}',
                  style: TextStyle(color: post.liked ? p.like : p.text2),
                ),
              ),
              const Spacer(),
              if (!post.mine && config != null)
                TextButton.icon(
                  onPressed: () => _openReportDialog(config),
                  icon: Icon(LucideIcons.flag, size: 15, color: p.text2),
                  label: Text('举报', style: TextStyle(color: p.text2)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 跃进发帖页面（支持分类、匿名、资源链接与最多 9 张私密静图上传）。
class AutumnLeapComposeScreen extends ConsumerStatefulWidget {
  const AutumnLeapComposeScreen({
    super.key,
    this.boardKey = 'leap',
    required this.config,
  });

  final String boardKey;
  final AutumnLeapConfig config;

  @override
  ConsumerState<AutumnLeapComposeScreen> createState() =>
      _AutumnLeapComposeScreenState();
}

class _AutumnLeapComposeScreenState
    extends ConsumerState<AutumnLeapComposeScreen> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  final _linkUrlCtrl = TextEditingController();
  final _linkTitleCtrl = TextEditingController();
  final _linkNoteCtrl = TextEditingController();
  final _picker = ImagePicker();

  late String _category;
  late String _requestId;
  bool _anon = false;
  bool _submitting = false;
  bool _uploading = false;
  late final List<bool> _confirms = List<bool>.filled(
    widget.config.confirms.length,
    false,
  );
  final List<AutumnLeapLink> _links = [];
  final List<({Uint8List preview, Map<String, dynamic> payload})> _media = [];
  final Set<String> _selectedTagIds = {};

  @override
  void initState() {
    super.initState();
    _category = widget.config.categories.isNotEmpty
        ? widget.config.categories.first.$1
        : 'biz';
    _requestId = JinhuanApiClient.newRequestId();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _linkUrlCtrl.dispose();
    _linkTitleCtrl.dispose();
    _linkNoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_media.length >= 9 || _uploading) {
      _showToast('最多只能上传 9 张图片');
      return;
    }
    final files = await _picker.pickMultiImage(limit: 9 - _media.length);
    if (files.isEmpty) return;
    setState(() => _uploading = true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      for (final file in files) {
        if (_media.length >= 9) break;
        final bytes = await file.readAsBytes();
        if (bytes.length > 12 * 1024 * 1024) {
          _showToast('「${file.name}」超过 12MB 限制');
          continue;
        }
        int? w;
        int? h;
        try {
          final codec = await ui.instantiateImageCodec(bytes);
          final frame = await codec.getNextFrame();
          w = frame.image.width;
          h = frame.image.height;
          frame.image.dispose();
          codec.dispose();
        } on Object catch (e) {
          debugPrint('跃进图片尺寸探测失败：$e');
        }
        final res = await api.uploadAutumnLeapImage(
          boardKey: widget.boardKey,
          bytes: bytes,
          filename: file.name,
          nonce: JinhuanApiClient.newRequestId(),
        );
        final key = (res['key'] ?? '').toString();
        if (key.isEmpty) {
          throw const JinhuanApiException(message: '上传响应缺少文件 key');
        }
        if (!mounted) return;
        setState(() {
          _media.add((
            preview: bytes,
            payload: {'key': key, 'w': ?w, 'h': ?h},
          ));
        });
      }
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('上传图片失败：$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _addLink() {
    if (_links.length >= 8) {
      _showToast('最多附带 8 个资源链接');
      return;
    }
    final rawUrl = _linkUrlCtrl.text.trim();
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || !['http', 'https'].contains(uri.scheme)) {
      _showToast('请输入有效的 HTTP/HTTPS 链接');
      return;
    }
    setState(() {
      _links.add(
        AutumnLeapLink(
          url: rawUrl,
          title: _linkTitleCtrl.text.trim().isEmpty
              ? uri.host
              : _linkTitleCtrl.text.trim(),
          note: _linkNoteCtrl.text.trim(),
        ),
      );
      _linkUrlCtrl.clear();
      _linkTitleCtrl.clear();
      _linkNoteCtrl.clear();
    });
  }

  Future<void> _submit() async {
    if (_submitting || _uploading) return;
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    if (title.isEmpty) {
      _showToast('请填写标题');
      return;
    }
    if (body.isEmpty && _links.isEmpty && _media.isEmpty) {
      _showToast('请填写正文、资源或图片');
      return;
    }
    if (widget.config.isStrict && _confirms.any((checked) => !checked)) {
      _showToast('请先勾选全部发布确认项');
      return;
    }
    setState(() => _submitting = true);
    try {
      final pid = await ref
          .read(jinhuanApiClientProvider)
          .createAutumnLeapPost(
            boardKey: widget.boardKey,
            requestId: _requestId,
            title: title,
            body: body,
            category: _category,
            anon: _anon,
            links: _links,
            media: _media.map((e) => e.payload).toList(),
            autumnTagIds: _selectedTagIds.toList(),
            confirms: widget.config.isStrict ? _confirms : const [],
            rulesVersion: widget.config.isStrict
                ? widget.config.rulesVersion
                : null,
          );
      await ref
          .read(autumnProvider.notifier)
          .loadBoard(widget.boardKey, refresh: true);
      if (!mounted) return;
      _showToast('发布成功');
      Navigator.of(context).pop(pid);
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('发布失败：$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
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
    final p = context.jinhuan;
    final subtags = ref.watch(autumnProvider).subtags;

    return Scaffold(
      appBar: AppBar(
        title: Text('发布到${widget.config.label}'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: (_submitting || _uploading) ? null : _submit,
              child: Text(_submitting ? '发布中…' : '发布'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (widget.config.isStrict && widget.config.rules.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.err.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.err.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '发布规则',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: p.err,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final rule in widget.config.rules)
                    Text(
                      '· $rule',
                      style: TextStyle(fontSize: 12.5, height: 1.5, color: p.text),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (k, label) in widget.config.categories)
                JinhuanTagChip(
                  label: label,
                  selected: _category == k,
                  onTap: () => setState(() => _category = k),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titleCtrl,
            maxLength: 80,
            decoration: const InputDecoration(labelText: '标题'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bodyCtrl,
            maxLines: 8,
            minLines: 5,
            maxLength: 20000,
            decoration: const InputDecoration(
              labelText: '正文',
              hintText: '分享你的真实体会或值得收藏的资源…',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('图片（最多 9 张，仅静图）', style: TextStyle(fontSize: 13.5)),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: _uploading ? null : _pickImages,
                icon: _uploading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.imagePlus, size: 15),
                label: Text(_uploading ? '上传中…' : '添加图片'),
              ),
            ],
          ),
          if (_media.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _media.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) => Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        _media[idx].preview,
                        width: 76,
                        height: 76,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () => setState(() => _media.removeAt(idx)),
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            LucideIcons.x,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const JinhuanSectionHeader(
            title: '附带资源链接（可选，最多 8 个）',
            padding: EdgeInsets.symmetric(vertical: 4),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.line),
            ),
            child: Column(
              children: [
                TextField(
                  controller: _linkUrlCtrl,
                  decoration: const InputDecoration(
                    labelText: '资源链接',
                    hintText: 'https://...',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _linkTitleCtrl,
                        decoration: const InputDecoration(labelText: '资源名称'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _linkNoteCtrl,
                        decoration: const InputDecoration(labelText: '一句话说明'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: _addLink,
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: const Text('添加到列表'),
                  ),
                ),
                if (_links.isNotEmpty) ...[
                  const Divider(),
                  for (var i = 0; i < _links.length; i++)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(_links[i].title),
                      subtitle: Text(
                        _links[i].url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        onPressed: () => setState(() => _links.removeAt(i)),
                        icon: const Icon(LucideIcons.x, size: 16),
                      ),
                    ),
                ],
              ],
            ),
          ),
          if (subtags.isNotEmpty) ...[
            const SizedBox(height: 14),
            const JinhuanSectionHeader(
              title: '细分标签（可选）',
              padding: EdgeInsets.symmetric(vertical: 4),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in subtags)
                  JinhuanTagChip(
                    label: t.name,
                    compact: true,
                    selected: _selectedTagIds.contains(t.id),
                    onTap: () {
                      setState(() {
                        if (!_selectedTagIds.add(t.id)) {
                          _selectedTagIds.remove(t.id);
                        }
                      });
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _anon,
            onChanged: (v) => setState(() => _anon = v),
            title: const Text('匿名发布'),
            subtitle: const Text('时间只显示到天，你在本帖下的评论将显示为「匿名楼主」'),
          ),
          if (widget.config.isStrict) ...[
            const SizedBox(height: 6),
            for (var i = 0; i < widget.config.confirms.length; i++)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _confirms[i],
                onChanged: (v) => setState(() => _confirms[i] = v ?? false),
                title: Text(
                  widget.config.confirms[i],
                  style: const TextStyle(fontSize: 13),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// 秋叶栏目待处理举报队列页（仅版主/管理员可见，对应 `/autumn/<key>/reports`）。
class AutumnBoardReportsScreen extends ConsumerStatefulWidget {
  const AutumnBoardReportsScreen({
    super.key,
    required this.boardKey,
    required this.boardLabel,
  });

  final String boardKey;
  final String boardLabel;

  @override
  ConsumerState<AutumnBoardReportsScreen> createState() =>
      _AutumnBoardReportsScreenState();
}

class _AutumnBoardReportsScreenState
    extends ConsumerState<AutumnBoardReportsScreen> {
  AutumnReportsPage? _page;
  bool _loading = true;
  String? _error;
  final Set<String> _revealedMediaKeys = {};
  final Map<String, String> _revealedAuthors = {};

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
      final page = await ref
          .read(jinhuanApiClientProvider)
          .getAutumnBoardReports(widget.boardKey);
      if (!mounted) return;
      setState(() {
        _page = page;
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
        _error = '读取举报列表失败：$e';
      });
    }
  }

  Future<void> _resolve(AutumnReportItem item, String action) async {
    if (action == 'remove') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('移除这条内容？'),
          content: const Text('移除后无法恢复。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('确认移除'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await ref
          .read(jinhuanApiClientProvider)
          .resolveAutumnBoardReport(
            boardKey: widget.boardKey,
            reportId: item.id,
            action: action,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已处理')));
      await _load();
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _revealAuthor(AutumnReportItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('查看匿名作者？'),
        content: const Text('本次查看会留下操作记录。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('查看'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final author = await ref
          .read(jinhuanApiClientProvider)
          .revealAutumnBoardReportAuthor(
            boardKey: widget.boardKey,
            reportId: item.id,
          );
      if (!mounted) return;
      setState(() {
        _revealedAuthors[item.id] = '${author.name}（@${author.username}）';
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
    final page = _page;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.boardLabel} · 处理举报')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || page == null
          ? JinhuanEmptyState(
              title: '暂时打不开举报列表',
              subtitle: _error,
              actionLabel: '重试',
              onAction: _load,
            )
          : page.items.isEmpty
          ? const JinhuanEmptyState(
              title: '没有待处理的举报',
              icon: LucideIcons.checkCircle2,
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                itemCount: page.items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final r = page.items[index];
                  final revealedAuthor = _revealedAuthors[r.id];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              r.reason,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: p.text,
                              ),
                            ),
                            Text(
                              '${r.kind == 'post' ? '帖子' : '评论'} · 举报人 ${r.reporter}',
                              style: TextStyle(fontSize: 12, color: p.text3),
                            ),
                            if (r.hidden)
                              JinhuanTagChip(label: '已先隐藏', compact: true),
                          ],
                        ),
                        if (r.note.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            '说明：${r.note}',
                            style: TextStyle(fontSize: 12.5, color: p.text2),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: p.surface2,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (r.title.isNotEmpty)
                                Text(
                                  r.title,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: p.text,
                                  ),
                                ),
                              if (r.body.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  r.body,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.5,
                                    color: p.text,
                                  ),
                                ),
                              ],
                              if (r.media.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (var i = 0; i < r.media.length; i++)
                                      Builder(
                                        builder: (_) {
                                          final key = '${r.id}_$i';
                                          final shown = _revealedMediaKeys
                                              .contains(key);
                                          return GestureDetector(
                                            onTap: () => setState(
                                              () => _revealedMediaKeys.add(key),
                                            ),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: SizedBox(
                                                width: 78,
                                                height: 78,
                                                child: Stack(
                                                  fit: StackFit.expand,
                                                  children: [
                                                    shown
                                                        ? JinhuanMediaImage(
                                                            sources: [
                                                              r.media[i].u,
                                                            ],
                                                            fit: BoxFit.cover,
                                                            decodeWidth: 160,
                                                          )
                                                        : ClipRect(
                                                            child:
                                                                ImageFiltered(
                                                                  imageFilter:
                                                                      ui.ImageFilter.blur(
                                                                        sigmaX:
                                                                            14,
                                                                        sigmaY:
                                                                            14,
                                                                      ),
                                                                  child: JinhuanMediaImage(
                                                                    sources: [
                                                                      r
                                                                          .media[i]
                                                                          .u,
                                                                    ],
                                                                    fit: BoxFit
                                                                        .cover,
                                                                    decodeWidth:
                                                                        160,
                                                                  ),
                                                                ),
                                                          ),
                                                    if (!shown)
                                                      ColoredBox(
                                                        color: Colors.black
                                                            .withValues(
                                                              alpha: 0.25,
                                                            ),
                                                        child: const Center(
                                                          child: Text(
                                                            '查看',
                                                            style: TextStyle(
                                                              color:
                                                                  Colors.white,
                                                              fontSize: 11,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (r.anon &&
                                page.owner &&
                                revealedAuthor == null)
                              TextButton(
                                onPressed: () => _revealAuthor(r),
                                child: const Text('查看匿名作者'),
                              )
                            else if (revealedAuthor != null)
                              Expanded(
                                child: Text(
                                  '作者：$revealedAuthor',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.primary,
                                  ),
                                ),
                              ),
                            const Spacer(),
                            OutlinedButton(
                              onPressed: () => _resolve(r, 'keep'),
                              child: const Text('保留'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => _resolve(r, 'remove'),
                              child: const Text('移除'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}
