import 'package:material_ui/material_ui.dart';

const ink = Color(0xFF1D2B4F);
const inkSoft = Color(0xFF5A6788);
const card = Color(0xF7FFFFFF);
const accent = Color(0xFFFF8A3D);
const warnBg = Color(0xFFFFF1D6);
const warnInk = Color(0xFF7A4B00);
const doneBg = Color(0xFFE2F5EA);
const doneInk = Color(0xFF1E7B47);

/// Sky gradient by mascot mood (set by the collector from the day's weather).
List<Color> skyFor(String mood) => switch (mood) {
      'sunny' || 'happy' => const [Color(0xFF6EC6FF), Color(0xFFBDE7FF)],
      'hot' => const [Color(0xFFFFB25B), Color(0xFFFFE2A8)],
      'rainy' => const [Color(0xFF6C7FA6), Color(0xFFB9C6DE)],
      'windy' => const [Color(0xFF7FB3D5), Color(0xFFD3E6F2)],
      'cold' => const [Color(0xFF8FA9E0), Color(0xFFDDE6FA)],
      'cloudy' => const [Color(0xFF9DB0C8), Color(0xFFDCE4EE)],
      _ => const [Color(0xFFA8B4C4), Color(0xFFE4E8EE)],
    };

ThemeData buildTheme(String lang) {
  final family = lang == 'ar' ? 'Baloo' : 'Nunito';
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3D8BFF), primary: const Color(0xFF2F6FE0)),
    fontFamily: family,
    scaffoldBackgroundColor: const Color(0xFFF3F6FB),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink, fontFamily: family),
    cardTheme: const CardThemeData(
      color: card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(22))),
    ),
  );
}
