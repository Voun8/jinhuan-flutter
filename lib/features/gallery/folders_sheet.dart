import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/meme_artwork_card.dart';
import '../../data/models/gallery_model.dart';
import '../../data/repositories/gallery_repository.dart';

/// Modal bottom sheet for managing Meme Folders (收藏夹, up to 20)
/// and saving/removing a [MemePost] across folders.
class FoldersSheet extends ConsumerStatefulWidget {
  const FoldersSheet({
    super.key,
    this.postId,
    this.activeFilterFolderId,
    this.onFilterByFolder,
    this.onOpenPost,
  });

  /// When provided, opens in "save/remove this post across folders" mode.
  /// When null, opens in "browse & inspect all folders" mode.
  final int? postId;

  /// Currently active folder filter on [GalleryScreen] (if any).
  final int? activeFilterFolderId;

  /// Callback to filter [GalleryScreen] by a selected folder (or null to clear).
  final ValueChanged<int?>? onFilterByFolder;

  /// Callback when a saved meme inside a folder is tapped.
  final ValueChanged<MemePost>? onOpenPost;

  /// Opens [FoldersSheet] to save/remove [postId] across folders.
  static Future<void> showForPost(BuildContext context, int postId) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FoldersSheet(postId: postId),
    );
  }

  /// Opens [FoldersSheet] in browse/manage mode.
  static Future<void> showManager(
    BuildContext context, {
    int? activeFilterFolderId,
    ValueChanged<int?>? onFilterByFolder,
    ValueChanged<MemePost>? onOpenPost,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FoldersSheet(
        activeFilterFolderId: activeFilterFolderId,
        onFilterByFolder: onFilterByFolder,
        onOpenPost: onOpenPost,
      ),
    );
  }

  @override
  ConsumerState<FoldersSheet> createState() => _FoldersSheetState();
}

class _FoldersSheetState extends ConsumerState<FoldersSheet> {
  final TextEditingController _newFolderController = TextEditingController();
  bool _showCreateBar = false;
  int? _inspectingFolderId;

  @override
  void initState() {
    super.initState();
    _inspectingFolderId = widget.activeFilterFolderId;
  }

  @override
  void dispose() {
    _newFolderController.dispose();
    super.dispose();
  }

