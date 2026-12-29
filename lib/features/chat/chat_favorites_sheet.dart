import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';

Future<void> showChatFavoritesSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => const _ChatFavoritesSheet(),
  );
}

class _ChatFavoritesSheet extends ConsumerStatefulWidget {
  const _ChatFavoritesSheet();

  @override
  ConsumerState<_ChatFavoritesSheet> createState() =>
      _ChatFavoritesSheetState();
}

class _ChatFavoritesSheetState extends ConsumerState<_ChatFavoritesSheet> {
  late Future<List<Map<String, dynamic>>> _request;

  @override
  void initState() {
    super.initState();
    _request = ref.read(jinhuanApiClientProvider).getChatFavorites();
  }

  Future<void> _remove(int id) async {
    try {
      await ref.read(jinhuanApiClientProvider).removeChatFavorite(id);
      if (!mounted) return;
      setState(() {
        _request = ref.read(jinhuanApiClientProvider).getChatFavorites();
      });
    } catch (error) {
      if (!mounted) return;
      JinhuanToast.show(
        context,
        error is JinhuanApiException ? error.message : '取消收藏失败，请重试',
        type: JinhuanToastType.error,
      );
    }
  }

  Future<void> _openMedia(int id) async {
    try {
      final images = await ref
          .read(jinhuanApiClientProvider)
          .getChatFavoriteMedia(id);
      if (!mounted) return;
      final viewableImages = images.where((image) => image.hasImage).toList();
      if (viewableImages.isEmpty) {
        JinhuanToast.show(context, '这条收藏没有可查看的图片');
        return;
      }
      await showJinhuanImageViewer(context, images: viewableImages);
    } catch (error) {
      if (!mounted) return;
      JinhuanToast.show(
        context,
        error is JinhuanApiException ? error.message : '图片加载失败，请重试',
        type: JinhuanToastType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return FractionallySizedBox(
      heightFactor: 0.82,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(LucideIcons.bookmark, size: 18, color: p.primary),
                const SizedBox(width: 8),
                Text(
                  '消息收藏',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  '最多 100 条',
                  style: TextStyle(color: p.text3, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _request,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(
                      child: CircularProgressIndicator.adaptive(),
                    );
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: () => setState(() {
                          _request = ref
                              .read(jinhuanApiClientProvider)
                              .getChatFavorites();
                        }),
                        child: const Text('加载失败，点击重试'),
                      ),
                    );
                  }
                  final items = snapshot.data ?? const [];
                  if (items.isEmpty) {
                    return Center(
                      child: Text(
                        '长按聊天消息即可收藏',
                        style: TextStyle(color: p.text3),
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: p.line),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final id = (item['id'] as num?)?.toInt() ?? 0;
                      final unavailable = item['unavailable'] == true;
                      final body = (item['body'] ?? '').toString().trim();
                      final attachments = item['attachments'] is List
                          ? (item['attachments'] as List).length
                          : 0;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 3),
                        enabled: !unavailable,
                        title: Text(
                          unavailable
                              ? '原消息已不可用'
                              : body.isEmpty
                              ? '[图片消息]'
                              : body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: unavailable
                            ? null
                            : Text(
                                attachments > 0 ? '$attachments 个附件' : '文字消息',
                              ),
                        onTap: attachments > 0 ? () => _openMedia(id) : null,
                        trailing: IconButton(
                          tooltip: '取消收藏',
                          icon: const Icon(LucideIcons.trash2, size: 18),
                          onPressed: id > 0 ? () => _remove(id) : null,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
