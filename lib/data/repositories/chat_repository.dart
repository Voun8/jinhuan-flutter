import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../mock_data/demo_seed.dart';
import '../models/chat_model.dart';
import 'gallery_repository.dart';
import 'session_repository.dart';

class RedPacketOpenResult {
  const RedPacketOpenResult({
    required this.success,
    required this.message,
    this.amount = 0,
    this.secret,
  });

  final bool success;
  final String message;
  final int amount;
  final String? secret;
}

class ChatState {
  const ChatState({
    this.groups = const [],
    this.messagesByGroup = const {},
    this.dmThreads = const [],
    this.dmMessagesByThread = const {},
    this.stickers = const [],
    this.activeGroupId = 1,
    this.isSyncing = false,
  });

  final List<ChatGroup> groups;
  final Map<int, List<ChatMessage>> messagesByGroup;
  final List<DmThread> dmThreads;
  final Map<int, List<DmMessage>> dmMessagesByThread;
  final List<StickerItem> stickers;
  final int activeGroupId;
  final bool isSyncing;

  int get totalUnreadCount {
    final groupUnread = groups
        .where((g) => !g.muted)
        .fold<int>(0, (sum, g) => sum + g.unread);
    final dmUnread = dmThreads.fold<int>(0, (sum, t) => sum + t.unread);
    return groupUnread + dmUnread;
  }

  List<ChatGroup> get sortedGroups {
    final copy = [...groups];
    copy.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final aAt = a.latestAt?.millisecondsSinceEpoch ?? 0;
      final bAt = b.latestAt?.millisecondsSinceEpoch ?? 0;
      return bAt.compareTo(aAt);
    });
    return copy;
  }

  List<ChatMessage> messagesForGroup(int groupId) =>
      messagesByGroup[groupId] ?? const [];

  List<DmMessage> messagesForThread(int threadId) =>
      dmMessagesByThread[threadId] ?? const [];

  ChatState copyWith({
    List<ChatGroup>? groups,
    Map<int, List<ChatMessage>>? messagesByGroup,
    List<DmThread>? dmThreads,
    Map<int, List<DmMessage>>? dmMessagesByThread,
    List<StickerItem>? stickers,
    int? activeGroupId,
    bool? isSyncing,
  }) {
    return ChatState(
      groups: groups ?? this.groups,
      messagesByGroup: messagesByGroup ?? this.messagesByGroup,
      dmThreads: dmThreads ?? this.dmThreads,
      dmMessagesByThread: dmMessagesByThread ?? this.dmMessagesByThread,
      stickers: stickers ?? this.stickers,
      activeGroupId: activeGroupId ?? this.activeGroupId,
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }
}

class ChatNotifier extends Notifier<ChatState> {
  final Random _rng = Random();
  int _nextMsgId = 99000;
  int _nextDmId = 7500;

  @override
  ChatState build() {
    return ChatState(
      groups: DemoSeed.buildChatGroups(),
      messagesByGroup: DemoSeed.buildChatMessages(),
      dmThreads: DemoSeed.buildDmThreads(),
      dmMessagesByThread: DemoSeed.buildDmMessages(),
      stickers: DemoSeed.buildStickers(),
      activeGroupId: 1,
    );
  }

  void selectGroup(int groupId) {
    final updatedGroups = state.groups.map((g) {
      if (g.id == groupId) {
        return g.copyWith(unread: 0, atMe: 0);
      }
      return g;
    }).toList();
    state = state.copyWith(activeGroupId: groupId, groups: updatedGroups);
  }

  Future<ChatMessage?> sendGroupMessage(
    int groupId,
    String body, {
    ChatMessage? replyTo,
  }) async {
    final clean = body.trim();
    if (clean.isEmpty) return null;

    final me = ref.read(sessionProvider).currentUser;
    final list = [...(state.messagesByGroup[groupId] ?? const <ChatMessage>[])];
    final nextFloor = list.isEmpty ? 1 : (list.last.floor + 1);
    final msg = ChatMessage(
      id: ++_nextMsgId,
      floor: nextFloor,
      groupId: groupId,
      body: clean,
      createdAt: DateTime.now(),
      sender: me, // Uses user's latest equipped skin & deco!
      replyTo: replyTo == null
          ? null
          : ChatReplyPreview(
              id: replyTo.id,
              username: replyTo.sender.username,
              name: replyTo.sender.displayName,
              text: replyTo.body,
              hasImage: replyTo.imageUrl != null,
              deleted: replyTo.deleted,
            ),
      mine: true,
    );

    list.add(msg);
    _commitGroupMessages(groupId, list, latestBy: me.displayName, latestText: clean);

    // If user mentions @欢欢 or asks a question, auto-trigger AI 欢欢 reply.
    if (clean.contains('@欢欢') || clean.contains('欢欢')) {
      triggerAiHuanhuanReply(groupId, prompt: clean, replyTo: msg);
    }

    if (!ref.read(sessionProvider).isDemoMode) {
      try {
        await ref.read(jinhuanApiClientProvider).sendGroupMessage(
          groupId,
          body: clean,
          replyTo: replyTo?.id,
        );
      } catch (_) {}
    }
    return msg;
  }

