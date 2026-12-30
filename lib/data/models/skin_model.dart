class SkinComponentSpec {
  const SkinComponentSpec({
    required this.kind,
    this.file,
    this.sha256,
    this.mimeType,
    this.slice,
    this.styleCss,
    this.styleSha256,
    this.width,
    this.height,
  });

  final String kind; // 'bubble' | 'title' | 'badge' | 'reply' | 'frame'
  final String? file;
  final String? sha256;
  final String? mimeType;
  final List<int>? slice; // [top, right, bottom, left] for 9-slice
  final String? styleCss;
  final String? styleSha256;
  final int? width;
  final int? height;

  /// 按动态 `origin` 解析图片地址（兼容自定义/测试服务器域名）。
  String? imageUrlFor(String origin) {
    if (sha256 != null &&
        sha256!.isNotEmpty &&
        (mimeType == null || mimeType!.startsWith('image/'))) {
      final cleanOrigin = origin.endsWith('/')
          ? origin.substring(0, origin.length - 1)
          : origin;
      return '$cleanOrigin/api/community-skins/image/$sha256';
    }
    return null;
  }

  /// 默认指向 `https://52dmeme.com` 的图片地址（便于无 origin 上下文处回退）。
  String? get imageUrl => imageUrlFor('https://52dmeme.com');

  SkinComponentSpec copyWith({
    String? kind,
    String? file,
    String? sha256,
    String? mimeType,
    List<int>? slice,
    String? styleCss,
  }) {
    return SkinComponentSpec(
      kind: kind ?? this.kind,
      file: file ?? this.file,
      sha256: sha256 ?? this.sha256,
      mimeType: mimeType ?? this.mimeType,
      slice: slice ?? this.slice,
      styleCss: styleCss ?? this.styleCss,
      styleSha256: styleSha256,
      width: width,
      height: height,
    );
  }

  factory SkinComponentSpec.fromJson(String kind, Map<String, dynamic> json) {
    final rawSlice = json['slice'];
    return SkinComponentSpec(
      kind: kind,
      file: json['file']?.toString(),
      sha256: json['sha256']?.toString(),
      mimeType: json['type']?.toString(),
      slice: rawSlice is List
          ? rawSlice.whereType<num>().map((e) => e.toInt()).toList()
          : null,
      styleCss:
          (json['styleCss'] ??
                  switch (json['style']) {
                    final String style => style,
                    _ => null,
                  })
              ?.toString(),
      styleSha256: switch (json['style']) {
        {'sha256': final String hash} => hash,
        _ => null,
      },
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'kind': kind,
      if (sha256 != null) 'sha256': sha256,
      if (mimeType != null) 'type': mimeType,
      if (file != null) 'file': file,
      if (slice != null) 'slice': slice,
      if (styleCss != null)
        'style': styleCss
      else if (styleSha256 != null)
        'style': {'sha256': styleSha256},
      if (width != null) 'width': width,
      if (height != null) 'height': height,
    };
  }
}

class CommunitySkinItem {
  const CommunitySkinItem({
    required this.id,
    required this.name,
    required this.author,
    this.github,
    this.license = 'CC-BY-4.0',
    this.category = 'builtin',
    this.tags = const [],
    this.description = '',
    this.previewColors = const [0xFF1F6B4F, 0xFFB7CE78],
    this.textColor = 0xFF172D25,
    this.borderColor,
    this.iconEmoji = '✨',
    this.unlocked = true,
    this.priceCoins = 0,
    this.components = const {},
  });

  final String id;
  final String name;
  final String author;
  final String? github;
  final String license;
  final String category; // 'builtin' | 'community' | 'accessory'
  final List<String> tags;
  final String description;
  final List<int> previewColors;
  final int textColor;
  final int? borderColor;
  final String iconEmoji;
  final bool unlocked;
  final int priceCoins;
  final Map<String, SkinComponentSpec> components;

  CommunitySkinItem copyWith({
    String? id,
    String? name,
    String? author,
    String? github,
    String? license,
    String? category,
    List<String>? tags,
    String? description,
    List<int>? previewColors,
    int? textColor,
    int? borderColor,
    String? iconEmoji,
    bool? unlocked,
    int? priceCoins,
    Map<String, SkinComponentSpec>? components,
  }) {
    return CommunitySkinItem(
      id: id ?? this.id,
      name: name ?? this.name,
      author: author ?? this.author,
      github: github ?? this.github,
      license: license ?? this.license,
      category: category ?? this.category,
      tags: tags ?? this.tags,
      description: description ?? this.description,
      previewColors: previewColors ?? this.previewColors,
      textColor: textColor ?? this.textColor,
      borderColor: borderColor ?? this.borderColor,
      iconEmoji: iconEmoji ?? this.iconEmoji,
      unlocked: unlocked ?? this.unlocked,
      priceCoins: priceCoins ?? this.priceCoins,
      components: components ?? this.components,
    );
  }

  factory CommunitySkinItem.fromJson(Map<String, dynamic> json) {
    final rawComponents = json['components'];
    final parsedComponents = <String, SkinComponentSpec>{};
    if (rawComponents is Map<String, dynamic>) {
      for (final entry in rawComponents.entries) {
        if (entry.value is Map<String, dynamic>) {
          parsedComponents[entry.key] = SkinComponentSpec.fromJson(
            entry.key,
            entry.value as Map<String, dynamic>,
          );
        }
      }
    }
    final rawTags = json['tags'];
    final rawColors = json['previewColors'];
    return CommunitySkinItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['id'] ?? '未命名皮肤').toString(),
      author: (json['author'] ?? '尽欢社区').toString(),
      github: json['github']?.toString(),
      license: (json['license'] ?? 'CC-BY-4.0').toString(),
      category: (json['category'] ?? 'community').toString(),
      tags: rawTags is List
          ? rawTags.map((e) => e.toString()).toList()
          : const [],
      description: (json['description'] ?? '').toString(),
      previewColors: rawColors is List
          ? rawColors.whereType<num>().map((e) => e.toInt()).toList()
          : const [0xFF1F6B4F, 0xFFB7CE78],
      textColor: (json['textColor'] as num?)?.toInt() ?? 0xFF172D25,
      borderColor: (json['borderColor'] as num?)?.toInt(),
      iconEmoji: (json['iconEmoji'] ?? '✨').toString(),
      unlocked: json['unlocked'] != false,
      priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
      components: parsedComponents,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'author': author,
      if (github != null) 'github': github,
      'license': license,
      'category': category,
      'tags': tags,
      'description': description,
      'previewColors': previewColors,
      'textColor': textColor,
      if (borderColor != null) 'borderColor': borderColor,
      'iconEmoji': iconEmoji,
      'unlocked': unlocked,
      'priceCoins': priceCoins,
      'components': {
        for (final entry in components.entries) entry.key: entry.value.toJson(),
      },
    };
  }
}
