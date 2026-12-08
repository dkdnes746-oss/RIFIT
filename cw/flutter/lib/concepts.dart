import 'package:flutter/material.dart';

import 'board_style.dart';
import 'retro_style.dart';
import 'spatial_style.dart';

enum Concept {
  desk(
    'desk',
    '업무 보드',
    Color(0xff182b40),
    Color(0xff006b60),
    Color(0xfff8f8f4),
  ),
  atlas(
    'atlas',
    '기업 도감',
    Color(0xff183b2c),
    Color(0xff285d36),
    Color(0xfff8f3e7),
  ),
  ledger(
    'ledger',
    '심사 데스크',
    Color(0xff28213a),
    Color(0xff65439b),
    Color(0xfff3f0f6),
  ),
  market(
    'market',
    '마켓플레이스',
    Color(0xff142447),
    Color(0xff244ade),
    Color(0xfff7f9fd),
  ),
  partners(
    'partners',
    '파트너 탐색',
    Color(0xff122336),
    Color(0xff086687),
    Color(0xfffbfdfe),
  ),
  flow(
    'flow',
    'AI 심사 흐름',
    Color(0xff15312b),
    Color(0xff00684f),
    Color(0xfff5f9f7),
  ),
  exchange(
    'exchange',
    '운영기업 마켓',
    Color(0xff122846),
    Color(0xff1756a9),
    Color(0xfff8fbff),
  ),
  studio(
    'studio',
    '입찰 워크플로',
    Color(0xff171e38),
    Color(0xff5047a5),
    Color(0xfff7f6ff),
  ),
  board('board', '업무 공간', BoardStyle.ink, BoardStyle.ink, BoardStyle.paper),
  retro('retro', '레트로 포털', RetroStyle.ink, RetroStyle.blue, RetroStyle.paper),
  spatial(
    'spatial',
    '스페이셜 작업실',
    SpatialStyle.ink,
    SpatialStyle.teal,
    SpatialStyle.paper,
  );

  const Concept(this.path, this.title, this.ink, this.primary, this.paper);
  final String path, title;
  final Color ink, primary, paper;
  static Concept fromPath(String path) =>
      values.where((c) => c.path == path.split('/').first).firstOrNull ??
      Concept.desk;

  ThemeData get theme {
    if (this == Concept.board) return BoardStyle.theme;
    if (this == Concept.retro) return RetroStyle.theme;
    if (this == Concept.spatial) return SpatialStyle.theme;
    final radius = switch (this) {
      Concept.desk => 8.0,
      Concept.atlas => 3.0,
      Concept.ledger => 2.0,
      Concept.market || Concept.partners => 12.0,
      Concept.flow => 20.0,
      Concept.exchange => 10.0,
      Concept.studio => 16.0,
      Concept.board => 0.0,
      Concept.retro => 15.0,
      Concept.spatial => 16.0,
    };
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
        PopupMenuItem(value: c, child: Text('${c.index + 1}안 · ${c.title}')),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              '${concept.index + 1}안 · ${concept.title}',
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
