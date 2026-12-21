import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'company_summary/buyer_comparison.dart';
import 'company_summary/buyer_assistant.dart';
import 'company_summary/buyer_company_catalog.dart' show RevenueField;
import 'data/buyer_rfp_record.dart';
import 'data/buyer_showroom.dart';
import 'data/demo_repository.dart';
import 'data/firebase_repository.dart';
import 'data/models.dart';
import 'data/platform_admin.dart';
import 'data/repository.dart';
import 'data/vendor_bid_favorites.dart';
import 'data/vendor_bid_preparations_browser.dart';
import 'main.dart' show initializeRepository;
import 'ui/buyer_assistant_chat.dart';
import 'ui/buyer_compare_view.dart';
import 'ui/buyer_companies_view.dart';
import 'ui/buyer_contract_reviews.dart';
import 'ui/buyer_rfp_browser.dart';
import 'ui/buyer_rfp_view.dart';
import 'ui/buyer_showroom_view.dart';
import 'ui/company_views.dart' show CompareView, RfpEntry;
import 'ui/platform_admin_view.dart';
import 'ui/preferences.dart';
import 'ui/role_views.dart';
import 'ui/vendor_bids_view.dart';
import 'ui/vendor_company_deck_view.dart';
import 'ui/vendor_workspace_files.dart';
import 'ui/vendor_workspace_history.dart';
import 'ui/vendor_workspace_view.dart';
import 'ui/workspace_controller.dart';
import 'ui/workspace_access_view.dart';
import 'ui/workspace_community.dart';
import 'ui/workspace_design.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RoleWorkspaceApp());
}

const navy = Color(0xFF17365D);
const blue = Color(0xFF2563EB);
const mist = Color(0xFFF4F7FB);
const _rfpReviewBuild = bool.fromEnvironment('REFIT_RFP_REVIEW');
const _previewRoleEntry = bool.fromEnvironment('REFIT_PREVIEW_ROLE_ENTRY');
const _privateRfpLive = bool.fromEnvironment('REFIT_BUYER_RFP_LIVE');

enum WorkMenu {
  companies(CompanyRole.buyer, '기업정보 대시보드', Icons.business_outlined),
  compare(CompanyRole.buyer, '업체 비교', Icons.view_column_outlined),
  rfp(CompanyRole.buyer, 'RFP등록', Icons.assignment_outlined),
  showroom(CompanyRole.buyer, buyerShowroomLabel, Icons.storefront_outlined),
  consulting(CompanyRole.buyer, 'BPO Consulting', Icons.forum_outlined),
  buyerReviews(CompanyRole.buyer, '계약·후기', Icons.rate_review_outlined),
  buyerCommunity(CompanyRole.buyer, '커뮤니티', Icons.chat_bubble_outline),
  bids(CompanyRole.vendor, '입찰 공고', Icons.list_alt_outlined),
  inbox(CompanyRole.vendor, 'Workspace', Icons.inventory_2_outlined),
  history(CompanyRole.vendor, '입찰 이력', Icons.history_outlined),
  alerts(CompanyRole.vendor, '공고 알림', Icons.notifications_outlined),
  profile(CompanyRole.vendor, companyProfileLabel, Icons.badge_outlined),
  companyDeck(
    CompanyRole.vendor,
    vendorCompanyDeckLabel,
    Icons.slideshow_outlined,
  ),
  vendorCommunity(CompanyRole.vendor, '커뮤니티', Icons.chat_bubble_outline);

  const WorkMenu(this.role, this.label, this.icon);
  final CompanyRole role;
  final String label;
  final IconData icon;
  String get path => '/work/${role.name}/$name';
  static WorkMenu first(CompanyRole role) => switch (role) {
    CompanyRole.buyer => companies,
    CompanyRole.vendor => bids,
  };
}

CompanyRole? parseRole(String? role) =>
    CompanyRole.values.where((item) => item.name == role).firstOrNull;

class RoleWorkspaceApp extends StatefulWidget {
  const RoleWorkspaceApp({super.key, this.repository = initializeRepository});
  final Future<RifitRepository> Function() repository;

  @override
  State<RoleWorkspaceApp> createState() => _RoleWorkspaceAppState();
}

