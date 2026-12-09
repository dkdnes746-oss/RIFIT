import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'auth.dart';
import 'account_pages.dart';
import 'aurora_landing.dart';
import 'aurora_style.dart';
import 'aurora_workspace.dart';
import 'specialty.dart';
import 'bids.dart';
import 'commerce.dart';
import 'motion_preference_stub.dart'
    if (dart.library.js_interop) 'motion_preference_web.dart';
import 'preview_workspace.dart';
import 'paid_preview.dart';
import 'directory.dart';
import 'resources.dart';
import 'spatial_home.dart';
import 'spatial_surfaces.dart';
import 'workspace.dart';

const _aurora = 'aurora';
const _spatial = 'spatial';
const _mobileWidth = 768.0;
const _publicPreview = bool.fromEnvironment('PUBLIC_PREVIEW');
const _buyerOnboarding = 'onboarding-buyer';
const _operatorOnboarding = 'onboarding-operator';
const _retiredConcepts = {
  'desk',
  'atlas',
  'ledger',
  'market',
  'flow',
  'partners',
  'exchange',
  'studio',
  'board',
  'retro',
};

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
      theme: AuroraStyle.theme(),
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
        uri: configuration.isEmpty
            ? Uri(path: '/')
            : Uri(pathSegments: ['', ...configuration.split('/')]),
      );
}

class _Sections extends RouterDelegate<String>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<String> {
  String path = '';
  @override
  final navigatorKey = GlobalKey<NavigatorState>();
  @override
  String get currentConfiguration => path;
  void select(String next) {
    if (_retiredConcepts.contains(next.split('/').first)) {
      next = '';
    }
    if (next == path) return;
    path = next;
    notifyListeners();
  }

  @override
  Future<void> setNewRoutePath(String configuration) async =>
      select(configuration);
  @override
  Widget build(BuildContext context) {
    final rest = path.isEmpty ? <String>[] : path.split('/');
    final first = rest.firstOrNull;
    final prefix = first == _aurora || first == _spatial
        ? rest.removeAt(0)
        : '';
    final spatial =
        prefix == _spatial ||
        (prefix.isEmpty && MediaQuery.sizeOf(context).width < _mobileWidth);
    final role =
        _publicPreview &&
            rest.isNotEmpty &&
            {'buyer', 'operator'}.contains(rest.first)
        ? rest.removeAt(0)
        : '';
    final paid = role.isNotEmpty && rest.isNotEmpty && rest.first == 'pro';
    if (paid) rest.removeAt(0);
    final section = rest.isEmpty ? (paid ? 'paid' : 'landing') : rest.first;
    void go(List<String> next) => Router.navigate(
      context,
      () => select([if (prefix.isNotEmpty) prefix, ...next].join('/')),
    );
    return Navigator(
      key: navigatorKey,
      pages: [
        MaterialPage<void>(
          key: const ValueKey('workspace'),
          child: _SessionGate(
            section: section,
            previewRole: role,
            paid: paid,
            spatial: spatial,
            enterRole: (r) => go([r, paid ? 'pro' : 'home']),
            enterPaidRole: (r) => go([r, 'pro']),
            openWorkspace: (r, section) =>
                go(_publicPreview ? [r, section] : ['login']),
            togglePaid: () => go([role, paid ? 'home' : 'pro']),
            navigate: (s) => go([
              if (role.isNotEmpty && s != 'landing') role,
              if (paid && s != 'landing') 'pro',
              if (s != 'landing' && s != 'paid') s,
            ]),
          ),
        ),
      ],
      onDidRemovePage: (_) {},
    );
  }
}

