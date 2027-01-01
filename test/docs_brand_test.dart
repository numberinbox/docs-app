import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('dialogs wear our colours, not the host\'s: ${brightness.name}', () {
      const teal = Colors.teal;
      final host = ThemeData(
        brightness: brightness,
        colorSchemeSeed: teal,
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(backgroundColor: teal),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: teal),
          ),
        ),
      );
      final (accent, _) = NumberInboxDocsBrand.selectedTab(brightness);
      final theme = NumberInboxDocsBrand.theme(host);
      expect(
        theme.filledButtonTheme.style!.backgroundColor!.resolve({}),
        accent,
      );
      final border =
          theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder;
      expect(border.borderSide.color, accent);
      expect(theme.textSelectionTheme.cursorColor, accent);
      expect(theme.dialogTheme.backgroundColor, host.scaffoldBackgroundColor);
      expect(
        theme.bottomSheetTheme.backgroundColor,
        host.scaffoldBackgroundColor,
      );
    });
  }
}
