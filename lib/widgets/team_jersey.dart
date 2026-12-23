import 'package:flutter/material.dart';

enum JerseyStyle { solid, striped, split }

class TeamJersey extends StatelessWidget {
  const TeamJersey({super.key, required this.color, this.style = JerseyStyle.solid, this.size = 34});
  final Color color;
  final JerseyStyle style;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: CustomPaint(painter: _JerseyPainter(color, style)));
}
class _JerseyPainter extends CustomPainter {
  _JerseyPainter(this.color, this.style);
  final Color color;
  final JerseyStyle style;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 40, size.height / 40);
    final path = Path()..moveTo(12, 4)..lineTo(16, 3)..quadraticBezierTo(20, 11, 24, 3)..lineTo(28, 4)..lineTo(38, 12)..lineTo(32, 21)..lineTo(28, 18)..lineTo(28, 37)..lineTo(12, 37)..lineTo(12, 18)..lineTo(8, 21)..lineTo(2, 12)..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.save(); canvas.clipPath(path);
    final accent = Paint()..color = Colors.white.withValues(alpha: .82);
    if (style == JerseyStyle.striped) {
      for (final x in [13.0, 19.0, 25.0]) { canvas.drawRect(Rect.fromLTWH(x, 7, 2.5, 33), accent); }
    } else if (style == JerseyStyle.split) { canvas.drawRect(const Rect.fromLTWH(20, 4, 20, 36), accent); }
    canvas.restore();
    canvas.drawPath(path, Paint()..color = const Color(0xff333333)..style = PaintingStyle.stroke..strokeWidth = .9);
    canvas.restore();
  }
  @override bool shouldRepaint(covariant _JerseyPainter oldDelegate) => color != oldDelegate.color || style != oldDelegate.style;
}
