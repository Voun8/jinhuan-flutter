import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_motion.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/chat_model.dart';
import '../../data/models/gallery_model.dart';
import '../../core/network/jinhuan_api_chat_ext.dart';

final _linkPattern = RegExp(jinhuanHttpLink);
final _publicHost = RegExp(r'^[a-z0-9.-]+\.[a-z0-9.-]+$', caseSensitive: false);
final _hostLetter = RegExp(r'[a-z]', caseSensitive: false);
final _platformLinks = <RegExp>[
  RegExp(
    r'^https://(?:(?:www\.)?(?:x|twitter)\.com|mobile\.twitter\.com)/(?:[A-Za-z0-9_]{1,30}|i/web)/status/\d{5,25}(?:/(?:photo|video)/\d)?/?$',
  ),
  RegExp(
    r'^https://(?:www\.)?tiktok\.com/@[\w.-]+/(?:video|photo)/\d{5,25}/?$',
  ),
  RegExp(
    r'^https://(?:(?:www\.)?instagram\.com|instagr\.am)/(?:[A-Za-z0-9_.]{1,30}/)?(?:p|reels?|tv)/[A-Za-z0-9_-]{5,40}/?$',
  ),
  RegExp(
    r'^https://(?:(?:(?:www\.|jingxuan\.)?douyin\.com|www\.iesdouyin\.com)/(?:m/|share/)?(?:video|note)/\d{5,25}|v\.douyin\.com/[A-Za-z0-9_-]{4,40})/?$',
  ),
  RegExp(
    r'^https://(?:(?:www\.)?weibo\.com/(?:\d{4,20}/[A-Za-z0-9]{5,25}|2/detail/\d{5,25})|m\.weibo\.(?:cn|com)/(?:detail|status)/[A-Za-z0-9]{5,25})/?$',
  ),
  RegExp(
    r'^https://(?:(?:(?:www\.|m\.)?bilibili\.com)/video/(?:BV[A-Za-z0-9]{10}|av[1-9]\d{0,19})|b23\.tv/[A-Za-z0-9_-]{1,32})/?$',
  ),
];

class ChatPlatformLink {
  const ChatPlatformLink({
    required this.index,
    required this.uri,
    required this.provider,
  });

  final int index;
  final Uri uri;
  final String provider;
}

Iterable<ChatPlatformLink> chatSocialLinks(String text) sync* {
  var index = 0;
  final seen = <Uri>{};
  for (final match in _linkPattern.allMatches(text)) {
    final uri = Uri.tryParse(match[0]!)?.removeFragment();
    if (uri == null ||
        !uri.hasScheme ||
        uri.scheme.toLowerCase() != 'https' ||
        !_platformLinks.any(
          (pattern) => pattern.hasMatch(
            uri.replace(query: '').toString().replaceFirst(RegExp(r'\?$'), ''),
          ),
        ) ||
        !seen.add(uri)) {
      continue;
    }
    final provider = switch (uri.host.toLowerCase()) {
      'x.com' ||
      'www.x.com' ||
      'twitter.com' ||
      'www.twitter.com' ||
      'mobile.twitter.com' => 'x',
      'douyin.com' ||
      'www.douyin.com' ||
      'jingxuan.douyin.com' ||
      'www.iesdouyin.com' ||
      'v.douyin.com' => 'douyin',
      'weibo.com' ||
      'www.weibo.com' ||
      'm.weibo.cn' ||
      'm.weibo.com' => 'weibo',
      'instagram.com' || 'www.instagram.com' || 'instagr.am' => 'instagram',
      _ => '',
    };
    if (provider.isNotEmpty) {
      yield ChatPlatformLink(index: index++, uri: uri, provider: provider);
    }
    if (index == 2) break;
  }
}

