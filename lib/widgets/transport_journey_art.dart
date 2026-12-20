import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'khidma_design.dart';

/// Decorative route artwork, deliberately distinct from a live location map.
class TransportJourneyArt extends StatelessWidget {
  const TransportJourneyArt({super.key, this.shared = false});
  final bool shared;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: _JourneyPainter(shared),
      size: const Size(180, 140),
    ),
  );
}

class _JourneyPainter extends CustomPainter {
  const _JourneyPainter(this.shared);
  final bool shared;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 180, size.height / 140);
    final paint = Paint()..isAntiAlias = true;
    canvas.drawCircle(
      const Offset(105, 65),
      58,
      paint..color = const Color(0xFF614238),
    );
    final road = Path()
      ..moveTo(-5, 124)
      ..cubicTo(34, 124, 25, 62, 73, 68)
      ..cubicTo(127, 76, 109, 12, 184, 12);
    canvas.drawPath(
      road,
      paint
        ..color = const Color(0xFF876456)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 28
        ..strokeCap = StrokeCap.round,
    );
    for (final metric in road.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 17) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + 7, metric.length)),
          paint
            ..color = const Color(0xFFD7B8A3)
            ..strokeWidth = 2,
        );
      }
    }
    paint.style = PaintingStyle.fill;
    for (final point in [const Offset(21, 111), const Offset(154, 16)]) {
      canvas.drawCircle(point, 9, paint..color = const Color(0xFFF6E8D9));
      canvas.drawCircle(point, 3.5, paint..color = KhidmaColors.accent);
    }
    canvas.save();
    canvas.translate(89, 64);
    canvas.rotate(-.64);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-16, -29, 38, 65),
        const Radius.circular(12),
      ),
      paint..color = const Color(0x4D170F0C),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-20, -33, 38, 65),
        const Radius.circular(12),
      ),
      paint..color = const Color(0xFFE4A57E),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-15, -19, 28, 35),
        const Radius.circular(8),
      ),
      paint..color = KhidmaColors.primary,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12, -15, 22, 11),
        const Radius.circular(4),
      ),
      paint..color = const Color(0xFFA9907C),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12, 6, 22, 7),
        const Radius.circular(3),
      ),
      paint..color = const Color(0xFFA9907C),
    );
    for (final x in [-13.0, 7.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, -29, 5, 3),
          const Radius.circular(2),
        ),
        paint..color = Colors.white,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 26, 5, 3),
          const Radius.circular(2),
        ),
        paint..color = KhidmaColors.accent,
      );
    }
    canvas.restore();
    if (shared) {
      for (final x in [121.0, 145.0]) {
        canvas.drawCircle(
          Offset(x, 100),
          14,
          paint..color = KhidmaColors.softGreen,
        );
        canvas.drawCircle(Offset(x, 96), 4, paint..color = KhidmaColors.accent);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - 6, 102, 12, 5),
            const Radius.circular(3),
          ),
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_JourneyPainter oldDelegate) =>
      oldDelegate.shared != shared;
}
