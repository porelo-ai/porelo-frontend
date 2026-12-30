import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// git's sign of a branch, which the icon set has none of, in the size of an icon.
class BranchSign extends StatelessWidget {
  /// Constructor taking its color.
  const BranchSign({required this.color, super.key});

  /// What it is drawn in.
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(IconTheme.of(context).size!), painter: _Sign(color));
}

/// Three commits of two lines, on the grid of 24 an icon is drawn on.
class _Sign extends CustomPainter {
  _Sign(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = Sizes.signLine;
    for (final commit in const <Offset>[Offset(7, 6), Offset(7, 18), Offset(17, 9)]) {
      canvas.drawCircle(commit, 2.2, line);
    }
    canvas.drawPath(
      Path()
        ..moveTo(7, 8.2)
        ..lineTo(7, 15.8)
        ..moveTo(17, 11.2)
        ..cubicTo(17, 14.2, 12, 13.8, 7.6, 16),
      line,
    );
  }

  @override
  bool shouldRepaint(_Sign oldDelegate) => color != oldDelegate.color;
}
