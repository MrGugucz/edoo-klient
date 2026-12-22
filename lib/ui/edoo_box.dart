import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// Světle modrá Edookitu (rohy karet, vedlejší tlačítka).
Color paleBlue(BuildContext c) =>
    _dark(c) ? const Color(0xFF22314A) : const Color(0xFFE3EBF7);

/// Bílý box jako na webu: tenký okraj, zaoblení 6.
class EdooBox extends StatelessWidget {
  const EdooBox({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.edoo.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
      side: BorderSide(
        color: _dark(context)
            ? context.edoo.cardBorder
            : const Color(0xFFF0F0F0),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: onTap == null ? child : InkWell(onTap: onTap, child: child),
  );
}

/// Velký nadpis boxu („Nepřečtené“, „Docházka“).
class BoxHeading extends StatelessWidget {
  const BoxHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 24,
      height: 1.2,
      fontWeight: FontWeight.w700,
    ),
  );
}

/// Modrý textový odkaz.
class EdooLink extends StatelessWidget {
  const EdooLink(this.text, {super.key, required this.onTap, this.size = 16});
  final String text;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(4),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Text(
        text,
        style: TextStyle(fontSize: size, color: context.edoo.accent),
      ),
    ),
  );
}

/// Zelená fajfka u „Vše je přečtené“.
class BigCheck extends StatelessWidget {
  const BigCheck({super.key});

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size(42, 28), painter: _CheckPainter());
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter();

  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(
    Path()
      ..moveTo(2, s.height * 0.56)
      ..quadraticBezierTo(
        s.width * 0.34,
        s.height * 1.24,
        s.width * 0.56,
        s.height * 0.72,
      )
      ..lineTo(s.width - 2, 2),
    Paint()
      ..color = const Color(0xFF3FC95F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );

  @override
  bool shouldRepaint(_CheckPainter old) => false;
}