class _RoleWorkspaceAppState extends State<RoleWorkspaceApp> {
  WorkspaceController? _live;
  WorkspaceController? _sample;
  WorkspaceController? _inspection;
  String? _inspectionId;
  final _modelsChanged = ValueNotifier<int>(0);
  bool _unavailable = false;
  late final CompanyRole? _entryRole = _rfpReviewBuild && _previewRoleEntry
      ? parseRole(Uri.base.queryParameters['role'])
      : null;
  late final GoRouter _router = GoRouter(
    initialLocation: _entryRole == null
        ? '/login'
        : WorkMenu.first(_entryRole).path,
    redirect: (_, state) {
      final path = state.uri.path;
      if (const {
        '/admin',
        '/',
        '/login',
        '/signup',
        '/sample',
      }.contains(path)) {
        _clearInspection();
        return null;
      }
      final active = _inspectionId;
      if (active == null || state.uri.queryParameters['inspection'] == active) {
        return null;
      }
      return state.uri
          .replace(
            queryParameters: {
              ...state.uri.queryParameters,
              'inspection': active,
            },
          )
          .toString();
    },
    routes: [
      for (final path in [
        '/',
        '/login',
        '/signup',
        '/invite',
        '/register-company',
        '/sample',
        '/admin',
        '/work/:role/:menu',
        '/compare',
        comparisonRecommendationPath,
        buyerShowroomDetailPath,
        buyerRfpRegisterPath,
        buyerRfpDetailPath,
        buyerRfpDraftPath,
        '/rfp/matching',
        '/bids',
        vendorBidDetailPath,
        '/archive',
        '/archive/:id',
        '/plans',
        '/workspace',
      ])
        GoRoute(
          path: path,
          pageBuilder: (context, state) => NoTransitionPage<void>(
            key: state.pageKey,
            child: _screen(context, state),
          ),
        ),
    ],
    errorBuilder: _screen,
  );

  @override
  void initState() {
    super.initState();
    final role = _entryRole;
    if (role != null) {
      _sample = _newSample(role);
    } else if (!_rfpReviewBuild) {
      _connect();
    }
  }

  Future<void> _connect() async {
    try {
      final repository = await widget.repository();
      if (mounted) {
        _live = WorkspaceController(repository, prefetchBids: false);
        _modelsChanged.value++;
      }
    } catch (_) {
      if (mounted) {
        _unavailable = true;
        _modelsChanged.value++;
      }
    }
  }

  @override
  void dispose() {
    _router.dispose();
    _modelsChanged.dispose();
    _live?.dispose();
    _sample?.dispose();
    _inspection?.dispose();
    super.dispose();
  }

