import '../../core/widgets/red_packet_card.dart';
import '../../data/models/chat_model.dart';
import 'chat_share_data.dart';

/// Shared formatting and mapping helpers for the Jinhuan Chat feature.
abstract final class ChatFormatters {
  static final quotePattern = RegExp(
    r'\[quote(?:="([^"]*)")?\]([\s\S]*?)\[/quote\]',
  );

  static String stripQuotes(String text) =>
      text.replaceAll(quotePattern, '').trim();

  static String messagePreview(String body) {
    final text = normalizeChatShare(stripQuotes(body));
    final share = drawSharePreview(text);
    if (share != null) return share;
    return text.replaceAll(RegExp(r'\s+'), ' ');
  }

  static String? drawSharePreview(String body) {
    final draw = ChatDrawShare.parse(body);
    return draw == null ? null : '[抽一下卡牌] ${draw.headline}';
  }

  static String groupPreview(ChatGroup group) {
    final sender = group.latestBy?.trim() ?? '';
    final text = messagePreview(group.latestText ?? '');
    if (sender.isEmpty && text.isEmpty && group.latestId == 0) {
      return '${group.members} 位成员';
    }
    final preview = text.isEmpty ? '[图片]' : text;
    return sender.isEmpty ? preview : '$sender：$preview';
  }

  /// Formats integer D币 counts with thousand separators (e.g. `1,280,520`).
  static String formatCoins(int amount) {
    final negative = amount < 0;
    final digits = amount.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final remaining = digits.length - i;
      if (i > 0 && remaining % 3 == 0) {
        buf.write(',');
      }
      buf.write(digits[i]);
    }
    return negative ? '-$buf' : '$buf';
  }

  /// Formats a compact conversation list timestamp (`刚刚`, `5分钟前`, `14:20`, `昨天`).
  static String formatRelativeTime(DateTime? time) {
    if (time == null) return '';
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inSeconds < 45) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';

    final sameDay =
        now.year == time.year && now.month == time.month && now.day == time.day;
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    if (sameDay) return '$hh:$mm';

    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday =
        yesterday.year == time.year &&
        yesterday.month == time.month &&
        yesterday.day == time.day;
    if (isYesterday) return '昨天 $hh:$mm';

    return '${time.month}/${time.day} $hh:$mm';
  }

  /// Formats a message clock stamp (`HH:mm`).
  static String formatClock(DateTime time) {
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// Resolves a [RedPacketInfo] into its visual [RedPacketKind].
  static RedPacketKind redPacketKind(RedPacketInfo rp) {
    if (rp.mode == 'phrase') return RedPacketKind.phrase;
    if (rp.mode == 'cipher' || rp.mode == 'image') return RedPacketKind.cipher;
    if (rp.mode == 'guess') return RedPacketKind.guess;
    return rp.kind == 'fixed' ? RedPacketKind.normal : RedPacketKind.lucky;
  }

  /// Resolves a [RedPacketInfo] into its visual [RedPacketStatus].
  static RedPacketStatus redPacketStatus(RedPacketInfo rp) {
    if (rp.claimedByMe) return RedPacketStatus.claimed;
    if (rp.isExhausted) return RedPacketStatus.exhausted;
    if (rp.isExpired) return RedPacketStatus.expired;
    return RedPacketStatus.active;
  }

  /// Builds a concise footer label for [RedPacketCard].
  static String redPacketRemainingText(RedPacketInfo rp) {
    if (rp.isExpired) return '已过期';
    if (!rp.hasCountLimit) {
      return rp.openedCount > 0 ? '已拆 ${rp.openedCount} 人' : '站内红包';
    }
    if (rp.isExhausted) return '已领完 · ${rp.totalCount}份';
    return '剩 ${rp.remainingCount}/${rp.totalCount} 份';
  }

  /// Builds a concise subtitle for [RedPacketCard].
  static String redPacketSubtitle(RedPacketInfo rp) {
    if (rp.claimedByMe) {
      final mine = rp.myClaimAmount;
      return mine != null && mine > 0
          ? '已领 ${formatCoins(mine)} D币 · 查看手气榜'
          : '已拆开 · 查看详情';
    }
    if (rp.isExhausted) return '已被领完 · 看看谁是手气王';
    if (rp.isExpired) return '红包已过期';
    if (rp.mode == 'phrase') {
      if (rp.phrase != null && rp.phrase!.isNotEmpty) {
        return '口令：「${rp.phrase}」';
      }
      return '点下方一键复读即可拆开';
    }
    if (rp.mode == 'cipher' || rp.mode == 'image') return '解开密语领奖励';
    return '点击拆开拼手气';
  }
}
