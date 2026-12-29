import 'package:material_ui/material_ui.dart';

import 'jobs.dart';

const onedayAppName = '틈메이트';

const paperColor = Color(0xffffffff);
const canvasColor = paperColor;
const inkColor = Color(0xff202124);
const mutedColor = Color(0xff595959);
const lineColor = Color(0xffe1e1e1);
const quietColor = Color(0xfff1f1f1);

const brandColor = Color(0xffce336b);
const brandTint = Color(0xfff4f4f4);
const brandInk = Color(0xff9d2552);
const brandBorder = Color(0xffc7c7c7);

const mintColor = Color(0xff7fc4c6);
const mintTint = Color(0xffd3f0e5);
const mintInk = Color(0xff1e5943);

const pageTitleStyle = TextStyle(
  fontSize: 31,
  height: 1.05,
  fontWeight: FontWeight.w800,
  letterSpacing: -1.05,
);
const sectionTitleStyle = TextStyle(
  fontSize: 19,
  fontWeight: FontWeight.w800,
  height: 1.2,
  letterSpacing: -.35,
);
const payStyle = TextStyle(
  color: inkColor,
  fontSize: 25,
  fontWeight: FontWeight.w800,
  letterSpacing: -.7,
  height: 1.05,
  fontFeatures: [FontFeature.tabularFigures()],
);
const secondaryStyle = TextStyle(color: mutedColor, fontSize: 13, height: 1.35);
const smallLabelStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);

Duration motionDuration(BuildContext context, [int milliseconds = 200]) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

IconData jobIcon(JobCategory category) => switch (category) {
  JobCategory.cafe => Icons.coffee_outlined,
  JobCategory.restaurant => Icons.restaurant_outlined,
  JobCategory.retail => Icons.shopping_bag_outlined,
  JobCategory.event => Icons.confirmation_number_outlined,
};

ThemeData onedayTheme() {
  const fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(13)),
    borderSide: BorderSide(color: lineColor),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(13));
  return ThemeData(
    fontFamily: 'Pretendard',
    colorScheme: ColorScheme.fromSeed(
      seedColor: brandColor,
      primary: brandColor,
      onPrimary: paperColor,
      primaryContainer: brandTint,
      onPrimaryContainer: brandInk,
      secondary: mintColor,
      onSecondary: inkColor,
      secondaryContainer: mintTint,
      onSecondaryContainer: mintInk,
      surface: paperColor,
      onSurface: inkColor,
      onSurfaceVariant: mutedColor,
      outline: const Color(0xffa8a8a8),
      outlineVariant: lineColor,
    ),
    scaffoldBackgroundColor: canvasColor,
    dividerColor: lineColor,
    dividerTheme: const DividerThemeData(color: lineColor, thickness: 1),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: paperColor),
    navigationBarTheme: NavigationBarThemeData(
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? brandInk : inkColor,
        ),
      ),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: brandInk,
      selectionColor: brandTint,
      selectionHandleColor: brandInk,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: paperColor,
      prefixIconColor: mutedColor,
      hintStyle: TextStyle(color: mutedColor),
      contentPadding: EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(13)),
        borderSide: BorderSide(color: brandInk, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        foregroundColor: paperColor,
        backgroundColor: brandColor,
        disabledBackgroundColor: quietColor,
        disabledForegroundColor: mutedColor,
        minimumSize: const Size(44, 44),
        textStyle: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: paperColor,
        foregroundColor: inkColor,
        minimumSize: const Size(44, 44),
        side: const BorderSide(color: lineColor),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: brandInk,
        textStyle: const TextStyle(
          fontFamily: 'Pretendard',
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.color = paperColor,
    this.borderColor = lineColor,
    this.radius = 18,
    this.padding,
    this.raised = false,
  });

  final Widget child;
  final Color color;
  final Color borderColor;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final bool raised;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor),
      boxShadow: raised
          ? const [
              BoxShadow(
                color: Color(0x10202124),
                blurRadius: 17,
                offset: Offset(0, 5),
              ),
            ]
          : null,
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

class Tag extends StatelessWidget {
  const Tag(
    this.label, {
    super.key,
    this.color = quietColor,
    this.foreground = mutedColor,
    this.icon,
  });

  final String label;
  final Color color;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text.rich(
        TextSpan(
          children: [
            if (icon != null)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(icon, size: 13, color: foreground),
                ),
              ),
            TextSpan(text: label),
          ],
        ),
        style: smallLabelStyle.copyWith(color: foreground, height: 1.15),
      ),
    ),
  );
}

class EmptyContent extends StatelessWidget {
  const EmptyContent(
    this.title,
    this.description, {
    super.key,
    required this.icon,
    this.action,
  });
  final String title;
  final String description;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 30),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 24, color: brandInk),
        const SizedBox(height: 10),
        Text(title, style: sectionTitleStyle),
        const SizedBox(height: 5),
        Text(description, style: secondaryStyle),
        if (action != null) ...[const SizedBox(height: 10), action!],
      ],
    ),
  );
}

class OnedayPage extends StatelessWidget {
  const OnedayPage({
    super.key,
    required this.title,
    required this.children,
    this.maxWidth = 820,
  });
  final String title;
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ListView(
      padding: EdgeInsets.symmetric(
        horizontal: constraints.maxWidth >= 960 ? 36 : 17,
        vertical: constraints.maxWidth >= 960 ? 29 : 17,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: pageTitleStyle),
                const SizedBox(height: 19),
                ...children,
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

Future<T?> openOnedayPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push(
      PageRouteBuilder<T>(
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: motionDuration(context, 230),
        reverseTransitionDuration: motionDuration(context, 180),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(
              opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
              child: SlideTransition(
                position: animation.drive(
                  Tween(
                    begin: const Offset(0, .028),
                    end: Offset.zero,
                  ).chain(CurveTween(curve: Curves.easeOutCubic)),
                ),
                child: child,
              ),
            ),
      ),
    );