class _SessionGate extends StatefulWidget {
  const _SessionGate({
    required this.section,
    required this.navigate,
    required this.enterRole,
    required this.previewRole,
    required this.paid,
    required this.spatial,
    required this.enterPaidRole,
    required this.openWorkspace,
    required this.togglePaid,
  });
  final String previewRole;
  final bool paid, spatial;
  final ValueChanged<String> enterPaidRole;
  final void Function(String, String) openWorkspace;
  final VoidCallback togglePaid;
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
      void switchRole() =>
          widget.navigate(buyer ? _operatorOnboarding : _buyerOnboarding);
      void start() => _publicPreview
          ? widget.enterRole(role)
          : widget.navigate(ws == null ? 'login' : 'home');
      final VoidCallback? tryPaid = _publicPreview
          ? () => widget.enterPaidRole(role)
          : null;
      return AuroraOnboarding(
        key: ValueKey(role),
        buyer: buyer,
        preview: _publicPreview,
        spatialLayout: widget.spatial,
        onHome: _goHome,
        onSwitch: switchRole,
        onStart: start,
        onPaid: tryPaid,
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
      Future<void> enterPaid() async {
        final role = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('유료 기능 체험'),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 2, 24, 12),
                child: Text('0원 · 예시 데이터로 구독 기능을 바로 이용합니다.'),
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
        if (role != null && mounted) widget.enterPaidRole(role);
      }

      void onboard(bool buyer) =>
          widget.navigate(buyer ? _buyerOnboarding : _operatorOnboarding);
      final paid = _publicPreview ? enterPaid : null;
      if (widget.spatial) {
        return SpatialEntry(
          onHome: _goHome,
          onboard: onboard,
          open: openFromLanding,
          onLegal: () => widget.navigate('legal'),
          preview: _publicPreview,
          onPaid: paid,
        );
      }
      return AuroraLanding(
        onHome: _goHome,
        onboard: onboard,
        open: openFromLanding,
        onLegal: () => widget.navigate('legal'),
        onPaid: paid,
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
    return _Shell(
      key: ValueKey(ws.orgId),
      workspace: ws,
      session: session,
      spatial: widget.spatial,
      onHome: _goHome,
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

class _Shell extends StatefulWidget {
  const _Shell({
    required this.workspace,
    required this.spatial,
    required this.onHome,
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
  final bool spatial;
  final CorporateSession session;
  final VoidCallback onHome;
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
  final _screenKey = GlobalKey();
  @override
  void didUpdateWidget(_Shell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section && scroll.hasClients) {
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
    final nav = <AuroraDestination>[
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
      _ when requested.startsWith('review:') => 'review',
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
      _ =>
        widget.spatial
            ? SpatialHome(workspace: ws, navigate: widget.navigate)
            : AuroraHome(workspace: ws, navigate: widget.navigate),
    };
    final wide = MediaQuery.sizeOf(context).width >= 920;
    final operations = <AuroraDestination>[
      if (!buyer)
        (id: 'specialty', name: '주력분야 검증', icon: Icons.verified_outlined),
      (id: 'billing', name: '업무 구독·건별 서비스', icon: Icons.receipt_long_outlined),
      if (!buyer)
        (id: 'promotionBilling', name: '홍보 구독', icon: Icons.campaign_outlined),
      (id: 'resources', name: '자료실·커뮤니티', icon: Icons.menu_book_outlined),
      (id: 'support', name: '고객지원·문의하기', icon: Icons.headset_mic_outlined),
    ];
    final account = <AuroraDestination>[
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
    final content = KeyedSubtree(key: _screenKey, child: screen);
    if (widget.spatial) {
      return SpatialWorkspace(
        workspace: ws,
        current: current,
        onHome: widget.onHome,
        navigate: widget.navigate,
        scroll: scroll,
        screen: content,
        primary: nav,
        operations: operations,
        account: account,
        companyMenu: settings,
        togglePaid: widget.togglePaid,
      );
    }
    return AuroraWorkspace(
      workspace: ws,
      current: current,
      onHome: widget.onHome,
      navigate: widget.navigate,
      scroll: scroll,
      screen: content,
      primary: nav,
      operations: operations,
      account: account,
      companyMenu: settings,
      togglePaid: widget.togglePaid,
    );
  }
}
