import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

class AuroraStyle extends ThemeExtension<AuroraStyle> {
  const AuroraStyle();

  static const ink = Color(0xff1c2242);
  static const accent = Color(0xff4936aa);
  static const paper = Color(0xfff5f5fc);
  static const muted = Color(0xff505773);
  static const midnight = Color(0xff14172f);
  static const lavender = Color(0xffd8ceff);
  static const mint = Color(0xffc6f3e9);
  static const coral = Color(0xffffdfd6);

  static bool isActive(BuildContext context) =>
      Theme.of(context).extension<AuroraStyle>() != null;

  static ThemeData theme() {
    final colors = ColorScheme.fromSeed(
      seedColor: accent,
      primary: accent,
      secondary: const Color(0xff326b64),
      surface: Colors.white,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xfff1effa),
      surfaceContainer: const Color(0xffece9f9),
      surfaceContainerHigh: const Color(0xffe6e2f6),
      primaryContainer: const Color(0xffe9e1ff),
      onPrimaryContainer: const Color(0xff302175),
      outline: const Color(0xff747a95),
      outlineVariant: const Color(0xffd9d9ea),
    );
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoKR',
      colorScheme: colors,
      scaffoldBackgroundColor: paper,
      extensions: const [AuroraStyle()],
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: colors.outlineVariant),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 18),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xfff9f8ff),
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: const BorderSide(color: accent, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: shape,
          minimumSize: const Size(48, 44),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: shape,
          minimumSize: const Size(48, 44),
          backgroundColor: const Color(0xfffaf9ff),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      cardTheme: CardThemeData(
        color: const Color(0xfffaf9ff),
        elevation: 0,
        shape: shape.copyWith(side: BorderSide(color: colors.outlineVariant)),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        side: BorderSide(color: colors.outlineVariant),
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(colors.surfaceContainer),
        headingTextStyle: const TextStyle(
          color: ink,
          fontWeight: FontWeight.bold,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(shape),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.primaryContainer
                : const Color(0xfffaf9ff),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: colors.outlineVariant),
          ),
        ),
      ),
      scrollbarTheme: const ScrollbarThemeData(
        radius: Radius.circular(8),
        thumbColor: WidgetStatePropertyAll(Color(0xffb6add9)),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: lavender,
        selectionHandleColor: accent,
      ),
    );
  }

  @override
  AuroraStyle copyWith() => this;

  @override
  AuroraStyle lerp(covariant AuroraStyle? other, double t) => this;
}

class AuroraMesh extends StatelessWidget {
  const AuroraMesh({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: AuroraStyle.paper),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(1.03, -.87),
            radius: .95,
            colors: [Color(0xffddd8ff), Color(0x00ddd8ff)],
          ),
        ),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(.83, .42),
            radius: .8,
            colors: [Color(0xbce3f9f4), Color(0x00e3f9f4)],
          ),
        ),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-1.12, .63),
            radius: .77,
            colors: [Color(0xfff0e3fa), Color(0x00f0e3fa)],
          ),
        ),
      ),
      child,
    ],
  );
}

class AuroraPanel extends StatelessWidget {
  const AuroraPanel({
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.color = const Color(0xbbffffff),
    this.radius = 20,
    super.key,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: const Color(0xeaffffff)),
    ),
    child: child,
  );
}

class AuroraGlass extends StatelessWidget {
  const AuroraGlass({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0x4042466b),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x64e4e1ff)),
        ),
        child: child,
      ),
    ),
  );
}

class AuroraIcon extends StatelessWidget {
  const AuroraIcon(
    this.icon, {
    this.tint = AuroraStyle.lavender,
    this.size = 40,
    this.onDark = false,
    super.key,
  });
  final IconData icon;
  final Color tint;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .29),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: onDark
            ? const [Color(0xff444464), Color(0xff282943)]
            : [Color.lerp(tint, Colors.white, .77)!, tint],
      ),
      boxShadow: onDark
          ? const [
              BoxShadow(
                color: Color(0x48000000),
                offset: Offset(2, 3),
                blurRadius: 5,
              ),
              BoxShadow(
                color: Color(0x34ddddff),
                offset: Offset(-1, -1),
                blurRadius: 1,
              ),
            ]
          : const [
              BoxShadow(
                color: Color(0x260f0f45),
                offset: Offset(2, 3),
                blurRadius: 6,
              ),
              BoxShadow(
                color: Color(0xfffaf9ff),
                offset: Offset(-2, -2),
                blurRadius: 4,
              ),
            ],
    ),
    child: Icon(
      icon,
      color: onDark ? AuroraStyle.lavender : AuroraStyle.ink,
      size: size * .50,
    ),
  );
}

class AuroraBrand extends StatelessWidget {
  const AuroraBrand({required this.onHome, this.onDark = false, super.key});
  final VoidCallback onHome;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'RIFIT 첫 화면',
    excludeFromSemantics: true,
    child: TextButton(
      onPressed: onHome,
      style: TextButton.styleFrom(
        foregroundColor: onDark ? Colors.white : AuroraStyle.ink,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AuroraIcon(Icons.hub_outlined, size: 33, onDark: false),
          const SizedBox(width: 10),
          const Text(
            'RIFIT',
            semanticsLabel: 'RIFIT 첫 화면',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              letterSpacing: -.6,
            ),
          ),
        ],
      ),
    ),
  );
}
