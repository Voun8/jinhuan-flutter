import 'dart:async';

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

/// Saved viewport anchor pushed before jumping to a quoted message or unread anchor.
class _JumpBackAnchor {
  const _JumpBackAnchor({
    required this.messageId,
    required this.scrollOffset,
    this.label = '返回原处',
  });

  final int messageId;
  final double scrollOffset;
  final String label;
}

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
  final _historyScrollController = ScrollController();

  final Map<int, GlobalKey> _msgKeys = {};
  final Map<int, GlobalKey> _historyMsgKeys = {};
  final List<_JumpBackAnchor> _backStack = [];
  final Set<int> _quickRepeatingIds = {};

  ChatMessage? _replyTarget;
  bool _showStickerDrawer = false;
  bool _noticeDismissed = false;
  int _lastKnownMsgCount = 0;

  // Initial unread positioning & pagination flags
  bool _initialPositioned = false;
  bool _loadingOlder = false;
  bool _loadingNewer = false;
  bool _isNearBottom = true;
  int _initialUnreadCount = 0;
  int? _unreadDividerMsgId;

  // Quote jump highlight & history overlay (`?around=<id>`, matching web `historyView`)
  int? _highlightedMsgId;
  Timer? _highlightTimer;
  Timer? _readReportTimer;
  List<ChatMessage>? _historyMessages;
  bool _historyLoading = false;
  String? _historyError;
  int? _historyTargetId;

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
    _scrollController.addListener(_onMainScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final group = ref
          .read(chatProvider)
          .groups
          .where((g) => g.id == widget.groupId)
          .firstOrNull;
      _initialUnreadCount = group?.unread ?? 0;

      await ref.read(chatProvider.notifier).selectGroup(widget.groupId);
      if (!mounted) return;
      await _positionOnInitialLoad();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onMainScroll);
    _highlightTimer?.cancel();
    _readReportTimer?.cancel();
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    _historyScrollController.dispose();
    super.dispose();
  }

  GlobalKey _keyForMessage(int id, {bool history = false}) {
    final map = history ? _historyMsgKeys : _msgKeys;
    return map.putIfAbsent(id, () => GlobalKey(debugLabel: 'msg_${history ? 'h' : 'm'}_$id'));
  }

  Future<void> _positionOnInitialLoad() async {
    if (_initialPositioned || !mounted) return;
    final chatState = ref.read(chatProvider);
    final messages = chatState.messagesForGroup(widget.groupId);
    if (messages.isEmpty) {
      _initialPositioned = true;
      return;
    }

    final unreadAfter = chatState.unreadAfterId(widget.groupId);
    int? firstUnreadId;
    if (unreadAfter != null && unreadAfter > 0) {
      final firstUnread = messages
          .where((m) => m.id > unreadAfter && !m.mine)
          .firstOrNull;
      firstUnreadId = firstUnread?.id;
    }

    setState(() {
      _unreadDividerMsgId = firstUnreadId;
      _initialPositioned = true;
    });

    if (firstUnreadId != null) {
      // Match 52dmeme.com web: land directly on the first unread message!
      await _scrollToMessageId(
        firstUnreadId,
        messages: messages,
        controller: _scrollController,
        keys: _msgKeys,
        alignment: 0.14,
        animated: false,
      );
      if (mounted) {
        setState(() {
          _isNearBottom = _computeNearBottom();
        });
      }
      _scheduleReadReport();
    } else {
      _scrollToBottom(jump: true);
      ref.read(chatProvider.notifier).reportGroupRead(
            widget.groupId,
            messages.last.id,
          );
    }
  }

  bool _computeNearBottom() {
    if (!_scrollController.hasClients) return true;
    final pos = _scrollController.position;
    return pos.maxScrollExtent - pos.pixels < 80;
  }

  void _onMainScroll() {
    if (!_scrollController.hasClients || !mounted) return;
    final pos = _scrollController.position;
    final nearBottom = pos.maxScrollExtent - pos.pixels < 80;
    if (nearBottom != _isNearBottom) {
      setState(() => _isNearBottom = nearBottom);
    }

    final chatState = ref.read(chatProvider);
    // Auto-load older messages when approaching top
    if (pos.pixels < 180 &&
        !_loadingOlder &&
        chatState.hasMoreOlder(widget.groupId)) {
      _loadOlderMessages();
    }
    // Auto-load newer messages when approaching bottom in an unread/around window
    if (pos.maxScrollExtent - pos.pixels < 180 &&
        !_loadingNewer &&
        chatState.hasMoreNewer(widget.groupId)) {
      _loadNewerMessages();
    }

    // Report read progress as user reads downward
    if (nearBottom && !chatState.hasMoreNewer(widget.groupId)) {
      _scheduleReadReport();
      // If user scrolled all the way down past a back-stack anchor, clear stale back anchors.
      if (_backStack.isNotEmpty) {
        setState(() => _backStack.clear());
      }
    }
  }

  void _scheduleReadReport() {
    _readReportTimer?.cancel();
    _readReportTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      final chatState = ref.read(chatProvider);
      final msgs = chatState.messagesForGroup(widget.groupId);
      if (msgs.isEmpty) return;
      if (_computeNearBottom()) {
        ref.read(chatProvider.notifier).reportGroupRead(
              widget.groupId,
              msgs.last.id,
            );
      } else {
        // Estimate the furthest visible message ID by scroll ratio so reading
        // midway through unread messages still advances `last_read` like web.
        final pos = _scrollController.position;
        final ratio = pos.maxScrollExtent <= 0
            ? 1.0
            : ((pos.pixels + pos.viewportDimension) /
                    (pos.maxScrollExtent + pos.viewportDimension))
                .clamp(0.0, 1.0);
        final idx = (ratio * (msgs.length - 1)).round().clamp(0, msgs.length - 1);
        ref.read(chatProvider.notifier).reportGroupRead(
              widget.groupId,
              msgs[idx].id,
            );
      }
    });
  }

  Future<void> _loadOlderMessages() async {
    if (_loadingOlder) return;
    _loadingOlder = true;
    final prevMaxExtent =
        _scrollController.hasClients ? _scrollController.position.maxScrollExtent : 0.0;
    final prevPixels =
        _scrollController.hasClients ? _scrollController.position.pixels : 0.0;
    final added = await ref
        .read(chatProvider.notifier)
        .loadOlderGroupMessages(widget.groupId);
    if (added > 0 && mounted && _scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        final delta = _scrollController.position.maxScrollExtent - prevMaxExtent;
        if (delta > 0) {
          _scrollController.jumpTo(
            (prevPixels + delta).clamp(
              0.0,
              _scrollController.position.maxScrollExtent,
            ),
          );
        }
      });
    }
    _loadingOlder = false;
  }

  Future<void> _loadNewerMessages() async {
    if (_loadingNewer) return;
    _loadingNewer = true;
    await ref
        .read(chatProvider.notifier)
        .loadNewerGroupMessages(widget.groupId);
    _loadingNewer = false;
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
      if (mounted && !_isNearBottom) {
        setState(() => _isNearBottom = true);
      }
    });
  }

  Future<bool> _scrollToMessageId(
    int messageId, {
    required List<ChatMessage> messages,
    required ScrollController controller,
    required Map<int, GlobalKey> keys,
    double alignment = 0.38,
    bool animated = true,
  }) async {
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return false;

    for (var attempt = 0; attempt < 5; attempt++) {
      if (!mounted) return false;
      final ctx = keys[messageId]?.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: alignment,
          duration: animated ? const Duration(milliseconds: 280) : Duration.zero,
          curve: Curves.easeOutCubic,
        );
        return true;
      }

      if (controller.hasClients) {
        final maxExtent = controller.position.maxScrollExtent;
        if (maxExtent > 0) {
          final ratio = messages.length <= 1
              ? 0.0
              : (idx / (messages.length - 1)).clamp(0.0, 1.0);
          final targetOffset = (ratio * maxExtent).clamp(0.0, maxExtent);
          controller.jumpTo(targetOffset);
        }
      }
      await WidgetsBinding.instance.endOfFrame;
    }

    final finalCtx = keys[messageId]?.currentContext;
    if (finalCtx != null && finalCtx.mounted) {
      await Scrollable.ensureVisible(
        finalCtx,
        alignment: alignment,
        duration: animated ? const Duration(milliseconds: 240) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
      return true;
    }
    return false;
  }

  void _flashHighlight(int messageId) {
    _highlightTimer?.cancel();
    setState(() => _highlightedMsgId = messageId);
    _highlightTimer = Timer(const Duration(milliseconds: 1650), () {
      if (mounted && _highlightedMsgId == messageId) {
        setState(() => _highlightedMsgId = null);
      }
    });
  }

  void _pushBackAnchor({int? fromMessageId, String label = '返回原处'}) {
    final chatState = ref.read(chatProvider);
    final msgs = chatState.messagesForGroup(widget.groupId);
    if (msgs.isEmpty) return;

    final offset =
        _scrollController.hasClients ? _scrollController.position.pixels : 0.0;
    final anchorId = fromMessageId ?? msgs.last.id;
    _backStack.removeWhere((a) => a.messageId == anchorId);
    _backStack.add(
      _JumpBackAnchor(
        messageId: anchorId,
        scrollOffset: offset,
        label: label,
      ),
    );
    if (_backStack.length > 10) {
      _backStack.removeAt(0);
    }
  }

  /// Jumps to a quoted/replied message:
  /// - If present in the active message window (or open history overlay), scrolls directly & highlights it.
  /// - Otherwise opens the web-style History Context Overlay (`?around=<targetId>`) so the user can inspect
  ///   context around the original message and return to current chat in 1 tap!
  Future<void> _jumpToMessage(
    int targetId, {
    int? fromMessageId,
    bool recordBack = true,
  }) async {
    if (targetId <= 0) return;
    HapticFeedback.selectionClick();

    // 1. Check inside currently open History Overlay first
    if (_historyMessages != null &&
        _historyMessages!.any((m) => m.id == targetId)) {
      await _scrollToMessageId(
        targetId,
        messages: _historyMessages!,
        controller: _historyScrollController,
        keys: _historyMsgKeys,
        alignment: 0.38,
      );
      if (mounted) _flashHighlight(targetId);
      return;
    }

    // 2. Check inside main chat message list
    final mainMessages = ref.read(chatProvider).messagesForGroup(widget.groupId);
    if (mainMessages.any((m) => m.id == targetId)) {
      if (_historyMessages != null) {
        _closeHistoryOverlay();
      }
      if (recordBack) {
        setState(() {
          _pushBackAnchor(fromMessageId: fromMessageId);
        });
      }
      await _scrollToMessageId(
        targetId,
        messages: mainMessages,
        controller: _scrollController,
        keys: _msgKeys,
        alignment: 0.38,
      );
      if (mounted) {
        _flashHighlight(targetId);
        setState(() => _isNearBottom = _computeNearBottom());
      }
      return;
    }

    // 3. Message is outside the currently loaded window -> fetch `?around=<targetId>` into History Overlay
    if (recordBack && _historyMessages == null) {
      _pushBackAnchor(fromMessageId: fromMessageId);
    }
    setState(() {
      _historyMessages = const [];
      _historyLoading = true;
      _historyError = null;
      _historyTargetId = targetId;
      _historyMsgKeys.clear();
    });

    final page = await ref
        .read(chatProvider.notifier)
        .fetchMessagesAround(widget.groupId, targetId);
    if (!mounted || _historyTargetId != targetId) return;

    if (page == null || page.items.isEmpty) {
      setState(() {
        _historyLoading = false;
        _historyError = '原消息可能已撤回或超出可查看的历史范围';
      });
      return;
    }

    setState(() {
      _historyMessages = page.items;
      _historyLoading = false;
    });

    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final foundExact = page.items.any((m) => m.id == targetId);
    final focusId = foundExact ? targetId : page.items.first.id;
    await _scrollToMessageId(
      focusId,
      messages: page.items,
      controller: _historyScrollController,
      keys: _historyMsgKeys,
      alignment: 0.38,
      animated: false,
    );
    if (mounted) {
      _flashHighlight(focusId);
    }
  }

  void _closeHistoryOverlay() {
    setState(() {
      _historyMessages = null;
      _historyLoading = false;
      _historyError = null;
      _historyTargetId = null;
      _historyMsgKeys.clear();
      if (_backStack.isNotEmpty) {
        _backStack.removeLast();
      }
    });
  }

  /// Pops the jump-back stack and returns smoothly to the exact message we jumped from.
  Future<void> _returnToPreviousPosition() async {
    HapticFeedback.selectionClick();
    if (_historyMessages != null) {
      _closeHistoryOverlay();
      return;
    }
    if (_backStack.isEmpty) {
      await _jumpToLatest();
      return;
    }

    final anchor = _backStack.removeLast();
    setState(() {});

    final mainMessages = ref.read(chatProvider).messagesForGroup(widget.groupId);
    if (mainMessages.any((m) => m.id == anchor.messageId)) {
      await _scrollToMessageId(
        anchor.messageId,
        messages: mainMessages,
        controller: _scrollController,
        keys: _msgKeys,
        alignment: 0.45,
      );
      if (mounted) {
        _flashHighlight(anchor.messageId);
        setState(() => _isNearBottom = _computeNearBottom());
      }
    } else if (_scrollController.hasClients) {
      await _scrollController.animateTo(
        anchor.scrollOffset.clamp(0.0, _scrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// Jumps directly to the latest messages (clearing any unread/around window).
  Future<void> _jumpToLatest() async {
    HapticFeedback.selectionClick();
    if (_historyMessages != null) {
      _closeHistoryOverlay();
    }
    setState(() => _backStack.clear());

    final chatState = ref.read(chatProvider);
    if (chatState.hasMoreNewer(widget.groupId)) {
      await ref
          .read(chatProvider.notifier)
          .loadGroupMessages(widget.groupId, forceLatest: true);
      if (!mounted) return;
      setState(() => _unreadDividerMsgId = null);
      _scrollToBottom(jump: true);
    } else {
      _scrollToBottom(jump: false);
    }

    final latestMsgs = ref.read(chatProvider).messagesForGroup(widget.groupId);
    if (latestMsgs.isNotEmpty) {
      ref.read(chatProvider.notifier).reportGroupRead(
            widget.groupId,
            latestMsgs.last.id,
          );
    }
  }

  Future<void> _jumpToUnreadStart() async {
    final targetId = _unreadDividerMsgId;
    if (targetId == null) return;
    HapticFeedback.selectionClick();
    final msgs = ref.read(chatProvider).messagesForGroup(widget.groupId);
    if (msgs.any((m) => m.id == targetId)) {
      _pushBackAnchor(label: '返回当前');
      setState(() {});
      await _scrollToMessageId(
        targetId,
        messages: msgs,
        controller: _scrollController,
        keys: _msgKeys,
        alignment: 0.14,
      );
    }
  }

  Future<void> _handleQuickRepeatPacket(ChatMessage msg) async {
    if (_quickRepeatingIds.contains(msg.id)) return;
    HapticFeedback.mediumImpact();
    setState(() => _quickRepeatingIds.add(msg.id));

    final outcome = await ref.read(chatProvider.notifier).quickRepeatRedPacket(
          groupId: widget.groupId,
          messageId: msg.id,
        );
    if (!mounted) return;
    setState(() => _quickRepeatingIds.remove(msg.id));
    JinhuanToast.show(
      context,
      outcome.message,
      type: outcome.success ? JinhuanToastType.success : JinhuanToastType.error,
    );
    if (outcome.success) {
      _scrollToBottom();
    }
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
    final skinIds = <String>{
      'default',
      'pine',
      ...unlockedSkins.map((s) => s.id),
    }.toList();

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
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
      useRootNavigator: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              if (!msg.hasRedPacket && msg.body.trim().isNotEmpty)
                _ActionSheetTile(
                  icon: Icons.repeat_rounded,
                  label: '+1 复读这条消息',
                  accent: p.primary,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _sendText(msg.body.trim());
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
      useRootNavigator: true,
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
      useRootNavigator: true,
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
    final hasMoreOlder = chatState.hasMoreOlder(widget.groupId);
    final hasMoreNewer = chatState.hasMoreNewer(widget.groupId);

    // Only auto-follow new messages when already positioned at bottom & at latest window
    if (_initialPositioned &&
        messages.length > _lastKnownMsgCount &&
        _lastKnownMsgCount > 0 &&
        _isNearBottom &&
        !hasMoreNewer &&
        _historyMessages == null) {
      _scrollToBottom();
    }
    _lastKnownMsgCount = messages.length;

    final openablePacketsCount = messages
        .where((m) => m.redPacket != null && m.redPacket!.isOpenable)
        .length;
    final currentSkinMeta = BubbleSkinCatalog.resolve(me.deco.bubbleSkin);

    final showReturnPill = _backStack.isNotEmpty && _historyMessages == null;
    final showGoBottomPill =
        _historyMessages == null && (!_isNearBottom || hasMoreNewer);
    final showGoUnreadPill = _historyMessages == null &&
        _unreadDividerMsgId != null &&
        _isNearBottom &&
        !hasMoreNewer &&
        _initialUnreadCount > 0 &&
        messages.any((m) => m.id == _unreadDividerMsgId);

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
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Center(
              child: LiquidGlassCapsule(
                onTap: _openQuickSkinSheet,
                isInteractive: true,
                elevation: 0.65,
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 6,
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
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: LiquidGlassIconButton(
                icon: LucideIcons.gift,
                size: 38,
                iconSize: 18,
                tooltip: '本群红包袋',
                badgeCount: openablePacketsCount,
                tintColor: openablePacketsCount > 0
                    ? JinhuanColors.redPacketCoral
                    : null,
                iconColor: openablePacketsCount > 0
                    ? (p.isDark
                        ? JinhuanColors.redPacketGold
                        : JinhuanColors.redPacketInk)
                    : p.text,
                onPressed: () => RedPacketBagSheet.show(
                  context,
                  groupId: group.id,
                  groupName: group.name,
                  onSendRedPacket: () => SendRedPacketSheet.show(
                    context,
                    groupId: group.id,
                    groupName: group.name,
                  ),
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

          // Message stream + History Overlay + Floating Navigation Pills (matching 52dmeme.com)
          Expanded(
            child: Stack(
              children: [
                GestureDetector(
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    if (_showStickerDrawer) {
                      setState(() => _showStickerDrawer = false);
                    }
                  },
                  child: chatState.isLoadingMessages && messages.isEmpty
                      ? const Center(child: CircularProgressIndicator.adaptive())
                      : messages.isEmpty
                          ? const JinhuanEmptyState(
                              icon: LucideIcons.messageCircleHeart,
                              title: '群里还很安静',
                              subtitle: '发第一条消息，或者 @欢欢 活跃一下气氛吧~',
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
                              itemCount: messages.length +
                                  (hasMoreOlder ? 1 : 0) +
                                  (hasMoreNewer ? 1 : 0),
                              itemBuilder: (context, index) {
                                final topOffset = hasMoreOlder ? 1 : 0;
                                if (hasMoreOlder && index == 0) {
                                  return _buildPageBoundaryButton(
                                    label: '加载更早的消息',
                                    icon: LucideIcons.chevronUp,
                                    onTap: _loadOlderMessages,
                                  );
                                }
                                final msgIndex = index - topOffset;
                                if (msgIndex >= messages.length) {
                                  return _buildPageBoundaryButton(
                                    label: '加载更新的消息',
                                    icon: LucideIcons.chevronDown,
                                    onTap: _loadNewerMessages,
                                  );
                                }
                                final msg = messages[msgIndex];
                                final isUnreadAnchor =
                                    _unreadDividerMsgId == msg.id;
                                return KeyedSubtree(
                                  key: _keyForMessage(msg.id),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (isUnreadAnchor)
                                        _UnreadDividerBanner(
                                          count: _initialUnreadCount,
                                        ),
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 14),
                                        child: _GroupMessageTile(
                                          message: msg,
                                          isAnonymousGroup: group.isAnonymous,
                                          highlighted:
                                              _highlightedMsgId == msg.id,
                                          isQuickRepeating:
                                              _quickRepeatingIds.contains(msg.id),
                                          onOpenActions: () =>
                                              _showMessageActionSheet(msg),
                                          onJumpToReply: msg.replyTo != null &&
                                                  msg.replyTo!.id > 0 &&
                                                  !msg.replyTo!.deleted
                                              ? () => _jumpToMessage(
                                                    msg.replyTo!.id,
                                                    fromMessageId: msg.id,
                                                  )
                                              : null,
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
                                          onQuickRepeatRedPacket:
                                              msg.redPacket != null &&
                                                      msg.redPacket!.mode ==
                                                          'phrase' &&
                                                      msg.redPacket!.isOpenable
                                                  ? () =>
                                                      _handleQuickRepeatPacket(
                                                        msg,
                                                      )
                                                  : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                ),

                // Web-style History Context Overlay when jumping to a quoted message outside current window
                if (_historyMessages != null)
                  _buildHistoryOverlay(context, group),

                // Floating Bottom-Right Jump Pills (↑ 未读起点 / ↩ 返回原处 / ↓ 回到底部)
                if (_historyMessages == null &&
                    (showGoUnreadPill || showReturnPill || showGoBottomPill))
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showGoUnreadPill) ...[
                          _ChatJumpPill(
                            icon: LucideIcons.chevronUp,
                            label: _initialUnreadCount > 0
                                ? '${_initialUnreadCount > 99 ? '99+' : _initialUnreadCount} 条未读'
                                : '未读起点',
                            accent: p.primary,
                            onTap: _jumpToUnreadStart,
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (showReturnPill) ...[
                          _ChatJumpPill(
                            icon: LucideIcons.undo2,
                            label: _backStack.last.label,
                            accent: p.primary,
                            highlighted: true,
                            onTap: _returnToPreviousPosition,
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (showGoBottomPill)
                          _ChatJumpPill(
                            icon: LucideIcons.chevronDown,
                            label: hasMoreNewer
                                ? (group.unread > 0
                                    ? '回到最新 (${group.unread > 99 ? '99+' : group.unread})'
                                    : '回到最新')
                                : '回到底部',
                            accent: hasMoreNewer ? p.primary : p.text2,
                            onTap: _jumpToLatest,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Rich bottom composer + optional sticker drawer
          _buildComposer(context, group, chatState.stickers),
        ],
      ),
    );
  }

  Widget _buildPageBoundaryButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final p = context.jinhuan;
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10, top: 2),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: p.text2),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.text2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryOverlay(BuildContext context, ChatGroup group) {
    final p = context.jinhuan;
    final items = _historyMessages ?? const <ChatMessage>[];

    return Positioned.fill(
      child: Container(
        color: p.bg,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(bottom: BorderSide(color: p.line, width: 0.6)),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.history, size: 15, color: p.primary),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '引用上下文 · 历史消息',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _closeHistoryOverlay,
                    icon: const Icon(LucideIcons.undo2, size: 14),
                    label: const Text('回到当前聊天'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _historyLoading
                  ? const Center(child: CircularProgressIndicator.adaptive())
                  : _historyError != null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _historyError!,
                                style: TextStyle(color: p.text2, fontSize: 13.5),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.tonal(
                                onPressed: _closeHistoryOverlay,
                                child: const Text('回到当前聊天'),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: _historyScrollController,
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
                          itemCount: items.length,
                          itemBuilder: (context, idx) {
                            final msg = items[idx];
                            return KeyedSubtree(
                              key: _keyForMessage(msg.id, history: true),
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: _GroupMessageTile(
                                  message: msg,
                                  isAnonymousGroup: group.isAnonymous,
                                  highlighted: _highlightedMsgId == msg.id,
                                  isQuickRepeating:
                                      _quickRepeatingIds.contains(msg.id),
                                  onOpenActions: () =>
                                      _showMessageActionSheet(msg),
                                  onJumpToReply: msg.replyTo != null &&
                                          msg.replyTo!.id > 0 &&
                                          !msg.replyTo!.deleted
                                      ? () => _jumpToMessage(
                                            msg.replyTo!.id,
                                            fromMessageId: msg.id,
                                            recordBack: false,
                                          )
                                      : null,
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
                                  onQuickRepeatRedPacket:
                                      msg.redPacket != null &&
                                              msg.redPacket!.mode == 'phrase' &&
                                              msg.redPacket!.isOpenable
                                          ? () => _handleQuickRepeatPacket(msg)
                                          : null,
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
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

    return JinhuanGlassBar(
      showTopBorder: true,
      blurSigma: 26,
      padding: EdgeInsets.zero,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyTarget != null)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
                decoration: BoxDecoration(
                  color: p.surface2.withValues(alpha: 0.55),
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

            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 5),
              child: Row(
                children: [
                  _ComposerQuickPill(
                    emoji: '🧧',
                    label: '发红包',
                    bg: JinhuanColors.redPacketGold.withValues(
                      alpha: p.isDark ? 0.24 : 0.7,
                    ),
                    border: JinhuanColors.redPacketCoralDeep
                        .withValues(alpha: 0.65),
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

            Padding(
              padding: const EdgeInsets.fromLTRB(12, 3, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: LiquidGlassSurface(
                      borderRadius: BorderRadius.circular(22),
                      enableBlur: false,
                      elevation: 0.35,
                      tintColor: p.isDark
                          ? const Color(0xFF14261F)
                          : Colors.white,
                      tintOpacity: p.isDark ? 0.35 : 0.48,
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
                          filled: false,
                          hintText: group.isAnonymous
                              ? '匿名发言中，畅所欲言...'
                              : '在 ${group.name} 聊点什么...（支持 @欢欢）',
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 10.5,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 44,
                    height: 42,
                    child: LiquidGlassSurface(
                      borderRadius: BorderRadius.circular(22),
                      enableBlur: false,
                      elevation: hasText ? 0.9 : 0.25,
                      tintColor: hasText ? p.primary : null,
                      tintOpacity: hasText ? (p.isDark ? 0.85 : 0.9) : null,
                      isInteractive: hasText,
                      onTap: hasText ? () => _sendText() : null,
                      child: Center(
                        child: Icon(
                          LucideIcons.sendHorizontal,
                          size: 18,
                          color: hasText
                              ? p.primaryInk
                              : p.text3.withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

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

class _UnreadDividerBanner extends StatelessWidget {
  const _UnreadDividerBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final label = count > 0
        ? '以下是新消息（${count > 99 ? '99+' : count} 条未读）'
        : '以下是新消息';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 0.8,
              color: p.primary.withValues(alpha: 0.35),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: p.primary,
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 0.8,
              color: p.primary.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatJumpPill extends StatelessWidget {
  const _ChatJumpPill({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return LiquidGlassCapsule(
      onTap: onTap,
      isInteractive: true,
      elevation: 1.0,
      tintColor: highlighted ? p.primary : null,
      tintOpacity: highlighted ? (p.isDark ? 0.88 : 0.92) : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: highlighted ? p.primaryInk : accent,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: highlighted ? p.primaryInk : accent,
            ),
          ),
        ],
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
    this.highlighted = false,
    this.isQuickRepeating = false,
    this.onJumpToReply,
    this.onTapRedPacket,
    this.onQuickRepeatRedPacket,
  });

  final ChatMessage message;
  final bool isAnonymousGroup;
  final VoidCallback onOpenActions;
  final ValueChanged<String> onToggleReaction;
  final bool highlighted;
  final bool isQuickRepeating;
  final VoidCallback? onJumpToReply;
  final VoidCallback? onTapRedPacket;
  final VoidCallback? onQuickRepeatRedPacket;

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
                    _QuoteReplyPreview(
                      reply: message.replyTo!,
                      onTap: onJumpToReply,
                    ),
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
              amountLabel: message.redPacket!.totalAmount > 0
                  ? '${ChatFormatters.formatCoins(message.redPacket!.totalAmount)} D币'
                  : null,
              remainingText:
                  ChatFormatters.redPacketRemainingText(message.redPacket!),
              isQuickRepeating: isQuickRepeating,
              onQuickRepeat: onQuickRepeatRedPacket,
              onTap: onTapRedPacket,
            ),
          ),
        ],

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

    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      padding: highlighted
          ? const EdgeInsets.symmetric(horizontal: 6, vertical: 6)
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: highlighted
            ? p.primary.withValues(alpha: p.isDark ? 0.24 : 0.14)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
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
      ),
    );
  }
}

class _QuoteReplyPreview extends StatelessWidget {
  const _QuoteReplyPreview({
    required this.reply,
    this.onTap,
  });

  final ChatReplyPreview reply;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textColor =
        DefaultTextStyle.of(context).style.color ?? context.jinhuan.text;
    final canJump = onTap != null && !reply.deleted;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: canJump ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: textColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border(
            left: BorderSide(
              color: textColor.withValues(alpha: 0.55),
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          reply.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: textColor.withValues(alpha: 0.85),
                            height: 1.2,
                          ),
                        ),
                      ),
                      if (canJump) ...[
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.cornerUpRight,
                          size: 11,
                          color: textColor.withValues(alpha: 0.55),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    reply.deleted
                        ? '原消息已撤回'
                        : (reply.text.isEmpty && reply.hasImage
                            ? '[图片]'
                            : reply.text),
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
            ),
          ],
        ),
      ),
    );
  }
}