  void _handleCreateFolder() {
    final name = _newFolderController.text.trim();
    if (name.isEmpty) {
      JinhuanToast.show(
        context,
        '请输入收藏夹名称',
        type: JinhuanToastType.warning,
      );
      return;
    }
    final state = ref.read(galleryProvider);
    if (state.folders.length >= 20) {
      JinhuanToast.show(
        context,
        '最多只能创建 20 个收藏夹哦',
        type: JinhuanToastType.warning,
      );
      return;
    }
    ref.read(galleryProvider.notifier).createFolder(name);
    final updatedFolders = ref.read(galleryProvider).folders;
    final created = updatedFolders.isNotEmpty ? updatedFolders.last : null;

    // If opened for a specific post, automatically save the post into the newly created folder.
    if (widget.postId != null && created != null) {
      ref
          .read(galleryProvider.notifier)
          .toggleSaveToFolder(widget.postId!, created.id);
    } else if (created != null) {
      setState(() => _inspectingFolderId = created.id);
    }

    _newFolderController.clear();
    setState(() => _showCreateBar = false);
    HapticFeedback.lightImpact();
    JinhuanToast.show(
      context,
      widget.postId != null ? '已新建「$name」并存入该梗图' : '已新建收藏夹「$name」',
      type: JinhuanToastType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;
    final gallery = ref.watch(galleryProvider);
    final folders = gallery.folders;
    final isSaveMode = widget.postId != null;
    final targetPost = isSaveMode
        ? gallery.posts.where((e) => e.id == widget.postId).firstOrNull
        : null;

    final selectedFolderId =
        _inspectingFolderId ?? (folders.isNotEmpty ? folders.first.id : null);
    final inspectingFolder = folders
        .where((f) => f.id == selectedFolderId)
        .firstOrNull;
    final postsInInspectingFolder = inspectingFolder == null
        ? const <MemePost>[]
        : gallery.posts
              .where((post) => post.favFolderIds.contains(inspectingFolder.id))
              .toList();

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 14, 10),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isSaveMode
                          ? LucideIcons.bookmarkPlus
                          : LucideIcons.folderHeart,
                      size: 18,
                      color: p.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSaveMode ? '收藏到梗图夹' : '我的梗图收藏夹',
                          style: textTheme.titleLarge,
                        ),
                        Text(
                          '共 ${folders.length} / 20 个收藏夹',
                          style: JinhuanTheme.tabular(
                            textTheme.bodySmall?.copyWith(color: p.text3) ??
                                TextStyle(fontSize: 12, color: p.text3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: folders.length >= 20
                        ? null
                        : () => setState(() => _showCreateBar = !_showCreateBar),
                    icon: Icon(
                      _showCreateBar ? LucideIcons.x : LucideIcons.folderPlus,
                      size: 16,
                    ),
                    label: Text(_showCreateBar ? '取消' : '新建'),
                  ),
                ],
              ),
            ),

            // Target post mini preview in Save mode
            if (isSaveMode && targetPost != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.surface2,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.line),
                  ),
                  child: Row(
                    children: [
                      if (!targetPost.isTextOnly)
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: MemeArtworkBox(
                            imageUrl: targetPost.imageUrl,
                            artworkKey:
                                targetPost.artworkKey ?? 'meme_${targetPost.id}',
                            title: targetPost.title,
                            tags: targetPost.tags,
                            aspectRatio: 1,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        )
                      else
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: p.primarySoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            LucideIcons.quote,
                            size: 20,
                            color: p.primary,
                          ),
                        ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              targetPost.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              targetPost.favFolderIds.isEmpty
                                  ? '点击下方收藏夹即可存入'
                                  : '已存入 ${targetPost.favFolderIds.length} 个收藏夹',
                              style: textTheme.bodySmall?.copyWith(
                                color: targetPost.favFolderIds.isEmpty
                                    ? p.text3
                                    : p.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Inline Create Folder Bar
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newFolderController,
                        maxLength: 12,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _handleCreateFolder(),
                        decoration: const InputDecoration(
                          hintText: '输入新收藏夹名称（最多12字）',
                          counterText: '',
                          prefixIcon: Icon(LucideIcons.folderPlus, size: 17),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _handleCreateFolder,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      child: const Text('创建'),
                    ),
                  ],
                ),
              ),
              crossFadeState: _showCreateBar
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 180),
            ),

            Divider(height: 1, color: p.line),

            // Content body
            Flexible(
              child: isSaveMode
                  ? _buildSaveModeList(context, folders, targetPost, gallery)
                  : _buildManagerModeBody(
                      context,
                      folders,
                      inspectingFolder,
                      postsInInspectingFolder,
                      gallery,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaveModeList(
    BuildContext context,
    List<MemeFolder> folders,
    MemePost? targetPost,
    GalleryState gallery,
  ) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;

    if (folders.isEmpty) {
      return JinhuanEmptyState(
        compact: true,
        icon: LucideIcons.folderPlus,
        title: '还没有收藏夹',
        subtitle: '先建一个收藏夹，把心爱的梗图收进来吧',
        actionLabel: '新建收藏夹',
        onAction: () => setState(() => _showCreateBar = true),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
      itemCount: folders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, index) {
        final folder = folders[index];
        final isSaved =
            targetPost != null && targetPost.favFolderIds.contains(folder.id);
        final realCount = gallery.posts
            .where((post) => post.favFolderIds.contains(folder.id))
            .length;
        final displayCount = realCount > 0 ? realCount : folder.count;

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: targetPost == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(galleryProvider.notifier)
                        .toggleSaveToFolder(targetPost.id, folder.id);
                  },
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isSaved ? p.primarySoft : p.surface2,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSaved ? p.primary.withValues(alpha: 0.55) : p.line,
                  width: isSaved ? 1.3 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isSaved ? LucideIcons.folderCheck : LucideIcons.folder,
                    size: 19,
                    color: isSaved ? p.primary : p.text2,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          folder.name,
                          style: textTheme.titleSmall?.copyWith(
                            color: isSaved ? p.primary : p.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$displayCount 张梗图',
                          style: JinhuanTheme.tabular(
                            textTheme.bodySmall?.copyWith(color: p.text3) ??
                                TextStyle(fontSize: 12, color: p.text3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isSaved ? p.primary : p.surface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSaved ? p.primary : p.line,
                        width: 1.4,
                      ),
                    ),
                    child: isSaved
                        ? Icon(
                            LucideIcons.check,
                            size: 14,
                            color: p.primaryInk,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildManagerModeBody(
    BuildContext context,
    List<MemeFolder> folders,
    MemeFolder? inspectingFolder,
    List<MemePost> postsInFolder,
    GalleryState gallery,
  ) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;

    if (folders.isEmpty) {
      return JinhuanEmptyState(
        compact: true,
        icon: LucideIcons.folderPlus,
        title: '还没有收藏夹',
        subtitle: '点击右上角「新建」，按主题整理你的宝藏梗图',
        actionLabel: '新建收藏夹',
        onAction: () => setState(() => _showCreateBar = true),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Horizontal folder pill selector
        SizedBox(
          height: 58,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            itemCount: folders.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (ctx, index) {
              final folder = folders[index];
              final selected = inspectingFolder?.id == folder.id;
              final count = gallery.posts
                  .where((post) => post.favFolderIds.contains(folder.id))
                  .length;
              return JinhuanTagChip(
                label: folder.name,
                icon: selected ? LucideIcons.folderOpen : LucideIcons.folder,
                count: count,
                selected: selected,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _inspectingFolderId = folder.id);
                },
              );
            },
          ),
        ),

        // Selected folder action bar
        if (inspectingFolder != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '「${inspectingFolder.name}」 · ${postsInFolder.length} 条已存梗图',
                    style: textTheme.labelMedium?.copyWith(color: p.text2),
                  ),
                ),
                if (widget.onFilterByFolder != null) ...[
                  if (widget.activeFilterFolderId == inspectingFolder.id)
                    TextButton.icon(
                      onPressed: () {
                        widget.onFilterByFolder!(null);
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(LucideIcons.x, size: 14),
                      label: const Text('取消图廊筛选'),
                    )
                  else
                    FilledButton.tonalIcon(
                      onPressed: () {
                        widget.onFilterByFolder!(inspectingFolder.id);
                        Navigator.of(context).pop();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: p.primarySoft,
                        foregroundColor: p.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                      ),
                      icon: const Icon(LucideIcons.listFilter, size: 14),
                      label: const Text(
                        '在图廊只看此夹',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                ],
              ],
            ),
          ),

        // Saved memes list inside selected folder
        Flexible(
          child: postsInFolder.isEmpty
              ? const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: JinhuanEmptyState(
                    compact: true,
                    icon: LucideIcons.bookmark,
                    title: '这个收藏夹还是空的',
                    subtitle: '在图廊卡片右下角点书签即可一键收藏进来',
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 22),
                  itemCount: postsInFolder.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (ctx, index) {
                    final post = postsInFolder[index];
                    return JinhuanSurfaceCard(
                      padding: const EdgeInsets.all(10),
                      borderRadius: 14,
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onOpenPost?.call(post);
                      },
                      child: Row(
                        children: [
                          if (!post.isTextOnly)
                            SizedBox(
                              width: 58,
                              height: 58,
                              child: MemeArtworkBox(
                                imageUrl: post.imageUrl,
                                artworkKey:
                                    post.artworkKey ?? 'meme_${post.id}',
                                title: post.title,
                                tags: post.tags,
                                aspectRatio: 1,
                                borderRadius: BorderRadius.circular(10),
                                blurred: post.spoiler &&
                                    !gallery.revealedSpoilerIds
                                        .contains(post.id),
                                blurLabel: '遮罩',
                              ),
                            )
                          else
                            Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: p.primarySoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                LucideIcons.quote,
                                size: 22,
                                color: p.primary,
                              ),
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  post.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.titleSmall,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${post.authorName} · ❤️ ${post.likeCount} · 💬 ${post.commentCount}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: JinhuanTheme.tabular(
                                    textTheme.bodySmall?.copyWith(
                                          color: p.text3,
                                        ) ??
                                        TextStyle(
                                          fontSize: 12,
                                          color: p.text3,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '移出收藏夹',
                            onPressed: inspectingFolder == null
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    ref
                                        .read(galleryProvider.notifier)
                                        .toggleSaveToFolder(
                                          post.id,
                                          inspectingFolder.id,
                                        );
                                  },
                            icon: Icon(
                              LucideIcons.bookmarkMinus,
                              size: 18,
                              color: p.text3,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
