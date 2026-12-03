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
  });

  final String body;
  final void Function(int messageId, int? groupId) onJumpToMessage;
  final ValueChanged<int> onOpenPost;

  static final _stickerOnly = RegExp(r'^\s*(?:\[[a-z]+:[a-z0-9_]+\]\s*){1,3}$');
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
          style: _style,
          stylePresets: false,
          stickerSize: _stickerOnly.hasMatch(body) ? 64 : 24,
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 5,
      children: blocks,
    );
  }
}

class _BodyQuote extends StatelessWidget {
  const _BodyQuote({required this.author, required this.text, this.onTap});

  final String author;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final ink = DefaultTextStyle.of(context).style.color ?? p.text;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.06),
          border: Border(
            left: BorderSide(color: ink.withValues(alpha: 0.24), width: 3),
          ),
          borderRadius: const BorderRadius.horizontal(
            right: Radius.circular(6),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            if (author.isNotEmpty)
              Text(
                '$author：',
                style: TextStyle(
                  color: ink.withValues(alpha: 0.8),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            JinhuanReplyText(
              text: text,
              style: ChatMessageBody._style.copyWith(fontSize: 13.5),
              stylePresets: false,
            ),
          ],
        ),
      ),
    );
  }
}
