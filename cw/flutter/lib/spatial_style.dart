import 'package:flutter/material.dart';

abstract final class SpatialStyle {
  static const ink = Color(0xff152635);
  static const teal = Color(0xff175972);
  static const paper = Color(0xffeef5f7);
  static const surface = Color(0xfffbfeff);
  static const ice = Color(0xffd7ebf1);
  static const line = Color(0xffaec3cb);

  static const dock = BoxDecoration(
    color: Color(0xf5fbfeff),
    borderRadius: BorderRadius.all(Radius.circular(32)),
    border: Border.fromBorderSide(BorderSide(color: Color(0xffc9dbe2))),
    boxShadow: [
      BoxShadow(color: Color(0x24355c6d), blurRadius: 18, offset: Offset(0, 7)),
    ],
  );

  static ThemeData get theme {
    final colors = ColorScheme.fromSeed(seedColor: teal).copyWith(
      primary: teal,
      onPrimary: Colors.white,
      primaryContainer: ice,
      onPrimaryContainer: ink,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: const Color(0xff3c5663),
      surfaceContainerLow: const Color(0xffe6f1f4),
      surfaceContainer: ice,
      outline: const Color(0xff647f89),
      outlineVariant: line,
    );
    final base = ThemeData(colorScheme: colors, fontFamily: 'NotoKR');
    const frame = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
      side: BorderSide(color: line),
    );
    const field = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide(color: line),
    );
    return base.copyWith(
      scaffoldBackgroundColor: paper,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: teal,
        selectionColor: ice,
        selectionHandleColor: teal,
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: const BorderSide(color: teal, width: 2),
        ),
        filled: true,
        fillColor: surface,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(48, 46),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(48, 46),
          side: const BorderSide(color: line),
        ),
      ),
      cardTheme: const CardThemeData(
        color: surface,
        elevation: 0,
        shape: frame,
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        backgroundColor: surface,
        selectedColor: ice,
        side: const BorderSide(color: line),
      ),
      popupMenuTheme: const PopupMenuThemeData(color: surface, shape: frame),
      dialogTheme: const DialogThemeData(
        backgroundColor: surface,
        shape: frame,
      ),
      dataTableTheme: const DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(ice),
      ),
    );
  }
}
