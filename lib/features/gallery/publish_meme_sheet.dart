import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/meme_artwork_card.dart';
import '../../data/repositories/gallery_repository.dart';
import 'gallery_helpers.dart';

enum _PublishSourceMode { preset, imageUrl, textOnly }

/// Modal bottom sheet to publish a new MemePost into [galleryProvider].
class PublishMemeSheet extends ConsumerStatefulWidget {
  const PublishMemeSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const PublishMemeSheet(),
    );
  }

  @override
  ConsumerState<PublishMemeSheet> createState() => _PublishMemeSheetState();
}

class _PublishMemeSheetState extends ConsumerState<PublishMemeSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _captionController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _tagController = TextEditingController();
  final TextEditingController _seriesController = TextEditingController();

  _PublishSourceMode _sourceMode = _PublishSourceMode.preset;
  MemeArtPreset _selectedPreset = kMemeArtPresets[1]; // 吸猫办 default
  final List<String> _selectedTags = ['日常'];
  bool _spoiler = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_onFieldChanged);
    _captionController.addListener(_onFieldChanged);
    _urlController.addListener(_onFieldChanged);
    _seriesController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _titleController.removeListener(_onFieldChanged);
    _captionController.removeListener(_onFieldChanged);
    _urlController.removeListener(_onFieldChanged);
    _seriesController.removeListener(_onFieldChanged);
    _titleController.dispose();
    _captionController.dispose();
    _urlController.dispose();
    _tagController.dispose();
    _seriesController.dispose();
    super.dispose();
  }

  void _toggleTag(String tag) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedTags.contains(tag)) {
        _selectedTags.remove(tag);
      } else if (_selectedTags.length < 6) {
        _selectedTags.add(tag);
      } else {
        JinhuanToast.show(
          context,
          '最多选择 6 个标签',
          type: JinhuanToastType.warning,
        );
      }
    });
  }

  void _addCustomTag() {
    final raw = _tagController.text.trim().replaceFirst('#', '');
    if (raw.isEmpty) return;
    if (_selectedTags.length >= 6) {
      JinhuanToast.show(
        context,
        '最多选择 6 个标签',
        type: JinhuanToastType.warning,
      );
      return;
    }
    if (!_selectedTags.contains(raw)) {
      setState(() => _selectedTags.add(raw));
    }
    _tagController.clear();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final caption = _captionController.text.trim();
    final url = _urlController.text.trim();
    final series = _seriesController.text.trim();

    if (title.isEmpty) {
      JinhuanToast.show(
        context,
        '给这张梗图起个标题吧',
        type: JinhuanToastType.warning,
      );
      return;
    }

    if (_sourceMode == _PublishSourceMode.imageUrl &&
        url.isNotEmpty &&
        !url.startsWith('http://') &&
        !url.startsWith('https://')) {
      JinhuanToast.show(
        context,
        '图片链接请以 http:// 或 https:// 开头',
        type: JinhuanToastType.warning,
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      final finalTags = <String>[..._selectedTags];
      if (series.isNotEmpty && !finalTags.contains(series)) {
        finalTags.add(series);
      }
      final finalCaption = series.isNotEmpty
          ? (caption.isEmpty ? '所属系列：$series' : '$caption\n（系列：$series）')
          : caption;

      final isTextOnly = _sourceMode == _PublishSourceMode.textOnly;
      await ref
          .read(galleryProvider.notifier)
          .publishPost(
            title: title,
            text: finalCaption,
            kind: isTextOnly ? 'text' : 'image',
            artworkKey: isTextOnly ? null : _selectedPreset.artworkKey,
            imageUrl: _sourceMode == _PublishSourceMode.imageUrl &&
                    url.isNotEmpty
                ? url
                : null,
            tags: finalTags.isEmpty ? const ['日常'] : finalTags,
            spoiler: _spoiler,
          );

      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
      JinhuanToast.show(
        context,
        series.isNotEmpty ? '梗图已发布至图廊 ·「$series」' : '梗图已发布到图廊！',
        type: JinhuanToastType.success,
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final previewTitle = _titleController.text.trim().isNotEmpty
        ? _titleController.text.trim()
        : '摸鱼片刻，尽欢就好。';
    final previewSubtitle = _captionController.text.trim();
    final previewUrl = _sourceMode == _PublishSourceMode.imageUrl
        ? _urlController.text.trim()
        : null;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Sheet Top Bar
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
                      LucideIcons.imagePlus,
                      size: 18,
                      color: p.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('发一张新梗图', style: textTheme.titleLarge),
                        Text(
                          '支持 7 种内置画风实时生成或粘贴图片链接',
                          style: textTheme.bodySmall?.copyWith(color: p.text3),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: Icon(LucideIcons.x, size: 20, color: p.text3),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.line),

            // Scrollable form body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Source mode switcher
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: p.surface2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.line),
                      ),
                      child: Row(
                        children: [
                          _modeButton(
                            context,
                            mode: _PublishSourceMode.preset,
                            icon: LucideIcons.palette,
                            label: '7款画风生成',
                          ),
                          _modeButton(
                            context,
                            mode: _PublishSourceMode.imageUrl,
                            icon: LucideIcons.link,
                            label: '图片链接',
                          ),
                          _modeButton(
                            context,
                            mode: _PublishSourceMode.textOnly,
                            icon: LucideIcons.quote,
                            label: '纯文字段子',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Live Preview Box
                    if (_sourceMode != _PublishSourceMode.textOnly) ...[
                      Stack(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: p.line),
                            ),
                            child: MemeArtworkBox(
                              imageUrl: previewUrl,
                              artworkKey: _selectedPreset.artworkKey,
                              title: previewTitle,
                              subtitle: previewSubtitle,
                              aspectRatio: 16 / 10,
                              borderRadius: BorderRadius.circular(13),
                              blurred: _spoiler,
                              blurLabel: '防剧透预览 · 点击发布后可揭开',
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.58),
                                borderRadius: BorderRadius.circular(
                                  JinhuanColors.radiusPill,
                                ),
                              ),
                              child: const Text(
                                '实时预览',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.primarySoft.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.primary.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              previewTitle,
                              style: textTheme.titleMedium,
                            ),
                            if (previewSubtitle.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                previewSubtitle,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: p.text2,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 7 Procedural MemeArtStyle preset picker
                    if (_sourceMode == _PublishSourceMode.preset) ...[
                      Text(
                        '选择插画模板（7 种画风）',
                        style: textTheme.labelLarge?.copyWith(color: p.text2),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 76,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: kMemeArtPresets.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (ctx, index) {
                            final preset = kMemeArtPresets[index];
                            final selected =
                                preset.style == _selectedPreset.style;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _selectedPreset = preset);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                width: 108,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: selected ? p.primarySoft : p.surface2,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected ? p.primary : p.line,
                                    width: selected ? 1.6 : 1,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: preset.previewTint,
                                            borderRadius: BorderRadius.circular(
                                              7,
                                            ),
                                            border: Border.all(
                                              color: p.line,
                                              width: 0.8,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            preset.emoji,
                                            style: const TextStyle(
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        if (selected)
                                          Icon(
                                            LucideIcons.circleCheck,
                                            size: 14,
                                            color: p.primary,
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      preset.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: selected ? p.primary : p.text,
                                      ),
                                    ),
                                    Text(
                                      preset.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: p.text3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Image URL input
                    if (_sourceMode == _PublishSourceMode.imageUrl) ...[
                      TextField(
                        controller: _urlController,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: '图片链接 URL',
                          hintText: 'https://...（留空则自动使用内置模板）',
                          prefixIcon: Icon(LucideIcons.link, size: 17),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Title input
                    TextField(
                      controller: _titleController,
                      maxLength: 50,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: '标题 / 梗图金句 *',
                        hintText: '例如：周五 17:58 的程序员精神状态',
                        counterText: '',
                        prefixIcon: Icon(LucideIcons.type, size: 17),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Caption input
                    TextField(
                      controller: _captionController,
                      maxLines: 3,
                      minLines: 2,
                      maxLength: 240,
                      decoration: const InputDecoration(
                        labelText: '配文吐槽（可选）',
                        hintText: '补充一点背景故事或工位现场实况...',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Series name input + quick chips
                    TextField(
                      controller: _seriesController,
                      maxLength: 16,
                      decoration: const InputDecoration(
                        labelText: '系列合集名称（可选）',
                        hintText: '如：猫猫宇宙、深夜改Bug实录',
                        counterText: '',
                        prefixIcon: Icon(LucideIcons.layers, size: 17),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: kSuggestedSeries
                          .map(
                            (series) => JinhuanTagChip(
                              label: series,
                              compact: true,
                              selected: _seriesController.text.trim() == series,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  if (_seriesController.text.trim() == series) {
                                    _seriesController.clear();
                                  } else {
                                    _seriesController.text = series;
                                  }
                                });
                              },
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 14),

                    // Tags section
                    Row(
                      children: [
                        Text(
                          '标签（${_selectedTags.length}/6）',
                          style: textTheme.labelLarge?.copyWith(color: p.text2),
                        ),
                        const Spacer(),
                        Text(
                          '点击增删标签',
                          style: textTheme.labelSmall?.copyWith(color: p.text3),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ...{...kSuggestedMemeTags, ..._selectedTags}.map(
                          (tag) => JinhuanTagChip(
                            label: tag,
                            showHash: true,
                            selected: _selectedTags.contains(tag),
                            onTap: () => _toggleTag(tag),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tagController,
                            maxLength: 12,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _addCustomTag(),
                            decoration: const InputDecoration(
                              hintText: '添加自定义标签...',
                              counterText: '',
                              prefixIcon: Icon(LucideIcons.hash, size: 16),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _addCustomTag,
                          child: const Text('添加'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Spoiler toggle card
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface2,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: p.line),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.eyeOff,
                            size: 18,
                            color: _spoiler ? p.primary : p.text3,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '防剧透 / 高能模糊遮罩',
                                  style: textTheme.titleSmall,
                                ),
                                Text(
                                  '开启后图片默认高斯模糊，点击才揭晓',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: p.text3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _spoiler,
                            onChanged: (v) {
                              HapticFeedback.selectionClick();
                              setState(() => _spoiler = v);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Sticky Submit Footer
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.primaryInk,
                            ),
                          )
                        : const Icon(LucideIcons.send, size: 17),
                    label: Text(_submitting ? '正在发布...' : '立即发布到尽欢图廊'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButton(
    BuildContext context, {
    required _PublishSourceMode mode,
    required IconData icon,
    required String label,
  }) {
    final p = context.jinhuan;
    final active = _sourceMode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _sourceMode = mode);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? p.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: active ? [p.cardShadow] : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: active ? p.primary : p.text3),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? p.primary : p.text2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
