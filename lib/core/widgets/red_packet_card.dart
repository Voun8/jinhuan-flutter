import 'package:flutter/material.dart';

import '../theme/jinhuan_theme.dart';

/// Red packet gameplay mode (`spec-main.md` §1.3).
enum RedPacketKind {
  lucky('拼手气'),
  normal('普通'),
  phrase('复读'),
  cipher('密语'),
  guess('猜词');

  const RedPacketKind(this.label);
  final String label;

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

/// 红包生命周期状态（含自己发出的 D 币红包不可自领态）。
enum RedPacketStatus {
  active,
  owned,
  claimed,
  exhausted,
  expired;

  bool get isOpened => this != RedPacketStatus.active;

  static RedPacketStatus fromString(
    String? raw, {
    bool claimed = false,
    bool owned = false,
  }) {
    if (claimed) return RedPacketStatus.claimed;
    final parsed = switch ((raw ?? '').trim().toLowerCase()) {
      'claimed' || 'opened' || 'solved' => RedPacketStatus.claimed,
      'exhausted' || 'empty' || 'finished' || 'full' =>
        RedPacketStatus.exhausted,
      'expired' => RedPacketStatus.expired,
      'closed' => RedPacketStatus.exhausted,
      _ => RedPacketStatus.active,
    };
    if (parsed == RedPacketStatus.active && owned) {
      return RedPacketStatus.owned;
    }
    return parsed;
  }
}

/// A sealed envelope above a quiet metadata strip. Opening the details and
/// sending a quick repeat are separate actions.
class RedPacketCard extends StatelessWidget {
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

  final String prompt;
  final RedPacketKind kind;
  final RedPacketStatus status;
  final String? subtitle;
  final String? amountLabel;
  final String? remainingText;
  final VoidCallback? onTap;
  final VoidCallback? onQuickRepeat;
  final bool isQuickRepeating;
  final double? width;

  String get _statusLabel => switch (status) {
    RedPacketStatus.active => '待领取',
    RedPacketStatus.owned => '自己发出 · 不可自领',
    RedPacketStatus.claimed => '已领取',
    RedPacketStatus.exhausted => '已领完',
    RedPacketStatus.expired => '已过期',
  };

  String get _defaultSubtitle => switch (status) {
    RedPacketStatus.active => switch (kind) {
      RedPacketKind.phrase => '复读口令后即可拆开',
      RedPacketKind.cipher => '解开字谜领奖励',
      RedPacketKind.guess => '参与猜词赢 D币',
      _ => '轻点拆开红包',
    },
    RedPacketStatus.owned => '点击查看领取进度与记录',
    _ => '查看红包详情',
  };

  @override
  Widget build(BuildContext context) {
    final dark = context.jinhuan.isDark;
    final active = !status.isOpened;
    final isOwned = status == RedPacketStatus.owned;
    final paper = dark ? const Color(0xFF302527) : const Color(0xFFFFF7EE);
    final accent = dark ? const Color(0xFFF2BC8F) : const Color(0xFF932F32);
    final rule = dark ? const Color(0xFF61464B) : const Color(0xFFE6CBBE);
    final ink = active || isOwned || dark
        ? const Color(0xFFFFF6E9)
        : const Color(0xFF542C32);
    final secondary = active || isOwned
        ? const Color(0xFFFFDCC2)
        : dark
        ? const Color(0xFFE8C4BC)
        : const Color(0xFF764950);
    final repeat =
        active && kind == RedPacketKind.phrase && onQuickRepeat != null;
    final hint = subtitle?.trim();
    final amount = amountLabel?.trim() ?? '';
    final remaining = remainingText?.trim() ?? '';
    final typeStyle = TextStyle(
      color: accent,
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
    );
    final metaStyle = typeStyle.copyWith(
      color: context.jinhuan.text2,
      fontWeight: FontWeight.w500,
    );
    final title = prompt.trim();

    return SizedBox(
      width: width,
      child: Material(
        color: paper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(color: rule),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Ink(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: active
                            ? const [Color(0xFF9C2635), Color(0xFFB9403D)]
                            : isOwned
                            ? const [Color(0xFF833440), Color(0xFF9E4448)]
                            : dark
                            ? const [Color(0xFF57333A), Color(0xFF4B3038)]
                            : const [Color(0xFFF2D5CA), Color(0xFFF7E3D8)],
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(13, 12, 10, 12),
                    child: Row(
                      children: [
                        _EnvelopeSeal(accent: secondary, sealed: active),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _statusLabel,
                                style: TextStyle(
                                  color: secondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                title.isEmpty ? '恭喜发财，摸鱼大吉' : title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                hint?.isNotEmpty == true
                                    ? hint!
                                    : _defaultSubtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: secondary,
                                  fontSize: 11.5,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (onTap != null) ...[
                          const SizedBox(width: 5),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: secondary,
                            size: 17,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 9,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      runSpacing: 4,
                      spacing: 9,
                      children: [
                        Text('${kind.label}红包', style: typeStyle),
                        if (amount.isNotEmpty)
                          Text(
                            amount,
                            style: JinhuanTheme.tabular(
                              metaStyle.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        if (remaining.isNotEmpty && remaining != _statusLabel)
                          Text(remaining, style: metaStyle),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (repeat) ...[
              Divider(height: 1, color: rule),
              TextButton.icon(
                onPressed: isQuickRepeating ? null : onQuickRepeat,
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  disabledForegroundColor: context.jinhuan.text2,
                  shape: const RoundedRectangleBorder(),
                  minimumSize: const Size(0, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: isQuickRepeating
                    ? SizedBox.square(
                        dimension: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: accent,
                        ),
                      )
                    : const Icon(Icons.repeat_rounded, size: 15),
                label: Text(isQuickRepeating ? '正在复读…' : '一键复读'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EnvelopeSeal extends StatelessWidget {
  const _EnvelopeSeal({required this.accent, required this.sealed});

  final Color accent;
  final bool sealed;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(36, 44),
    painter: _EnvelopePainter(accent, sealed),
  );
}

class _EnvelopePainter extends CustomPainter {
  const _EnvelopePainter(this.accent, this.sealed);

  final Color accent;
  final bool sealed;

  @override
  void paint(Canvas canvas, Size size) {
    final envelope = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(8),
    );
    final paint = Paint()..color = accent.withValues(alpha: .12);
    canvas.drawRRect(envelope, paint);
    paint
      ..color = accent.withValues(alpha: .75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(envelope.deflate(.6), paint);
    final middle = size.width / 2;
    final fold = size.height * .54;
    final flap = Path()
      ..moveTo(1, 11)
      ..quadraticBezierTo(middle, fold * 2 - 11, size.width - 1, 11);
    canvas.drawPath(flap, paint);
    paint
      ..style = PaintingStyle.fill
      ..color = accent;
    canvas.drawCircle(Offset(middle, fold), 6, paint);
    paint.color = sealed ? const Color(0xFFA12C36) : const Color(0xFF66434A);
    final seal = Path()
      ..moveTo(middle, fold - 3.3)
      ..lineTo(middle + 3.3, fold)
      ..lineTo(middle, fold + 3.3)
      ..lineTo(middle - 3.3, fold)
      ..close();
    canvas.drawPath(seal, paint);
  }

  @override
  bool shouldRepaint(_EnvelopePainter oldDelegate) =>
      accent != oldDelegate.accent || sealed != oldDelegate.sealed;
}
