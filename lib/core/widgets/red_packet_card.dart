import 'package:flutter/material.dart';

import '../theme/jinhuan_colors.dart';
import '../theme/jinhuan_theme.dart';

/// Red packet gameplay mode (`spec-main.md` §1.3).
enum RedPacketKind {
  lucky('拼手气', '手气'),
  normal('普通', '普通'),
  phrase('复读', '复读'),
  cipher('密语', '密语'),
  guess('猜词', '猜词');

  const RedPacketKind(this.label, this.sealLabel);
  final String label;
  final String sealLabel;

  /// Maps backend string identifiers (`random`, `fixed`, `phrase`, `cipher`, `guess`, etc.).
  static RedPacketKind fromString(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      'random' || 'lucky' || 'coin52' || '拼手气' => RedPacketKind.lucky,
      'fixed' || 'normal' || 'open' || '普通' => RedPacketKind.normal,
      'phrase' || '口令' => RedPacketKind.phrase,
      'cipher' || 'image' || 'puzzle' || '密语' => RedPacketKind.cipher,
      'guess' || 'ldc' || 'free_guess' || '猜词' => RedPacketKind.guess,
      _ => RedPacketKind.lucky,
    };
  }
}

/// Lifecycle state of a Jinhuan red packet card.
enum RedPacketStatus {
  active,
  claimed,
  exhausted,
  expired;

  bool get isOpened => this != RedPacketStatus.active;

  static RedPacketStatus fromString(String? raw, {bool claimed = false}) {
    if (claimed) return RedPacketStatus.claimed;
    return switch ((raw ?? '').trim().toLowerCase()) {
      'claimed' || 'opened' || 'solved' => RedPacketStatus.claimed,
      'exhausted' || 'empty' || 'finished' => RedPacketStatus.exhausted,
      'expired' => RedPacketStatus.expired,
      _ => RedPacketStatus.active,
    };
  }
}

/// Signature Jinhuan Coral-Gold Red Packet widget.
///
/// Features the authentic hand-drawn coral paper look (`#F29A85`), `#663F37`
/// 2px comic border + hard offset shadow, golden seal badge (`#FFE6B8` / `#FFF5DD`),
/// type pill (拼手气 / 普通 / 口令 / 密语 / 猜词), and tactile press compression.
class RedPacketCard extends StatefulWidget {
  const RedPacketCard({
    super.key,
    required this.prompt,
    this.kind = RedPacketKind.lucky,
    this.status = RedPacketStatus.active,
    this.subtitle,
    this.amountLabel,
    this.remainingText,
    this.onTap,
    this.onQuickRepeat,
    this.isQuickRepeating = false,
    this.width = 248,
  });

  /// Greeting or puzzle prompt shown on the front of the packet.
  final String prompt;
  final RedPacketKind kind;
  final RedPacketStatus status;

  /// Optional secondary hint (e.g. "口令：「摸鱼万岁」" or "点击拆开领 D币").
  final String? subtitle;

  /// Optional highlight tag (e.g. "50,000 D币").
  final String? amountLabel;

  /// Optional footer count (e.g. "剩 3/5 份").
  final String? remainingText;
  final VoidCallback? onTap;

  /// Optional 1-tap quick repeat handler for repeat/phrase red packets (`mode == 'phrase'`).
  final VoidCallback? onQuickRepeat;
  final bool isQuickRepeating;
  final double? width;

  @override
  State<RedPacketCard> createState() => _RedPacketCardState();
}

class _RedPacketCardState extends State<RedPacketCard> {
  bool _pressed = false;

  String get _defaultSubtitle => switch (widget.status) {
        RedPacketStatus.active => switch (widget.kind) {
            RedPacketKind.phrase => '点「一键复读」即可发送并拆开',
            RedPacketKind.cipher => '解开密语领奖励',
            RedPacketKind.guess => '参与猜词赢 D币',
            _ => '点击拆开拼手气',
          },
        RedPacketStatus.claimed => '已领取 · 查看手气榜',
        RedPacketStatus.exhausted => '已被领完 · 看看谁是手气王',
        RedPacketStatus.expired => '红包已过期',
      };

  String get _sealChar => switch (widget.status) {
        RedPacketStatus.active => '開',
        RedPacketStatus.claimed => '已领',
        RedPacketStatus.exhausted => '领完',
        RedPacketStatus.expired => '过期',
      };

