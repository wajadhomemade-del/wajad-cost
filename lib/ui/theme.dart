import 'package:flutter/material.dart';

/// Warm bakery palette: wheat, crust brown and cream. Few colours, clear
/// contrast, large type for financial figures.
class AppTheme {
  static const Color crust = Color(0xFF8A5A2B);
  static const Color cream = Color(0xFFFBF7F1);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: crust,
      brightness: Brightness.light,
    );
    return _build(scheme, cream);
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: crust,
      brightness: Brightness.dark,
    );
    return _build(scheme, const Color(0xFF17130F));
  }

  static ThemeData _build(ColorScheme scheme, Color background) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
    );
  }
}
