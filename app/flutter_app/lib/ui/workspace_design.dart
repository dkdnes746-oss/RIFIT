import 'package:material_ui/material_ui.dart';

const workspaceNavy = Color(0xFF17365D);
const workspaceBlue = Color(0xFF2563EB);
const workspaceText = Color(0xFF243448);
const workspaceMuted = Color(0xFF53657A);
const workspaceLine = Color(0xFFDFE5ED);
const workspaceSelection = Color(0xFFE5EFFE);
const workspaceSlate = Color(0xFFE9EDF2);
const workspaceWarm = Color(0xFFF9F6EF);

enum WorkspaceTone {
  buyer(Colors.white),
  bids(Color(0xFFF6F8FB)),
  progress(Color(0xFFEDF6F2)),
  history(Color(0xFFF1F3F6)),
  companies(Color(0xFFFCFDFE)),
  standard(Color(0xFFF5F7FB));

  const WorkspaceTone(this.background);
  final Color background;
}

class WorkspaceDesign extends InheritedWidget {
  const WorkspaceDesign({super.key, required this.tone, required super.child});
  final WorkspaceTone tone;

  static WorkspaceDesign? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceDesign>();

  @override
  bool updateShouldNotify(WorkspaceDesign oldWidget) => oldWidget.tone != tone;
}

ThemeData workspaceContentTheme(ThemeData parent) {
  final text = parent.textTheme.apply(
    fontFamily: 'Pretendard',
    fontFamilyFallback: const ['NotoSansKR'],
    bodyColor: workspaceText,
    displayColor: workspaceNavy,
  );
  return parent.copyWith(
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontSize: 28,
        letterSpacing: -.7,
        height: 1.18,
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: text.headlineSmall?.copyWith(
        fontSize: 24,
        height: 1.22,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: text.titleLarge?.copyWith(
        fontSize: 20,
        letterSpacing: -.35,
        height: 1.25,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: text.titleMedium?.copyWith(
        fontSize: 18,
        height: 1.25,
        fontWeight: FontWeight.w700,
      ),
      bodyMedium: text.bodyMedium?.copyWith(
        fontSize: 15,
        letterSpacing: -.12,
        height: 1.5,
        fontWeight: FontWeight.w400,
      ),
      bodySmall: text.bodySmall?.copyWith(
        fontSize: 13,
        height: 1.36,
        fontWeight: FontWeight.w500,
        color: workspaceMuted,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: parent.filledButtonTheme.style?.copyWith(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: parent.outlinedButtonTheme.style?.copyWith(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        side: const WidgetStatePropertyAll(
          BorderSide(color: Color(0xFFC8D2E0)),
        ),
      ),
    ),
    dividerColor: workspaceLine,
    dividerTheme: const DividerThemeData(color: workspaceLine, thickness: 1),
    inputDecorationTheme: parent.inputDecorationTheme.copyWith(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: workspaceLine),
      ),
    ),
    colorScheme: parent.colorScheme.copyWith(
      onSurface: workspaceText,
      onSurfaceVariant: workspaceMuted,
      outlineVariant: workspaceLine,
      primaryContainer: workspaceSelection,
      onPrimaryContainer: workspaceNavy,
    ),
  );
}

enum WorkspaceStatusTone { neutral, attention, complete, selected }

class WorkspaceStatus extends StatelessWidget {
  const WorkspaceStatus(
    this.label, {
    super.key,
    this.tone = WorkspaceStatusTone.neutral,
  });
  final String label;
  final WorkspaceStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (tone) {
      WorkspaceStatusTone.neutral => (const Color(0xFFE9EDF3), workspaceText),
      WorkspaceStatusTone.attention => (
        const Color(0xFFFFF1D6),
        const Color(0xFF79420B),
      ),
      WorkspaceStatusTone.complete => (
        const Color(0xFFDAF2E5),
        const Color(0xFF205A3E),
      ),
      WorkspaceStatusTone.selected => (workspaceSelection, workspaceNavy),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            color: text,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}
