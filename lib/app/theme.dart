import 'package:material_ui/material_ui.dart';

import '../core/move_classifier.dart';

abstract final class AppColors {
  static const background = Color(0xFF1E1F24);
  static const surface = Color(0xFF2A2C33);
  static const text = Color(0xFFECECEC);
  static const textMuted = Color(0xFF9EA1A8);
  static const accent = Color(0xFF4FB07A);
  static const boardLight = Color(0xFFDDE5D3);
  static const boardDark = Color(0xFF6B8F71);
}

const Map<MoveCategory, Color> categoryColors = {
  MoveCategory.brilliant: Color(0xFF9B7BEA),
  MoveCategory.great: Color(0xFF4A90D9),
  MoveCategory.best: Color(0xFF4CAF50),
  MoveCategory.excellent: Color(0xFF6DBE5A),
  MoveCategory.good: Color(0xFF8BC34A),
  MoveCategory.book: Color(0xFFB08D6A),
  MoveCategory.inaccuracy: Color(0xFFE6C84A),
  MoveCategory.mistake: Color(0xFFE8873A),
  MoveCategory.miss: Color(0xFFD96C9C),
  MoveCategory.blunder: Color(0xFFD9534F),
  MoveCategory.forced: Color(0xFF8E9199),
};

const Map<MoveCategory, String> categorySymbols = {
  MoveCategory.brilliant: '!!',
  MoveCategory.great: '!',
  MoveCategory.best: '★',
  MoveCategory.excellent: '+',
  MoveCategory.good: '✓',
  MoveCategory.book: '≡',
  MoveCategory.inaccuracy: '?!',
  MoveCategory.mistake: '?',
  MoveCategory.miss: '×',
  MoveCategory.blunder: '??',
  MoveCategory.forced: '→',
};

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: AppColors.accent,
    surface: AppColors.surface,
    onSurface: AppColors.text,
  );
  return ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.text,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
