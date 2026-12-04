import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/widgets/fancy_name_text.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/chat_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import 'chat_formatters.dart';
import 'chat_special_message.dart';
import '../draw/draw_screen.dart';

/// Clean 1-on-1 Direct Message room wired to [chatProvider].
class DmRoomScreen extends ConsumerStatefulWidget {
  const DmRoomScreen({super.key, required this.threadId});

  final int threadId;

  @override
  ConsumerState<DmRoomScreen> createState() => _DmRoomScreenState();
}

class _DmRoomScreenState extends ConsumerState<DmRoomScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  bool _showStickerDrawer = false;
  int _lastKnownMsgCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(chatProvider.notifier)
          .loadDmMessages(widget.threadId, markRead: true);
      _scrollToBottom(jump: true);
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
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

  void _send([String? overrideText]) {
    final text = (overrideText ?? _inputController.text).trim();
    if (text.isEmpty) return;
    if (overrideText == null) {
      _inputController.clear();
    }
    ref.read(chatProvider.notifier).sendDmMessage(widget.threadId, text);
    HapticFeedback.lightImpact();
    setState(() {});
    _scrollToBottom();
  }

  void _showPeerCard(JinhuanUser peer) {
    final p = context.jinhuan;
    final skinMeta = BubbleSkinCatalog.resolve(peer.deco.bubbleSkin);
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
              FancyNameText(
                name: peer.displayName,
                deco: peer.deco.toJson(),
                isAdmin: peer.isAdmin,
                style: Theme.of(sheetCtx).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '@${peer.username} · Lv${peer.trustLevel} · 气泡「${skinMeta.displayName}」',
                style: Theme.of(sheetCtx).textTheme.bodySmall
                    ?.copyWith(color: p.text3),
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
                        (b) => JinhuanTagChip(
                          label: b,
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
              JinhuanAvatar(
                name: peer.displayName,
                imageUrl: peer.avatar,
                size: 36,
                tier: peer.deco.badgeTier,
                isOnline: true,
                badgeEmoji: peer.isBot ? '🤖' : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FancyNameText(
                      name: peer.displayName,
                      deco: peer.deco.toJson(),
                      isAdmin: peer.isAdmin,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      peer.isBot
                          ? '驻站 AI 小助手 · 随时在线'
                          : (peer.bio.isNotEmpty ? peer.bio : '在线 · 私密对话'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: p.text3),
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
                if (_showStickerDrawer) {
                  setState(() => _showStickerDrawer = false);
                }
              },
              child: messages.isEmpty
                  ? JinhuanEmptyState(
                      icon: LucideIcons.mailOpen,
                      title: '和 ${peer.displayName} 打个招呼吧',
                      subtitle: '私信消息自动沿用双方的气泡皮肤与个性装扮',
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
                            MediaQuery.of(context).size.width * 0.72;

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
          _buildComposer(context, peer, chatState.stickers),
        ],
      ),
    );
  }

  Widget _buildComposer(
    BuildContext context,
    JinhuanUser peer,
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
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  LiquidGlassIconButton(
                    size: 40,
                    iconSize: 19,
                    tooltip: '贴纸表情',
                    icon: _showStickerDrawer
                        ? LucideIcons.keyboard
                        : LucideIcons.smile,
                    iconColor: _showStickerDrawer ? p.primary : p.text2,
                    tintColor: _showStickerDrawer ? p.primary : null,
                    blurSigma: 0,
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      setState(() => _showStickerDrawer = !_showStickerDrawer);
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
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onTap: () {
                          if (_showStickerDrawer) {
                            setState(() => _showStickerDrawer = false);
                          }
                        },
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          filled: false,
                          hintText: '给 ${peer.displayName} 发私信...',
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
              crossFadeState: _showStickerDrawer
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox.shrink(),
              secondChild: Container(
                height: 184,
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: BoxDecoration(
                  color: p.bg,
                  border: Border(top: BorderSide(color: p.line, width: 1)),
                ),
                child: GridView.builder(
                  itemCount: stickers.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.25,
                  ),
                  itemBuilder: (context, idx) {
                    final sticker = stickers[idx];
                    return InkWell(
                      onTap: () {
                        _send('${sticker.emoji} [${sticker.label}]');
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
                              style: const TextStyle(fontSize: 23),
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
            ),
          ],
        ),
      ),
    );
  }
}

class _DmMessageTile extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final isMe = message.mine;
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
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: p.text3),
          ),
        ),
      );
    }

    final avatar = JinhuanAvatar(
      name: sender.displayName,
      imageUrl: sender.avatar,
      size: 36,
      tier: sender.deco.badgeTier,
      badgeEmoji: sender.isBot ? '🤖' : null,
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
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isMe) ...[
                      Text(
                        ChatFormatters.formatClock(message.createdAt),
                        style: JinhuanTheme.tabular(
                          Theme.of(context).textTheme.labelSmall!,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: FancyNameText(
                        name: sender.displayName,
                        deco: sender.deco.toJson(),
                        isAdmin: sender.isAdmin,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!isMe) ...[
                      const SizedBox(width: 6),
                      Text(
                        ChatFormatters.formatClock(message.createdAt),
                        style: JinhuanTheme.tabular(
                          Theme.of(context).textTheme.labelSmall!,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              GestureDetector(
                onLongPress: onLongPress,
                child: BubbleSkinBox(
                  skinId: sender.deco.bubbleSkin,
                  isMe: isMe,
                  constraints: BoxConstraints(maxWidth: maxBubbleWidth),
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
                          child: Text(
                            ChatFormatters.messagePreview(quote),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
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
                        Text(
                          message.body,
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
