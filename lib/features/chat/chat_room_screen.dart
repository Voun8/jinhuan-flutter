import 'dart:async';
import 'dart:ui';
import 'dart:ui' as ui show Image;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/network/jinhuan_api_client.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../core/widgets/jinhuan_motion.dart';
import '../../core/widgets/red_packet_card.dart';
import '../../data/models/chat_model.dart';
import '../../data/models/gallery_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../gallery/meme_detail_screen.dart';
import 'chat_away_digest.dart';
import 'chat_daily_rank_card.dart';
import 'chat_group_notice.dart';
import 'chat_formatters.dart';
import 'duel_screen.dart';
import 'chat_group_settings_sheet.dart';
import 'chat_link_preview.dart';
import 'chat_message_body.dart';
import 'chat_search_screen.dart';
import 'chat_message_skin.dart';
import 'chat_reading_preferences.dart';
import 'chat_special_message.dart';
import '../draw/draw_screen.dart';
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

class _MentionCandidate {
  const _MentionCandidate({
    required this.mention,
    required this.displayName,
    this.avatar,
    this.subtitle,
    this.isBot = false,
  });

  final String mention;
  final String displayName;
  final String? avatar;
  final String? subtitle;
  final bool isBot;
}

/// Full-featured Jinhuan Group Chat Room screen.
class ChatRoomScreen extends ConsumerStatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.groupId,
    this.initialMessageId,
  });

  final int groupId;
  final int? initialMessageId;

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