  void _clearInspection() {
    final previous = _inspection;
    _inspection = null;
    _inspectionId = null;
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  void _beginInspection(String id, CompanyRole role) {
    final live = _live;
    final repository = live?.repository;
    if (!mounted ||
        live?.account?.platformAdmin != true ||
        repository is! PlatformAdminRepository) {
      return;
    }
    final platform = repository as PlatformAdminRepository;
    _clearInspection();
    _inspectionId = id;
    _inspection = WorkspaceController(
      platform.forInspection(id),
      prefetchBids: false,
    );
    _router.go(
      Uri(
        path: WorkMenu.first(role).path,
        queryParameters: {'inspection': id},
      ).toString(),
    );
  }

  Widget _adminScreen(
    BuildContext context,
    GoRouterState state,
    Widget loading,
  ) {
    final live = _live;
    if (live == null) return _access(context, state, null);
    return ListenableBuilder(
      listenable: live,
      builder: (context, _) {
        if (live.loadingAccount) return loading;
        if (!live.signedIn) return _access(context, state, live);
        final repository = live.repository;
        if (live.account?.platformAdmin != true ||
            repository is! PlatformAdminRepository) {
          return _inspectionBlocked('활성 플랫폼 관리자 권한이 필요합니다.');
        }
        final platform = repository as PlatformAdminRepository;
        return Scaffold(
          appBar: _workspaceHeader(
            actions: [
              TextButton(
                onPressed: () => context.go('/login'),
                child: const Text('업무 공간으로'),
              ),
              TextButton(
                onPressed: () async {
                  if (await live.signOut() && mounted) _router.go('/login');
                },
                child: const Text('로그아웃'),
              ),
            ],
          ),
          body: SafeArea(
            child: PlatformAdminView(
              store: platform.platformAdmin,
              onInspection: _beginInspection,
            ),
          ),
        );
      },
    );
  }

  Widget _inspectionBlocked(String message) => Scaffold(
    appBar: _workspaceHeader(),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => _router.go('/login'),
              child: const Text('업무 공간으로'),
            ),
          ],
        ),
      ),
    ),
  );

  WorkspaceController _newSample(CompanyRole role) {
    final vendor = role == CompanyRole.vendor;
    final persistentPreview = vendor && _previewRoleEntry;
    return WorkspaceController(
      DemoRepository(
        role: role,
        vendorBidFavorites: persistentPreview
            ? VendorBidFavorites(
                read: readVendorBidFavorites,
                write: writeVendorBidFavorites,
              )
            : null,
        vendorBidPreparations: persistentPreview ? browserVendorBidPreparations() : null,
      ),
      prefetchBids: vendor,
    );
  }

  void _startSample(CompanyRole role, {Uri? origin}) {
    final previous = _sample;
    if (previous?.organization?.role != role) {
      _sample = _newSample(role);
      _modelsChanged.value++;
      if (previous != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
      }
    }
    final uri = origin ?? _router.routeInformationProvider.value.uri;
    final path = uri.path;
    final resumeBuyerEntry =
        role == CompanyRole.buyer &&
        (path == buyerRfpListPath ||
            path == buyerRfpRegisterPath ||
            path.startsWith('/rfp/records/') ||
            path == buyerShowroomPath ||
            path.startsWith('$buyerShowroomPath/'));
    final resumeVendorEntry =
        role == CompanyRole.vendor &&
        (path == WorkMenu.bids.path ||
            path == '/bids' ||
            path.startsWith('/bids/') ||
            path == WorkMenu.alerts.path ||
            path == vendorProgressPath ||
            path == vendorHistoryPath ||
            path == '/archive' ||
            path.startsWith('/archive/'));
    _router.go(
      resumeBuyerEntry || resumeVendorEntry
          ? uri.toString()
          : WorkMenu.first(role).path,
    );
  }

  Future<void> _leave() async {
    final sample = _sample;
    if (sample != null) {
      await sample.signOut();
      if (!mounted) return;
      _sample = null;
      _modelsChanged.value++;
      WidgetsBinding.instance.addPostFrameCallback((_) => sample.dispose());
    } else if (await _live?.signOut() != true || !mounted) {
      return;
    }
    _router.go('/login');
  }

  Future<void> _signIn(WorkspaceController model) async {
    final sample = _sample;
    if (sample != null) {
      _sample = null;
      _modelsChanged.value++;
      WidgetsBinding.instance.addPostFrameCallback((_) => sample.dispose());
    }
    await model.signIn();
  }

  Widget _screen(BuildContext context, GoRouterState state) =>
      ValueListenableBuilder<int>(
        valueListenable: _modelsChanged,
        builder: (context, _, _) => _authorizedScreen(context, state),
      );

  Widget _authorizedScreen(BuildContext context, GoRouterState state) {
    final checkingAccess = Scaffold(
      appBar: _workspaceHeader(),
      body: const Center(
        child: CircularProgressIndicator(semanticsLabel: '회사 권한 확인 중'),
      ),
    );
    final routePath = state.uri.path;
    if (routePath == '/admin') {
      return _adminScreen(context, state, checkingAccess);
    }
    final inspection = state.uri.queryParameters['inspection'];
    if (inspection != null &&
        (_inspection == null || _inspectionId != inspection)) {
      return _inspectionBlocked('이 점검 세션은 종료되었습니다. 관리자 콘솔에서 다시 시작하세요.');
    }
    const accessRoutes = {
      '/',
      '/login',
      '/signup',
      '/invite',
      '/register-company',
      '/sample',
    };
    final model = inspection != null
        ? _inspection
        : accessRoutes.contains(routePath)
        ? _live
        : _sample ?? _live;
    if (routePath == '/sample') return _access(context, state, null);
    final invite = accessRoutes.contains(routePath)
        ? state.uri.queryParameters['invite']
        : null;
    final menu = switch (routePath) {
      '/compare' || comparisonRecommendationPath => WorkMenu.compare,
      _ when state.pathParameters['promotionId'] != null => WorkMenu.showroom,
      buyerRfpRegisterPath || '/rfp/matching' => WorkMenu.rfp,
      _ when state.pathParameters['rfpId'] != null => WorkMenu.rfp,
      '/bids' => WorkMenu.bids,
      _ when state.pathParameters['bidId'] != null => WorkMenu.bids,
      '/archive' => WorkMenu.inbox,
      _ when state.pathParameters['id'] != null =>
        state.uri.queryParameters['from'] == 'history'
            ? WorkMenu.history
            : WorkMenu.inbox,
      '/plans' => WorkMenu.alerts,
      '/workspace' => WorkMenu.profile,
      _ =>
        WorkMenu.values
            .where((item) => item.name == state.pathParameters['menu'])
            .firstOrNull,
    };
    final requested = parseRole(state.pathParameters['role']) ?? menu?.role;
    if (model == null) return _access(context, state, null);
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final org = model.organization;
        if (model.loadingAccount) return checkingAccess;
        if (inspection != null &&
            (!model.signedIn || org == null || model.accountLoadFailed)) {
          return _inspectionBlocked('현재 점검 기업에 접근할 수 없습니다.');
        }
        if (model.signedIn && invite != null && routePath != '/invite') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted && model.signedIn) {
              context.replace(accessPath('/invite', invite));
            }
          });
          return checkingAccess;
        }
        if (!model.signedIn || org == null || routePath == '/invite') {
          return _access(context, state, model);
        }
        final fallback = WorkMenu.first(org.role);
        final matches =
            (requested == null || requested == org.role) &&
            (menu == null || menu.role == org.role);
        final chosen = matches ? menu ?? fallback : fallback;
        final notice = matches
            ? (state.extra is String ? state.extra as String : null)
            : '이 계정에 부여된 ${org.role.title} 권한으로 이동했습니다.';
        if (!matches || menu == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted &&
                model.signedIn &&
                model.organization?.role == org.role) {
              context.replace(chosen.path, extra: notice);
            }
          });
          return checkingAccess;
        }
        if (org.role == CompanyRole.vendor &&
            (chosen == WorkMenu.inbox || chosen == WorkMenu.alerts)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted &&
                model.organization?.role == CompanyRole.vendor) {
              model.ensureBids();
            }
          });
        }
        // Only construct a role-specific child after the organization has been resolved.
        return _WorkShell(
          model: model,
          organization: org,
          selected: chosen,
          comparisonRecommendation: routePath == comparisonRecommendationPath,
          notice: notice,
          inspection: inspection != null,
          onAdmin: inspection != null || model.account?.platformAdmin == true
              ? () => context.go('/admin')
              : null,
          onLeave: inspection == null ? _leave : () => context.go('/admin'),
          child: _view(model, chosen, state),
        );
      },
    );
  }

  Widget _view(WorkspaceController model, WorkMenu menu, GoRouterState state) =>
      switch (menu) {
        WorkMenu.companies => RoleCompanyDashboard(
          comparePath: WorkMenu.compare.path,
          location: state.uri,
        ),
        WorkMenu.compare => BuyerCompareView(
          key: ValueKey(state.uri.path),
          session: model.buyerComparison,
          favorites: model.buyerFavorites,
          recommendation: state.uri.path == comparisonRecommendationPath,
        ),
        WorkMenu.showroom => BuyerShowroomView(
          key: ValueKey(state.uri.path),
          location: state.uri,
          favorites: model.buyerFavorites,
          promotionId: state.pathParameters['promotionId'],
        ),
        WorkMenu.rfp =>
          state.uri.path == '/rfp/matching'
              ? CompareView(model: model, entry: RfpEntry.match)
              : BuyerRfpView(
                  key: ValueKey((model, state.uri.path)),
                  store: _buyerRfpStore(model),
                  demo: model.isDemo,
                  editing:
                      state.uri.path == buyerRfpRegisterPath ||
                      state.uri.path.endsWith('/edit'),
                  recordId: state.pathParameters['rfpId'],
                  justSaved: state.uri.queryParameters['saved'] == '1',
                  registeredId: state.uri.queryParameters['registered'],
                ),
        WorkMenu.consulting => RoleConsulting(model: model),
        WorkMenu.buyerReviews => BuyerContractReviews(demo: model.isDemo),
        WorkMenu.buyerCommunity || WorkMenu.vendorCommunity =>
          WorkspaceCommunity(
            key: ValueKey(model.organization!.role),
            organization: model.organization!,
          ),
        WorkMenu.inbox ||
        WorkMenu.history => switch (state.pathParameters['id']) {
          'new' => VendorNewPreparation(model: model, back: vendorProgressPath),
          final String id
              when menu == WorkMenu.history &&
                  state.uri.queryParameters['record'] == '1' =>
            VendorHistoryRecordView(
              key: ValueKey((model, model.organization!.id, id, 'submission')),
              model: model,
              id: id,
              fromList: state.extra == true,
            ),
          final String id => VendorArchiveWorkspace(
            key: ValueKey((model, model.organization!.id, id, menu)),
            model: model,
            id: id,
            history: menu == WorkMenu.history,
            fromList: state.extra == true,
          ),
          null =>
            menu == WorkMenu.history
                ? VendorHistoryView(
                    key: ValueKey((model, model.organization!.id, 'history')),
                    model: model,
                  )
                : VendorProgressView(
                    key: ValueKey((model, model.organization!.id, 'progress')),
                    model: model,
                  ),
        },
        WorkMenu.bids => switch (state.pathParameters['bidId']) {
          final String id => VendorBidDetailView(
            key: ValueKey((model, model.organization!.id, state.uri.path)),
            model: model,
            location: state.uri,
            noticeId: id,
            kind: readBidKind(state.pathParameters['bidKind']),
            fromBidList: state.extra == true,
          ),
          null => VendorBidsView(
            key: ValueKey((model, model.organization!.id)),
            model: model,
            location: state.uri,
          ),
        },
        WorkMenu.alerts => RoleAlerts(
          key: ValueKey((model, model.organization!.id)),
          model: model,
        ),
        WorkMenu.profile => RoleProfile(organization: model.organization!),
        WorkMenu.companyDeck => VendorCompanyDeckView(
          key: ValueKey((
            model,
            model.organization!.id,
            state.uri.queryParameters['document'],
          )),
          store: switch (model.repository) {
            final FirebaseRepository repository => repository.companyDecks,
            _ => null,
          },
          initialId: state.uri.queryParameters['document'],
        ),
      };

  BuyerRfpStore? _buyerRfpStore(WorkspaceController model) {
    if (model.isDemo) return openBuyerRfpReviewStore();
    final repository = model.repository;
    if (repository is FirebaseRepository &&
        (_privateRfpLive || repository.inspectionId != null)) {
      return repository.buyerRfps(model.organization!.id);
    }
    return null;
  }

  Widget _access(
    BuildContext context,
    GoRouterState state,
    WorkspaceController? model,
  ) {
    final invite = state.uri.queryParameters['invite'];
    return WorkspaceAccessView(
      key: ValueKey((state.uri.path, invite)),
      path: state.uri.path,
      invite: invite,
      appBar: _workspaceHeader(),
      model: model,
      preview: _rfpReviewBuild,
      unavailable: _unavailable,
      onHome: _openHome,
      onSignIn: model == null ? null : () => _signIn(model),
      onOpenSample: () => context.go('/sample', extra: state.uri),
      onSample: (role) => _startSample(
        role,
        origin: state.extra is Uri ? state.extra as Uri : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: '리핏 | 역할별 업무 공간',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      fontFamily: 'NotoSansKR',
      scaffoldBackgroundColor: mist,
      colorScheme: ColorScheme.fromSeed(
        seedColor: blue,
        primary: blue,
        surface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: navy,
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
      ),
    ),
    routerConfig: _router,
  );
}