  void toggleMessageReaction(int groupId, int msgId, String emoji) {
    final list = [...(state.messagesByGroup[groupId] ?? const <ChatMessage>[])];
    final idx = list.indexWhere((m) => m.id == msgId);
    if (idx < 0) return;

    final msg = list[idx];
    final reactions = [...msg.reactions];
    final rIdx = reactions.indexWhere((r) => r.emoji == emoji);
    if (rIdx >= 0) {
      final existing = reactions[rIdx];
      final nextMine = !existing.mine;
      final nextCount = existing.count + (nextMine ? 1 : -1);
      if (nextCount <= 0) {
        reactions.removeAt(rIdx);
      } else {
        reactions[rIdx] = existing.copyWith(mine: nextMine, count: nextCount);
      }
    } else {
      reactions.add(ChatReaction(emoji: emoji, count: 1, mine: true));
    }
    list[idx] = msg.copyWith(reactions: reactions);
    state = state.copyWith(
      messagesByGroup: {...state.messagesByGroup, groupId: list},
    );
  }

  void addBoost(int groupId, int msgId, String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final me = ref.read(sessionProvider).currentUser;
    final list = [...(state.messagesByGroup[groupId] ?? const <ChatMessage>[])];
    final idx = list.indexWhere((m) => m.id == msgId);
    if (idx < 0) return;
    final msg = list[idx];
    final boosts = [
      ...msg.boosts.where((b) => !b.mine),
      ChatBoost(
        text: clean,
        username: me.username,
        name: me.displayName,
        avatar: me.avatar,
        mine: true,
      ),
    ];
    list[idx] = msg.copyWith(boosts: boosts);
    state = state.copyWith(
      messagesByGroup: {...state.messagesByGroup, groupId: list},
    );
  }

  void triggerAiHuanhuanReply(
    int groupId, {
    String? prompt,
    ChatMessage? replyTo,
  }) {
    final responses = [
      '欢欢收到！摸鱼片刻，尽欢就好~ 今天鱼鱼谷雨天加成，别忘去码头甩两竿 🎣',
      '分析完毕：这句话含梗量 96%，建议长按一键转存到图廊让大家 +1 同感！',
      '检测到群聊活跃度上升！要不去「画猜」Tab 开一局卧底画家或猜词抢 D币？🎨',
      '欢欢速报：当前松林气泡搭配炫彩昵称回头率 100%，站长老K 看了直呼内行 ✨',
    ];
    final text = (prompt != null && prompt.contains('红包'))
        ? '说到红包我可就不困了！群里还有未拆的 D币红包，手速要快哦 🧧'
        : responses[_rng.nextInt(responses.length)];

    final list = [...(state.messagesByGroup[groupId] ?? const <ChatMessage>[])];
    final nextFloor = list.isEmpty ? 1 : (list.last.floor + 1);
    final aiMsg = ChatMessage(
      id: ++_nextMsgId,
      floor: nextFloor,
      groupId: groupId,
      body: text,
      createdAt: DateTime.now(),
      sender: DemoSeed.aiHuanhuan,
      replyTo: replyTo == null
          ? null
          : ChatReplyPreview(
              id: replyTo.id,
              username: replyTo.sender.username,
              name: replyTo.sender.displayName,
              text: replyTo.body,
            ),
    );
    list.add(aiMsg);
    _commitGroupMessages(
      groupId,
      list,
      latestBy: DemoSeed.aiHuanhuan.name,
      latestText: text,
    );
  }