Iterable<ChatPlatformLink> chatBilibiliLinks(String text) sync* {
  var index = 0;
  final seen = <Uri>{};
  for (final match in _linkPattern.allMatches(text)) {
    final uri = Uri.tryParse(match[0]!)?.removeFragment();
    if (uri == null ||
        !_platformLinks.last.hasMatch(
          uri.replace(query: '').toString().replaceFirst(RegExp(r'\?$'), ''),
        ) ||
        !seen.add(uri)) {
      continue;
    }
    yield ChatPlatformLink(index: index++, uri: uri, provider: 'bilibili');
    if (index == 2) break;
  }
}

String stripChatSocialLinks(String text) {
  var clean = text;
  for (final link in [...chatSocialLinks(text), ...chatBilibiliLinks(text)]) {
    clean = clean.replaceAll(link.uri.toString(), '');
  }
  return clean
      .replaceAll(RegExp(r'复制此链接[\s\S]*$'), '')
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

String _siteHost(String host) => host
    .toLowerCase()
    .replaceFirst(RegExp(r'\.$'), '')
    .replaceFirst(RegExp(r'^www\.'), '');

/// 与站点索引顺序保持一致，再排除直链图片。
Iterable<({int index, Uri uri})> chatWebLinks(
  ChatMessage message,
  String siteHost,
) sync* {
  if (message.id <= 0 || message.deleted || message.redPacket != null) return;
  final distinct = <Uri>{};
  final linkedImage = Uri.tryParse(message.linkedImage ?? '')?.removeFragment();
  for (final match in _linkPattern.allMatches(message.body)) {
    final address = match[0]!;
    final uri = Uri.tryParse(address)?.removeFragment();
    if (uri == null ||
        address.length > 2048 ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        !_publicHost.hasMatch(uri.host) ||
        !_hostLetter.hasMatch(uri.host) ||
        _siteHost(uri.host) == _siteHost(siteHost) ||
        _platformLinks.any(
          (pattern) => pattern.hasMatch(
            uri.replace(query: '').toString().replaceFirst(RegExp(r'\?$'), ''),
          ),
        ) ||
        !distinct.add(uri)) {
      continue;
    }
    if (uri != linkedImage) yield (index: distinct.length - 1, uri: uri);
    if (distinct.length == 2) break;
  }
}

Future<void> openChatLink(
  BuildContext context,
  Uri uri, {
  bool confirmExternal = false,
  String? siteHost,
  ValueChanged<bool>? onConfirmPreferenceChanged,
}) async {
  if (confirmExternal && _siteHost(uri.host) != _siteHost(siteHost ?? '')) {
    final confirmed = await showJinhuanDialog<bool>(
      context,
      builder: (dialog) => _ExternalLinkDialog(
        uri: uri,
        onPreferenceChanged: onConfirmPreferenceChanged,
      ),
    );
    if (confirmed != true || !context.mounted) return;
  }
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Exception catch (error) {
    debugPrint('打开外链失败 ($uri): $error');
  }
  if (!opened && context.mounted) {
    JinhuanToast.show(context, '无法打开链接');
  }
}

class _ExternalLinkDialog extends StatefulWidget {
  const _ExternalLinkDialog({required this.uri, this.onPreferenceChanged});

  final Uri uri;
  final ValueChanged<bool>? onPreferenceChanged;

  @override
  State<_ExternalLinkDialog> createState() => _ExternalLinkDialogState();
}

class _ExternalLinkDialogState extends State<_ExternalLinkDialog> {
  bool _copied = false;
  bool _skipNextTime = false;

  bool get _secure => widget.uri.scheme.toLowerCase() == 'https';

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final accent = _secure ? p.primary : p.gold;
    final schemeLabel = _secure ? 'HTTPS' : 'HTTP 未加密';
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: p.line),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 26,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: p.isDark ? .18 : .12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        _secure
                            ? Icons.open_in_new_rounded
                            : Icons.warning_amber_rounded,
                        color: accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 11),
                    const Expanded(
                      child: Text(
                        '即将离开尽欢',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '你将访问尽欢之外的网站，请确认链接来源可靠。',
                  style: TextStyle(
                    color: p.text2,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.surface2,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.line),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.uri.host,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                schemeLabel,
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: widget.uri.toString()),
                                );
                                if (mounted) setState(() => _copied = true);
                              },
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 30),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(_copied ? '已复制' : '复制'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Text(
                              widget.uri.toString(),
                              style: TextStyle(
                                color: p.text2,
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!_secure) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: p.goldSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.lock_open_rounded, size: 15, color: p.gold),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '此链接使用未加密 HTTP，内容可能被窃听或篡改。',
                            style: TextStyle(color: p.gold, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                InkWell(
                  onTap: () {
                    setState(() => _skipNextTime = !_skipNextTime);
                    widget.onPreferenceChanged?.call(!_skipNextTime);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Checkbox(
                          value: _skipNextTime,
                          onChanged: (value) {
                            final next = value ?? false;
                            setState(() => _skipNextTime = next);
                            widget.onPreferenceChanged?.call(!next);
                          },
                          visualDensity: VisualDensity.compact,
                          activeColor: p.primary,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '下次打开站外链接不再确认',
                          style: TextStyle(color: p.text2, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('取消'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _secure ? p.primary : p.gold,
                            foregroundColor: _secure
                                ? p.primaryInk
                                : Colors.white,
                          ),
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('继续打开'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final _previewProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, (int, int, Uri)>((ref, key) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(jinhuanApiClientProvider)
          .getChatLinkPreview(key.$1, key.$2, cancelToken: cancel);
    });

final _socialPreviewProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, (int, int)>((ref, key) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(jinhuanApiClientProvider)
          .getChatSocialPreview(key.$1, key.$2, cancelToken: cancel);
    });

final _bilibiliPreviewProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, (int, int)>((ref, key) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(jinhuanApiClientProvider)
          .getChatBilibiliPreview(key.$1, key.$2, cancelToken: cancel);
    });

Future<String?>? _biliCookieFuture;

Future<String?> _getBiliCookie() async {
  final existing = _biliCookieFuture;
  if (existing != null) return existing;
  final future = _requestBiliCookie();
  _biliCookieFuture = future.then((cookie) {
    if (cookie == null || cookie.isEmpty) _biliCookieFuture = null;
    return cookie;
  });
  return _biliCookieFuture!;
}

// 请求指纹接口，获取 API 请求所需的进程级 Cookie。
Future<String?> _requestBiliCookie() async {
  try {
    final res =
        await Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 6),
            sendTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 6),
          ),
        ).get<dynamic>(
          'https://api.bilibili.com/x/frontend/finger/spi',
          options: Options(headers: _biliHeaders(null)),
        );
    final body = res.data;
    final data = body is Map ? body['data'] : null;
    final b3 = data is Map ? data['b_3']?.toString().trim() : null;
    final b4 = data is Map ? data['b_4']?.toString().trim() : null;
    if (b3 == null || b3.isEmpty || b4 == null || b4.isEmpty) return null;
    return 'buvid3=$b3; buvid4=$b4';
  } catch (_) {
    return null;
  }
}

