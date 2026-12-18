import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/theme/jinhuan_colors.dart';
import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../core/widgets/red_packet_card.dart';
import '../../data/models/chat_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/session_repository.dart';
import 'chat_formatters.dart';
import 'red_packet_widgets.dart';

/// 群红包袋分页视图类型，对齐网页端 `GET /api/chat/groups/:id/redpacks?view=...`。
enum _RedPacketBagView {
  pending('pending', '待拆'),
  check('check', '待确认'),
  puzzle('puzzle', '猜谜'),
  mine('mine', '我发的'),
  history('history', '历史');

  const _RedPacketBagView(this.value, this.label);

  final String value;
  final String label;

  String get description => switch (this) {
    _RedPacketBagView.history => '已结束或超过 24 小时的红包，领取结果都在这里，不再刷群消息。',
    _RedPacketBagView.mine => '24 小时内我发出的红包与领取进度，更早记录在「历史」中查看。',
    _ => '24 小时内还可参与的红包；站内红包最长有效 24 小时，领完或过期自动收进「历史」。',
  };
}

/// 群红包袋底部面板：对接真实后端分页接口，展示倒计时、结算人名与手气王/手气亡。
class RedPacketBagSheet extends ConsumerStatefulWidget {
  const RedPacketBagSheet({
    super.key,
    this.groupId,
    this.groupName,
    this.onSendRedPacket,
  });

  /// 指定群 ID 时拉取服务端分页红包袋；为空时汇总当前已加载群聊中的红包。
  final int? groupId;
  final String? groupName;
  final VoidCallback? onSendRedPacket;

  static Future<void> show(
    BuildContext context, {
    int? groupId,
    String? groupName,
    VoidCallback? onSendRedPacket,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RedPacketBagSheet(
        groupId: groupId,
        groupName: groupName,
        onSendRedPacket: onSendRedPacket,
      ),
    );
  }

  @override
  ConsumerState<RedPacketBagSheet> createState() => _RedPacketBagSheetState();
}

class _RedPacketBagSheetState extends ConsumerState<RedPacketBagSheet> {
  _RedPacketBagView _view = _RedPacketBagView.pending;
  final List<ChatMessage> _items = [];
  int? _nextBefore;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  String? _errorText;
  int _requestTicket = 0;

  bool get _isSingleGroup => widget.groupId != null;

