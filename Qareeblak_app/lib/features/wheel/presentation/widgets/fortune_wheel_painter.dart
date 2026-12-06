import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/wheel_models.dart';

/// Custom painter rendering the Wheel of Fortune segments and Arabic labels.
class FortuneWheelPainter extends CustomPainter {
  const FortuneWheelPainter({
    required this.prizes,
    required this.borderColor,
  });

  final List<WheelPrizeModel> prizes;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (prizes.isEmpty) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final sliceAngle = (2 * math.pi) / prizes.length;

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = Colors.white
      ..strokeWidth = 2.5;

    for (var i = 0; i < prizes.length; i++) {
      final startAngle = i * sliceAngle;
      fillPaint.color = prizes[i].color;
      canvas.drawArc(rect, startAngle, sliceAngle, true, fillPaint);
      canvas.drawArc(rect, startAngle, sliceAngle, true, strokePaint);

      // Draw crisp label radially inside slice
      final midAngle = startAngle + sliceAngle / 2;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(midAngle);

      final textPainter = TextPainter(
        text: TextSpan(
          text: prizes[i].name,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.rtl,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: radius * 0.56);

      textPainter.paint(
        canvas,
        Offset(radius * 0.32, -textPainter.height / 2),
      );
      canvas.restore();
    }

    // Outer ring
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = borderColor
      ..strokeWidth = 6;
    canvas.drawCircle(center, radius - 3, ringPaint);

    // Center hub
    canvas.drawCircle(
      center,
      16,
      Paint()..color = borderColor,
    );
    canvas.drawCircle(
      center,
      16,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant FortuneWheelPainter oldDelegate) {
    return oldDelegate.prizes != prizes ||
        oldDelegate.borderColor != borderColor;
  }
}
