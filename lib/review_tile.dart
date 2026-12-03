import 'package:flutter/material.dart';
import 'catalog.dart';

class ReviewTile extends StatelessWidget {
  const ReviewTile({
    super.key,
    required this.review,
    this.menu,
    this.showDivider = true,
  });

  final bool showDivider;
  final Review review;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final date = review.date.toLocal();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: colors.surfaceContainerHighest,
                foregroundColor: colors.onSurfaceVariant,
                child: const Icon(Icons.person_outline_rounded, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  review.author,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (menu != null) menu!,
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              const Icon(Icons.star_rounded, color: Colors.orange, size: 19),
              Text(
                review.rating?.toStringAsFixed(1) ?? '별점 없음',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                ' · ${date.year}.$month.$day',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(review.body, style: const TextStyle(fontSize: 15, height: 1.55)),
          const SizedBox(height: 12),
          if (showDivider) const Divider(height: 1),
        ],
      ),
    );
  }
}
