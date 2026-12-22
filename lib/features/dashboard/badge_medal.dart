import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Kulatý odznak s medailí nebo hvězdou. Vlastní kresba ve stylu Edookitu
/// (jeho obrázky aplikace neobsahuje).
class BadgeMedal extends StatelessWidget {
  const BadgeMedal(this.tier, {super.key, this.size = 80});

  /// Třída odznaku z webu, např. `course-golden`, `average-silver`.
  final String tier;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MedalPainter(
      star: !tier.startsWith('course'),
      metal: tier.contains('silver')
          ? const Color(0xFFDDE3EA)
          : tier.contains('bronze')
          ? const Color(0xFFE8A86B)
          : const Color(0xFFFFE82E),
    ),
  );
}

class _MedalPainter extends CustomPainter {
  const _MedalPainter({required this.star, required this.metal});
  final bool star;
  final Color metal;

  static const _blue = Color(0xFF1F8FC6);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    final line = Paint()
      ..color = _blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.035
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawCircle(c, r * 0.97, Paint()..color = Colors.white)
      ..drawCircle(c, r * 0.97, line)
      ..drawCircle(
        c,
        r * 0.87,
        Paint()
          ..color = star ? const Color(0xFFB5DFF8) : const Color(0xFF6BFB87),
      )
      ..drawCircle(c, r * 0.87, line)
      ..save()
      ..clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r * 0.86)));
    final fill = Paint()..color = metal;

    if (star) {
      // Stuha a hvězda s paprsky.
      canvas.drawPath(
        Path()
          ..moveTo(r * 0.72, 0)
          ..quadraticBezierTo(r * 0.72, r * 0.55, r, r * 0.72)
          ..quadraticBezierTo(r * 1.28, r * 0.55, r * 1.34, 0),
        line,
      );
      final p = Path();
      final sc = Offset(r, r * 1.17);
      for (var i = 0; i < 10; i++) {
        final a = -math.pi / 2 + i * math.pi / 5;
        final d = i.isEven ? r * 0.5 : r * 0.22;
        final o = sc + Offset(math.cos(a), math.sin(a)) * d;
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      p.close();
      canvas
        ..drawPath(p, fill)
        ..drawPath(p, line);
      for (final a in [-0.3, 0.35, math.pi - 0.35, math.pi + 0.3]) {
        final d = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(
          sc + d * r * 0.56,
          sc + d * r * 0.7,
          Paint()
            ..color = Colors.white
            ..strokeWidth = r * 0.04
            ..strokeCap = StrokeCap.round,
        );
      }
    } else {
      // Dvě stuhy a medaile.
      for (final s in [-1, 1]) {
        final ribbon = Path()
          ..moveTo(r + s * r * 0.56, r * 0.02)
          ..lineTo(r + s * r * 0.2, r * 0.02)
          ..lineTo(r - s * r * 0.04, r * 0.72)
          ..lineTo(r + s * r * 0.2, r * 0.84)
          ..close();
        canvas
          ..drawPath(ribbon, fill)
          ..drawPath(ribbon, line);
      }
      final m = Offset(r, r * 1.24);
      canvas
        ..drawCircle(m, r * 0.4, fill)
        ..drawCircle(m, r * 0.4, line);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final d = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(m + d * r * 0.13, m + d * r * 0.25, line);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MedalPainter o) => o.star != star || o.metal != metal;
}
