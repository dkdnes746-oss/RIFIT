import 'package:flutter/material.dart';

import 'aurora_style.dart';
import 'board_style.dart';

enum Concept {
  flow(
    6,
    'flow',
    'AI 심사 흐름',
    Color(0xff15312b),
    Color(0xff00684f),
    Color(0xfff5f9f7),
  ),
  studio(
    8,
    'studio',
    '입찰 워크플로',
    Color(0xff171e38),
    Color(0xff5047a5),
    Color(0xfff7f6ff),
  ),
  board(9, 'board', '업무 공간', BoardStyle.ink, BoardStyle.ink, BoardStyle.paper),
  aurora(
    12,
    'aurora',
    '오로라',
    AuroraStyle.ink,
    AuroraStyle.accent,
    AuroraStyle.paper,
  );

  const Concept(
    this.number,
    this.path,
    this.title,
    this.ink,
    this.primary,
    this.paper,
  );
  final int number;
  final String path, title;
  final Color ink, primary, paper;
  static Concept fromPath(String path) =>
      values.where((c) => c.path == path.split('/').first).firstOrNull ??
      Concept.flow;

  ThemeData get theme {
    if (this == Concept.board) return BoardStyle.theme;
    if (this == Concept.aurora) return AuroraStyle.theme();
    final radius = this == Concept.flow ? 20.0 : 16.0;
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoKR',
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: ink,
        surface: Colors.white,
        onSurface: ink,
        outline: const Color(0xff76827b),
      ),
    );
    final border = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    return base.copyWith(
      scaffoldBackgroundColor: paper,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: ink,
          disabledForegroundColor: ink.withValues(alpha: .38),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(radius)),
        filled: true,
        fillColor: Colors.white,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: border,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 46),
          shape: border,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: ink.withValues(alpha: .19),
        space: 1,
      ),
    );
  }
}

class ConceptMenu extends StatelessWidget {
  const ConceptMenu({required this.concept, required this.select, super.key});
  final Concept concept;
  final ValueChanged<Concept> select;
  @override
  Widget build(BuildContext context) => PopupMenuButton<Concept>(
    tooltip: '디자인 선택',
    initialValue: concept,
    onSelected: select,
    itemBuilder: (context) => [
      for (final c in Concept.values)
        PopupMenuItem(value: c, child: Text('${c.number}안 · ${c.title}')),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              '${concept.number}안 · ${concept.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: concept.ink,
              ),
            ),
          ),
          const Icon(Icons.expand_more, size: 18),
        ],
      ),
    ),
  );
}
