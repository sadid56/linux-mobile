import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Renders an original-feel vector emblem for each supported distribution.
class DistroLogo extends StatelessWidget {
  const DistroLogo({
    super.key,
    required this.distroId,
    this.size = 44,
    this.highlighted = false,
  });

  final String distroId;
  final double size;
  final bool highlighted;

  static Color brandColorFor(String distroId) {
    if (distroId.startsWith('debian')) return const Color(0xFFD70A53);
    if (distroId.startsWith('ubuntu')) return const Color(0xFFE95420);
    if (distroId.startsWith('fedora')) return const Color(0xFF51A2DA);
    return const Color(0xFF1793D1);
  }

  @override
  Widget build(BuildContext context) {
    final brand = brandColorFor(distroId);
    final bgColor = brand.withValues(alpha: highlighted ? 0.22 : 0.14);
    final fgColor = brand;

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(size * 0.29),
        border: highlighted
            ? Border.all(color: brand.withValues(alpha: 0.55), width: 1.5)
            : null,
      ),
      child: CustomPaint(
        painter: _painterFor(distroId, fgColor),
      ),
    );
  }

  CustomPainter _painterFor(String id, Color color) {
    if (id.startsWith('debian')) return _DebianLogoPainter(color: color);
    if (id.startsWith('ubuntu')) return _UbuntuLogoPainter(color: color);
    if (id.startsWith('fedora')) return _FedoraLogoPainter(color: color);
    return _ArchLogoPainter(color: color);
  }
}

class _DebianLogoPainter extends CustomPainter {
  const _DebianLogoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.50;
    final cy = h * 0.44;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Iconic Debian tapered spiral swirl (outer curl -> inner eye -> tail)
    final outer = Path();
    const steps = 64;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      // Start near bottom-right tail, sweep counter-clockwise tightening inward
      final angle = (0.72 * math.pi) + t * (2.55 * math.pi);
      final radius = (w * 0.44) * (1.0 - t * 0.70);
      final x = cx + math.cos(angle) * radius * 0.96;
      final y = cy + math.sin(angle) * radius * 1.02 + (t < 0.22 ? (0.22 - t) * h * 0.48 : 0);
      if (i == 0) {
        outer.moveTo(x, y);
      } else {
        outer.lineTo(x, y);
      }
    }
    stroke.strokeWidth = w * 0.135;
    canvas.drawPath(outer, stroke);

    // Inner curl highlight tip
    final innerDot = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(Offset(cx - w * 0.02, cy + h * 0.03), w * 0.075, innerDot);
  }

  @override
  bool shouldRepaint(covariant _DebianLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _UbuntuLogoPainter extends CustomPainter {
  const _UbuntuLogoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.5);
    final ringRadius = w * 0.30;

    final ringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.14
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;

    // 3 segmented arcs forming the Ubuntu "Circle of Friends"
    const gap = 0.28;
    const sweep = (2 * math.pi / 3) - gap;
    for (var i = 0; i < 3; i++) {
      final start = (i * 2 * math.pi / 3) + gap / 2 + 0.08;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: ringRadius),
        start,
        sweep,
        false,
        ringPaint,
      );
    }

    // 3 outer circle nodes
    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final nodeRadius = w * 0.105;
    final nodeOrbit = w * 0.39;
    for (var i = 0; i < 3; i++) {
      final angle = (i * 2 * math.pi / 3) - math.pi / 6;
      canvas.drawCircle(
        Offset(
          center.dx + math.cos(angle) * nodeOrbit,
          center.dy + math.sin(angle) * nodeOrbit,
        ),
        nodeRadius,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _UbuntuLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _FedoraLogoPainter extends CustomPainter {
  const _FedoraLogoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = w * 0.45;

    // Iconic Fedora rounded-speech-bubble badge
    final bgPath = Path()
      ..moveTo(w * 0.50, h * 0.05)
      ..arcToPoint(
        Offset(w * 0.95, h * 0.50),
        radius: Radius.circular(r),
      )
      ..arcToPoint(
        Offset(w * 0.50, h * 0.95),
        radius: Radius.circular(r),
      )
      ..lineTo(w * 0.18, h * 0.95)
      ..quadraticBezierTo(w * 0.05, h * 0.95, w * 0.05, h * 0.82)
      ..lineTo(w * 0.05, h * 0.50)
      ..arcToPoint(
        Offset(w * 0.50, h * 0.05),
        radius: Radius.circular(r),
      )
      ..close();

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(bgPath, fillPaint);

    // Stylized white inner 'f' infinity stroke
    final fPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.115
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Lower-left loop
    canvas.drawCircle(Offset(w * 0.40, h * 0.64), w * 0.145, fPaint);
    // Upper-right arch & vertical stem
    final stem = Path()
      ..moveTo(w * 0.545, h * 0.64)
      ..lineTo(w * 0.545, h * 0.36)
      ..arcToPoint(
        Offset(w * 0.77, h * 0.33),
        radius: Radius.circular(w * 0.13),
        clockwise: true,
      );
    canvas.drawPath(stem, fPaint);
    // Crossbar
    canvas.drawLine(
      Offset(w * 0.40, h * 0.495),
      Offset(w * 0.66, h * 0.495),
      fPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FedoraLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ArchLogoPainter extends CustomPainter {
  const _ArchLogoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final path = Path()
      ..moveTo(w * 0.50, 0)
      ..cubicTo(w * 0.45, h * 0.14, w * 0.40, h * 0.25, w * 0.34, h * 0.37)
      ..cubicTo(w * 0.38, h * 0.41, w * 0.43, h * 0.45, w * 0.50, h * 0.49)
      ..cubicTo(w * 0.42, h * 0.46, w * 0.36, h * 0.43, w * 0.31, h * 0.41)
      ..cubicTo(w * 0.21, h * 0.61, w * 0.11, h * 0.80, 0, h)
      ..cubicTo(w * 0.15, h * 0.91, w * 0.27, h * 0.85, w * 0.37, h * 0.83)
      ..cubicTo(w * 0.37, h * 0.79, w * 0.36, h * 0.75, w * 0.37, h * 0.70)
      ..cubicTo(w * 0.38, h * 0.60, w * 0.44, h * 0.55, w * 0.50, h * 0.55)
      ..cubicTo(w * 0.56, h * 0.55, w * 0.62, h * 0.60, w * 0.63, h * 0.70)
      ..cubicTo(w * 0.64, h * 0.75, w * 0.63, h * 0.79, w * 0.63, h * 0.83)
      ..cubicTo(w * 0.73, h * 0.85, w * 0.85, h * 0.91, w, h)
      ..cubicTo(w * 0.89, h * 0.80, w * 0.79, h * 0.61, w * 0.69, h * 0.41)
      ..cubicTo(w * 0.64, h * 0.43, w * 0.58, h * 0.46, w * 0.50, h * 0.49)
      ..cubicTo(w * 0.57, h * 0.45, w * 0.62, h * 0.41, w * 0.66, h * 0.37)
      ..cubicTo(w * 0.60, h * 0.25, w * 0.55, h * 0.14, w * 0.50, 0)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ArchLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}