Future<void> _openHome() async {
  await launchUrl(Uri.base.resolve('../'), webOnlyWindowName: '_self');
}

AppBar _workspaceHeader({
  bool compact = false,
  double logoInset = 0,
  List<Widget>? actions,
}) {
  final logo = TextButton(
    onPressed: _openHome,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      minimumSize: const Size(0, 48),
    ),
    child: Image.asset(
      'assets/brand/rifit-lockup.png',
      width: compact ? 74 : 100,
      semanticLabel: '리핏 홈',
    ),
  );
  return AppBar(
    automaticallyImplyLeading: false,
    centerTitle: false,
    title: Padding(padding: EdgeInsets.only(left: logoInset), child: logo),
    actions: actions,
  );
}

class _WorkShell extends StatefulWidget {
  const _WorkShell({
    required this.model,
    required this.organization,
    required this.selected,
    required this.comparisonRecommendation,
    required this.notice,
    required this.onLeave,
    required this.child,
    this.inspection = false,
    this.onAdmin,
  });
  final WorkspaceController model;
  final Organization organization;
  final WorkMenu selected;
  final bool comparisonRecommendation;
  final String? notice;
  final VoidCallback onLeave;
  final bool inspection;
  final VoidCallback? onAdmin;
  final Widget child;

  @override
  State<_WorkShell> createState() => _WorkShellState();
}

