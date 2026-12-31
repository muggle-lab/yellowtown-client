import 'package:flutter/material.dart';

class _Bar extends StatelessWidget {
  const _Bar(this.width, this.height, {this.radius = 6});
  final double width, height, radius;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: width,
    child: Container(
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
    ),
  );
}

class DebateSkeleton extends StatelessWidget {
  const DebateSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: '육아 토론 불러오는 중',
    child: Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(21),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Bar(.4, 16),
          SizedBox(height: 28),
          _Bar(.94, 21),
          SizedBox(height: 8),
          _Bar(.59, 21),
          SizedBox(height: 18),
          _Bar(.82, 13),
          SizedBox(height: 9),
          _Bar(.71, 13),
          SizedBox(height: 24),
          _Bar(1, 50, radius: 13),
        ],
      ),
    ),
  );
}

class StoriesSkeleton extends StatelessWidget {
  const StoriesSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: '동네 이야기 불러오는 중',
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final width in [.75, .58, .86, .62, .8, .7]) ...[
            const SizedBox(height: 20),
            _Bar(width, 17),
            const SizedBox(height: 13),
            const _Bar(.96, 13),
            const SizedBox(height: 8),
            _Bar(width - .12, 13),
            const SizedBox(height: 22),
            const _Bar(.28, 12),
            const SizedBox(height: 18),
            const Divider(height: 1),
          ],
        ],
      ),
    ),
  );
}

class CommentsSkeleton extends StatelessWidget {
  const CommentsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: '댓글 불러오는 중',
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final width in [.86, .58, .72])
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _Bar(.38, 14),
                        const SizedBox(height: 10),
                        _Bar(width, 14),
                        const SizedBox(height: 12),
                        const _Bar(.28, 11),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
