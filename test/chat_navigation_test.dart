import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart' show CancelToken;
import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/widgets/bubble_skin_box.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_avatar.dart';
import 'package:jinhuan_app/core/widgets/jinhuan_emoji_picker.dart';
import 'package:jinhuan_app/data/models/chat_model.dart';
import 'package:jinhuan_app/data/models/skin_model.dart';
import 'package:jinhuan_app/data/models/user_model.dart';
import 'package:jinhuan_app/data/repositories/chat_repository.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:jinhuan_app/features/chat/chat_hub_screen.dart';
import 'package:jinhuan_app/features/chat/chat_room_screen.dart';
import 'package:jinhuan_app/features/chat/chat_group_settings_sheet.dart';
import 'package:jinhuan_app/features/chat/chat_group_image.dart';
import 'package:jinhuan_app/features/chat/chat_away_digest.dart';
import 'package:jinhuan_app/features/chat/chat_daily_rank_card.dart';
import 'package:jinhuan_app/features/chat/chat_reading_preferences.dart';
import 'package:jinhuan_app/features/chat/chat_skin_surface.dart';
import 'package:jinhuan_app/features/chat/chat_special_message.dart';
import 'package:jinhuan_app/features/chat/chat_formatters.dart';
import 'package:jinhuan_app/features/chat/dm_room_screen.dart';
import 'package:jinhuan_app/features/draw/draw_widgets.dart';
import 'package:jinhuan_app/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = JinhuanUser(id: 3, username: 'me', name: '我');
const _sender = JinhuanUser(id: 4, username: 'sender', name: '群友');

class _Session extends SessionNotifier {
  @override
  SessionState build() =>
      const SessionState(currentUser: _me, isLoggedIn: true);
}

class _GuestSession extends SessionNotifier {
  @override
  SessionState build() =>
      const SessionState(currentUser: SessionState.guestUser);
}

class _ChatApi extends JinhuanApiClient {
  _ChatApi() : super(baseUrl: 'https://52dmeme.com');

  @override
  Future<Map<String, dynamic>> getChatAppearanceCatalog() async => {};

  @override
  Future<Object?> getStickerManifest(String file) async => const [];

  final reads = <int>[];
  final aroundRequests = <int?>[];
  final olderRequests = <int>[];
  final olderPageGates = <int, Completer<void>>{};
  Completer<void>? latestPageGate;

  @override
  Future<ChatGroupListing> getChatGroups() async => const ChatGroupListing([
    ChatGroup(id: 1, name: '测试群', unread: 69, lastRead: 11, latestId: 80),
  ]);

  @override
  Future<List<DmThread>> getDmThreads() async => [];

  @override
  Stream<ChatGroupListing> watchGroupsRealtime({required int userId}) =>
      const Stream.empty();

  @override
  Future<void> markGroupRead(
    int groupId,
    int messageId, {
    int? readerId,
  }) async {
    expect(readerId, _me.id);
    reads.add(messageId);
  }

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    aroundRequests.add(around);
    if (before != null) {
      olderRequests.add(before);
      if (olderPageGates[before] case final gate?) await gate.future;
    } else if (around == null && after == null) {
      if (latestPageGate case final gate?) await gate.future;
    }
    final (first, last) = switch ((around, after, before)) {
      (final int anchor, _, _) when anchor < 31 => (1, 32),
      (_, 32, _) => (33, 50),
      (_, 50, _) => (51, 80),
      (_, _, 61) => (41, 60),
      (_, _, 41) => (1, 40),
      (_, 80, _) => (81, 80),
      _ => (61, 80),
    };
    return ChatMessagesPage(
      items: [
        for (int id = first; id <= last; id++)
          ChatMessage(
            id: id,
            floor: id,
            groupId: groupId,
            body: id == 80
                ? '[quote="群友, msg:11"]\n被引用的正文\n[/quote]\n消息 80'
                : id % 4 == 0 && id < 79
                ? '消息 $id\n${'很长的内容\n' * 6}'
                : '消息 $id',
            createdAt: DateTime.utc(2026, 12, 3),
            sender: _sender,
            replyTo: id == 80
                ? const ChatReplyPreview(
                    id: 11,
                    username: 'sender',
                    name: '群友',
                    text: '较早的消息',
                  )
                : null,
          ),
      ],
      total: 80,
      lastRead: 11,
      more: after != null ? last < 80 : first > 1,
      moreAfter: around != null && last < 80,
    );
  }
}

class _LiveChatApi extends _ChatApi {
  final updates = StreamController<ChatRealtimeUpdate>();
  final afterRequests = <int>[];
  final subscriptions = <ChatRealtimeCursor>[];

  @override
  Future<ChatGroupListing> getChatGroups() async =>
      const ChatGroupListing([ChatGroup(id: 1, name: '测试群')]);

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    if (after != null) afterRequests.add(after);
    return ChatMessagesPage(
      items: after == 101 ? [_message(102)] : [],
      lastRead: 0,
      realtimeCursor: (cursor: 50, generation: 'current'),
    );
  }

  @override
  Stream<ChatRealtimeUpdate> watchGroupRealtime(
    int groupId,
    ChatRealtimeCursor position,
  ) {
    subscriptions.add(position);
    return updates.stream;
  }
}

class _AwayChatApi extends _ChatApi {
  _AwayChatApi(this.start);
  final DateTime start;
  final readAcknowledgement = Completer<void>();
  bool arrived = false;

  @override
  Future<void> markGroupRead(
    int groupId,
    int messageId, {
    int? readerId,
  }) async {
    await readAcknowledgement.future;
    await super.markGroupRead(groupId, messageId, readerId: readerId);
  }

  @override
  Future<ChatGroupListing> getChatGroups() async => const ChatGroupListing([
    ChatGroup(id: 1, name: '测试群', latestId: 102, lastRead: 101, unread: 1),
  ]);
  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    const reply = ChatReplyPreview(
      id: 101,
      username: 'me',
      name: '我',
      text: '旧消息',
    );
    final initial = [
      for (final id in [101, 102])
        _message(id)
            .copyWith(createdAt: start.subtract(const Duration(minutes: 1))),
    ];
    final incoming = [
      if (arrived) ...[
        _message(103).copyWith(
          body: '@me 离开时的提及',
          createdAt: start.add(const Duration(seconds: 5)),
        ),
        _message(104).copyWith(
          body: '离开时的回复',
          replyTo: reply,
          createdAt: start.add(const Duration(seconds: 8)),
        ),
        _message(105).copyWith(
          body: '离开时的图片',
          imageUrl: '/example.png',
          createdAt: start.add(const Duration(seconds: 40)),
        ),
      ],
    ];
    return ChatMessagesPage(
      items: before != null
          ? []
          : after != null
          ? incoming.where((m) => m.id > after).toList()
          : initial,
      lastRead: 101,
      total: initial.length + incoming.length,
    );
  }
}

class _ChatMediaApi extends _ChatApi {
  final settingsCalls = <(String, int, bool)>[];

  @override
  Future<void> toggleGroupPin(int groupId, bool pinned) async {
    settingsCalls.add(('pin', groupId, pinned));
  }

  @override
  Future<void> toggleGroupMute(int groupId, bool muted) async {
    settingsCalls.add(('mute', groupId, muted));
  }

  @override
  Future<ChatGroupListing> getChatGroups() async =>
      const ChatGroupListing([ChatGroup(id: 1, name: '测试群')]);

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => ChatMessagesPage(
    items: [
      _message(101).copyWith(body: '', imageUrl: '/img/first.png'),
      _message(102).copyWith(body: '图片说明', imageUrl: '/img/second.png'),
    ],
    lastRead: 102,
  );
}

