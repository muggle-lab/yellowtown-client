import 'package:flutter/material.dart';

import 'catalog.dart';

/// 후기 열람 조건을 채우지 못했을 때 보여주는 잠금 안내.
class LockedReviews extends StatelessWidget {
  const LockedReviews({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        const ExcludeSemantics(child: _LockedCard()),
        const SizedBox(height: 24),
        Text(
          '학부모 후기가 잠겨 있어요',
          textAlign: TextAlign.center,
          style: text.titleLarge?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            height: 1.4,
            color: const Color(0xff262622),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '로그인한 계정에 직접 쓴 후기가\n1건 이상 있으면 열람할 수 있어요.',
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            height: 1.55,
            color: const Color(0xff66665f),
          ),
        ),
      ],
    );
  }
}

const _placeholder = Color(0xffe4e5df);

class _LockedCard extends StatelessWidget {
  const _LockedCard();

  @override
  Widget build(BuildContext context) => Container(
    height: 136,
    decoration: BoxDecoration(
      color: const Color(0xfff7f7f5),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        const Padding(
          padding: EdgeInsets.all(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: _placeholder,
                    child: Icon(Icons.person, size: 20, color: Colors.white),
                  ),
                  SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Bar(width: 68),
                      SizedBox(height: 6),
                      _Bar(width: 45, height: 7),
                    ],
                  ),
                  Spacer(),
                  _Stars(),
                ],
              ),
              SizedBox(height: 16),
              _Bar(),
              SizedBox(height: 10),
              FractionallySizedBox(widthFactor: .85, child: _Bar()),
              SizedBox(height: 10),
              FractionallySizedBox(widthFactor: .63, child: _Bar()),
            ],
          ),
        ),
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: brandYellow,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 5),
          ),
          child: const Icon(
            Icons.lock_outline_rounded,
            size: 26,
            color: Color(0xff262622),
          ),
        ),
      ],
    ),
  );
}

class _Stars extends StatelessWidget {
  const _Stars();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < 5; i++)
        const Icon(Icons.star_rounded, size: 16, color: _placeholder),
    ],
  );
}

class _Bar extends StatelessWidget {
  const _Bar({this.width = double.infinity, this.height = 10});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: _placeholder,
      borderRadius: BorderRadius.circular(height / 2),
    ),
  );
}
