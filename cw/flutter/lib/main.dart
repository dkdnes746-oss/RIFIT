import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'auth.dart';
import 'bids.dart';
import 'commerce.dart';
import 'dashboard.dart';
import 'concepts.dart';
import 'concept_desk.dart';
import 'concept_atlas.dart';
import 'concept_ledger.dart';
import 'preview_workspace.dart';
import 'directory.dart';
import 'resources.dart';
import 'workspace.dart';

const _publicPreview = bool.fromEnvironment('PUBLIC_PREVIEW');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RifitApp());
}

class RifitApp extends StatefulWidget {
  const RifitApp({super.key});
  @override
  State<RifitApp> createState() => _RifitAppState();
}

class _RifitAppState extends State<RifitApp> {
  final router = _Sections();

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'RIFIT',
      theme: Concept.desk.theme,
      routerDelegate: router,
      routeInformationParser: const _SectionParser(),
    );
  }
}

class _SectionParser extends RouteInformationParser<String> {
  const _SectionParser();
  @override
  Future<String> parseRouteInformation(RouteInformation info) =>
      SynchronousFuture(
        info.uri.pathSegments.where((s) => s.isNotEmpty).join('/'),
      );
  @override
  RouteInformation restoreRouteInformation(String configuration) =>
      RouteInformation(
        uri: Uri(pathSegments: ['', ...configuration.split('/')]),
      );
}

class _Sections extends RouterDelegate<String>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<String> {
  String path = 'desk';
  @override
  final navigatorKey = GlobalKey<NavigatorState>();
  @override
  String get currentConfiguration => path;
  void select(String next) {
    if (next.isEmpty) next = 'desk';
    if (next == path) return;
    path = next;
    notifyListeners();
  }

  @override
  Future<void> setNewRoutePath(String configuration) async =>
      select(configuration);
  @override
  Widget build(BuildContext context) {
    final pieces = path.split('/');
    final concept = Concept.fromPath(path);
    final hasConcept = Concept.values.any((c) => c.path == pieces.first);
    final rest = hasConcept ? pieces.skip(1).toList() : pieces;
    final role =
        _publicPreview &&
            rest.isNotEmpty &&
            {'buyer', 'operator'}.contains(rest.first)
        ? rest.removeAt(0)
        : '';
    final section = rest.isEmpty ? 'landing' : rest.first;
    void go(String next) => Router.navigate(context, () => select(next));
    return Theme(
      data: concept.theme,
      child: Navigator(
        key: navigatorKey,
        pages: [
          MaterialPage<void>(
            key: const ValueKey('workspace'),
            child: _SessionGate(
              concept: concept,
              section: section,
              previewRole: role,
              switchConcept: (c) => go(
                [
                  c.path,
                  if (role.isNotEmpty) role,
                  if (section != 'landing') section,
                ].join('/'),
              ),
              enterRole: (r) => go('${concept.path}/$r/home'),
              navigate: (s) => go(
                [
                  concept.path,
                  if (role.isNotEmpty && s != 'landing') role,
                  if (s != 'landing') s,
                ].join('/'),
              ),
            ),
          ),
        ],
        onDidRemovePage: (_) {},
      ),
    );
  }
}

class _SessionGate extends StatefulWidget {
  const _SessionGate({
    required this.section,
    required this.navigate,
    required this.concept,
    required this.switchConcept,
    required this.enterRole,
    required this.previewRole,
  });
  final Concept concept;
  final String previewRole;
  final ValueChanged<Concept> switchConcept;
  final ValueChanged<String> enterRole;
  final String section;
  final ValueChanged<String> navigate;
  @override
  State<_SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<_SessionGate> {
  final session = CorporateSession();
  final examples = <String, PreviewWorkspace>{};
  final exampleMembers = <String, String>{};
  bool ready = false;
  @override
  void didUpdateWidget(_SessionGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_publicPreview && oldWidget.previewRole != widget.previewRole) {
      _example();
    }
  }

  void _example() {
    workspace?.removeListener(_refreshView);
    if (widget.previewRole.isEmpty) {
      workspace = null;
      return;
    }
    final ws = examples.putIfAbsent(
      widget.previewRole,
      () => PreviewWorkspace(widget.previewRole),
    );
    workspace = ws;
    ws.addListener(_refreshView);
    unawaited(ws.refresh());
  }

  Workspace? workspace;
  @override
  void initState() {
    super.initState();
    if (_publicPreview) {
      ready = true;
      _example();
      return;
    }
    session.addListener(_changed);
    _start();
  }

