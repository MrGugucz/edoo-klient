import 'package:material_ui/material_ui.dart';

/// Nový obsah (jiný `key`) se plynule objeví. Na rozdíl od AnimatedSwitcheru
/// starý obsah nedrží: ten při rychlé výměně tam a zpátky spadne na
/// „Duplicate keys found“.
class FadeIn extends StatefulWidget {
  const FadeIn({
    required super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 200),
  });

  final Widget child;
  final Duration duration;

  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration)
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _c, child: widget.child);
}
