import 'skin_css_cache_stub.dart'
    if (dart.library.io) 'skin_css_cache_io.dart' as impl;

/// 皮肤 CSS / 静态样式表的内存 + 磁盘缓存。
///
/// - `getImmutable`：按内容 SHA-256 哈希永久缓存社区皮肤 CSS。
/// - `getStaleWhileRevalidate`：优先立即返回本地缓存，并在后台静默拉新回写。
abstract final class SkinCssCache {
  /// 读取不可变资源（如按 SHA-256 索引的社区皮肤 CSS）。
  static Future<String> getImmutable(
    String key,
    Future<String> Function() fetch,
  ) => impl.getImmutableSkinCss(key, fetch);

  /// 读取可变更静态资源（命中缓存立即返回，每会话后台静默更新一次）。
  static Future<String> getStaleWhileRevalidate(
    String key,
    Future<String> Function() fetch,
  ) => impl.getStaleWhileRevalidateSkinCss(key, fetch);
}
