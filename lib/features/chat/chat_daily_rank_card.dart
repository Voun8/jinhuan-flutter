import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/jinhuan_theme.dart';

class ChatDailyRankCard extends StatelessWidget {
  const ChatDailyRankCard({super.key, required this.body});

  final String body;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final lines = body.split('\n').map((line) => line.trim()).toList();
    final sections = <String, List<String>>{'日榜': [], '总榜': [], '称号': []};
    var rows = sections['日榜']!;
    for (final line in lines.skip(1)) {
      if (sections[line] case final section?) {
        rows = section;
      } else if (line.isNotEmpty) {
        rows.add(line);
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.gold.withValues(alpha: .32)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              bottom: null,
              child: Container(
                height: 88,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [p.goldSoft, p.surface],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: DefaultTextStyle(
                style: TextStyle(color: p.text, fontSize: 13, height: 1.65),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.trophy, size: 20, color: p.gold),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            lines.first,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 10),
                      child: Text(
                        '各榜前三 · 水群统计至次日 04:00',
                        style: TextStyle(color: p.text2, fontSize: 11),
                      ),
                    ),
                    _RankRows(rows: sections['日榜']!),
                    if (sections['总榜']!.isNotEmpty)
                      _RankDetails(label: '查看总榜前三', rows: sections['总榜']!),
                    if (sections['称号']!.isNotEmpty)
                      _RankDetails(label: '查看称号与升级', rows: sections['称号']!),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankRows extends StatelessWidget {
  const _RankRows({required this.rows});

  final List<String> rows;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows)
          if (row.indexOf('｜') case final separator when separator >= 0)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 5),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  SizedBox(
                    width: 65,
                    child: Text(
                      row.substring(0, separator).trim(),
                      style: TextStyle(
                        color: p.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final entry
                            in row
                                .substring(separator + 1)
                                .trim()
                                .split(RegExp(r' · (?=[①②③])')))
                          Text.rich(
                            TextSpan(
                              children: [
                                if (entry.isNotEmpty &&
                                    '①②③'.contains(entry[0])) ...[
                                  TextSpan(
                                    text: entry[0],
                                    style: TextStyle(
                                      color: switch (entry[0]) {
                                        '①' => p.gold,
                                        '②' => p.info,
                                        _ => p.warn,
                                      },
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  TextSpan(
                                    text: entry.substring(1),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ] else
                                  TextSpan(text: entry),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(row),
            ),
      ],
    );
  }
}

class _RankDetails extends StatefulWidget {
  const _RankDetails({required this.label, required this.rows});

  final String label;
  final List<String> rows;

  @override
  State<_RankDetails> createState() => _RankDetailsState();
}

class _RankDetailsState extends State<_RankDetails> {
  var _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(top: 7),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _expanded,
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      Icon(
                        _expanded ? Icons.arrow_drop_down : Icons.arrow_right,
                        size: 18,
                        color: p.primary,
                      ),
                      Expanded(
                        child: Text(
                          widget.label,
                          style: TextStyle(color: p.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_expanded)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                primary: false,
                child: _RankRows(rows: widget.rows),
              ),
            ),
        ],
      ),
    );
  }
}