class _WorkShellState extends State<_WorkShell> {
  static const _navigationTopInset = 18.0;
  static const _navigationButtonSize = Size(44, 44);
  static const _buyerSidebarCorners = BorderRadius.horizontal(
    right: Radius.circular(14),
  );
  final _scaffold = GlobalKey<ScaffoldState>();
  final _launch = FocusNode();
  final _navigationOpen = FocusNode();
  final _navigationClose = FocusNode();
  bool _mobileNavigationOpen = false;

  @override
  void dispose() {
    _launch.dispose();
    _navigationOpen.dispose();
    _navigationClose.dispose();
    super.dispose();
  }

  AssistantMenus get _assistantMenus => {
    AssistantDestination.companies: (
      label: WorkMenu.companies.label,
      path: WorkMenu.companies.path,
      action: '기업정보 열기',
    ),
    AssistantDestination.comparison: (
      label: '업체 비교 → 직접선택',
      path: comparisonDirectPath,
      action: '직접선택 열기',
    ),
    AssistantDestination.recommendation: (
      label: '업체추천',
      path: comparisonRecommendationPath,
      action: '업체추천 열기',
    ),
    if (widget.model.buyerFavorites.available)
      AssistantDestination.favorites: (
        label: '업체 비교 → 직접선택',
        path: comparisonDirectPath,
        action: '찜한 기업 비교 열기',
      ),
    if (widget.model.isDemo ||
        (_privateRfpLive && widget.model.repository is FirebaseRepository)) ...{
      AssistantDestination.rfpRegistration: (
        label: WorkMenu.rfp.label,
        path: buyerRfpRegisterPath,
        action: 'RFP 등록 열기',
      ),
      AssistantDestination.rfpList: (
        label: WorkMenu.rfp.label,
        path: WorkMenu.rfp.path,
        action: '내 RFP 목록 열기',
      ),
    },
    AssistantDestination.showroom: (
      label: WorkMenu.showroom.label,
      path: WorkMenu.showroom.path,
      action: '홍보관 열기',
    ),
    AssistantDestination.consulting: (
      label: WorkMenu.consulting.label,
      path: WorkMenu.consulting.path,
      action: '컨설팅 열기',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 820;
    if (!narrow) _mobileNavigationOpen = false;
    final model = widget.model;
    final organization = widget.organization;
    final selected = widget.selected;
    final buyer = organization.role == CompanyRole.buyer;
    final buyerNavigationExpanded = model.buyerNavigationExpanded;
    final chatOpen = buyer && model.buyerAssistantOpen;
    final fullChat = width < 1320;
    void toggleNavigation(FocusNode nextFocus) {
      model.toggleBuyerNavigation();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) nextFocus.requestFocus();
      });
    }

    void closeChat() {
      model.setBuyerAssistantOpen(false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (narrow) _scaffold.currentState?.openDrawer();
        if (!narrow && !model.buyerNavigationExpanded) {
          _navigationOpen.requestFocus();
        } else {
          _launch.requestFocus();
        }
      });
    }

    final contentTheme = workspaceContentTheme(Theme.of(context));
    final tone = switch (selected) {
      WorkMenu.bids => WorkspaceTone.bids,
      WorkMenu.inbox => WorkspaceTone.progress,
      WorkMenu.history => WorkspaceTone.history,
      WorkMenu.companies => WorkspaceTone.companies,
      _ => WorkspaceTone.standard,
    };
    final messages = [
      if (widget.inspection) '관리자 점검 기업 · 고객 운영과 분리 · 공개 및 외부 발송 차단',
      ?widget.notice,
      ?model.error,
      ?model.notice,
    ];
    void navigate(BuildContext navContext, String path) {
      model.clearNotice();
      if (narrow) Scaffold.of(navContext).closeDrawer();
      context.go(path);
    }

    bool expanded(WorkMenu menu) => menu == WorkMenu.inbox
        ? model.vendorWorkspaceExpanded
        : model.buyerComparisonExpanded;
    final menuDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final navigationButtonStyle = IconButton.styleFrom(
      fixedSize: _navigationButtonSize,
      minimumSize: _navigationButtonSize,
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
    );

    final companyHeading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          organization.role.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          organization.name,
          style: const TextStyle(color: Color(0xFFD6E3F4)),
        ),
        const SizedBox(height: 5),
        Text(
          widget.inspection
              ? (organization.plan == 'paid' ? '관리자 점검 · 유료' : '관리자 점검 · 일반')
              : model.isDemo
              ? '샘플 체험 · 무료 플랜'
              : (organization.hasPremiumAlerts ? '유료 플랜' : '무료 플랜'),
          style: const TextStyle(color: Color(0xFFD6E3F4), fontSize: 13),
        ),
      ],
    );

    Widget navigationList(BuildContext navContext) => ListView(
      padding: EdgeInsets.fromLTRB(9, buyer ? 0 : 14, 9, 14),
      children: [
        if (!buyer)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
            child: companyHeading,
          ),
        for (final menu in WorkMenu.values.where(
          (menu) =>
              menu.role == organization.role &&
              menu != WorkMenu.history &&
              menu != WorkMenu.alerts &&
              (menu != WorkMenu.buyerReviews || model.isDemo),
        )) ...[
          ListTile(
            key: ValueKey('role-menu-${menu.name}'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
            selected:
                menu == selected &&
                menu != WorkMenu.compare &&
                menu != WorkMenu.inbox,
            leading: Icon(menu.icon, size: 20),
            title: Text(menu.label),
            trailing: menu == WorkMenu.inbox || menu == WorkMenu.compare
                ? AnimatedRotation(
                    turns: expanded(menu) ? .5 : 0,
                    duration: menuDuration,
                    curve: Curves.easeInOutCubic,
                    child: Icon(
                      Icons.expand_more,
                      semanticLabel: expanded(menu) ? '펼쳐짐' : '접힘',
                    ),
                  )
                : null,
            onTap: switch (menu) {
              WorkMenu.inbox => model.toggleVendorWorkspace,
              WorkMenu.compare => model.toggleBuyerComparison,
              _ => () => navigate(navContext, menu.path),
            },
          ),
          if (menu == WorkMenu.inbox || menu == WorkMenu.compare)
            TweenAnimationBuilder<double>(
              duration: menuDuration,
              curve: Curves.easeInOutCubic,
              tween: Tween(end: expanded(menu) ? 1.0 : 0.0),
              builder: (context, progress, child) => progress == 0
                  ? const SizedBox.shrink()
                  : ClipRect(
                      child: Align(
                        alignment: Alignment.topCenter,
                        heightFactor: progress,
                        child: Opacity(opacity: progress, child: child),
                      ),
                    ),
              child: ExcludeSemantics(
                excluding: !expanded(menu),
                child: ExcludeFocus(
                  excluding: !expanded(menu),
                  child: IgnorePointer(
                    ignoring: !expanded(menu),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 18),
                      child: Column(
                        children: [
                          for (final (label, path, active) in menu == WorkMenu.inbox
                              ? [
                                  ('RFP 진행 현황', vendorProgressPath, selected == WorkMenu.inbox),
                                  ('입찰 이력', vendorHistoryPath, selected == WorkMenu.history),
                                ]
                              : [
                                  (comparisonDirectLabel, comparisonDirectPath, selected == WorkMenu.compare && !widget.comparisonRecommendation),
                                  (comparisonRecommendationLabel, comparisonRecommendationPath, selected == WorkMenu.compare && widget.comparisonRecommendation),
                                ])
                            ListTile(
                              key: ValueKey(path),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                              selected: active,
                              minLeadingWidth: 20,
                              leading: const Icon(Icons.chevron_right, size: 16),
                              title: Text(label, style: const TextStyle(fontSize: 14)),
                              onTap: () => navigate(navContext, path),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
        const Divider(height: 24, color: Color(0xFF496682)),
        if (widget.onAdmin != null && !widget.inspection)
          ListTile(
            leading: const Icon(Icons.admin_panel_settings_outlined, size: 20),
            title: const Text('관리자 콘솔'),
            onTap: widget.onAdmin,
          ),
        if (!widget.inspection)
          ListTile(
            leading: const Icon(Icons.home_outlined, size: 20),
            title: const Text('온보딩으로'),
            onTap: _openHome,
          ),
        ListTile(
          leading: const Icon(Icons.logout, size: 20),
          title: Text(
            widget.inspection
                ? '관리자 콘솔로'
                : model.isDemo
                ? '샘플 체험 종료'
                : '로그아웃',
          ),
          onTap: model.busy
              ? null
              : () {
                  if (narrow) Scaffold.of(navContext).closeDrawer();
                  widget.onLeave();
                },
        ),
      ],
    );
    Widget navigation(BuildContext navContext) => !buyer
        ? navigationList(navContext)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(21, _navigationTopInset, 12, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: companyHeading),
                    IconButton(
                      key: const ValueKey('buyer-navigation-close'),
                      focusNode: narrow ? null : _navigationClose,
                      onPressed: narrow
                          ? () => Scaffold.of(navContext).closeDrawer()
                          : () => toggleNavigation(_navigationOpen),
                      style: navigationButtonStyle,
                      icon: const Icon(Icons.chevron_left, size: 19),
                      color: const Color(0xFFD1E1F7),
                      tooltip: '업무 메뉴 숨기기',
                    ),
                  ],
                ),
              ),
              Expanded(child: navigationList(navContext)),
              const Divider(height: 1, color: Color(0xFF496682)),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                child: Semantics(
                  selected: chatOpen,
                  child: FilledButton.icon(
                    key: const ValueKey('buyer-assistant-launch'),
                    focusNode: _launch,
                    style: FilledButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: const Color(0xFF28548B),
                      minimumSize: const Size(0, 46),
                      visualDensity: VisualDensity.standard,
                      tapTargetSize: MaterialTapTargetSize.padded,
                      alignment: Alignment.centerLeft,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: const Text('AI 도우미'),
                    onPressed: () {
                      if (chatOpen) {
                        closeChat();
                      } else {
                        if (narrow) Scaffold.of(navContext).closeDrawer();
                        model.setBuyerAssistantOpen(true);
                      }
                    },
                  ),
                ),
              ),
            ],
          );
    Widget sidebar() => Theme(
      data: contentTheme.copyWith(
        listTileTheme: const ListTileThemeData(
          textColor: Color(0xFFE5EEFB),
          iconColor: Color(0xFFD1E1F7),
          selectedColor: Colors.white,
          selectedTileColor: Color(0xFF2B5386),
        ),
        hoverColor: const Color(0xFF24466D),
        focusColor: const Color(0xFF426B9D),
      ),
      child: Material(
        color: workspaceNavy,
        child: Builder(builder: navigation),
      ),
    );
    final chat = !chatOpen
        ? null
        : ListenableBuilder(
            listenable: model.buyerComparison,
            builder: (_, _) => BuyerAssistantChat(
              key: ValueKey(model.buyerAssistant),
              session: model.buyerAssistant,
              comparison:
                  model.isDemo &&
                      selected == WorkMenu.compare &&
                      !widget.comparisonRecommendation
                  ? (
                      companies: model.buyerComparison.companies,
                      field:
                          model.buyerComparison.filter.field ??
                          RevenueField.logistics,
                    )
                  : null,
              menus: _assistantMenus,
              onClose: closeChat,
              onNavigate: (path) {
                if (fullChat) model.setBuyerAssistantOpen(false);
                context.go(path);
              },
            ),
          );
    final workspaceContent = Row(
      children: [
        if (!narrow)
          if (buyer)
            ClipRect(
              child: AnimatedAlign(
                key: const ValueKey('buyer-navigation-panel'),
                widthFactor: buyerNavigationExpanded ? 1 : 0,
                alignment: Alignment.centerRight,
                duration: menuDuration,
                curve: Curves.easeInOutCubic,
                child: SizedBox(
                  width: 244,
                  child: ClipRRect(
                    borderRadius: _buyerSidebarCorners,
                    child: ExcludeSemantics(
                      excluding: !buyerNavigationExpanded,
                      child: ExcludeFocus(
                        excluding: !buyerNavigationExpanded,
                        child: IgnorePointer(
                          ignoring: !buyerNavigationExpanded,
                          child: sidebar(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            SizedBox(width: 244, child: sidebar()),
        Expanded(
          child: WorkspaceDesign(
            tone: tone,
            child: Theme(
              data: contentTheme,
              child: Material(
                color: tone.background,
                child: Column(
                  children: [
                    for (final message in messages)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(9),
                        color: const Color(0xFFEAF1FF),
                        child: Text(message, textAlign: TextAlign.center),
                      ),
                    Expanded(child: widget.child),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!fullChat && chat != null)
          SizedBox(
            width: 380,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: workspaceLine)),
              ),
              child: chat,
            ),
          ),
      ],
    );
    final workspace = Scaffold(
      key: _scaffold,
      appBar: _workspaceHeader(
        compact: narrow,
        logoInset: narrow && buyer ? 28 : 0,
        actions: [
          if (widget.inspection)
            TextButton(onPressed: widget.onAdmin, child: const Text('관리자 콘솔로')),
          if (narrow && !buyer)
            Builder(
              builder: (context) => IconButton(
                onPressed: Scaffold.of(context).openDrawer,
                icon: const Icon(Icons.menu),
                tooltip: '업무 메뉴 열기',
              ),
            ),
          if (model.isDemo && !narrow)
            const Padding(
              padding: EdgeInsets.only(right: 18),
              child: Center(child: Text('샘플 체험')),
            ),
        ],
      ),
      drawer: narrow
          ? Drawer(
              backgroundColor: workspaceNavy,
              clipBehavior: buyer ? Clip.antiAlias : null,
              shape: buyer
                  ? const RoundedRectangleBorder(
                      borderRadius: _buyerSidebarCorners,
                    )
                  : null,
              child: SafeArea(child: sidebar()),
            )
          : null,
      onDrawerChanged: narrow && buyer
          ? (open) => setState(() => _mobileNavigationOpen = open)
          : null,
      body: SafeArea(child: workspaceContent),
    );
    final showNavigationButton = buyer &&
        (narrow ? !_mobileNavigationOpen : !buyerNavigationExpanded);
    final shell = Stack(
      fit: StackFit.expand,
      children: [
        workspace,
        if (showNavigationButton)
          SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                top: _navigationTopInset + (narrow ? 0 : kToolbarHeight),
              ),
              child: Align(
                alignment: Alignment.topLeft,
                child: Material(
                  type: MaterialType.transparency,
                  child: IconButton(
                    key: const ValueKey('buyer-navigation-open'),
                    focusNode: _navigationOpen,
                    onPressed: narrow
                        ? () => _scaffold.currentState?.openDrawer()
                        : () => toggleNavigation(_navigationClose),
                    tooltip: '업무 메뉴 열기',
                    style: navigationButtonStyle.copyWith(
                      alignment: Alignment.centerLeft,
                    ),
                    icon: Ink(
                      width: 28,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: workspaceNavy,
                        borderRadius: BorderRadius.horizontal(
                          right: Radius.circular(9),
                        ),
                      ),
                      child: const Icon(
                        Icons.chevron_right,
                        size: 19,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    if (!fullChat || chat == null) return shell;
    return Stack(
      children: [
        ExcludeSemantics(child: ExcludeFocus(child: shell)),
        Positioned.fill(
          child: ColoredBox(
            color: Colors.white,
            child: SafeArea(child: chat),
          ),
        ),
      ],
    );
  }
}
