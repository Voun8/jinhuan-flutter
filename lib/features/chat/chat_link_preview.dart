import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../../core/widgets/jinhuan_emoji_picker.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/chat_model.dart';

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
}) async {
  if (confirmExternal && _siteHost(uri.host) != _siteHost(siteHost ?? '')) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('打开站外链接'),
        content: Text('即将离开尽欢，访问 ${uri.host}。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('打开'),
          ),
        ],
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

final _previewProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, (int, int, Uri)>((ref, key) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(jinhuanApiClientProvider)
          .getChatLinkPreview(key.$1, key.$2, cancelToken: cancel);
    });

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
