import 'dart:math' as math;

import 'package:flutter/material.dart';

const mapWidth = 390.0;
const mapHeight = 820.0;
const exampleCenter = Offset(199, 446);

class ExampleMap extends CustomPainter {
  const ExampleMap(this.dark);

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final land = dark ? const Color(0xff27313b) : const Color(0xffe9e3d8);
    final block = dark ? const Color(0xff212a34) : const Color(0xffded8ce);
    final road = dark ? const Color(0xff404b59) : const Color(0xfffaf8f3);
    final park = dark ? const Color(0xff2b453b) : const Color(0xffc6dba8);
    final river = dark ? const Color(0xff386476) : const Color(0xffa4d4df);

    canvas.drawRect(Offset.zero & size, Paint()..color = land);
    canvas.save();
    canvas.translate(199, 390);
    canvas.rotate(-.56);
    final random = math.Random(177);
    for (var row = -11; row < 11; row++) {
      for (var col = -7; col < 7; col++) {
        final x = col * 64.0 + (row.isEven ? 0 : 9);
        final y = row * 44.0;
        final isPark = random.nextInt(14) == 0;
        final parcel = RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 4, y + 3, 56, 38),
          const Radius.circular(3),
        );
        canvas.drawRRect(parcel, Paint()..color = isPark ? park : block);
        if (isPark) continue;
        for (var i = 0; i < 3; i++) {
          final left = x + 7 + 17 * i;
          final top = y + 7 + random.nextInt(9);
          final width = 9 + random.nextDouble() * 6;
          final height = 13 + random.nextDouble() * 13;
          final building = Rect.fromLTWH(left, top, width, height);
          canvas.drawRect(
            building.shift(const Offset(1, 1)),
            Paint()
              ..color = dark
                  ? const Color(0xff1a222b)
                  : const Color(0xffcfc7ba),
          );
          canvas.drawRect(building, Paint()..color = land);
        }
      }
    }

    void street(Path path, double width, Color color) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width,
      );
    }

    final waterway = Path()
      ..moveTo(90, -620)
      ..cubicTo(15, -310, 5, -153, 47, 20)
      ..cubicTo(92, 195, 171, 302, 173, 600);
    street(waterway, 66, park);
    street(waterway, 32, river);
    street(
      Path()
        ..moveTo(-480, -98)
        ..quadraticBezierTo(5, -101, 476, -76),
      15,
      road,
    );
    street(
      Path()
        ..moveTo(-480, 155)
        ..quadraticBezierTo(-35, 129, 478, 173),
      13,
      road,
    );
    street(
      Path()
        ..moveTo(-209, -560)
        ..quadraticBezierTo(-159, 2, -197, 570),
      11,
      road,
    );
    canvas.restore();

    final labelColor = dark ? const Color(0xffb3c5c7) : const Color(0xff50645c);
    void label(String text, Offset point, {double angle = 0}) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'WantedSans',
            color: labelColor,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.rotate(angle);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
      painter.dispose();
    }

    label('안양천', const Offset(164, 295), angle: .88);
    label('안양천서로', const Offset(240, 390), angle: .82);
    label('안양6동', const Offset(114, 482));
    label('만안구', const Offset(251, 675));

    canvas.drawCircle(
      exampleCenter,
      22,
      Paint()..color = const Color(0x392d9cff),
    );
    canvas.drawCircle(exampleCenter, 8, Paint()..color = Colors.white);
    canvas.drawCircle(
      exampleCenter,
      6,
      Paint()..color = const Color(0xff258aef),
    );
  }

  @override
  bool shouldRepaint(ExampleMap oldDelegate) => oldDelegate.dark != dark;
}
