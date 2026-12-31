import 'kindergarten_review_summary.dart';
import 'review_ai_summary.dart' show ParentReviewsTitle;
import 'catalog.dart';
import 'external_reviews.dart';
import 'package:flutter/material.dart';

class EmptyReviews extends StatelessWidget {
  const EmptyReviews({super.key, required this.onWrite, this.school});

  final Institution? school;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Align(
            alignment: school == null ? Alignment.center : Alignment.topCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                children: [
                  if (school != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: KindergartenReviewSummary(
                        school!.id.substring('kindergarten:'.length),
                      ),
                    ),
                    const SizedBox(
                      width: double.infinity,
                      child: ParentReviewsTitle(),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Image.asset(
                    'assets/review-diary.png',
                    width: school == null ? 120 : 98,
                    height: school == null ? 120 : 98,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '아직 노랑동네 학부모 후기가 없어요',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    school != null
                        ? '첫 후기로 다른 학부모에게 도움을 주세요.'
                        : '이곳에서의 경험을 들려주세요.\n다른 학부모가 유치원을 알아보는 데 도움이 돼요.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.6,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (school != null) ExternalReviews(school!),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 19),
            onPressed: onWrite,
            label: Text(school == null ? '후기 작성하기' : '첫 후기 작성하기'),
          ),
        ),
      ],
    );
  }
}
