import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/network/jinhuan_api_modules_ext.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/bottles_model.dart';
import '../../data/repositories/session_repository.dart';
import 'bottle_widgets.dart';
import 'bottles_controller.dart';

/// 漂流瓶详情与回信页（支持分页加载回信、实名/匿名回信、表情面板与图片附件）。
class BottleDetailScreen extends ConsumerStatefulWidget {
  const BottleDetailScreen({
    super.key,
    required this.bottleId,
    this.initialBottle,
    this.justDrawn = false,
  });

  final int bottleId;
  final BottleItem? initialBottle;
  final bool justDrawn;

  @override
  ConsumerState<BottleDetailScreen> createState() => _BottleDetailScreenState();
}

class _BottleDetailScreenState extends ConsumerState<BottleDetailScreen> {
  final _replyController = TextEditingController();
  final _anonNickController = TextEditingController();
  final _picker = ImagePicker();

  BottleItem? _bottle;
  List<BottleReplyItem> _replies = const [];
  int? _nextReplyAfter;
  BottleRollIdentity? _myAlias;
  BottleReplyItem? _replyTo;

  bool _loading = true;
  bool _loadingMore = false;
  bool _sendingReply = false;
  bool _anonReply = false;
  String _anonAvatar = '';
  bool _showEmoji = false;
  String? _error;
  late String _replyOp;

  final List<({Uint8List preview, BottleUploadPayload payload})> _replyMedia = [];
  bool _uploadingMedia = false;

  @override
  void initState() {
    super.initState();
    _bottle = widget.initialBottle;
    _replyOp = JinhuanApiClient.newRequestId();
    final home = ref.read(bottlesProvider).home;
    if (home != null) {
      _anonNickController.text = home.nick;
      _anonAvatar = home.avatar;
    }
    Future<void>.microtask(_loadDetail);
  }

