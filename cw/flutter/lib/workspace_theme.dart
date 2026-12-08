import 'package:flutter/material.dart';

import 'concepts.dart';

ThemeData workspaceTheme(Concept concept, ThemeData base) {
  if (concept == Concept.board ||
      concept == Concept.retro ||
      concept == Concept.spatial) {
    return base;
  }
  final primary = concept.primary;
  final ink = concept.ink;
  final tint = Color.alphaBlend(primary.withValues(alpha: .07), Colors.white);
  final selected = Color.alphaBlend(
    primary.withValues(alpha: .13),
    Colors.white,
  );
  final border = Color.alphaBlend(ink.withValues(alpha: .18), Colors.white);
  final muted = Color.alphaBlend(ink.withValues(alpha: .78), Colors.white);
  final radius = switch (concept) {
    Concept.ledger => 5.0,
    Concept.atlas || Concept.exchange => 8.0,
    _ => 12.0,
  };
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
  );
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(radius),
    borderSide: BorderSide(color: border),
  );
  final colors = base.colorScheme.copyWith(
    onSurfaceVariant: muted,
    primaryContainer: selected,
    onPrimaryContainer: ink,
    surfaceContainerLow: tint,
    surfaceContainer: selected,
    outlineVariant: border,
  );
  return base.copyWith(
    colorScheme: colors,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: primary,
      selectionColor: selected,
      selectionHandleColor: primary,
    ),
    dividerTheme: base.dividerTheme.copyWith(color: border, thickness: 1),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    cardTheme: CardThemeData(
      color: colors.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: shape.copyWith(side: BorderSide(color: border)),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: colors.surface,
      selectedColor: selected,
      side: BorderSide(color: border),
      shape: shape,
    ),
    dataTableTheme: DataTableThemeData(
      headingRowColor: WidgetStatePropertyAll(tint),
      headingTextStyle: base.textTheme.labelMedium?.copyWith(
        color: ink,
        fontWeight: FontWeight.w700,
      ),
      dataTextStyle: base.textTheme.bodySmall?.copyWith(color: ink),
      dividerThickness: 1,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.surface,
      elevation: 4,
      surfaceTintColor: Colors.transparent,
      shape: shape.copyWith(side: BorderSide(color: border)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: shape,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(primary.withValues(alpha: .33)),
      radius: const Radius.circular(8),
    ),
  );
}
