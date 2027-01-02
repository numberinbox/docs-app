import 'package:flutter/material.dart';

abstract final class NumberInboxDocsBrand {
  static const _blue = Color(0xFF3B5BDB);
  static const _lightTint = Color(0xFFE7ECFF);
  static const _lightOnTint = Color(0xFF1B2C74);
  static const _darkAccent = Color(0xFFA9BCFF);
  static const _darkTint = Color(0xFF26335F);

  static const newGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [Color(0xFF2F49B8), _blue, Color(0xFF4A66DE)],
  );

  static (Color accent, Color tint) selectedTab(Brightness brightness) =>
      brightness == Brightness.dark
      ? (_darkAccent, _darkTint)
      : (_blue, _lightTint);

  /// The host's theme with our accent; its surfaces and error colours stay.
  static ThemeData theme(ThemeData base) {
    final (accent, tint) = selectedTab(base.brightness);
    final isDark = base.brightness == Brightness.dark;
    final onAccent = isDark ? _darkTint : Colors.white;
    final onTint = isDark ? _darkAccent : _lightOnTint;
    final inputBorder =
        base.inputDecorationTheme.focusedBorder ?? const UnderlineInputBorder();
    final button = FilledButton.styleFrom(
      backgroundColor: accent,
      foregroundColor: onAccent,
    );
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: accent,
        onPrimary: onAccent,
        primaryContainer: tint,
        onPrimaryContainer: onTint,
        secondary: accent,
        onSecondary: onAccent,
        secondaryContainer: tint,
        onSecondaryContainer: onTint,
        surfaceTint: accent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: button.merge(base.filledButtonTheme.style),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        focusedBorder: inputBorder.copyWith(
          borderSide: inputBorder.borderSide.copyWith(color: accent, width: 2),
        ),
      ),
      textSelectionTheme: base.textSelectionTheme.copyWith(
        cursorColor: accent,
        selectionHandleColor: accent,
        selectionColor: tint,
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: base.scaffoldBackgroundColor,
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: base.scaffoldBackgroundColor,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: onAccent,
        extendedSizeConstraints: const BoxConstraints.tightFor(height: 60),
      ),
    );
  }
}
