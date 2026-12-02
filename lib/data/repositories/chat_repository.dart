import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../models/chat_model.dart';
import 'gallery_repository.dart';
import 'session_repository.dart';

class ChatState {
  const ChatState({
    this.groups = const [],
    this.groupMessages = const {},
    this.groupHasMoreOlder = const {},
    this.groupHasMoreNewer = const {},
    this.groupUnreadAfterId = const {},
    this.groupTotalFloors = const {},
    this.dmThreads = const [],
    this.dmMessages = const {},
    this.stickers = const [
      StickerItem(id: 's1', pack: 'jh', emoji: '😂', label: '笑哭'),
      StickerItem(id: 's2', pack: 'jh', emoji: '🔥', label: '燃起来'),
      StickerItem(id: 's3', pack: 'jh', emoji: '👍', label: '给力'),
      StickerItem(id: 's4', pack: 'jh', emoji: '🎉', label: '庆祝'),
      StickerItem(id: 's5', pack: 'jh', emoji: '🐱', label: '猫猫'),
      StickerItem(id: 's6', pack: 'jh', emoji: '☕', label: '续命'),
      StickerItem(id: 's7', pack: 'jh', emoji: '🧧', label: '发财'),
      StickerItem(id: 's8', pack: 'jh', emoji: '🫡', label: '收到'),
    ],
    this.isLoading = false,
    this.isLoadingMessages = false,
    this.lastNotice,
  });

  final List<ChatGroup> groups;
  final Map<int, List<ChatMessage>> groupMessages;
  final Map<int, bool> groupHasMoreOlder;
  final Map<int, bool> groupHasMoreNewer;
  final Map<int, int> groupUnreadAfterId;
  final Map<int, int> groupTotalFloors;
  final List<DmThread> dmThreads;
  final Map<int, List<DmMessage>> dmMessages;
  final List<StickerItem> stickers;
  final bool isLoading;
  final bool isLoadingMessages;
  final String? lastNotice;

  int get totalGroupUnread =>
      groups.fold<int>(0, (sum, g) => sum + (g.muted ? 0 : g.unread));

  int get totalDmUnread => dmThreads.fold<int>(0, (sum, t) => sum + t.unread);

  int get totalUnread => totalGroupUnread + totalDmUnread;

  List<ChatGroup> get sortedGroups {
    final list = List<ChatGroup>.from(groups);
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final aTime = a.latestAt?.millisecondsSinceEpoch ?? 0;
      final bTime = b.latestAt?.millisecondsSinceEpoch ?? 0;
      return bTime.compareTo(aTime);
    });
    return list;
  }

  List<ChatMessage> messagesForGroup(int groupId) =>
      groupMessages[groupId] ?? const [];

  bool hasMoreOlder(int groupId) => groupHasMoreOlder[groupId] ?? false;

  bool hasMoreNewer(int groupId) => groupHasMoreNewer[groupId] ?? false;

  /// The `last_read` message ID when entering the room with unread messages.
  /// The first message with `id > unreadAfterId && !mine` marks "以下是新消息".
  int? unreadAfterId(int groupId) {
    final v = groupUnreadAfterId[groupId];
    return (v != null && v > 0) ? v : null;
  }

  int totalFloors(int groupId) => groupTotalFloors[groupId] ?? 0;

  List<DmMessage> messagesForDm(int threadId) => dmMessages[threadId] ?? const [];

  List<DmMessage> messagesForThread(int threadId) => messagesForDm(threadId);

  List<RedPacketInfo> redPacketsForGroup(int groupId) {
    final msgs = groupMessages[groupId] ?? const [];
    return msgs
        .where((m) => m.redPacket != null)
        .map((m) => m.redPacket!)
        .toList();
  }

  ChatState copyWith({
    List<ChatGroup>? groups,
    Map<int, List<ChatMessage>>? groupMessages,
    Map<int, bool>? groupHasMoreOlder,
    Map<int, bool>? groupHasMoreNewer,
    Map<int, int>? groupUnreadAfterId,
    Map<int, int>? groupTotalFloors,
    List<DmThread>? dmThreads,
    Map<int, List<DmMessage>>? dmMessages,
    List<StickerItem>? stickers,
    bool? isLoading,
    bool? isLoadingMessages,
    String? lastNotice,
    bool clearNotice = false,
  }) {
    return ChatState(
      groups: groups ?? this.groups,
      groupMessages: groupMessages ?? this.groupMessages,
      groupHasMoreOlder: groupHasMoreOlder ?? this.groupHasMoreOlder,
      groupHasMoreNewer: groupHasMoreNewer ?? this.groupHasMoreNewer,
      groupUnreadAfterId: groupUnreadAfterId ?? this.groupUnreadAfterId,
      groupTotalFloors: groupTotalFloors ?? this.groupTotalFloors,
      dmThreads: dmThreads ?? this.dmThreads,
      dmMessages: dmMessages ?? this.dmMessages,
      stickers: stickers ?? this.stickers,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMessages: isLoadingMessages ?? this.isLoadingMessages,
      lastNotice: clearNotice ? null : (lastNotice ?? this.lastNotice),
    );
  }
}

