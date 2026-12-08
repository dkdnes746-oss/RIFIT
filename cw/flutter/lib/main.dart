import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'auth.dart';
import 'account_pages.dart';
import 'home_logo.dart';
import 'specialty.dart';
import 'bids.dart';
import 'commerce.dart';
import 'dashboard.dart';
import 'concepts.dart';
import 'concept_desk.dart';
import 'concept_atlas.dart';
import 'concept_ledger.dart';
import 'market_landing.dart';
import 'market_home.dart';
import 'motion_preference_stub.dart'
    if (dart.library.js_interop) 'motion_preference_web.dart';
import 'partner_landing.dart';
import 'flow_landing.dart';
import 'exchange_landing.dart';
import 'studio_landing.dart';
import 'board_landing.dart';
import 'board_style.dart';
import 'retro_landing.dart';
import 'retro_home.dart';
import 'retro_style.dart';
import 'spatial_landing.dart';
import 'spatial_home.dart';
import 'spatial_style.dart';
import 'concept_workspaces.dart';
import 'preview_workspace.dart';
import 'paid_preview.dart';
import 'directory.dart';
import 'resources.dart';
import 'role_onboarding.dart';
import 'workspace.dart';
import 'workspace_theme.dart';

const _publicPreview = bool.fromEnvironment('PUBLIC_PREVIEW');
const _buyerOnboarding = 'onboarding-buyer';
const _operatorOnboarding = 'onboarding-operator';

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
      builder: withBrowserMotionPreference,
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
    final paid = role.isNotEmpty && rest.isNotEmpty && rest.first == 'pro';
    if (paid) rest.removeAt(0);
    final section = rest.isEmpty ? (paid ? 'paid' : 'landing') : rest.first;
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
              paid: paid,
              switchConcept: (c) => go(
                [
                  c.path,
                  if (role.isNotEmpty) role,
                  if (paid) 'pro',
                  if (section != 'landing' && section != 'paid') section,
                ].join('/'),
              ),
              enterRole: (r) =>
                  go('${concept.path}/$r${paid ? '/pro' : '/home'}'),
              enterPaidRole: (r) => go('${concept.path}/$r/pro'),
              openWorkspace: (r, section) => go(
                _publicPreview
                    ? '${concept.path}/$r/$section'
                    : '${concept.path}/login',
              ),
              togglePaid: () =>
                  go('${concept.path}/$role${paid ? '/home' : '/pro'}'),
              navigate: (s) => go(
                [
                  concept.path,
                  if (role.isNotEmpty && s != 'landing') role,
                  if (paid && s != 'landing') 'pro',
                  if (s != 'landing' && s != 'paid') s,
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
    required this.paid,
    required this.enterPaidRole,
    required this.openWorkspace,
    required this.togglePaid,
  });
  final Concept concept;
  final String previewRole;
  final bool paid;
  final ValueChanged<String> enterPaidRole;
  final void Function(String, String) openWorkspace;
  final VoidCallback togglePaid;
  final ValueChanged<Concept> switchConcept;
  final ValueChanged<String> enterRole;
  final String section;
  final ValueChanged<String> navigate;
  @override
  State<_SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<_SessionGate> {
  final session = CorporateSession();
  final _landingScroll = ScrollController();
  final examples = <String, PreviewWorkspace>{};
  final exampleMembers = <String, String>{};
  bool ready = false;
  @override
  void didUpdateWidget(_SessionGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_publicPreview &&
        (oldWidget.previewRole != widget.previewRole ||
            oldWidget.paid != widget.paid)) {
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
    ws.resetAccount();
    ws.setInstantAccess(widget.paid);
    workspace = ws;
    ws.addListener(_refreshView);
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

  void _goHome() {
    if (_landingScroll.hasClients) _landingScroll.jumpTo(0);
    widget.navigate(
      session.signedIn || session.hasLoginLink ? 'welcome' : 'landing',
    );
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
    _landingScroll.dispose();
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
    if (widget.section == _buyerOnboarding ||
        widget.section == _operatorOnboarding) {
      final buyer = widget.section == _buyerOnboarding;
      final role = buyer ? 'buyer' : 'operator';
      return RoleOnboarding(
        key: ValueKey(role),
        buyer: buyer,
        board: widget.concept == Concept.board,
        preview: _publicPreview,
        onBack: _goHome,
        onSwitchRole: () =>
            widget.navigate(buyer ? _operatorOnboarding : _buyerOnboarding),
        onStart: _publicPreview
            ? () => widget.enterRole(role)
            : () => widget.navigate(ws == null ? 'login' : 'home'),
        onPaid: _publicPreview ? () => widget.enterPaidRole(role) : null,
      );
    }
    if (widget.section == 'legal' && (ws == null || ws.data.isEmpty)) {
      return LegalPage(
        back: () => widget.navigate(_publicPreview ? 'landing' : 'login'),
        onHome: _goHome,
      );
    }
    final welcome = widget.section == 'welcome';
    if (ws == null || welcome) {
      if (!welcome &&
          !_publicPreview &&
          (session.hasLoginLink || (widget.section != 'landing'))) {
        return LoginPage(
          session: session,
          onHome: _goHome,
          openLegal: () => widget.navigate('legal'),
        );
      }
      final openFromLanding = ws == null
          ? widget.openWorkspace
          : (String role, String section) => widget.navigate(section);
      Future<void> enter({bool paid = false}) async {
        if (!_publicPreview) {
          widget.navigate(ws == null ? 'login' : 'home');
          return;
        }
        final role = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(paid ? '유료 기능 체험' : '기업별 이용 안내'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 2, 24, 12),
                child: Text(
                  paid
                      ? '0원 · 예시 데이터로 구독 기능을 바로 이용합니다.'
                      : '예시 데이터로 진행하며 입력한 내용은 이 탭에서만 사용합니다.',
                ),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'buyer'),
                child: ListTile(
                  leading: const Icon(Icons.assignment_outlined),
                  title: Text(paid ? '사용기업으로 체험' : '사용기업 안내'),
                  subtitle: const Text('운영기업 찾기 · 제안 요청 · 심사'),
                ),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'operator'),
                child: ListTile(
                  leading: const Icon(Icons.storefront_outlined),
                  title: Text(paid ? '운영기업으로 체험' : '운영기업 안내'),
                  subtitle: const Text('입찰 참여 · 제안 제출 · 회사 홍보'),
                ),
              ),
            ],
          ),
        );
        if (role != null && mounted) {
          if (paid) {
            widget.enterPaidRole(role);
          } else {
            widget.navigate(
              role == 'buyer' ? _buyerOnboarding : _operatorOnboarding,
            );
          }
        }
      }

      final c = widget.concept;
      final VoidCallback? tryPaid = _publicPreview
          ? () => enter(paid: true)
          : null;
      final width = MediaQuery.sizeOf(context).width;
      final compactHeader = width < 650;
      final showGuidesInHeader = width >= 1050;
      final conceptMenu = ConceptMenu(concept: c, select: widget.switchConcept);
      final onboardingLinks = [
        TextButton(
          onPressed: () => widget.navigate(_buyerOnboarding),
          child: const Text('사용기업 안내'),
        ),
        TextButton(
          onPressed: () => widget.navigate(_operatorOnboarding),
          child: const Text('운영기업 안내'),
        ),
      ];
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
                      RifitHomeLogo(
                        onPressed: _goHome,
                        textStyle: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: c.ink,
                        ),
                      ),
                      if ((c == Concept.market ||
                              c == Concept.partners ||
                              c == Concept.exchange) &&
                          width >= 850) ...[
                        const SizedBox(width: 24),
                        TextButton(
                          onPressed: () =>
                              openFromLanding('buyer', 'directory'),
                          child: const Text('운영기업 찾기'),
                        ),
                        TextButton(
                          onPressed: () => openFromLanding('operator', 'bids'),
                          child: const Text('입찰공고'),
                        ),
                      ],
                      if (!compactHeader) const Spacer(),
                      if (showGuidesInHeader) ...onboardingLinks,
                      TextButton(
                        onPressed: () => widget.navigate('legal'),
                        child: const Text('약관'),
                      ),
                      if (compactHeader)
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: conceptMenu,
                          ),
                        )
                      else
                        conceptMenu,
                      IconButton(
                        tooltip: _publicPreview
                            ? '기업 역할로 체험'
                            : ws == null
                            ? '기업 로그인'
                            : '기업 업무 화면',
                        onPressed: enter,
                        icon: const Icon(Icons.login),
                      ),
                    ],
                  ),
                ),
              ),
              if (!showGuidesInHeader)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: onboardingLinks,
                ),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(c),
                  controller: _landingScroll,
                  child: switch (c) {
                    Concept.desk => DeskLanding(login: enter, paid: tryPaid),
                    Concept.atlas => AtlasLanding(login: enter, paid: tryPaid),
                    Concept.partners => PartnerLanding(
                      open: openFromLanding,
                      paid: tryPaid,
                      preview: _publicPreview,
                    ),
                    Concept.flow => FlowLanding(
                      open: openFromLanding,
                      paid: tryPaid,
                      preview: _publicPreview,
                    ),
                    Concept.exchange => ExchangeLanding(
                      open: openFromLanding,
                      paid: tryPaid,
                      preview: _publicPreview,
                    ),
                    Concept.studio => StudioLanding(
                      open: openFromLanding,
                      paid: tryPaid,
                      preview: _publicPreview,
                    ),
                    Concept.board => BoardLanding(
                      open: openFromLanding,
                      paid: tryPaid,
                      preview: _publicPreview,
                      onboard: (buyer) => widget.navigate(
                        buyer ? _buyerOnboarding : _operatorOnboarding,
                      ),
                    ),
                    Concept.retro => RetroLanding(
                      open: openFromLanding,
                      paid: tryPaid,
                      preview: _publicPreview,
                      onboard: (buyer) => widget.navigate(
                        buyer ? _buyerOnboarding : _operatorOnboarding,
                      ),
                    ),
                    Concept.spatial => SpatialLanding(
                      open: openFromLanding,
                      paid: tryPaid,
                      preview: _publicPreview,
                      onboard: (buyer) => widget.navigate(
                        buyer ? _buyerOnboarding : _operatorOnboarding,
                      ),
                    ),
                    Concept.market => MarketLanding(
                      open: openFromLanding,
                      paid: tryPaid,
                      preview: _publicPreview,
                    ),
                    Concept.ledger => Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 18,
                          ),
                          child: LedgerLanding(login: enter, paid: tryPaid),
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
      return ApprovalPage(
        session: session,
        onHome: _goHome,
        retry: ws.refresh,
        openLegal: () => widget.navigate('legal'),
      );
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
    return Theme(
      data: workspaceTheme(widget.concept, Theme.of(context)),
      child: _Shell(
        key: ValueKey(ws.orgId),
        workspace: ws,
        session: session,
        concept: widget.concept,
        onHome: _goHome,
        selectConcept: widget.switchConcept,
        togglePaid: _publicPreview ? widget.togglePaid : null,
        switchRole: _publicPreview
            ? () => widget.enterRole(ws.role == 'buyer' ? 'operator' : 'buyer')
            : null,
        leave: _publicPreview
            ? () => widget.navigate('landing')
            : session.signOut,
        memberDecisions: exampleMembers,
        section: widget.section,
        navigate: widget.navigate,
      ),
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
    required this.onHome,
    required this.selectConcept,
    required this.switchRole,
    required this.togglePaid,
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
  final VoidCallback onHome;
  final ValueChanged<Concept> selectConcept;
  final VoidCallback? switchRole;
  final VoidCallback? togglePaid;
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
    final c = widget.concept;
    final board = c == Concept.board;
    final retro = c == Concept.retro;
    final spatial = c == Concept.spatial;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
    final target = switch (requested) {
      _
          when (buyer &&
                  (requested == 'bidNew' || requested.startsWith('bidNew:'))) ||
              requested.startsWith('bidOpen:') =>
        'bids',
      _ when buyer && requested.startsWith('directory:') => 'directory',
      _ => requested,
    };
    final current =
        [
          ...nav.map((e) => e.id),
          'resources',
          if (ws.data['instantAccess'] == true) 'paid',
          'support',
          'notifications',
          'settings',
          'legal',
          if (!buyer) 'specialty',
          if (ws.data['platformAdmin'] == true || (_publicPreview && buyer))
            'specialtyReview',
          'billing',
          if (!buyer) 'promotionBilling',
          if (allowMembers) 'members',
        ].contains(target)
        ? target
        : 'home';
    final company = ws.data['orgName']?.toString() ?? '';
    final roleName = buyer ? '사용기업' : '운영기업';
    final paid = ws.data['instantAccess'] == true;
    final paidLabel = paid ? '기본 체험으로 전환' : '유료 기능 체험';
    final screen = switch (current) {
      'paid' => PaidPreviewPage(workspace: ws, navigate: widget.navigate),
      'directory' => DirectoryPage(
        key: ValueKey(requested),
        workspace: ws,
        navigate: widget.navigate,
        initialCategory: requested.startsWith('directory:')
            ? requested.substring(10)
            : '',
      ),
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
      'support' => ResourcesPage(
        key: const ValueKey('support'),
        workspace: ws,
        initialTab: '고객문의',
      ),
      'notifications' => NotificationsPage(
        workspace: ws,
        navigate: widget.navigate,
      ),
      'settings' => SettingsPage(
        workspace: ws,
        signOut: widget.leave,
        navigate: widget.navigate,
      ),
      'legal' => LegalPage(
        embedded: true,
        back: () => widget.navigate('settings'),
      ),
      'specialty' || 'specialtyReview' => SpecialtyPage(
        key: ValueKey(current),
        workspace: ws,
        reviewer: current == 'specialtyReview',
      ),
      'members' =>
        _publicPreview
            ? _previewMembers(ws)
            : MembersPage(
                session: widget.session,
                platformAdmin: ws.data['platformAdmin'] == true,
                companyAdmin: ws.data['admin'] == true,
              ),
      _ => switch (c) {
        Concept.desk || Concept.board => WorkHome(
          workspace: ws,
          navigate: widget.navigate,
          board: board,
        ),
        Concept.atlas => AtlasHome(workspace: ws, navigate: widget.navigate),
        Concept.ledger => LedgerHome(workspace: ws, navigate: widget.navigate),
        Concept.market => MarketHome(workspace: ws, navigate: widget.navigate),
        Concept.partners || Concept.exchange => PartnerHome(
          workspace: ws,
          navigate: widget.navigate,
          exchange: c == Concept.exchange,
        ),
        Concept.flow || Concept.studio => FlowHome(
          workspace: ws,
          navigate: widget.navigate,
          studio: c == Concept.studio,
        ),
        Concept.retro => RetroHome(workspace: ws, navigate: widget.navigate),
        Concept.spatial => SpatialHome(
          workspace: ws,
          navigate: widget.navigate,
        ),
      },
    };
    final wide = MediaQuery.sizeOf(context).width >= 920;
    final horizontal =
        (c == Concept.atlas ||
            c == Concept.market ||
            c == Concept.partners ||
            c == Concept.exchange ||
            retro) &&
        wide;
    final rail = (c == Concept.ledger || c == Concept.studio) && wide;
    final studioRail = c == Concept.studio;
    final navSurface = switch (c) {
      Concept.atlas => c.ink,
      Concept.market ||
      Concept.partners ||
      Concept.board => colors.surfaceContainerLow,
      Concept.flow => Color.alphaBlend(
        c.primary.withValues(alpha: .045),
        colors.surface,
      ),
      _ => colors.surface,
    };
    final darkTabs = c == Concept.atlas;
    final panelLeft = c == Concept.exchange
        ? Alignment.centerLeft
        : Alignment.center;
    final operations = <_Destination>[
      if (!buyer)
        (id: 'specialty', name: '주력분야 검증', icon: Icons.verified_outlined),
      (id: 'billing', name: '업무 구독·건별 서비스', icon: Icons.receipt_long_outlined),
      if (!buyer)
        (id: 'promotionBilling', name: '홍보 구독', icon: Icons.campaign_outlined),
      (id: 'resources', name: '자료실·커뮤니티', icon: Icons.menu_book_outlined),
      (id: 'support', name: '고객지원·문의하기', icon: Icons.headset_mic_outlined),
    ];
    final account = <_Destination>[
      (id: 'notifications', name: '알림', icon: Icons.notifications_none_rounded),
      (id: 'settings', name: '계정 설정', icon: Icons.settings_outlined),
      (id: 'legal', name: '약관·개인정보', icon: Icons.gavel_rounded),
      if (allowMembers)
        (id: 'members', name: '기업 승인 관리', icon: Icons.manage_accounts_outlined),
      if (ws.data['platformAdmin'] == true || (_publicPreview && buyer))
        (
          id: 'specialtyReview',
          name: _publicPreview ? '주력분야 검토 체험' : '주력분야 검토',
          icon: Icons.fact_check_outlined,
        ),
    ];
    void selectMenu(String value) {
      switch (value) {
        case 'refresh':
          ws.refresh();
        case 'signOut':
          widget.leave();
        case 'role':
          widget.switchRole?.call();
        case 'togglePaid':
          widget.togglePaid?.call();
        default:
          widget.navigate(value);
      }
    }

    final settings = PopupMenuButton<String>(
      tooltip: '기업 메뉴',
      onSelected: selectMenu,
      itemBuilder: (_) => [
        if (_publicPreview)
          const PopupMenuItem(value: 'role', child: Text('체험 기업 역할 전환')),
        if (paid) const PopupMenuItem(value: 'paid', child: Text('유료 체험 안내')),
        if (widget.togglePaid != null)
          PopupMenuItem(value: 'togglePaid', child: Text(paidLabel)),
        for (final link in account)
          PopupMenuItem(value: link.id, child: Text(link.name)),
        const PopupMenuDivider(),
        for (final link in operations)
          PopupMenuItem(value: link.id, child: Text(link.name)),
        if (!wide)
          const PopupMenuItem(value: 'refresh', child: Text('업무 데이터 새로고침')),
        PopupMenuItem(
          value: 'signOut',
          child: Text(_publicPreview ? '체험 로그아웃' : '로그아웃'),
        ),
      ],
      icon: const Icon(Icons.account_circle_outlined),
    );
    void showMore() {
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheet) => FractionallySizedBox(
          heightFactor: .80,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              Text(
                '더보기',
                style: Theme.of(
                  sheet,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 15),
              for (final (group, links) in [
                ('업무 지원', operations),
                ('내 계정', account),
              ]) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 0, 6),
                  child: Text(
                    group,
                    style: Theme.of(sheet).textTheme.labelLarge,
                  ),
                ),
                for (final link in links)
                  _NavItem(
                    d: link,
                    active: current == link.id,
                    select: (id) {
                      Navigator.pop(sheet);
                      widget.navigate(id);
                    },
                    board: board,
                  ),
              ],
              if (widget.togglePaid != null)
                ListTile(
                  leading: const Icon(Icons.workspace_premium_outlined),
                  title: Text(paidLabel),
                  onTap: () {
                    Navigator.pop(sheet);
                    widget.togglePaid?.call();
                  },
                ),
              if (_publicPreview)
                ListTile(
                  leading: const Icon(Icons.swap_horiz),
                  title: const Text('체험 기업 역할 전환'),
                  onTap: () {
                    Navigator.pop(sheet);
                    widget.switchRole?.call();
                  },
                ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(_publicPreview ? '체험 로그아웃' : '로그아웃'),
                onTap: () {
                  Navigator.pop(sheet);
                  widget.leave();
                },
              ),
            ],
          ),
        ),
      );
    }

    final mobileNav = [
      ...nav,
      (id: 'more', name: '더보기', icon: Icons.grid_view_rounded),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              decoration: retro
                  ? RetroStyle.chrome
                  : BoxDecoration(
                      color: board ? BoardStyle.white : colors.surface,
                    ),
              height: 62,
              padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16),
              child: Row(
                children: [
                  RifitHomeLogo(
                    onPressed: widget.onHome,
                    textStyle: TextStyle(
                      color: c.primary,
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Tooltip(
                        message: _publicPreview ? '체험 기업 역할 전환' : company,
                        child: InkWell(
                          onTap: widget.switchRole,
                          borderRadius: BorderRadius.circular(board ? 0 : 8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: board
                                  ? BoardStyle.mint
                                  : colors.surfaceContainer,
                              borderRadius: BorderRadius.circular(
                                board ? 0 : 8,
                              ),
                              border: board
                                  ? const Border.fromBorderSide(BoardStyle.line)
                                  : null,
                            ),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: wide ? 10 : 5,
                                vertical: board ? 6 : 8,
                              ),
                              child: Text(
                                wide && company.isNotEmpty
                                    ? '$company · $roleName'
                                    : roleName,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: c.ink,
                                  fontWeight: FontWeight.w700,
                                ),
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
                  if (wide)
                    ConceptMenu(concept: c, select: widget.selectConcept)
                  else
                    Flexible(
                      flex: 2,
                      child: ConceptMenu(
                        concept: c,
                        select: widget.selectConcept,
                      ),
                    ),
                  if (MediaQuery.sizeOf(context).width >= 410)
                    IconButton(
                      onPressed: () => widget.navigate('notifications'),
                      tooltip: '알림',
                      icon: const Icon(Icons.notifications_none_rounded),
                    ),
                  settings,
                ],
              ),
            ),
            const Divider(),
            if (paid)
              Material(
                color: colors.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '유료 기능 체험 중 · 0원',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => widget.navigate('paid'),
                        child: const Text('체험 안내'),
                      ),
                    ],
                  ),
                ),
              ),
            if (horizontal)
              DecoratedBox(
                decoration: retro
                    ? RetroStyle.chrome
                    : BoxDecoration(color: navSurface),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 7,
                      ),
                      child: Row(
                        mainAxisAlignment: c == Concept.exchange
                            ? MainAxisAlignment.start
                            : MainAxisAlignment.center,
                        children: [
                          for (final d in nav)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Semantics(
                                selected: current == d.id,
                                child: TextButton.icon(
                                  onPressed: () => widget.navigate(d.id),
                                  style: TextButton.styleFrom(
                                    foregroundColor: darkTabs
                                        ? Colors.white
                                        : current == d.id
                                        ? c.primary
                                        : c.ink,
                                    backgroundColor: current != d.id
                                        ? null
                                        : darkTabs
                                        ? Colors.white.withValues(alpha: .16)
                                        : colors.primaryContainer,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        retro ? 20 : 7,
                                      ),
                                    ),
                                  ),
                                  icon: Icon(d.icon, size: 18),
                                  label: Text(d.name),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (horizontal && !darkTabs) const Divider(),
            if (spatial && wide)
              _SpatialDock(
                destinations: nav,
                current: current,
                select: widget.navigate,
              ),
            if (ws.error != null)
              Material(
                color: colors.errorContainer,
                child: ListTile(
                  dense: true,
                  title: Text(
                    ws.error!.message,
                    style: TextStyle(color: colors.onErrorContainer),
                  ),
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
                        width: studioRail ? 214 : 92,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(9, 20, 9, 20),
                          children: [
                            for (final d in nav)
                              if (studioRail)
                                _NavItem(
                                  d: d,
                                  active: current == d.id,
                                  select: widget.navigate,
                                  dark: true,
                                )
                              else
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Semantics(
                                    selected: current == d.id,
                                    child: TextButton(
                                      onPressed: () => widget.navigate(d.id),
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        backgroundColor: current == d.id
                                            ? Colors.white.withValues(
                                                alpha: .15,
                                              )
                                            : null,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                        ),
                                      ),
                                      child: Column(
                                        children: [
                                          Icon(d.icon, size: 18),
                                          const SizedBox(height: 4),
                                          Text(
                                            d.name,
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(color: Colors.white),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            if (studioRail) ...[
                              Divider(
                                color: Colors.white.withValues(alpha: .22),
                              ),
                              for (final link in operations)
                                _NavItem(
                                  d: link,
                                  active: current == link.id,
                                  select: widget.navigate,
                                  dark: true,
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  if (wide && !horizontal && !rail && !spatial)
                    Container(
                      decoration: BoxDecoration(
                        color: navSurface,
                        border: Border(
                          right: board
                              ? BoardStyle.line
                              : BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      width: 222,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 22, 12, 20),
                        children: [
                          for (final d in nav)
                            _NavItem(
                              d: d,
                              active: current == d.id,
                              select: widget.navigate,
                              board: board,
                            ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: Divider(),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                            child: Text(
                              '업무 지원',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          for (final link in operations)
                            _NavItem(
                              d: link,
                              active: current == link.id,
                              select: widget.navigate,
                              board: board,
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
                        child: Align(
                          alignment: wide ? panelLeft : Alignment.center,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1240),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                wide ? 36 : 16,
                                wide ? 32 : 22,
                                wide ? 36 : 16,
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
                color: colors.surface,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          for (final d in mobileNav)
                            Expanded(
                              child: Builder(
                                builder: (context) {
                                  final selected = d.id == 'more'
                                      ? !nav.any((item) => item.id == current)
                                      : current == d.id;
                                  final label = switch (d.id) {
                                    'directory' => buyer ? '홍보관' : '회사 홍보',
                                    'bids' => buyer ? '발주 관리' : '입찰·제출',
                                    'review' => buyer ? '심사' : '입찰 폴더',
                                    _ => d.name,
                                  };
                                  return Semantics(
                                    selected: selected,
                                    child: TextButton(
                                      onPressed: d.id == 'more'
                                          ? showMore
                                          : () => widget.navigate(d.id),
                                      style: TextButton.styleFrom(
                                        foregroundColor: selected
                                            ? c.primary
                                            : colors.onSurfaceVariant,
                                        minimumSize: const Size(0, 56),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                          horizontal: 1,
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? colors.primaryContainer
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    board ? 0 : 8,
                                                  ),
                                              border: board && selected
                                                  ? const Border.fromBorderSide(
                                                      BoardStyle.line,
                                                    )
                                                  : null,
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                    vertical: 3,
                                                  ),
                                              child: Icon(d.icon, size: 19),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            label,
                                            semanticsLabel: d.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontWeight: selected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: selected
                                                      ? c.primary
                                                      : colors.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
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

class _SpatialDock extends StatelessWidget {
  const _SpatialDock({
    required this.destinations,
    required this.current,
    required this.select,
  });

  final List<_Destination> destinations;
  final String current;
  final ValueChanged<String> select;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 4),
      child: Center(
        child: DecoratedBox(
          decoration: SpatialStyle.dock,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 3,
              runSpacing: 4,
              children: [
                for (final item in destinations)
                  Semantics(
                    selected: item.id == current,
                    child: TextButton.icon(
                      onPressed: () => select(item.id),
                      style: TextButton.styleFrom(
                        foregroundColor: item.id == current
                            ? colors.primary
                            : colors.onSurface,
                        backgroundColor: item.id == current
                            ? colors.primaryContainer
                            : null,
                        minimumSize: const Size(44, 44),
                        shape: const StadiumBorder(),
                      ),
                      icon: Icon(item.icon, size: 19),
                      label: Text(item.name),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.d,
    required this.active,
    required this.select,
    this.dark = false,
    this.board = false,
  });
  final _Destination d;
  final bool active, dark, board;
  final ValueChanged<String> select;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = dark ? Colors.white : colors.primary;
    final foreground = dark ? const Color(0xffe0e1f1) : colors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          minTileHeight: 48,
          minLeadingWidth: 20,
          horizontalTitleGap: 10,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          shape: board
              ? (active ? BoardStyle.outline : const RoundedRectangleBorder())
              : RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          selected: active,
          textColor: foreground,
          iconColor: foreground,
          selectedColor: selected,
          selectedTileColor: dark
              ? Colors.white.withValues(alpha: .15)
              : colors.primaryContainer,
          leading: Icon(d.icon, size: 19),
          title: Text(
            d.name,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: active ? selected : foreground,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          onTap: () => select(d.id),
        ),
      ),
    );
  }
}
