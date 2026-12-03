import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Subtle, non-interactive background watermark attributed to Shashank Gowda NB.
class EncryWatermark extends StatelessWidget {
  final Widget child;
  final String text;

  const EncryWatermark({
    super.key,
    required this.child,
    this.text = 'SHASHANK GOWDA NB',
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _WatermarkPainter(text: text),
            ),
          ),
        ),
      ],
    );
  }
}

class _WatermarkPainter extends CustomPainter {
  final String text;

  _WatermarkPainter({required this.text});

  @override
  void paint(Canvas canvas, Size size) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.035),
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 3.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    const stepX = 280.0;
    const stepY = 170.0;

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 6); // -30 degrees diagonal watermark

    final diag = math.sqrt(size.width * size.width + size.height * size.height);
    for (double y = -diag; y < diag; y += stepY) {
      for (double x = -diag; x < diag; x += stepX) {
        final offsetX = ((y ~/ stepY).isOdd) ? stepX * 0.5 : 0.0;
        textPainter.paint(canvas, Offset(x + offsetX, y));
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WatermarkPainter oldDelegate) => oldDelegate.text != text;
}
