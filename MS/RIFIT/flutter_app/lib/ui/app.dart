import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'archive_view.dart';
import 'bids_view.dart';
import 'company_views.dart';
import 'home_view.dart';
import 'preferences.dart';
import 'site_navigation.dart';
import 'guide_view.dart';
import 'workspace_controller.dart';
import 'workspace_design.dart';

class RifitBootstrap extends StatelessWidget {
  const RifitBootstrap({super.key, required this.repository});
  final Future<RifitRepository> repository;

  @override
  Widget build(BuildContext context) => FutureBuilder<RifitRepository>(
    future: repository,
    builder: (context, snapshot) {
      final service = snapshot.data;
      if (service != null) return RifitApp(repository: service);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        builder: (context, child) => Scaffold(
          body: SafeArea(
            child: Center(
              child: snapshot.hasError
                  ? const Text('리핏을 시작할 수 없습니다. 네트워크와 Firebase 설정을 확인하세요.')
                  : const CircularProgressIndicator(semanticsLabel: '리핏 시작 중'),
            ),
          ),
        ),
      );
    },
  );
}

class RifitApp extends StatefulWidget {
  const RifitApp({super.key, required this.repository});
  final RifitRepository repository;
  @override
  State<RifitApp> createState() => _RifitAppState();
}

class _RifitAppState extends State<RifitApp> {
  late final WorkspaceController model;
  late final GoRouter router;
  var themeMode = readDarkMode() ? ThemeMode.dark : ThemeMode.light;

  @override
  void initState() {
    super.initState();
    model = WorkspaceController(widget.repository);
    router = GoRouter(
      routes: [
        ShellRoute(
          builder: (context, state, child) => ListenableBuilder(
            listenable: model,
            builder: (context, _) => _WorkspaceShell(
              model: model,
              path: state.uri.path,
              onTheme: () => setState(() {
                themeMode = themeMode == ThemeMode.light
                    ? ThemeMode.dark
                    : ThemeMode.light;
                writeDarkMode(themeMode == ThemeMode.dark);
              }),
              child: child,
            ),
          ),
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => HomeView(model: model),
            ),
            GoRoute(
              path: '/bids',
              builder: (_, _) => BidsView(model: model),
            ),
            GoRoute(
              path: '/compare',
              builder: (_, _) => CompareView(model: model),
            ),
            GoRoute(
              path: '/rfp/register',
              builder: (_, _) =>
                  CompareView(model: model, entry: RfpEntry.register),
            ),
            GoRoute(
              path: '/rfp/matching',
              builder: (_, _) =>
                  CompareView(model: model, entry: RfpEntry.match),
            ),
            GoRoute(
              path: '/archive',
              builder: (_, state) => ArchiveView(
                model: model,
                historyOnly: state.uri.queryParameters['view'] == 'history',
              ),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (_, state) => ArchiveView(
                    model: model,
                    archiveId: state.pathParameters['id'],
                  ),
                ),
              ],
            ),
            GoRoute(
              path: '/plans',
              builder: (_, _) => PlansView(model: model),
            ),
            GoRoute(
              path: '/solutions/:service',
              builder: (_, state) => PlansView(
                model: model,
                service: state.pathParameters['service'],
              ),
            ),
            GoRoute(
              path: '/guide',
              builder: (_, state) =>
                  GuideView(topic: state.uri.queryParameters['topic']),
            ),
            GoRoute(
              path: '/workspace',
              builder: (_, state) => WorkspaceView(
                model: model,
                entry: state.uri.queryParameters['entry'],
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  void dispose() {
    router.dispose();
    model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: '리핏 | 입찰 업무 공간',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    themeMode: themeMode,
    routerConfig: router,
  );
}

ThemeData _theme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xFF4D3EA7),
    brightness: brightness,
    surface: dark ? const Color(0xFF202438) : Colors.white,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  return ThemeData(
    fontFamily: 'NotoSansKR',
    colorScheme: colors,
    scaffoldBackgroundColor: dark
        ? const Color(0xFF151927)
        : const Color(0xFFF5F5F8),
    dividerColor: colors.outlineVariant,
    navigationBarTheme: const NavigationBarThemeData(
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: 11,
          height: 14 / 11,
          fontWeight: FontWeight.w500,
          fontVariations: [FontVariation('wght', 500)],
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: shape,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
    ),
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 48,
        fontWeight: FontWeight.w700,
        fontVariations: [FontVariation('wght', 700)],
        letterSpacing: -1.45,
        height: 64 / 48,
      ),
      headlineMedium: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        fontVariations: [FontVariation('wght', 700)],
        letterSpacing: -.8,
        height: 48 / 32,
      ),
      titleLarge: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        fontVariations: [FontVariation('wght', 700)],
        letterSpacing: -.45,
        height: 32 / 22,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        fontVariations: [FontVariation('wght', 700)],
        height: 26 / 17,
      ),
      bodyLarge: TextStyle(
        fontSize: 18,
        height: 28 / 18,
        fontVariations: [FontVariation('wght', 400)],
      ),
      bodyMedium: TextStyle(
        fontSize: 16,
        height: 26 / 16,
        fontVariations: [FontVariation('wght', 400)],
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        height: 20 / 13,
        fontVariations: [FontVariation('wght', 400)],
      ),
      labelLarge: TextStyle(
        fontSize: 15,
        height: 22 / 15,
        fontWeight: FontWeight.w500,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 18 / 12,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

const rifitContentWidth = 1128.0;

const _sections = [
  (path: '/', label: '홈', icon: Icons.home_outlined),
  (path: '/bids', label: '입찰 탐색', icon: Icons.search_rounded),
  (path: '/compare', label: '업체 비교', icon: Icons.bar_chart_rounded),
  (path: '/archive', label: 'RFP 보관함', icon: Icons.folder_outlined),
  (path: '/plans', label: '이용 요금', icon: Icons.layers_outlined),
];

class _WorkspaceShell extends StatelessWidget {
  const _WorkspaceShell({
    required this.model,
    required this.path,
    required this.onTheme,
    required this.child,
  });
  final WorkspaceController model;
  final String path;
  final VoidCallback onTheme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final index = _sections.indexWhere(
      (item) =>
          path == item.path ||
          (item.path.length > 1 && path.startsWith('${item.path}/')),
    );
    final menuScale = (MediaQuery.textScalerOf(context).scale(15) / 15).clamp(
      1.0,
      double.infinity,
    );
    final desktop = MediaQuery.sizeOf(context).width >= 1024 * menuScale;
    return Scaffold(
      body: SafeArea(
        bottom: desktop,
        child: Column(
          children: [
            SiteNavigation(
              model: model,
              path: path,
              desktop: desktop,
              onTheme: onTheme,
            ),
            const Divider(height: 1),
            if (model.busy)
              const LinearProgressIndicator(
                minHeight: 2,
                semanticsLabel: '요청 처리 중',
              ),
            if (model.error != null || model.notice != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: rifitContentWidth,
                  ),
                  child: Material(
                    color: model.error == null
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              liveRegion: true,
                              child: Text(model.error ?? model.notice!),
                            ),
                          ),
                          IconButton(
                            onPressed: model.clearNotice,
                            tooltip: '알림 닫기',
                            icon: const Icon(Icons.close, size: 19),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(child: child),
          ],
        ),
      ),
      bottomNavigationBar: desktop
          ? null
          : NavigationBar(
              height: 66,
              selectedIndex: index < 0 ? 0 : index,
              onDestinationSelected: (value) =>
                  context.go(_sections[value].path),
              destinations: [
                for (final item in _sections)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    label: item.label,
                  ),
              ],
            ),
    );
  }
}

