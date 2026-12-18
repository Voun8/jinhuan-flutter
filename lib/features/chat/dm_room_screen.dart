import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/chat_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../draw/draw_screen.dart';
import 'chat_formatters.dart';
import 'chat_link_preview.dart';
import 'chat_message_skin.dart';
import 'chat_reading_preferences.dart';
import 'chat_special_message.dart';

/// 一对一私信房间：复用群聊一致的 [ChatMessageSkin]、[JinhuanReplyText] 与 [JinhuanEmojiPickerBoard]。
class DmRoomScreen extends ConsumerStatefulWidget {
  const DmRoomScreen({super.key, required this.threadId});

  final int threadId;

  @override
  ConsumerState<DmRoomScreen> createState() => _DmRoomScreenState();
}

class _DmRoomScreenState extends ConsumerState<DmRoomScreen> {
  final _inputController = TextEditingController();
  final _inputFocusNode = FocusNode();
  final _scrollController = ScrollController();
  bool _showEmojiBoard = false;
  int _lastKnownMsgCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(chatProvider.notifier)
            .loadDmMessages(widget.threadId, markRead: true),
      );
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
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _insertEmojiToken(String token) {
    final text = _inputController.text;
    final selection = _inputController.selection;
    final start = selection.isValid && selection.start >= 0
        ? selection.start
        : text.length;
    final end = selection.isValid && selection.end >= 0
        ? selection.end
        : text.length;
    final nextText = text.replaceRange(start, end, token);
    _inputController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    setState(() {});
  }

  Future<void> _send([String? overrideText]) async {
    final text = (overrideText ?? _inputController.text).trim();
    if (text.isEmpty) return;
    if (overrideText == null) {
      _inputController.clear();
    }
    setState(() {});
    await ref.read(chatProvider.notifier).sendDmMessage(widget.threadId, text);
    if (!mounted) return;
    final notice = ref.read(chatProvider).lastNotice;
    if (notice != null && notice.isNotEmpty) {
      ref.read(chatProvider.notifier).clearNotice();
      JinhuanToast.show(context, notice, type: JinhuanToastType.error);
      return;
    }
    HapticFeedback.lightImpact();
    _scrollToBottom();
  }

  void _showPeerCard(JinhuanUser peer) {
    final p = context.jinhuan;
    final skin = ChatMessageSkin.resolve(ref, peer);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              JinhuanAvatar(
                name: peer.displayName,
                imageUrl: peer.avatar,
                size: 64,
                tier: peer.deco.badgeTier,
                isOnline: true,
                badgeEmoji: peer.isBot ? '🤖' : null,
              ),
              const SizedBox(height: 12),
              skin.identity(sheetCtx, peer),
              const SizedBox(height: 4),
              Text(
                '@${peer.username} · Lv${peer.trustLevel}',
                style: Theme.of(
                  sheetCtx,
                ).textTheme.bodySmall?.copyWith(color: p.text3),
              ),
              if (peer.bio.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surface2,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    peer.bio,
                    textAlign: TextAlign.center,
                    style: Theme.of(sheetCtx).textTheme.bodySmall,
                  ),
                ),
              ],
              if (peer.badges.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: peer.badges
                      .map(
                        (badge) => JinhuanTagChip(
                          label: badge,
                          compact: true,
                          selected: true,
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final chatState = ref.watch(chatProvider);
    final me = ref.watch(sessionProvider).currentUser;
    final thread = chatState.dmThreads
        .where((t) => t.id == widget.threadId)
        .firstOrNull;
    final peer =
        thread?.peer ??
        const JinhuanUser(id: 0, username: 'friend', name: '迷友');
    final peerSkin = ChatMessageSkin.resolve(ref, peer);
    final messages = chatState.messagesForThread(widget.threadId);

    if (messages.length > _lastKnownMsgCount && _lastKnownMsgCount > 0) {
      _scrollToBottom();
    }
    _lastKnownMsgCount = messages.length;

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        titleSpacing: 0,
        title: GestureDetector(
          onTap: () => _showPeerCard(peer),
          behavior: HitTestBehavior.opaque,
          child: Row(
            children: [
              peerSkin.avatar(peer, showBotBadge: peer.isBot),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    peerSkin.identity(context, peer),
                    const SizedBox(height: 1),
                    Text(
                      peer.isBot
                          ? '驻站 AI 小助手 · 随时在线'
                          : (peer.bio.isNotEmpty ? peer.bio : '在线 · 私密对话'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: p.text3),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: LiquidGlassIconButton(
                icon: LucideIcons.userRound,
                size: 38,
                iconSize: 18,
                tooltip: '好友资料',
                onPressed: () => _showPeerCard(peer),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                FocusScope.of(context).unfocus();
                if (_showEmojiBoard) {
                  setState(() => _showEmojiBoard = false);
                }
              },
              child: messages.isEmpty
                  ? JinhuanEmptyState(
                      icon: LucideIcons.mailOpen,
                      title: '和 ${peer.displayName} 打个招呼吧',
                      subtitle: '私信已同步支持真实社区动态装扮与尽欢全套表情贴纸',
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final isMe = msg.mine;
                        final sender = isMe ? me : peer;
                        final maxBubbleWidth =
                            MediaQuery.sizeOf(context).width * 0.72;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _DmMessageTile(
                            message: msg,
                            sender: sender,
                            maxBubbleWidth: maxBubbleWidth,
                            onLongPress: () {
                              if (msg.deleted) return;
                              Clipboard.setData(ClipboardData(text: msg.body));
                              HapticFeedback.selectionClick();
                              JinhuanToast.show(context, '已复制私信内容');
                            },
                          ),
                        );
                      },
                    ),
            ),
          ),
          _buildComposer(context, peer),
        ],
      ),
    );
  }

  Widget _buildComposer(BuildContext context, JinhuanUser peer) {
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
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  LiquidGlassIconButton(
                    size: 40,
                    iconSize: 19,
                    tooltip: _showEmojiBoard ? '收起表情' : '表情贴纸',
                    icon: _showEmojiBoard
                        ? LucideIcons.keyboard
                        : LucideIcons.smile,
                    iconColor: _showEmojiBoard ? p.primary : p.text2,
                    tintColor: _showEmojiBoard ? p.primary : null,
                    blurSigma: 0,
                    onPressed: () {
                      if (!_showEmojiBoard) {
                        FocusScope.of(context).unfocus();
                      } else {
                        _inputFocusNode.requestFocus();
                      }
                      setState(() => _showEmojiBoard = !_showEmojiBoard);
                    },
                  ),
                  const SizedBox(width: 8),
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
                          if (_showEmojiBoard) {
                            setState(() => _showEmojiBoard = false);
                          }
                        },
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          filled: false,
                          hintText: '给 ${peer.displayName} 发私信…',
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
                      onTap: hasText ? () => _send() : null,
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
              duration: const Duration(milliseconds: 180),
              crossFadeState: _showEmojiBoard
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox.shrink(),
              secondChild: JinhuanEmojiPickerBoard(
                height: 270,
                onPick: _insertEmojiToken,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DmMessageTile extends ConsumerWidget {
  const _DmMessageTile({
    required this.message,
    required this.sender,
    required this.maxBubbleWidth,
    required this.onLongPress,
  });

  final DmMessage message;
  final JinhuanUser sender;
  final double maxBubbleWidth;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;
    final isMe = message.mine;
    final reading =
        ref.watch(chatReadingPreferencesProvider).value ??
        const ChatReadingPreferences();
    final body = ChatFormatters.stripQuotes(message.body);
    final drawCard = ChatDrawShare.parse(body);
    final quote =
        message.replyToText ??
        (drawCard == null
            ? ''
            : ChatFormatters.quotePattern
                  .allMatches(message.body)
                  .map((match) => ChatFormatters.messagePreview(match[2]!))
                  .join('\n'));
    final standaloneStickers = drawCard == null && quote.trim().isEmpty
        ? jinhuanStandaloneStickerKeys(message.body.trim())
        : const <String>[];

    if (message.deleted) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: p.surface2,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '该私信已撤回',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: p.text3),
          ),
        ),
      );
    }

    void openLink(Uri uri) {
      final server = Uri.parse(ref.read(jinhuanApiClientProvider).serverOrigin);
      openChatLink(
        context,
        uri,
        confirmExternal: reading.confirmExternalLinks,
        siteHost: server.host,
      );
    }

    final skin = ChatMessageSkin.resolve(ref, sender);
    final avatar = skin.avatar(sender, showBotBadge: sender.isBot);
    final clock = Text(
      ChatFormatters.formatClock(message.createdAt),
      style: JinhuanTheme.tabular(Theme.of(context).textTheme.labelSmall!),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (!isMe) ...[avatar, const SizedBox(width: 9)],
        Flexible(
          child: Column(
            crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isMe) clock,
                    skin.identity(context, sender),
                    if (!isMe) clock,
                  ],
                ),
              ),
              if (standaloneStickers.isNotEmpty)
                GestureDetector(
                  onLongPress: onLongPress,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
                    children: [
                      for (final sticker in standaloneStickers)
                        JinhuanEmojiGlyph(
                          emojiKey: sticker,
                          size: 64,
                          thumb: false,
                        ),
                    ],
                  ),
                )
              else
                GestureDetector(
                  onLongPress: onLongPress,
                  child: skin.messageBubble(
                    mine: isMe,
                    showSkin: reading.showBubbleSkins,
                    width: maxBubbleWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (quote.trim().isNotEmpty) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: JinhuanReplyText(
                              text: ChatFormatters.messagePreview(quote),
                              maxLines: 2,
                              stickerSize: 15,
                              stylePresets: false,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                        if (drawCard != null)
                          ChatDrawCard(
                            card: drawCard,
                            onInspect: () =>
                                DrawScreen.open(context, cardId: drawCard.id),
                            onOpenDraw: () => DrawScreen.open(context),
                          )
                        else
                          JinhuanReplyText(
                            text: message.body,
                            stylePresets: false,
                            stickerSize: 24,
                            onOpenLink: openLink,
                            style: const TextStyle(fontSize: 14.5, height: 1.48),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (isMe) ...[const SizedBox(width: 9), avatar],
      ],
    );
  }
}