  Future<void> _start() async {
    try {
      await session.restore();
    } finally {
      if (mounted) {
        ready = true;
        _changed();
      }
    }
  }

  void _refreshView() {
    if (mounted) setState(() {});
  }

  void _changed() {
    if (session.signedIn && workspace == null) {
      final ws = Workspace(token: session.token);
      workspace = ws;
      ws.addListener(_refreshView);
      unawaited(ws.refresh());
    } else if (!session.signedIn && workspace != null) {
      workspace!.removeListener(_refreshView);
      workspace!.dispose();
      workspace = null;
    }
    _refreshView();
  }

  @override
  void dispose() {
    session.removeListener(_changed);
    session.dispose();
    workspace?.removeListener(_refreshView);
    if (_publicPreview) {
      for (final ws in examples.values) {
        ws.dispose();
      }
    } else {
      workspace?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ws = workspace;
    if (!ready) return const _Waiting();
    if (ws == null) {
      if (!_publicPreview &&
          (session.hasLoginLink || (widget.section != 'landing'))) {
        return LoginPage(session: session);
      }
      void enter() async {
        if (!_publicPreview) {
          widget.navigate('login');
          return;
        }
        final role = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('어느 기업으로 체험할까요?'),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 2, 24, 12),
                child: Text('예시 데이터로 진행하며 입력한 내용은 이 탭에서만 사용합니다.'),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'buyer'),
                child: const ListTile(
                  leading: Icon(Icons.assignment_outlined),
                  title: Text('사용기업으로 체험'),
                  subtitle: Text('운영기업 찾기 · 제안 요청 · 심사'),
                ),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'operator'),
                child: const ListTile(
                  leading: Icon(Icons.storefront_outlined),
                  title: Text('운영기업으로 체험'),
                  subtitle: Text('입찰 참여 · 제안 제출 · 회사 홍보'),
                ),
              ),
            ],
          ),
        );
        if (role != null && mounted) widget.enterRole(role);
      }

      final c = widget.concept;
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Material(
                color: c.paper,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Text(
                        'RIFIT',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: c.ink,
                        ),
                      ),
                      const Spacer(),
                      ConceptMenu(concept: c, select: widget.switchConcept),
                      IconButton(
                        tooltip: _publicPreview ? '기업 역할로 체험' : '기업 로그인',
                        onPressed: enter,
                        icon: const Icon(Icons.login),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(c),
                  child: switch (c) {
                    Concept.desk => DeskLanding(login: enter),
                    Concept.atlas => AtlasLanding(login: enter),
                    Concept.ledger => Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 18,
                          ),
                          child: LedgerLanding(login: enter),
                        ),
                      ),
                    ),
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (ws.error?.code == 'approval_required') {
      return ApprovalPage(session: session, retry: ws.refresh);
    }
    if (ws.data.isEmpty) {
      if (ws.loading) return const _Waiting();
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ws.error?.toString() ?? '기업 정보를 불러올 수 없습니다.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: ws.refresh,
                    child: const Text('다시 불러오기'),
                  ),
                  TextButton(
                    onPressed: session.signOut,
                    child: const Text('로그아웃'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return _Shell(
      key: ValueKey(ws.orgId),
      workspace: ws,
      session: session,
      concept: widget.concept,
      selectConcept: widget.switchConcept,
      switchRole: _publicPreview
          ? () => widget.enterRole(ws.role == 'buyer' ? 'operator' : 'buyer')
          : null,
      leave: _publicPreview
          ? () => widget.navigate('landing')
          : session.signOut,
      memberDecisions: exampleMembers,
      section: widget.section,
      navigate: widget.navigate,
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: SafeArea(
      child: Center(
        child: CircularProgressIndicator(semanticsLabel: '기업 정보를 불러오는 중'),
      ),
    ),
  );
}

typedef _Destination = ({String id, String name, IconData icon});

class _Shell extends StatefulWidget {
  const _Shell({
    required this.workspace,
    required this.concept,
    required this.selectConcept,
    required this.switchRole,
    required this.leave,
    required this.memberDecisions,
    required this.session,
    required this.section,
    required this.navigate,
    super.key,
  });
  final Workspace workspace;
  final CorporateSession session;
  final Concept concept;
  final ValueChanged<Concept> selectConcept;
  final VoidCallback? switchRole;
  final VoidCallback leave;
  final Map<String, String> memberDecisions;
  final String section;
  final ValueChanged<String> navigate;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  final scroll = ScrollController();
  @override
  void didUpdateWidget(_Shell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.section != widget.section ||
            oldWidget.concept != widget.concept) &&
        scroll.hasClients) {
      scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Widget _previewMembers(Workspace ws) {
    final decision = widget.memberDecisions[ws.role];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('기업 승인 관리', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text('예시 구성원의 회사 도메인 가입 신청'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(ws.role == 'buyer' ? '구매팀 구성원' : '사업개발팀 구성원'),
          subtitle: Text(decision ?? '승인 대기'),
        ),
        if (decision == null)
          Wrap(
            spacing: 10,
            children: [
              for (final action in ['승인', '반려'])
                OutlinedButton(
                  onPressed: () =>
                      setState(() => widget.memberDecisions[ws.role] = action),
                  child: Text(action),
                ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ws = widget.workspace;
    final buyer = ws.role == 'buyer';
    final nav = <_Destination>[
      (id: 'home', name: '업무 홈', icon: Icons.space_dashboard_outlined),
      (
        id: 'directory',
        name: buyer ? '운영기업 홍보관' : '우리 회사 홍보',
        icon: Icons.storefront_outlined,
      ),
      (
        id: 'bids',
        name: buyer ? '발주 관리' : '입찰·제출',
        icon: Icons.assignment_outlined,
      ),
      (
        id: 'review',
        name: buyer ? '제안서 심사' : '입찰 폴더',
        icon: Icons.folder_copy_outlined,
      ),
    ];
    final allowMembers =
        ws.data['admin'] == true || ws.data['platformAdmin'] == true;
    final requested = widget.section;
    final target =
        (requested.startsWith('bidNew:') && buyer) ||
            requested.startsWith('bidOpen:')
        ? 'bids'
        : requested;
    final current =
        [
          ...nav.map((e) => e.id),
          'resources',
          'billing',
          if (!buyer) 'promotionBilling',
          if (allowMembers) 'members',
        ].contains(target)
        ? target
        : 'home';
    final company = ws.data['orgName']?.toString() ?? '';
    final roleName = buyer ? '사용기업' : '운영기업';
    final screen = switch (current) {
      'directory' => DirectoryPage(workspace: ws, navigate: widget.navigate),
      'bids' || 'review' => BidsPage(
        key: ValueKey(requested),
        workspace: ws,
        section: requested,
        navigate: widget.navigate,
      ),
      'billing' || 'promotionBilling' => CommercePage(
        key: ValueKey(current),
        workspace: ws,
        promotion: current == 'promotionBilling',
      ),
      'resources' => ResourcesPage(workspace: ws),
      'members' =>
        _publicPreview
            ? _previewMembers(ws)
            : MembersPage(
                session: widget.session,
                platformAdmin: ws.data['platformAdmin'] == true,
                companyAdmin: ws.data['admin'] == true,
              ),
      _ => switch (widget.concept) {
        Concept.desk => WorkHome(workspace: ws, navigate: widget.navigate),
        Concept.atlas => AtlasHome(workspace: ws, navigate: widget.navigate),
        Concept.ledger => LedgerHome(workspace: ws, navigate: widget.navigate),
      },
    };
    final wide = MediaQuery.sizeOf(context).width >= 920;
    final c = widget.concept;
    final horizontal = c == Concept.atlas && wide;
    final rail = c == Concept.ledger && wide;
    final settings = PopupMenuButton<String>(
      tooltip: '기업 메뉴',
      onSelected: (value) {
        if (value == 'refresh') {
          ws.refresh();
        } else if (value == 'signOut') {
          widget.leave();
        } else if (value == 'role') {
          widget.switchRole?.call();
        } else {
          widget.navigate(value);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'resources', child: Text('자료실·커뮤니티·문의')),
        if (!wide)
          const PopupMenuItem(value: 'refresh', child: Text('업무 데이터 새로고침')),
        const PopupMenuItem(value: 'billing', child: Text('업무 구독·건별 서비스')),
        if (!buyer)
          const PopupMenuItem(value: 'promotionBilling', child: Text('홍보 구독')),
        if (allowMembers)
          const PopupMenuItem(value: 'members', child: Text('기업 승인 관리')),
        if (_publicPreview)
          const PopupMenuItem(value: 'role', child: Text('체험 기업 역할 전환')),
        PopupMenuItem(
          value: 'signOut',
          child: Text(_publicPreview ? '디자인 첫 화면' : '로그아웃'),
        ),
      ],
      icon: const Icon(Icons.account_circle_outlined),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: Colors.white,
              height: 62,
              padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16),
              child: Row(
                children: [
                  Text(
                    'RIFIT',
                    style: TextStyle(
                      color: c.primary,
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Tooltip(
                        message: _publicPreview ? '체험 기업 역할 전환' : company,
                        child: InkWell(
                          onTap: widget.switchRole,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Text(
                              wide
                                  ? '${_publicPreview ? '체험 · ' : ''}$company · $roleName'
                                  : roleName,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: c.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (wide)
                    IconButton(
                      onPressed: ws.loading ? null : ws.refresh,
                      tooltip: '업무 데이터 새로고침',
                      icon: const Icon(Icons.refresh, size: 21),
                    ),
                  ConceptMenu(concept: c, select: widget.selectConcept),
                  settings,
                ],
              ),
            ),
            const Divider(),
            if (horizontal)
              ColoredBox(
                color: c.ink,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final d in nav)
                      TextButton.icon(
                        onPressed: () => widget.navigate(d.id),
                        icon: Icon(d.icon, size: 18, color: Colors.white),
                        label: Text(
                          d.name,
                          style: TextStyle(
                            color: Colors.white,
                            decoration: current == d.id
                                ? TextDecoration.underline
                                : TextDecoration.none,
                            decorationColor: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (ws.error != null)
              Material(
                color: const Color(0xffffefd2),
                child: ListTile(
                  dense: true,
                  title: Text(ws.error!.message),
                  trailing: TextButton(
                    onPressed: ws.refresh,
                    child: const Text('다시 시도'),
                  ),
                ),
              ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (rail)
                    ColoredBox(
                      color: c.ink,
                      child: SizedBox(
                        width: 92,
                        child: ListView(
                          children: [
                            for (final d in nav)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: TextButton(
                                  onPressed: () => widget.navigate(d.id),
                                  child: Column(
                                    children: [
                                      Icon(
                                        d.icon,
                                        color: current == d.id
                                            ? const Color(0xffdbc3ff)
                                            : Colors.white,
                                      ),
                                      Text(
                                        d.name,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (wide && !horizontal && !rail)
                    Container(
                      color: Colors.white,
                      width: 216,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 22, 12, 20),
                        children: [
                          for (final d in nav)
                            _NavItem(
                              d: d,
                              active: current == d.id,
                              select: widget.navigate,
                            ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: Divider(),
                          ),
                          _NavItem(
                            d: (
                              id: 'billing',
                              name: '구독·건별 서비스',
                              icon: Icons.receipt_long_outlined,
                            ),
                            active: current == 'billing',
                            select: widget.navigate,
                          ),
                          if (!buyer)
                            _NavItem(
                              d: (
                                id: 'promotionBilling',
                                name: '홍보 구독',
                                icon: Icons.campaign_outlined,
                              ),
                              active: current == 'promotionBilling',
                              select: widget.navigate,
                            ),
                          if (allowMembers)
                            _NavItem(
                              d: (
                                id: 'members',
                                name: '기업 승인 관리',
                                icon: Icons.manage_accounts_outlined,
                              ),
                              active: current == 'members',
                              select: widget.navigate,
                            ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: Scrollbar(
                      controller: scroll,
                      child: SingleChildScrollView(
                        controller: scroll,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1150),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                wide ? 40 : 16,
                                wide ? 38 : 24,
                                wide ? 40 : 16,
                                48,
                              ),
                              child: screen,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!wide && MediaQuery.viewInsetsOf(context).bottom == 0)
              Material(
                color: Colors.white,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(),
                    Row(
                      children: [
                        for (final d in nav)
                          Expanded(
                            child: Semantics(
                              selected: current == d.id,
                              button: true,
                              label: d.name,
                              child: InkWell(
                                onTap: () => widget.navigate(d.id),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 9,
                                    horizontal: 2,
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(
                                        d.icon,
                                        color: current == d.id
                                            ? c.primary
                                            : c.ink,
                                        size: 23,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        d.name,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: current == d.id
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          color: current == d.id
                                              ? c.primary
                                              : c.ink,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.d, required this.active, required this.select});
  final _Destination d;
  final bool active;
  final ValueChanged<String> select;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      selected: active,
      selectedColor: Theme.of(context).colorScheme.primary,
      selectedTileColor: const Color(0xffe1eee9),
      leading: Icon(d.icon, size: 21),
      title: Text(
        d.name,
        style: TextStyle(
          fontSize: 14,
          fontWeight: active ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      onTap: () => select(d.id),
    ),
  );
}
