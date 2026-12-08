import 'package:flutter/material.dart';

abstract final class BoardStyle {
  static const ink = Color(0xff211b29);
  static const paper = Color(0xfffff9ed);
  static const lavender = Color(0xffdcc9ff);
  static const yellow = Color(0xffffe35f);
  static const mint = Color(0xffc6f0da);
  static const white = Color(0xfffffefa);
  static const lineWidth = 2.0;
  static const line = BorderSide(color: ink, width: lineWidth);
  static const outline = RoundedRectangleBorder(side: line);

  static BoxDecoration panel(Color color) => BoxDecoration(
    color: color,
    border: const Border.fromBorderSide(line),
    boxShadow: const [BoxShadow(color: ink, offset: Offset(5, 5))],
  );

  static ThemeData get theme {
    final colors = ColorScheme.fromSeed(seedColor: lavender).copyWith(
      primary: ink,
      onPrimary: white,
      primaryContainer: yellow,
      onPrimaryContainer: ink,
      secondary: const Color(0xff513b71),
      secondaryContainer: mint,
      onSecondaryContainer: ink,
      surface: white,
      onSurface: ink,
      onSurfaceVariant: const Color(0xff4d4057),
      surfaceContainerLow: lavender,
      surfaceContainer: paper,
      surfaceContainerHighest: lavender,
      outline: ink,
      outlineVariant: const Color(0xff6d5c7b),
    );
    final base = ThemeData(colorScheme: colors, fontFamily: 'NotoKR');
    final label = base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    const field = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: line,
    );
    return base.copyWith(
      scaffoldBackgroundColor: paper,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: ink,
        selectionColor: lavender,
        selectionHandleColor: ink,
      ),
      dividerTheme: const DividerThemeData(color: ink, thickness: 2, space: 2),
      inputDecorationTheme: InputDecorationTheme(
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: const BorderSide(color: ink, width: 3),
        ),
        filled: true,
        fillColor: white,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: yellow,
          foregroundColor: ink,
          disabledBackgroundColor: paper,
          textStyle: label,
          shape: outline,
          side: line,
          minimumSize: const Size(48, 46),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: white,
          foregroundColor: ink,
          textStyle: label,
          shape: outline,
          side: line,
          minimumSize: const Size(48, 46),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          shape: const RoundedRectangleBorder(),
          textStyle: label,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: white,
        selectedColor: yellow,
        side: line,
        shape: outline,
      ),
      cardTheme: const CardThemeData(
        color: white,
        elevation: 0,
        shape: outline,
      ),
      popupMenuTheme: const PopupMenuThemeData(color: white, shape: outline),
      dialogTheme: const DialogThemeData(
        backgroundColor: white,
        shape: outline,
      ),
      dataTableTheme: const DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(lavender),
      ),
    );
  }
}
