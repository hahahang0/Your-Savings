import 'package:material_ui/material_ui.dart';

enum AppThemeChoice { naturalLight, dark, feminine }

extension AppThemeChoiceLabel on AppThemeChoice {
  String get label => switch (this) {
    AppThemeChoice.naturalLight => 'Natural Light',
    AppThemeChoice.dark => 'Dark',
    AppThemeChoice.feminine => 'Feminine',
  };

  static AppThemeChoice fromStorage(String value) => switch (value) {
    'dark' => AppThemeChoice.dark,
    'feminine' => AppThemeChoice.feminine,
    _ => AppThemeChoice.naturalLight,
  };
}

ThemeData themeFor(AppThemeChoice choice) {
  final (seed, background) = switch (choice) {
    AppThemeChoice.naturalLight => (
      const Color(0xff55765f),
      const Color(0xfff7f6ef),
    ),
    AppThemeChoice.dark => (const Color(0xff92b99a), const Color(0xff171b18)),
    AppThemeChoice.feminine => (
      const Color(0xffb66b88),
      const Color(0xfffff7f8),
    ),
  };
  final brightness = choice == AppThemeChoice.dark
      ? Brightness.dark
      : Brightness.light;
  final colors = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);

  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: background,
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: brightness == Brightness.dark ? const Color(0xff222824) : null,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.42),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