  @override
  void dispose() {
    _replyController.dispose();
    _anonNickController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final detail = await api.getBottleDetail(widget.bottleId);
      if (!mounted) return;
      setState(() {
        _bottle = detail.bottle;
        _replies = detail.replies;
        _nextReplyAfter = detail.next;
        _myAlias = detail.myAlias;
        _loading = false;
      });
      ref.read(bottlesProvider.notifier).updateBottleInLists(detail.bottle);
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
        _error = '读取瓶子详情失败：$e';
      });
    }
  }

  Future<void> _loadMoreReplies() async {
    final after = _nextReplyAfter;
    if (after == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await ref
          .read(jinhuanApiClientProvider)
          .getBottleReplies(widget.bottleId, after: after);
      if (!mounted) return;
      setState(() {
        _replies = [..._replies, ...page.replies];
        _nextReplyAfter = page.next;
        _loadingMore = false;
      });
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      _showToast(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      _showToast('加载更多回信失败：$e');
    }
  }

  Future<void> _toggleReaction(String action, bool current) async {
    final bottle = _bottle;
    if (bottle == null) return;
    try {
      final updated = await ref
          .read(jinhuanApiClientProvider)
          .toggleBottleReaction(id: bottle.id, action: action, on: !current);
      if (!mounted) return;
      setState(() => _bottle = updated);
      ref.read(bottlesProvider.notifier).updateBottleInLists(updated);
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('操作失败：$e');
    }
  }

  Future<void> _toggleBadge() async {
    final bottle = _bottle;
    if (bottle == null) return;
    try {
      final updated = await ref
          .read(jinhuanApiClientProvider)
          .setBottleBadgeVisible(bottle.id, !(bottle.showBadge == true));
      if (!mounted) return;
      setState(() => _bottle = updated);
      ref.read(bottlesProvider.notifier).updateBottleInLists(updated);
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  Future<void> _deleteBottle() async {
    final bottle = _bottle;
    if (bottle == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这个漂流瓶？'),
        content: const Text('删除后无法恢复，今日次数与已付 D 币不会退回。'),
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
      await ref.read(jinhuanApiClientProvider).deleteBottle(bottle.id);
      ref.read(bottlesProvider.notifier).removeBottleFromLists(bottle.id);
      if (!mounted) return;
      _showToast('已删除');
      Navigator.of(context).pop();
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  Future<void> _reportBottle() async {
    final bottle = _bottle;
    if (bottle == null) return;
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('举报漂流瓶'),
        content: TextField(
          controller: ctrl,
          maxLength: 100,
          decoration: const InputDecoration(hintText: '填写举报原因（可选）'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('提交举报'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (reason == null) return;
    try {
      await ref
          .read(jinhuanApiClientProvider)
          .reportBottle(bottle.id, reason: reason);
      _showToast('举报已提交，感谢反馈');
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  Future<void> _rollAnonReplyIdentity() async {
    try {
      final rolled = await ref
          .read(jinhuanApiClientProvider)
          .rollBottleIdentity();
      if (!mounted) return;
      setState(() {
        _anonNickController.text = rolled.nick;
        _anonAvatar = rolled.avatar;
      });
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  Future<void> _pickReplyImage() async {
    if (_replyMedia.length >= 3 || _uploadingMedia) {
      _showToast('每封回信最多附带 3 张图片');
      return;
    }
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (bytes.length > 20 * 1024 * 1024) {
      _showToast('图片超过 20MB 上限');
      return;
    }
    setState(() => _uploadingMedia = true);
    try {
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
        debugPrint('回信图片尺寸探测失败：$e');
      }

      final res = await ref
          .read(jinhuanApiClientProvider)
          .uploadBottleMedia(
            bytes: bytes,
            filename: picked.name,
            nonce: JinhuanApiClient.newRequestId(),
          );
      final key = (res['key'] ?? '').toString();
      if (key.isEmpty) {
        throw const JinhuanApiException(message: '图片上传失败');
      }
      if (!mounted) return;
      setState(() {
        _replyMedia.add((
          preview: bytes,
          payload: BottleUploadPayload(key: key, w: w, h: h),
        ));
      });
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('上传图片失败：$e');
    } finally {
      if (mounted) setState(() => _uploadingMedia = false);
    }
  }

  Future<void> _sendReply() async {
    final bottle = _bottle;
    if (bottle == null || _sendingReply) return;
    final text = _replyController.text.trim();
    if (text.isEmpty && _replyMedia.isEmpty) {
      _showToast('写点回信内容再寄出吧');
      return;
    }
    setState(() => _sendingReply = true);
    try {
      final useAnon = _anonReply && !bottle.mine;
      final reply = await ref
          .read(jinhuanApiClientProvider)
          .sendBottleReply(
            bottleId: bottle.id,
            op: _replyOp,
            body: _replyController.text,
            anon: useAnon,
            nick: useAnon && _myAlias == null
                ? _anonNickController.text.trim()
                : null,
            avatar: useAnon && _myAlias == null ? _anonAvatar : null,
            replyTo: _replyTo?.id,
            asHost: bottle.mine,
            media: _replyMedia.map((e) => e.payload).toList(),
          );
      if (!mounted) return;
      setState(() {
        _replies = [..._replies, reply];
        if (useAnon && _myAlias == null && reply.user?.anon == true) {
          _myAlias = BottleRollIdentity(
            nick: reply.user!.name,
            avatar: reply.user!.avatar ?? _anonAvatar,
          );
        }
        _replyOp = JinhuanApiClient.newRequestId();
        _replyController.clear();
        _replyMedia.clear();
        _replyTo = null;
        _showEmoji = false;
      });
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('寄出回信失败：$e');
    } finally {
      if (mounted) setState(() => _sendingReply = false);
    }
  }

  Future<void> _deleteReply(BottleReplyItem reply) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这封回信？'),
        content: const Text('删除后无法恢复。'),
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
      await ref.read(jinhuanApiClientProvider).deleteBottleReply(reply.id);
      if (!mounted) return;
      setState(() {
        _replies = _replies.where((item) => item.id != reply.id).toList();
      });
      _showToast('回信已删除');
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    }
  }

  void _insertEmoji(String token) {
    final text = _replyController.text;
    final sel = _replyController.selection;
    final start = sel.isValid && sel.start >= 0 ? sel.start : text.length;
    final end = sel.isValid && sel.end >= 0 ? sel.end : text.length;
    _replyController.value = TextEditingValue(
      text: text.replaceRange(start, end, token),
      selection: TextSelection.collapsed(offset: start + token.length),
    );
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
    final currentUser = ref.watch(sessionProvider).currentUser;
    final bottle = _bottle;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.justDrawn
              ? '捞到一个漂流瓶'
              : (bottle?.mine == true ? '我的漂流瓶' : '漂流瓶详情'),
        ),
      ),
      body: _loading && bottle == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && bottle == null
          ? JinhuanEmptyState(
              title: '暂时打不开这个瓶子',
              subtitle: _error,
              icon: LucideIcons.mailX,
              actionLabel: '重试',
              onAction: _loadDetail,
            )
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadDetail,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      children: [
                        if (bottle != null)
                          BottleCard(
                            bottle: bottle,
                            isDetail: true,
                            onToggleLike: () =>
                                _toggleReaction('like', bottle.liked),
                            onTogglePoop: () =>
                                _toggleReaction('poop', bottle.pooped),
                            onToggleKeep: () =>
                                _toggleReaction('keep', bottle.kept),
                            onToggleBadge: _toggleBadge,
                            onReport: bottle.mine ? null : _reportBottle,
                            onDelete: (bottle.mine || currentUser.isAdmin)
                                ? _deleteBottle
                                : null,
                          ),
                        const SizedBox(height: 16),
                        JinhuanSectionHeader(
                          title: '回信 (${_replies.length})',
                          padding: const EdgeInsets.symmetric(vertical: 6),
                        ),
                        if (_replies.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                '还没有回信，写下第一封回信吧。',
                                style: TextStyle(color: p.text3),
                              ),
                            ),
                          )
                        else
                          for (final reply in _replies) ...[
                            _buildReplyTile(context, bottle!, reply, currentUser.isAdmin),
                            const SizedBox(height: 10),
                          ],
                        if (_nextReplyAfter != null)
                          Center(
                            child: OutlinedButton(
                              onPressed: _loadingMore ? null : _loadMoreReplies,
                              child: Text(_loadingMore ? '加载中…' : '加载更多回信'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (bottle != null && bottle.state == 'ok')
                  _buildReplyComposer(context, bottle),
              ],
            ),
    );
  }

  Widget _buildReplyTile(
    BuildContext context,
    BottleItem bottle,
    BottleReplyItem reply,
    bool isAdmin,
  ) {
    final p = context.jinhuan;
    final displayName = reply.user?.name ?? '瓶主';
    final isAnon = reply.user?.anon == true;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BottleAvatar(
                avatarUrl: reply.user?.avatar,
                fallbackText: displayName,
                size: 30,
                isPixel: isAnon,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      displayName,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                    if (reply.host)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.primarySoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          reply.mine ? '瓶主（我）' : '瓶主',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: p.primary,
                          ),
                        ),
                      ),
                    Text(
                      reply.day,
                      style: TextStyle(fontSize: 11.5, color: p.text3),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _replyTo = reply),
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text('回复', style: TextStyle(fontSize: 12, color: p.text3)),
              ),
              if (reply.mine || isAdmin)
                TextButton(
                  onPressed: () => _deleteReply(reply),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text('删除', style: TextStyle(fontSize: 12, color: p.err)),
                ),
            ],
          ),
          if (reply.replyTo != null) ...[
            const SizedBox(height: 6),
            Text(
              '回复 ${reply.replyTo!.name}',
              style: TextStyle(fontSize: 12, color: p.primary),
            ),
          ],
          if (reply.body.isNotEmpty) ...[
            const SizedBox(height: 6),
            JinhuanReplyText(
              text: reply.body,
              stickerSize: 20,
              stylePresets: false,
              style: TextStyle(fontSize: 14, height: 1.5, color: p.text),
            ),
          ],
          if (reply.media.isNotEmpty) ...[
            const SizedBox(height: 8),
            BottleMediaGrid(
              media: reply.media,
              heroPrefix: 'bottle-reply-${reply.id}',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReplyComposer(BuildContext context, BottleItem bottle) {
    final p = context.jinhuan;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!bottle.mine)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          JinhuanTagChip(
                            label: '实名回信',
                            compact: true,
                            selected: !_anonReply,
                            onTap: () => setState(() => _anonReply = false),
                          ),
                          const SizedBox(width: 6),
                          JinhuanTagChip(
                            label: '匿名回信',
                            compact: true,
                            selected: _anonReply,
                            onTap: () {
                              setState(() => _anonReply = true);
                              if (_myAlias == null && _anonAvatar.isEmpty) {
                                _rollAnonReplyIdentity();
                              }
                            },
                          ),
                          if (_anonReply && _myAlias != null) ...[
                            const SizedBox(width: 8),
                            BottleAvatar(
                              avatarUrl: _myAlias!.avatar,
                              fallbackText: _myAlias!.nick,
                              size: 22,
                              isPixel: true,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _myAlias!.nick,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: p.text2),
                              ),
                            ),
                          ],
                          if (_anonReply && _myAlias == null) ...[
                            const Spacer(),
                            TextButton(
                              onPressed: _rollAnonReplyIdentity,
                              style: TextButton.styleFrom(
                                minimumSize: Size.zero,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                              ),
                              child: const Text(
                                '换随机身份',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (_replyTo != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Text(
                            '正在回复 ${_replyTo!.user?.name ?? '瓶主'}',
                            style: TextStyle(fontSize: 12, color: p.primary),
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => setState(() => _replyTo = null),
                            child: Icon(
                              LucideIcons.x,
                              size: 14,
                              color: p.text3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_replyMedia.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: SizedBox(
                        height: 54,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _replyMedia.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 6),
                          itemBuilder: (_, idx) => Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  _replyMedia[idx].preview,
                                  width: 54,
                                  height: 54,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 2,
                                right: 2,
                                child: GestureDetector(
                                  onTap: () => setState(
                                    () => _replyMedia.removeAt(idx),
                                  ),
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.65,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      LucideIcons.x,
                                      size: 11,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          FocusScope.of(context).unfocus();
                          setState(() => _showEmoji = !_showEmoji);
                        },
                        icon: Icon(
                          LucideIcons.smile,
                          size: 20,
                          color: _showEmoji ? p.primary : p.text2,
                        ),
                      ),
                      IconButton(
                        onPressed: _uploadingMedia ? null : _pickReplyImage,
                        icon: _uploadingMedia
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(LucideIcons.image, size: 20, color: p.text2),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _replyController,
                          maxLines: 3,
                          minLines: 1,
                          decoration: InputDecoration(
                            hintText: bottle.mine && bottle.anon
                                ? '以瓶主身份回信（保持匿名）'
                                : (_anonReply ? '匿名写一封回信…' : '写一封回信…'),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _sendingReply ? null : _sendReply,
                        child: Text(_sendingReply ? '…' : '寄出'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_showEmoji)
              JinhuanEmojiPickerBoard(onPick: _insertEmoji, height: 240),
          ],
        ),
      ),
    );
  }
}
