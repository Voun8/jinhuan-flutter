import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/meme_artwork_card.dart';
import '../../core/widgets/red_packet_card.dart';
import '../../data/models/chat_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import 'chat_formatters.dart';
import 'red_packet_widgets.dart';

/// Full-featured Jinhuan Group Chat Room screen.
class ChatRoomScreen extends ConsumerStatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.groupId,
  });

  final int groupId;

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  final _inputController = TextEditingController();
  final _inputFocusNode = FocusNode();
  final _scrollController = ScrollController();

  ChatMessage? _replyTarget;
  bool _showStickerDrawer = false;
  bool _noticeDismissed = false;
  int _lastKnownMsgCount = 0;

  static const _quickEmojis = ['👍', '😂', '🔥', '❤️', '🎉', '☕', '🧧', '👀'];
  static const _moreEmojis = [
    '👍', '😂', '🤣', '🔥', '❤️', '🎉', '☕', '🧧',
    '👀', '🐟', '🐱', '🌸', '✨', '🫡', '💀', '🙏',
  ];
  static const _boostPresets = [
    '含梗量 100%，建议直接收录图廊 🔥',
    '神发言 +1，带薪摸鱼天花板 🐟',
    '今日最佳，笑到工位都在抖 😂',
    '站长看了直呼内行 ✨',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(chatProvider.notifier).selectGroup(widget.groupId);
      _scrollToBottom(jump: true);
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (jump) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _sendText([String? overrideText]) async {
    final text = (overrideText ?? _inputController.text).trim();
    if (text.isEmpty) return;

    final reply = _replyTarget;
    if (overrideText == null) {
      _inputController.clear();
    }
    setState(() {
      _replyTarget = null;
    });

    await ref.read(chatProvider.notifier).sendGroupMessage(
          widget.groupId,
          text,
          replyTo: reply,
        );
    HapticFeedback.lightImpact();
    _scrollToBottom();
  }

  void _summonHuanhuan() {
    final currentText = _inputController.text.trim();
    HapticFeedback.selectionClick();
    if (currentText.isEmpty) {
      ref.read(chatProvider.notifier).triggerAiHuanhuanReply(
            widget.groupId,
            replyTo: _replyTarget,
          );
      setState(() => _replyTarget = null);
      JinhuanToast.show(context, '已召唤 欢欢AI 来捧场 ✨');
      _scrollToBottom();
    } else {
      final prompt = currentText.contains('@欢欢')
          ? currentText
          : '@欢欢 $currentText';
      _inputController.clear();
      _sendText(prompt);
    }
  }

  void _openQuickSkinSheet() {
    final p = context.jinhuan;
    final session = ref.read(sessionProvider);
    final currentSkinId = session.currentUser.deco.bubbleSkin;
    final unlockedSkins = session.skinsCatalog.where((s) => s.unlocked).toList();
    // Ensure all unlocked catalog skins plus pine/default are selectable.
    final skinIds = <String>{
      'default',
      'pine',
      ...unlockedSkins.map((s) => s.id),
    }.toList();

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.sparkles, size: 17, color: p.primary),
                  const SizedBox(width: 7),
                  Text(
                    '快捷切换气泡皮肤',
                    style: Theme.of(sheetCtx).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  Text(
                    '发送新消息立即生效',
                    style: Theme.of(sheetCtx)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: p.text3),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  itemCount: skinIds.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.35,
                  ),
                  itemBuilder: (context, idx) {
                    final id = skinIds[idx];
                    final meta = BubbleSkinCatalog.resolve(id);
                    final equipped = id == currentSkinId;
                    return InkWell(
                      onTap: () async {
                        await ref.read(sessionProvider.notifier).equipSkin(id);
                        if (!sheetCtx.mounted) return;
                        Navigator.of(sheetCtx).pop();
                        if (!mounted) return;
                        JinhuanToast.show(
                          this.context,
                          '已装备「${meta.displayName}」气泡皮肤',
                          type: JinhuanToastType.success,
                        );
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: equipped ? p.primarySoft : p.surface2,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: equipped ? p.primary : p.line,
                            width: equipped ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: meta.previewColors,
                                ),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: meta.borderColor ?? p.line,
                                  width: 1.5,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                meta.defaultStamp ?? '✦',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    meta.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontSize: 12.5),
                                  ),
                                  Text(
                                    equipped ? '当前使用中' : meta.category,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: equipped ? p.primary : p.text3,
                                      fontWeight: equipped
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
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
            ],
          ),
        );
      },
    );
  }

  void _showMessageActionSheet(ChatMessage msg) {
    if (msg.deleted || msg.isSystem) return;
    HapticFeedback.selectionClick();
    final p = context.jinhuan;

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Message snippet header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    JinhuanAvatar(
                      name: msg.sender.displayName,
                      imageUrl: msg.sender.avatar,
                      size: 24,
                      tier: msg.sender.deco.badgeTier,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${msg.sender.displayName}：${msg.body}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(sheetCtx).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Quick emoji bar
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _quickEmojis.map((emoji) {
                    final reacted = msg.reactions
                        .any((r) => r.emoji == emoji && r.mine);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        onTap: () {
                          ref.read(chatProvider.notifier).toggleMessageReaction(
                                widget.groupId,
                                msg.id,
                                emoji,
                              );
                          Navigator.of(sheetCtx).pop();
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: reacted ? p.primarySoft : p.surface2,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: reacted ? p.primary : p.line,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: p.line),
              const SizedBox(height: 6),

              _ActionSheetTile(
                icon: LucideIcons.reply,
                label: '回复这条消息',
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  setState(() {
                    _replyTarget = msg;
                    _showStickerDrawer = false;
                  });
                  _inputFocusNode.requestFocus();
                },
              ),
              _ActionSheetTile(
                icon: LucideIcons.smilePlus,
                label: '更多表情回应',
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _showEmojiPickerDialog(msg);
                },
              ),
              _ActionSheetTile(
                icon: LucideIcons.flame,
                label: '加热 / 顶一下 (Boost)',
                accent: p.warn,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _showBoostDialog(msg);
                },
              ),
              _ActionSheetTile(
                icon: LucideIcons.imagePlus,
                label: msg.memeId != null
                    ? '已转为图廊梗图 (#${msg.memeId})'
                    : '转为图廊梗图 (/to-post)',
                accent: p.primary,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  if (msg.memeId != null) {
                    JinhuanToast.show(
                      context,
                      '该消息已在图廊收录（#${msg.memeId}）',
                    );
                    return;
                  }
                  final postId = ref
                      .read(chatProvider.notifier)
                      .convertMessageToGalleryPost(widget.groupId, msg.id);
                  if (postId > 0) {
                    HapticFeedback.mediumImpact();
                    JinhuanToast.show(
                      context,
                      '已成功转存至图廊梗图 (#$postId) 🎉',
                      type: JinhuanToastType.success,
                    );
                  }
                },
              ),
              _ActionSheetTile(
                icon: LucideIcons.copy,
                label: '复制文字内容',
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  Clipboard.setData(ClipboardData(text: msg.body));
                  JinhuanToast.show(context, '已复制到剪贴板');
                },
              ),
              if (msg.mine && !msg.hasRedPacket)
                _ActionSheetTile(
                  icon: LucideIcons.undo2,
                  label: '撤回消息',
                  accent: p.err,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    ref
                        .read(chatProvider.notifier)
                        .recallMessage(widget.groupId, msg.id);
                    JinhuanToast.show(context, '已撤回该消息');
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _showEmojiPickerDialog(ChatMessage msg) {
    final p = context.jinhuan;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '选择表情回应',
                style: Theme.of(sheetCtx).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                itemCount: _moreEmojis.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 8,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemBuilder: (context, idx) {
                  final emoji = _moreEmojis[idx];
                  final mine =
                      msg.reactions.any((r) => r.emoji == emoji && r.mine);
                  return InkWell(
                    onTap: () {
                      ref.read(chatProvider.notifier).toggleMessageReaction(
                            widget.groupId,
                            msg.id,
                            emoji,
                          );
                      Navigator.of(sheetCtx).pop();
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      decoration: BoxDecoration(
                        color: mine ? p.primarySoft : p.surface2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: mine ? p.primary : p.line,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(emoji, style: const TextStyle(fontSize: 21)),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showBoostDialog(ChatMessage msg) {
    final controller = TextEditingController();
    final p = context.jinhuan;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        final inset = MediaQuery.of(sheetCtx).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, inset + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.flame, size: 18, color: p.warn),
                  const SizedBox(width: 7),
                  Text(
                    '给 ${msg.sender.displayName} 加热顶一下',
                    style: Theme.of(sheetCtx).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _boostPresets.map((preset) {
                  return JinhuanTagChip(
                    label: preset,
                    color: p.warn,
                    onTap: () {
                      ref
                          .read(chatProvider.notifier)
                          .addBoost(widget.groupId, msg.id, preset);
                      Navigator.of(sheetCtx).pop();
                      JinhuanToast.show(
                        context,
                        '加热成功 🔥',
                        type: JinhuanToastType.success,
                      );
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      maxLength: 40,
                      decoration: const InputDecoration(
                        counterText: '',
                        hintText: '或者写一句自定义热评吐槽...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      final text = controller.text.trim();
                      if (text.isEmpty) return;
                      ref
                          .read(chatProvider.notifier)
                          .addBoost(widget.groupId, msg.id, text);
                      Navigator.of(sheetCtx).pop();
                      JinhuanToast.show(
                        context,
                        '已附加热评 🔥',
                        type: JinhuanToastType.success,
                      );
                    },
                    child: const Text('加热'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ).whenComplete(controller.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final chatState = ref.watch(chatProvider);
    final session = ref.watch(sessionProvider);
    final me = session.currentUser;
    final group = chatState.groups
            .where((g) => g.id == widget.groupId)
            .firstOrNull ??
        ChatGroup(id: widget.groupId, name: '迷友群');
    final messages = chatState.messagesForGroup(widget.groupId);

    if (messages.length > _lastKnownMsgCount && _lastKnownMsgCount > 0) {
      _scrollToBottom();
    }
    _lastKnownMsgCount = messages.length;

    final openablePacketsCount = messages
        .where((m) => m.redPacket != null && m.redPacket!.isOpenable)
        .length;
    final currentSkinMeta = BubbleSkinCatalog.resolve(me.deco.bubbleSkin);

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (group.isAnonymous) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: p.infoSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '匿名',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: p.info,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 1),
            Row(
              children: [
                Container(
                  width: 6.5,
                  height: 6.5,
                  decoration: const BoxDecoration(
                    color: Color(0xFF22C55E),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '${group.online} 人在线 · ${group.members} 成员',
                  style: JinhuanTheme.tabular(
                    Theme.of(context)
                        .textTheme
                        .labelSmall!
                        .copyWith(color: p.text3),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          // Quick bubble skin indicator chip
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InkWell(
              onTap: _openQuickSkinSheet,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8.5, vertical: 5),
                decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.line, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: currentSkinMeta.previewColors,
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: currentSkinMeta.borderColor ?? p.primary,
                          width: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      currentSkinMeta.displayName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: p.text2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Red Packet Bag shortcut button
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: InkWell(
              onTap: () => RedPacketBagSheet.show(
                context,
                groupId: group.id,
                groupName: group.name,
                onSendRedPacket: () => SendRedPacketSheet.show(
                  context,
                  groupId: group.id,
                  groupName: group.name,
                ),
              ),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: openablePacketsCount > 0
                      ? JinhuanColors.redPacketCoral
                      : p.surface2,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: openablePacketsCount > 0
                        ? JinhuanColors.redPacketShadow
                        : p.line,
                    width: openablePacketsCount > 0 ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🧧', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 4),
                    Text(
                      openablePacketsCount > 0
                          ? '$openablePacketsCount'
                          : '红包袋',
                      style: JinhuanTheme.tabular(
                        TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: openablePacketsCount > 0
                              ? JinhuanColors.redPacketInk
                              : p.text2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Slim group notice banner
          if (!_noticeDismissed &&
              group.notice != null &&
              group.notice!.trim().isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
              decoration: BoxDecoration(
                color: p.primarySoft.withValues(alpha: p.isDark ? 0.55 : 0.72),
                border: Border(
                  top: BorderSide(color: p.line, width: 0.7),
                  bottom: BorderSide(color: p.line, width: 0.7),
                ),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.megaphone, size: 14, color: p.primary),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      group.notice!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: p.text2,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _noticeDismissed = true),
                    borderRadius: BorderRadius.circular(999),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(LucideIcons.x, size: 14, color: p.text3),
                    ),
                  ),
                ],
              ),
            ),

          // Message stream
          Expanded(
            child: GestureDetector(
              onTap: () {
                FocusScope.of(context).unfocus();
                if (_showStickerDrawer) {
                  setState(() => _showStickerDrawer = false);
                }
              },
              child: messages.isEmpty
                  ? const JinhuanEmptyState(
                      icon: LucideIcons.messageCircleHeart,
                      title: '群里还很安静',
                      subtitle: '发第一条消息，或者 @欢欢 活跃一下气氛吧~',
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _GroupMessageTile(
                            message: msg,
                            isAnonymousGroup: group.isAnonymous,
                            onOpenActions: () => _showMessageActionSheet(msg),
                            onToggleReaction: (emoji) {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(chatProvider.notifier)
                                  .toggleMessageReaction(
                                    widget.groupId,
                                    msg.id,
                                    emoji,
                                  );
                            },
                            onTapRedPacket: msg.redPacket == null
                                ? null
                                : () => RedPacketOpenDialog.show(
                                      context,
                                      groupId: widget.groupId,
                                      messageId: msg.id,
                                    ),
                          ),
                        );
                      },
                    ),
            ),
          ),

          // Rich bottom composer + optional sticker drawer
          _buildComposer(context, group, chatState.stickers),
        ],
      ),
    );
  }

  Widget _buildComposer(
    BuildContext context,
    ChatGroup group,
    List<StickerItem> stickers,
  ) {
    final p = context.jinhuan;
    final hasText = _inputController.text.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Reply preview banner
            if (_replyTarget != null)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
                decoration: BoxDecoration(
                  color: p.surface2,
                  border: Border(bottom: BorderSide(color: p.line, width: 0.7)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 24,
                      decoration: BoxDecoration(
                        color: p.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '回复 ${_replyTarget!.sender.displayName}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.primary,
                            ),
                          ),
                          Text(
                            _replyTarget!.body,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _replyTarget = null),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(LucideIcons.x, size: 16, color: p.text3),
                    ),
                  ],
                ),
              ),

            // Quick utility bar: 发红包 / @欢欢 AI / 表情贴纸
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  _ComposerQuickPill(
                    emoji: '🧧',
                    label: '发红包',
                    bg: JinhuanColors.redPacketGold.withValues(
                      alpha: p.isDark ? 0.24 : 0.7,
                    ),
                    border: JinhuanColors.redPacketCoralDeep.withValues(alpha: 0.65),
                    fg: p.isDark
                        ? JinhuanColors.redPacketGold
                        : JinhuanColors.redPacketInk,
                    onTap: () => SendRedPacketSheet.show(
                      context,
                      groupId: group.id,
                      groupName: group.name,
                    ),
                  ),
                  const SizedBox(width: 7),
                  _ComposerQuickPill(
                    emoji: '🤖',
                    label: '@欢欢',
                    bg: p.primarySoft,
                    border: p.primary.withValues(alpha: 0.4),
                    fg: p.primary,
                    onTap: _summonHuanhuan,
                  ),
                  const SizedBox(width: 7),
                  _ComposerQuickPill(
                    emoji: '😄',
                    label: _showStickerDrawer ? '收起贴纸' : '贴纸',
                    bg: _showStickerDrawer ? p.primarySoft : p.surface2,
                    border: _showStickerDrawer ? p.primary : p.line,
                    fg: _showStickerDrawer ? p.primary : p.text2,
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      setState(() => _showStickerDrawer = !_showStickerDrawer);
                    },
                  ),
                ],
              ),
            ),

            // Text input + Send button
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      focusNode: _inputFocusNode,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onTap: () {
                        if (_showStickerDrawer) {
                          setState(() => _showStickerDrawer = false);
                        }
                      },
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _sendText(),
                      decoration: InputDecoration(
                        hintText: group.isAnonymous
                            ? '匿名发言中，畅所欲言...'
                            : '在 ${group.name} 聊点什么...（支持 @欢欢）',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: p.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: p.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: p.primary, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    child: FilledButton(
                      onPressed: hasText ? () => _sendText() : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(52, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      child: const Icon(LucideIcons.sendHorizontal, size: 18),
                    ),
                  ),
                ],
              ),
            ),

            // Sticker drawer
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 190),
              crossFadeState: _showStickerDrawer
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox.shrink(),
              secondChild: Container(
                height: 196,
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: BoxDecoration(
                  color: p.bg,
                  border: Border(top: BorderSide(color: p.line, width: 1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '尽欢收藏贴纸',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        Text(
                          '轻触一键发送',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: GridView.builder(
                        itemCount: stickers.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1.2,
                        ),
                        itemBuilder: (context, idx) {
                          final sticker = stickers[idx];
                          return InkWell(
                            onTap: () {
                              _sendText('${sticker.emoji} [${sticker.label}]');
                              setState(() => _showStickerDrawer = false);
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: p.line, width: 1),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    sticker.emoji,
                                    style: const TextStyle(fontSize: 24),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    sticker.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: p.text2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerQuickPill extends StatelessWidget {
  const _ComposerQuickPill({
    required this.emoji,
    required this.label,
    required this.bg,
    required this.border,
    required this.fg,
    required this.onTap,
  });

  final String emoji;
  final String label;
  final Color bg;
  final Color border;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionSheetTile extends StatelessWidget {
  const _ActionSheetTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final color = accent ?? p.text;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: Icon(icon, size: 18, color: color),
      title: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onTap: onTap,
    );
  }
}

class _GroupMessageTile extends StatelessWidget {
  const _GroupMessageTile({
    required this.message,
    required this.isAnonymousGroup,
    required this.onOpenActions,
    required this.onToggleReaction,
    this.onTapRedPacket,
  });

  final ChatMessage message;
  final bool isAnonymousGroup;
  final VoidCallback onOpenActions;
  final ValueChanged<String> onToggleReaction;
  final VoidCallback? onTapRedPacket;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;

    if (message.isSystem || message.deleted) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: p.surface2,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            message.deleted ? '${message.sender.displayName} 撤回了一条消息' : message.body,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: p.text3),
          ),
        ),
      );
    }

    final isMe = message.mine;
    final maxBubbleWidth = MediaQuery.of(context).size.width * 0.72;
    final hasRedPacket = message.redPacket != null;
    final showTextBubble = !hasRedPacket ||
        (message.body.trim().isNotEmpty && !message.body.startsWith('[红包]'));

    final avatar = JinhuanAvatar(
      name: message.sender.displayName,
      imageUrl: message.sender.avatar,
      size: 38,
      tier: message.sender.deco.badgeTier,
      isOnline: !isAnonymousGroup && message.sender.isBot,
      badgeEmoji: message.sender.isBot ? '🤖' : null,
    );

    final headerRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isMe) ...[
          Text(
            '${ChatFormatters.formatClock(message.createdAt)} · #${message.floor}',
            style: JinhuanTheme.tabular(
              Theme.of(context).textTheme.labelSmall!,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: FancyNameText(
            name: message.sender.displayName,
            deco: message.sender.deco.toJson(),
            isAdmin: message.sender.isAdmin,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
        if (!isMe) ...[
          const SizedBox(width: 6),
          Text(
            '#${message.floor} · ${ChatFormatters.formatClock(message.createdAt)}',
            style: JinhuanTheme.tabular(
              Theme.of(context).textTheme.labelSmall!,
            ),
          ),
        ],
      ],
    );

    final contentColumn = Column(
      crossAxisAlignment:
          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: headerRow,
        ),
        if (showTextBubble)
          GestureDetector(
            onTap: onOpenActions,
            onLongPress: onOpenActions,
            child: BubbleSkinBox(
              skinId: message.sender.deco.bubbleSkin,
              isMe: isMe,
              constraints: BoxConstraints(maxWidth: maxBubbleWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.replyTo != null) ...[
                    _QuoteReplyPreview(reply: message.replyTo!),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    message.body,
                    style: const TextStyle(fontSize: 14.5, height: 1.48),
                  ),
                  if (message.imageUrl != null ||
                      message.artworkKey != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: 210,
                      child: MemeArtworkBox(
                        imageUrl: message.imageUrl,
                        artworkKey: message.artworkKey,
                        aspectRatio: 4 / 3,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (hasRedPacket) ...[
          if (showTextBubble) const SizedBox(height: 8),
          GestureDetector(
            onLongPress: onOpenActions,
            child: RedPacketCard(
              width: maxBubbleWidth.clamp(220.0, 268.0),
              prompt: message.redPacket!.prompt,
              kind: ChatFormatters.redPacketKind(message.redPacket!),
              status: ChatFormatters.redPacketStatus(message.redPacket!),
              subtitle: ChatFormatters.redPacketSubtitle(message.redPacket!),
              amountLabel:
                  '${ChatFormatters.formatCoins(message.redPacket!.totalAmount)} D币',
              remainingText:
                  ChatFormatters.redPacketRemainingText(message.redPacket!),
              onTap: onTapRedPacket,
            ),
          ),
        ],

        // Gallery conversion indicator
        if (message.memeId != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: p.primary.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.image, size: 11.5, color: p.primary),
                const SizedBox(width: 4),
                Text(
                  '已收录至图廊 #${message.memeId}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: p.primary,
                  ),
                ),
              ],
            ),
          ),
        ],

        // Boost badges
        if (message.boosts.isNotEmpty) ...[
          const SizedBox(height: 6),
          ...message.boosts.map(
            (boost) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Container(
                constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: boost.isAi ? p.primarySoft : p.warnSoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (boost.isAi ? p.primary : p.warn)
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      boost.isAi ? '⚡' : '🔥',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        '${boost.name}：${boost.text}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: boost.isAi ? p.primary : p.warn,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],

        // Emoji reactions
        if (message.reactions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
            children: message.reactions.map((r) {
              return InkWell(
                onTap: () => onToggleReaction(r.emoji),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: r.mine ? p.primarySoft : p.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: r.mine ? p.primary : p.line,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(r.emoji, style: const TextStyle(fontSize: 12)),
                      const SizedBox(width: 4),
                      Text(
                        '${r.count}',
                        style: JinhuanTheme.tabular(
                          TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: r.mine ? p.primary : p.text2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (!isMe) ...[
          avatar,
          const SizedBox(width: 9),
        ],
        Flexible(child: contentColumn),
        if (isMe) ...[
          const SizedBox(width: 9),
          avatar,
        ],
      ],
    );
  }
}

class _QuoteReplyPreview extends StatelessWidget {
  const _QuoteReplyPreview({required this.reply});

  final ChatReplyPreview reply;

  @override
  Widget build(BuildContext context) {
    final textColor = DefaultTextStyle.of(context).style.color ??
        context.jinhuan.text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: textColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: BorderSide(
            color: textColor.withValues(alpha: 0.5),
            width: 2.5,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            reply.name,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: textColor.withValues(alpha: 0.8),
              height: 1.2,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            reply.deleted ? '原消息已撤回' : reply.text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: textColor.withValues(alpha: 0.68),
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}