enum _ComposerPanel { stickers, actions }

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen>
    with SingleTickerProviderStateMixin {
  final _inputController = TextEditingController();
  final _inputFocusNode = FocusNode();
  final _scrollController = ScrollController();
  final _historyScrollController = ScrollController();

  static const _timelineCenter = ValueKey('group-timeline-center');
  final _messageList = ListController();
  final _olderMessageList = ListController();
  int? _timelineStartId;
  final Map<int, GlobalKey> _messageRows = {};
  final _historyList = ListController();
  final List<_JumpBackAnchor> _backStack = [];
  final Set<int> _quickRepeatingIds = {};

  ChatMessage? _replyTarget;
  _ComposerPanel? _panel;
  bool get _showStickerDrawer => _panel == _ComposerPanel.stickers;
  bool _uploadingImage = false;
  bool _groupExited = false;
  bool _noticeDismissed = false;
  String? _mentionQuery;
  int _mentionStart = -1;
  List<_MentionCandidate> _groupMembers = const [];
  bool _loadingGroupMembers = false;
  bool _loadedGroupMembers = false;
  int? _lastMessageId;
  bool _lastWindowHadMore = false;
  bool _positioning = false;
  bool _loadingLatest = false;
  ChatState? _outgoingTimeline;
  final _timelineBoundary = GlobalKey();
  ui.Image? _outgoingFrame;
  late final _latestSlide = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 380),
  );
  late final _pageMotion = _latestSlide.drive(
    CurveTween(curve: Curves.easeInOutCubic),
  );
  late final _outgoingSlide = _pageMotion.drive(
    Tween(begin: Offset.zero, end: const Offset(0, -1)),
  );
  late final _incomingSlide = _pageMotion.drive(
    Tween(begin: const Offset(0, 1), end: Offset.zero),
  );

  bool _recordedUnreadEntry = false;
  ({int after, int count})? _unreadEntry;
  int? _entryUnreadId;
  final _away = ChatAwayTracker();

  // Initial unread positioning & pagination flags
  bool _initialPositioned = false;
  String? _initialLoadError;
  final _loadingOlder = ValueNotifier<bool>(false);
  bool _loadingNewer = false;
  bool _isNearBottom = true;

  String _replyTargetPreviewText(ChatMessage message) {
    if (message.deleted) return '消息已撤回';
    final summary = ChatFormatters.messagePreview(message.body).trim();
    if (summary.isNotEmpty) return summary;
    if (message.redPacket != null) return '[红包]';
    final images = message.viewableImages;
    if (images.isNotEmpty) {
      return images.first.kind == 'v' || images.first.isVideo ? '[视频]' : '[图片]';
    }
    if (message.mediaExpired) return '[附件已过期]';
    return '…';
  }

  List<String> _replyTargetThumbSources(ChatMessage message) {
    final images = message.viewableImages;
    if (images.isEmpty) return const [];
    return [images.first.thumbnail, images.first.url]
        .whereType<String>()
        .map((url) => url.trim())
        .where((url) => url.isNotEmpty)
        .toList(growable: false);
  }

  // Quote jump highlight & history overlay (`?around=<id>`, matching web `historyView`)
  int? _highlightedMsgId;
  Timer? _highlightTimer;
  Timer? _readReportTimer;
  Timer? _latestPoll;
  late final AppLifecycleListener _appLifecycle;
  StreamSubscription<bool>? _liveUpdates;
  int? _liveWindow;
  int _liveFailures = 0;
  DateTime? _liveRetryAt;
  List<ChatMessage>? _historyMessages;
  bool _historyLoading = false;
  String? _historyError;
  int? _historyTargetId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onMainScroll);
    _inputController.addListener(_onInputChanged);
    _appLifecycle = AppLifecycleListener(
      onInactive: _reportVisibleRead,
      onHide: () {
        if (_initialPositioned && !_groupExited) {
          _away.hide(ref.read(chatAwayClockProvider)(), _lastMessageId ?? 0);
        }
        _stopLiveUpdates();
      },
      onResume: () {
        _away.resume(ref.read(chatAwayClockProvider)());
        _liveRetryAt = null;
        _syncLiveMessages();
        _scheduleReadReport();
        unawaited(
          ref
              .read(chatProvider.notifier)
              .refreshAvailableRedPackets(widget.groupId),
        );
      },
    );
    _latestPoll = Timer.periodic(const Duration(seconds: 3), (_) {
      _syncLiveMessages();
      _scheduleReadReport();
    });
    Future<void>.microtask(() {
      if (mounted) {
        unawaited(_loadInitialMessages());
        unawaited(
          ref
              .read(chatProvider.notifier)
              .refreshAvailableRedPackets(widget.groupId),
        );
      }
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onMainScroll);
    _inputController.removeListener(_onInputChanged);
    _highlightTimer?.cancel();
    _readReportTimer?.cancel();
    _latestPoll?.cancel();
    _appLifecycle.dispose();
    _stopLiveUpdates();
    _inputController.dispose();
    _inputFocusNode.dispose();
    _latestSlide.dispose();
    _outgoingFrame?.dispose();
    _outgoingFrame = null;
    _scrollController.dispose();
    _historyScrollController.dispose();
    _loadingOlder.dispose();
    _messageList.dispose();
    _olderMessageList.dispose();
    _historyList.dispose();
    super.dispose();
  }

  void _stopLiveUpdates() {
    final updates = _liveUpdates;
    _liveUpdates = null;
    unawaited(updates?.cancel());
  }

  void _liveDisconnected() {
    _stopLiveUpdates();
    final delays = [1, 2, 4, 8, 16, 30];
    _liveRetryAt = DateTime.now().add(Duration(seconds: delays[_liveFailures]));
    if (_liveFailures < delays.length - 1) _liveFailures++;
    _syncLiveMessages();
  }

  void _syncLiveMessages({bool poll = true}) {
    if (!mounted ||
        _groupExited ||
        !_initialPositioned ||
        _positioning ||
        _loadingNewer ||
        !ref.read(sessionProvider).isLoggedIn) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null &&
        lifecycle != AppLifecycleState.resumed &&
        lifecycle != AppLifecycleState.inactive) {
      return;
    }
    final chat = ref.read(chatProvider.notifier);
    final window = chat.groupWindowVersion(widget.groupId);
    if (window == null) return;
    if (window != _liveWindow) {
      _stopLiveUpdates();
      _liveWindow = window;
      _liveRetryAt = null;
      _liveFailures = 0;
    }
    if (_liveUpdates != null) return;
    final retryAt = _liveRetryAt;
    if (retryAt == null || !DateTime.now().isBefore(retryAt)) {
      final stream = chat.watchGroupRealtime(
        widget.groupId,
        prepare: _prepareMessages,
      );
      if (stream != null) {
        _liveUpdates = stream.listen(
          (ready) {
            if (ready) _liveFailures = 0;
          },
          onDone: _liveDisconnected,
          onError: (Object error) => _liveDisconnected(),
          cancelOnError: true,
        );
        return;
      }
    }
    if (poll) unawaited(_loadNewerMessages(poll: true));
  }

  void _recordUnreadEntry(ChatGroup? group) {
    if (group == null || _recordedUnreadEntry) return;
    _recordedUnreadEntry = true;
    if (group.unread > 0) {
      _unreadEntry = (after: group.lastRead, count: group.unread);
    }
  }

  int? _entryUnreadDivider(List<ChatMessage> messages, bool hasMoreOlder) {
    if (_entryUnreadId != null) return _entryUnreadId;
    final after = _unreadEntry?.after;
    if (after == null || messages.isEmpty) return null;
    if (after > 0 && messages.first.id > after && hasMoreOlder) return null;
    return _entryUnreadId = messages
        .where((m) => m.id > after && m.countsAsUnread)
        .firstOrNull
        ?.id;
  }

  Future<void> _loadInitialMessages() async {
    if (_initialLoadError != null) {
      setState(() => _initialLoadError = null);
    }
    final initialChat = ref.read(chatProvider);
    final cached = initialChat.messagesForGroup(widget.groupId);
    final initialGroup = initialChat.groups
        .where((g) => g.id == widget.groupId)
        .firstOrNull;
    // Fast-path: if already loaded & caught up in memory, display in 0ms
    // and silently catch up new messages in the background!
    if (widget.initialMessageId == null &&
        cached.isNotEmpty &&
        (initialGroup?.unread ?? 0) == 0 &&
        !initialChat.hasMoreNewer(widget.groupId)) {
      _recordUnreadEntry(initialGroup);
      // 缓存消息直接上屏前也等待轻量皮肤元数据（带 2s 超时），避免首帧旧样再跳变。
      final pendingSkins = _prepareMessages(cached);
      if (pendingSkins != null) await pendingSkins;
      if (!mounted) return;
      setState(() => _positioning = true);
      await _scrollToMessageId(cached.last.id, alignment: 1);
      await _scrollToBottom(jump: true);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      _initialPositioned = true;
      _finishPositioning();
      _syncLiveMessages(poll: true);
      return;
    }

    final page = await ref
        .read(chatProvider.notifier)
        .loadGroupMessages(
          widget.groupId,
          around: widget.initialMessageId,
          prepare: _prepareMessages,
        );
    if (!mounted) return;
    if (page == null) {
      setState(() {
        _initialLoadError = ref.read(chatProvider).lastNotice ?? '加载消息失败';
      });
      return;
    }

    final chat = ref.read(chatProvider);
    final messages = page.items;
    final group = chat.groups.where((g) => g.id == widget.groupId).firstOrNull;
    _recordUnreadEntry(group);
    final requestedId = widget.initialMessageId;
    final quotedId =
        requestedId != null && messages.any((m) => m.id == requestedId)
        ? requestedId
        : null;
    if (messages.isNotEmpty) {
      setState(() => _positioning = true);
      final anchor =
          quotedId ??
          _entryUnreadDivider(messages, chat.hasMoreOlder(widget.groupId));
      if (anchor != null) {
        await _scrollToMessageId(
          anchor,
          alignment: quotedId == null ? 0.08 : 0.25,
        );
      } else {
        await _scrollToMessageId(messages.last.id, alignment: 1);
        if (!chat.hasMoreNewer(widget.groupId)) {
          await _scrollToBottom(jump: true);
        }
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    _initialPositioned = true;
    if (quotedId != null) _flashHighlight(quotedId);
    _finishPositioning();
    if (requestedId != null && quotedId == null) {
      JinhuanToast.show(context, '原消息无法查看');
    }
  }

  void _finishPositioning() {
    if (!mounted) return;
    _positioning = false;
    setState(() => _isNearBottom = _computeNearBottom());
    _scheduleReadReport();
    _syncLiveMessages(poll: false);
  }

  Future<void>? _prepareMessages(Iterable<ChatMessage> messages) {
    if (!mounted) return null;
    final reading = ref.read(chatReadingPreferencesProvider).value;
    return ChatMessageSkin.prepare(
      ref,
      messages,
      showBubbleSkins: reading?.showBubbleSkins ?? true,
    );
  }

  bool _computeNearBottom() {
    if (!_scrollController.hasClients) return true;
    final pos = _scrollController.position;
    return pos.maxScrollExtent - pos.pixels < 80;
  }

  void _onMainScroll() {
    if (!mounted ||
        _groupExited ||
        !_initialPositioned ||
        _positioning ||
        _historyMessages != null ||
        !_scrollController.hasClients) {
      return;
    }
    final pos = _scrollController.position;
    final nearBottom = _computeNearBottom();
    if (nearBottom != _isNearBottom) setState(() => _isNearBottom = nearBottom);

    final chat = ref.read(chatProvider);
    final olderThreshold = pos.userScrollDirection == ScrollDirection.forward
        ? 1100.0
        : 360.0;
    final newerThreshold = pos.userScrollDirection == ScrollDirection.reverse
        ? 900.0
        : 360.0;
    if (pos.extentBefore < olderThreshold &&
        chat.hasMoreOlder(widget.groupId)) {
      _loadOlderMessages();
    }
    if (pos.maxScrollExtent - pos.pixels < newerThreshold &&
        chat.hasMoreNewer(widget.groupId)) {
      _loadNewerMessages();
    }
    _scheduleReadReport(debounce: true);
  }

  (double, double)? _rowGeometry(int messageId) {
    final box = _messageRows[messageId]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return (
      RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset,
      box.size.height,
    );
  }

  int _timelineStart(List<ChatMessage> messages) {
    final index = messages.indexWhere((m) => m.id == _timelineStartId);
    return index < 0 ? 0 : index;
  }

  ChatMessage? _visibleMessage({required bool first}) {
    if (!_scrollController.hasClients) return null;
    final messages = ref.read(chatProvider).messagesForGroup(widget.groupId);
    final start = _timelineStart(messages);
    final older = _olderMessageList.isAttached
        ? _olderMessageList.visibleRange
        : null;
    final newer = _messageList.isAttached ? _messageList.visibleRange : null;
    final ranges = [
      if (older != null) (start - 1 - older.$2, start - 1 - older.$1),
      if (newer != null) (start + newer.$1, start + newer.$2),
    ];
    final top = _scrollController.offset;
    final bottom = top + _scrollController.position.viewportDimension;
    for (final (start, end) in first ? ranges : ranges.reversed) {
      final low = start.clamp(0, messages.length);
      final high = end.clamp(-1, messages.length - 1);
      for (
        var index = first ? low : high;
        index >= low && index <= high;
        index += first ? 1 : -1
      ) {
        final message = messages[index];
        final geometry = _rowGeometry(message.id);
        if (geometry == null) continue;
        final (offset, height) = geometry;
        final overlap =
            (offset + height).clamp(top, bottom) - offset.clamp(top, bottom);
        if (overlap >= height.clamp(0.0, 24.0)) return message;
      }
    }
    return null;
  }

  void _scheduleReadReport({bool debounce = false}) {
    if (_groupExited) return;
    if (debounce) {
      _readReportTimer?.cancel();
      _readReportTimer = null;
    }
    _readReportTimer ??= Timer(const Duration(milliseconds: 500), () {
      _readReportTimer = null;
      if (!mounted) return;
      // Avoid triggering a chatProvider state rebuild while the user is actively scrolling.
      if (_scrollController.hasClients &&
          _scrollController.position.isScrollingNotifier.value) {
        _scheduleReadReport(debounce: true);
        return;
      }
      _reportVisibleRead();
    });
  }

  void _reportVisibleRead({bool leaving = false}) {
    if (!mounted ||
        _groupExited ||
        !_initialPositioned ||
        _positioning ||
        _historyMessages != null ||
        (!leaving && ModalRoute.of(context)?.isCurrent != true)) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.paused) {
      return;
    }
    final visible = _visibleMessage(first: false);
    if (visible != null) {
      unawaited(
        ref
            .read(chatProvider.notifier)
            .reportGroupRead(widget.groupId, visible.id),
      );
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_loadingOlder.value || _positioning) return;
    _loadingOlder.value = true;
    try {
      await ref
          .read(chatProvider.notifier)
          .loadOlderGroupMessages(widget.groupId, prepare: _prepareMessages);
    } finally {
      if (mounted) _loadingOlder.value = false;
    }
  }

  Future<void> _loadNewerMessages({bool poll = false}) async {
    if (_loadingNewer || _positioning) return;
    _loadingNewer = true;
    final chat = ref.read(chatProvider.notifier);
    final window = chat.groupWindowVersion(widget.groupId);
    try {
      await chat.loadNewerGroupMessages(
        widget.groupId,
        poll: poll,
        prepare: _prepareMessages,
      );
    } finally {
      _loadingNewer = false;
    }
    if (mounted && window != chat.groupWindowVersion(widget.groupId)) {
      _syncLiveMessages();
    }
  }

  Future<void> _scrollToBottom({bool jump = false}) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scrollController.hasClients || _historyMessages != null) {
      return;
    }
    final position = _scrollController.position;
    if (jump) {
      _scrollController.jumpTo(position.maxScrollExtent);
    } else {
      await _scrollController.animateTo(
        position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scrollController.hasClients) return;
    if (position.maxScrollExtent - position.pixels > 1) {
      _scrollController.jumpTo(position.maxScrollExtent);
    }
    if (!_positioning) _finishPositioning();
  }

  int _messageIndex(int messageId, {bool history = false}) {
    final chat = ref.read(chatProvider);
    final messages = history
        ? (_historyMessages ?? const <ChatMessage>[])
        : chat.messagesForGroup(widget.groupId);
    return messages.indexWhere((m) => m.id == messageId);
  }

  Future<bool> _scrollToMessageId(
    int messageId, {
    bool history = false,
    double alignment = 0.25,
    double? viewportOffset,
  }) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return false;
    final index = _messageIndex(messageId, history: history);
    if (index < 0) return false;
    if (history) {
      if (!_historyList.isAttached || !_historyScrollController.hasClients) {
        return false;
      }
      _historyList.jumpToItem(
        index: index,
        scrollController: _historyScrollController,
        alignment: alignment,
      );
      return true;
    }

    final start = _timelineStart(
      ref.read(chatProvider).messagesForGroup(widget.groupId),
    );
    final older = index < start;
    final list = older ? _olderMessageList : _messageList;
    final segmentIndex = older ? start - 1 - index : index - start;
    // The list package's jump correction clamps to zero. The timeline extends
    // above zero, so use its layout estimates to build the target, then reveal
    // the measured row on either side of the center.
    for (var attempt = 0; attempt <= 3; attempt++) {
      if (!mounted ||
          !list.isAttached ||
          !_scrollController.hasClients ||
          segmentIndex >= list.numberOfItems) {
        return false;
      }
      final position = _scrollController.position;
      void reveal(double offset, double height) {
        final delta =
            viewportOffset ??
            -(position.viewportDimension - height) * alignment;
        position.jumpTo(
          (offset + delta).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      }

      if (_rowGeometry(messageId) case (final offset, final height)) {
        reveal(offset, height);
        return true;
      }
      if (attempt == 3) break;
      final height = list.extentForIndex(segmentIndex).$1;
      var extent = 0.0;
      for (var i = 0; i < segmentIndex; i++) {
        extent += list.extentForIndex(i).$1;
      }
      reveal(older ? -extent - height : extent, height);
      await WidgetsBinding.instance.endOfFrame;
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

  _JumpBackAnchor? _captureViewportAnchor({String label = '返回原处'}) {
    final message = _visibleMessage(first: true);
    if (message == null) return null;
    final geometry = _rowGeometry(message.id);
    if (geometry == null) return null;
    return _JumpBackAnchor(
      messageId: message.id,
      scrollOffset: _scrollController.offset - geometry.$1,
      label: label,
    );
  }

  void _pushBackAnchor({String label = '返回原处'}) {
    final saved = _captureViewportAnchor(label: label);
    if (saved == null) return;
    _backStack.removeWhere((anchor) => anchor.messageId == saved.messageId);
    _backStack.add(saved);
    if (_backStack.length > 10) _backStack.removeAt(0);
  }

  Future<void> _jumpToMessage(int targetId, {bool recordBack = true}) async {
    if (targetId <= 0 || _positioning) return;
    HapticFeedback.selectionClick();

    if (_messageIndex(targetId, history: true) >= 0) {
      if (await _scrollToMessageId(targetId, history: true) && mounted) {
        _flashHighlight(targetId);
      }
      return;
    }
    if (_messageIndex(targetId) >= 0) {
      if (_historyMessages != null) _closeHistoryOverlay();
      _positioning = true;
      if (recordBack) setState(_pushBackAnchor);
      if (await _scrollToMessageId(targetId) && mounted) {
        _flashHighlight(targetId);
      }
      _finishPositioning();
      return;
    }

    _readReportTimer?.cancel();
    setState(() {
      _historyMessages = const [];
      _historyLoading = true;
      _historyError = null;
      _historyTargetId = targetId;
    });
    ChatMessagesPage? page;
    String? fetchError;
    try {
      page = await ref
          .read(chatProvider.notifier)
          .fetchMessagesAround(widget.groupId, targetId);
    } on JinhuanApiException catch (e) {
      fetchError = e.message;
    } catch (_) {
      fetchError = '加载历史上下文失败，请稍后重试';
    }
    if (!mounted || _historyTargetId != targetId) return;
    final found = page?.items.any((m) => m.id == targetId) ?? false;
    if (found) await _prepareMessages(page!.items);
    if (!mounted || _historyTargetId != targetId) return;
    setState(() {
      _historyLoading = false;
      if (found) {
        _historyMessages = page!.items;
      } else {
        _historyError = fetchError ?? '原消息无法查看';
      }
    });
    if (found &&
        await _scrollToMessageId(targetId, history: true) &&
        mounted &&
        _historyTargetId == targetId) {
      _flashHighlight(targetId);
    }
  }

  void _openQuoteMessage(int targetId, int? groupId, {required bool history}) {
    if (groupId == null || groupId == widget.groupId) {
      unawaited(_jumpToMessage(targetId, recordBack: !history));
      return;
    }
    Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute<void>(
        builder: (_) =>
            ChatRoomScreen(groupId: groupId, initialMessageId: targetId),
      ),
    );
  }

  void _openQuotePost(int postId) {
    Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute<void>(
        builder: (_) => MemeDetailScreen(postId: postId),
      ),
    );
  }

  Future<void> _openSearch([String query = '']) async {
    _inputFocusNode.unfocus();
    final target = await Navigator.of(context, rootNavigator: true).push<int>(
      CupertinoPageRoute<int>(
        builder: (_) =>
            ChatSearchScreen(groupId: widget.groupId, initialQuery: query),
      ),
    );
    if (mounted && target != null) await _jumpToMessage(target);
  }

  void _closeHistoryOverlay() {
    setState(() {
      _historyMessages = null;
      _historyLoading = false;
      _historyError = null;
      _historyTargetId = null;
    });
    _scheduleReadReport();
  }

  Future<void> _returnToPreviousPosition() async {
    if (_positioning || _backStack.isEmpty) return;
    HapticFeedback.selectionClick();
    _positioning = true;
    final anchor = _backStack.last;
    if (_messageIndex(anchor.messageId) < 0) {
      final page = await ref
          .read(chatProvider.notifier)
          .loadGroupMessages(
            widget.groupId,
            around: anchor.messageId,
            prepare: _prepareMessages,
          );
      if (!mounted || page == null) {
        _finishPositioning();
        return;
      }
    }
    final restored = await _scrollToMessageId(
      anchor.messageId,
      viewportOffset: anchor.scrollOffset,
    );
    if (mounted && restored) setState(() => _backStack.removeLast());
    _finishPositioning();
  }

  Future<void> _jumpToLatest() async {
    if (_positioning) return;
    HapticFeedback.selectionClick();
    if (_historyMessages != null) _closeHistoryOverlay();
    _positioning = true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final chat = ref.read(chatProvider);
    try {
      if (!chat.hasMoreNewer(widget.groupId)) {
        setState(_backStack.clear);
        final position = _scrollController.positions.firstOrNull;
        if (reduceMotion) {
          await _scrollToBottom(jump: true);
        } else if (position != null) {
          await _animateToLatest(position);
        }
        return;
      }

      // Keep the current view in place until the new page is ready to slide in.
      setState(() {
        _outgoingTimeline = chat;
        _loadingLatest = true;
      });
      final page = await ref
          .read(chatProvider.notifier)
          .loadGroupMessages(
            widget.groupId,
            forceLatest: true,
            prepare: _prepareMessages,
          );
      if (!mounted) return;
      if (page == null) {
        JinhuanToast.show(context, '暂时无法加载最新消息，请重试');
        return;
      }
      if (!reduceMotion) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        final boundary = _timelineBoundary.currentContext?.findRenderObject();
        if (boundary is RenderRepaintBoundary &&
            boundary.hasSize &&
            !boundary.size.isEmpty) {
          _outgoingFrame = boundary.toImageSync();
          _latestSlide.value = 0;
        }
      }
      setState(() {
        _backStack.clear();
        _outgoingTimeline = null;
        _loadingLatest = false;
      });
      if (page.items.isNotEmpty) {
        await _scrollToMessageId(page.items.last.id, alignment: 1);
        await _scrollToBottom(jump: true);
        await WidgetsBinding.instance.endOfFrame;
      }
      if (mounted && _outgoingFrame != null) {
        await _latestSlide.forward().orCancel;
      }
    } on TickerCanceled {
      // The room was closed during the slide.
    } finally {
      _outgoingFrame?.dispose();
      _outgoingFrame = null;
      _outgoingTimeline = null;
      _loadingLatest = false;
      _finishPositioning();
    }
  }

  Future<void> _animateToLatest(ScrollPosition position) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      if (!mounted || !_scrollController.positions.contains(position)) return;
      final target = position.maxScrollExtent;
      if (target - position.pixels <= 1) return;
      await position.animateTo(
        target,
        duration: Duration(
          milliseconds: attempt == 0
              ? (330 +
                        32 *
                            (target - position.pixels) /
                            position.viewportDimension)
                    .clamp(360, 820)
                    .round()
              : 140,
        ),
        curve: attempt == 0 ? Curves.easeInOutCubic : Curves.easeOutCubic,
      );
      if (!mounted || !_scrollController.positions.contains(position)) return;
      // The user can take over mid-animation. Only continue if we reached
      // the previous target and lazy layout has now extended the list.
      if (position.pixels < target - 1) return;
    }
  }

  Future<void> _jumpToUnreadStart() async {
    final entry = _unreadEntry;
    if (_positioning || entry == null) return;
    HapticFeedback.selectionClick();
    _positioning = true;
    setState(() => _pushBackAnchor(label: '返回当前'));
    var targetId = _entryUnreadId;
    if (targetId == null || _messageIndex(targetId) < 0) {
      final page = await ref
          .read(chatProvider.notifier)
          .loadGroupMessages(
            widget.groupId,
            around: entry.after > 0 ? entry.after : 1,
            prepare: _prepareMessages,
          );
      if (mounted && page != null) {
        targetId = _entryUnreadDivider(page.items, page.more);
      }
    }
    if (targetId != null) await _scrollToMessageId(targetId, alignment: 0.08);
    _finishPositioning();
  }

  Future<void> _handleQuickRepeatPacket(ChatMessage msg) async {
    if (_quickRepeatingIds.contains(msg.id)) return;
    HapticFeedback.mediumImpact();
    setState(() => _quickRepeatingIds.add(msg.id));

    final outcome = await ref
        .read(chatProvider.notifier)
        .quickRepeatRedPacket(groupId: widget.groupId, messageId: msg.id);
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

    final sent = await ref
        .read(chatProvider.notifier)
        .sendGroupMessage(widget.groupId, text, replyTo: reply);
    HapticFeedback.lightImpact();
    _scrollToBottom();
    if (sent != null && mounted && reply == null) {
      unawaited(_checkMatchedPhraseRedPackets(sent.id));
    }
  }

  /// 普通群消息发送后自动匹配可领口令红包并开包（对齐网页端 `matchRedpackMessage`）。
  Future<void> _checkMatchedPhraseRedPackets(int sentMessageId) async {
    try {
      final outcomes = await ref
          .read(chatProvider.notifier)
          .matchAndOpenPhraseRedPackets(
            groupId: widget.groupId,
            sentMessageId: sentMessageId,
          );
      if (!mounted || outcomes.isEmpty) return;
      final succeeded = outcomes.where((o) => o.success).toList();
      if (succeeded.isEmpty) return;
      final first = succeeded.first;
      HapticFeedback.mediumImpact();
      if (succeeded.length == 1 && first.messageId != null) {
        await RedPacketOpenDialog.show(
          context,
          groupId: widget.groupId,
          messageId: first.messageId!,
          initialBanner: first.message,
        );
      } else {
        final totalEarned = succeeded.fold<int>(
          0,
          (sum, item) => sum + item.amount,
        );
        JinhuanToast.show(
          context,
          totalEarned > 0
              ? '自动拆开 ${succeeded.length} 个口令红包，共领到 ${ChatFormatters.formatCoins(totalEarned)} D币'
              : '已自动拆开 ${succeeded.length} 个口令红包',
          type: JinhuanToastType.success,
        );
      }
    } on JinhuanApiException catch (e) {
      debugPrint('口令红包自动匹配失败(messageId=$sentMessageId): ${e.message}');
    } catch (e) {
      debugPrint('口令红包自动匹配异常(messageId=$sentMessageId): $e');
    }
  }

  Future<void> _pickAndSendImage() async {
    if (_uploadingImage) return;
    if (!ref.read(sessionProvider).isLoggedIn) {
      JinhuanToast.show(context, '请先登录后再发送图片');
      return;
    }
    final picker = ImagePicker();
    XFile? picked;
    try {
      picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 2048,
      );
    } on PlatformException catch (e) {
      if (mounted) {
        JinhuanToast.show(
          context,
          e.message ?? '无法打开相册，请检查权限设置',
          type: JinhuanToastType.error,
        );
      }
      return;
    }
    if (picked == null || !mounted) return;

    final caption = _inputController.text.trim();
    final reply = _replyTarget;
    setState(() {
      _uploadingImage = true;
      _panel = null;
    });
    try {
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty || !mounted) return;
      int? width;
      int? height;
      try {
        final codec = await instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        width = frame.image.width;
        height = frame.image.height;
        frame.image.dispose();
        codec.dispose();
      } catch (e) {
        // 读取图片原始尺寸失败不影响继续上传，由服务端自行探测尺寸。
        debugPrint('解析待发图片宽高失败: $e');
      }

      final sent = await ref
          .read(chatProvider.notifier)
          .sendGroupImageMessage(
            widget.groupId,
            bytes: bytes,
            filename: picked.name.isNotEmpty ? picked.name : 'photo.jpg',
            rawBody: caption,
            replyTo: reply,
            width: width,
            height: height,
          );
      if (!mounted) return;
      if (sent != null) {
        if (caption.isNotEmpty) _inputController.clear();
        setState(() => _replyTarget = null);
        HapticFeedback.lightImpact();
        _scrollToBottom();
      } else {
        final err = ref.read(chatProvider).lastNotice ?? '发送图片失败，请重试';
        JinhuanToast.show(context, err, type: JinhuanToastType.error);
      }
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  static final _activeMentionPattern = RegExp(r'(?:^|\s)@([^\s@]{0,24})$');

  void _onInputChanged() {
    final value = _inputController.value;
    final sel = value.selection;
    final cursor = sel.isValid && sel.isCollapsed ? sel.baseOffset : -1;
    String? nextQuery;
    int nextStart = -1;
    if (cursor > 0 && cursor <= value.text.length) {
      final before = value.text.substring(0, cursor);
      final match = _activeMentionPattern.firstMatch(before);
      if (match != null) {
        nextQuery = match.group(1) ?? '';
        nextStart = before.lastIndexOf('@');
      }
    }
    if (nextQuery != _mentionQuery || nextStart != _mentionStart) {
      setState(() {
        _mentionQuery = nextQuery;
        _mentionStart = nextStart;
      });
      if (nextQuery != null && !_loadedGroupMembers && !_loadingGroupMembers) {
        unawaited(_loadGroupMembersForMention());
      }
    }
  }

  Future<void> _loadGroupMembersForMention() async {
    if (_loadingGroupMembers || _loadedGroupMembers) return;
    if (!ref.read(sessionProvider).isLoggedIn) return;
    _loadingGroupMembers = true;
    try {
      final data = await ref
          .read(jinhuanApiClientProvider)
          .getChatGroupMembers(widget.groupId);
      if (!mounted) return;
      final raw = data['members'] ?? data['users'];
      final parsed = <_MentionCandidate>[];
      if (raw is List) {
        for (final item in raw.whereType<Map<String, dynamic>>()) {
          final username = (item['username'] ?? '').toString().trim();
          final name = (item['nick'] ?? item['name'] ?? username)
              .toString()
              .trim();
          if (username.isEmpty && name.isEmpty) continue;
          final handle = username.isNotEmpty ? username : name;
          parsed.add(
            _MentionCandidate(
              mention: handle,
              displayName: name.isNotEmpty ? name : handle,
              avatar: item['avatar']?.toString(),
              subtitle: username.isNotEmpty && username != name
                  ? '@$username'
                  : null,
              isBot: item['is_bot'] == true || item['kind'] == 'bot',
            ),
          );
        }
      }
      setState(() {
        _groupMembers = parsed;
        _loadedGroupMembers = true;
      });
    } on JinhuanApiException catch (e) {
      // 拉取成员列表失败时回退至 @欢欢 与近期发言人，并记录原因以便排查。
      debugPrint('拉取群成员列表失败(groupId=${widget.groupId}): ${e.message}');
    } catch (e) {
      debugPrint('拉取群成员列表异常(groupId=${widget.groupId}): $e');
    } finally {
      _loadingGroupMembers = false;
    }
  }

  List<_MentionCandidate> _buildMentionCandidates(
    List<ChatMessage> messages,
    ChatGroup group,
    JinhuanUser me,
  ) {
    final query = _mentionQuery?.trim().toLowerCase();
    if (query == null) return const [];

    final candidates = <_MentionCandidate>[
      const _MentionCandidate(
        mention: '欢欢',
        displayName: '欢欢',
        avatar: '/ai-avatar.svg',
        subtitle: 'AI 助手',
        isBot: true,
      ),
    ];
    final seen = <String>{'欢欢', 'huanhuan'};

    // Recent speakers first (most likely to be @mentioned)
    for (final msg in messages.reversed) {
      if (msg.deleted || msg.isSystem) continue;
      final sender = msg.sender;
      if (sender.id == me.id && sender.id > 0) continue;
      final anon = sender.anon;
      final alias = anon?['generic'] == true ? null : anon?['name']?.toString();
      final handle = anon == null
          ? sender.username.trim()
          : (alias != null && alias.isNotEmpty
                ? alias.trim()
                : sender.displayName.trim());
      if (handle.isEmpty) continue;
      final key = handle.toLowerCase();
      if (!seen.add(key)) continue;
      candidates.add(
        _MentionCandidate(
          mention: handle,
          displayName: sender.displayName,
          avatar: sender.avatar,
          subtitle: handle != sender.displayName ? '@$handle' : null,
          isBot: sender.isBot,
        ),
      );
      if (candidates.length >= 24) break;
    }

    // Group members from server
    if (!group.isAnonymous) {
      for (final member in _groupMembers) {
        final key = member.mention.toLowerCase();
        if (key == me.username.toLowerCase()) continue;
        if (!seen.add(key)) continue;
        candidates.add(member);
      }
    }

    if (query.isEmpty) return candidates.take(12).toList();
    return candidates
        .where((c) {
          final name = c.displayName.toLowerCase();
          final handle = c.mention.toLowerCase();
          if (c.isBot &&
              (query == 'ai' || query == 'bot' || 'huanhuan'.contains(query))) {
            return true;
          }
          return name.contains(query) || handle.contains(query);
        })
        .take(12)
        .toList();
  }

  void _applyMention(_MentionCandidate candidate) {
    final value = _inputController.value;
    final cursor = value.selection.isValid
        ? value.selection.baseOffset
        : value.text.length;
    final start = _mentionStart >= 0 && _mentionStart <= cursor
        ? _mentionStart
        : cursor;
    final inserted = '@${candidate.mention} ';
    final nextText = value.text.replaceRange(start, cursor, inserted);
    _inputController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
    setState(() {
      _mentionQuery = null;
      _mentionStart = -1;
    });
    _inputFocusNode.requestFocus();
  }

  void _showMessageActionSheet(ChatMessage msg, ChatGroup group) {
    if (msg.deleted || msg.isSystem) return;
    HapticFeedback.selectionClick();
    final p = context.jinhuan;

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return SingleChildScrollView(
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
                  children: kJinhuanPickedEmojis.map((emoji) {
                    final reacted = msg.reactions.any(
                      (r) => r.emoji == emoji && r.mine,
                    );
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        onTap: () {
                          _toggleReaction(msg, emoji);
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
                          child: JinhuanEmojiGlyph(emojiKey: emoji, size: 26),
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
                    _panel = null;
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
                label: '一句回应',
                accent: p.warn,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _showBoostDialog(msg);
                },
              ),
              if (!msg.hasRedPacket && group.abyss == null)
                _ActionSheetTile(
                  icon: LucideIcons.bookmark,
                  label: '收藏消息',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    try {
                      await ref
                          .read(jinhuanApiClientProvider)
                          .favoriteChatMessage(msg.id);
                      if (mounted) {
                        JinhuanToast.show(context, '已收藏，可在「我的 → 消息收藏」查看');
                      }
                    } on JinhuanApiException catch (error) {
                      if (mounted) {
                        JinhuanToast.show(
                          context,
                          error.message,
                          type: JinhuanToastType.error,
                        );
                      }
                    }
                  },
                ),
              if (group.abyss == null)
                _ActionSheetTile(
                  icon: LucideIcons.imagePlus,
                  label: msg.memeId != null
                      ? '已转为图廊梗图 (#${msg.memeId})'
                      : '转为图廊梗图 (/to-post)',
                  accent: p.primary,
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    if (msg.memeId != null) {
                      JinhuanToast.show(context, '该消息已在图廊收录（#${msg.memeId}）');
                      return;
                    }
                    try {
                      final postId = await ref
                          .read(chatProvider.notifier)
                          .convertMessageToGalleryPost(widget.groupId, msg.id);
                      if (!mounted) return;
                      if (postId > 0) {
                        HapticFeedback.mediumImpact();
                        JinhuanToast.show(
                          context,
                          '已成功转存至图廊梗图 (#$postId)',
                          type: JinhuanToastType.success,
                        );
                      } else {
                        JinhuanToast.show(
                          context,
                          '转存完成，但未返回图廊编号',
                          type: JinhuanToastType.error,
                        );
                      }
                    } on JinhuanApiException catch (error) {
                      if (!mounted) return;
                      JinhuanToast.show(
                        context,
                        error.message,
                        type: JinhuanToastType.error,
                      );
                    } catch (_) {
                      if (!mounted) return;
                      JinhuanToast.show(
                        context,
                        '转存至图廊失败，请稍后重试',
                        type: JinhuanToastType.error,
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
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    try {
                      await ref
                          .read(chatProvider.notifier)
                          .recallMessage(widget.groupId, msg.id);
                      if (mounted) JinhuanToast.show(context, '已撤回该消息');
                    } on JinhuanApiException catch (error) {
                      if (mounted) {
                        JinhuanToast.show(
                          context,
                          error.message,
                          type: JinhuanToastType.error,
                        );
                      }
                    }
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _openDuel([String? tableId]) {
    _inputFocusNode.unfocus();
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => DuelScreen(groupId: widget.groupId, tableId: tableId),
      ),
    );
  }

  Future<void> _composerAction(String action, ChatGroup group) async {
    void sendPacket() => SendRedPacketSheet.show(
      context,
      groupId: group.id,
      groupName: group.name,
    );
    switch (action) {
      case 'image':
        _pickAndSendImage();
      case 'packet':
        sendPacket();
      case 'bag':
        await RedPacketBagSheet.show(
          context,
          groupId: group.id,
          groupName: group.name,
          onSendRedPacket: sendPacket,
        );
        if (mounted) {
          unawaited(
            ref
                .read(chatProvider.notifier)
                .refreshAvailableRedPackets(group.id),
          );
        }
      case 'duel':
        _openDuel();
    }
  }

  void _togglePanel(_ComposerPanel panel) {
    final closing = _panel == panel;
    if (!closing) _inputFocusNode.unfocus();
    setState(() => _panel = closing ? null : panel);
    if (closing && panel == _ComposerPanel.stickers) {
      _inputFocusNode.requestFocus();
    }
  }

  Widget _composerActions(ChatGroup group, int packetCount) {
    final p = context.jinhuan;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final actions = [
      ('image', '发送图片', '相册 · 原图直发', LucideIcons.image),
      if (group.abyss == null) ...[
        ('packet', '发红包', '拼手气 · 口令红包', LucideIcons.gift),
        (
          'bag',
          '群红包袋',
          packetCount > 0 ? '$packetCount 个待领' : '查看群红包',
          LucideIcons.wallet,
        ),
        ('duel', '斗D主', '群牌桌 · 青绿局', LucideIcons.gamepad2),
      ],
    ];
    final accents = p.isDark
        ? const {
            'image': Color(0xFF4EC49F),
            'packet': Color(0xFFE66850),
            'bag': Color(0xFFDCB566),
            'duel': Color(0xFFE8C474),
          }
        : const {
            'image': Color(0xFF1B7A5C),
            'packet': Color(0xFFD9483B),
            'bag': Color(0xFFB7791F),
            'duel': Color(0xFF9A6B16),
          };

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 3.5,
            margin: const EdgeInsets.only(top: 8, bottom: 10),
            decoration: BoxDecoration(
              color: p.isDark
                  ? const Color(0x45F3DFAE)
                  : const Color(0x22000000),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          GridView.builder(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: actions.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 64,
            ),
            itemBuilder: (context, index) {
              final (action, label, subtitle, icon) = actions[index];
              final accent = accents[action] ?? p.primary;
              final card = SizedBox.expand(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.isDark ? null : p.surface,
                    gradient: p.isDark
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF183030), Color(0xFF112224)],
                          )
                        : null,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: p.isDark
                          ? const Color(0x2EF3DFAE)
                          : const Color(0x14000000),
                      width: 0.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.isDark
                            ? const Color(0x2E000000)
                            : const Color(0x0B111815),
                        blurRadius: p.isDark ? 10 : 8,
                        offset: Offset(0, p.isDark ? 3 : 2),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        setState(() => _panel = null);
                        _composerAction(action, group);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Badge.count(
                              count: packetCount,
                              isLabelVisible:
                                  action == 'bag' && packetCount > 0,
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: accent.withValues(
                                    alpha: p.isDark ? 0.16 : 0.11,
                                  ),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(icon, size: 20, color: accent),
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.text,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      height: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.text2,
                                      fontSize: 11,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );

              if (reduceMotion) return card;
              return TweenAnimationBuilder<double>(
                key: ValueKey('$_panel:$action'),
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 220 + index * 24),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, (1 - value) * 8),
                    child: child,
                  ),
                ),
                child: card,
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _updateInteraction(
    Future<ChatMessage?> Function() request,
  ) async {
    try {
      final updated = await request();
      if (!mounted || updated == null || _historyMessages == null) return;
      setState(() {
        _historyMessages = [
          for (final item in _historyMessages!)
            item.id == updated.id ? updated : item,
        ];
      });
    } catch (e) {
      if (!mounted) return;
      JinhuanToast.show(
        context,
        e is JinhuanApiException ? e.message : '操作失败，请重试',
        type: JinhuanToastType.error,
      );
    }
  }

  void _toggleReaction(ChatMessage message, String emoji) {
    HapticFeedback.selectionClick();
    final key = emoji.startsWith('[') && emoji.endsWith(']')
        ? emoji.substring(1, emoji.length - 1)
        : emoji;
    _updateInteraction(
      () => ref
          .read(chatProvider.notifier)
          .toggleMessageReaction(widget.groupId, message.id, key),
    );
  }

  void _insertText(String token) {
    final value = _inputController.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    _inputController.value = TextEditingValue(
      text: value.text.replaceRange(start, end, token),
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    setState(() {});
  }

  void _mentionUser(String username, {required bool history}) {
    if (!ref.read(sessionProvider).isLoggedIn) return;
    if (history) _closeHistoryOverlay();
    final value = _inputController.value;
    final start = value.selection.isValid
        ? value.selection.start
        : value.text.length;
    final before = value.text.substring(0, start);
    final mention = '@$username ';
    if (!before.endsWith(mention)) {
      final separator = before.isNotEmpty && before.trimRight() == before
          ? ' '
          : '';
      _insertText('$separator$mention');
    }
    _inputFocusNode.requestFocus();
  }

  void _showEmojiPickerDialog(ChatMessage msg) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.viewInsetsOf(sheetCtx).bottom + 12,
        ),
        child: JinhuanEmojiPickerBoard(
          onPick: (emoji) {
            Navigator.of(sheetCtx).pop();
            _toggleReaction(msg, emoji);
          },
        ),
      ),
    );
  }

  void _setBoost(ChatMessage msg, String text) {
    _updateInteraction(
      () => ref
          .read(chatProvider.notifier)
          .addBoost(widget.groupId, msg.id, text),
    );
  }

  void _showBoostDialog(ChatMessage msg) {
    final old = msg.boosts
        .where((boost) => boost.mine && !boost.isAi)
        .firstOrNull;
    var text = old?.text ?? '';
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        void submit(String value) {
          Navigator.of(sheetCtx).pop();
          _setBoost(msg, value.trim());
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            10,
            16,
            MediaQuery.viewInsetsOf(sheetCtx).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('一句回应', style: Theme.of(sheetCtx).textTheme.titleMedium),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (index, preset) in kJinhuanBoostPresets.indexed)
                      ActionChip(
                        label: JinhuanBoostArtText(
                          text: preset,
                          presetIndex: index,
                        ),
                        onPressed: () => submit(preset),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: text,
                  maxLength: 12,
                  textInputAction: TextInputAction.send,
                  decoration: const InputDecoration(labelText: '自己写一句'),
                  onChanged: (value) => text = value,
                  onFieldSubmitted: (value) {
                    if (value.trim().isNotEmpty) submit(value);
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (old != null)
                      TextButton(
                        onPressed: () => submit(''),
                        child: const Text('撤掉我的'),
                      ),
                    FilledButton(
                      onPressed: () {
                        if (text.trim().isNotEmpty) submit(text);
                      },
                      child: Text(old == null ? '发送回应' : '修改回应'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openGroupSettings(
    ChatGroup group, {
    required bool admin,
  }) async {
    _inputFocusNode.unfocus();
    final left = await ChatGroupSettingsSheet.show(
      context,
      group: group,
      admin: admin,
    );
    if (left != true || !mounted) return;
    _groupExited = true;
    _stopLiveUpdates();
    _readReportTimer?.cancel();
    await Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final chatState = ref.watch(chatProvider);
    final me = ref.watch(sessionProvider.select((state) => state.currentUser));
    final canManage = chatState.canManageGroups ?? me.chatAdmin ?? me.isAdmin;
    final settingsAdmin = me.chatAdmin ?? canManage;
    final reading =
        ref.watch(chatReadingPreferencesProvider).value ??
        const ChatReadingPreferences();
    ref.listen(jinhuanApiClientProvider, (_, _) {
      _stopLiveUpdates();
      _liveWindow = null;
    });
    ref.listen(
      chatProvider.select(
        (state) => state.groups
            .where((g) => g.id == widget.groupId)
            .firstOrNull
            ?.abyss,
      ),
      (previous, next) {
        if (previous != null && next == null) {
          _groupExited = true;
          _stopLiveUpdates();
          _readReportTimer?.cancel();
          final route = ModalRoute.of(context);
          if (route != null && route.isActive) {
            Navigator.of(context).popUntil((page) => page == route);
            Navigator.of(context).maybePop();
          }
        }
      },
    );
    final knownGroup = chatState.groups
        .where((g) => g.id == widget.groupId)
        .firstOrNull;
    final group = knownGroup ?? ChatGroup(id: widget.groupId, name: '迷友群');
    if (_initialPositioned) _recordUnreadEntry(knownGroup);
    if (knownGroup?.unread == 0) {
      _unreadEntry = null;
      _entryUnreadId = null;
    }
    final timeline = _outgoingTimeline ?? chatState;
    final timelineGroup =
        timeline.groups.where((g) => g.id == widget.groupId).firstOrNull ??
        group;
    final messages = timeline.messagesForGroup(widget.groupId);
    final hasMoreOlder = timeline.hasMoreOlder(widget.groupId);
    final hasMoreNewer = timeline.hasMoreNewer(widget.groupId);

    final lastMessageId = messages.lastOrNull?.id;
    if (_initialPositioned &&
        !_positioning &&
        lastMessageId != null &&
        lastMessageId > (_lastMessageId ?? 0)) {
      if ((reading.autoScroll == ChatAutoScroll.always ||
              (reading.autoScroll == ChatAutoScroll.nearBottom &&
                  _isNearBottom)) &&
          !_away.holdAutoScroll(ref.read(chatAwayClockProvider)()) &&
          !_lastWindowHadMore &&
          !hasMoreNewer &&
          _historyMessages == null &&
          _backStack.isEmpty) {
        unawaited(_scrollToBottom());
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _positioning) return;
          final nearBottom = _computeNearBottom();
          if (nearBottom != _isNearBottom) {
            setState(() => _isNearBottom = nearBottom);
          }
        });
      }
    }
    _lastMessageId = lastMessageId;
    _lastWindowHadMore = hasMoreNewer;

    final openablePacketCount = messages
        .where((m) => !m.mine && m.redPacket?.canOpenFor(me.id) == true)
        .length;
    final hasServerAvailablePacket = chatState.hasAvailableRedPacket(group.id);
    final effectiveAvailableBadgeCount = openablePacketCount > 0
        ? openablePacketCount
        : (hasServerAvailablePacket ? 1 : 0);
    final packetReminder =
        reading.packetReminder(group.id) && effectiveAvailableBadgeCount > 0;

    final away = _initialPositioned && reading.showAwayDigest
        ? _away.digest(messages, me.username)
        : null;
    if (away != null && _unreadEntry == null) {
      _entryUnreadId = away.messages.first.id;
      _unreadEntry = (
        after: away.messages.first.id - 1,
        count: away.messages.length,
      );
    }
    final unreadDivider = _entryUnreadDivider(messages, hasMoreOlder);
    final showReturnPill = _backStack.isNotEmpty && _historyMessages == null;
    final showGoBottomPill =
        _historyMessages == null &&
        !showReturnPill &&
        (!_isNearBottom || hasMoreNewer);
    final showGoUnreadPill =
        _historyMessages == null &&
        !showReturnPill &&
        _unreadEntry != null &&
        _isNearBottom &&
        !hasMoreNewer &&
        (unreadDivider == null || messages.length > 1);
    final messageIndices = {
      for (final (index, message) in messages.indexed) message.id: index,
    };
    final timelineStart = messageIndices[_timelineStartId] ?? 0;
    _timelineStartId = messages.elementAtOrNull(timelineStart)?.id;
    _messageRows.removeWhere((id, _) => !messageIndices.containsKey(id));

    final page = Scaffold(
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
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
                if (group.abyss != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: p.err.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.err.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      group.abyss!.identity == null
                          ? '修罗'
                          : '${group.abyss!.identity} Lv.${group.abyss!.visits}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: p.err,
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
                Flexible(
                  child: Text(
                    '${group.online} 人在线 · ${group.members} 成员',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: JinhuanTheme.tabular(
                      Theme.of(context).textTheme.labelSmall!
                          .copyWith(color: p.text3),
                    ),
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
              child: LiquidGlassIconButton(
                icon: LucideIcons.search,
                size: 36,
                iconSize: 17,
                tooltip: '搜索聊天记录',
                onPressed: _openSearch,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Center(
              child: LiquidGlassIconButton(
                icon: LucideIcons.settings2,
                size: 36,
                iconSize: 17,
                tooltip: canManage ? '群管理' : '群设置',
                onPressed: () =>
                    _openGroupSettings(group, admin: settingsAdmin),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.primarySoft.withValues(alpha: p.isDark ? 0.55 : 0.72),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.primary.withValues(alpha: .18)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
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
              ),
            ),

          // Message stream + History Overlay + Floating Navigation Pills (matching 52dmeme.com)
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(child: ColoredBox(color: p.bg)),
                if (_initialPositioned || _positioning)
                  Visibility(
                    visible: _initialPositioned,
                    maintainState: true,
                    maintainAnimation: true,
                    maintainSize: true,
                    child: GestureDetector(
                      onTap: () {
                        FocusScope.of(context).unfocus();
                        if (_panel != null) {
                          setState(() => _panel = null);
                        }
                      },
                      child: _transitionTimeline(
                        messages.isEmpty
                            ? const JinhuanEmptyState(
                                icon: LucideIcons.messageCircleHeart,
                                title: '群里还很安静',
                                subtitle: '发第一条消息，或者 @欢欢 活跃一下气氛吧~',
                              )
                            : _buildTimeline(
                                messages,
                                messageIndices,
                                timelineStart,
                                timelineGroup,
                                unreadDivider,
                                away: away,
                                hasMoreOlder: hasMoreOlder,
                                hasMoreNewer: hasMoreNewer,
                              ),
                      ),
                    ),
                  ),
                if (!_initialPositioned)
                  if (_initialLoadError case final String error)
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(error),
                          TextButton(
                            onPressed: _loadInitialMessages,
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    )
                  else
                    const Center(child: JinhuanLoading()),

                if (_outgoingFrame case final frame?)
                  IgnorePointer(
                    child: ClipRect(
                      child: SlideTransition(
                        position: _outgoingSlide,
                        child: ColoredBox(
                          color: p.bg,
                          child: RawImage(image: frame, fit: BoxFit.fill),
                        ),
                      ),
                    ),
                  ),
                // An overlay keeps the loading indicator out of the scroll geometry
                // without rebuilding the timeline when toggling loading state.
                if (_initialPositioned && _historyMessages == null)
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _loadingOlder,
                        builder: (_, loading, _) => loading
                            ? const Center(
                                child: _ChatJumpPill(
                                  label: '正在加载历史消息…',
                                  loading: true,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),

                // Web-style History Context Overlay when jumping to a quoted message outside current window
                if (_historyMessages != null)
                  _buildHistoryOverlay(context, group),

                // Floating Bottom-Right Jump Pills (↑ 未读起点 / ↩ 返回原处 / ↓ 回到底部)
                if (_initialPositioned &&
                    _historyMessages == null &&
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
                            label: '未读起点',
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
                            label: _loadingLatest
                                ? '正在加载最新消息…'
                                : group.unread > 0
                                ? '回到最新 (${group.unread > 99 ? '99+' : group.unread})'
                                : '回到最新',
                            accent: hasMoreNewer ? p.primary : p.text2,
                            loading: _loadingLatest,
                            onTap: _loadingLatest || _outgoingFrame != null
                                ? null
                                : _jumpToLatest,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Rich bottom composer + @mention suggestions + optional sticker drawer
          IgnorePointer(
            ignoring: !_initialPositioned,
            child: _buildComposer(
              context,
              group,
              messages: messages,
              me: me,
              packetCount: packetReminder && group.abyss == null
                  ? effectiveAvailableBadgeCount
                  : 0,
            ),
          ),
        ],
      ),
    );
    return PopScope<void>(
      canPop: _panel == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _panel != null) setState(() => _panel = null);
        if (didPop) _reportVisibleRead(leaving: true);
      },
      child: page,
    );
  }

  Widget _transitionTimeline(Widget child) => ClipRect(
    child: IgnorePointer(
      ignoring: _outgoingFrame != null,
      child: SlideTransition(
        key: const ValueKey('chat-timeline-slide'),
        position: _incomingSlide,
        child: RepaintBoundary(key: _timelineBoundary, child: child),
      ),
    ),
  );

  Widget _buildTimeline(
    List<ChatMessage> messages,
    Map<int, int> messageIndices,
    int start,
    ChatGroup group,
    int? unreadDivider, {
    required bool hasMoreOlder,
    required bool hasMoreNewer,
    required ChatAwayDigest? away,
  }) {
    Widget row(int index) {
      final message = messages[index];
      return KeyedSubtree(
        key: ValueKey(message.id),
        child: RepaintBoundary(
          child: IndexedSemantics(
            index: index,
            child: Column(
              key: _messageRows.putIfAbsent(message.id, GlobalKey.new),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (unreadDivider == message.id)
                  _UnreadDividerBanner(
                    count: _unreadEntry!.count,
                    away: away,
                    onDigest: away == null
                        ? null
                        : () async {
                            final id = await showChatAwayDigest(
                              context,
                              away,
                              group.name,
                            );
                            if (!mounted) return;
                            setState(_away.dismissBrief);
                            if (id != null) await _jumpToMessage(id);
                          },
                    onSummary: away == null
                        ? null
                        : () => showChatAwayAiSummary(context, group.id),
                  ),
                _buildMessageTile(
                  message,
                  group,
                  previous: index > 0 ? messages[index - 1] : null,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Keep the first loaded row at the origin as the upper sliver grows.
    return CustomScrollView(
      controller: _scrollController,
      physics: _ChatViewportPhysics(
        keepBottom: () =>
            _initialPositioned &&
            !_positioning &&
            _historyMessages == null &&
            !ref.read(chatProvider).hasMoreNewer(widget.groupId),
      ),
      center: _timelineCenter,
      semanticChildCount: messages.length,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          sliver: SuperSliverList.builder(
            listController: _olderMessageList,
            addSemanticIndexes: false,
            itemCount: start + (hasMoreOlder ? 1 : 0),
            findChildIndexCallback: (key) {
              final index = key is ValueKey<int>
                  ? messageIndices[key.value]
                  : null;
              return index != null && index < start ? start - 1 - index : null;
            },
            itemBuilder: (_, index) => index < start
                ? row(start - 1 - index)
                : ValueListenableBuilder<bool>(
                    valueListenable: _loadingOlder,
                    builder: (_, loading, child) => IgnorePointer(
                      ignoring: loading,
                      child: Opacity(opacity: loading ? 0 : 1, child: child),
                    ),
                    child: _buildPageBoundaryButton(
                      label: '加载更早的消息',
                      icon: LucideIcons.chevronUp,
                      onTap: _loadOlderMessages,
                    ),
                  ),
          ),
        ),
        SliverPadding(
          key: _timelineCenter,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
          sliver: _ChatCenterSliver(
            listController: _messageList,
            firstRow: (
              messages[start].id,
              _continuesSender(
                messages[start],
                start > 0 ? messages[start - 1] : null,
              ),
            ),
            child: SuperSliverList.builder(
              listController: _messageList,
              addSemanticIndexes: false,
              itemCount: messages.length - start + (hasMoreNewer ? 1 : 0),
              findChildIndexCallback: (key) {
                final index = key is ValueKey<int>
                    ? messageIndices[key.value]
                    : null;
                return index != null && index >= start ? index - start : null;
              },
              itemBuilder: (_, index) => start + index < messages.length
                  ? row(start + index)
                  : _buildPageBoundaryButton(
                      label: '加载更新的消息',
                      icon: LucideIcons.chevronDown,
                      onTap: _loadNewerMessages,
                    ),
            ),
          ),
        ),
      ],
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
                  ? const Center(child: JinhuanLoading())
                  : _historyError != null
                  ? Center(child: Text(_historyError!))
                  : SuperListView.builder(
                      controller: _historyScrollController,
                      listController: _historyList,
                      cacheExtent: 600,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
                      itemCount: items.length,
                      itemBuilder: (context, index) => RepaintBoundary(
                        child: _buildMessageTile(
                          items[index],
                          group,
                          previous: index > 0 ? items[index - 1] : null,
                          history: true,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  bool _continuesSender(ChatMessage message, ChatMessage? previous) =>
      previous != null &&
      !previous.deleted &&
      !message.deleted &&
      !previous.isSystem &&
      !message.isSystem &&
      previous.sender.id == message.sender.id &&
      previous.sender.username == message.sender.username;

  Widget _buildMessageTile(
    ChatMessage message,
    ChatGroup group, {
    required ChatMessage? previous,
    bool history = false,
  }) {
    final reply = message.replyTo;
    final packet = message.redPacket;
    final sender = message.sender;
    final continuation = _continuesSender(message, previous);
    final anon = sender.anon;
    final alias = anon?['generic'] == true ? null : anon?['name']?.toString();
    final username = anon == null
        ? sender.username
        : alias != null && alias.isNotEmpty
        ? alias
        : sender.displayName;
    final canMention =
        (!message.mine || (!group.isAnonymous && anon == null)) &&
        username.trim().isNotEmpty;
    final canSwipeReply =
        !message.deleted &&
        !message.isSystem &&
        !message.isDailyRank &&
        message.systemKind != 'release_notice';
    final duel =
        message.systemKind == 'duel_open' ||
        message.systemKind == 'duel_result';
    final currentUserId = ref.read(sessionProvider).currentUser.id;
    final tile = _GroupMessageTile(
      onDuel: group.abyss == null && duel && !message.deleted
          ? () => _openDuel(
              message.systemKind == 'duel_open'
                  ? message.systemRef?.split(':').first
                  : null,
            )
          : null,
      message: message,
      continuation: continuation,
      isAnonymousGroup: group.isAnonymous,
      inHistoryOverlay: history,
      currentUserId: currentUserId,
      highlighted: _highlightedMsgId == message.id,
      isQuickRepeating: _quickRepeatingIds.contains(message.id),
      onMentionSender: canMention
          ? () => _mentionUser(username, history: history)
          : null,
      onOpenActions: () => _showMessageActionSheet(message, group),
      onJumpToReply: reply != null && reply.id > 0 && !reply.deleted
          ? () => _jumpToMessage(reply.id, recordBack: !history)
          : null,
      onJumpToQuote: (id, groupId) =>
          _openQuoteMessage(id, groupId, history: history),
      onOpenQuotePost: _openQuotePost,
      onOpenHashtag: (tag) {
        if (group.abyss == null) _openSearch('#$tag');
      },
      onOpenImage: (index) => _openMessageImage(message, index, history),
      onToggleReaction: (emoji) => _toggleReaction(message, emoji),
      onTapRedPacket: packet == null
          ? null
          : () => RedPacketOpenDialog.show(
              context,
              groupId: widget.groupId,
              messageId: message.id,
              initialMessage: message,
            ),
      onQuickRepeatRedPacket:
          packet != null &&
              packet.mode == 'phrase' &&
              packet.canOpenFor(currentUserId)
          ? () => _handleQuickRepeatPacket(message)
          : null,
    );
    return Padding(
      key: ValueKey(message.id),
      padding: EdgeInsets.only(top: continuation ? 1 : 6, bottom: 6),
      child: canSwipeReply
          ? _SwipeToReplyTile(
              onReply: () {
                if (history) _closeHistoryOverlay();
                setState(() {
                  _replyTarget = message;
                  _panel = null;
                });
                _inputFocusNode.requestFocus();
              },
              child: tile,
            )
          : tile,
    );
  }

  bool _isMediaHeroVisible(String tag) =>
      JinhuanMediaHero.isVisibleInViewport(context, tag);

  void _openMessageImage(ChatMessage message, int index, bool history) {
    final messages = history
        ? _historyMessages ?? const <ChatMessage>[]
        : ref.read(chatProvider).messagesForGroup(widget.groupId);
    final images = <MemeMediaItem>[];
    final heroTags = <String?>[];
    int? selected;
    for (final item in messages) {
      final media = item.viewableImages;
      if (item.id == message.id && index < media.length) {
        selected = images.length + index;
      }
      for (var i = 0; i < media.length; i++) {
        images.add(media[i]);
        heroTags.add(
          history
              ? 'history-chat-media:${item.id}:$i'
              : 'chat-media:${item.id}:$i',
        );
      }
    }
    final useFallback = selected == null;
    // Clear the route's focus history before the viewer can restore the keyboard.
    _inputFocusNode.unfocus();
    showJinhuanImageViewer(
      context,
      images: useFallback ? message.viewableImages : images,
      initialIndex: selected ?? index,
      respectBlur: true,
      heroTags: useFallback ? null : heroTags,
      isHeroVisible: useFallback ? null : _isMediaHeroVisible,
    );
  }

  Widget _buildComposer(
    BuildContext context,
    ChatGroup group, {
    required List<ChatMessage> messages,
    required int packetCount,
    required JinhuanUser me,
  }) {
    final p = context.jinhuan;
    final hasText = _inputController.text.trim().isNotEmpty;
    final mentionCandidates = _mentionQuery == null
        ? const <_MentionCandidate>[]
        : _buildMentionCandidates(messages, group, me);

    return JinhuanGlassBar(
      showTopBorder: true,
      blurSigma: 0,
      padding: EdgeInsets.zero,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mentionCandidates.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 204),
                decoration: BoxDecoration(
                  color: p.surface,
                  border: Border(bottom: BorderSide(color: p.line, width: 0.7)),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: mentionCandidates.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 0.5, indent: 50, color: p.line),
                  itemBuilder: (context, index) {
                    final c = mentionCandidates[index];
                    return InkWell(
                      onTap: () => _applyMention(c),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        child: Row(
                          children: [
                            JinhuanAvatar(
                              name: c.displayName,
                              imageUrl: c.avatar,
                              size: 28,
                              isOnline: c.isBot,
                              badgeEmoji: c.isBot ? '🤖' : null,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      c.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: p.text,
                                      ),
                                    ),
                                  ),
                                  if (c.subtitle != null) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: c.isBot
                                          ? const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            )
                                          : EdgeInsets.zero,
                                      decoration: c.isBot
                                          ? BoxDecoration(
                                              color: p.primarySoft,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            )
                                          : null,
                                      child: Text(
                                        c.subtitle!,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: c.isBot
                                              ? FontWeight.w700
                                              : FontWeight.w400,
                                          color: c.isBot ? p.primary : p.text3,
                                        ),
                                      ),
                                    ),
                                  ],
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
                          Row(
                            children: [
                              Expanded(
                                child: JinhuanReplyText(
                                  text: _replyTargetPreviewText(_replyTarget!),
                                  maxLines: 1,
                                  stickerSize: 14,
                                  stylePresets: false,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(fontSize: 11.5),
                                ),
                              ),
                              if (!_replyTarget!.deleted &&
                                  _replyTargetThumbSources(_replyTarget!).isNotEmpty) ...[
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: JinhuanMediaImage(
                                      sources: _replyTargetThumbSources(_replyTarget!),
                                      fit: BoxFit.cover,
                                      decodeWidth: 64,
                                    ),
                                  ),
                                ),
                              ],
                            ],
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
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Builder(
                builder: (context) {
                  final actionsOpen = _panel == _ComposerPanel.actions;
                  final reduceMotion = MediaQuery.disableAnimationsOf(context);
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // 第一层：磨砂输入胶囊 + 仅保留内联笑脸辅助钮（单行与右侧 44×44 圆钮严格同高）
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: LiquidGlassSurface(
                            borderRadius: BorderRadius.circular(22),
                            enableBlur: false,
                            elevation: 0.3,
                            tintColor: p.isDark
                                ? const Color(0xFF132524)
                                : Colors.white,
                            tintOpacity: p.isDark ? 0.78 : 0.88,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 43,
                                    ),
                                    child: Center(
                                      heightFactor: 1,
                                      child: TextField(
                                        controller: _inputController,
                                        focusNode: _inputFocusNode,
                                        minLines: 1,
                                        maxLines: 4,
                                        textAlignVertical:
                                            TextAlignVertical.center,
                                        textInputAction: TextInputAction.send,
                                        onTap: () {
                                          if (_panel != null) {
                                            setState(() => _panel = null);
                                          }
                                        },
                                        onChanged: (_) => setState(() {}),
                                        onSubmitted: (_) => _sendText(),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          isCollapsed: true,
                                          filled: false,
                                          hintText: group.isAnonymous
                                              ? '匿名聊点什么…'
                                              : '聊点什么…',
                                          hintMaxLines: 1,
                                          contentPadding:
                                              const EdgeInsets.fromLTRB(
                                                14,
                                                10,
                                                8,
                                                10,
                                              ),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    0,
                                    3.5,
                                    3.5,
                                    3.5,
                                  ),
                                  child: SizedBox.square(
                                    dimension: 36,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _showStickerDrawer
                                            ? (p.isDark
                                                  ? const Color(0x284EC49F)
                                                  : p.primarySoft)
                                            : Colors.transparent,
                                      ),
                                      child: Material(
                                        color: Colors.transparent,
                                        shape: const CircleBorder(),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          customBorder: const CircleBorder(),
                                          onTap: () => _togglePanel(
                                            _ComposerPanel.stickers,
                                          ),
                                          child: Tooltip(
                                            message: _showStickerDrawer
                                                ? '收起贴纸'
                                                : '表情贴纸',
                                            child: Center(
                                              child: Icon(
                                                _showStickerDrawer
                                                    ? LucideIcons.keyboard
                                                    : LucideIcons.smile,
                                                size: 20,
                                                color: _showStickerDrawer
                                                    ? (p.isDark
                                                          ? const Color(
                                                              0xFF4EC49F,
                                                            )
                                                          : p.primary)
                                                    : p.text2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // 第二层：独立 44×44 圆形加号功能按钮（单一 plus 图标旋转 45°）
                      SizedBox.square(
                        dimension: 44,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: actionsOpen
                                ? (p.isDark
                                      ? const Color(0x3CDCB566)
                                      : p.primarySoft)
                                : (p.isDark
                                      ? const Color(0xCC172D2E)
                                      : p.surface),
                            border: Border.all(
                              color: actionsOpen
                                  ? (p.isDark
                                        ? const Color(0x8CF3DFAE)
                                        : p.primary.withValues(alpha: 0.35))
                                  : (p.isDark
                                        ? const Color(0x4AC9A35A)
                                        : const Color(0x17000000)),
                              width: 0.9,
                            ),
                            boxShadow: p.isDark
                                ? null
                                : const [
                                    BoxShadow(
                                      color: Color(0x0D000000),
                                      blurRadius: 8,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _uploadingImage
                                  ? null
                                  : () => _togglePanel(_ComposerPanel.actions),
                              child: Tooltip(
                                message: '更多功能',
                                child: Center(
                                  child: _uploadingImage
                                      ? const JinhuanLoading(
                                          dimension: 17,
                                          strokeWidth: 2,
                                        )
                                      : Badge.count(
                                          count: packetCount,
                                          isLabelVisible: packetCount > 0,
                                          offset: const Offset(6, -6),
                                          child: AnimatedRotation(
                                            turns: actionsOpen ? 0.125 : 0,
                                            duration: reduceMotion
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 240,
                                                  ),
                                            curve: JinhuanMotion.curve,
                                            child: Icon(
                                              LucideIcons.plus,
                                              size: 20,
                                              color: actionsOpen
                                                  ? (p.isDark
                                                        ? const Color(
                                                            0xFFFFF3D2,
                                                          )
                                                        : p.primary)
                                                  : (p.isDark
                                                        ? const Color(
                                                            0xFFF3DFAE,
                                                          )
                                                        : p.text),
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // 第三层：独立 44×44 圆形主行动发送按钮
                      SizedBox.square(
                        dimension: 44,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hasText && !p.isDark
                                ? p.primary
                                : (hasText
                                      ? null
                                      : (p.isDark
                                            ? const Color(0x0EEBF4F0)
                                            : p.surface2)),
                            gradient: hasText && p.isDark
                                ? const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFFF1D48F),
                                      Color(0xFFC99A44),
                                    ],
                                  )
                                : null,
                            border: Border.all(
                              color: hasText
                                  ? Colors.transparent
                                  : (p.isDark
                                        ? const Color(0x1AF3DFAE)
                                        : const Color(0x12000000)),
                              width: 0.8,
                            ),
                            boxShadow: hasText
                                ? [
                                    BoxShadow(
                                      color: p.isDark
                                          ? const Color(0x4DC99A44)
                                          : p.primary.withValues(alpha: 0.25),
                                      blurRadius: 12,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Material(
                            color: Colors.transparent,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: hasText ? () => _sendText() : null,
                              child: Tooltip(
                                message: '发送',
                                child: Center(
                                  child: Icon(
                                    LucideIcons.sendHorizontal,
                                    size: 18,
                                    color: hasText
                                        ? (p.isDark
                                              ? const Color(0xFF261806)
                                              : p.primaryInk)
                                        : p.text3.withValues(alpha: 0.55),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            _buildComposerPanel(group, packetCount),
          ],
        ),
      ),
    );
  }

  Widget _buildComposerPanel(ChatGroup group, int packetCount) {
    final p = context.jinhuan;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final panel = switch (_panel) {
      _ComposerPanel.actions => _composerActions(group, packetCount),
      _ComposerPanel.stickers => JinhuanEmojiPickerBoard(
        height: 308,
        onPick: _insertText,
      ),
      null => const SizedBox.shrink(),
    };

    return AnimatedSize(
      duration: reduceMotion
          ? Duration.zero
          : JinhuanMotion.sheet,
      curve: JinhuanMotion.curve,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.hardEdge,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _panel == null
              ? Colors.transparent
              : (p.isDark
                    ? const Color(0xCC0D1B1E)
                    : p.bg.withValues(alpha: 0.68)),
          border: Border(
            top: BorderSide(
              color: _panel == null
                  ? Colors.transparent
                  : (p.isDark
                        ? const Color(0x28C9A35A)
                        : const Color(0x14000000)),
              width: 0.7,
            ),
          ),
        ),
        child: AnimatedSwitcher(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          switchInCurve: JinhuanMotion.curve,
          switchOutCurve: JinhuanMotion.reverseCurve,
          transitionBuilder: (child, animation) {
            if (reduceMotion) return child;
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: KeyedSubtree(key: ValueKey(_panel), child: panel),
        ),
      ),
    );
  }
}

class _ChatCenterSliver extends SingleChildRenderObjectWidget {
  const _ChatCenterSliver({
    required this.listController,
    required this.firstRow,
    required super.child,
  });

  final ListController listController;
  final (int, bool) firstRow;

  @override
  _RenderChatCenterSliver createRenderObject(BuildContext context) =>
      _RenderChatCenterSliver(listController, firstRow);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderChatCenterSliver renderObject,
  ) {
    renderObject.firstRow = firstRow;
  }
}

class _RenderChatCenterSliver extends RenderProxySliver {
  _RenderChatCenterSliver(this._list, this._firstRow);

  final ListController _list;
  (int, bool) _firstRow;
  (int, bool, double)? _lastMeasurement;

  set firstRow((int, bool) value) {
    if (_firstRow == value) return;
    _firstRow = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    if (geometry!.scrollOffsetCorrection != null) return;
    final previous = _lastMeasurement;
    _lastMeasurement = null;
    if (constraints.scrollOffset > 0 ||
        constraints.remainingPaintExtent == 0 ||
        !_list.isAttached ||
        _list.numberOfItems == 0) {
      return;
    }

    final (extent, estimated) = _list.extentForIndex(0);
    if (estimated) return;
    final (id, continued) = _firstRow;
    _lastMeasurement = (id, continued, extent);
    if (previous case (final oldId, final wasContinued, final oldExtent)
        when id == oldId && wasContinued != continued && extent != oldExtent) {
      // The origin stays at the top of this row. Keep its body in place when
      // a newly loaded predecessor changes the height of the sender header.
      geometry = SliverGeometry(scrollOffsetCorrection: extent - oldExtent);
    }
  }
}

/// Keep the newest row above the composer as the keyboard or sticker panel
/// changes the viewport, without moving a user who is reading history.
class _ChatViewportPhysics extends ScrollPhysics {
  const _ChatViewportPhysics({required this.keepBottom, super.parent});

  final bool Function() keepBottom;

  @override
  _ChatViewportPhysics applyTo(ScrollPhysics? ancestor) => _ChatViewportPhysics(
    keepBottom: keepBottom,
    parent: buildParent(ancestor),
  );

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (keepBottom() &&
        !isScrolling &&
        oldPosition.extentAfter < 80 &&
        newPosition.viewportDimension != oldPosition.viewportDimension) {
      return newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

class _UnreadDividerBanner extends StatelessWidget {
  const _UnreadDividerBanner({
    required this.count,
    this.away,
    this.onDigest,
    this.onSummary,
  });

  final int count;
  final ChatAwayDigest? away;
  final VoidCallback? onDigest;
  final VoidCallback? onSummary;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final label = count > 0
        ? '以下是新消息（${count > 99 ? '99+' : count} 条未读）'
        : '以下是新消息';
    final line = Padding(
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
    final brief = away;
    if (brief == null) return line;
    return Column(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            brief.summary,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: p.text2),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(onPressed: onDigest, child: const Text('速览')),
            TextButton(onPressed: onSummary, child: const Text('AI 摘要')),
          ],
        ),
      ],
    );
  }
}

class _ChatJumpPill extends StatelessWidget {
  const _ChatJumpPill({
    this.icon,
    required this.label,
    this.accent,
    this.onTap,
    this.highlighted = false,
    this.loading = false,
  });

  final IconData? icon;
  final String label;
  final Color? accent;
  final VoidCallback? onTap;
  final bool highlighted;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final foreground = highlighted ? p.primaryInk : accent ?? p.text2;
    return LiquidGlassCapsule(
      onTap: onTap,
      isInteractive: onTap != null,
      enableBlur: false,
      elevation: 1.0,
      tintColor: highlighted ? p.primary : p.surface,
      tintOpacity: 1,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            JinhuanLoading(
              dimension: 14,
              strokeWidth: 1.8,
              color: foreground,
              secondaryColor: foreground,
            )
          else
            Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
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

class _SwipeToReplyTile extends StatefulWidget {
  const _SwipeToReplyTile({required this.onReply, required this.child});

  final VoidCallback onReply;
  final Widget child;

  @override
  State<_SwipeToReplyTile> createState() => _SwipeToReplyTileState();
}

class _SwipeToReplyTileState extends State<_SwipeToReplyTile> {
  static const _triggerDistance = 44.0;
  static const _maxPull = 68.0;

  double _offset = 0;
  bool _triggered = false;

  void _onHorizontalDragStart(DragStartDetails details) {
    _triggered = false;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final dx = details.delta.dx;
    // Leftward swipe (right-to-left) never conflicts with iOS left-edge back gesture.
    final nextRaw = _offset + dx;
    final next = nextRaw < 0
        ? (nextRaw.abs() <= _triggerDistance
                  ? nextRaw
                  : -_triggerDistance -
                        (nextRaw.abs() - _triggerDistance) * 0.35)
              .clamp(-_maxPull, 0.0)
        : 0.0;
    if (next == _offset) return;
    final nowTriggered = next.abs() >= _triggerDistance;
    if (nowTriggered && !_triggered) {
      HapticFeedback.mediumImpact();
    }
    setState(() {
      _offset = next;
      _triggered = nowTriggered;
    });
  }

  void _finishDrag({bool allowTrigger = true}) {
    final shouldReply = allowTrigger && _triggered;
    if (_offset != 0 || _triggered) {
      setState(() {
        _offset = 0;
        _triggered = false;
      });
    }
    if (shouldReply) {
      widget.onReply();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget content = widget.child;
    if (_offset != 0) {
      final p = context.jinhuan;
      final progress = (_offset.abs() / _triggerDistance).clamp(0.0, 1.0);
      content = Stack(
        alignment: Alignment.centerRight,
        children: [
          if (progress > 0.05)
            Positioned(
              right: 6,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.65 + progress * 0.35,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _triggered ? p.primary : p.surface2,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _triggered ? p.primary : p.line,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      LucideIcons.reply,
                      size: 16,
                      color: _triggered ? p.primaryInk : p.text2,
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(offset: Offset(_offset, 0), child: content),
        ],
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: (_) => _finishDrag(allowTrigger: true),
      onHorizontalDragCancel: () => _finishDrag(allowTrigger: false),
      child: content,
    );
  }
}

class _ParsedTileBody {
  _ParsedTileBody(ChatMessage message) {
    final hasRedPacket = message.redPacket != null;
    final shareBody = ChatFormatters.stripQuotes(message.body);
    drawCard = hasRedPacket ? null : ChatDrawShare.parse(shareBody);
    final hasShare = drawCard != null;
    final socialText = stripChatSocialLinks(message.body);
    textBody = hasShare
        ? ChatFormatters.quotePattern
              .allMatches(message.body)
              .map((match) => match[0]!)
              .join('\n')
        : socialText;
    images = message.viewableImages;
    final body = message.body.trim();
    stickers = jinhuanStandaloneStickerKeys(body);
    showTextBubble =
        textBody.trim().isNotEmpty &&
        stickers.isEmpty &&
        !(hasRedPacket && body.startsWith('[红包]')) &&
        !(images.isNotEmpty && body == message.linkedImage) &&
        socialText.isNotEmpty;
    hasHttpLink = !hasShare && body.contains('http');
  }

  late final ChatDrawShare? drawCard;
  late final String textBody;
  late final List<MemeMediaItem> images;
  late final List<String> stickers;
  late final bool showTextBubble;
  late final bool hasHttpLink;
}

final _parsedTileCache = Expando<_ParsedTileBody>();

class _GroupMessageTile extends ConsumerWidget {
  const _GroupMessageTile({
    required this.message,
    required this.continuation,
    required this.isAnonymousGroup,
    this.onDuel,
    this.inHistoryOverlay = false,
    this.currentUserId = 0,
    required this.onOpenActions,
    required this.onToggleReaction,
    required this.onJumpToQuote,
    required this.onOpenQuotePost,
    required this.onOpenHashtag,
    required this.onOpenImage,
    this.highlighted = false,
    this.isQuickRepeating = false,
    this.onMentionSender,
    this.onJumpToReply,
    this.onTapRedPacket,
    this.onQuickRepeatRedPacket,
  });

  final ChatMessage message;
  final bool continuation;
  final bool isAnonymousGroup;
  final VoidCallback? onDuel;

  /// 是否处于历史回看遮罩层；用于隔离 Hero Tag 命名空间避免同屏双 Hero 崩溃。
  final bool inHistoryOverlay;
  final int currentUserId;
  final VoidCallback onOpenActions;
  final ValueChanged<String> onToggleReaction;
  final void Function(int, int?) onJumpToQuote;
  final ValueChanged<int> onOpenQuotePost;
  final ValueChanged<String> onOpenHashtag;
  final ValueChanged<int> onOpenImage;
  final bool highlighted;
  final bool isQuickRepeating;
  final VoidCallback? onMentionSender;
  final VoidCallback? onJumpToReply;
  final VoidCallback? onTapRedPacket;
  final VoidCallback? onQuickRepeatRedPacket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;

    if (message.isDailyRank) return ChatDailyRankCard(body: message.body);
    if (message.systemKind == 'release_notice') {
      return ChatReleaseNotice(body: message.body, deleted: message.deleted);
    }
    if (message.isSystem || message.deleted) {
      return ChatGroupNotice(
        message: message,
        anonymous: isAnonymousGroup,
        onDuel: onDuel,
      );
    }

    final reading =
        ref.watch(chatReadingPreferencesProvider).value ??
        const ChatReadingPreferences();
    final alignRight = message.mine && reading.ownMessagesOnRight;
    void openLink(Uri uri) {
      final server = Uri.parse(ref.read(jinhuanApiClientProvider).serverOrigin);
      openChatLink(
        context,
        uri,
        confirmExternal: reading.confirmExternalLinks,
        siteHost: server.host,
        onConfirmPreferenceChanged: (enabled) {
          unawaited(
            ref.read(chatReadingPreferencesProvider.notifier).save(
              reading.copyWith(confirmExternalLinks: enabled),
            ),
          );
        },
      );
    }

    final maxBubbleWidth = (MediaQuery.sizeOf(context).width - 69).clamp(
      0.0,
      640.0,
    );
    final hasRedPacket = message.redPacket != null;
    final parsed = _parsedTileCache[message] ??= _ParsedTileBody(message);
    final drawCard = parsed.drawCard;
    final hasShare = drawCard != null;
    final textBody = parsed.textBody;
    final images = parsed.images;
    final stickers = parsed.stickers;
    final showTextBubble = parsed.showTextBubble;

    final account =
        message.mine && !isAnonymousGroup && message.sender.anon == null
        ? ref.watch(sessionProvider.select((state) => state.currentUser))
        : null;
    final sender = account != null && account.id == message.sender.id
        ? message.sender.copyWith(deco: account.deco)
        : message.sender;
    final skin = ChatMessageSkin.resolve(ref, sender);
    final avatar = SizedBox(
      width: ChatMessageSkin.avatarSize,
      child: continuation
          ? null
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: onMentionSender,
              child: skin.avatar(
                message.sender,
                showBotBadge: !isAnonymousGroup && message.sender.isBot,
              ),
            ),
    );

    final timestamp = Text(
      ChatFormatters.formatClock(message.createdAt),
      maxLines: 1,
      softWrap: false,
      style: JinhuanTheme.tabular(
        Theme.of(context).textTheme.labelSmall!.copyWith(fontSize: 10.5),
      ),
    );
    final header = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: alignRight
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (alignRight) ...[timestamp, const SizedBox(width: 4)],
        Flexible(child: skin.identity(context, sender, compact: true)),
        if (!alignRight) ...[const SizedBox(width: 4), timestamp],
      ],
    );

    final contentColumn = Column(
      crossAxisAlignment: alignRight
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        if (!continuation)
          Padding(padding: const EdgeInsets.only(bottom: 5), child: header),
        if (message.replyTo case final ChatReplyPreview reply)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxBubbleWidth),
              child: _QuoteReplyPreview(reply: reply, onTap: onJumpToReply),
            ),
          ),
        if (showTextBubble)
          GestureDetector(
            onTap: onOpenActions,
            onLongPress: onOpenActions,
            child: skin.messageBubble(
              mine: message.mine,
              showSkin: reading.showBubbleSkins,
              width: maxBubbleWidth,
              child: ChatMessageBody(
                body: textBody,
                onJumpToMessage: onJumpToQuote,
                onOpenPost: onOpenQuotePost,
                onOpenHashtag: onOpenHashtag,
                onOpenLink: openLink,
              ),
            ),
          ),
        if (drawCard != null)
          GestureDetector(
            onLongPress: onOpenActions,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxBubbleWidth),
              child: ChatDrawCard(
                card: drawCard,
                onInspect: () => DrawScreen.open(context, cardId: drawCard.id),
                onOpenDraw: () => DrawScreen.open(context),
              ),
            ),
          ),
        if (stickers.isNotEmpty)
          GestureDetector(
            onTap: onOpenActions,
            onLongPress: onOpenActions,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: alignRight ? WrapAlignment.end : WrapAlignment.start,
              children: [
                for (final sticker in stickers)
                  JinhuanEmojiGlyph(emojiKey: sticker, size: 64, thumb: false),
              ],
            ),
          ),
        if (reading.linkPreviews && parsed.hasHttpLink)
          ChatLinkPreviews(
            message: message,
            width: maxBubbleWidth,
            alignRight: alignRight,
            onOpen: openLink,
          ),
        if (message.mediaExpired)
          Text('附件已过期，无法查看', style: Theme.of(context).textTheme.bodySmall),
        for (final (index, image) in images.indexed)
          Padding(
            padding: EdgeInsets.only(
              top:
                  showTextBubble || hasShare || stickers.isNotEmpty || index > 0
                  ? 6
                  : 0,
            ),
            child: _ChatImage(
              key: inHistoryOverlay
                  ? ValueKey((
                      'history',
                      message.id,
                      index,
                      image.url,
                      image.thumbnail,
                    ))
                  : ValueKey((message.id, index, image.url, image.thumbnail)),
              image: image,
              width: 594 * reading.mediaSize.scale,
              heroTag: inHistoryOverlay
                  ? 'history-chat-media:${message.id}:$index'
                  : 'chat-media:${message.id}:$index',
              onOpen: () => onOpenImage(index),
              onLongPress: onOpenActions,
            ),
          ),
        if (hasRedPacket) ...[
          if (showTextBubble) const SizedBox(height: 8),
          Builder(
            builder: (context) {
              final rp = message.redPacket!;
              final selfBlocked = rp.isSelfClaimBlockedFor(currentUserId);
              final status = selfBlocked && !rp.isSettled && !rp.claimedByMe
                  ? RedPacketStatus.owned
                  : ChatFormatters.redPacketStatus(rp);
              final subtitle = selfBlocked && !rp.isSettled && !rp.claimedByMe
                  ? '自己发出的 D币红包 · 点击查看领取记录'
                  : ChatFormatters.redPacketSubtitle(rp);
              return GestureDetector(
                onLongPress: onOpenActions,
                child: RedPacketCard(
                  width: maxBubbleWidth.clamp(220.0, 268.0),
                  prompt: rp.prompt,
                  kind: ChatFormatters.redPacketKind(rp),
                  status: status,
                  subtitle: subtitle,
                  amountLabel: rp.totalAmount > 0
                      ? '${ChatFormatters.formatCoins(rp.totalAmount)} ${rp.currency}'
                      : null,
                  remainingText: ChatFormatters.redPacketRemainingText(rp),
                  isQuickRepeating: isQuickRepeating,
                  onQuickRepeat: onQuickRepeatRedPacket,
                  onTap: onTapRedPacket,
                ),
              );
            },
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
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            alignment: alignRight ? WrapAlignment.end : WrapAlignment.start,
            children: message.boosts
                .where((boost) => !boost.isAi)
                .map(
                  (boost) =>
                      _ChatBoostChip(boost: boost, width: maxBubbleWidth),
                )
                .toList(),
          ),
          ...message.boosts
              .where((boost) => boost.isAi)
              .map(
                (boost) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Container(
                    constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: p.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        JinhuanAvatar(
                          name: boost.name,
                          imageUrl: boost.avatar,
                          size: 20,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                boost.name,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              JinhuanReplyText(
                                text: boost.text,
                                stylePresets: false,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.text,
                                  height: 1.35,
                                ),
                              ),
                            ],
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
            alignment: alignRight ? WrapAlignment.end : WrapAlignment.start,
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
                      JinhuanEmojiGlyph(emojiKey: r.emoji, size: 18),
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

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: alignRight
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      children: [
        if (!alignRight) ...[avatar, const SizedBox(width: 9)],
        Flexible(child: contentColumn),
        if (alignRight) ...[const SizedBox(width: 9), avatar],
      ],
    );
    if (!highlighted) return row;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.primary.withValues(alpha: p.isDark ? 0.24 : 0.14),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: row,
      ),
    );
  }
}

class _ChatBoostChip extends ConsumerWidget {
  const _ChatBoostChip({required this.boost, required this.width});

  final ChatBoost boost;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;
    return Tooltip(
      message: boost.name,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: ChatMessageSkin.replyFrame(
          ref,
          boost.deco,
          mine: boost.mine,
          compact: true,
          fallback: (child) => DecoratedBox(
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                p.primary.withValues(alpha: .09),
                p.surface2,
              ),
              borderRadius: BorderRadius.circular(11),
              border: boost.mine
                  ? Border.all(color: p.primary.withValues(alpha: .35))
                  : null,
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: boost.mine ? p.primary : p.text),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(3, 2, 8, 2),
                child: child,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                JinhuanAvatar(
                  name: boost.name,
                  imageUrl: boost.avatar,
                  size: 16,
                ),
                Flexible(
                  child: JinhuanReplyText(
                    text: boost.text,
                    maxLines: 1,
                    stickerSize: 14,
                    stylePresets: true,
                    compactPresets: true,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatImage extends StatefulWidget {
  const _ChatImage({
    super.key,
    required this.image,
    required this.width,
    this.heroTag,
    required this.onOpen,
    required this.onLongPress,
  });

  final MemeMediaItem image;
  final double width;
  final String? heroTag;
  final VoidCallback onOpen;
  final VoidCallback onLongPress;

  @override
  State<_ChatImage> createState() => _ChatImageState();
}

class _ChatImageState extends State<_ChatImage> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final image = widget.image;
    final blurred = image.blurred && !_revealed;
    final ratio = image.width > 0 && image.height > 0
        ? image.width / image.height
        : 4 / 3;
    return GestureDetector(
      onTap: blurred ? () => setState(() => _revealed = true) : widget.onOpen,
      onLongPress: widget.onLongPress,
      child: SizedBox(
        width: widget.width,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: AspectRatio(
            aspectRatio: ratio.clamp(0.65, 2.4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ImageFiltered(
                  enabled: blurred,
                  imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: widget.heroTag != null
                      ? JinhuanMediaHero(
                          tag: widget.heroTag!,
                          child: JinhuanMediaImage(
                            sources: [
                              image.thumbnail,
                              image.url,
                              if (!image.viewOnly) image.original,
                            ],
                            isVideo: image.isVideo,
                            isLivePhoto: image.isLivePhoto,
                            isAnimated: image.kind == 'g',
                            decodeWidth: widget.width,
                            allowHtml: !blurred,
                          ),
                        )
                      : JinhuanMediaImage(
                          sources: [
                            image.thumbnail,
                            image.url,
                            if (!image.viewOnly) image.original,
                          ],
                          isVideo: image.isVideo,
                          isLivePhoto: image.isLivePhoto,
                          isAnimated: image.kind == 'g',
                          decodeWidth: widget.width,
                          allowHtml: !blurred,
                        ),
                ),
                if (!blurred && image.isVideo)
                  Center(
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.6),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        CupertinoIcons.play_fill,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                if (blurred)
                  const Center(
                    child: Text('点击显示', style: TextStyle(color: Colors.white)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuoteReplyPreview extends StatelessWidget {
  const _QuoteReplyPreview({required this.reply, this.onTap});

  final ChatReplyPreview reply;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final name = reply.name.isEmpty ? reply.username : reply.name;
    final summary = ChatFormatters.messagePreview(reply.text);
    final text = reply.deleted
        ? '消息已撤回'
        : summary.isNotEmpty
        ? summary.replaceAll(RegExp(r'\s+'), ' ')
        : reply.mediaExpired
        ? '附件已过期'
        : reply.file != null && reply.file!.isNotEmpty
        ? '[文件] ${reply.file}'
        : reply.hasImage
        ? '[图片]'
        : '…';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
        decoration: BoxDecoration(
          color: p.surface2,
          border: Border(left: BorderSide(color: p.line, width: 2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            JinhuanAvatar(name: name, imageUrl: reply.avatar, size: 16),
            Flexible(
              child: Text(
                name.isEmpty
                    ? '佚名'
                    : (reply.username.isEmpty ? name : '@$name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.text2,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Flexible(
              flex: 4,
              child: JinhuanReplyText(
                text: text,
                maxLines: 1,
                stickerSize: 14,
                stylePresets: false,
                style: TextStyle(fontSize: 11.5, color: p.text3),
              ),
            ),
            if (!reply.deleted && reply.thumb != null && reply.thumb!.isNotEmpty)
              SizedBox(
                width: 22,
                height: 22,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: JinhuanMediaImage(
                    sources: [reply.thumb],
                    fit: BoxFit.cover,
                    decodeWidth: 64,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
