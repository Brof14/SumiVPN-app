import 'package:flutter/material.dart';

import '../theme/sumi_colors.dart';

class SumiLogo extends StatelessWidget {
  const SumiLogo({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final width = compact ? 138.0 : 166.0;
    final height = compact ? 43.0 : 51.0;

    return Semantics(
      label: 'Sumi',
      image: true,
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _SumiLogoPainter(),
        ),
      ),
    );
  }
}

class _SumiLogoPainter extends CustomPainter {
  static const _wordStyle = TextStyle(
    color: Colors.white,
    fontSize: 46,
    height: 1,
    fontWeight: FontWeight.w900,
    letterSpacing: -3.5,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 51;
    canvas.save();
    canvas.scale(scale);

    final sPainter = TextPainter(
      text: const TextSpan(text: 'S', style: _wordStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    sPainter.paint(canvas, const Offset(0, 0));

    final markX = sPainter.width - 1;
    _paintMascot(canvas, markX, 1);

    final miPainter = TextPainter(
      text: const TextSpan(text: 'mi', style: _wordStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    miPainter.paint(canvas, Offset(markX + 47, 0));

    _paintFloatingLeaf(canvas, markX + 112, 0);

    canvas.restore();
  }

  void _paintMascot(Canvas canvas, double x, double y) {
    final purple = Paint()..color = SumiColors.purple;
    final deepPurple = Paint()..color = const Color(0xFF4300C8);
    final white = Paint()..color = Colors.white;

    final body = Path()
      ..moveTo(x + 8, y + 39)
      ..cubicTo(x + 22, y + 24, x + 43, y + 18, x + 62, y + 20)
      ..cubicTo(x + 56, y + 40, x + 35, y + 52, x + 4, y + 48)
      ..close();
    canvas.drawPath(body, purple);

    final head = Path()
      ..moveTo(x + 2, y + 29)
      ..cubicTo(x - 1, y + 13, x + 9, y + 1, x + 28, y + 1)
      ..cubicTo(x + 48, y + 1, x + 59, y + 14, x + 55, y + 31)
      ..cubicTo(x + 51, y + 46, x + 27, y + 47, x + 11, y + 39)
      ..cubicTo(x + 6, y + 36, x + 3, y + 33, x + 2, y + 29)
      ..close();
    canvas.drawPath(head, purple);

    final topEar = Path()
      ..moveTo(x + 38, y + 9)
      ..cubicTo(x + 43, y - 2, x + 55, y - 2, x + 64, y + 2)
      ..cubicTo(x + 60, y + 15, x + 50, y + 19, x + 39, y + 17)
      ..close();
    canvas.drawPath(topEar, deepPurple);

    final sideEar = Path()
      ..moveTo(x + 46, y + 25)
      ..cubicTo(x + 54, y + 22, x + 61, y + 26, x + 65, y + 32)
      ..cubicTo(x + 57, y + 37, x + 49, y + 35, x + 43, y + 31)
      ..close();
    canvas.drawPath(sideEar, deepPurple);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(x + 29, y + 24),
        width: 48,
        height: 22,
      ),
      white,
    );

    final eyes = Paint()..color = SumiColors.purple;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(x + 19, y + 24),
        width: 7,
        height: 12,
      ),
      eyes,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(x + 39, y + 24),
        width: 7,
        height: 12,
      ),
      eyes,
    );
  }

  void _paintFloatingLeaf(Canvas canvas, double x, double y) {
    final leaf = Path()
      ..moveTo(x, y + 20)
      ..cubicTo(x + 2, y + 1, x + 24, y - 2, x + 38, y + 1)
      ..cubicTo(x + 31, y + 17, x + 15, y + 25, x, y + 20)
      ..close();
    canvas.drawPath(leaf, Paint()..color = SumiColors.purple);
  }

  @override
  bool shouldRepaint(covariant _SumiLogoPainter oldDelegate) => false;
}