String? _upgradeHttps(String? url) {
  if (url == null || !url.startsWith('http://')) return url;
  return 'https://${url.substring(7)}';
}

Map<String, String> _biliHeaders(String? cookie) => {
  'User-Agent': kJinhuanBrowserUserAgent,
  'Referer': 'https://www.bilibili.com/',
  if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
};

class _BilibiliVideoRef {
  const _BilibiliVideoRef({this.bvid, this.aid, this.page = 1});

  final String? bvid;
  final String? aid;
  final int page;

  static _BilibiliVideoRef? parse(Uri uri) {
    final pathMatch = RegExp(
      r'/video/(BV[A-Za-z0-9]+|av\d+)',
      caseSensitive: false,
    ).firstMatch(uri.path);
    String? bvid;
    String? aid;
    final pathId = pathMatch?.group(1);
    if (pathId != null) {
      if (pathId.toLowerCase().startsWith('av')) {
        aid = pathId.substring(2);
      } else {
        bvid = pathId;
      }
    } else {
      final queryBvid = uri.queryParameters['bvid'];
      final queryAid = uri.queryParameters['aid'];
      if (queryBvid != null &&
          RegExp(r'^BV[A-Za-z0-9]+$').hasMatch(queryBvid)) {
        bvid = queryBvid;
      } else if (queryAid != null && RegExp(r'^\d+$').hasMatch(queryAid)) {
        aid = queryAid;
      }
    }
    if (bvid == null && aid == null) return null;
    final parsedPage = int.tryParse(uri.queryParameters['p'] ?? '');
    return _BilibiliVideoRef(
      bvid: bvid,
      aid: aid,
      page: parsedPage != null && parsedPage >= 1 ? parsedPage : 1,
    );
  }
}

