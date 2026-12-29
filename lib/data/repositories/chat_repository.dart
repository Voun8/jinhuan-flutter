import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_chat_ext.dart';
import '../../core/network/jinhuan_api_client.dart';
import '../models/chat_model.dart';
import 'gallery_repository.dart';
import 'session_repository.dart';

typedef PrepareChatMessages = Future<void>? Function(Iterable<ChatMessage>);

class ChatState {
  const ChatState({
    this.groups = const [],
    this.abyssEntry,
    this.canManageGroups,
    this.groupMessages = const {},
    this.groupHasMoreOlder = const {},
    this.groupHasMoreNewer = const {},
    this.groupTotalFloors = const {},
    this.groupAvailableRedPackets = const {},
    this.dmThreads = const [],
    this.dmUnread,
    this.dmMessages = const {},
    this.isLoading = false,
    this.isLoadingMessages = false,
    this.lastNotice,
  });

  final List<ChatGroup> groups;
  final ChatGroup? abyssEntry;
  final bool? canManageGroups;
  final Map<int, List<ChatMessage>> groupMessages;
  final Map<int, bool> groupHasMoreOlder;
  final Map<int, bool> groupHasMoreNewer;
  final Map<int, int> groupTotalFloors;
  /// 服务端 `/api/chat/groups/:id/redpacks/available` 返回的可领红包角标状态。
  final Map<int, bool> groupAvailableRedPackets;
  final List<DmThread> dmThreads;
  final int? dmUnread;
  final Map<int, List<DmMessage>> dmMessages;
  final bool isLoading;
  final bool isLoadingMessages;
  final String? lastNotice;

  int get totalGroupUnread =>
      groups.fold<int>(0, (sum, g) => sum + (g.muted ? 0 : g.unread));

  int get totalDmUnread =>
      dmUnread ?? dmThreads.fold<int>(0, (sum, t) => sum + t.unread);

  int get totalUnread => totalGroupUnread + totalDmUnread;

  List<ChatGroup> get sortedGroups {
    final list = List<ChatGroup>.from(groups);
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final aTime = a.latestAt?.millisecondsSinceEpoch ?? 0;
      final bTime = b.latestAt?.millisecondsSinceEpoch ?? 0;
      return bTime.compareTo(aTime);
    });
    if (abyssEntry case final entry?) {
      if (!groups.any((g) => g.abyss != null || g.id == entry.id)) {
        list.add(entry);
      }
    }
    return list;
  }

  List<ChatMessage> messagesForGroup(int groupId) =>
      groupMessages[groupId] ?? const [];

  bool hasMoreOlder(int groupId) => groupHasMoreOlder[groupId] ?? false;

  bool hasMoreNewer(int groupId) => groupHasMoreNewer[groupId] ?? false;

  int totalFloors(int groupId) => groupTotalFloors[groupId] ?? 0;

  bool hasAvailableRedPacket(int groupId) =>
      groupAvailableRedPackets[groupId] ?? false;

  List<DmMessage> messagesForDm(int threadId) =>
      dmMessages[threadId] ?? const [];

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
    ChatGroup? abyssEntry,
    bool? canManageGroups,
    Map<int, List<ChatMessage>>? groupMessages,
    Map<int, bool>? groupHasMoreOlder,
    Map<int, bool>? groupHasMoreNewer,
    Map<int, int>? groupTotalFloors,
    Map<int, bool>? groupAvailableRedPackets,
    List<DmThread>? dmThreads,
    int? dmUnread,
    Map<int, List<DmMessage>>? dmMessages,
    bool? isLoading,
    bool? isLoadingMessages,
    String? lastNotice,
    bool clearNotice = false,
  }) {
    return ChatState(
      groups: groups ?? this.groups,
      abyssEntry: abyssEntry ?? this.abyssEntry,
      canManageGroups: canManageGroups ?? this.canManageGroups,
      groupMessages: groupMessages ?? this.groupMessages,
      groupHasMoreOlder: groupHasMoreOlder ?? this.groupHasMoreOlder,
      groupHasMoreNewer: groupHasMoreNewer ?? this.groupHasMoreNewer,
      groupTotalFloors: groupTotalFloors ?? this.groupTotalFloors,
      groupAvailableRedPackets:
          groupAvailableRedPackets ?? this.groupAvailableRedPackets,
      dmThreads: dmThreads ?? this.dmThreads,
      dmUnread: dmUnread ?? this.dmUnread,
      dmMessages: dmMessages ?? this.dmMessages,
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
    this.messageId,
  });

  final bool success;
  final String message;
  final int amount;
  final RedPacketInfo? packet;
  final int? messageId;
}

/// 构造群聊发红包的真实服务端请求体，供仓库调用及单元测试校验。
Map<String, dynamic> buildRedPacketCreatePayload({
  required String nonce,
  required String mode,
  required String kind,
  required int totalAmount,
  required int count,
  required String prompt,
  int minutes = RedPacketRules.defaultMinutes,
  String? phrase,
  String? game,
  String? secret,
  bool includeDcoinReward = true,
}) {
  final trimmedPrompt = prompt.trim();
  if (mode == 'phrase') {
    final trimmedPhrase = (phrase ?? '').trim();
    return {
      'provider': 'native',
      'nonce': nonce,
      'mode': 'phrase',
      'phrase': trimmedPhrase,
      'prompt': trimmedPrompt,
      if (includeDcoinReward && totalAmount > 0) ...{
        'ldc_reward': true,
        'payment_provider': 'coin52',
        'ldc_amount': totalAmount.toString(),
        'ldc_count': count,
        'ldc_kind': kind,
        'ldc_minutes': minutes,
      } else ...{
        'secret': (secret?.trim().isNotEmpty == true)
            ? secret!.trim()
            : '恭喜发财大吉大利',
      },
    };
  }
  if (mode == 'cipher') {
    final trimmedSecret = (secret ?? '').trim();
    final effectiveGame =
        (game != null && RedPacketRules.cipherGames.containsKey(game))
        ? game
        : 'reverse';
    return {
      'provider': 'native',
      'nonce': nonce,
      'mode': 'cipher',
      'game': effectiveGame,
      'secret': trimmedSecret,
      'prompt': trimmedPrompt,
      if (includeDcoinReward && totalAmount > 0) ...{
        'ldc_reward': true,
        'payment_provider': 'coin52',
        'ldc_amount': totalAmount.toString(),
        'ldc_count': count,
        'ldc_kind': kind,
        'ldc_minutes': minutes,
      },
    };
  }
  return {
    'provider': 'coin52',
    'nonce': nonce,
    'amount': totalAmount,
    'count': count,
    'kind': kind,
    'minutes': minutes,
    'prompt': trimmedPrompt,
  };
}