class RedPacketOpenOutcome {
  const RedPacketOpenOutcome({
    required this.success,
    required this.message,
    this.amount = 0,
    this.packet,
  });

  final bool success;
  final String message;
  final int amount;
  final RedPacketInfo? packet;
}

class ChatNotifier extends Notifier<ChatState> {
  bool? _lastLoggedIn;
  final Map<int, int> _lastReportedRead = {};

  @override
  ChatState build() {
    final isLoggedIn = ref.watch(sessionProvider.select((s) => s.isLoggedIn));
    if (_lastLoggedIn != isLoggedIn) {
      _lastLoggedIn = isLoggedIn;
      if (isLoggedIn) {
        Future<void>.microtask(refreshAll);
      } else {
        return const ChatState();
      }
    }
    return ChatState(isLoading: isLoggedIn);
  }

  Future<void> refreshAll() async {
    if (!ref.read(sessionProvider).isLoggedIn) {
      state = const ChatState();
      return;
    }
    state = state.copyWith(isLoading: true, clearNotice: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      final results = await Future.wait<dynamic>([
        api.getChatGroups().catchError((_) => const <ChatGroup>[]),
        api.getDmThreads().catchError((_) => const <DmThread>[]),
      ]);
      if (!ref.mounted) return;
      state = state.copyWith(
        groups: results[0] as List<ChatGroup>,
        dmThreads: results[1] as List<DmThread>,
        isLoading: false,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        lastNotice: e is JinhuanApiException ? e.message : '加载群聊失败',
      );
    }
  }