class ChatLinkPreviews extends ConsumerWidget {
  const ChatLinkPreviews({
    super.key,
    required this.message,
    required this.width,
    required this.alignRight,
    required this.onOpen,
  });

  final ChatMessage message;
  final double width;
  final bool alignRight;
  final ValueChanged<Uri> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final siteHost = Uri.parse(ref.watch(jinhuanApiClientProvider).serverOrigin)
        .host;
    return Column(
      crossAxisAlignment: alignRight
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        for (final link in chatSocialLinks(message.body))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _ChatSocialCard(
              messageId: message.id,
              index: link.index,
              uri: link.uri,
              provider: link.provider,
              width: width,
              onOpen: onOpen,
            ),
          ),
        for (final link in chatBilibiliLinks(message.body))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _ChatBilibiliCard(
              messageId: message.id,
              index: link.index,
              uri: link.uri,
              width: width,
              onOpen: onOpen,
            ),
          ),
        for (final link in chatWebLinks(message, siteHost))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _ChatLinkCard(
              messageId: message.id,
              index: link.index,
              uri: link.uri,
              width: width,
              onOpen: onOpen,
            ),
          ),
      ],
    );
  }
}

class _ChatSocialCard extends ConsumerWidget {
  const _ChatSocialCard({
    required this.messageId,
    required this.index,
    required this.uri,
    required this.provider,
    required this.width,
    required this.onOpen,
  });