class _DuelApi extends _ChatMediaApi {
  bool spectator = false;
  static const id = '0123456789abcdef0123456789abcdef';
  final commands = <Map<String, dynamic>>[];

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => ChatMessagesPage(
    items: [
      _message(101).copyWith(
        systemKind: 'duel_open',
        systemRef: '$id:1234',
        body: '群友邀请你来玩三人斗D主',
      ),
    ],
    lastRead: 101,
  );

  @override
  Future<void> sendDuelCommand(
    int groupId,
    String tableId,
    Map<String, dynamic> body,
  ) async {
    expect(tableId, id);
    commands.add(body);
    if (spectator) {
      throw const JinhuanApiException(message: '已经开打了', statusCode: 409);
    }
  }

  @override
  Future<Map<String, dynamic>> watchDuel(
    int groupId, {
    String? tableId,
    required int revision,
    required CancelToken cancelToken,
    String? epoch,
    int? after,
  }) async {
    if (revision > 0) return Completer<Map<String, dynamic>>().future;
    final players = [
      for (final name in ['我', '小鱼', '山风'])
        {
          'name': name,
          'role': '武将',
          'hp': 3,
          'maxHp': 4,
          'identity': name == '我' ? '地主' : '农民',
          'hand': name == '我'
              ? [
                  {'name': 'sha', 'suit': 'heart', 'rank': 2, 'no': 7},
                ]
              : 3,
        },
    ];
    return {
      'rev': 1,
      'state': 'playing',
      'seat': spectator ? -1 : 0,
      'seats': players,
      'game': {
        'players': players,
        'turn': 1,
        'round': 1,
        'phase': 'play',
        'pending': spectator
            ? null
            : {'kind': 'play', 'id': 43, 'label': '轮到你了', 'skip': '结束回合'},
        'table': [
          {
            'by': 1,
            'card': {'name': 'shan', 'rank': 9, 'suit': 'club'},
          },
        ],
      },
    };
  }
}

class _GroupSettingsApi extends _ChatMediaApi {
  _GroupSettingsApi({
    this.admin = false,
    this.anonymous = false,
    this.failPin = false,
    this.pinGate,
    this.manageFixture = false,
  });
  final bool admin;
  final bool anonymous;
  final bool failPin;
  final Completer<void>? pinGate;
  final bool manageFixture;
  bool targetRemoved = false;
  bool callbackRegistered = false;
  bool rolePending = false;
  bool roleTaken = false;
  bool themeUnlocked = false;
  final writes = <Object>[];
  final queries = <(int, bool, int, String)>[];
  final edits = <(String, int, String)>[];

  @override
  Future<ChatGroupListing> getChatGroups() async => ChatGroupListing([
    ChatGroup(
      id: 1,
      name: '测试群',
      isAnonymous: anonymous,
      notice: '测试公告',
      ownerControls: manageFixture,
    ),
  ], canManage: admin);

  @override
  Future<void> toggleGroupPin(int groupId, bool pinned) async {
    if (pinGate case final gate?) await gate.future;
    if (failPin) throw const JinhuanApiException(message: '置顶被拒绝');
    await super.toggleGroupPin(groupId, pinned);
  }

