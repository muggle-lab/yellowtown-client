import 'package:flutter/material.dart';

import 'catalog.dart';

class EmptyReviews extends StatelessWidget {
  const EmptyReviews({super.key, required this.onWrite});

  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                children: [
                  Image.asset(
                    'assets/review-diary.png',
                    width: 120,
                    height: 120,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(height: 22),
                  Text(
                    '아직 학부모 후기가 없어요',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '이곳에서의 경험을 들려주세요.\n다른 학부모가 유치원을 알아보는 데 도움이 돼요.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.6,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: brandYellow,
              foregroundColor: Colors.black87,
              minimumSize: const Size.fromHeight(48),
              shape: const StadiumBorder(),
            ),
            onPressed: onWrite,
            child: const Text('첫 후기 작성하기'),
          ),
        ),
      ],
    );
  }
}
