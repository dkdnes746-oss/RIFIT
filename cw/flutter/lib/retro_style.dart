import 'package:flutter/material.dart';

abstract final class RetroStyle {
  static const ink = Color(0xff14204d);
  static const blue = Color(0xff2946d9);
  static const ice = Color(0xffdfeeff);
  static const paper = Color(0xfff1f5ff);
  static const lime = Color(0xffdff98f);
  static const outline = Color(0xff7d91c0);
  static const chrome = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xfffcfdff), Color(0xffe8f1ff), Color(0xffcfddf8)],
      stops: [0, .54, 1],
    ),
  );

  static ThemeData get theme {
    final colors = ColorScheme.fromSeed(seedColor: blue).copyWith(
      primary: blue,
      onPrimary: Colors.white,
      primaryContainer: lime,
      onPrimaryContainer: ink,
      secondary: const Color(0xff294788),
      secondaryContainer: ice,
      onSecondaryContainer: ink,
      surface: const Color(0xfffcfdff),
      onSurface: ink,
      onSurfaceVariant: const Color(0xff394b70),
      surfaceContainerLow: const Color(0xffeaf1fd),
      surfaceContainer: ice,
      outline: outline,
      outlineVariant: const Color(0xffa4b7dd),
    );
    final base = ThemeData(colorScheme: colors, fontFamily: 'NotoKR');
    final label = base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    const pill = StadiumBorder();
    const frame = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(15)),
      side: BorderSide(color: outline),
    );
    const field = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(11)),
      borderSide: BorderSide(color: outline),
    );
    return base.copyWith(
      scaffoldBackgroundColor: paper,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: blue,
        selectionColor: ice,
        selectionHandleColor: blue,
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xffa4b7dd),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: const BorderSide(color: blue, width: 2),
        ),
        filled: true,
        fillColor: colors.surface,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          textStyle: label,
          shape: pill,
          minimumSize: const Size(48, 46),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: colors.surface,
          foregroundColor: ink,
          textStyle: label,
          shape: pill,
          side: const BorderSide(color: outline),
          minimumSize: const Size(48, 46),
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        shape: frame,
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: pill,
        backgroundColor: colors.surface,
        selectedColor: lime,
        side: const BorderSide(color: outline),
      ),
      popupMenuTheme: PopupMenuThemeData(color: colors.surface, shape: frame),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        shape: frame,
      ),
      dataTableTheme: const DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(ice),
      ),
    );
  }
}
