import 'package:flutter/material.dart';
import 'catalog.dart';
import 'profile_avatar.dart';
import 'profile_name.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

class ReviewTile extends StatelessWidget {
  const ReviewTile({
    super.key,
    required this.review,
    this.menu,
    this.profileUser,
    this.isMine = false,
    this.showDivider = true,
  });

  final bool isMine;
  final bool showDivider;
  final Review review;
  final Widget? menu;
  final User? profileUser;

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
              ExcludeSemantics(
                child: ProfileAvatar(user: profileUser, size: 52, blur: true),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reviewAuthorName(review.author),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: brandYellow,
                          size: 19,
                        ),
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
                  ],
                ),
              ),
              if (isMine)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: brandYellow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    child: Text(
                      '내 후기',
                      style: TextStyle(
                        color: onBrandYellow,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              if (menu != null) menu!,
            ],
          ),
          const SizedBox(height: 8),
          Text(
            review.body,
            style: TextStyle(
              fontSize: 16,
              height: 1.55,
              color: colors.brightness == Brightness.light
                  ? Colors.black
                  : colors.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          if (showDivider) const Divider(height: 1),
        ],
      ),
    );
  }
}