class PageSurface extends StatelessWidget {
  const PageSurface({super.key, required this.children, this.scrollId});
  final List<Widget> children;
  final String? scrollId;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: rifitContentWidth),
      child: ListView(
        key: PageStorageKey(scrollId ?? GoRouterState.of(context).uri.path),
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width < 500 ? 16 : 24,
          28,
          MediaQuery.sizeOf(context).width < 500 ? 16 : 24,
          40,
        ),
        children: children,
      ),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.card = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool card;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final flat = WorkspaceDesign.maybeOf(context) != null && !card;
    return Material(
      color: colors.surface,
      shape: flat
          ? const RoundedRectangleBorder()
          : RoundedRectangleBorder(
              side: BorderSide(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(12),
            ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class StatusLabel extends StatelessWidget {
  const StatusLabel(this.text, {super.key, this.accent = false});
  final String text;
  final bool accent;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: accent
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: accent ? colors.onPrimaryContainer : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class SplitPane extends StatelessWidget {
  const SplitPane({super.key, required this.main, required this.side});
  final Widget main;
  final Widget side;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      if (size.maxWidth < 735) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [main, const SizedBox(height: 16), side],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: main),
          const SizedBox(width: 20),
          SizedBox(width: 308, child: side),
        ],
      );
    },
  );
}

class PageHeading extends StatelessWidget {
  const PageHeading(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.headlineMedium),
      ),
      const SizedBox(height: 7),
      Text(
        subtitle,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 20),
    ],
  );
}

class WorkspaceGate extends StatelessWidget {
  const WorkspaceGate({
    super.key,
    required this.model,
    this.role,
    required this.child,
  });
  final WorkspaceController model;
  final CompanyRole? role;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final organization = model.organization;
    if (model.loadingAccount) {
      return const Panel(child: Center(child: CircularProgressIndicator()));
    }
    if (organization != null && (role == null || organization.role == role)) {
      return child;
    }
    final builder = Theme.of(context).textTheme;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            organization == null
                ? '회사 공간에서 이어서 작업하세요'
                : '${role!.label}용 기능입니다',
            style: builder.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            organization == null
                ? 'Google 계정으로 로그인하고 회사 공간을 만들거나 초대 코드로 참여하세요.'
                : '회사 유형에 따라 이용할 수 있는 기능이 다릅니다.',
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: model.busy
                ? null
                : () async {
                    if (model.isDemo && organization != null) {
                      await model.createWorkspace(organization.name, role!);
                    } else {
                      context.go('/workspace');
                    }
                  },
            child: Text(
              model.isDemo && organization != null
                  ? '${role!.label} 체험으로 전환'
                  : '회사 공간 열기',
            ),
          ),
        ],
      ),
    );
  }
}

Future<TeamMember?> chooseTeamMember(
  BuildContext context,
  String title,
  List<TeamMember> members,
) => showDialog<TeamMember>(
  context: context,
  builder: (context) => SimpleDialog(
    title: Text(title),
    children: [
      if (members.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 5, 24, 16),
          child: Text('선택할 팀원이 없습니다.'),
        ),
      for (final member in members)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, member),
          child: Text(member.name + (member.isAdmin ? ' · 관리자' : ' · 팀원')),
        ),
    ],
  ),
);