  /// Opens a group room. Just like `52dmeme.com` web chat:
  /// If the group has unread messages and a `last_read` cursor, loads the
  /// `?around=<last_read>` window so the user lands right at the first unread
  /// message instead of jumping past unread messages to the bottom!
  Future<ChatMessagesPage?> loadGroupMessages(
    int groupId, {
    int? around,
    bool forceLatest = false,
  }) async {
    final group = state.groups.where((g) => g.id == groupId).firstOrNull;
    final hasUnread = group != null && group.unread > 0 && group.lastRead > 0;
    final effectiveAround =
        around ?? (!forceLatest && hasUnread ? group.lastRead : null);

    final nextUnreadMap = Map<int, int>.from(state.groupUnreadAfterId);
    if (!forceLatest && around == null) {
      if (hasUnread) {
        nextUnreadMap[groupId] = group.lastRead;
      } else {
        nextUnreadMap.remove(groupId);
      }
    } else if (forceLatest) {
      nextUnreadMap.remove(groupId);
    }

    state = state.copyWith(
      isLoadingMessages: true,
      groupUnreadAfterId: nextUnreadMap,
    );
    try {
      final page = await ref
          .read(jinhuanApiClientProvider)
          .getGroupMessagesPage(groupId, around: effectiveAround);
      if (!ref.mounted) return null;
      final nextMap = Map<int, List<ChatMessage>>.from(state.groupMessages);
      final nextOlder = Map<int, bool>.from(state.groupHasMoreOlder);
      final nextNewer = Map<int, bool>.from(state.groupHasMoreNewer);
      final nextTotals = Map<int, int>.from(state.groupTotalFloors);
      nextMap[groupId] = page.items;
      nextOlder[groupId] = page.more;
      nextNewer[groupId] = page.moreAfter;
      if (page.total > 0) {
        nextTotals[groupId] = page.total;
      }
      state = state.copyWith(
        groupMessages: nextMap,
        groupHasMoreOlder: nextOlder,
        groupHasMoreNewer: nextNewer,
        groupTotalFloors: nextTotals,
        isLoadingMessages: false,
      );
      return page;
    } catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(
        isLoadingMessages: false,
        lastNotice: e is JinhuanApiException ? e.message : '加载消息失败',
      );
      return null;
    }
  }

  /// Fetches older messages before the first currently loaded message.
  Future<int> loadOlderGroupMessages(int groupId) async {
    final existing = state.groupMessages[groupId] ?? const <ChatMessage>[];
    if (existing.isEmpty || !(state.groupHasMoreOlder[groupId] ?? false)) {
      return 0;
    }
    try {
      final page = await ref
          .read(jinhuanApiClientProvider)
          .getGroupMessagesPage(groupId, before: existing.first.id);
      if (!ref.mounted) return 0;
      final existingIds = existing.map((m) => m.id).toSet();
      final fresh = page.items.where((m) => !existingIds.contains(m.id)).toList();
      final merged = [...fresh, ...existing];
      final nextMap = Map<int, List<ChatMessage>>.from(state.groupMessages);
      final nextOlder = Map<int, bool>.from(state.groupHasMoreOlder);
      nextMap[groupId] = merged;
      nextOlder[groupId] = page.more;
      state = state.copyWith(
        groupMessages: nextMap,
        groupHasMoreOlder: nextOlder,
      );
      return fresh.length;
    } catch (_) {
      return 0;
    }
  }

  /// Fetches newer messages after the last currently loaded message (when
  /// viewing an unread or historical `?around=` window).
  Future<int> loadNewerGroupMessages(int groupId) async {
    final existing = state.groupMessages[groupId] ?? const <ChatMessage>[];
    if (existing.isEmpty || !(state.groupHasMoreNewer[groupId] ?? false)) {
      return 0;
    }
    try {
      final page = await ref
          .read(jinhuanApiClientProvider)
          .getGroupMessagesPage(groupId, after: existing.last.id);
      if (!ref.mounted) return 0;
      final existingIds = existing.map((m) => m.id).toSet();
      final fresh = page.items.where((m) => !existingIds.contains(m.id)).toList();
      final merged = [...existing, ...fresh];
      final nextMap = Map<int, List<ChatMessage>>.from(state.groupMessages);
      final nextNewer = Map<int, bool>.from(state.groupHasMoreNewer);
      nextMap[groupId] = merged;
      nextNewer[groupId] = page.moreAfter;
      state = state.copyWith(
        groupMessages: nextMap,
        groupHasMoreNewer: nextNewer,
      );
      return fresh.length;
    } catch (_) {
      return 0;
    }
  }

  /// Loads a standalone context window around [targetMessageId] without
  /// destroying the user's current chat window (or loads into the room window).
  Future<ChatMessagesPage?> fetchMessagesAround(
    int groupId,
    int targetMessageId,
  ) async {
    try {
      return await ref
          .read(jinhuanApiClientProvider)
          .getGroupMessagesPage(groupId, around: targetMessageId);
    } catch (_) {
      return null;
    }
  }

  /// Reports the user's read progress up to [messageId] to `POST /api/chat/groups/:id/read`.
  Future<void> reportGroupRead(int groupId, int messageId) async {
    if (messageId <= 0) return;
    final prev = _lastReportedRead[groupId] ?? 0;
    if (messageId <= prev) return;
    _lastReportedRead[groupId] = messageId;

    final nextGroups = state.groups.map((g) {
      if (g.id != groupId) return g;
      final nextLastRead = math.max(g.lastRead, messageId);
      final reachedLatest =
          !(state.groupHasMoreNewer[groupId] ?? false) &&
          (g.latestId <= 0 || nextLastRead >= g.latestId);
      return g.copyWith(
        lastRead: nextLastRead,
        unread: reachedLatest ? 0 : g.unread,
        atMe: reachedLatest ? 0 : g.atMe,
      );
    }).toList();
    state = state.copyWith(groups: nextGroups);

    try {
      await ref.read(jinhuanApiClientProvider).markGroupRead(groupId, messageId);
    } catch (_) {}
  }

  Future<void> loadDmMessages(int threadId) async {
    state = state.copyWith(isLoadingMessages: true);
    try {
      final msgs = await ref
          .read(jinhuanApiClientProvider)
          .getDmMessages(threadId);
      if (!ref.mounted) return;
      final nextMap = Map<int, List<DmMessage>>.from(state.dmMessages);
      nextMap[threadId] = msgs;
      state = state.copyWith(
        dmMessages: nextMap,
        isLoadingMessages: false,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoadingMessages: false,
        lastNotice: e is JinhuanApiException ? e.message : '加载私信失败',
      );
    }
  }

  Future<ChatMessagesPage?> selectGroup(int groupId) {
    return loadGroupMessages(groupId);
  }

  void markGroupRead(int groupId) {
    final msgs = state.groupMessages[groupId] ?? const [];
    if (msgs.isNotEmpty) {
      reportGroupRead(groupId, msgs.last.id);
    }
  }

  void markDmRead(int threadId) {
    final nextThreads = state.dmThreads
        .map((t) => t.id == threadId ? t.copyWith(unread: 0) : t)
        .toList();
    state = state.copyWith(dmThreads: nextThreads);
    loadDmMessages(threadId);
  }

  Future<void> togglePinGroup(int groupId) async {
    final target = state.groups.where((g) => g.id == groupId).firstOrNull;
    if (target == null) return;
    final nextPinned = !target.pinned;
    state = state.copyWith(
      groups: state.groups
          .map((g) => g.id == groupId ? g.copyWith(pinned: nextPinned) : g)
          .toList(),
    );
    try {
      await ref.read(jinhuanApiClientProvider).toggleGroupPin(groupId, nextPinned);
    } catch (_) {}
  }

  Future<void> toggleMuteGroup(int groupId) async {
    final target = state.groups.where((g) => g.id == groupId).firstOrNull;
    if (target == null) return;
    final nextMuted = !target.muted;
    state = state.copyWith(
      groups: state.groups
          .map((g) => g.id == groupId ? g.copyWith(muted: nextMuted) : g)
          .toList(),
    );
    try {
      await ref.read(jinhuanApiClientProvider).toggleGroupMute(groupId, nextMuted);
    } catch (_) {}
  }

  Future<ChatMessage?> sendGroupMessage(
    int groupId,
    String rawBody, {
    ChatMessage? replyTo,
  }) async {
    final body = rawBody.trim();
    if (body.isEmpty) return null;
    try {
      final sent = await ref.read(jinhuanApiClientProvider).sendGroupMessage(
            groupId,
            body: body,
            replyTo: replyTo?.id,
          );
      if (!ref.mounted) return sent;
      if (sent != null && !(state.groupHasMoreNewer[groupId] ?? false)) {
        final existing = List<ChatMessage>.from(
          state.groupMessages[groupId] ?? const [],
        );
        if (!existing.any((m) => m.id == sent.id)) {
          existing.add(sent);
        }
        final nextMap = Map<int, List<ChatMessage>>.from(state.groupMessages);
        nextMap[groupId] = existing;
        state = state.copyWith(groupMessages: nextMap);
        reportGroupRead(groupId, sent.id);
      } else {
        await loadGroupMessages(groupId, forceLatest: true);
      }
      return sent;
    } catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(
        lastNotice: e is JinhuanApiException ? e.message : '发送消息失败',
      );
      return null;
    }
  }

  Future<void> triggerAiHuanhuanReply(
    int groupId, {
    String? prompt,
    ChatMessage? replyTo,
  }) =>
      summonHuanhuanAi(groupId, prompt: prompt, replyTo: replyTo);

  Future<void> summonHuanhuanAi(
    int groupId, {
    String? prompt,
    ChatMessage? replyTo,
  }) async {
    final text = prompt == null || prompt.trim().isEmpty
        ? '@欢欢 出来聊两句~'
        : '@欢欢 ${prompt.trim()}';
    await sendGroupMessage(groupId, text, replyTo: replyTo);
  }

  Future<void> toggleMessageReaction(int groupId, int msgId, String emoji) async {
    try {
      final updated = await ref
          .read(jinhuanApiClientProvider)
          .toggleMessageReaction(msgId, emoji);
      if (updated != null && ref.mounted) {
        _replaceMessage(groupId, updated);
      }
    } catch (_) {}
  }

  Future<void> addBoost(int groupId, int msgId, [String text = '顶一下']) async {
    try {
      final updated = await ref
          .read(jinhuanApiClientProvider)
          .addMessageBoost(msgId, text);
      if (updated != null && ref.mounted) {
        _replaceMessage(groupId, updated);
      }
    } catch (_) {}
  }

  Future<void> boostMessage(int groupId, int msgId) => addBoost(groupId, msgId);

  Future<void> recallMessage(int groupId, int msgId) async {
    final list = List<ChatMessage>.from(state.groupMessages[groupId] ?? const []);
    final idx = list.indexWhere((m) => m.id == msgId);
    if (idx >= 0) {
      list[idx] = list[idx].copyWith(deleted: true, body: '已撤回一条消息');
      final nextMap = Map<int, List<ChatMessage>>.from(state.groupMessages);
      nextMap[groupId] = list;
      state = state.copyWith(groupMessages: nextMap);
    }
  }

  int convertMessageToGalleryPost(int groupId, int msgId) {
    convertMessageToPost(groupId, msgId);
    return msgId;
  }

  Future<void> convertMessageToPost(int groupId, int msgId) async {
    try {
      await ref.read(jinhuanApiClientProvider).convertMessageToPost(msgId);
      ref.read(galleryProvider.notifier).refresh();
      if (ref.mounted) state = state.copyWith(lastNotice: '已转存至图廊');
    } catch (_) {}
  }

  RedPacketOpenOutcome sendRedPacket({
    required int groupId,
    required String mode,
    required String kind,
    required int totalAmount,
    required int count,
    required String prompt,
    String? phrase,
    String? clue,
    String? secret,
  }) {
    final nonce =
        'jh${DateTime.now().microsecondsSinceEpoch}${math.Random().nextInt(999999).toString().padLeft(6, '0')}';
    ref
        .read(jinhuanApiClientProvider)
        .createRedPacket(groupId, {
          'nonce': nonce,
          'provider': mode == 'phrase' || mode == 'cipher' ? 'native' : 'coin52',
          'mode': mode,
          'kind': kind,
          'amount': totalAmount,
          'count': count,
          'prompt': prompt,
          if (phrase != null && phrase.isNotEmpty) 'phrase': phrase,
          if (clue != null && clue.isNotEmpty) 'clue': clue,
          if (secret != null && secret.isNotEmpty) 'secret': secret,
        })
        .then((_) {
          loadGroupMessages(groupId, forceLatest: true);
          ref.read(sessionProvider.notifier).refreshWalletBalance();
        })
        .catchError((_) {});
    return const RedPacketOpenOutcome(success: true, message: '红包发送中...');
  }

  /// Loads full live red packet detail (`GET /api/chat/messages/:id/redpack`),
  /// including `phrase` for repeat red packets and `coin52` claims leaderboard.
  Future<RedPacketInfo?> fetchRedPacketDetail({
    required int groupId,
    required int messageId,
  }) async {
    try {
      final data =
          await ref.read(jinhuanApiClientProvider).getRedPacketDetail(messageId);
      final rawPacket = data['packet'];
      if (rawPacket is! Map<String, dynamic>) return null;
      final existingMsg = (state.groupMessages[groupId] ?? const [])
          .where((m) => m.id == messageId)
          .firstOrNull;
      final parsed = RedPacketInfo.fromJson(
        rawPacket,
        fallbackSenderId: existingMsg?.sender.id,
        fallbackSenderName: existingMsg?.sender.displayName,
      );
      if (existingMsg != null && ref.mounted) {
        _replaceMessage(groupId, existingMsg.copyWith(redPacket: parsed));
      }
      return parsed;
    } catch (_) {
      return null;
    }
  }

  /// Opens/claims a red packet via the real live endpoint (`coin52-claim` or `open`).
  Future<RedPacketOpenOutcome> openRedPacketAsync({
    required int groupId,
    required int messageId,
    String? phraseAnswer,
  }) async {
    final api = ref.read(jinhuanApiClientProvider);
    final existingMsg = (state.groupMessages[groupId] ?? const [])
        .where((m) => m.id == messageId)
        .firstOrNull;
    final rp = existingMsg?.redPacket;
    try {
      final data = rp?.provider == 'coin52'
          ? await api.claimCoin52RedPacket(messageId)
          : await api.openNativeRedPacket(messageId, answer: phraseAnswer);

      RedPacketInfo? updatedPacket;
      if (data['packet'] is Map<String, dynamic>) {
        updatedPacket = RedPacketInfo.fromJson(
          data['packet'] as Map<String, dynamic>,
          fallbackSenderId: existingMsg?.sender.id,
          fallbackSenderName: existingMsg?.sender.displayName,
        );
      }
      if (data['message'] is Map<String, dynamic> && ref.mounted) {
        var msg = ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
        if (updatedPacket != null) {
          msg = msg.copyWith(redPacket: updatedPacket);
        }
        _replaceMessage(groupId, msg);
      } else if (existingMsg != null && updatedPacket != null && ref.mounted) {
        _replaceMessage(groupId, existingMsg.copyWith(redPacket: updatedPacket));
      }
      ref.read(sessionProvider.notifier).refreshWalletBalance();

      final rewardErr = data['packet'] is Map<String, dynamic>
          ? (data['packet'] as Map<String, dynamic>)['reward_error']?.toString()
          : null;
      final amt = updatedPacket?.myClaimAmount ?? 0;
      final msgText = (rewardErr != null && rewardErr.isNotEmpty)
          ? '已拆开红包（$rewardErr）'
          : amt > 0
              ? '恭喜领到 $amt D币！'
              : '红包已拆开 🎉';
      return RedPacketOpenOutcome(
        success: true,
        message: msgText,
        amount: amt,
        packet: updatedPacket,
      );
    } on JinhuanApiException catch (e) {
      return RedPacketOpenOutcome(success: false, message: e.message);
    } catch (_) {
      return const RedPacketOpenOutcome(
        success: false,
        message: '拆包失败，请稍后重试',
      );
    }
  }

  /// 1-Tap Quick Repeat for Repeat Red Packets (`mode == 'phrase'`):
  /// 1. Resolves the exact passphrase (fetching `/redpack` detail if missing from list summary)
  /// 2. Sends the exact passphrase as a top-level message in the group chat
  /// 3. Immediately opens/claims the red packet on the server
  Future<RedPacketOpenOutcome> quickRepeatRedPacket({
    required int groupId,
    required int messageId,
  }) async {
    final existingMsg = (state.groupMessages[groupId] ?? const [])
        .where((m) => m.id == messageId)
        .firstOrNull;
    var rp = existingMsg?.redPacket;
    var phrase = rp?.phrase?.trim() ?? '';

    if (phrase.isEmpty) {
      final detailed = await fetchRedPacketDetail(
        groupId: groupId,
        messageId: messageId,
      );
      if (detailed != null) {
        rp = detailed;
        phrase = detailed.phrase?.trim() ?? '';
      }
    }

    if (phrase.isEmpty) {
      return const RedPacketOpenOutcome(
        success: false,
        message: '暂未获取到复读口令，请点开红包查看',
      );
    }

    // Step 1: Send the exact passphrase into the group (no reply_to, matching server SQL check).
    try {
      final sent = await ref.read(jinhuanApiClientProvider).sendGroupMessage(
            groupId,
            body: phrase,
          );
      if (!ref.mounted) {
        return const RedPacketOpenOutcome(success: true, message: '已发送复读口令');
      }
      if (sent != null && !(state.groupHasMoreNewer[groupId] ?? false)) {
        final existing = List<ChatMessage>.from(
          state.groupMessages[groupId] ?? const [],
        );
        if (!existing.any((m) => m.id == sent.id)) {
          existing.add(sent);
        }
        final nextMap = Map<int, List<ChatMessage>>.from(state.groupMessages);
        nextMap[groupId] = existing;
        state = state.copyWith(groupMessages: nextMap);
        reportGroupRead(groupId, sent.id);
      }
    } on JinhuanApiException catch (e) {
      return RedPacketOpenOutcome(success: false, message: e.message);
    } catch (_) {
      return const RedPacketOpenOutcome(
        success: false,
        message: '发送复读口令失败，请重试',
      );
    }

    // Step 2: Immediately open/claim the red packet if still openable!
    if (rp != null && !rp.claimedByMe && !rp.isExpired && !rp.isExhausted) {
      final openOutcome = await openRedPacketAsync(
        groupId: groupId,
        messageId: messageId,
      );
      if (openOutcome.success) {
        return RedPacketOpenOutcome(
          success: true,
          message: openOutcome.amount > 0
              ? '已复读「$phrase」并领到 ${openOutcome.amount} D币 🎉'
              : '已一键复读「$phrase」并拆开红包 🎉',
          amount: openOutcome.amount,
          packet: openOutcome.packet,
        );
      }
      return RedPacketOpenOutcome(
        success: true,
        message: '已复读「$phrase」（${openOutcome.message}）',
      );
    }

    return RedPacketOpenOutcome(
      success: true,
      message: '已一键复读「$phrase」',
    );
  }

  /// Kept for backward compatibility; prefer [openRedPacketAsync].
  RedPacketOpenOutcome openRedPacket({
    required int groupId,
    required int messageId,
    String? phraseAnswer,
  }) {
    openRedPacketAsync(
      groupId: groupId,
      messageId: messageId,
      phraseAnswer: phraseAnswer,
    );
    return const RedPacketOpenOutcome(success: true, message: '已尝试拆开红包');
  }

  Future<void> sendDmMessage(int threadId, String rawBody) async {
    final body = rawBody.trim();
    if (body.isEmpty) return;
    try {
      final sent = await ref.read(jinhuanApiClientProvider).sendDmMessage(
            threadId,
            body: body,
            nonce: 'dm_${DateTime.now().microsecondsSinceEpoch}',
          );
      if (sent != null && ref.mounted) {
        final existing =
            List<DmMessage>.from(state.dmMessages[threadId] ?? const []);
        existing.add(sent);
        final nextMap = Map<int, List<DmMessage>>.from(state.dmMessages);
        nextMap[threadId] = existing;
        state = state.copyWith(dmMessages: nextMap);
      } else {
        await loadDmMessages(threadId);
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        lastNotice: e is JinhuanApiException ? e.message : '发送私信失败',
      );
    }
  }

  void clearNotice() {
    state = state.copyWith(clearNotice: true);
  }

  void _replaceMessage(int groupId, ChatMessage updated) {
    final list = (state.groupMessages[groupId] ?? const [])
        .map((m) => m.id == updated.id ? updated : m)
        .toList();
    final nextMap = Map<int, List<ChatMessage>>.from(state.groupMessages);
    nextMap[groupId] = list;
    state = state.copyWith(groupMessages: nextMap);
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);
