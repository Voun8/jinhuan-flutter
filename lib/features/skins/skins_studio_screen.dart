import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/bubble_skin_box.dart';
import '../../core/network/jinhuan_api_client.dart';
import '../../data/models/skin_model.dart';
import '../chat/chat_message_skin.dart';
import '../chat/chat_skin_css.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/session_repository.dart';

/// Redesigned Apple iOS 26 Community Skins & Accessories Studio (社区装扮工坊).
class SkinsStudioScreen extends ConsumerStatefulWidget {
  const SkinsStudioScreen({super.key});

  @override
  ConsumerState<SkinsStudioScreen> createState() => _SkinsStudioScreenState();
}

class _SkinsStudioScreenState extends ConsumerState<SkinsStudioScreen> {
  final _titleController = TextEditingController();
  bool _previewDark = false;
  int _activeTab = 0;
  String _selectedCategory = '全部';
  bool _titleInitialized = false;
  String? _previewId;
  ChatSkinPart? _previewPart;
  bool _saving = false;

  static const _titlePresets = ['摸鱼圣体', '梗图收藏家', '画猜战神', '熬夜冠军', 'Linux.DO'];

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);
    final user = session.currentUser;
    final catalog = _activeTab == 1
        ? ref.watch(communityCatalogProvider)
        : null;
    final items = catalog?.value?.values.toList() ?? session.skinsCatalog;
    final selected = items.where((item) => item.id == _previewId).firstOrNull;
    final preview = _activeTab == 1 && selected != null
        ? user.copyWith(
            deco: user.deco.withCommunity({
              ...user.deco.community,
              for (final key in selected.components.keys)
                if (_previewPart == null || key == _previewPart?.name)
                  key: selected.id,
            }),
          )
        : user;

    if (!_titleInitialized) {
      _titleController.text = user.deco.title;
      _titleInitialized = true;
    }

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          '社区装扮工坊',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: p.text,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              onPressed: () => setState(() => _previewDark = !_previewDark),
              child: Text(
                _previewDark ? '预览：深色' : '预览：浅色',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: p.primary,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Clean solid-canvas live preview stage (never obscured by nested glass)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: _LiveChatPreviewCard(
              user: preview,
              previewName: _activeTab == 1 ? selected?.name : null,
              previewDark: _previewDark,
            ),
          ),

          // 2. Native iOS 26 Liquid Glass segmented control
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: LiquidGlassSegmentedControl<int>(
              selected: _activeTab,
              onChanged: (v) => setState(() => _activeTab = v),
              segments: const [
                LiquidGlassSegment(value: 0, label: '气泡皮肤'),
                LiquidGlassSegment(value: 1, label: '社区投稿'),
                LiquidGlassSegment(value: 2, label: '头衔昵称'),
              ],
            ),
          ),

          // 3. Active tab body
          Expanded(
            child: switch (_activeTab) {
              0 => _buildBuiltinSkinsTab(context, user),
              1 => _communityTab(items, selected, catalog!, session),
              _ => _buildTitleTab(context, user),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBuiltinSkinsTab(BuildContext context, JinhuanUser user) {
    final p = context.jinhuan;
    final categories = <String>{
      '全部',
      for (final s in BubbleSkinCatalog.all) s.category,
    }.toList();

    final filtered = _selectedCategory == '全部'
        ? BubbleSkinCatalog.all
        : BubbleSkinCatalog.all
              .where((s) => s.category == _selectedCategory)
              .toList();

    final equipped = BubbleSkinCatalog.resolve(user.deco.bubbleSkin).id;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final cat = categories[i];
                final active = cat == _selectedCategory;
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = cat),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: active ? p.primary : p.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      cat,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active ? p.primaryInk : p.text2,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            MediaQuery.paddingOf(context).bottom + 24,
          ),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.05,
            ),
            delegate: SliverChildBuilderDelegate((ctx, i) {
              final skin = filtered[i];
              final isEquipped =
                  user.deco.communityBubble == null && skin.id == equipped;
              return _BuiltinSkinTile(
                skin: skin,
                isEquipped: isEquipped,
                onTap: () {
                  ref.read(sessionProvider.notifier).equipSkin(skin.id);
                  JinhuanToast.show(context, '已装备「${skin.displayName}」');
                },
              );
            }, childCount: filtered.length),
          ),
        ),
      ],
    );
  }

  Widget _communityTab(
    List<CommunitySkinItem> items,
    CommunitySkinItem? selected,
    AsyncValue<Map<String, CommunitySkinItem>> catalog,
    SessionState session,
  ) {
    final rights = session.isLoggedIn ? ref.watch(_bubbleRights) : null;
    void reload() {
      ref.invalidate(communityCatalogProvider);
      ref.invalidate(_bubbleRights);
      ChatMessageSkin.retryStyles(ref);
    }

    if (items.isEmpty) {
      if (catalog.isLoading) {
        return const Center(child: JinhuanLoading(size: JinhuanLoadingSize.md));
      }
      return Center(
        child: TextButton(
          onPressed: reload,
          child: Text(catalog.hasError ? '目录加载失败，点此重试' : '暂无投稿，点此刷新'),
        ),
      );
    }
    final parts = selected == null
        ? <ChatSkinPart>[]
        : ChatSkinPart.values
              .where((p) => selected.components.containsKey(p.name))
              .toList();
    final chosen = parts
        .where((p) => _previewPart == null || p == _previewPart)
        .toList();
    final ready = [
      if (selected != null)
        for (final p in chosen) ChatMessageSkin.partReady(ref, selected.id, p),
    ];
    final failed = ready.any((r) => r.hasError || r.value == false);
    final hasBubble = chosen.contains(ChatSkinPart.bubble);
    final canUseBubble =
        rights?.value?.all == true ||
        rights?.value?.owned.contains(selected?.id) == true;
    final wearable = chosen
        .where((p) => p != ChatSkinPart.bubble || canUseBubble)
        .toList();
    final current = session.currentUser.deco.community;
    final worn =
        selected != null &&
        wearable.isNotEmpty &&
        wearable.every((p) => current[p.name] == selected.id);
    final pending =
        ready.any((r) => r.isLoading) ||
        (hasBubble && rights?.isLoading == true);
    return Column(
      children: [
        if (catalog.hasError ||
            failed ||
            (hasBubble && rights?.hasError == true))
          TextButton(onPressed: reload, child: const Text('装扮或使用权限加载失败，点击重试')),
        if (selected != null && parts.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              spacing: 6,
              children: [
                for (final part in <ChatSkinPart?>[null, ...parts])
                  ChoiceChip(
                    label: Text(part == null ? '整套' : _partLabels([part])),
                    selected: _previewPart == part,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _previewPart = part),
                  ),
              ],
            ),
          ),
        if (selected != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    !session.isLoggedIn
                        ? '登录后可使用'
                        : pending
                        ? '正在加载预览…'
                        : hasBubble && !canUseBubble
                        ? wearable.isEmpty
                              ? '气泡尚未解锁，仅供预览'
                              : '气泡仅供预览，可使用其余部件'
                        : _partLabels(chosen),
                  ),
                ),
                FilledButton(
                  onPressed:
                      !session.isLoggedIn ||
                          catalog.hasError ||
                          failed ||
                          pending ||
                          _saving ||
                          wearable.isEmpty ||
                          (hasBubble && rights?.hasError == true)
                      ? null
                      : () => _saveOutfit(selected, wearable, worn),
                  child: Text(
                    _saving
                        ? '保存中…'
                        : worn
                        ? '确认取下'
                        : '确认使用',
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              reload();
              await ref
                  .read(communityCatalogProvider.future)
                  .then<void>((_) {}, onError: (Object _) {});
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final item = items[i];
                final previewing = selected?.id == item.id;
                final parts = ChatSkinPart.values.where(
                  (p) => item.components.containsKey(p.name),
                );
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.jinhuan.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: previewing
                          ? context.jinhuan.primary
                          : context.jinhuan.line,
                      width: previewing ? 1.6 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _saving
                        ? null
                        : () => setState(() {
                            _previewId = previewing ? null : item.id;
                            _previewPart = null;
                          }),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.name.trim(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: context.jinhuan.text,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: previewing
                                    ? context.jinhuan.primary
                                    : current.containsValue(item.id)
                                    ? context.jinhuan.primarySoft
                                    : context.jinhuan.surface2,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                previewing
                                    ? '预览中'
                                    : current.containsValue(item.id)
                                    ? '已佩戴'
                                    : '预览',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: previewing
                                      ? context.jinhuan.primaryInk
                                      : current.containsValue(item.id)
                                      ? context.jinhuan.primary
                                      : context.jinhuan.text2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.author} · ${_partLabels(parts)}',
                          style: TextStyle(
                            color: context.jinhuan.text2,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.jinhuan.surface2.withValues(
                              alpha: 0.65,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: _SubmissionSample(
                            item: item,
                            user: session.currentUser,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  String _partLabels(Iterable<ChatSkinPart> parts) => parts
      .map(
        (part) => switch (part) {
          ChatSkinPart.title => '称号',
          ChatSkinPart.bubble => '气泡',
          ChatSkinPart.badge => '徽章',
          ChatSkinPart.reply => '回应框',
          ChatSkinPart.frame => '头像框',
        },
      )
      .join(' / ');

  Future<void> _saveOutfit(
    CommunitySkinItem item,
    List<ChatSkinPart> wearable,
    bool remove,
  ) async {
    if (_saving) return;
    final deco = ref.read(sessionProvider).currentUser.deco;
    final parts = deco.community;
    for (final part in wearable) {
      if (remove) {
        parts.remove(part.name);
      } else {
        parts[part.name] = item.id;
      }
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(sessionProvider.notifier)
          .saveCommunityOutfit(deco.withCommunity(parts));
      if (!mounted) return;
      setState(() => _previewId = null);
      JinhuanToast.show(context, remove ? '已取下装扮' : '已应用可用部件');
    } on JinhuanApiException catch (error) {
      if (mounted) {
        JinhuanToast.show(context, error.message, type: JinhuanToastType.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildTitleTab(BuildContext context, JinhuanUser user) {
    final p = context.jinhuan;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '自定义头衔',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _titleController,
                      maxLength: 8,
                      decoration: const InputDecoration(
                        hintText: '输入最多 8 字个性头衔',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  CupertinoButton.filled(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    onPressed: () {
                      ref
                          .read(sessionProvider.notifier)
                          .updateCustomTitle(_titleController.text);
                      JinhuanToast.show(context, '头衔已更新');
                    },
                    child: const Text('保存', style: TextStyle(fontSize: 14)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in _titlePresets)
                    GestureDetector(
                      onTap: () {
                        _titleController.text = preset;
                        ref
                            .read(sessionProvider.notifier)
                            .updateCustomTitle(preset);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.surface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          preset,
                          style: TextStyle(fontSize: 13, color: p.text2),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '炫彩渐变昵称',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '在图廊与群聊中以流光渐变显示你的名字',
                      style: TextStyle(fontSize: 12.5, color: p.text2),
                    ),
                  ],
                ),
              ),
              CupertinoSwitch(
                activeTrackColor: p.primary,
                value: user.deco.fancyName,
                onChanged: (v) =>
                    ref.read(sessionProvider.notifier).toggleFancyName(v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SubmissionSample extends ConsumerWidget {
  const _SubmissionSample({required this.item, required this.user});
  final CommunitySkinItem item;
  final JinhuanUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final part = const [
      ChatSkinPart.bubble,
      ChatSkinPart.reply,
      ChatSkinPart.badge,
      ChatSkinPart.frame,
      ChatSkinPart.title,
    ].where((p) => item.components.containsKey(p.name)).firstOrNull;
    if (part == null) return const Text('暂无可预览的部件');
    final ready = ChatMessageSkin.partReady(ref, item.id, part);
    if (ready.isLoading && !ready.hasValue) {
      return const JinhuanLoading(size: JinhuanLoadingSize.sm);
    }
    if (ready.value != true) return const Text('预览加载失败，点击查看');
    final sample = user.copyWith(
      deco: const UserDeco().withCommunity({part.name: item.id}),
    );
    final skin = ChatMessageSkin.resolve(ref, sample);
    return IgnorePointer(
      child: switch (part) {
        ChatSkinPart.bubble => LayoutBuilder(
          builder: (context, constraints) => skin.messageBubble(
            mine: false,
            width: constraints.maxWidth.isFinite ? constraints.maxWidth : 260,
            child: const Text('你好呀'),
          ),
        ),
        ChatSkinPart.frame => skin.avatar(sample, showBotBadge: false),
        ChatSkinPart.reply => ChatMessageSkin.replyFrame(
          ref,
          sample.deco,
          mine: true,
          child: const Text('收到啦'),
          fallback: (child) => child,
        ),
        ChatSkinPart.badge ||
        ChatSkinPart.title => skin.identity(context, sample),
      },
    );
  }
}

final _bubbleRights = FutureProvider.autoDispose(
  (ref) => ref.watch(jinhuanApiClientProvider).getCommunityBubbleRights(),
);

class _LiveChatPreviewCard extends StatelessWidget {
  const _LiveChatPreviewCard({
    required this.user,
    required this.previewDark,
    this.previewName,
  });
  final JinhuanUser user;
  final bool previewDark;
  final String? previewName;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: previewDark ? JinhuanTheme.deepForest : JinhuanTheme.warmPaper,
      child: Consumer(
        builder: (context, ref, _) {
          final p = context.jinhuan;
          final skin = ChatMessageSkin.resolve(ref, user);
          return Material(
            color: p.bg,
            borderRadius: BorderRadius.circular(16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .31,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      previewName == null ? '当前装扮' : '预览 · $previewName',
                      style: TextStyle(color: p.text2, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        skin.avatar(user, showBotBadge: false),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              skin.identity(context, user),
                              const SizedBox(height: 8),
                              skin.messageBubble(
                                mine: true,
                                width: MediaQuery.sizeOf(context).width,
                                child: const Text('今天也要开心呀！'),
                              ),
                              if (user.deco.communityReply != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: ChatMessageSkin.replyFrame(
                                    ref,
                                    user.deco,
                                    mine: true,
                                    child: const Text('收到啦'),
                                    fallback: (child) => child,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BuiltinSkinTile extends StatelessWidget {
  const _BuiltinSkinTile({
    required this.skin,
    required this.isEquipped,
    required this.onTap,
  });

  final BubbleSkinMeta skin;
  final bool isEquipped;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(16),
          border: isEquipped ? Border.all(color: p.primary, width: 1.8) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: BubbleSkinBox(
                    skinId: skin.id,
                    isMe: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: const Text(
                      '摸鱼片刻，尽欢就好',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    skin.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                ),
                if (isEquipped)
                  Icon(
                    CupertinoIcons.checkmark_circle_fill,
                    size: 16,
                    color: p.primary,
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              skin.category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: p.text3),
            ),
          ],
        ),
      ),
    );
  }
}
