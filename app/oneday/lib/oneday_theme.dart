import 'package:material_ui/material_ui.dart';

import 'jobs.dart';

const onedayAppName = '틈메이트';

const canvasColor = Color(0xfff7f7f2);
const inkColor = Color(0xff202124);
const limeColor = Color(0xffc7ef52);
const paperColor = Color(0xffffffff);
const mutedColor = Color(0xff5e645c);
const lineColor = Color(0xffe1e4da);
const limeTint = Color(0xfff3f8df);
const limeInk = Color(0xff405615);
const limeBorder = Color(0xff94b937);
const quietColor = Color(0xffeff1e8);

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

Color categoryColor(JobCategory category) => switch (category) {
  JobCategory.cafe => const Color(0xffffe0d5),
  JobCategory.restaurant => const Color(0xffffecce),
  JobCategory.retail => const Color(0xffd8f3e9),
  JobCategory.event => const Color(0xffe8e1fa),
};

Color categoryInk(JobCategory category) => switch (category) {
  JobCategory.cafe => const Color(0xff773722),
  JobCategory.restaurant => const Color(0xff684409),
  JobCategory.retail => const Color(0xff225848),
  JobCategory.event => const Color(0xff493676),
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
      seedColor: limeColor,
      primary: limeInk,
      onPrimary: paperColor,
      primaryContainer: limeTint,
      onPrimaryContainer: inkColor,
      surface: paperColor,
      onSurface: inkColor,
      onSurfaceVariant: mutedColor,
      outline: const Color(0xffa5ac9e),
      outlineVariant: lineColor,
    ),
    scaffoldBackgroundColor: canvasColor,
    dividerColor: lineColor,
    dividerTheme: const DividerThemeData(color: lineColor, thickness: 1),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: paperColor),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: limeInk,
      selectionColor: limeTint,
      selectionHandleColor: limeInk,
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
        borderSide: BorderSide(color: limeInk, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        foregroundColor: inkColor,
        backgroundColor: limeColor,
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
        foregroundColor: limeInk,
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
                color: Color(0x100f2107),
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
        Icon(icon, size: 24, color: limeInk),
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
