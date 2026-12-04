String normalizeChatShare(String body) =>
    body.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();

class ChatDrawShare {
  const ChatDrawShare._(
    this.id,
    this.rarity,
    this.score,
    this.headline,
    this.metadata,
    this.talents,
    this.note,
  );

  final String id;
  final String rarity;
  final int score;
  final String headline;
  final String metadata;
  final String talents;
  final String note;

  static final _pattern = RegExp(
    r'^\[draw-card:v1:([a-f0-9]{16}):(N|R|SR|SSR|UR):[a-z]{2,16}:(\d{1,3})\]\n'
    r'([^\n]{1,120})\n([^\n]{1,140})\n([^\n]{0,200})(?:\n([\s\S]{0,200}))?$',
  );

  static ChatDrawShare? parse(String body) {
    if (body.length > 900) return null;
    final match = _pattern.firstMatch(normalizeChatShare(body));
    if (match == null) return null;
    final score = int.parse(match[3]!);
    if (score > 100) return null;
    return ChatDrawShare._(
      match[1]!,
      match[2]!,
      score,
      match[4]!,
      match[5]!,
      match[6]!,
      match[7]?.trim() ?? '',
    );
  }
}
