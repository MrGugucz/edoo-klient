import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// Budík průměru jako na webu: půlkruh 5 (vlevo) → 1 (vpravo),
/// červená–oranžová–zelená, ručička plynule animuje na novou hodnotu.
class Gauge extends StatelessWidget {
  const Gauge({super.key, required this.value, this.size = 84});
  final double? value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: (value ?? 3).clamp(1, 5)),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => CustomPaint(
        size: Size(size, size * 0.6),
        painter: _GaugePainter(
          value: value == null ? null : v,
          good: e.gaugeGood,
          mid: e.gaugeMid,
          bad: e.gaugeBad,
          needle: Theme.of(context).colorScheme.onSurface,
          track: e.cardBorder,
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.value,
    required this.good,
    required this.mid,
    required this.bad,
    required this.needle,
    required this.track,
  });

  final double? value;
  final Color good, mid, bad, needle, track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * 0.92);
    final r = math.min(size.width / 2, size.height) * 0.86;
    final rect = Rect.fromCircle(center: c, radius: r);
    final stroke = r * 0.2;
    // 5 → 1 zleva doprava: π (vlevo) … 2π (vpravo).
    const segs = 40;
    for (var i = 0; i < segs; i++) {
      final t = i / segs; // 0 = 5, 1 = 1
      final color = t < 0.5
          ? Color.lerp(bad, mid, t * 2)!
          : Color.lerp(mid, good, (t - 0.5) * 2)!;
      canvas.drawArc(
        rect,
        math.pi + math.pi * t,
        math.pi / segs + 0.01,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = value == null ? track : color,
      );
    }
    final v = value;
    if (v == null) return;
    final t = (5 - v) / 4; // 5 → 0, 1 → 1
    final a = math.pi + math.pi * t;
    final tip = c + Offset(math.cos(a), math.sin(a)) * (r - stroke * 0.2);
    canvas.drawLine(
      c,
      tip,
      Paint()
        ..color = needle
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(c, 4, Paint()..color = needle);
  }

  @override
  bool shouldRepaint(_GaugePainter o) =>
      o.value != value || o.good != good || o.needle != needle;
}
