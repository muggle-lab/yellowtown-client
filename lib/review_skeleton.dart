import 'package:flutter/material.dart';

/// 실제 글줄과 같은 높이([line])를 차지하는 자리표시 막대.
class _Bar extends StatelessWidget {
  const _Bar(this.fraction, {this.height = 12, double? line})
    : line = line ?? height;

  final double fraction;
  final double height;
  final double line;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: line,
    child: FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: fraction,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
      ),
    ),
  );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton(this.title, {required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$title 불러오는 중',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    ),
  );
}

/// AI 요약 자리.
class AiSummarySkeleton extends StatelessWidget {
  const AiSummarySkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 8, bottom: 16),
    child: _Skeleton(
      'AI 요약',
      children: [
        _Bar(.28, height: 18, line: 26),
        SizedBox(height: 12),
        _Bar(1, line: 26),
        _Bar(.94, line: 26),
        _Bar(.62, line: 26),
        SizedBox(height: 12),
        _Bar(.7, height: 10, line: 18),
        SizedBox(height: 20),
        Divider(height: 1),
      ],
    ),
  );
}

/// 학부모 후기 카드 두 개 자리.
class ParentReviewsSkeleton extends StatelessWidget {
  const ParentReviewsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _Skeleton(
    '학부모 후기',
    children: [
      for (var i = 0; i < 2; i++) ...[
        const SizedBox(height: 16),
        Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Bar(.3, height: 14, line: 20),
                  SizedBox(height: 2),
                  _Bar(.48, line: 20),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const _Bar(1, line: 25),
        _Bar(i == 0 ? .72 : .54, line: 25),
        const SizedBox(height: 12),
        if (i == 0) const Divider(height: 1),
      ],
    ],
  );
}

/// 연관 후기 글 목록 자리.
class RelatedPostsSkeleton extends StatelessWidget {
  const RelatedPostsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _Skeleton(
    '연관 후기',
    children: [
      for (var i = 0; i < 5; i++) ...[
        if (i > 0) const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Bar(.4, line: 18),
              const SizedBox(height: 8),
              _Bar(const [.86, .7, .78][i % 3], height: 16, line: 24),
            ],
          ),
        ),
      ],
    ],
  );
}
