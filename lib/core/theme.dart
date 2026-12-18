import 'package:material_ui/material_ui.dart';

/// Barvy odvozené z Edookitu (světlý) a jejich tmavý protějšek.
@immutable
class EdooColors extends ThemeExtension<EdooColors> {
  const EdooColors({
    required this.accent,
    required this.card,
    required this.cardBorder,
    required this.gradeNormal,
    required this.gradeSummary,
    required this.gradeCustom,
    required this.changed,
    required this.cancelled,
    required this.gaugeGood,
    required this.gaugeMid,
    required this.gaugeBad,
    required this.muted,
    required this.lessonTile,
  });

  final Color accent;
  final Color card;
  final Color cardBorder;
  final Color gradeNormal;
  final Color gradeSummary;
  final Color gradeCustom;
  final Color changed;
  final Color cancelled;
  final Color gaugeGood;
  final Color gaugeMid;
  final Color gaugeBad;
  final Color muted;
  final Color lessonTile;

  static const light = EdooColors(
    accent: Color(0xFF377FEA),
    card: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE3E6E8),
    gradeNormal: Color(0xFF572C18),
    gradeSummary: Color(0xFFEA8400),
    gradeCustom: Color(0xFF3F5BD9),
    changed: Color(0xFFEA8400),
    cancelled: Color(0xFFEA8400),
    gaugeGood: Color(0xFF9CD39A),
    gaugeMid: Color(0xFFF5C26B),
    gaugeBad: Color(0xFFE88A6E),
    muted: Color(0xFF8A8F94),
    lessonTile: Color(0xFFF7F7F7),
  );

  static const dark = EdooColors(
    accent: Color(0xFF6EA4FF),
    card: Color(0xFF1C1F24),
    cardBorder: Color(0xFF2A2F36),
    gradeNormal: Color(0xFFD9A27E),
    gradeSummary: Color(0xFFFF9F2E),
    gradeCustom: Color(0xFF7C9CFF),
    changed: Color(0xFFFF9F2E),
    cancelled: Color(0xFFFF9F2E),
    gaugeGood: Color(0xFF5FA868),
    gaugeMid: Color(0xFFC9973F),
    gaugeBad: Color(0xFFC0634A),
    muted: Color(0xFF8C939C),
    lessonTile: Color(0xFF23272D),
  );

  @override
  EdooColors copyWith() => this;

  @override
  EdooColors lerp(ThemeExtension<EdooColors>? other, double t) {
    if (other is! EdooColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return EdooColors(
      accent: l(accent, other.accent),
      card: l(card, other.card),
      cardBorder: l(cardBorder, other.cardBorder),
      gradeNormal: l(gradeNormal, other.gradeNormal),
      gradeSummary: l(gradeSummary, other.gradeSummary),
      gradeCustom: l(gradeCustom, other.gradeCustom),
      changed: l(changed, other.changed),
      cancelled: l(cancelled, other.cancelled),
      gaugeGood: l(gaugeGood, other.gaugeGood),
      gaugeMid: l(gaugeMid, other.gaugeMid),
      gaugeBad: l(gaugeBad, other.gaugeBad),
      muted: l(muted, other.muted),
      lessonTile: l(lessonTile, other.lessonTile),
    );
  }
}

extension EdooThemeX on BuildContext {
  EdooColors get edoo => Theme.of(this).extension<EdooColors>()!;
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final c = dark ? EdooColors.dark : EdooColors.light;
  final scheme = ColorScheme.fromSeed(seedColor: c.accent, brightness: b)
      .copyWith(
        primary: c.accent,
        surface: dark ? const Color(0xFF121417) : const Color(0xFFF8FAFA),
        onSurface: dark ? const Color(0xFFE6E8EB) : const Color(0xFF333333),
      );
  return ThemeData(
    colorScheme: scheme,
    brightness: b,
    fontFamily: 'SourceSans3',
    scaffoldBackgroundColor: scheme.surface,
    extensions: [c],
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF181B1F) : Colors.white,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: true,
    ),
    cardTheme: CardThemeData(
      color: c.card,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: c.cardBorder),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
