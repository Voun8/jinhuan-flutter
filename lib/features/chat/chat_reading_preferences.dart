import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../data/repositories/session_repository.dart';

enum ChatAutoScroll {
  always('总是'),
  nearBottom('在底部时'),
  never('不自动滚');

  const ChatAutoScroll(this.label);
  final String label;
}

enum ChatMediaSize {
  eighth('缩小至 1/8 面积', 0.5 * math.sqrt1_2),
  quarter('缩小至 1/4 面积', 0.5),
  normal('原始大小', 1);

  const ChatMediaSize(this.label, this.scale);
  final String label;
  final double scale;
}

class ChatReadingPreferences {
  const ChatReadingPreferences({
    this.ownMessagesOnRight = true,
    this.autoScroll = ChatAutoScroll.nearBottom,
    this.mediaSize = ChatMediaSize.eighth,
    this.linkPreviews = true,
    this.confirmExternalLinks = true,
    this.showBubbleSkins = true,
    this.showAwayDigest = true,
    this.anonymousTheme = '',
    this.mutedPacketGroups = const {},
  });

  final bool ownMessagesOnRight;
  final ChatAutoScroll autoScroll;
  final ChatMediaSize mediaSize;
  final bool linkPreviews;
  final bool confirmExternalLinks;
  final bool showBubbleSkins;
  final bool showAwayDigest;
  final String anonymousTheme;
  final Set<int> mutedPacketGroups;

  bool packetReminder(int groupId) => !mutedPacketGroups.contains(groupId);

  ChatReadingPreferences copyWith({
    bool? ownMessagesOnRight,
    ChatAutoScroll? autoScroll,
    ChatMediaSize? mediaSize,
    bool? linkPreviews,
    bool? confirmExternalLinks,
    bool? showBubbleSkins,
    bool? showAwayDigest,
    String? anonymousTheme,
    Set<int>? mutedPacketGroups,
  }) => ChatReadingPreferences(
    ownMessagesOnRight: ownMessagesOnRight ?? this.ownMessagesOnRight,
    autoScroll: autoScroll ?? this.autoScroll,
    mediaSize: mediaSize ?? this.mediaSize,
    linkPreviews: linkPreviews ?? this.linkPreviews,
    confirmExternalLinks: confirmExternalLinks ?? this.confirmExternalLinks,
    showBubbleSkins: showBubbleSkins ?? this.showBubbleSkins,
    showAwayDigest: showAwayDigest ?? this.showAwayDigest,
    anonymousTheme: anonymousTheme ?? this.anonymousTheme,
    mutedPacketGroups: mutedPacketGroups ?? this.mutedPacketGroups,
  );

  factory ChatReadingPreferences.fromJson(Map<String, dynamic> json) =>
      ChatReadingPreferences(
        ownMessagesOnRight: json['own_right'] != false,
        autoScroll:
            ChatAutoScroll.values.asNameMap()[json['autoscroll']] ??
            ChatAutoScroll.nearBottom,
        mediaSize:
            ChatMediaSize.values.asNameMap()[json['media']] ??
            ChatMediaSize.eighth,
        linkPreviews: json['links'] != false,
        confirmExternalLinks: json['confirm_links'] != false,
        showBubbleSkins: json['bubble_skins'] != false,
        showAwayDigest: json['away_digest'] != false,
        anonymousTheme: json['anon_theme'] is String
            ? json['anon_theme'] as String
            : '',
        mutedPacketGroups: Set.unmodifiable(
          (json['muted_packets'] as List? ?? const []).whereType<int>(),
        ),
      );

  Map<String, dynamic> toJson() => {
    'own_right': ownMessagesOnRight,
    'autoscroll': autoScroll.name,
    'media': mediaSize.name,
    'links': linkPreviews,
    'confirm_links': confirmExternalLinks,
    'bubble_skins': showBubbleSkins,
    'away_digest': showAwayDigest,
    'anon_theme': anonymousTheme,
    'muted_packets': mutedPacketGroups.toList(),
  };
}

class ChatReadingPreferencesNotifier
    extends AsyncNotifier<ChatReadingPreferences> {
  String _key = '';

  @override
  Future<ChatReadingPreferences> build() async {
    final origin = ref.watch(
      jinhuanApiClientProvider.select((api) => api.serverOrigin),
    );
    final uid = ref.watch(
      sessionProvider.select((session) => session.currentUser.id),
    );
    final key = _key = 'chat.reading.$origin.$uid';
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(key);
    return stored == null
        ? const ChatReadingPreferences()
        : ChatReadingPreferences.fromJson(
            jsonDecode(stored) as Map<String, dynamic>,
          );
  }

  Future<void> save(ChatReadingPreferences next) async {
    final key = _key;
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted || key != _key) return;
    if (!await prefs.setString(key, jsonEncode(next.toJson()))) {
      throw StateError('无法保存群聊偏好');
    }
    if (ref.mounted && key == _key) state = AsyncData(next);
  }
}

final chatReadingPreferencesProvider =
    AsyncNotifierProvider<
      ChatReadingPreferencesNotifier,
      ChatReadingPreferences
    >(ChatReadingPreferencesNotifier.new);