  /// Send a new Red Packet in the group and deduct D币 from current user's wallet.
  RedPacketOpenResult sendRedPacket({
    required int groupId,
    required int totalAmount,
    required int count,
    String kind = 'random', // 'random' | 'fixed'
    String mode = 'open', // 'open' | 'phrase'
    required String prompt,
    String? phrase,
  }) {
    final session = ref.read(sessionProvider);
    final me = session.currentUser;
    if (totalAmount < count || totalAmount <= 0 || count <= 0) {
      return const RedPacketOpenResult(
        success: false,
        message: '金额与份数无效，每份至少 1 D币',
      );
    }
    if (me.coins < totalAmount) {
      return const RedPacketOpenResult(
        success: false,
        message: 'D币余额不足，先去鱼鱼谷赚一波吧！',
      );
    }

    ref.read(sessionProvider.notifier).adjustCoins(-totalAmount);
    final rp = RedPacketInfo(
      id: 'rp_${DateTime.now().millisecondsSinceEpoch}',
      provider: mode == 'phrase' ? 'native' : 'coin52',
      mode: mode,
      kind: kind,
      prompt: prompt.trim().isEmpty ? '恭喜发财，摸鱼尽欢！' : prompt.trim(),
      phrase: mode == 'phrase' ? (phrase?.trim().isNotEmpty == true ? phrase!.trim() : '摸鱼万岁') : null,
      secret: mode == 'phrase' ? '🎁 恭喜答对口令，D币已直达钱包！' : null,
      totalAmount: totalAmount,
      totalCount: count,
      remainingCount: count,
      remainingAmount: totalAmount,
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
      state: 'active',
      senderId: me.id,
      senderName: me.displayName,
    );

    final list = [...(state.messagesByGroup[groupId] ?? const <ChatMessage>[])];
    final nextFloor = list.isEmpty ? 1 : (list.last.floor + 1);
    final msg = ChatMessage(
      id: ++_nextMsgId,
      floor: nextFloor,
      groupId: groupId,
      body: '[红包] ${rp.prompt}',
      createdAt: DateTime.now(),
      sender: me,
      redPacket: rp,
      mine: true,
    );
    list.add(msg);
    _commitGroupMessages(
      groupId,
      list,
      latestBy: me.displayName,
      latestText: '[红包] ${rp.prompt}',
    );
    return RedPacketOpenResult(
      success: true,
      message: '已发出 $totalAmount D币红包（$count 份）',
      amount: totalAmount,
    );
  }

  /// Open a Red Packet: verifies phrase if needed, performs random/fixed D币 split,
  /// assigns 手气王/手气亡 when exhausted, and credits wallet!
  RedPacketOpenResult openRedPacket({
    required int groupId,
    required int messageId,
    String? phraseAnswer,
  }) {
    final list = [...(state.messagesByGroup[groupId] ?? const <ChatMessage>[])];
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx < 0 || list[idx].redPacket == null) {
      return const RedPacketOpenResult(success: false, message: '红包不存在');
    }

    final rp = list[idx].redPacket!;
    final me = ref.read(sessionProvider).currentUser;

    if (rp.claimedByMe) {
      return RedPacketOpenResult(
        success: true,
        message: '你已经领过 ${rp.myClaimAmount ?? 0} D币啦',
        amount: rp.myClaimAmount ?? 0,
        secret: rp.secret,
      );
    }
    if (rp.isExhausted || rp.isExpired) {
      return const RedPacketOpenResult(
        success: false,
        message: '手慢了，红包已被抢完或已过期',
      );
    }
    if (rp.mode == 'phrase' && rp.phrase != null) {
      final ans = (phraseAnswer ?? '').trim();
      if (ans != rp.phrase!.trim()) {
        return RedPacketOpenResult(
          success: false,
          message: '口令不对哦，请输入「${rp.phrase}」',
        );
      }
    }

    final int amount;
    if (rp.remainingCount == 1) {
      amount = rp.remainingAmount;
    } else if (rp.kind == 'fixed') {
      amount = (rp.remainingAmount ~/ rp.remainingCount).clamp(1, rp.remainingAmount);
    } else {
      // Double-average random red packet split (微信/尽欢同款算法)
      final maxShare = max(
        1,
        min(
          rp.remainingAmount - (rp.remainingCount - 1),
          ((rp.remainingAmount / rp.remainingCount) * 2).floor(),
        ),
      );
      amount = 1 + _rng.nextInt(maxShare);
    }

    final nextRemainingCount = rp.remainingCount - 1;
    final nextRemainingAmount = (rp.remainingAmount - amount).clamp(0, rp.totalAmount);
    var nextClaims = [
      ...rp.claims,
      RedPacketClaim(
        userId: me.id,
        username: me.username,
        name: me.displayName,
        avatar: me.avatar,
        amount: amount,
        claimedAt: DateTime.now(),
      ),
    ];

