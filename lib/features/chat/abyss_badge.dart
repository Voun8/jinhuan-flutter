import 'package:flutter/material.dart';

import '../../core/widgets/jinhuan_image_viewer.dart';

class AbyssBadge extends StatelessWidget {
  const AbyssBadge({super.key, required this.identity, required this.visits});
  final String identity;
  final int visits;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xff321911),
        border: Border.all(color: const Color(0xff91564a)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(3, 2, 7, 2),
        child: DefaultTextStyle(
          style: const TextStyle(
            color: Color(0xffffe3cd),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              SizedBox.square(
                dimension: 16,
                child: JinhuanMediaImage(
                  sources: const ['/chat-abyss/badge.webp'],
                  placeholderBuilder: (_) => const SizedBox.shrink(),
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              Flexible(
                child: Text(
                  identity,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (visits > 0) Text('Lv.$visits'),
            ],
          ),
        ),
      ),
    );
  }
}
