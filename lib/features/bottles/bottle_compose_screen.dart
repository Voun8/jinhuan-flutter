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

/// 待上传的漂流瓶附件条目。
class _PendingBottleAttachment {
  _PendingBottleAttachment({
    required this.filename,
    required this.isVideo,
    this.previewBytes,
  });

  final String filename;
  final bool isVideo;
  final Uint8List? previewBytes;
  BottleUploadPayload? uploaded;
  String? error;
  bool uploading = true;
}

/// 扔漂流瓶页面（纯原生表单，支持匿名/实名、随机摇身份、表情面板、图片/GIF/视频上传）。
class BottleComposeScreen extends ConsumerStatefulWidget {
  const BottleComposeScreen({super.key});

  @override
  ConsumerState<BottleComposeScreen> createState() =>
      _BottleComposeScreenState();
}

class _BottleComposeScreenState extends ConsumerState<BottleComposeScreen> {
  final _bodyController = TextEditingController();
  final _nickController = TextEditingController();
  final _picker = ImagePicker();
  final _attachments = <_PendingBottleAttachment>[];

  late String _opId;
  String _mood = '';
  int _days = 30;
  bool _anon = true;
  bool _showBadge = true;
  bool _mini = true;
  String _avatar = '';
  bool _showEmojiBoard = false;
  bool _rolling = false;
  bool _submitting = false;

  static final _stickerCountPattern = RegExp(r'\[[a-z0-9_-]+:[a-z0-9_.-]+\]');

  @override
  void initState() {
    super.initState();
    _opId = JinhuanApiClient.newRequestId();
    final home = ref.read(bottlesProvider).home;
    if (home != null) {
      _days = home.defaultDays;
      _nickController.text = home.nick;
      _avatar = home.avatar;
    } else {
      Future<void>.microtask(_rollBoth);
    }
  }

  @override
  void dispose() {
    _bodyController.dispose();
    _nickController.dispose();
    super.dispose();
  }

  int get _countedLength {
    final normalized = _bodyController.text.trim().replaceAll(
      _stickerCountPattern,
      '□',
    );
    return normalized.characters.length;
  }