    // If exhausted, settle 手气王 (king) & 手气亡 (last).
    if (nextRemainingCount == 0 && nextClaims.length >= 2) {
      var kingIdx = 0;
      var lastIdx = 0;
      for (var i = 1; i < nextClaims.length; i++) {
        if (nextClaims[i].amount > nextClaims[kingIdx].amount) kingIdx = i;
        if (nextClaims[i].amount < nextClaims[lastIdx].amount) lastIdx = i;
      }
      nextClaims = [
        for (var i = 0; i < nextClaims.length; i++)
          nextClaims[i].copyWith(
            isKing: i == kingIdx,
            isLast: i == lastIdx && lastIdx != kingIdx,
          ),
      ];
    }

    final updatedRp = rp.copyWith(
      remainingCount: nextRemainingCount,
      remainingAmount: nextRemainingAmount,
      state: nextRemainingCount == 0 ? 'exhausted' : 'active',
      claimedByMe: true,
      myClaimAmount: amount,
      claims: nextClaims,
    );

    list[idx] = list[idx].copyWith(redPacket: updatedRp);
    state = state.copyWith(
      messagesByGroup: {...state.messagesByGroup, groupId: list},
    );
    ref.read(sessionProvider.notifier).adjustCoins(amount);

    return RedPacketOpenResult(
      success: true,
      message: '恭喜抢到 $amount D币！已存入钱包',
      amount: amount,
      secret: rp.secret,
    );
  }

  /// Convert a group chat message into a Gallery post (`/to-post`).
  int convertMessageToGalleryPost(int groupId, int msgId) {
    final list = [...(state.messagesByGroup[groupId] ?? const <ChatMessage>[])];
    final idx = list.indexWhere((m) => m.id == msgId);
    if (idx < 0) return 0;
    final msg = list[idx];
    final post = ref.read(galleryProvider.notifier).addPostFromChat(
      title: '来自迷友群 · ${msg.sender.displayName} 的神发言',
      body: msg.body,
      artworkKey: msg.artworkKey,
    );
    list[idx] = msg.copyWith(memeId: post.id);
    state = state.copyWith(
      messagesByGroup: {...state.messagesByGroup, groupId: list},
    );
    return post.id;
  }

  void togglePin(int groupId) {
    final next = state.groups.map((g) {
      return g.id == groupId ? g.copyWith(pinned: !g.pinned) : g;
    }).toList();
    state = state.copyWith(groups: next);
  }

  void toggleMute(int groupId) {
    final next = state.groups.map((g) {
      return g.id == groupId ? g.copyWith(muted: !g.muted) : g;
    }).toList();
    state = state.copyWith(groups: next);
  }

  void recallMessage(int groupId, int msgId) {
    final list = [...(state.messagesByGroup[groupId] ?? const <ChatMessage>[])];
    final idx = list.indexWhere((m) => m.id == msgId);
    if (idx < 0 || !list[idx].mine || list[idx].hasRedPacket) return;
    list[idx] = list[idx].copyWith(deleted: true, body: '该消息已撤回');
    state = state.copyWith(
      messagesByGroup: {...state.messagesByGroup, groupId: list},
    );
  }

  // ==================== Direct Messages ====================

  void markDmRead(int threadId) {
    final next = state.dmThreads.map((t) {
      return t.id == threadId ? t.copyWith(unread: 0) : t;
    }).toList();
    state = state.copyWith(dmThreads: next);
  }

  DmMessage? sendDmMessage(int threadId, String body) {
    final clean = body.trim();
    if (clean.isEmpty) return null;
    final me = ref.read(sessionProvider).currentUser;
    final msg = DmMessage(
      id: ++_nextDmId,
      threadId: threadId,
      senderId: me.id,
      senderName: me.displayName,
      senderAvatar: me.avatar,
      body: clean,
      createdAt: DateTime.now(),
      mine: true,
    );

    final list = [...(state.dmMessagesByThread[threadId] ?? const <DmMessage>[]), msg];
    final nextThreads = state.dmThreads.map((t) {
      if (t.id == threadId) {
        return t.copyWith(
          lastMessageId: msg.id,
          lastBody: clean,
          lastAt: msg.createdAt,
          unread: 0,
        );
      }
      return t;
    }).toList();

    state = state.copyWith(
      dmThreads: nextThreads,
      dmMessagesByThread: {...state.dmMessagesByThread, threadId: list},
    );
    return msg;
  }

  void _commitGroupMessages(
    int groupId,
    List<ChatMessage> list, {
    required String latestBy,
    required String latestText,
  }) {
    final nextGroups = state.groups.map((g) {
      if (g.id == groupId) {
        return g.copyWith(
          latestBy: latestBy,
          latestText: latestText,
          latestAt: DateTime.now(),
        );
      }
      return g;
    }).toList();

    state = state.copyWith(
      groups: nextGroups,
      messagesByGroup: {...state.messagesByGroup, groupId: list},
    );
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);
