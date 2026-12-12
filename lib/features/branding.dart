import 'package:flutter/material.dart';

/// The supplied AttendX AX monogram, drawn as flat vector geometry.
class AttendXMark extends StatelessWidget {
  const AttendXMark({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : Colors.black;
    return CustomPaint(size: Size.square(size), painter: _MarkPainter(color));
  }
}

class AttendXWordmark extends StatelessWidget {
  const AttendXWordmark({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const AttendXMark(),
      const SizedBox(width: 8),
      Flexible(
        child: Text.rich(
          TextSpan(
            text: 'Attend',
            children: [
              TextSpan(
                text: 'X',
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
      ),
    ],
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    canvas.drawPath(
      Path()
        ..moveTo(93.000, 16.821)
        ..lineTo(82.445, 16.821)
        ..lineTo(47.201, 74.368)
        ..lineTo(37.747, 59.316)
        ..lineTo(32.791, 68.035)
        ..lineTo(42.061, 83.271)
        ..lineTo(52.249, 83.179)
        ..lineTo(63.905, 64.180)
        ..lineTo(75.470, 83.179)
        ..lineTo(85.841, 83.179)
        ..lineTo(69.320, 55.277)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(46.375, 16.729)
        ..lineTo(7.000, 83.271)
        ..lineTo(17.280, 83.179)
        ..lineTo(46.283, 34.626)
        ..lineTo(55.736, 50.046)
        ..lineTo(61.060, 41.785)
        ..close(),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