  final int messageId;
  final int index;
  final Uri uri;
  final String provider;
  final double width;
  final ValueChanged<Uri> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(jinhuanApiClientProvider);
    final state = ref.watch(_socialPreviewProvider((messageId, index)));
    final data = state.value;
    final rawMedia = data?['media'];
    final media = rawMedia is List
        ? rawMedia.whereType<Map>().toList()
        : const <Map>[];
    final caption = data?['description']?.toString().trim() ?? '';
    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xff101113),
        borderRadius: BorderRadius.circular(14),
      ),
      child: state.isLoading && data == null
          ? const SizedBox(
              height: 96,
              child: Center(
                child: JinhuanImageDotsLoading(
                  dotSize: 5,
                  gap: 4,
                  backdropColor: Color(0x33111111),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  caption.isEmpty ? '$provider 分享' : caption,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                if (media.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: media.length == 1 ? 160 : 116,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: media.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (_, mediaIndex) => _SocialMediaThumb(
                        item: media[mediaIndex],
                        index: mediaIndex,
                        messageId: messageId,
                        linkIndex: index,
                        api: api,
                      ),
                    ),
                  ),
                ],
                if (media.isEmpty && data == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      '预览暂不可用，仍可打开原链接。',
                      style: TextStyle(color: Colors.white70, fontSize: 11.5),
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => onOpen(uri),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                        minimumSize: const Size(0, 28),
                        padding: EdgeInsets.zero,
                      ),
                      child: const Text(
                        '原链接 ↗',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () async {
                        try {
                          final id = await api.convertChatSocialToPost(
                            messageId,
                          );
                          if (context.mounted) {
                            JinhuanToast.show(
                              context,
                              id > 0 ? '已转成帖子' : '暂时无法转成帖子',
                            );
                          }
                        } catch (_) {
                          if (context.mounted) {
                            JinhuanToast.show(context, '暂时无法转成帖子');
                          }
                        }
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: .12),
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: const Text(
                        '转成帖子',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _ChatBilibiliCard extends ConsumerStatefulWidget {
  const _ChatBilibiliCard({
    required this.messageId,
    required this.index,
    required this.uri,
    required this.width,
    required this.onOpen,
  });

  final int messageId;
  final int index;
  final Uri uri;
  final double width;
  final ValueChanged<Uri> onOpen;

  @override
  ConsumerState<_ChatBilibiliCard> createState() => _ChatBilibiliCardState();
}

class _ChatBilibiliCardState extends ConsumerState<_ChatBilibiliCard> {
  Map<String, dynamic>? _meta;
  _BilibiliVideoRef? _videoRef;
  bool _loading = true;
  bool _resolvingPlay = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      var videoRef = _BilibiliVideoRef.parse(widget.uri);
      if (videoRef == null) {
        try {
          final preview = await ref.read(
            _bilibiliPreviewProvider((widget.messageId, widget.index)).future,
          );
          final embed = preview['embed'];
          final target = embed is Map ? embed['url']?.toString() : null;
          final embedUri = target == null ? null : Uri.tryParse(target);
          if (embedUri != null) videoRef = _BilibiliVideoRef.parse(embedUri);
        } catch (_) {
          // 后端预览失败时继续使用原链接解析。
        }
      }
      if (videoRef == null) {
        final redirected =
            await Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                sendTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 8),
                followRedirects: true,
              ),
            ).get<dynamic>(
              widget.uri.toString(),
              options: Options(
                headers: {'User-Agent': kJinhuanBrowserUserAgent},
              ),
            );
        videoRef = _BilibiliVideoRef.parse(redirected.realUri);
      }
      if (videoRef == null) throw Exception('无效视频地址');
      final cookie = await _getBiliCookie();
      final query = <String, String>{
        if (videoRef.bvid != null) 'bvid': videoRef.bvid!,
        if (videoRef.aid != null) 'aid': videoRef.aid!,
      };
      final res =
          await Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
            ),
          ).get<dynamic>(
            'https://api.bilibili.com/x/web-interface/view',
            queryParameters: query,
            options: Options(headers: _biliHeaders(cookie)),
          );
      final body = res.data;
      final data = body is Map ? body['data'] : null;
      if (body is! Map || body['code'] != 0 || data is! Map) {
        throw Exception('视频信息不可用');
      }
      if (mounted) {
        setState(() {
          _meta = Map<String, dynamic>.from(data);
          _videoRef = videoRef;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '预览暂不可用';
        });
      }
    }
  }

  Future<void> _play() async {
    if (_resolvingPlay) return;
    final meta = _meta;
    if (meta == null) {
      JinhuanToast.show(context, '预览未就绪，请点右上角原链接');
      return;
    }
    setState(() => _resolvingPlay = true);
    try {
      final pages = meta['pages'] is List ? meta['pages'] as List : const [];
      final pageIndex = (_videoRef?.page ?? 1) - 1;
      final selectedPage = pageIndex >= 0 && pageIndex < pages.length
          ? pages[pageIndex]
          : null;
      final firstPage = pages.isNotEmpty ? pages.first : null;
      final cid = selectedPage is Map && selectedPage['cid'] != null
          ? selectedPage['cid']
          : firstPage is Map && firstPage['cid'] != null
          ? firstPage['cid']
          : meta['cid'];
      if (cid == null) throw Exception('分 P 信息不可用');
      final cookie = await _getBiliCookie();
      final q = <String, dynamic>{
        'qn': 64,
        'fnval': 1,
        'platform': 'html5',
        'high_quality': 1,
        if (_videoRef?.bvid != null) 'bvid': _videoRef!.bvid,
        if (_videoRef?.aid != null) 'aid': _videoRef!.aid,
        if (_videoRef == null && meta['bvid'] != null) 'bvid': meta['bvid'],
        if (_videoRef == null && meta['aid'] != null) 'aid': meta['aid'],
        'cid': cid,
      };
      final res =
          await Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
            ),
          ).get<dynamic>(
            'https://api.bilibili.com/x/player/playurl',
            queryParameters: q,
            options: Options(headers: _biliHeaders(cookie)),
          );
      final body = res.data;
      if (body is! Map || body['code'] != 0) throw Exception('播放地址不可用');
      final playerData = body['data'];
      final durl = playerData is Map ? playerData['durl'] : null;
      final mp4 = durl is List && durl.isNotEmpty
          ? _upgradeHttps(
              durl.first is Map ? durl.first['url']?.toString() : null,
            )
          : null;
      if (mp4 == null || !mounted) throw Exception('播放地址不可用');
      final cover = _upgradeHttps(_meta?['pic']?.toString()) ?? '';
      showJinhuanImageViewer(
        context,
        images: [
          MemeMediaItem(url: cover, thumbnail: cover, videoUrl: mp4, kind: 'v'),
        ],
      );
    } catch (_) {
      if (mounted) {
        JinhuanToast.show(context, '视频暂无法站内播放，请点右上角原链接');
      }
    } finally {
      if (mounted) setState(() => _resolvingPlay = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _meta?['title']?.toString() ?? (_error ?? '哔哩哔哩视频');
    final cover = _upgradeHttps(_meta?['pic']?.toString());
    final owner = _meta?['owner'] is Map
        ? (_meta!['owner'] as Map)['name']?.toString().trim() ?? ''
        : '';
    final durationValue = _meta?['duration'];
    final durationSeconds = durationValue is num
        ? durationValue.toInt()
        : int.tryParse(durationValue?.toString() ?? '') ?? 0;
    final duration = durationSeconds > 0
        ? '${durationSeconds ~/ 60}:${(durationSeconds % 60).toString().padLeft(2, '0')}'
        : '';
    final authorInfo = [
      if (owner.isNotEmpty) owner,
      if (duration.isNotEmpty) duration,
    ].join(' · ');
    return GestureDetector(
      onTap: _play,
      child: Container(
        width: widget.width,
        height: widget.width * 9 / 16,
        decoration: BoxDecoration(
          color: const Color(0xff25282d),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (cover != null && cover.isNotEmpty)
              Image(
                image: NetworkImage(
                  cover,
                  headers: jinhuanMediaHeadersFor(cover, isVideo: false),
                ),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xcc000000)],
                ),
              ),
            ),
            Center(
              child: _loading
                  ? const JinhuanImageDotsLoading(
                      dotSize: 5,
                      gap: 4,
                      backdropColor: Color(0x33111111),
                    )
                  : _resolvingPlay
                  ? const SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      Icons.play_circle_fill_rounded,
                      color: Colors.white,
                      size: 44,
                    ),
            ),
            Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (authorInfo.isNotEmpty)
                      Text(
                        authorInfo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10.5,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 2,
              right: 2,
              child: TextButton(
                onPressed: () => widget.onOpen(widget.uri),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.black.withValues(alpha: .42),
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: const Text('原链接', style: TextStyle(fontSize: 11)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SocialMediaThumb extends StatelessWidget {
  const _SocialMediaThumb({
    required this.item,
    required this.index,
    required this.messageId,
    required this.linkIndex,
    required this.api,
  });

  final Map item;
  final int index;
  final int messageId;
  final int linkIndex;
  final JinhuanApiClient api;

  @override
  Widget build(BuildContext context) {
    final isVideo = item['kind']?.toString() == 'video';
    final path =
        '/api/chat/messages/$messageId/preview/media/$index?index=$linkIndex';
    final url = '${api.serverOrigin}$path';
    final hasPoster =
        !isVideo || (item['poster']?.toString().isNotEmpty ?? false);
    final posterUrl = isVideo ? (hasPoster ? '$url&poster=1' : null) : url;
    final media = MemeMediaItem(
      url: posterUrl ?? url,
      thumbnail: posterUrl ?? url,
      videoUrl: isVideo ? url : null,
      kind: isVideo ? 'v' : 'i',
      width: (item['width'] as num?)?.toInt() ?? 800,
      height: (item['height'] as num?)?.toInt() ?? 600,
    );
    final image = posterUrl == null
        ? null
        : jinhuanCachedProvider(
            posterUrl,
            headers: jinhuanMediaHeadersFor(
              posterUrl,
              serverOrigin: api.serverOrigin,
              sessionCookie: api.sessionCookie,
              isVideo: false,
            ),
          );
    return GestureDetector(
      onTap: () => showJinhuanImageViewer(context, images: [media]),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 180,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null)
                Image(
                  image: image,
                  fit: BoxFit.cover,
                  frameBuilder: (_, child, frame, _) => frame == null
                      ? const Center(
                          child: JinhuanImageDotsLoading(
                            dotSize: 5,
                            gap: 4,
                            backdropColor: Color(0x66101113),
                          ),
                        )
                      : child,
                  errorBuilder: (_, _, _) => const ColoredBox(
                    color: Color(0xff1b1d20),
                    child: Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        color: Colors.white54,
                      ),
                    ),
                  ),
                )
              else
                const ColoredBox(color: Color(0xff1b1d20)),
              if (isVideo)
                const Center(
                  child: Icon(
                    Icons.play_circle_fill_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatLinkCard extends ConsumerWidget {
  const _ChatLinkCard({
    required this.messageId,
    required this.index,
    required this.uri,
    required this.width,
    required this.onOpen,
  });

  final int messageId;
  final int index;
  final Uri uri;
  final double width;
  final ValueChanged<Uri> onOpen;

  ImageProvider<Object> _buildCoverImageProvider(
    BuildContext context,
    String coverUrl,
    JinhuanApiClient api,
  ) {
    final headers = kIsWeb
        ? null
        : jinhuanMediaHeadersFor(
            coverUrl,
            serverOrigin: api.serverOrigin,
            sessionCookie: api.sessionCookie,
          );
    final base = NetworkImage(coverUrl, headers: headers);
    if (kIsWeb) return base;
    final decodePx =
        (((56 * MediaQuery.devicePixelRatioOf(context)).ceil() + 63) ~/ 64) *
        64;
    final clamped = decodePx.clamp(64, 256);
    return ResizeImage(
      base,
      width: clamped,
      height: clamped,
      policy: ResizeImagePolicy.fit,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.jinhuan;
    final data = ref.watch(_previewProvider((messageId, index, uri))).value;
    final source = {
      if (data?['siteName'] case String text when text.isNotEmpty) text,
      if (data?['host'] case String text when text.isNotEmpty)
        text
      else
        uri.host,
      if (data?['published'] case String text when text.isNotEmpty) text,
    }.join(' · ');
    final title = data?['title'];
    final description = data?['description'];
    final cover =
        '/api/chat/messages/$messageId/preview/link/cover?index=$index';
    final api = ref.watch(jinhuanApiClientProvider);
    return SizedBox(
      width: width,
      child: Material(
        color: p.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onOpen(uri),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.text3, fontSize: 11.5),
                      ),
                      Text(
                        title is String && title.isNotEmpty ? title : uri.host,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.text,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (description is String && description.isNotEmpty)
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.text2, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                if (data?['cover'] == cover)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image(
                        // 外链预览封面直连网络并按 56dp 下采样，不再写入 jinhuanMediaCache 磁盘目录。
                        image: _buildCoverImageProvider(
                          context,
                          '${api.serverOrigin}$cover',
                          api,
                        ),
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