  @override
  void initState() {
    super.initState();
    if (_isSingleGroup) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadPage(reset: true);
      });
    }
  }

  Future<void> _loadPage({required bool reset}) async {
    final groupId = widget.groupId;
    if (groupId == null) return;
    if (reset) {
      _nextBefore = null;
      _hasMore = false;
    } else if (!_hasMore || _loadingMore || _loading) {
      return;
    }
    final ticket = ++_requestTicket;
    setState(() {
      if (reset) {
        _loading = true;
        _errorText = null;
      } else {
        _loadingMore = true;
      }
    });

    try {
      final page = await ref
          .read(chatProvider.notifier)
          .fetchGroupRedPacketBag(
            groupId,
            view: _view.value,
            before: reset ? null : _nextBefore,
          );
      if (!mounted || ticket != _requestTicket) return;
      setState(() {
        if (reset) {
          _items
            ..clear()
            ..addAll(page.items);
        } else {
          final existingIds = _items.map((item) => item.id).toSet();
          _items.addAll(
            page.items.where((item) => !existingIds.contains(item.id)),
          );
        }
        _hasMore = page.more;
        _nextBefore = page.next;
        _loading = false;
        _loadingMore = false;
        _errorText = null;
      });
      ref.read(chatProvider.notifier).refreshAvailableRedPackets(groupId);
    } on JinhuanApiException catch (e) {
      if (!mounted || ticket != _requestTicket) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _errorText = e.message;
      });
    } catch (e) {
      if (!mounted || ticket != _requestTicket) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _errorText = '读取群红包袋失败，请稍后重试';
      });
    }
  }

  void _switchView(_RedPacketBagView next) {
    if (_view == next && !_loading) return;
    setState(() => _view = next);
    _loadPage(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final chatState = ref.watch(chatProvider);
    final currentUserId = ref.watch(sessionProvider).currentUser.id;
    final resolvedGroup = widget.groupId == null
        ? null
        : chatState.groups
              .where((group) => group.id == widget.groupId)
              .firstOrNull;
    final headerTitle = widget.groupName != null
        ? '${widget.groupName} · 红包袋'
        : resolvedGroup != null
        ? '${resolvedGroup.name} · 红包袋'
        : '群聊红包袋';

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.82,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: p.line, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: p.line,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: JinhuanColors.redPacketCoral,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: JinhuanColors.redPacketShadow,
                      width: 1.8,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: JinhuanColors.redPacketShadow,
                        offset: Offset(1.5, 2),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text('🧧', style: TextStyle(fontSize: 18)),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headerTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _isSingleGroup
                            ? '结算记录、手气王与手气亡均在袋内查看'
                            : '汇总当前已打开群聊中的红包',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: p.text3),
                      ),
                    ],
                  ),
                ),
                if (_isSingleGroup)
                  IconButton(
                    tooltip: '刷新红包袋',
                    onPressed: _loading ? null : () => _loadPage(reset: true),
                    icon: Icon(LucideIcons.refreshCw, size: 17, color: p.text2),
                  ),
                if (widget.onSendRedPacket != null)
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onSendRedPacket!();
                    },
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: const Text('发红包'),
                    style: FilledButton.styleFrom(
                      backgroundColor: JinhuanColors.redPacketGold,
                      foregroundColor: JinhuanColors.redPacketInk,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_isSingleGroup) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: _RedPacketBagView.values.map((tab) {
                  final selected = tab == _view;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: JinhuanTagChip(
                      label: tab.label,
                      compact: true,
                      selected: selected,
                      color: JinhuanColors.redPacketCoralDeep,
                      onTap: () => _switchView(tab),
                    ),
                  );
                }).toList(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _view.description,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.text3, fontSize: 11.5),
                ),
              ),
            ),
          ],
          Divider(height: 1, color: p.line),
          Flexible(
            child: _isSingleGroup
                ? _buildServerBagBody(context, currentUserId)
                : _buildAggregatedFallbackBody(
                    context,
                    chatState,
                    currentUserId,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildServerBagBody(BuildContext context, int currentUserId) {
    final p = context.jinhuan;
    final groupId = widget.groupId!;
    if (_loading && _items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 42),
        child: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    if (_errorText != null && _items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.circleAlert, size: 28, color: p.err),
            const SizedBox(height: 8),
            Text(
              _errorText!,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.err),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => _loadPage(reset: true),
              child: const Text('重试加载'),
            ),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: JinhuanEmptyState(
          compact: true,
          icon: LucideIcons.gift,
          title: '「${_view.label}」暂时没有红包',
          subtitle: _view == _RedPacketBagView.pending
              ? '可以切到「历史」查看已结算红包的手气榜'
              : '稍后再来刷新看看吧',
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
      itemCount: _items.length + (_hasMore || _errorText != null ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return Column(
            children: [
              if (_errorText != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _errorText!,
                    style: TextStyle(color: p.err, fontSize: 12),
                  ),
                ),
              if (_hasMore)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _loadingMore
                        ? null
                        : () => _loadPage(reset: false),
                    child: Text(_loadingMore ? '正在翻页…' : '再翻一页'),
                  ),
                ),
            ],
          );
        }
        final message = _items[index];
        return _BagPacketRow(
          groupId: groupId,
          groupName: widget.groupName,
          message: message,
          currentUserId: currentUserId,
          showGroupTag: false,
          onChanged: () => _loadPage(reset: true),
        );
      },
    );
  }

  Widget _buildAggregatedFallbackBody(
    BuildContext context,
    ChatState chatState,
    int currentUserId,
  ) {
    final entries = <({ChatGroup group, ChatMessage message})>[];
    for (final group in chatState.groups) {
      for (final message in chatState.messagesForGroup(group.id)) {
        if (message.redPacket != null) {
          entries.add((group: group, message: message));
        }
      }
    }
    entries.sort((a, b) {
      final aOpen = a.message.redPacket!.canOpenFor(currentUserId) ? 0 : 1;
      final bOpen = b.message.redPacket!.canOpenFor(currentUserId) ? 0 : 1;
      if (aOpen != bOpen) return aOpen.compareTo(bOpen);
      return b.message.createdAt.compareTo(a.message.createdAt);
    });
    if (entries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 34),
        child: JinhuanEmptyState(
          compact: true,
          icon: LucideIcons.gift,
          title: '红包袋空空如也',
          subtitle: '进入具体群聊即可查看完整 24 小时红包袋与历史结算',
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = entries[index];
        return _BagPacketRow(
          groupId: item.group.id,
          groupName: item.group.name,
          message: item.message,
          currentUserId: currentUserId,
          showGroupTag: true,
        );
      },
    );
  }
}

class _BagPacketRow extends ConsumerStatefulWidget {
  const _BagPacketRow({
    required this.groupId,
    required this.groupName,
    required this.message,
    required this.currentUserId,
    required this.showGroupTag,
    this.onChanged,
  });

  final int groupId;
  final String? groupName;
  final ChatMessage message;
  final int currentUserId;
  final bool showGroupTag;
  final VoidCallback? onChanged;

  @override
  ConsumerState<_BagPacketRow> createState() => _BagPacketRowState();
}

class _BagPacketRowState extends ConsumerState<_BagPacketRow> {
  bool _repeating = false;

