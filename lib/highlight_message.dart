import 'package:flutter/material.dart';

import 'catalog.dart';

/// Two-line centered message whose first line gets a hand-drawn yellow
/// underline, used for empty and gated states.
class HighlightMessage extends StatelessWidget {
  const HighlightMessage({
    super.key,
    required this.highlight,
    required this.message,
  });

  final String highlight;
  final String message;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, height: 1.4);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          foregroundPainter: const YellowUnderline(),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(highlight, textAlign: TextAlign.center, style: style),
          ),
        ),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center, style: style),
      ],
    );
  }
}

class YellowUnderline extends CustomPainter {
  const YellowUnderline();

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 3;
    final width = size.width;
    final line = Path()
      ..moveTo(2, y)
      ..cubicTo(width * .34, y - 5, width * .67, y + 4, width - 2, y);
    canvas.drawPath(
      line,
      Paint()
        ..color = brandYellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(YellowUnderline oldDelegate) => false;
}