  Future<void> _rollBoth({bool nickOnly = false, bool avatarOnly = false}) async {
    if (_rolling) return;
    setState(() => _rolling = true);
    try {
      final identity = await ref
          .read(jinhuanApiClientProvider)
          .rollBottleIdentity();
      if (!mounted) return;
      setState(() {
        if (!avatarOnly) _nickController.text = identity.nick;
        if (!nickOnly) _avatar = identity.avatar;
      });
    } on JinhuanApiException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('摇身份失败：$e');
    } finally {
      if (mounted) setState(() => _rolling = false);
    }
  }

  void _insertEmojiToken(String token) {
    final text = _bodyController.text;
    final selection = _bodyController.selection;
    final start = selection.isValid && selection.start >= 0
        ? selection.start
        : text.length;
    final end = selection.isValid && selection.end >= 0
        ? selection.end
        : text.length;
    final updated = text.replaceRange(start, end, token);
    _bodyController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    setState(() {});
  }

  Future<void> _pickImages() async {
    if (_attachments.length >= 9) {
      _showToast('最多只能附带 9 个图片或视频');
      return;
    }
    final picked = await _picker.pickMultiImage(limit: 9 - _attachments.length);
    if (picked.isEmpty) return;
    for (final file in picked) {
      if (_attachments.length >= 9) break;
      await _uploadImageFile(file);
    }
  }

  Future<void> _pickVideo() async {
    if (_attachments.length >= 9) {
      _showToast('最多只能附带 9 个图片或视频');
      return;
    }
    final video = await _picker.pickVideo(source: ImageSource.gallery);
    if (video == null) return;
    // 漂流瓶服务端 `checkMedia` 强制要求视频携带封面图 key。
    if (!mounted) return;
    _showToast('请再选择一张静图作为视频封面');
    final poster = await _picker.pickImage(source: ImageSource.gallery);
    if (poster == null) return;
    await _uploadVideoWithPoster(video, poster);
  }

  Future<void> _uploadImageFile(XFile file) async {
    final bytes = await file.readAsBytes();
    if (bytes.length > 20 * 1024 * 1024) {
      _showToast('「${file.name}」超过 20MB 上限');
      return;
    }
    final item = _PendingBottleAttachment(
      filename: file.name,
      isVideo: false,
      previewBytes: bytes,
    );
    setState(() => _attachments.add(item));
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final dims = await _probeImageSize(bytes);
      final res = await api.uploadBottleMedia(
        bytes: bytes,
        filename: file.name,
        nonce: JinhuanApiClient.newRequestId(),
      );
      final key = (res['key'] ?? '').toString();
      if (key.isEmpty) {
        throw const JinhuanApiException(message: '上传响应缺少文件标识');
      }
      if (!mounted) return;
      setState(() {
        item.uploaded = BottleUploadPayload(
          key: key,
          w: dims?.width,
          h: dims?.height,
        );
        item.uploading = false;
      });
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      setState(() {
        item.error = e.message;
        item.uploading = false;
      });
      _showToast(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        item.error = '$e';
        item.uploading = false;
      });
      _showToast('图片上传失败：$e');
    }
  }

  Future<void> _uploadVideoWithPoster(XFile video, XFile poster) async {
    final videoBytes = await video.readAsBytes();
    final posterBytes = await poster.readAsBytes();
    if (videoBytes.length > 20 * 1024 * 1024) {
      _showToast('视频超过 20MB 上限');
      return;
    }
    final item = _PendingBottleAttachment(
      filename: video.name,
      isVideo: true,
      previewBytes: posterBytes,
    );
    setState(() => _attachments.add(item));
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final dims = await _probeImageSize(posterBytes);
      final results = await Future.wait([
        api.uploadBottleMedia(
          bytes: videoBytes,
          filename: video.name,
          nonce: JinhuanApiClient.newRequestId(),
        ),
        api.uploadBottleMedia(
          bytes: posterBytes,
          filename: poster.name,
          nonce: JinhuanApiClient.newRequestId(),
        ),
      ]);
      final videoKey = (results[0]['key'] ?? '').toString();
      final posterKey = (results[1]['key'] ?? '').toString();
      if (videoKey.isEmpty || posterKey.isEmpty) {
        throw const JinhuanApiException(message: '视频或封面上传失败');
      }
      if (!mounted) return;
      setState(() {
        item.uploaded = BottleUploadPayload(
          key: videoKey,
          poster: posterKey,
          w: dims?.width,
          h: dims?.height,
        );
        item.uploading = false;
      });
    } on JinhuanApiException catch (e) {
      if (!mounted) return;
      setState(() {
        item.error = e.message;
        item.uploading = false;
      });
      _showToast(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        item.error = '$e';
        item.uploading = false;
      });
      _showToast('视频上传失败：$e');
    }
  }

  Future<({int width, int height})?> _probeImageSize(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final size = (width: frame.image.width, height: frame.image.height);
      frame.image.dispose();
      codec.dispose();
      return size;
    } on Object catch (e) {
      debugPrint('漂流瓶图片尺寸探测失败：$e');
      return null;
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final home = ref.read(bottlesProvider).home;
    final maxLen = home?.max ?? 500;
    final text = _bodyController.text.trim();
    if (text.isEmpty && _attachments.isEmpty) {
      _showToast('写点什么或附带一张图片再扔吧');
      return;
    }
    if (_countedLength > maxLen) {
      _showToast('内容超出 $maxLen 字上限');
      return;
    }
    if (_attachments.any((a) => a.uploading)) {
      _showToast('还有附件正在上传，请稍候');
      return;
    }
    if (_attachments.any((a) => a.error != null || a.uploaded == null)) {
      _showToast('请先移除上传失败的附件');
      return;
    }

    final price = home?.throwPrice;
    if (price == null && home != null) {
      _showToast('今天的扔瓶子次数已经用完了，明天再来吧');
      return;
    }
    if (price != null && price > 0) {
      final ok = await _confirmPaidThrow(price);
      if (!ok) return;
    }

    setState(() => _submitting = true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final result = await api.throwBottle(
        op: _opId,
        body: _bodyController.text,
        mood: _mood,
        days: _days,
        anon: _anon,
        nick: _anon ? _nickController.text.trim() : null,
        avatar: _anon ? _avatar : null,
        showBadge: _showBadge,
        mini: _mini,
        price: price,
        media: _attachments
            .map((a) => a.uploaded)
            .whereType<BottleUploadPayload>()
            .toList(),
      );
      ref.read(bottlesProvider.notifier).applyThrownBottle(result);
      if (!mounted) return;
      _showToast('瓶子已经漂进海里啦');
      Navigator.of(context).pop(result.bottle);
    } on JinhuanApiException catch (e) {
      if (e.code == 'price' || e.statusCode == 409) {
        await ref.read(bottlesProvider.notifier).loadHome();
      }
      _showToast(e.message);
    } catch (e) {
      _showToast('扔瓶子失败：$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<bool> _confirmPaidThrow(int price) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认付费扔瓶子'),
        content: Text('今日免费次数已用完，本次扔瓶子将扣除 $price D币。确定继续吗？'),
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
    return confirmed == true;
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
    final state = ref.watch(bottlesProvider);
    final home = state.home;
    final user = ref.watch(sessionProvider).currentUser;
    final maxLen = home?.max ?? 500;
    final moods =
        home?.moods ?? const ['平静', '开心', '想念', '难过', '迷茫', '期待', '疲惫', '感悟'];
    final daysList = home?.days ?? const [1, 3, 7, 15, 30, 90];
    final throwPrice = home?.throwPrice ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('扔一个漂流瓶'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: Text(
                _submitting
                    ? '扔出中…'
                    : (throwPrice > 0 ? '扔出 ($throwPrice D币)' : '扔进海里'),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
                    border: Border.all(color: p.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _bodyController,
                        maxLines: 7,
                        minLines: 5,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: '心情、句子、想法都可以装进瓶子里…',
                          border: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      if (_attachments.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _attachments.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final item = _attachments[index];
                              return Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 76,
                                      height: 76,
                                      color: p.surface2,
                                      child: item.previewBytes != null
                                          ? Image.memory(
                                              item.previewBytes!,
                                              fit: BoxFit.cover,
                                            )
                                          : Icon(
                                              item.isVideo
                                                  ? LucideIcons.video
                                                  : LucideIcons.image,
                                              color: p.text3,
                                            ),
                                    ),
                                  ),
                                  if (item.uploading)
                                    Positioned.fill(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.45,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: const Center(
                                          child: SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (item.error != null)
                                    Positioned.fill(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: p.err.withValues(alpha: 0.72),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: const Text(
                                          '失败',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: GestureDetector(
                                      onTap: () => setState(
                                        () => _attachments.removeAt(index),
                                      ),
                                      child: Container(
                                        width: 20,
                                        height: 20,
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.65,
                                          ),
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
                              );
                            },
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          IconButton(
                            onPressed: () {
                              FocusScope.of(context).unfocus();
                              setState(
                                () => _showEmojiBoard = !_showEmojiBoard,
                              );
                            },
                            icon: Icon(
                              LucideIcons.smile,
                              size: 20,
                              color: _showEmojiBoard ? p.primary : p.text2,
                            ),
                            tooltip: '插入表情',
                          ),
                          IconButton(
                            onPressed: _pickImages,
                            icon: Icon(
                              LucideIcons.image,
                              size: 20,
                              color: p.text2,
                            ),
                            tooltip: '添加图片/GIF',
                          ),
                          IconButton(
                            onPressed: _pickVideo,
                            icon: Icon(
                              LucideIcons.video,
                              size: 20,
                              color: p.text2,
                            ),
                            tooltip: '添加视频',
                          ),
                          const Spacer(),
                          Text(
                            '$_countedLength / $maxLen',
                            style: TextStyle(
                              fontSize: 12,
                              color: _countedLength > maxLen ? p.err : p.text3,
                              fontWeight: _countedLength > maxLen
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const JinhuanSectionHeader(
                  title: '身份设置',
                  padding: EdgeInsets.symmetric(vertical: 6),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    JinhuanTagChip(
                      label: '匿名漂流',
                      selected: _anon,
                      onTap: () => setState(() => _anon = true),
                    ),
                    JinhuanTagChip(
                      label: '实名发布',
                      selected: !_anon,
                      onTap: () => setState(() => _anon = false),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(JinhuanColors.radiusCard),
                    border: Border.all(color: p.line),
                  ),
                  child: _anon
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                BottleAvatar(
                                  avatarUrl: _avatar,
                                  fallbackText: _nickController.text,
                                  size: 44,
                                  isPixel: true,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _nickController,
                                    maxLength: 10,
                                    decoration: const InputDecoration(
                                      labelText: '本瓶匿名昵称（2-10字）',
                                      counterText: '',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: _rolling
                                      ? null
                                      : () => _rollBoth(avatarOnly: true),
                                  icon: const Icon(
                                    LucideIcons.refreshCw,
                                    size: 14,
                                  ),
                                  label: const Text('换像素头像'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _rolling
                                      ? null
                                      : () => _rollBoth(nickOnly: true),
                                  icon: const Icon(LucideIcons.dice5, size: 14),
                                  label: const Text('换随机昵称'),
                                ),
                              ],
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: _showBadge,
                              onChanged: (v) => setState(() => _showBadge = v),
                              title: const Text(
                                '昵称后显示互动徽章',
                                style: TextStyle(fontSize: 13.5),
                              ),
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            BottleAvatar(
                              avatarUrl: user.avatar,
                              fallbackText: user.displayName,
                              size: 38,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user.displayName,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: p.text,
                                    ),
                                  ),
                                  Text(
                                    '实名瓶会展示你的昵称与头像，扔出后不能改回匿名。',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.text3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 16),
                const JinhuanSectionHeader(
                  title: '心情（可选）',
                  padding: EdgeInsets.symmetric(vertical: 6),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in moods)
                      JinhuanTagChip(
                        label: m,
                        selected: _mood == m,
                        onTap: () =>
                            setState(() => _mood = _mood == m ? '' : m),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const JinhuanSectionHeader(
                  title: '漂流天数',
                  padding: EdgeInsets.symmetric(vertical: 6),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final d in daysList)
                      JinhuanTagChip(
                        label: '$d 天',
                        selected: _days == d,
                        onTap: () => setState(() => _days = d),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _mini,
                  onChanged: (v) => setState(() => _mini = v),
                  title: const Text('同时公开到 L 站小程序'),
                  subtitle: const Text('关闭后仅在尽欢站内漂流，扔出后不可修改'),
                ),
              ],
            ),
          ),
          if (_showEmojiBoard)
            Container(
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: SafeArea(
                top: false,
                child: JinhuanEmojiPickerBoard(
                  onPick: _insertEmojiToken,
                  height: 260,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
