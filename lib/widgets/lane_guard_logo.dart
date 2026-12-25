import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

class LaneGuardLogo extends StatelessWidget {
  const LaneGuardLogo({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1F2D3A), Color(0xFF111922)],
        ),
        borderRadius: BorderRadius.circular(size * 0.30),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.18),
            blurRadius: 12,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: CustomPaint(
        size: Size(size * 0.52, size * 0.52),
        painter: _LaneLogoPainter(),
      ),
    );
  }
}

class _LaneLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    final paint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 2.2 * sx
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(Offset(5 * sx, 19 * sy), Offset(9 * sx, 5 * sy), paint);
    canvas.drawLine(Offset(19 * sx, 19 * sy), Offset(15 * sx, 5 * sy), paint);
    canvas.drawLine(Offset(12 * sx, 17 * sy), Offset(12 * sx, 14 * sy), paint);
    canvas.drawLine(Offset(12 * sx, 10 * sy), Offset(12 * sx, 7 * sy), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