class ChatNotifier extends Notifier<ChatState> {
  final Map<int, int> _lastReportedRead = {};
  final Map<int, int> _groupWindowVersion = {};
  final Map<int, ChatRealtimeCursor> _groupRealtimeCursors = {};
  final Map<int, int> _groupSyncTimes = {};
  int _nextWindowVersion = 0;
  int _sessionVersion = 0;
  int _groupRequest = 0;
  int _appliedGroupRequest = 0;
  int _appliedPermissionsRequest = 0;
  int _dmRequest = 0;
  StreamSubscription<ChatGroupListing>? _inbox;
  Timer? _inboxRetry;
  Timer? _abyssReset;
  bool _inboxLive = false;
  int _inboxFailures = 0;

  @override
  ChatState build() {
    final userId = ref.watch(
      sessionProvider.select((s) => s.isLoggedIn ? s.currentUser.id : null),
    );
    final version = ++_sessionVersion;
    _groupWindowVersion.clear();
    _groupRealtimeCursors.clear();
    _groupSyncTimes.clear();
    _lastReportedRead.clear();
    if (userId == null) return const ChatState();

    final api = ref.watch(jinhuanApiClientProvider);
    final lifecycle = AppLifecycleListener(
      onHide: _stopInbox,
      onResume: () {
        _inboxFailures = 0;
        _startInbox(api);
        if (!_inboxLive) {
          unawaited(_refreshGroups(api));
          unawaited(_refreshDmThreads(api));
        }
      },
    );
    final poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isForeground && !_inboxLive) {
        unawaited(_refreshGroups(api));
        unawaited(_refreshDmThreads(api));
      }
    });
    ref.onDispose(() {
      lifecycle.dispose();
      poll.cancel();
      _abyssReset?.cancel();
      _stopInbox();
    });
    Future<void>.microtask(() {
      if (!ref.mounted || version != _sessionVersion) return;
      _inboxFailures = 0;
      _startInbox(api);
      unawaited(refreshAll());
    });
    return const ChatState(isLoading: true);
  }

  bool get _isForeground => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    _ => false,
  };

  void _startInbox(JinhuanApiClient api) {
    if (!_isForeground || _inbox != null || _inboxRetry != null) return;
    final userId = ref.read(sessionProvider).currentUser.id;
    _inbox = api
        .watchGroupsRealtime(userId: userId)
        .listen(
          (listing) {
            _inboxLive = true;
            _inboxFailures = 0;
            final dmChanged =
                listing.dmUnread != null && listing.dmUnread != state.dmUnread;
            _applyGroupListing(listing, ++_groupRequest);
            if (dmChanged) unawaited(_refreshDmThreads(api));
          },
          onDone: () => _inboxDisconnected(api),
          onError: (Object error) => _inboxDisconnected(api),
          cancelOnError: true,
        );
  }

  void _stopInbox() {
    _inboxRetry?.cancel();
    _inboxRetry = null;
    final inbox = _inbox;
    _inbox = null;
    _inboxLive = false;
    unawaited(inbox?.cancel());
  }

  void _inboxDisconnected(JinhuanApiClient api) {
    final wasLive = _inboxLive;
    _stopInbox();
    if (!_isForeground) return;
    if (wasLive) unawaited(_refreshGroups(api));
    const delays = [1, 2, 4, 8, 16, 30];
    final delay = delays[_inboxFailures];
    _inboxFailures = math.min(_inboxFailures + 1, delays.length - 1);
    _inboxRetry = Timer(Duration(seconds: delay), () {
      _inboxRetry = null;
      _startInbox(api);
    });
  }

  Future<void> _refreshGroups(
    JinhuanApiClient api, {
    bool reportError = false,
  }) async {
    final version = _sessionVersion;
    final request = ++_groupRequest;
    try {
      final listing = await api.getChatGroups();
      if (!ref.mounted || version != _sessionVersion) return;
      _applyGroupListing(listing, request);
    } catch (error) {
      if (!ref.mounted ||
          version != _sessionVersion ||
          request <= _appliedGroupRequest ||
          !reportError) {
        return;
      }
      state = state.copyWith(
        lastNotice: error is JinhuanApiException ? error.message : '加载群聊失败',
      );
    }
  }

  void _applyGroupListing(ChatGroupListing listing, int request) {
    bool? canManage;
    if (request >= _appliedPermissionsRequest && listing.canManage != null) {
      _appliedPermissionsRequest = request;
      canManage = listing.canManage;
    }
    if (request <= _appliedGroupRequest) {
      if (canManage != null && canManage != state.canManageGroups) {
        state = state.copyWith(canManageGroups: canManage);
      }
      return;
    }
    _appliedGroupRequest = request;
    _abyssReset?.cancel();
    final abyss = listing.groups.where((g) => g.abyss != null).firstOrNull;
    final previous = state.groups.where((g) => g.abyss != null).firstOrNull;
    final reset = abyss?.abyss?.resetsAt;
    final expired = reset != null && !reset.isAfter(DateTime.now());
    if (previous != null &&
        (expired ||
            previous.id != abyss?.id ||
            previous.abyss?.day != abyss?.abyss?.day ||
            previous.abyss?.resetsAt != abyss?.abyss?.resetsAt)) {
      _forgetGroup(previous.id);
    }
    if (abyss != null && reset != null && !expired) {
      _abyssReset = Timer(reset.difference(DateTime.now()), () {
        if (!ref.mounted) return;
        _forgetGroup(abyss.id);
        unawaited(_refreshGroups(ref.read(jinhuanApiClientProvider)));
      });
    }
    final currentById = {for (final group in state.groups) group.id: group};
    state = state.copyWith(
      canManageGroups: canManage,
      dmUnread: listing.dmUnread,
      abyssEntry:
          listing.abyssEntry ??
          (abyss == null
              ? null
              : ChatGroup(
                  id: abyss.id,
                  name: abyss.name,
                  avatar: abyss.avatar,
                  abyss: const ChatAbyssInfo(visits: 0),
                )),
      groups: [
        for (final group in listing.groups)
          if (!expired || group.abyss == null)
            _mergeGroupSnapshot(group, currentById[group.id]),
      ],
    );
  }

  ChatGroup _mergeGroupSnapshot(ChatGroup group, ChatGroup? current) {
    if (current != null) {
      final olderLatest = group.latestId < current.latestId;
      final olderRead = group.lastRead < current.lastRead;
      if (olderLatest || olderRead) {
        final merged = group.copyWith(
          latestId: olderLatest ? current.latestId : null,
          latestAt: olderLatest ? current.latestAt : null,
          latestBy: olderLatest ? current.latestBy : null,
          latestText: olderLatest ? current.latestText : null,
          unread: group.latestId <= current.latestId ? current.unread : null,
          atMe: group.latestId <= current.latestId ? current.atMe : null,
        );
        return _groupWithRead(merged, current.lastRead);
      }
    }
    if (group.latestId > 0 && group.lastRead >= group.latestId) {
      return group.copyWith(unread: 0, atMe: 0);
    }
    return group;
  }

  Future<void> refreshAll() async {
    if (!ref.read(sessionProvider).isLoggedIn) return;
    final version = _sessionVersion;
    final api = ref.read(jinhuanApiClientProvider);
    state = state.copyWith(isLoading: true, clearNotice: true);
    await Future.wait<void>([
      _refreshGroups(api, reportError: true),
      _refreshDmThreads(api, reportError: true),
    ]);
    if (!ref.mounted || version != _sessionVersion) return;
    state = state.copyWith(isLoading: false);
  }

  Future<void> _refreshDmThreads(
    JinhuanApiClient api, {
    bool reportError = false,
  }) async {
    final version = _sessionVersion;
    final request = ++_dmRequest;
    try {
      final threads = await api.getDmThreads();
      if (ref.mounted && version == _sessionVersion && request == _dmRequest) {
        state = state.copyWith(dmThreads: threads);
      }
    } catch (error) {
      if (reportError &&
          ref.mounted &&
          version == _sessionVersion &&
          request == _dmRequest) {
        state = state.copyWith(
          lastNotice: error is JinhuanApiException ? error.message : '加载私信失败',
        );
      }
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
    PrepareChatMessages? prepare,
  }) async {
    final group = state.groups.where((g) => g.id == groupId).firstOrNull;
    final hasUnread = group != null && group.unread > 0;
    final effectiveAround =
        around ??
        (!forceLatest && hasUnread ? math.max(1, group.lastRead) : null);
    final version = ++_nextWindowVersion;
    _groupWindowVersion[groupId] = version;

    state = state.copyWith(isLoadingMessages: true, clearNotice: true);
    try {
      final api = ref.read(jinhuanApiClientProvider);
      var page = await api.getGroupMessagesPage(
        groupId,
        around: effectiveAround,
      );
      if (!ref.mounted || _groupWindowVersion[groupId] != version) return null;
      if (!forceLatest && around == null && page.items.isNotEmpty) {
        final lastRead = page.lastRead;
        if (lastRead != null &&
            math.max(1, lastRead) != effectiveAround &&
            ((page.more && page.items.first.id > lastRead) ||
                (page.moreAfter && page.items.last.id <= lastRead))) {
          page = await api.getGroupMessagesPage(
            groupId,
            around: math.max(1, lastRead),
          );
          if (!ref.mounted || _groupWindowVersion[groupId] != version) {
            return null;
          }
        }
      }
      final pending = prepare?.call(page.items);
      if (pending != null) await pending;
      if (!ref.mounted || _groupWindowVersion[groupId] != version) return null;
      _setRealtimeCursor(groupId, page.realtimeCursor);
      _groupSyncTimes.remove(groupId);
      _advanceSyncTime(groupId, page.now);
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
      if (page.lastRead case final int lastRead) {
        _applyGroupRead(groupId, lastRead);
      }
      return page;
    } catch (e) {
      if (!ref.mounted || _groupWindowVersion[groupId] != version) return null;
      state = state.copyWith(
        isLoadingMessages: false,
        lastNotice: e is JinhuanApiException ? e.message : '加载消息失败',
      );
      return null;
    }
  }

  /// Fetches older messages before the first currently loaded message.
  Future<int> loadOlderGroupMessages(
    int groupId, {
    PrepareChatMessages? prepare,
  }) async {
    final existing = state.groupMessages[groupId] ?? const <ChatMessage>[];
    if (existing.isEmpty || !state.hasMoreOlder(groupId)) return 0;
    final version = _groupWindowVersion[groupId];
    final ChatMessagesPage page;
    try {
      page = await ref
          .read(jinhuanApiClientProvider)
          .getGroupMessagesPage(groupId, before: existing.first.id);
    } on JinhuanApiException catch (e) {
      if (ref.mounted && _groupWindowVersion[groupId] == version) {
        state = state.copyWith(lastNotice: e.message);
      }
      return 0;
    } catch (e) {
      debugPrint('加载更早群消息失败(groupId=$groupId): $e');
      return 0;
    }
    if (!ref.mounted || _groupWindowVersion[groupId] != version) return 0;
    final pending = prepare?.call(page.items);
    if (pending != null) await pending;
    if (!ref.mounted || _groupWindowVersion[groupId] != version) return 0;
    final current = state.messagesForGroup(groupId);
    final existingIds = current.map((m) => m.id).toSet();
    final fresh = page.items.where((m) => !existingIds.contains(m.id)).toList();
    if (fresh.isEmpty && page.more == state.hasMoreOlder(groupId)) return 0;

    state = state.copyWith(
      groupMessages: {
        ...state.groupMessages,
        groupId: [...fresh, ...current],
      },
      groupHasMoreOlder: {...state.groupHasMoreOlder, groupId: page.more},
    );
    return fresh.length;
  }

  int? groupWindowVersion(int groupId) => _groupWindowVersion[groupId];

  Stream<bool>? watchGroupRealtime(
    int groupId, {
    PrepareChatMessages? prepare,
  }) {
    final position = _groupRealtimeCursors[groupId];
    if (position == null || state.isLoadingMessages) return null;
    final version = _groupWindowVersion[groupId];
    final api = ref.read(jinhuanApiClientProvider);
    bool isCurrent() =>
        ref.mounted &&
        _groupWindowVersion[groupId] == version &&
        identical(ref.read(jinhuanApiClientProvider), api);
    Stream<bool> watch() async* {
      await for (final update in api.watchGroupRealtime(groupId, position)) {
        if (!isCurrent()) return;
        final pending = prepare?.call([...update.items, ...update.changed]);
        if (pending != null) {
          final cursor = _groupRealtimeCursors[groupId];
          await pending;
          if (!isCurrent() || _groupRealtimeCursors[groupId] != cursor) return;
        }
        _mergeGroupDelivery(groupId, update.items, update.changed);
        _groupRealtimeCursors[groupId] = (
          cursor: update.cursor,
          generation: position.generation,
        );
        _advanceSyncTime(groupId, update.now);
        yield update.ready;
      }
    }

    return watch();
  }

  void _setRealtimeCursor(int groupId, ChatRealtimeCursor? position) {
    if (position == null) {
      _groupRealtimeCursors.remove(groupId);
    } else {
      _groupRealtimeCursors[groupId] = position;
    }
  }

  void _advanceSyncTime(int groupId, int? now) {
    if (now != null) {
      _groupSyncTimes[groupId] = math.max(_groupSyncTimes[groupId] ?? 0, now);
    }
  }

  /// Fetches the next page from either the reading window or the live tail.
  Future<int> loadNewerGroupMessages(
    int groupId, {
    bool poll = false,
    PrepareChatMessages? prepare,
  }) async {
    final existing = state.groupMessages[groupId];
    if (existing == null || (!poll && !state.hasMoreNewer(groupId))) {
      return 0;
    }
    final version = _groupWindowVersion[groupId];
    try {
      final page = await ref
          .read(jinhuanApiClientProvider)
          .getGroupMessagesPage(
            groupId,
            after: existing.lastOrNull?.id ?? 0,
            since: poll ? _groupSyncTimes[groupId] : null,
            includeTotal: false,
          );
      if (!ref.mounted || _groupWindowVersion[groupId] != version) return 0;
      final pending = prepare?.call([...page.items, ...page.changed]);
      if (pending != null) await pending;
      if (!ref.mounted || _groupWindowVersion[groupId] != version) return 0;
      final more = page.more && page.items.isNotEmpty;
      final closedGap = state.hasMoreNewer(groupId) && !more;
      if (poll) {
        _advanceSyncTime(groupId, page.now);
        if (!more) _setRealtimeCursor(groupId, page.realtimeCursor);
      } else if (closedGap) {
        _groupWindowVersion[groupId] = ++_nextWindowVersion;
        _setRealtimeCursor(groupId, page.realtimeCursor);
        _advanceSyncTime(groupId, page.now);
      }
      return _mergeGroupDelivery(
        groupId,
        page.items,
        page.changed,
        moreAfter: more,
      );
    } on JinhuanApiException catch (e) {
      if (!poll && ref.mounted && _groupWindowVersion[groupId] == version) {
        state = state.copyWith(lastNotice: e.message);
      }
      return 0;
    } catch (e) {
      if (!poll) {
        debugPrint('加载较新群消息失败(groupId=$groupId): $e');
      }
      return 0;
    }
  }

  int _mergeGroupDelivery(
    int groupId,
    List<ChatMessage> items,
    List<ChatMessage> changed, {
    bool? moreAfter,
  }) {
    final current = state.messagesForGroup(groupId);
    final hasGap = state.hasMoreNewer(groupId);
    final byId = {for (final message in current) message.id: message};
    final firstId = current.firstOrNull?.id ?? 0;
    var added = 0;
    var updated = false;
    for (final message in items) {
      if (message.groupId != groupId || message.id <= 0) continue;
      final old = byId[message.id];
      if (old == null) {
        if ((moreAfter == null && hasGap) || message.id < firstId) continue;
        added++;
      }
      byId[message.id] = message.floor == 0 && old != null
          ? message.copyWith(floor: old.floor)
          : message;
      updated = true;
    }
    for (final message in changed) {
      final old = byId[message.id];
      if (old == null || message.groupId != groupId) continue;
      byId[message.id] = message.floor == 0
          ? message.copyWith(floor: old.floor)
          : message;
      updated = true;
    }
    final latest = items.lastOrNull;
    final group = state.groups
        .where((group) => group.id == groupId)
        .firstOrNull;
    final advancesLatest =
        latest != null &&
        latest.groupId == groupId &&
        group != null &&
        latest.id > group.latestId;
    if (!updated &&
        !advancesLatest &&
        (moreAfter == null || moreAfter == hasGap)) {
      return 0;
    }
    state = state.copyWith(
      groupMessages: updated
          ? {
              ...state.groupMessages,
              groupId: byId.values.toList()
                ..sort((a, b) => a.id.compareTo(b.id)),
            }
          : null,
      groupHasMoreNewer: moreAfter == null
          ? null
          : {...state.groupHasMoreNewer, groupId: moreAfter},
      groupTotalFloors:
          latest != null &&
              latest.groupId == groupId &&
              latest.floor > state.totalFloors(groupId)
          ? {...state.groupTotalFloors, groupId: latest.floor}
          : null,
      groups: advancesLatest
          ? [
              for (final row in state.groups)
                if (row.id == groupId)
                  row.copyWith(
                    latestId: latest.id,
                    latestAt: latest.createdAt,
                    latestBy: latest.sender.displayName,
                    latestText: latest.body,
                    unread: math.min(
                      100,
                      row.unread +
                          items
                              .where(
                                (m) =>
                                    m.groupId == groupId &&
                                    m.id >
                                        math.max(row.latestId, row.lastRead) &&
                                    m.countsAsUnread,
                              )
                              .length,
                    ),
                  )
                else
                  row,
            ]
          : null,
    );
    return added;
  }

  /// 拉取指定消息附近的上下文窗口（历史查看遮罩使用），出错时向上抛出以展示清晰提示。
  Future<ChatMessagesPage?> fetchMessagesAround(
    int groupId,
    int targetMessageId,
  ) async {
    return ref
        .read(jinhuanApiClientProvider)
        .getGroupMessagesPage(groupId, around: targetMessageId);
  }

  /// Reports the user's read progress up to [messageId] to `POST /api/chat/groups/:id/read`.
  Future<void> reportGroupRead(int groupId, int messageId) async {
    if (messageId <= 0) return;
    final prev = _lastReportedRead[groupId] ?? 0;
    final confirmed =
        state.groups.where((g) => g.id == groupId).firstOrNull?.lastRead ?? 0;
    if (messageId <= math.max(prev, confirmed)) return;
    final session = ref.read(sessionProvider);
    if (!session.isLoggedIn) return;
    final version = _sessionVersion;
    _lastReportedRead[groupId] = messageId;

    try {
      await ref
          .read(jinhuanApiClientProvider)
          .markGroupRead(groupId, messageId, readerId: session.currentUser.id);
    } catch (e) {
      debugPrint('上报群聊已读位置失败(groupId=$groupId, messageId=$messageId): $e');
      if (!ref.mounted || version != _sessionVersion) return;
      if (_lastReportedRead[groupId] == messageId) {
        _lastReportedRead.remove(groupId);
      }
      return;
    }
    if (!ref.mounted || version != _sessionVersion) return;
    _applyGroupRead(groupId, messageId);
  }

  void _applyGroupRead(int groupId, int messageId) {
    state = state.copyWith(
      groups: [
        for (final group in state.groups)
          if (group.id == groupId) _groupWithRead(group, messageId) else group,
      ],
    );
  }

  ChatGroup _groupWithRead(ChatGroup group, int messageId) {
    final groupId = group.id;
    final lastRead = math.max(group.lastRead, messageId);
    final items = state.messagesForGroup(groupId);
    final tail = items.lastOrNull?.id ?? 0;
    final hasMore = state.hasMoreNewer(groupId);
    if (!hasMore && lastRead >= math.max(group.latestId, tail)) {
      return group.copyWith(lastRead: lastRead, unread: 0, atMe: 0);
    }

    final remaining = items
        .where((message) => message.id > lastRead && message.countsAsUnread)
        .length;
    final covered =
        !hasMore &&
        items.isNotEmpty &&
        (!state.hasMoreOlder(groupId) || items.first.id <= lastRead) &&
        tail >= group.latestId;
    if (covered) return group.copyWith(lastRead: lastRead, unread: remaining);

    // A partial window can only estimate the change using the loaded floors.
    final floor = items.where((m) => m.id == lastRead).firstOrNull?.floor ?? 0;
    final total = state.totalFloors(groupId);
    final unread =
        floor > 0 && total >= floor && (hasMore || tail >= group.latestId)
        ? math.min(100, math.max(remaining, total - floor))
        : math.max(group.unread, remaining);
    return group.copyWith(lastRead: lastRead, unread: unread);
  }

  Future<void> loadDmMessages(int threadId, {bool markRead = false}) async {
    final version = _sessionVersion;
    final api = ref.read(jinhuanApiClientProvider);
    state = state.copyWith(isLoadingMessages: true);
    try {
      final msgs = await api.getDmMessages(threadId);
      if (!ref.mounted || version != _sessionVersion) return;
      final nextMap = Map<int, List<DmMessage>>.from(state.dmMessages);
      nextMap[threadId] = msgs;
      state = state.copyWith(dmMessages: nextMap, isLoadingMessages: false);
      if (markRead && msgs.isNotEmpty) {
        await api.markDmRead(threadId, msgs.last.id);
        if (!ref.mounted || version != _sessionVersion) return;
        if (!_inboxLive) unawaited(_refreshGroups(api));
        await _refreshDmThreads(api);
      }
    } catch (e) {
      if (!ref.mounted || version != _sessionVersion) return;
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

  Future<void> _changeGroup(
    int groupId,
    Future<void> Function(JinhuanApiClient api) write,
    ChatGroup Function(ChatGroup group) update, {
    bool exclusivePin = false,
  }) async {
    if (!state.groups.any((group) => group.id == groupId)) {
      throw const JinhuanApiException(message: '当前群聊不可用');
    }
    final version = _sessionVersion;
    await write(ref.read(jinhuanApiClientProvider));
    if (!ref.mounted || version != _sessionVersion) return;
    state = state.copyWith(
      groups: [
        for (final group in state.groups)
          if (group.id == groupId)
            update(group)
          else if (exclusivePin && group.pinned)
            group.copyWith(pinned: false)
          else
            group,
      ],
    );
  }

  Future<void> setGroupPinned(int groupId, bool pinned) => _changeGroup(
    groupId,
    (api) => api.toggleGroupPin(groupId, pinned),
    (group) => group.copyWith(pinned: pinned),
    exclusivePin: pinned,
  );

  Future<void> setGroupMuted(int groupId, bool muted) => _changeGroup(
    groupId,
    (api) => api.toggleGroupMute(groupId, muted),
    (group) => group.copyWith(muted: muted),
  );

  Future<void> setGroupApplyOpen(int groupId, bool open) => _changeGroup(
    groupId,
    (api) => api.setChatGroupApplyOpen(groupId, open),
    (group) => group.copyWith(applyOpen: open),
  );

  Future<void> setGroupAvatar(int groupId, String? uploadKey) {
    String? avatar;
    return _changeGroup(groupId, (api) async {
      avatar = await api.setChatGroupAvatar(groupId, uploadKey);
    }, (group) => group.copyWith(avatar: avatar, clearAvatar: avatar == null));
  }

  Future<void> renameGroup(int groupId, String name) => _changeGroup(
    groupId,
    (api) => api.renameChatGroup(groupId, name),
    (group) => group.copyWith(name: name.trim()),
  );

  Future<void> editGroupNotice(int groupId, String notice) => _changeGroup(
    groupId,
    (api) => api.setChatGroupNotice(groupId, notice),
    (group) => group.copyWith(notice: notice.trim()),
  );

  Future<void> togglePinGroup(int groupId) =>
      _toggleGroupSetting(groupId, pin: true);
  Future<void> toggleMuteGroup(int groupId) =>
      _toggleGroupSetting(groupId, pin: false);

  Future<void> _toggleGroupSetting(int groupId, {required bool pin}) async {
    final target = state.groups.where((g) => g.id == groupId).firstOrNull;
    if (target == null) return;
    final version = _sessionVersion;
    try {
      if (pin) {
        await setGroupPinned(groupId, !target.pinned);
      } else {
        await setGroupMuted(groupId, !target.muted);
      }
    } on JinhuanApiException catch (error) {
      if (ref.mounted && version == _sessionVersion) {
        state = state.copyWith(lastNotice: error.message);
      }
    }
  }

  Future<void> leaveGroup(int groupId, {bool dissolve = false}) async {
    final me = ref.read(sessionProvider).currentUser;
    final group = state.groups.where((g) => g.id == groupId).firstOrNull;
    if (me.id <= 0 ||
        group == null ||
        (dissolve && (!me.isAdmin || group.isDefault))) {
      throw const JinhuanApiException(message: '没有权限执行这项操作');
    }
    final version = _sessionVersion;
    final api = ref.read(jinhuanApiClientProvider);
    if (dissolve) {
      await api.dissolveChatGroup(groupId);
    } else {
      await api.leaveChatGroup(groupId, me.id);
    }
    if (!ref.mounted || version != _sessionVersion) return;
    if (group.abyss != null) _abyssReset?.cancel();
    _forgetGroup(groupId);
  }

  void _forgetGroup(int groupId) {
    // Ignore responses from history/inbox requests that predate leaving.
    _groupWindowVersion[groupId] = ++_nextWindowVersion;
    _appliedGroupRequest = ++_groupRequest;
    _groupRealtimeCursors.remove(groupId);
    _groupSyncTimes.remove(groupId);
    _lastReportedRead.remove(groupId);
    state = state.copyWith(
      groups: state.groups.where((g) => g.id != groupId).toList(),
      groupMessages: {...state.groupMessages}..remove(groupId),
      groupHasMoreOlder: {...state.groupHasMoreOlder}..remove(groupId),
      groupHasMoreNewer: {...state.groupHasMoreNewer}..remove(groupId),
      groupTotalFloors: {...state.groupTotalFloors}..remove(groupId),
    );
  }

  Future<ChatMessage?> sendGroupMessage(
    int groupId,
    String rawBody, {
    ChatMessage? replyTo,
  }) async {
    final body = rawBody.trim();
    if (body.isEmpty) return null;
    final version = _sessionVersion;
    try {
      final sent = await ref
          .read(jinhuanApiClientProvider)
          .sendGroupMessage(groupId, body: body, replyTo: replyTo?.id);
      if (!ref.mounted || version != _sessionVersion) return null;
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
      if (!ref.mounted || version != _sessionVersion) return null;
      state = state.copyWith(
        lastNotice: e is JinhuanApiException ? e.message : '发送消息失败',
      );
      return null;
    }
  }

  Future<ChatMessage?> sendGroupImageMessage(
    int groupId, {
    required List<int> bytes,
    required String filename,
    String rawBody = '',
    ChatMessage? replyTo,
    int? width,
    int? height,
  }) async {
    if (bytes.isEmpty) return null;
    final version = _sessionVersion;
    try {
      final sent = await ref
          .read(jinhuanApiClientProvider)
          .sendGroupImageMessage(
            groupId,
            bytes: bytes,
            filename: filename,
            body: rawBody.trim(),
            replyTo: replyTo?.id,
            width: width,
            height: height,
          );
      if (!ref.mounted || version != _sessionVersion) return null;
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
      if (!ref.mounted || version != _sessionVersion) return null;
      state = state.copyWith(
        lastNotice: e is JinhuanApiException ? e.message : '发送图片失败',
      );
      return null;
    }
  }

  Future<void> triggerAiHuanhuanReply(
    int groupId, {
    String? prompt,
    ChatMessage? replyTo,
  }) => summonHuanhuanAi(groupId, prompt: prompt, replyTo: replyTo);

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

  Future<ChatMessage?> toggleMessageReaction(
    int groupId,
    int msgId,
    String emoji,
  ) async {
    final version = _sessionVersion;
    final updated = await ref
        .read(jinhuanApiClientProvider)
        .toggleMessageReaction(msgId, emoji);
    if (updated != null && ref.mounted && version == _sessionVersion) {
      _replaceMessage(groupId, updated);
    }
    return updated;
  }

  Future<ChatMessage?> addBoost(int groupId, int msgId, String text) async {
    final version = _sessionVersion;
    final updated = await ref
        .read(jinhuanApiClientProvider)
        .addMessageBoost(msgId, text);
    if (updated != null && ref.mounted && version == _sessionVersion) {
      _replaceMessage(groupId, updated);
    }
    return updated;
  }

  Future<void> recallMessage(int groupId, int msgId) async {
    final version = _sessionVersion;
    await ref.read(jinhuanApiClientProvider).recallGroupMessage(msgId);
    if (!ref.mounted || version != _sessionVersion) return;
    final list = List<ChatMessage>.from(
      state.groupMessages[groupId] ?? const [],
    );
    final idx = list.indexWhere((m) => m.id == msgId);
    if (idx >= 0) {
      list[idx] = list[idx].copyWith(deleted: true, body: '已撤回一条消息');
      final nextMap = Map<int, List<ChatMessage>>.from(state.groupMessages);
      nextMap[groupId] = list;
      state = state.copyWith(groupMessages: nextMap);
    }
  }

  /// 将聊天消息转存为图廊帖子，真正等待服务端返回帖子 ID，失败时透传 [JinhuanApiException]。
  Future<int> convertMessageToGalleryPost(int groupId, int msgId) async {
    final version = _sessionVersion;
    final postId = await ref
        .read(jinhuanApiClientProvider)
        .convertMessageToPost(msgId);
    if (!ref.mounted || version != _sessionVersion) return postId;
    if (postId > 0) {
      final list = state.groupMessages[groupId];
      if (list != null) {
        final idx = list.indexWhere((m) => m.id == msgId);
        if (idx >= 0) {
          _replaceMessage(groupId, list[idx].copyWith(memeId: postId));
        }
      }
      unawaited(ref.read(galleryProvider.notifier).refresh());
      state = state.copyWith(lastNotice: '已成功转存至图廊 (#$postId)');
    }
    return postId;
  }

  /// 刷新指定群是否存在可领取红包（对接 `GET /api/chat/groups/:id/redpacks/available`）。
  Future<bool> refreshAvailableRedPackets(int groupId) async {
    if (!ref.read(sessionProvider).isLoggedIn) return false;
    final version = _sessionVersion;
    try {
      final available = await ref
          .read(jinhuanApiClientProvider)
          .hasAvailableGroupRedPackets(groupId);
      if (!ref.mounted || version != _sessionVersion) return available;
      if (state.groupAvailableRedPackets[groupId] != available) {
        state = state.copyWith(
          groupAvailableRedPackets: {
            ...state.groupAvailableRedPackets,
            groupId: available,
          },
        );
      }
      return available;
    } on JinhuanApiException catch (e) {
      debugPrint('查询群可领红包状态失败(groupId=$groupId): ${e.message}');
      return state.hasAvailableRedPacket(groupId);
    } catch (e) {
      debugPrint('查询群可领红包状态异常(groupId=$groupId): $e');
      return state.hasAvailableRedPacket(groupId);
    }
  }

  /// 分页拉取群红包袋列表（`GET /api/chat/groups/:id/redpacks`）。
  Future<RedPacketBagPage> fetchGroupRedPacketBag(
    int groupId, {
    String view = 'pending',
    int? before,
  }) {
    return ref
        .read(jinhuanApiClientProvider)
        .getGroupRedPacketBag(groupId, view: view, before: before);
  }

  /// 发送群聊红包（纯 D 币 / 口令 / 字谜），真正 await 服务端响应并透传 [JinhuanApiException]。
  Future<ChatMessage?> sendRedPacket({
    required int groupId,
    required String mode,
    required String kind,
    required int totalAmount,
    required int count,
    required String prompt,
    int minutes = RedPacketRules.defaultMinutes,
    String? phrase,
    String? game,
    String? secret,
    bool includeDcoinReward = true,
    String? nonce,
  }) async {
    final version = _sessionVersion;
    final effectiveNonce =
        nonce ??
        'jh-${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(999999).toString().padLeft(6, '0')}';
    final payload = buildRedPacketCreatePayload(
      nonce: effectiveNonce,
      mode: mode,
      kind: kind,
      totalAmount: totalAmount,
      count: count,
      prompt: prompt,
      minutes: minutes,
      phrase: phrase,
      game: game,
      secret: secret,
      includeDcoinReward: includeDcoinReward,
    );
    final sent = await ref
        .read(jinhuanApiClientProvider)
        .createRedPacket(groupId, payload);
    if (!ref.mounted || version != _sessionVersion) return sent;
    if (sent != null && !(state.groupHasMoreNewer[groupId] ?? false)) {
      final existing = List<ChatMessage>.from(
        state.groupMessages[groupId] ?? const [],
      );
      if (!existing.any((m) => m.id == sent.id)) {
        existing.add(sent);
      }
      state = state.copyWith(
        groupMessages: {...state.groupMessages, groupId: existing},
      );
      unawaited(reportGroupRead(groupId, sent.id));
    } else {
      await loadGroupMessages(groupId, forceLatest: true);
    }
    unawaited(ref.read(sessionProvider.notifier).refreshWalletBalance());
    return sent;
  }

  /// 普通群消息发送成功后，检查是否命中可领取的口令红包并自动触发开包。
  ///
  /// 严格对齐网页端 `matchRedpackMessage` -> `POST /api/chat/messages/:id/redpack/open`。
  Future<List<RedPacketOpenOutcome>> matchAndOpenPhraseRedPackets({
    required int groupId,
    required int sentMessageId,
  }) async {
    if (sentMessageId <= 0) return const [];
    final version = _sessionVersion;
    final api = ref.read(jinhuanApiClientProvider);
    final matched = await api.getMatchedPhraseRedPackets(
      groupId,
      messageId: sentMessageId,
    );
    if (!ref.mounted || version != _sessionVersion || matched.isEmpty) {
      return const [];
    }
    final outcomes = <RedPacketOpenOutcome>[];
    for (final packetMsg in matched) {
      if (!ref.mounted || version != _sessionVersion) break;
      final rp = packetMsg.redPacket;
      if (rp == null || rp.claimedByMe) continue;
      final outcome = await openRedPacketAsync(
        groupId: groupId,
        messageId: packetMsg.id,
        fallbackMessage: packetMsg,
      );
      outcomes.add(outcome);
    }
    if (ref.mounted && version == _sessionVersion) {
      unawaited(refreshAvailableRedPackets(groupId));
    }
    return outcomes;
  }

  /// 拉取单条红包实时详情（`GET /api/chat/messages/:id/redpack`）。
  Future<RedPacketInfo?> fetchRedPacketDetail({
    required int groupId,
    required int messageId,
    ChatMessage? fallbackMessage,
  }) async {
    final data = await ref
        .read(jinhuanApiClientProvider)
        .fetchRedPacketDetailJson(messageId);
    final rawPacket = data['packet'];
    if (rawPacket is! Map<String, dynamic>) return null;
    final existingMsg =
        (state.groupMessages[groupId] ?? const [])
            .where((m) => m.id == messageId)
            .firstOrNull ??
        fallbackMessage;
    final parsed = RedPacketInfo.fromJson(
      rawPacket,
      fallbackSenderId: existingMsg?.sender.id,
      fallbackSenderName: existingMsg?.sender.displayName,
    );
    if (existingMsg != null && ref.mounted) {
      _replaceMessage(groupId, existingMsg.copyWith(redPacket: parsed));
    }
    return parsed;
  }

  /// 领取或打开红包（纯 D 币走 `coin52-claim`，原生口令/字谜走 `open`）。
  Future<RedPacketOpenOutcome> openRedPacketAsync({
    required int groupId,
    required int messageId,
    String? phraseAnswer,
    ChatMessage? fallbackMessage,
  }) async {
    final api = ref.read(jinhuanApiClientProvider);
    final currentUserId = ref.read(sessionProvider).currentUser.id;
    final existingMsg =
        (state.groupMessages[groupId] ?? const [])
            .where((m) => m.id == messageId)
            .firstOrNull ??
        fallbackMessage;
    final rp = existingMsg?.redPacket;
    if (rp != null && rp.isSelfClaimBlockedFor(currentUserId)) {
      return RedPacketOpenOutcome(
        success: false,
        message: '不能领取自己发出的 D币红包',
        packet: rp,
        messageId: messageId,
      );
    }
    try {
      final data = rp?.provider == 'coin52'
          ? await api.claimCoin52RedPacketJson(messageId)
          : await api.openNativeRedPacketJson(
              messageId,
              answer: phraseAnswer,
            );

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
        _replaceMessage(
          groupId,
          existingMsg.copyWith(redPacket: updatedPacket),
        );
      }
      unawaited(ref.read(sessionProvider.notifier).refreshWalletBalance());
      unawaited(refreshAvailableRedPackets(groupId));

      final rewardErr = data['packet'] is Map<String, dynamic>
          ? (data['packet'] as Map<String, dynamic>)['reward_error']?.toString()
          : null;
      final amt = updatedPacket?.myClaimAmount ?? 0;
      final unit = updatedPacket?.currency ?? 'D币';
      final msgText = (rewardErr != null && rewardErr.isNotEmpty)
          ? '已拆开红包（$rewardErr）'
          : amt > 0
          ? '恭喜领到 $amt $unit！'
          : '红包已拆开';
      return RedPacketOpenOutcome(
        success: true,
        message: msgText,
        amount: amt,
        packet: updatedPacket,
        messageId: messageId,
      );
    } on JinhuanApiException catch (e) {
      return RedPacketOpenOutcome(
        success: false,
        message: e.message,
        messageId: messageId,
      );
    } catch (e) {
      debugPrint('拆红包异常(messageId=$messageId): $e');
      return RedPacketOpenOutcome(
        success: false,
        message: '拆包失败，请稍后重试',
        messageId: messageId,
      );
    }
  }

  /// 一键复读并拆开复读红包（`mode == 'phrase'`）：
  /// 1. 获取完整口令（若摘要缺失则先拉详情）；
  /// 2. 在群内发送与口令完全一致的顶层消息；
  /// 3. 立即调用 `open` 拆包领奖。
  Future<RedPacketOpenOutcome> quickRepeatRedPacket({
    required int groupId,
    required int messageId,
    ChatMessage? fallbackMessage,
  }) async {
    final currentUserId = ref.read(sessionProvider).currentUser.id;
    final existingMsg =
        (state.groupMessages[groupId] ?? const [])
            .where((m) => m.id == messageId)
            .firstOrNull ??
        fallbackMessage;
    var rp = existingMsg?.redPacket;
    if (rp != null && rp.isSelfClaimBlockedFor(currentUserId)) {
      return RedPacketOpenOutcome(
        success: false,
        message: '不能领取自己发出的 D币红包',
        packet: rp,
        messageId: messageId,
      );
    }
    var phrase = rp?.phrase?.trim() ?? '';

    if (phrase.isEmpty) {
      try {
        final detailed = await fetchRedPacketDetail(
          groupId: groupId,
          messageId: messageId,
          fallbackMessage: existingMsg,
        );
        if (detailed != null) {
          rp = detailed;
          phrase = detailed.phrase?.trim() ?? '';
        }
      } on JinhuanApiException catch (e) {
        return RedPacketOpenOutcome(
          success: false,
          message: e.message,
          messageId: messageId,
        );
      } catch (e) {
        debugPrint('读取复读口令失败(messageId=$messageId): $e');
      }
    }

    if (phrase.isEmpty) {
      return RedPacketOpenOutcome(
        success: false,
        message: '暂未获取到复读口令，请点开红包查看',
        messageId: messageId,
      );
    }

    // 第一步：在群里发送完整口令（不带 reply_to，与服务端 SQL 校验保持一致）。
    try {
      final sent = await ref
          .read(jinhuanApiClientProvider)
          .sendGroupMessage(groupId, body: phrase);
      if (!ref.mounted) {
        return RedPacketOpenOutcome(
          success: true,
          message: '已发送复读口令',
          messageId: messageId,
        );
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
        unawaited(reportGroupRead(groupId, sent.id));
      }
    } on JinhuanApiException catch (e) {
      return RedPacketOpenOutcome(
        success: false,
        message: e.message,
        messageId: messageId,
      );
    } catch (e) {
      debugPrint('发送复读口令失败(messageId=$messageId): $e');
      return RedPacketOpenOutcome(
        success: false,
        message: '发送复读口令失败，请重试',
        messageId: messageId,
      );
    }

    // 第二步：若仍可领取，立即调用 open 拆包。
    if (rp != null && rp.canOpenFor(currentUserId)) {
      final openOutcome = await openRedPacketAsync(
        groupId: groupId,
        messageId: messageId,
        fallbackMessage: existingMsg,
      );
      if (openOutcome.success) {
        final unit = openOutcome.packet?.currency ?? 'D币';
        return RedPacketOpenOutcome(
          success: true,
          message: openOutcome.amount > 0
              ? '已复读「$phrase」并领到 ${openOutcome.amount} $unit'
              : '已一键复读「$phrase」并拆开红包',
          amount: openOutcome.amount,
          packet: openOutcome.packet,
          messageId: messageId,
        );
      }
      return RedPacketOpenOutcome(
        success: true,
        message: '已复读「$phrase」（${openOutcome.message}）',
        messageId: messageId,
      );
    }

    return RedPacketOpenOutcome(
      success: true,
      message: '已一键复读「$phrase」',
      messageId: messageId,
    );
  }

  Future<void> sendDmMessage(int threadId, String rawBody) async {
    final body = rawBody.trim();
    if (body.isEmpty) return;
    final version = _sessionVersion;
    final api = ref.read(jinhuanApiClientProvider);
    try {
      final sent = await api.sendDmMessage(
        threadId,
        body: body,
        nonce:
            'dm_${DateTime.now().microsecondsSinceEpoch}_${math.Random().nextInt(1 << 32)}',
      );
      if (!ref.mounted || version != _sessionVersion) return;
      if (sent != null) {
        final existing = List<DmMessage>.from(
          state.dmMessages[threadId] ?? const [],
        );
        existing.add(sent);
        final nextMap = Map<int, List<DmMessage>>.from(state.dmMessages);
        nextMap[threadId] = existing;
        state = state.copyWith(dmMessages: nextMap);
      } else {
        await loadDmMessages(threadId);
      }
      if (ref.mounted && version == _sessionVersion) {
        await _refreshDmThreads(api);
      }
    } catch (e) {
      if (!ref.mounted || version != _sessionVersion) return;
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