  @override
  Future<Map<String, dynamic>> getChatGroupMembers(
    int groupId, {
    bool manage = false,
    int page = 0,
    String query = '',
    String sort = 'online',
  }) async {
    queries.add((groupId, manage, page, query));
    return {
      'total': manageFixture && !targetRemoved ? 4 : 1,
      'online': 1,
      'members': [
        {'id': 4, 'name': '成员样例', 'username': 'member', 'role': 'gadmin'},
        if (manageFixture) ...[
          {'id': 3, 'name': '当前账号', 'username': 'me'},
          {'id': 5, 'name': '站点管理', 'username': 'root', 'is_admin': true},
          if (!targetRemoved) {'id': 6, 'name': '普通鱼友', 'username': 'fish'},
        ],
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> getChatGroupBots(int groupId) async => {
    'bots': [
      if (callbackRegistered)
        {
          'id': 7,
          'name': '值班回调',
          'own': true,
          'enabled': true,
          'callback_url': 'https://hooks.invalid/chat',
          'maintainer': 'me',
          'active_owner': true,
        },
    ],
    'identity': {'username': 'groupbot'},
  };

  @override
  Future<Map<String, dynamic>> getChatGroupOutsiders(
    int groupId, {
    required String kind,
    int? before,
  }) async => {
    'users': [
      {'id': 7, 'name': '申请样例', 'username': 'applicant', 'req': 0},
    ],
  };

  @override
  Future<Map<String, dynamic>> getChatGroupAnonymousIdentity(
    int groupId,
  ) async => {
    'enabled': true,
    'identity': {'name': roleTaken ? '抽到的角色' : '角色样例', 'series_name': '系列'},
    'free_left': rolePending || roleTaken ? 0 : 1,
    'draw_cost': 100000,
    'theme_cost': 10000,
    'seize_cost': 520000,
    'pool': 12,
    'balance': 900000,
    if (manageFixture)
      'themes': [
        {'id': 'ocean', 'name': '海洋', 'count': 3, 'unlocked': themeUnlocked},
      ],
    if (rolePending) 'pending': {'name': '抽到的角色', 'series_name': '系列'},
  };

  @override
  Future<List<JinhuanUser>> searchChatUsers(String query) async => [
    const JinhuanUser(id: 8, username: 'invitee', name: '可邀请的鱼友'),
  ];

  @override
  Future<Map<String, dynamic>> inviteChatGroupMembers(
    int groupId,
    Iterable<String> usernames,
  ) async {
    writes.add(('invite', groupId, usernames.join(',')));
    return {'added': 1, 'missing': []};
  }

  @override
  Future<void> removeChatGroupMember(int groupId, int userId) async {
    writes.add(('remove', groupId, userId));
    targetRemoved = true;
  }

  @override
  Future<void> setChatGroupApplyOpen(int groupId, bool open) async =>
      writes.add(('apply', groupId, open));

  @override
  Future<Map<String, dynamic>> uploadMedia({
    required List<int> bytes,
    required String filename,
    String targetFor = 'meme',
    String? nonce,
  }) async {
    expect(nonce, matches(RegExp(r'^[0-9a-f-]{36}$')));
    writes.add(('upload', filename, targetFor));
    return {'key': 'avatar-receipt'};
  }

  @override
  Future<String?> setChatGroupAvatar(int groupId, String? uploadKey) async {
    writes.add(('avatar', groupId, uploadKey));
    return uploadKey == null ? null : '/asset/new-avatar.gif';
  }

  @override
  Future<Map<String, dynamic>> saveChatGroupBot(
    int groupId, {
    String? botId,
    required String name,
    required String callback,
    required Map<String, String> descriptions,
    required bool galleryAccess,
    required String chatName,
  }) async {
    callbackRegistered = true;
    writes.add(('register', groupId, name, callback, descriptions['status']));
    return {'push_token': '测试推送凭证', 'signing_secret': '测试签名密钥'};
  }

  @override
  Future<Map<String, dynamic>> rotateChatGroupBot(
    int groupId,
    String botId,
  ) async {
    writes.add(('rotate', groupId, botId));
    return {'push_token': '新推送凭证', 'signing_secret': '新签名密钥'};
  }

  @override
  Future<Map<String, dynamic>> unlockChatAnonymousTheme(
    int groupId,
    Object series,
  ) async {
    writes.add(('unlock', groupId, series));
    themeUnlocked = true;
    return getChatGroupAnonymousIdentity(groupId);
  }

  @override
  Future<Map<String, dynamic>> drawChatAnonymousRole(
    int groupId, {
    Object? series,
  }) async {
    writes.add(('draw', groupId, series));
    rolePending = true;
    return getChatGroupAnonymousIdentity(groupId);
  }

  @override
  Future<Map<String, dynamic>> claimChatAnonymousRole(
    int groupId,
    String action,
  ) async {
    writes.add(('claim', groupId, action));
    roleTaken = action == 'take';
    rolePending = false;
    return getChatGroupAnonymousIdentity(groupId);
  }

  @override
  Future<void> renameChatGroup(int groupId, String name) async {
    edits.add(('name', groupId, name));
  }
}

class _JoinApi extends _ChatApi {
  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => ChatMessagesPage(
    items: [
      _message(101).copyWith(systemKind: 'join', body: '加入了群聊'),
      _message(102).copyWith(
        sender: JinhuanUser.fromJson({
          'id': 4,
          'name': '群友',
          'abyss_identity': '魅魔',
          'abyss_visits': 17,
        }),
      ),
    ],
  );
}

class _AbyssApi extends _ChatApi {
  bool joined = false;
  int requests = 0;
  @override
  Future<ChatGroupListing> getChatGroups() async => ChatGroupListing.fromJson({
    (joined ? 'groups' : 'gone'): [
      {
        'id': 1,
        'name': '地狱修罗',
        'abyss': {'visits': 5, 'day': 20},
      },
      if (!joined) {'id': 3, 'name': '其他已退群'},
    ],
  });
  @override
  Future<Map<String, dynamic>> getAbyssStatus() async => {
    'id': 1,
    'login_days': 15,
    'messages': 252,
    'open': true,
    'joined': joined,
  };
  @override
  Future<Map<String, dynamic>> joinAbyss(int groupId) async {
    requests++;
    joined = true;
    return {'joined': true};
  }
}

class _ChatStickerApi extends _ChatMediaApi {
  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => ChatMessagesPage(
    items: [
      _message(101).copyWith(body: '[muscle:smile] [muscle:lol]', mine: true),
      _message(102).copyWith(body: '就是这样 [muscle:smile]'),
    ],
    lastRead: 102,
  );
}

class _ConsecutiveMessagesApi extends _ChatMediaApi {
  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    final start = DateTime.utc(2026, 12, 3, 15, 48);
    return ChatMessagesPage(
      items: [
        for (final (index, offset) in [
          0,
          1,
          6,
          7,
          10,
          1440,
          1441,
          1442,
        ].indexed)
          _message(101 + index).copyWith(
            createdAt: start.add(Duration(minutes: offset)),
            sender: index == 6
                ? const JinhuanUser(id: 5, username: 'other', name: '另一位群友')
                : _sender,
            replyTo: index == 3
                ? const ChatReplyPreview(
                    id: 101,
                    username: 'sender',
                    name: '群友',
                    text: '被回复的消息',
                  )
                : null,
          ),
      ],
      lastRead: 108,
    );
  }
}

class _InboxChatApi extends _ChatApi {
  final updates = StreamController<List<ChatGroup>>();
  final initialGroups = Completer<List<ChatGroup>>();
  int groupRequests = 0;

  @override
  Future<ChatGroupListing> getChatGroups() {
    groupRequests++;
    if (groupRequests == 1) {
      return initialGroups.future.then(ChatGroupListing.new);
    }
    return Future.value(
      const ChatGroupListing([
        ChatGroup(
          id: 1,
          name: '测试群',
          latestId: 102,
          latestText: '补到的新消息',
          lastRead: 101,
          unread: 1,
        ),
      ]),
    );
  }

  @override
  Stream<ChatGroupListing> watchGroupsRealtime({required int userId}) =>
      updates.stream.map(ChatGroupListing.new);

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => ChatMessagesPage(items: [_message(101)], lastRead: 100);
}

class _DecoratedChatApi extends _ChatApi {
  _DecoratedChatApi({this.decorated = false, this.sender});

  final bool decorated;
  final JinhuanUser? sender;
  final stylesheet = Completer<String>();
  int styleRequests = 0;

  @override
  Future<ChatGroupListing> getChatGroups() async => const ChatGroupListing([
    ChatGroup(id: 1, name: '测试群', isAnonymous: true, latestId: 102),
  ]);

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async {
    if (after != null || before != null) {
      return const ChatMessagesPage(items: []);
    }
    return ChatMessagesPage(
      items: [
        _message(101).copyWith(
          sender:
              sender ??
              JinhuanUser.fromJson({
                'id': 4,
                'username': 'private-name',
                'name': '群友',
                'anon': {'name': '匿名鱼友'},
                if (decorated)
                  'deco': {
                    'community': {'bubble': 'first-frame'},
                  },
              }),
        ),
        if (!decorated)
          ChatMessage.fromJson({
            'id': 102,
            'group_id': 1,
            'floor': 2,
            'system_kind': 'rank_award',
            'system_ref': 'rank:daily:2026-12-03',
            'created_at': 1796256000,
            'body':
                '每日榜单 · 2026-12-03\n日榜\n发言｜①鱼友 43条\n'
                '早安｜①鱼友 08:13\n晚安｜①鱼友 01:17\n'
                '总榜\n发言｜①鱼友 128条\n称号\n鱼友获得新称号',
          }),
      ],
      lastRead: 102,
    );
  }

  @override
  Future<({String source, List<CommunitySkinItem> skins})>
  getCommunitySkinsCatalog() async => (
    source: 'test-source',
    skins: [
      CommunitySkinItem.fromJson({
        'id': 'first-frame',
        'name': '测试套装',
        'components': {
          'bubble': {'type': 'text/css', 'sha256': 'a' * 64},
        },
      }),
    ],
  );

  @override
  Future<String> getCommunitySkinCss(String id, String kind, String hash) {
    styleRequests++;
    return stylesheet.future;
  }
}

const _drawShare =
    '[draw-card:v1:0123456789abcdef:UR:jinhuan:98]\n'
    '星河旅人 · 群聊传说\n尽欢群像 · 当代\n[UR]星光天赋\n今天的幸运卡';
const _drawData = <String, dynamic>{
  'id': '0123456789abcdef',
  'rarity': 'UR',
  'name': '星河旅人',
  'theme_name': '尽欢群像',
  'score': 98,
  'era': '当代',
};

class _DrawShareApi extends _ChatApi {
  int cardReads = 0;
  bool failCard = false;

  @override
  Future<ChatGroupListing> getChatGroups() async => const ChatGroupListing([
    ChatGroup(id: 1, name: '测试群', latestId: 101, lastRead: 101),
  ]);

  @override
  Future<List<DmThread>> getDmThreads() async => [
    DmThread(id: 1, peer: _sender, lastAt: DateTime.utc(2026, 12, 4)),
  ];

  @override
  Future<ChatMessagesPage> getGroupMessagesPage(
    int groupId, {
    int? after,
    int? before,
    int? around,
    int? since,
    bool includeTotal = true,
  }) async => ChatMessagesPage(
    items: [
      ChatMessage(
        id: 101,
        floor: 1,
        groupId: 1,
        sender: _sender,
        body:
            '[quote="群友, msg:100"]\n被引用的正文\n[/quote]\n${_drawShare.replaceAll('\n', '\r\n')}',
        createdAt: DateTime.utc(2026, 12, 4),
      ),
    ],
    lastRead: 101,
  );

  @override
  Future<List<DmMessage>> getDmMessages(
    int threadId, {
    int? after,
    int? since,
  }) async => [
    DmMessage(
      id: 101,
      threadId: 1,
      senderId: _sender.id,
      senderName: _sender.name,
      body: _drawShare.replaceAll('\n', '\r\n'),
      replyToText: _drawShare,
      createdAt: DateTime.utc(2026, 12, 4),
    ),
  ];

  @override
  Future<void> markDmRead(int threadId, int messageId) async {}

  @override
  Future<Map<String, dynamic>> getDrawCard(String id) async {
    cardReads++;
    if (failCard) {
      throw const JinhuanApiException(message: '卡面加载失败', statusCode: 503);
    }
    return {'card': _drawData, 'holder': null};
  }

  @override
  Future<Map<String, dynamic>> getDrawCatalog() async => {'stat_names': []};
}

ChatMessage _message(int id) => ChatMessage(
  id: id,
  floor: id - 100,
  groupId: 1,
  body: '实时消息 $id',
  createdAt: DateTime.utc(2026, 12, 3),
  sender: _sender,
);

Future<ProviderContainer> _pumpRoom(
  WidgetTester tester,
  _ChatApi api, {
  bool settle = true,
  GlobalKey? capture,
  DateTime Function()? clock,
  Future<XFile?> Function()? picker,
}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer(
    overrides: [
      sessionProvider.overrideWith(_Session.new),
      jinhuanApiClientProvider.overrideWithValue(api),
      if (clock != null) chatAwayClockProvider.overrideWithValue(clock),
      if (picker != null)
        chatGroupImagePickerProvider.overrideWithValue(picker),
    ],
  );
  addTearDown(container.dispose);
  container.read(chatProvider);
  await tester.pump();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: JinhuanTheme.light,
        home: capture == null
            ? const ChatRoomScreen(groupId: 1)
            : RepaintBoundary(
                key: capture,
                child: const ChatRoomScreen(groupId: 1),
              ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return container;
}

void main() {
  test('draw shares accept web and Windows line endings without accepting malformed headers', () {
    expect(ChatDrawShare.parse(_drawShare)?.rarity, 'UR');
    expect(
      ChatDrawShare.parse(_drawShare.replaceAll('\n', '\r\n'))?.note,
      '今天的幸运卡',
    );
    expect(
      ChatDrawShare.parse(_drawShare.replaceFirst(':98]', ':101]')),
      isNull,
    );
    expect(
      ChatDrawShare.parse(_drawShare.replaceFirst(':UR:', ':XR:')),
      isNull,
    );
    expect(
      ChatDrawShare.parse(
        _drawShare.replaceFirst('0123456789abcdef', '../bad'),
      ),
      isNull,
    );
    expect(ChatFormatters.messagePreview(_drawShare), '[抽一下卡牌] 星河旅人 · 群聊传说');
    expect(ChatFormatters.messagePreview('普通消息\n第二行'), '普通消息 第二行');
  });

  testWidgets(
    'group draw shares show the real card and retain the quoted text',
    (tester) async {
      final api = _DrawShareApi();
      final container = await _pumpRoom(tester, api);
      expect(find.byType(ChatDrawCard), findsOneWidget);
      expect(find.byType(DrawCardFace), findsOneWidget);
      expect(find.textContaining('[draw-card:v1:'), findsNothing);
      expect(find.textContaining('被引用的正文'), findsOneWidget);
      expect(api.cardReads, 1);
      await tester.tap(find.byType(DrawCardFace));
      await tester.pumpAndSettle();
      expect(find.text('卡牌详情'), findsOneWidget);
      expect(
        ModalRoute.of(tester.element(find.text('卡牌详情'))),
        isA<PageRoute<void>>(),
      );
      expect(api.cardReads, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'private messages render draw shares and summarize their replies',
    (tester) async {
      final api = _DrawShareApi();
      final container = await _pumpRoom(tester, api);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: JinhuanTheme.light,
            home: const DmRoomScreen(threadId: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ChatDrawCard), findsOneWidget);
      expect(find.byType(DrawCardFace), findsOneWidget);
      expect(find.textContaining('[draw-card:v1:'), findsNothing);
      expect(find.text('[抽一下卡牌] 星河旅人 · 群聊传说'), findsOneWidget);
      await tester.ensureVisible(find.text('查看卡面'));
      await tester.tap(find.text('查看卡面'));
      await tester.pumpAndSettle();
      expect(find.text('卡牌详情'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'failed shared card art keeps the share readable and retries in place',
    (tester) async {
      final api = _DrawShareApi()..failCard = true;
      final container = await _pumpRoom(tester, api);
      expect(find.text('卡面未加载\n点击重试'), findsOneWidget);
      expect(find.text('星河旅人 · 群聊传说'), findsOneWidget);
      final before = tester.getSize(find.byType(ChatDrawCard));
      api.failCard = false;
      await tester.tap(find.text('卡面未加载\n点击重试'));
      await tester.pumpAndSettle();
      expect(find.byType(DrawCardFace), findsOneWidget);
      expect(tester.getSize(find.byType(ChatDrawCard)), before);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('groups adjacent messages from the same sender across days', (
    tester,
  ) async {
    final container = await _pumpRoom(tester, _ConsecutiveMessagesApi());
    for (var id = 101; id <= 108; id++) {
      final avatars = find.descendant(
        of: find.byKey(ValueKey(id)),
        matching: find.byWidgetPredicate(
          (widget) => widget is JinhuanAvatar && widget.size == 36,
        ),
      );
      expect(avatars, id >= 102 && id <= 106 ? findsNothing : findsOneWidget);
    }
    expect(find.text('被回复的消息'), findsOneWidget);
    final first = tester.getTopLeft(find.text('实时消息 101'));
    final next = tester.getTopLeft(find.text('实时消息 102'));
    final last = tester.getTopLeft(find.text('实时消息 106'));
    final newGroup = tester.getTopLeft(find.text('实时消息 107'));
    expect(next.dx, closeTo(first.dx, 1));
    expect(next.dy - first.dy, lessThan(newGroup.dy - last.dy));
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('mounts the chat row with its equipped stylesheet', (
    tester,
  ) async {
    final api = _DecoratedChatApi(decorated: true);
    final container = await _pumpRoom(tester, api, settle: false);
    await tester.pump();
    await tester.pump();
    expect(api.styleRequests, 1);
    expect(find.byKey(const ValueKey(101)).hitTestable(), findsNothing);

    api.stylesheet.complete(
      '.cskin-bubble-first-frame { padding: 12px; background: #ffffff; }',
    );
    await tester.pumpAndSettle();
    final bubble = find.byType(ChatSkinSurface);
    expect(bubble.hitTestable(), findsOneWidget);
    expect(tester.widget<ChatSkinSurface>(bubble).style, isNotNull);
    expect(find.byType(BubbleSkinBox), findsNothing);
    expect(api.styleRequests, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('long pressing a chat avatar mentions its public identity', (
    tester,
  ) async {
    final container = await _pumpRoom(tester, _DecoratedChatApi());
    final avatar = find.descendant(
      of: find.byKey(const ValueKey(101)),
      matching: find.byType(JinhuanAvatar),
    );
    final composer = find
        .descendant(
          of: find.byWidgetPredicate(
            (widget) =>
                widget is TextField && widget.decoration?.hintText == '匿名聊点什么…',
          ),
          matching: find.byType(EditableText),
        )
        .hitTestable();
    await tester.enterText(composer, '你好');
    await tester.longPress(avatar);
    await tester.pumpAndSettle();
    final input = tester.widget<EditableText>(composer);
    expect(input.controller.text, '你好 @匿名鱼友 ');
    expect(input.focusNode.hasFocus, isTrue);

    await tester.longPress(avatar);
    await tester.pumpAndSettle();
    expect(input.controller.text, '你好 @匿名鱼友 ');
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets(
    'wraps the timestamp after the chat identity on a narrow screen',
    (tester) async {
      const name = '超时空蚂蚁四川网板里的群友昵称很长';
      final api = _DecoratedChatApi(
        sender: const JinhuanUser(
          id: 4,
          username: 'sender',
          name: name,
          deco: UserDeco(officialTitle: 'gentleman'),
        ),
      );
      final container = await _pumpRoom(tester, api);
      final namePosition = tester.getCenter(find.text(name));
      final titlePosition = tester.getCenter(find.text('正人君子'));
      expect(find.textContaining('#1 ·'), findsNothing);
      final timePosition = tester.getCenter(
        find.text(ChatFormatters.formatClock(_message(101).createdAt)),
      );
      expect(titlePosition.dy, closeTo(namePosition.dy, 1));
      expect(timePosition.dy, closeTo(titlePosition.dy, 1));
      expect(timePosition.dx, greaterThan(titlePosition.dx));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('daily rank announcements have collapsible totals and titles', (
    tester,
  ) async {
    final container = await _pumpRoom(tester, _DecoratedChatApi());
    expect(find.byType(ChatDailyRankCard), findsOneWidget);
    expect(find.text('每日榜单 · 2026-12-03'), findsOneWidget);
    expect(find.text('各榜前三 · 水群统计至次日 04:00'), findsOneWidget);
    expect(find.text('①鱼友 43条'), findsOneWidget);
    expect(find.text('①鱼友 128条'), findsNothing);
    expect(find.text('鱼友获得新称号'), findsNothing);

    await tester.tap(find.text('查看总榜前三'));
    await tester.pumpAndSettle();
    expect(find.text('①鱼友 128条'), findsOneWidget);
    await tester.tap(find.text('查看称号与升级'));
    await tester.pumpAndSettle();
    expect(find.text('鱼友获得新称号'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets(
    'keeps the same chat background when scrolling away from latest',
    (tester) async {
      final capture = GlobalKey();
      final container = await _pumpRoom(tester, _ChatApi(), capture: capture);
      final latest = find.textContaining('回到最新');
      expect(latest, findsOneWidget);
      await tester.tap(latest);
      await tester.pumpAndSettle();
      expect(latest, findsNothing);

      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final list = find.byType(CustomScrollView);
      final viewport = tester.getRect(list);
      final sample = boundary.globalToLocal(
        Offset(viewport.right - 3, viewport.center.dy),
      );
      Future<int?> background() => tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final pixels = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return pixels!.getUint32(
            (sample.dy.floor() * image.width + sample.dx.floor()) * 4,
          );
        } finally {
          image.dispose();
        }
      });
      final bg = JinhuanPalette.light.bg.toARGB32();
      final rgba = ((bg & 0xffffff) << 8) | (bg >> 24);
      expect(await background(), rgba);

      await tester.drag(list, const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(latest, findsOneWidget);
      expect(await background(), rgba);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'duel invitation seats the player and submits the selected card and target',
    (tester) async {
      final api = _DuelApi();
      final container = await _pumpRoom(tester, api);
      await tester.tap(find.text('加入牌局'));
      await tester.pumpAndSettle();
      expect(api.commands.single, {'do': 'sit'});
      expect(find.text('轮到你了'), findsOneWidget);
      expect(find.text('闪'), findsOneWidget);
      await tester.tap(find.text('杀'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('小鱼').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('出牌'));
      await tester.tap(find.text('出牌'));
      await tester.pumpAndSettle();
      expect(api.commands.last, {
        'do': 'act',
        'move': {'id': 43, 'card': 7, 'name': 'sha', 'target': 1},
      });
      await tester.binding.setSurfaceSize(const Size(830, 710));
      await tester.pumpAndSettle();
      expect(find.text('聊天和记录'), findsOneWidget);
      await tester.binding.setSurfaceSize(const Size(740, 340));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('an in-progress invitation falls back to spectating', (
    tester,
  ) async {
    final api = _DuelApi()..spectator = true;
    final container = await _pumpRoom(tester, api);
    await tester.tap(find.text('加入牌局'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 轮 · 旁观'), findsOneWidget);
    expect(find.text('小鱼 的回合'), findsOneWidget);
    expect(find.text('杀'), findsNothing);
    expect(find.text('结束回合'), findsNothing);
    await tester.tap(find.text('聊天'));
    await tester.pumpAndSettle();
    expect(find.text('聊天和记录'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('shows photos outside bubbles and swipes across messages', (
    tester,
  ) async {
    final container = await _pumpRoom(tester, _ChatMediaApi());
    for (final name in ['first', 'second']) {
      final key = ExtendedImage.network(
        'https://52dmeme.com/img/$name.png',
        cache: false,
      ).image;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(Colors.blue, ui.BlendMode.src);
      final image = recorder.endRecording().toImageSync(120, 90);
      imageCache.putIfAbsent(
        key,
        () =>
            OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image))),
      );
      addTearDown(() => imageCache.evict(key));
    }
    final first = find.byKey(
      const ValueKey<(int, int, String?, String?)>((
        101,
        0,
        '/img/first.png',
        null,
      )),
    );
    final second = find.byKey(
      const ValueKey<(int, int, String?, String?)>((
        102,
        0,
        '/img/second.png',
        null,
      )),
    );
    expect(first.hitTestable(), findsOneWidget);
    expect(second.hitTestable(), findsOneWidget);
    expect(find.byType(BubbleSkinBox), findsOneWidget);
    expect(
      find.ancestor(of: second, matching: find.byType(BubbleSkinBox)),
      findsNothing,
    );

    final composer = find.byType(TextField);
    await tester.enterText(composer, '保留的草稿');
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.byType(ExtendedImageGesture), findsWidgets);
    expect(find.text('保存'), findsNothing);
    expect(find.text('在浏览器打开'), findsNothing);
    expect(find.text('倍速'), findsNothing);
    await tester.longPress(find.byType(ExtendedImageGesturePageView));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    expect(find.text('在浏览器打开'), findsOneWidget);
    expect(find.text('播放倍速'), findsNothing);
    await tester.tapAt(const Offset(10, 100));
    await tester.pumpAndSettle();
    await tester.timedDrag(
      find.byType(ExtendedImageGesturePageView),
      const Offset(0, 350),
      const Duration(milliseconds: 350),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ExtendedImageGesturePageView), findsNothing);
    expect(tester.widget<TextField>(composer).focusNode!.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.text('保留的草稿'), findsOneWidget);
    await tester.tap(composer);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.drag(
      find.byType(ExtendedImageGesturePageView),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.drag(
      find.byType(ExtendedImageGesturePageView),
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tapAt(
      tester.getCenter(find.byType(ExtendedImageGesturePageView)),
    );
    // Loaded photos defer a single tap until the double-tap window closes.
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pumpAndSettle();
    expect(first.hitTestable(), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets(
    'join messages include the public name and abyss levels stay visible',
    (tester) async {
      final container = await _pumpRoom(tester, _JoinApi());
      expect(find.text('群友 加入了群聊'), findsOneWidget);
      expect(find.text('魅魔'), findsOneWidget);
      expect(find.text('Lv.17'), findsOneWidget);
      expect(find.textContaining('#1'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('abyss is a group entry with a daily membership gate', (
    tester,
  ) async {
    final api = _AbyssApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Session.new),
          jinhuanApiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          theme: JinhuanTheme.light,
          home: const ChatHubScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('其他已退群'), findsNothing);
    expect(find.text('地狱修罗'), findsOneWidget);
    await tester.tap(find.text('基础 3 级 · 每日重开'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatRoomScreen), findsNothing);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('加入今天的地狱修罗'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatRoomScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('地狱修罗'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatRoomScreen), findsOneWidget);
    expect(api.requests, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows standalone stickers without a chat bubble', (
    tester,
  ) async {
    final container = await _pumpRoom(tester, _ChatStickerApi());
    final standalone = find.byWidgetPredicate(
      (widget) => widget is JinhuanEmojiGlyph && widget.size == 64,
    );
    final inline = find.byWidgetPredicate(
      (widget) =>
          widget is JinhuanEmojiGlyph &&
          widget.emojiKey == 'muscle:smile' &&
          widget.size == 24,
    );
    expect(standalone.hitTestable(), findsNWidgets(2));
    expect(inline.hitTestable(), findsOneWidget);
    expect(
      find.ancestor(of: standalone, matching: find.byType(BubbleSkinBox)),
      findsNothing,
    );
    expect(
      find.ancestor(of: inline, matching: find.byType(BubbleSkinBox)),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('group settings match the web for an ordinary member', (
    tester,
  ) async {
    final api = _GroupSettingsApi();
    final container = await _pumpRoom(tester, api);
    try {
      expect(find.byTooltip('群管理'), findsNothing);
      expect(find.byTooltip('发红包'), findsNothing);
      expect(find.text('聊点什么…'), findsOneWidget);
      await tester.tap(find.byTooltip('更多功能'));
      await tester.pumpAndSettle();
      for (final label in ['发红包', '群红包袋', '斗D主', '发送图片']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('消息收藏'), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.getTopLeft(find.text('发送图片')).dy,
        greaterThan(tester.getBottomLeft(find.byTooltip('更多功能')).dy),
      );
      await tester.tap(find.byTooltip('更多功能'));
      await tester.pumpAndSettle();
      expect(find.text('发送图片'), findsNothing);
      await tester.tap(find.byTooltip('更多功能'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('发红包'), findsNothing);
      expect(find.byTooltip('表情贴纸'), findsOneWidget);
      await tester.tap(find.byTooltip('群设置'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '我的偏好'))
            .selected,
        isTrue,
      );
      expect(api.queries, isEmpty);
      expect(find.text('群成员'), findsOneWidget);
      expect(find.text('群资料'), findsOneWidget);
      expect(find.text('群机器人'), findsOneWidget);
      expect(find.text('水群榜'), findsOneWidget);
      expect(find.text('退出与管理'), findsOneWidget);
      expect(find.text('移出与申请'), findsNothing);
      expect(find.text('匿名身份'), findsNothing);
      expect(find.text('提醒我还有红包'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ChatGroupSettingsSheet),
          matching: find.text('群红包袋'),
        ),
        findsNothing,
      );
      await tester.tap(find.text('置顶此群'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('消息免打扰'));
      await tester.pumpAndSettle();
      expect(api.settingsCalls, [('pin', 1, true), ('mute', 1, true)]);
      await tester.tap(find.text('提醒我还有红包'));
      await tester.pumpAndSettle();
      expect(
        container
            .read(chatReadingPreferencesProvider)
            .requireValue
            .packetReminder(1),
        isFalse,
      );
      container.invalidate(chatReadingPreferencesProvider);
      await tester.pumpAndSettle();
      expect(
        container
            .read(chatReadingPreferencesProvider)
            .requireValue
            .packetReminder(1),
        isFalse,
      );
      expect(
        container
            .read(chatReadingPreferencesProvider)
            .requireValue
            .packetReminder(2),
        isTrue,
      );

      await tester.tap(find.text('群成员'));
      await tester.pumpAndSettle();
      expect(api.queries, [(1, false, 0, '')]);
      expect(find.text('成员样例'), findsOneWidget);
      await tester.tap(find.text('群资料'));
      await tester.pumpAndSettle();
      expect(find.text('测试公告'), findsWidgets);
      expect(find.text('编辑公告'), findsNothing);
      await tester.tap(find.text('群机器人'));
      await tester.pumpAndSettle();
      expect(find.text('本群机器人 @groupbot'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    }
  });

  testWidgets('group settings gate moderation and anonymous sections', (
    tester,
  ) async {
    final api = _GroupSettingsApi(admin: true, anonymous: true);
    final container = await _pumpRoom(tester, api);
    try {
      expect(find.byTooltip('群设置'), findsNothing);
      await tester.tap(find.byTooltip('群管理'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '群成员'))
            .selected,
        isTrue,
      );
      expect(api.queries, [(1, true, 0, '')]);
      await tester.tap(find.text('移出与申请'));
      await tester.pumpAndSettle();
      expect(find.text('申请样例'), findsOneWidget);
      await tester.tap(find.text('匿名身份'));
      await tester.pumpAndSettle();
      expect(find.text('角色样例'), findsOneWidget);
      await tester.tap(find.text('群资料'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('改群名'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        '改过的群名',
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(api.edits, [('name', 1, '改过的群名')]);
      expect(find.text('改过的群名'), findsWidgets);
      expect(find.text('解散这个群'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    }
  });

  testWidgets('group settings keep server values if a write is rejected', (
    tester,
  ) async {
    final pinGate = Completer<void>();
    final container = await _pumpRoom(
      tester,
      _GroupSettingsApi(failPin: true, pinGate: pinGate),
    );
    try {
      await tester.tap(find.byTooltip('群设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('置顶此群'));
      await tester.pump();
      await tester.tapAt(const Offset(20, 5));
      await tester.pump();
      expect(find.byType(ChatGroupSettingsSheet), findsOneWidget);
      expect(container.read(chatProvider).groups.single.pinned, isFalse);

      pinGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('置顶被拒绝'), findsOneWidget);
      expect(container.read(chatProvider).groups.single.pinned, isFalse);
      await tester.tapAt(const Offset(20, 5));
      await tester.pumpAndSettle();
      expect(find.byType(ChatGroupSettingsSheet), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    }
  });

  testWidgets(
    'group settings invite and remove only eligible members, update application and avatar',
    (tester) async {
      final api = _GroupSettingsApi(admin: true, manageFixture: true);
      final container = await _pumpRoom(
        tester,
        api,
        picker: () async => XFile.fromData(
          base64Decode(
            'R0lGODlhAQABAIABAP///wAAACH5BAEKAAEALAAAAAABAAEAAAICTAEAOw==',
          ),
        ),
      );
      await tester.tap(find.byTooltip('群管理'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('当前账号 的更多操作'), findsNothing);
      expect(find.byTooltip('站点管理 的更多操作'), findsNothing);
      expect(find.byTooltip('成员样例 的更多操作'), findsNothing);
      await tester.tap(find.text('拉人进群'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '搜索昵称或用户名'), '可邀请');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.tap(find.text('可邀请的鱼友'));
      await tester.pump();
      await tester.tap(find.text('拉人进群（1）'));
      await tester.pumpAndSettle();
      expect(api.writes, [('invite', 1, 'invitee')]);
      final more = find.byTooltip('普通鱼友 的更多操作');
      await tester.scrollUntilVisible(
        more,
        160,
        scrollable: find
            .descendant(
              of: find.byType(ChatGroupSettingsSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('移出群聊'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(api.writes.length, 1);
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('移出群聊'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('移出'));
      await tester.pumpAndSettle();
      expect(api.writes.last, ('remove', 1, 6));
      expect(find.text('普通鱼友'), findsNothing);
      await tester.tap(find.text('群资料'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开放申请'));
      await tester.pumpAndSettle();
      expect(api.writes.last, ('apply', 1, true));
      expect(container.read(chatProvider).groups.single.applyOpen, isTrue);
      await tester.tap(find.text('更换群头像'));
      await tester.pumpAndSettle();
      expect(api.writes.sublist(3), [
        ('upload', 'avatar.gif', 'avatar'),
        ('avatar', 1, 'avatar-receipt'),
      ]);
      expect(
        container.read(chatProvider).groups.single.avatar,
        '/asset/new-avatar.gif',
      );
      await tester.tap(find.text('恢复默认头像'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('恢复默认'));
      await tester.pumpAndSettle();
      expect(api.writes.last, ('avatar', 1, null));
      expect(container.read(chatProvider).groups.single.avatar, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'group settings register callback and show credentials only on issue',
    (tester) async {
      final api = _GroupSettingsApi();
      final container = await _pumpRoom(tester, api);
      await tester.tap(find.byTooltip('群设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('群机器人'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('登记回调'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, '回调名称'),
        '值班回调',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'HTTPS 回调地址（可选）'),
        'https://hooks.invalid/chat',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '命令和描述，每行一条'),
        '/Status 查看状态',
      );
      await tester.tap(find.widgetWithText(FilledButton, '登记回调'));
      await tester.pumpAndSettle();
      expect(api.writes, [
        ('register', 1, '值班回调', 'https://hooks.invalid/chat', '查看状态'),
      ]);
      expect(find.text('测试推送凭证'), findsOneWidget);
      await tester.tap(find.text('关闭并清除凭证'));
      await tester.pumpAndSettle();
      expect(find.text('测试推送凭证'), findsNothing);
      await tester.tap(find.byTooltip('值班回调 的回调操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('轮换凭证'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('轮换'));
      await tester.pumpAndSettle();
      expect(api.writes.last, ('rotate', 1, '7'));
      expect(find.text('新签名密钥'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'group settings unlock, draw and claim role; paid draw requires confirmation',
    (tester) async {
      final api = _GroupSettingsApi(anonymous: true, manageFixture: true);
      final container = await _pumpRoom(tester, api);
      await tester.tap(find.byTooltip('群设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('匿名身份'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部主题（12 个角色）'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('海洋（3） · 未解锁').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('解锁主题 · 10000 D币'));
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      await tester.tap(find.text('确认解锁'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('抽一次 · 免费（剩 1 次）'));
      await tester.pumpAndSettle();
      expect(api.writes, [('unlock', 1, 'ocean'), ('draw', 1, 'ocean')]);
      expect(find.text('抽到的角色'), findsOneWidget);
      await tester.tap(find.text('继续抽 · 100000 D币'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(api.writes.length, 2);
      await tester.tap(find.text('换上'));
      await tester.pumpAndSettle();
      expect(api.writes.last, ('claim', 1, 'take'));
      expect(find.text('抽到的角色'), findsOneWidget);
      expect(find.text('换上'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'returning to room adds an away digest without moving the unread divider',
    (tester) async {
      var now = DateTime.utc(2026, 12, 3, 12);
      final api = _AwayChatApi(now);
      addTearDown(api.readAcknowledgement.complete);
      final container = await _pumpRoom(tester, api, clock: () => now);
      final oldDivider = find.text('以下是新消息（1 条未读）');
      expect(oldDivider, findsOneWidget);
      final oldRow = find.ancestor(
        of: oldDivider,
        matching: find.byKey(const ValueKey(102)),
      );
      expect(oldRow, findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      now = now.add(const Duration(minutes: 2));
      api.arrived = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(oldRow, findsOneWidget);
      expect(
        find.text('离开 2 分钟 · 3 条 · 1 人说话 · 1 张图 · @你 1 次 · 回复你 1 次'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('速览'));
      await tester.tap(find.text('速览'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('回复我 1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('离开时的回复').hitTestable(), findsOneWidget);
      expect(find.textContaining('离开时的提及').hitTestable(), findsNothing);
      await tester.tap(find.byTooltip('关闭速览'));
      await tester.pumpAndSettle();
      expect(oldRow, findsOneWidget);
      expect(find.text('速览'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'keeps the visible row in place when older pages are added',
    (tester) async {
      final api = _ChatApi();
      final container = await _pumpRoom(tester, api);
      await tester.tap(find.textContaining('回到最新'));
      await tester.pumpAndSettle();
      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;

      for (final (currentFirst, nextFirst) in [(61, 41), (41, 1)]) {
        final page = Completer<void>();
        api.olderPageGates[currentFirst] = page;
        scroll.jumpTo(scroll.position.minScrollExtent);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(api.olderRequests.last, currentFirst);
        expect(find.text('正在加载历史消息…'), findsOneWidget);
        // Cover a page arriving with the finger still down, and the last
        // page arriving when the viewport is stopped at the exact edge.
        TestGesture? drag;
        if (currentFirst == 61) {
          drag = await tester.startGesture(
            tester.getCenter(find.byType(CustomScrollView)),
          );
          await drag.moveBy(const Offset(0, -20));
          await drag.moveBy(const Offset(0, -6));
          await tester.pump();
          expect(scroll.position.isScrollingNotifier.value, isTrue);
        }
        final anchor = find.text('消息 $currentFirst');
        final viewport = tester.getRect(find.byType(CustomScrollView));
        expect(anchor, findsOneWidget);
        expect(viewport.contains(tester.getCenter(anchor)), isTrue);
        final before = tester.getTopLeft(anchor).dy;

        page.complete();
        for (var frame = 1; frame <= 8; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(anchor, findsOneWidget, reason: 'response frame $frame');
          expect(
            tester.getTopLeft(anchor).dy,
            closeTo(before, 1),
            reason: 'response frame $frame',
          );
        }
        await tester.pumpAndSettle();
        expect(find.text('正在加载历史消息…'), findsNothing);
        expect(
          container.read(chatProvider).messagesForGroup(1).first.id,
          nextFirst,
        );
        expect(anchor, findsOneWidget);
        expect(tester.getTopLeft(anchor).dy, closeTo(before, 1));
        if (drag != null) {
          expect(scroll.position.isScrollingNotifier.value, isTrue);
          await drag.up();
          await tester.pumpAndSettle();
        }
      }

      expect(api.olderRequests, [61, 41]);
      expect(container.read(chatProvider).hasMoreOlder(1), isFalse);

      final moving = find.text('消息 41');
      final beforeLatest = tester.getTopLeft(moving).dy;
      expect(
        scroll.position.extentAfter,
        greaterThan(2 * scroll.position.viewportDimension),
      );
      await tester.tap(find.textContaining('回到最新').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      // Measuring history rows can shift the sliver's scroll coordinates.
      expect(tester.getTopLeft(moving).dy, lessThan(beforeLatest));
      expect(scroll.offset, lessThan(scroll.position.maxScrollExtent - 1));
      await tester.pumpAndSettle();
      final latest = find.text('消息 80').hitTestable();
      final latestY = tester.getTopLeft(latest).dy;
      await tester.tap(find.text('较早的消息').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('消息 11').hitTestable(), findsOneWidget);
      expect(find.text('回到当前聊天'), findsNothing);
      await tester.tap(find.text('返回原处').hitTestable());
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(latest).dy, closeTo(latestY, 1));
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'scrolls through intermediate positions on return to nearby latest',
    (tester) async {
      final api = _ChatApi();
      final container = await _pumpRoom(tester, api);
      final latestButton = find.textContaining('回到最新').hitTestable();
      await tester.tap(latestButton);
      await tester.pumpAndSettle();
      final position = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!
          .position;
      position.jumpTo(
        position.maxScrollExtent - 0.65 * position.viewportDimension,
      );
      await tester.pumpAndSettle();
      final from = position.pixels;
      final requests = api.aroundRequests.length;
      await tester.tap(latestButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 85));
      expect(position.pixels, greaterThan(from));
      expect(position.pixels, lessThan(position.maxScrollExtent - 1));
      final middle = position.pixels;
      await tester.pump(const Duration(milliseconds: 85));
      expect(position.pixels, greaterThan(middle));
      await tester.pumpAndSettle();
      expect(position.pixels, closeTo(position.maxScrollExtent, 1));
      expect(find.text('消息 80').hitTestable(), findsOneWidget);
      expect(latestButton, findsNothing);
      expect(api.aroundRequests.length, requests);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'keeps the old timeline visible until the latest page can transition',
    (tester) async {
      final page = Completer<void>();
      final api = _ChatApi()..latestPageGate = page;
      final container = await _pumpRoom(tester, api);
      final old = find.text('消息 13').hitTestable();
      final before = tester.getTopLeft(old);
      await tester.tap(find.textContaining('回到最新').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.text('正在加载最新消息…'), findsOneWidget);
      expect(tester.getTopLeft(old), before);
      expect(find.text('消息 80').hitTestable(), findsNothing);

      double slide() => tester
          .widget<SlideTransition>(
            find.byKey(const ValueKey('chat-timeline-slide')),
          )
          .position
          .value
          .dy;
      page.complete();
      await tester.pump();

      final latest = find.text('消息 80').hitTestable();
      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      var sawArrivalFrame = false;
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (slide() > 0 && slide() < 1) {
          expect(scroll.offset, closeTo(scroll.position.maxScrollExtent, 1));
          final still = find.byWidgetPredicate(
            (w) => w is RawImage && w.fit == BoxFit.fill,
          );
          expect(still, findsOneWidget);
          final viewport = tester.getRect(
            find.byKey(const ValueKey('chat-timeline-slide')),
          );
          expect(
            tester.getBottomLeft(still).dy,
            closeTo(viewport.top + slide() * viewport.height, 1),
          );
          sawArrivalFrame = true;
          break;
        }
      }
      expect(sawArrivalFrame, isTrue);
      await tester.pumpAndSettle();
      expect(slide(), 0);
      expect(latest, findsOneWidget);
      expect(find.text('正在加载最新消息…'), findsNothing);
      expect(find.textContaining('回到最新'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('unread divider stays at entry until the room is reopened', (
    tester,
  ) async {
    final api = _ChatApi();
    final container = await _pumpRoom(tester, api);
    final entry = find.text('以下是新消息（69 条未读）');
    expect(entry, findsOneWidget);
    final before = tester.getTopLeft(entry);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(api.reads.last, greaterThan(11));
    expect(tester.getTopLeft(entry), before);
    // Recreate the room with the same provider state to simulate leaving and
    // reopening the conversation after the read receipt was acknowledged.
    final progress = container.read(chatProvider).groups.single.lastRead;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: JinhuanTheme.light,
          home: const ChatRoomScreen(groupId: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.aroundRequests.last, progress);
    expect(entry, findsNothing);
    expect(find.textContaining('条未读').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets(
    'keyboard resize keeps the last message above the composer only at the bottom',
    (tester) async {
      final container = await _pumpRoom(tester, _ChatApi());
      await tester.tap(find.textContaining('回到最新'));
      await tester.pumpAndSettle();
      final viewport = find.byType(CustomScrollView);
      final position = tester
          .widget<CustomScrollView>(viewport)
          .controller!
          .position;
      final latest = find.text('消息 80');
      for (final inset in [100.0, 210.0, 335.0]) {
        tester.view.viewInsets = FakeViewPadding(
          bottom: inset * tester.view.devicePixelRatio,
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(position.extentAfter, closeTo(0, 1));
        expect(
          tester.getRect(latest).bottom,
          lessThanOrEqualTo(tester.getRect(viewport).bottom),
        );
      }
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      position.jumpTo(position.maxScrollExtent - 300);
      await tester.pumpAndSettle();
      final historyOffset = position.pixels;
      tester.view.viewInsets = FakeViewPadding(
        bottom: 260 * tester.view.devicePixelRatio,
      );
      await tester.pump();
      expect(position.pixels, closeTo(historyOffset, 1));
      tester.view.resetViewInsets();
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('first visible chat frame is anchored to unread messages', (
    tester,
  ) async {
    final api = _ChatApi();
    final container = await _pumpRoom(tester, api, settle: false);
    final visibleMessages = find
        .textContaining(RegExp(r'^消息 \d+'))
        .hitTestable();
    for (
      var frame = 0;
      frame < 12 && visibleMessages.evaluate().isEmpty;
      frame++
    ) {
      expect(api.reads, isEmpty);
      expect(find.text('群里还很安静'), findsNothing);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('消息 13').hitTestable(), findsOneWidget);
    expect(find.text('消息 1').hitTestable(), findsNothing);
    expect(api.reads, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('anchors unread, latest and quote return to visible rows', (
    tester,
  ) async {
    final api = _ChatApi();
    final container = await _pumpRoom(tester, api);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(api.aroundRequests, [11]);
    expect(api.reads.last, inInclusiveRange(12, 22));
    expect(container.read(chatProvider).groups.single.unread, lessThan(69));

    await tester.tap(find.textContaining('回到最新'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    final latest = find.text('消息 80').hitTestable();
    expect(latest, findsOneWidget);
    expect(api.reads.last, 80);
    final latestPosition = tester.getTopLeft(latest);

    expect(container.read(chatProvider).groups.single.unread, 0);
    expect(find.text('未读起点'), findsNothing);
    expect(find.textContaining('条未读'), findsNothing);

    expect(find.text('较早的消息').hitTestable(), findsOneWidget);
    expect(find.textContaining('[quote'), findsNothing);
    expect(find.text('群友：').hitTestable(), findsOneWidget);
    await tester.tap(find.text('被引用的正文').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('消息 11').hitTestable(), findsOneWidget);
    await tester.tap(find.text('回到当前聊天'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(latest).dy, closeTo(latestPosition.dy, 1));
    await tester.tap(find.text('较早的消息').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('消息 11').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets(
    'displays live messages in an empty room and catches up on close',
    (tester) async {
      final api = _LiveChatApi();
      final container = await _pumpRoom(tester, api);
      expect(api.subscriptions, [(cursor: 50, generation: 'current')]);
      expect(find.text('群里还很安静'), findsOneWidget);

      api.updates.add(const ChatRealtimeUpdate(cursor: 50, ready: true));
      api.updates.add(ChatRealtimeUpdate(cursor: 51, items: [_message(101)]));
      await tester.pumpAndSettle();
      expect(find.text('实时消息 101').hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(api.afterRequests, isEmpty);
      expect(container.read(chatProvider).groups.single.lastRead, 101);

      unawaited(api.updates.close());
      await tester.pumpAndSettle();
      expect(api.afterRequests, [101]);
      expect(find.text('实时消息 102').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('opens the draw page and sign-in from the profile screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_GuestSession.new),
          jinhuanApiClientProvider.overrideWithValue(_ChatApi()),
        ],
        child: MaterialApp(
          theme: JinhuanTheme.light,
          home: const ProfileScreen(),
        ),
      ),
    );
    final drawEntry = find.text('抽一下 · 典藏抽卡');
    await tester.ensureVisible(drawEntry);
    await tester.tap(drawEntry);
    await tester.pumpAndSettle();
    expect(find.text('登录后可抽卡、购买卡包和查看图鉴'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();
    expect(find.text('登录名密码'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('updates the group list live and reports reads on quick back', (
    tester,
  ) async {
    final api = _InboxChatApi();
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Session.new),
          jinhuanApiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          navigatorKey: nav,
          theme: JinhuanTheme.light,
          home: const ChatHubScreen(),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatHubScreen)),
    );
    const pushedGroup = ChatGroup(
      id: 1,
      name: '测试群',
      latestId: 101,
      latestText: '推送的新消息',
      latestBy: '群友',
      lastRead: 100,
      unread: 1,
    );
    api.updates.add([pushedGroup]);
    api.initialGroups.complete([
      const ChatGroup(id: 1, name: '测试群', latestText: '旧消息'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('群友：推送的新消息'), findsOneWidget);
    expect(find.text('旧消息'), findsNothing);
    expect(container.read(chatProvider).totalGroupUnread, 1);

    await tester.tap(find.text('测试群'));
    await tester.pump();
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('实时消息 101'), findsOneWidget);
    expect(find.text('以下是新消息（1 条未读）'), findsOneWidget);
    expect(api.reads, isEmpty);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(api.reads, [101]);
    expect(container.read(chatProvider).totalGroupUnread, 0);
    api.updates.add([pushedGroup]);
    await tester.pumpAndSettle();
    expect(container.read(chatProvider).totalGroupUnread, 0);

    unawaited(api.updates.close());
    await tester.pumpAndSettle();
    expect(api.groupRequests, 2);
    expect(find.text('补到的新消息'), findsOneWidget);
    expect(container.read(chatProvider).totalGroupUnread, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