  @override
  Widget build(BuildContext context) {
    final opened = widget.status.isOpened;
    final bgTop = opened
        ? JinhuanColors.redPacketOpened
        : JinhuanColors.redPacketCoral;
    final bgBottom = opened
        ? const Color(0xFFEAD0B8)
        : JinhuanColors.redPacketCoralDeep;
    final shadowOffset = _pressed ? const Offset(1, 1.5) : const Offset(2.5, 3.5);

    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
      onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: widget.onTap != null ? () => setState(() => _pressed = false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        width: widget.width,
        transform: Matrix4.translationValues(
          _pressed ? 1.5 : 0,
          _pressed ? 1.5 : 0,
          0,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: JinhuanColors.redPacketShadow,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: JinhuanColors.redPacketShadow,
              blurRadius: 0,
              offset: shadowOffset,
            ),
          ],
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [bgTop, bgBottom],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Upper coral body with decorative arc & golden seal
              Stack(
                children: [
                  Positioned(
                    right: -18,
                    top: -22,
                    child: Container(
                      width: 86,
                      height: 86,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: JinhuanColors.redPacketGold.withValues(
                          alpha: opened ? 0.16 : 0.25,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Golden seal badge
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: opened
                                ? JinhuanColors.redPacketSeal.withValues(alpha: 0.72)
                                : JinhuanColors.redPacketSeal,
                            border: Border.all(
                              color: JinhuanColors.redPacketShadow,
                              width: 1.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: JinhuanColors.redPacketShadow
                                    .withValues(alpha: 0.25),
                                offset: const Offset(0, 1.5),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFD99A3B)
                                    .withValues(alpha: opened ? 0.45 : 0.9),
                                width: 1.2,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _sealChar,
                              style: TextStyle(
                                color: opened
                                    ? JinhuanColors.redPacketInk
                                        .withValues(alpha: 0.65)
                                    : const Color(0xFF9A3412),
                                fontSize: _sealChar.length == 1 ? 17 : 10.5,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.prompt.isEmpty ? '恭喜发财，摸鱼大吉' : widget.prompt,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: JinhuanColors.redPacketInk.withValues(
                                    alpha: opened ? 0.75 : 1,
                                  ),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                widget.subtitle ?? _defaultSubtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: JinhuanColors.redPacketInk.withValues(
                                    alpha: opened ? 0.58 : 0.8,
                                  ),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              // 1-Tap Quick Repeat bar for Repeat Red Packets (复读红包)
              if (widget.kind == RedPacketKind.phrase &&
                  widget.onQuickRepeat != null &&
                  !opened)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 9),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.isQuickRepeating ? null : widget.onQuickRepeat,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 140),
                      opacity: widget.isQuickRepeating ? 0.65 : 1,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: JinhuanColors.redPacketSeal,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: JinhuanColors.redPacketShadow,
                            width: 1.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: JinhuanColors.redPacketShadow,
                              offset: Offset(1, 1.5),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (widget.isQuickRepeating) ...[
                              const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF9A3412),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                '正在复读并拆包...',
                                style: TextStyle(
                                  color: Color(0xFF9A3412),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ] else ...[
                              const Icon(
                                Icons.repeat_rounded,
                                size: 15,
                                color: Color(0xFF9A3412),
                              ),
                              const SizedBox(width: 5),
                              const Text(
                                '一键复读',
                                style: TextStyle(
                                  color: Color(0xFF9A3412),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              // Warm golden parchment footer strip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: opened
                      ? JinhuanColors.redPacketPaperLight.withValues(alpha: 0.82)
                      : JinhuanColors.redPacketPaperLight,
                  border: const Border(
                    top: BorderSide(
                      color: JinhuanColors.redPacketShadow,
                      width: 1.4,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    // Type pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6.5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: opened
                            ? JinhuanColors.redPacketOpened
                            : JinhuanColors.redPacketGold,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: JinhuanColors.redPacketShadow.withValues(alpha: 0.55),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        '${widget.kind.label}红包',
                        style: const TextStyle(
                          color: JinhuanColors.redPacketInk,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (widget.amountLabel != null &&
                        widget.amountLabel!.isNotEmpty)
                      Text(
                        widget.amountLabel!,
                        style: JinhuanTheme.tabular(
                          const TextStyle(
                            color: JinhuanColors.redPacketCoinInk,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    const Spacer(),
                    Text(
                      widget.remainingText ??
                          (opened ? '尽欢红包' : 'D币红包'),
                      style: JinhuanTheme.tabular(
                        TextStyle(
                          color: JinhuanColors.redPacketInk.withValues(alpha: 0.65),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
