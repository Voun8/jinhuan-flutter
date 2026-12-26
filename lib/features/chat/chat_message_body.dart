import 'package:flutter/material.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import 'chat_formatters.dart';

class ChatMessageBody extends StatelessWidget {
  const ChatMessageBody({
    super.key,
    required this.body,
    required this.onJumpToMessage,
    required this.onOpenPost,
    required this.onOpenLink,
    this.onOpenHashtag,
  });

  final String body;
  final void Function(int messageId, int? groupId) onJumpToMessage;
  final ValueChanged<int> onOpenPost;
  final ValueChanged<Uri> onOpenLink;
  final ValueChanged<String>? onOpenHashtag;

  static final _reference = RegExp(r'^(msg|m|g):(\d+)$');
  static final _lineBreakEdges = RegExp(r'^[\r\n]+|[\r\n]+$');
  static const _style = TextStyle(fontSize: 14.5, height: 1.48);

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    void addText(String text) {
      if (text.isEmpty) return;
      blocks.add(
        JinhuanReplyText(
          text: text,
          stylePresets: false,
          stickerSize: 24,
          onOpenLink: onOpenLink,
          onOpenHashtag: onOpenHashtag,
        ),
      );
    }

    var start = 0;
    for (final match in ChatFormatters.quotePattern.allMatches(body)) {
      addText(
        body.substring(start, match.start).replaceAll(_lineBreakEdges, ''),
      );
      final metadata = (match[1] ?? '').split(',');
      String? kind;
      int? id;
      int? groupId;
      for (final field in metadata.skip(1)) {
        final reference = _reference.firstMatch(field.trim());
        final value = int.tryParse(reference?[2] ?? '');
        if (value == null || value <= 0) continue;
        if (reference![1] == 'g') {
          groupId ??= value;
        } else if (id == null) {
          kind = reference[1];
          id = value;
        }
      }
      final target = id;
      blocks.add(
        _BodyQuote(
          author: metadata.first.trim(),
          text: match[2]!.trim(),
          onOpenLink: onOpenLink,
          onOpenHashtag: onOpenHashtag,
          onTap: target == null
              ? null
              : kind == 'm'
              ? () => onOpenPost(target)
              : () => onJumpToMessage(target, groupId),
        ),
      );
      start = match.end;
    }
    if (start == 0) {
      addText(body);
    } else {
      addText(body.substring(start).replaceFirst(_lineBreakEdges, ''));
    }
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: start == 0
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.stretch,
      children: blocks,
    );
    return start == 0 ? content : IntrinsicWidth(child: content);
  }
}

class _BodyQuote extends StatelessWidget {
  const _BodyQuote({
    required this.author,
    required this.text,
    required this.onOpenLink,
    this.onOpenHashtag,
    this.onTap,
  });

  final String author;
  final String text;
  final ValueChanged<Uri> onOpenLink;
  final ValueChanged<String>? onOpenHashtag;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final ink = DefaultTextStyle.of(context).style.color ?? p.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
          decoration: BoxDecoration(
            color: p.text.withValues(alpha: 0.04),
            border: Border(left: BorderSide(color: p.line, width: 4)),
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(6),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              if (author.isNotEmpty)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$author：',
                        style: TextStyle(
                          color: p.text2,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (onTap != null)
                      SizedBox.square(
                        dimension: 18,
                        child: Icon(
                          Icons.chevron_right,
                          size: 13,
                          color: p.text3,
                        ),
                      ),
                  ],
                ),
              JinhuanReplyText(
                text: ChatFormatters.drawSharePreview(text) ?? text,
                style: ChatMessageBody._style.copyWith(color: ink),
                stylePresets: false,
                onOpenLink: onOpenLink,
                onOpenHashtag: onOpenHashtag,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
