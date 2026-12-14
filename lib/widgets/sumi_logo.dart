import 'package:flutter/material.dart';

import '../theme/sumi_colors.dart';

class SumiLogo extends StatelessWidget {
  const SumiLogo({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 34.0 : 44.0;
    final fontSize = compact ? 34.0 : 42.0;

    return Semantics(
      label: 'Sumi',
      image: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'S',
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              height: 1,
              fontWeight: FontWeight.w900,
              letterSpacing: -3,
            ),
          ),
          SizedBox(
            width: size + 2,
            height: size,
            child: CustomPaint(painter: _SumiMarkPainter()),
          ),
          Text(
            'mi',
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              height: 1,
              fontWeight: FontWeight.w900,
              letterSpacing: -3,
            ),
          ),
        ],
      ),
    );
  }
}

class _SumiMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final purple = Paint()..color = SumiColors.purple;
    final deepPurple = Paint()..color = const Color(0xFF4300C8);
    final white = Paint()..color = Colors.white;

    final head = Path()
      ..moveTo(size.width * 0.06, size.height * 0.62)
      ..cubicTo(
        size.width * 0.04,
        size.height * 0.26,
        size.width * 0.25,
        size.height * 0.05,
        size.width * 0.56,
        size.height * 0.08,
      )
      ..cubicTo(
        size.width * 0.89,
        size.height * 0.11,
        size.width * 0.98,
        size.height * 0.38,
        size.width * 0.84,
        size.height * 0.72,
      )
      ..cubicTo(
        size.width * 0.71,
        size.height * 0.98,
        size.width * 0.26,
        size.height * 0.99,
        size.width * 0.06,
        size.height * 0.62,
      )
      ..close();
    canvas.drawPath(head, purple);

    final topFlare = Path()
      ..moveTo(size.width * 0.58, size.height * 0.17)
      ..cubicTo(
        size.width * 0.68,
        -size.height * 0.02,
        size.width * 0.88,
        -size.height * 0.03,
        size.width * 0.98,
        size.height * 0.02,
      )
      ..cubicTo(
        size.width * 0.93,
        size.height * 0.25,
        size.width * 0.76,
        size.height * 0.34,
        size.width * 0.58,
        size.height * 0.32,
      )
      ..close();
    canvas.drawPath(topFlare, deepPurple);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.49, size.height * 0.51),
        width: size.width * 0.63,
        height: size.height * 0.34,
      ),
      white,
    );

    final eye = Paint()..color = SumiColors.purple;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.37, size.height * 0.51),
        width: size.width * 0.11,
        height: size.height * 0.20,
      ),
      eye,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.61, size.height * 0.51),
        width: size.width * 0.11,
        height: size.height * 0.20,
      ),
      eye,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