  Future<void> _quickRepeat() async {
    if (_repeating) return;
    setState(() => _repeating = true);
    HapticFeedback.mediumImpact();
    final res = await ref
        .read(chatProvider.notifier)
        .quickRepeatRedPacket(
          groupId: widget.groupId,
          messageId: widget.message.id,
          fallbackMessage: widget.message,
        );
    if (!mounted) return;
    setState(() => _repeating = false);
    JinhuanToast.show(
      context,
      res.message,
      type: res.success ? JinhuanToastType.success : JinhuanToastType.error,
    );
    if (res.success) widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final message = widget.message;
    final rp = message.redPacket;
    if (rp == null) return const SizedBox.shrink();

    final selfBlocked = rp.isSelfClaimBlockedFor(widget.currentUserId);
    final canOpen = rp.canOpenFor(widget.currentUserId);
    final status = selfBlocked && !rp.isSettled && !rp.claimedByMe
        ? RedPacketStatus.owned
        : ChatFormatters.redPacketStatus(rp);
    final subtitle = selfBlocked && !rp.isSettled && !rp.claimedByMe
        ? '自己发出的 D币红包 · 点击查看领取记录'
        : ChatFormatters.redPacketSubtitle(rp);
    final bag = rp.bag;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Row(
            children: [
              JinhuanAvatar(
                name: message.sender.displayName,
                imageUrl: message.sender.avatar,
                size: 20,
                tier: message.sender.deco.badgeTier,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  rp.senderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: p.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (widget.showGroupTag && widget.groupName != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    widget.groupName!,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: p.primary,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                ChatFormatters.formatRelativeTime(message.createdAt),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        RedPacketCard(
          width: double.infinity,
          prompt: rp.prompt,
          kind: ChatFormatters.redPacketKind(rp),
          status: status,
          subtitle: subtitle,
          amountLabel: rp.totalAmount > 0
              ? '${ChatFormatters.formatCoins(rp.totalAmount)} ${rp.currency}'
              : null,
          remainingText: _bagRemainingLabel(rp),
          isQuickRepeating: _repeating,
          onQuickRepeat: rp.mode == 'phrase' && canOpen && !message.deleted
              ? _quickRepeat
              : null,
          onTap: message.deleted
              ? null
              : () async {
                  await RedPacketOpenDialog.show(
                    context,
                    groupId: widget.groupId,
                    messageId: message.id,
                    initialMessage: message,
                  );
                  if (mounted) widget.onChanged?.call();
                },
        ),
        if (bag != null && !message.deleted) ...[
          const SizedBox(height: 6),
          _RedPacketBagSummaryCard(bag: bag),
        ],
      ],
    );
  }

  String _bagRemainingLabel(RedPacketInfo rp) {
    final bag = rp.bag;
    if (bag != null) {
      if (bag.ended) {
        final reason = switch (bag.why) {
          'full' => '已领完',
          'expired' => '已过期',
          _ => '已结束',
        };
        if (bag.count != null && bag.count! > 0) {
          return '$reason · ${bag.claimed}/${bag.count} 份';
        }
        return reason;
      }
      if (bag.count != null && bag.count! > 0) {
        return '已领 ${bag.claimed}/${bag.count} 份';
      }
    }
    return ChatFormatters.redPacketRemainingText(rp);
  }
}

/// 展示群红包袋后端 `redpack.bag` 下发的剩余时长或结算记录（含手气王/手气亡）。
class _RedPacketBagSummaryCard extends StatelessWidget {
  const _RedPacketBagSummaryCard({required this.bag});

  final RedPacketBagInfo bag;

  String _formatRemaining(DateTime endsAt) {
    final left = endsAt.difference(DateTime.now());
    if (left.isNegative || left.inSeconds <= 0) return '即将结束';
    final hours = left.inHours;
    final minutes = left.inMinutes % 60;
    if (hours > 0) {
      return '还剩 $hours 小时 $minutes 分';
    }
    return '还剩 ${minutes < 1 ? 1 : minutes} 分钟';
  }

  String _formatAmount(num value) {
    if (value is int || value == value.roundToDouble()) {
      return ChatFormatters.formatCoins(value.round());
    }
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    if (!bag.ended) {
      if (bag.endsAt == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          _formatRemaining(bag.endsAt!),
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: p.text3),
        ),
      );
    }

    final people = bag.people;
    final kings = bag.kings.map((e) => e.name).join('、');
    final lasts = bag.lasts.map((e) => e.name).join('、');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (people.isEmpty)
            Text(
              bag.claimed > 0 ? '已领取 ${bag.claimed} 份 · 点开查看完整记录' : '无人领取',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.text3, fontSize: 11.5),
            )
          else
            Text(
              '${people.take(8).map((person) => '${person.name} ${_formatAmount(person.amount)}${person.pending ? '（待发放）' : ''}').join('、')}${bag.claimed > 8 ? ' 等' : ''} ${bag.unit}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.text2, fontSize: 11.5),
            ),
          if (kings.isNotEmpty || lasts.isNotEmpty) ...[
            const SizedBox(height: 5),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (kings.isNotEmpty)
                  _LuckBadge(
                    label: '手气王：$kings',
                    background: JinhuanColors.redPacketGold.withValues(
                      alpha: 0.72,
                    ),
                    foreground: const Color(0xFF451A03),
                  ),
                if (lasts.isNotEmpty)
                  _LuckBadge(
                    label: '手气亡：$lasts',
                    background: p.surface,
                    foreground: p.text2,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LuckBadge extends StatelessWidget {
  const _LuckBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
