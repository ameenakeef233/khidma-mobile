import 'package:flutter/material.dart';

import 'khidma_design.dart';

class TransportMapPreview extends StatelessWidget {
  const TransportMapPreview({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 180,
      decoration: BoxDecoration(
        color: const Color(0xFFDDEFE4),
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.42,
              child: CustomPaint(painter: _MapLinesPainter()),
            ),
          ),
          const Positioned(
            left: 42,
            top: 50,
            child: Icon(
              Icons.location_on_rounded,
              color: KhidmaColors.primary,
              size: 34,
            ),
          ),
          Positioned(
            right: 44,
            bottom: 42,
            child: Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(
                color: KhidmaColors.deepGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.flag_rounded,
                size: 17,
                color: Colors.white,
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomLeft,
            child: Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                borderRadius: KhidmaLayout.smallRadius,
              ),
              child: Text(
                'Map preview',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: KhidmaColors.deepGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = KhidmaColors.primary
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(28, size.height * 0.22)
      ..cubicTo(
        size.width * 0.33,
        size.height * 0.48,
        size.width * 0.62,
        size.height * 0.1,
        size.width - 26,
        size.height * 0.68,
      );
    canvas.drawPath(path, paint);
    canvas.drawLine(
      Offset(0, size.height * 0.78),
      Offset(size.width * 0.52, size.height * 0.42),
      paint..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
