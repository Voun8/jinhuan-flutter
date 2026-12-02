import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme_provider.dart';

/// App-level wrapper that instantly displays a realistic "飞书项目周报 / 工作文档"
/// disguise whenever [bossKeyProvider] is `true`.
///
/// Users can return to Jinhuan discreetly via:
/// - Double-tapping anywhere on the document, or
/// - Tapping the subtle top-right version badge (`v2.4`).
class BossKeyOverlay extends ConsumerWidget {
  const BossKeyOverlay({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDisguised = ref.watch(bossKeyProvider);
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (isDisguised)
          Positioned.fill(
            child: BossKeyDisguiseScreen(
              onDismiss: () => ref.read(bossKeyProvider.notifier).disable(),
            ),
          ),
      ],
    );
  }
}

/// Authentic subtle Feishu-style Weekly Project Report disguise view.
class BossKeyDisguiseScreen extends StatefulWidget {
  const BossKeyDisguiseScreen({
    super.key,
    required this.onDismiss,
  });

  final VoidCallback onDismiss;

  @override
  State<BossKeyDisguiseScreen> createState() => _BossKeyDisguiseScreenState();
}

class _BossKeyDisguiseScreenState extends State<BossKeyDisguiseScreen> {
  final List<bool> _checked = [true, true, false, false];

  static const _feishuBlue = Color(0xFF3370FF);
  static const _ink = Color(0xFF1F2329);
  static const _subInk = Color(0xFF646A73);
  static const _muted = Color(0xFF8F959E);
  static const _border = Color(0xFFDEE0E3);
  static const _panelBg = Color(0xFFF5F6F7);

  static const _tasks = [
    '完成核心网关接口限流策略灰度上线，P99 响应耗时下降 18%',
    '对齐 Q4 移动端体验优化清单，梳理冷启动与内存占用基线',
    '推进跨团队数据看板联调，补齐异常告警降噪规则',
    '输出下周评审材料并同步客户端发版节奏',
  ];

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: GestureDetector(
        onDoubleTap: widget.onDismiss,
        behavior: HitTestBehavior.translucent,
        child: SafeArea(
          child: Column(
            children: [
              // Feishu-style top document bar
              Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(bottom: BorderSide(color: _border, width: 1)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: _feishuBlue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        LucideIcons.fileText,
                        size: 16,
                        color: _feishuBlue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '工作文档 / 飞书项目周报',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '云文档已自动保存 · 刚刚',
                            style: TextStyle(
                              color: _muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Discreet corner return trigger
                    InkWell(
                      onTap: widget.onDismiss,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _panelBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _border),
                        ),
                        child: const Text(
                          'v2.4',
                          style: TextStyle(
                            color: _subInk,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Document body
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  children: [
                    const Text(
                      'Q4 核心业务架构与体验演进周报（W48）',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _metaPill('项目组：客户端架构组'),
                        _metaPill('状态：正常推进', accent: _feishuBlue),
                        _metaPill('保密等级：内部公开'),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // Callout box
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F4FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _feishuBlue.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(LucideIcons.info, size: 16, color: _feishuBlue),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '本周整体研发进度符合里程碑预期，核心链路可用性维持 99.95% 以上，无 P0/P1 线上故障。',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      '一、关键指标追踪',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _metricsTable(),
                    const SizedBox(height: 22),
                    const Text(
                      '二、本周重点交付项',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (int i = 0; i < _tasks.length; i++)
                      InkWell(
                        onTap: () => setState(() => _checked[i] = !_checked[i]),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                _checked[i]
                                    ? LucideIcons.squareCheck
                                    : LucideIcons.square,
                                size: 17,
                                color: _checked[i] ? _feishuBlue : _muted,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  _tasks[i],
                                  style: TextStyle(
                                    color: _checked[i] ? _subInk : _ink,
                                    fontSize: 13.5,
                                    height: 1.5,
                                    decoration: _checked[i]
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 22),
                    const Text(
                      '三、风险与协同事项',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '• 第三方依赖接口预计下周三切换新证书，已提前完成沙箱回归验证。\n'
                      '• 周五下午 15:00 进行跨端性能复盘，请相关同学提前补充压测截图。',
                      style: TextStyle(
                        color: _subInk,
                        fontSize: 13.5,
                        height: 1.65,
                      ),
                    ),
                  ],
                ),
              ),
              // Subtle bottom status bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: const BoxDecoration(
                  color: _panelBg,
                  border: Border(top: BorderSide(color: _border, width: 1)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.cloudCheck, size: 14, color: _muted),
                    const SizedBox(width: 6),
                    const Text(
                      '字数 428 · 3 人协作中',
                      style: TextStyle(color: _muted, fontSize: 11.5),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: widget.onDismiss,
                      child: const Text(
                        '双击页面返回',
                        style: TextStyle(color: _muted, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaPill(String text, {Color? accent}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent?.withValues(alpha: 0.1) ?? _panelBg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: accent ?? _subInk,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _metricsTable() {
    const rows = [
      ('核心链路可用性', '99.95%', '达成'),
      ('接口 P99 耗时', '118 ms', '较上周 -18%'),
      ('灰度覆盖比例', '86.0%', '推进中'),
    ];
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: _panelBg,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: const Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Text('指标项', style: TextStyle(color: _subInk, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 3,
                  child: Text('当前值', style: TextStyle(color: _subInk, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 3,
                  child: Text('进度', style: TextStyle(color: _subInk, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          for (final (metric, value, status) in rows)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _border, width: 1)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(metric, style: const TextStyle(color: _ink, fontSize: 12.5)),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      value,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(status, style: const TextStyle(color: _feishuBlue, fontSize: 12)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
