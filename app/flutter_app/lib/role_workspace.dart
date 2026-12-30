import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'company_summary/buyer_comparison.dart';
import 'company_summary/buyer_assistant.dart';
import 'company_summary/buyer_company_catalog.dart' show RevenueField;
import 'data/buyer_qa_examples.dart';
import 'data/buyer_rfp_record.dart';
import 'data/buyer_contract_reviews.dart';
import 'data/buyer_showroom.dart';
import 'data/demo_repository.dart';
import 'data/dart_company_profile.dart';
import 'data/entry_config.dart';
import 'data/firebase_repository.dart';
import 'data/models.dart';
import 'data/platform_admin.dart';
import 'data/trade_relations.dart';
import 'data/vendor_qa_preview.dart';
import 'data/public_workspace_repository.dart';
import 'data/repository.dart';
import 'data/workspace_preview_storage.dart';
import 'main.dart' show initializeRepository;
import 'ui/app.dart' show PageHeading, PageSurface;
import 'ui/buyer_assistant_chat.dart';
import 'ui/buyer_compare_view.dart';
import 'ui/buyer_companies_view.dart';
import 'ui/buyer_contract_reviews_view.dart';
import 'ui/buyer_qa_view.dart';
import 'ui/buyer_rfp_browser.dart';
import 'ui/buyer_rfp_view.dart';
import 'ui/buyer_showroom_view.dart';
import 'ui/buyer_workspace_style.dart';
import 'ui/company_views.dart' show CompareView, RfpEntry;
import 'ui/platform_admin_view.dart';
import 'ui/preferences.dart';
import 'ui/role_views.dart';
import 'ui/vendor_bids_view.dart';
import 'ui/vendor_company_deck_preview.dart';
import 'ui/vendor_company_deck_view.dart';
import 'ui/vendor_workspace_files.dart';
import 'ui/vendor_workspace_history.dart';
import 'ui/vendor_workspace_view.dart';
import 'ui/workspace_controller.dart';
import 'ui/workspace_access_view.dart';
import 'ui/workspace_design.dart';
import 'ui/workspace_reading.dart' show BuyerWorkspaceNews;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const RoleWorkspaceApp(
      workflowPreview: bool.fromEnvironment('REFIT_WORKFLOW_PREVIEW'),
      hostedWorkflow: bool.fromEnvironment('REFIT_HOSTED_WORKFLOW'),
    ),
  );
}

const navy = Color(0xFF17365D);
const blue = Color(0xFF2563EB);
const mist = Color(0xFFF4F7FB);
const _rfpReviewBuild = bool.fromEnvironment('REFIT_RFP_REVIEW');
const _workspaceAdminEnabled = bool.fromEnvironment(
  'RIFIT_WORKSPACE_ADMIN_ENABLED',
  defaultValue: true,
);
const _privateRfpLive = bool.fromEnvironment('REFIT_BUYER_RFP_LIVE');

bool _canReadBuyerQa(WorkspaceController model) {
  final repository = model.repository;
  return repository is FirebaseRepository &&
      repository.inspectionId == null &&
      model.signedIn &&
      model.account?.emailVerified == true &&
      model.organization?.role == CompanyRole.buyer;
}

enum WorkMenu {
  companies(CompanyRole.buyer, '기업정보 대시보드', Icons.business_outlined),
  compare(CompanyRole.buyer, '업체 비교', Icons.view_column_outlined),
  rfp(CompanyRole.buyer, 'RFP등록', Icons.assignment_outlined),
  showroom(CompanyRole.buyer, buyerShowroomLabel, Icons.storefront_outlined),
  consulting(CompanyRole.buyer, RoleConsulting.title, Icons.forum_outlined),
  contracts(
    CompanyRole.buyer,
    BuyerContractReviewsView.title,
    Icons.rate_review_outlined,
  ),
  buyerCommunity(CompanyRole.buyer, BuyerQaView.title, Icons.forum_outlined),
  news(CompanyRole.buyer, 'News', Icons.newspaper_outlined),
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
  vendorCommunity(CompanyRole.vendor, 'Community Q&A', Icons.forum_outlined);

  const WorkMenu(this.role, this.label, this.icon);
  final CompanyRole role;
  final String label;
  final IconData icon;
  String get path => '/work/${role.name}/$name';
  static WorkMenu first(CompanyRole role) => switch (role) {
    CompanyRole.buyer => companies,
    CompanyRole.vendor => inbox,
  };
}

CompanyRole? parseRole(String? role) =>
    CompanyRole.values.where((item) => item.name == role).firstOrNull;

CompanyRole? _onboardingWorkspaceRole(Uri location) {
  if (location.queryParameters['entry'] != 'onboarding') return null;
  return switch (location.path) {
    buyerRfpRegisterPath ||
    buyerRfpListPath ||
    comparisonDirectPath => CompanyRole.buyer,
    vendorProgressPath || vendorHistoryPath => CompanyRole.vendor,
    _ when location.path == WorkMenu.companies.path => CompanyRole.buyer,
    _ when location.path == WorkMenu.bids.path => CompanyRole.vendor,
    _ => null,
  };
}

class RoleWorkspaceApp extends StatefulWidget {
  const RoleWorkspaceApp({
    super.key,
    this.repository = initializeRepository,
    this.entryConfig = readEntryConfig,
    this.publishedRepository = PublicWorkspaceRepository.new,
    this.workflowPreview = false,
    this.hostedWorkflow = false,
  });
  final Future<RifitRepository> Function() repository;
  final Future<EntryConfig> Function() entryConfig;
  final bool workflowPreview;
  final bool hostedWorkflow;
  final PublicWorkspaceRepository Function({required CompanyRole role})
  publishedRepository;

  @override
  State<RoleWorkspaceApp> createState() => _RoleWorkspaceAppState();
}

class _RoleWorkspaceAppState extends State<RoleWorkspaceApp> {
  WorkspaceController? _live;
  WorkspaceController? _sample;
  WorkspaceController? _publicBidModel;
  static const _previewRoleKey = 'rifit-blue-workspace-preview-role';
  WorkspaceController? _inspection;
  String? _inspectionId;
  final _modelsChanged = ValueNotifier<int>(0);
  final _workspaceScroll = Expando<Map<String, PageStorageBucket>>();
  final _buyerSidebarPreference = Expando<Map<String, bool>>();
  bool _unavailable = false;
  EntryConfig _entryConfig = const EntryConfig();
  bool _entryConfigReady = false;
  bool get _workflowEnabled => widget.workflowPreview || widget.hostedWorkflow;
  late final GoRouter _router = GoRouter(
    initialLocation: '/login',
    redirect: (_, state) {
      final location = state.uri;
      final path = location.path;
      if (const {
            '/admin',
            '/signup',
            '/invite',
            '/register-company',
            workspaceAccountPath,
          }.contains(path) ||
          location.queryParameters.containsKey('invite') ||
          location.queryParameters['method'] == 'google') {
        _clearSample();
      }
      if (const {
        '/admin',
        '/',
        '/login',
        workspaceAccountPath,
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
        workspaceAccountPath,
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
    widget.entryConfig().then((config) {
      if (!mounted) return;
      _entryConfigReady = true;
      if (config.showSampleEntries || config.publicRolePreview) {
        _entryConfig = config;
        if (_workflowEnabled) {
          final uri = _router.routeInformationProvider.value.uri;
          if (!const {
                '/',
                '/login',
                '/signup',
                '/sample',
                '/invite',
                '/admin',
                '/register-company',
              }.contains(uri.path) &&
              !uri.queryParameters.containsKey('invite') &&
              uri.queryParameters['method'] != 'google') {
            try {
              final role = parseRole(readVendorSmsPreview(_previewRoleKey));
              if (role != null && _sample == null) {
                _sample = _sampleModel(
                  role,
                  publicData: config.publicSourceData,
                );
              }
            } catch (_) {
              // Browser restrictions can disable storage without affecting login.
            }
          }
        }
      }
      _modelsChanged.value++;
    });
    if (!_rfpReviewBuild && !widget.workflowPreview) _connect();
  }

  late final _repository = widget.repository();

  Future<void> _connect() async {
    try {
      final repository = await _repository;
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
    _publicBidModel?.dispose();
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
        final repository = live.repository;
        if (!live.signedIn ||
            live.isDemo ||
            live.accountLoadFailed ||
            live.account?.platformAdmin != true ||
            repository is! PlatformAdminRepository) {
          return _access(context, state, live);
        }
        final platform = repository as PlatformAdminRepository;
        final adminOnly = live.account?.adminSession == true;
        return Scaffold(
          appBar: _workspaceHeader(
            actions: [
              TextButton(
                onPressed: live.busy
                    ? null
                    : () async {
                        if (adminOnly && !await live.signOut()) return;
                        if (mounted) _router.go('/login');
                      },
                child: Text(adminOnly ? '일반 로그인으로' : '업무 공간으로'),
              ),
              TextButton(
                onPressed: live.busy ? null : () => live.signOut(),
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

  void _clearSample() {
    final previous = _sample;
    _sample = null;
    _rememberPreviewRole(null);
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  void _rememberPreviewRole(CompanyRole? role) {
    if (!_workflowEnabled) return;
    try {
      writeVendorSmsPreview(_previewRoleKey, role?.name ?? '');
    } catch (_) {
      // Preview sessions can still run when the browser disables local storage.
    }
  }

  bool _canChoosePublicRole(Uri location) =>
      _entryConfig.publicRolePreview &&
      _onboardingWorkspaceRole(location) != null &&
      !location.queryParameters.containsKey('invite') &&
      location.queryParameters['method'] != 'google';

  void _startSample(CompanyRole role, {Uri? origin, bool publicData = false}) {
    final previous = _sample;
    if (previous?.organization?.role != role ||
        previous?.isPublicPreview != publicData) {
      _sample = _sampleModel(role, publicData: publicData);
      _modelsChanged.value++;
      if (previous != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
      }
    }
    _rememberPreviewRole(role);
    final uri = origin ?? _router.routeInformationProvider.value.uri;
    if (publicData &&
        role == CompanyRole.vendor &&
        (_onboardingWorkspaceRole(uri) != role || uri.path == vendorBidsPath)) {
      _router.go(
        Uri(
          path: WorkMenu.bids.path,
          queryParameters: {
            'tab': 'private',
            if (uri.path == vendorBidsPath) ...uri.queryParameters,
            'view': 'public',
          }..remove('entry'),
        ).toString(),
      );
      return;
    }
    if (_onboardingWorkspaceRole(uri) == role) {
      _router.go(uri.toString());
      return;
    }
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
          : _workflowEnabled && role == CompanyRole.vendor
          ? WorkMenu.bids.path
          : WorkMenu.first(role).path,
    );
  }

  WorkspaceController _sampleModel(
    CompanyRole role, {
    required bool publicData,
  }) {
    final storage = _workflowEnabled ? WorkspacePreviewStorage(role) : null;
    return WorkspaceController(
      publicData
          ? (storage == null
                ? widget.publishedRepository(role: role)
                : PublicWorkspaceRepository(
                    role: role,
                    previewStorage: storage,
                  ))
          : DemoRepository(role: role, previewStorage: storage),
      prefetchBids: role == CompanyRole.vendor,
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
    _rememberPreviewRole(null);
    _router.go('/login');
  }

  Future<void> _signIn(
    WorkspaceController model, {
    CompanyRole? localRole,
  }) async {
    if (_sample != null) {
      _clearSample();
      _modelsChanged.value++;
    }
    if (localRole == null) {
      final entry = _router.routeInformationProvider.value.uri;
      if (_isLoginLanding(entry)) _router.go(workspaceAccountPath);
      await model.signIn();
    } else {
      final entry = _router.routeInformationProvider.value.uri;
      if (await model.signInAsLocalRole(localRole) &&
          mounted &&
          _router.routeInformationProvider.value.uri == entry) {
        _router.go(
          _onboardingWorkspaceRole(entry) == localRole
              ? entry.toString()
              : WorkMenu.first(localRole).path,
        );
      }
    }
  }

  bool _isLoginLanding(Uri location) =>
      (location.path == '/login' || location.path == '/') &&
      !location.queryParameters.containsKey('invite');

  bool _canChooseLocalRole(WorkspaceController? model, Uri location) =>
      model?.localRoleLoginAvailable == true &&
      _onboardingWorkspaceRole(location) != null &&
      !location.queryParameters.containsKey('invite') &&
      location.queryParameters['method'] != 'google';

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
      if (!_workspaceAdminEnabled) {
        return _inspectionBlocked('현재 작업본에서는 관리자 콘솔을 사용할 수 없습니다.');
      }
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
      workspaceAccountPath,
      '/signup',
      '/invite',
      '/register-company',
      '/sample',
    };
    final bidCatalogRoute =
        routePath == vendorBidsPath || state.pathParameters['bidId'] != null;
    final canShowPublicBids =
        _entryConfig.publicRolePreview &&
        _entryConfig.publicSourceData &&
        bidCatalogRoute &&
        state.uri.queryParameters['method'] != 'google' &&
        !state.uri.queryParameters.containsKey('invite');
    final explicitPublicBids =
        canShowPublicBids && state.uri.queryParameters['view'] == 'public';
    final requestsPublicSupplierPreview =
        (routePath == WorkMenu.companyDeck.path ||
            routePath == WorkMenu.vendorCommunity.path) &&
        state.uri.queryParameters['view'] == 'public' &&
        state.uri.queryParameters['method'] != 'google' &&
        !state.uri.queryParameters.containsKey('invite') &&
        !state.uri.queryParameters.containsKey('document') &&
        inspection == null;
    if (requestsPublicSupplierPreview && !_entryConfigReady)
      return checkingAccess;
    final publicSupplierPreview =
        requestsPublicSupplierPreview &&
        _entryConfig.publicRolePreview &&
        _entryConfig.publicSourceData;
    final model = inspection != null
        ? _inspection
        : explicitPublicBids || publicSupplierPreview
        ? (_sample?.isPublicPreview == true &&
                  _sample?.organization?.role != CompanyRole.buyer
              ? _sample
              : _publicBidModel ??= _sampleModel(
                  CompanyRole.vendor,
                  publicData: true,
                ))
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
        if (_isLoginLanding(state.uri)) return _access(context, state, model);
        final org = model.organization;
        if (model.loadingAccount) return checkingAccess;
        if (model.workspaceJustCreated &&
            (routePath == '/signup' || routePath == '/register-company')) {
          return _access(context, state, model);
        }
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
          if (canShowPublicBids && !_canChoosePublicRole(state.uri)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) return;
              context.replace(
                state.uri
                    .replace(
                      queryParameters: {
                        ...state.uri.queryParameters,
                        'view': 'public',
                      },
                    )
                    .toString(),
              );
            });
            return checkingAccess;
          }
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
        // Keep list positions across detail routes in the same organization.
        final buckets = _workspaceScroll[model] ??= {};
        final scrollStorage = buckets.putIfAbsent(
          org.id,
          PageStorageBucket.new,
        );
        final sidebarPreference = _buyerSidebarPreference[model] ??= {};
        return _WorkShell(
          scrollStorage: scrollStorage,
          buyerSidebarCollapsed: sidebarPreference[org.id] ?? false,
          onBuyerSidebarChanged: (collapsed) =>
              sidebarPreference[org.id] = collapsed,
          onMenuNavigate: (path) {
            if (identical(model, _publicBidModel) &&
                (path == vendorProgressPath || path == vendorHistoryPath)) {
              _startSample(
                CompanyRole.vendor,
                origin: Uri(
                  path: path,
                  queryParameters: {'entry': 'onboarding'},
                ),
                publicData: true,
              );
              return;
            }
            if (state.uri.path != Uri.parse(path).path) {
              buckets[org.id] = PageStorageBucket();
            }
            context.go(
              model.isPublicPreview &&
                      (path == WorkMenu.companyDeck.path ||
                          path == WorkMenu.vendorCommunity.path)
                  ? Uri(
                      path: path,
                      queryParameters: {'view': 'public'},
                    ).toString()
                  : path,
            );
          },
          model: model,
          organization: org,
          selected: chosen,
          comparisonRecommendation: routePath == comparisonRecommendationPath,
          notice: notice,
          inspection: inspection != null,
          onAdmin:
              _workspaceAdminEnabled &&
                  (inspection != null || model.account?.platformAdmin == true)
              ? () => context.go('/admin')
              : null,
          onLeave: inspection != null
              ? () => context.go('/admin')
              : identical(model, _publicBidModel)
              ? () => context.go('/login')
              : _leave,
          child: _view(model, chosen, state),
        );
      },
    );
  }

  Widget _view(
    WorkspaceController model,
    WorkMenu menu,
    GoRouterState state,
  ) => switch (menu) {
    WorkMenu.companies => FutureBuilder<List<DartCompanyProfile>>(
      key: ValueKey(model.organization?.id),
      future: model.dartCompanies,
      builder: (context, snapshot) => RoleCompanyDashboard(
        comparePath: WorkMenu.compare.path,
        location: state.uri,
        profiles: snapshot.data ?? const [],
        dartError: snapshot.hasError,
        dartLoading: snapshot.connectionState == ConnectionState.waiting,
        publicSourceData: model.isPublicPreview,
        includePreviewSamples: model.previewRepository != null,
        loadTradeRelations: switch (model.repository) {
          final TradeRelationsRepository repository =>
            repository.approvedTradeRelations,
          _ => null,
        },
      ),
    ),
    WorkMenu.compare => FutureBuilder<List<DartCompanyProfile>>(
      key: ValueKey(state.uri.path),
      future: model.dartCompanies,
      builder: (context, snapshot) => BuyerCompareView(
        session: model.buyerComparison,
        favorites: model.buyerFavorites,
        recommendation: state.uri.path == comparisonRecommendationPath,
        publicSourceData: model.isPublicPreview,
        includePreviewSamples: model.previewRepository != null,
        profiles: snapshot.data ?? const [],
        dartError: snapshot.hasError,
        dartAccess: model.repository is DartCompanyRepository
            ? model.repository as DartCompanyRepository
            : null,
      ),
    ),
    WorkMenu.showroom => BuyerShowroomView(
      key: ValueKey((model, model.organization?.id, state.uri.path)),
      favorites: model.buyerFavorites,
      promotionId: state.pathParameters['promotionId'],
      includeReviewVideos: model.isPublicPreview,
      store: switch (model.repository) {
        final FirebaseRepository repository => repository.showroom,
        _ => null,
      },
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
              highlightedRecordId: state.uri.queryParameters['registered'],
            ),
    WorkMenu.consulting => RoleConsulting(model: model),
    WorkMenu.contracts => BuyerContractReviewsView(
      key: ValueKey((model, model.organization?.id)),
      location: state.uri,
      buyerName: model.organization?.name ?? '사용기업',
      industry: model.organization?.industry,
      sample: model.previewRepository != null,
      store: switch ((
        model.previewRepository?.previewStorage,
        model.repository,
      )) {
        (final WorkspacePreviewStorage storage, _) =>
          PreviewContractReviewStore(
            storage,
            model.organization?.name ?? '사용기업',
          ),
        (_, final FirebaseRepository repository) => repository.contractReviews,
        _ => null,
      },
    ),
    WorkMenu.buyerCommunity => switch (model.repository) {
      final FirebaseRepository repository when _canReadBuyerQa(model) =>
        BuyerQaView(
          key: ValueKey((model, model.organization?.id)),
          store: repository.buyerQa,
          location: state.uri,
          contractReviewsPath: WorkMenu.contracts.path,
        ),
      _ when model.isPublicPreview => BuyerQaView(
        store: buyerQaExampleStore,
        location: state.uri,
        contractReviewsPath: WorkMenu.contracts.path,
        onSignIn: () =>
            _router.go('${WorkMenu.buyerCommunity.path}?method=google'),
      ),
      _ => const PageSurface(
        children: [
          PageHeading(BuyerQaView.title, '이메일과 사용기업 소속이 확인된 회원만 이용할 수 있습니다.'),
        ],
      ),
    },
    WorkMenu.news => const BuyerWorkspaceNews(),
    WorkMenu.vendorCommunity =>
      model.previewRepository?.previewStorage != null
          ? BuyerQaView.vendorPreview(
              key: ValueKey((model, model.organization?.id)),
              store: vendorQaPreviewStore,
              location: state.uri,
            )
          : const Center(child: Text('업무 커뮤니티는 체험용 미리보기에서 제공됩니다.')),
    WorkMenu.inbox || WorkMenu.history => switch (state.pathParameters['id']) {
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
                initialId: state.uri.queryParameters['selected'],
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
    WorkMenu.profile => RoleProfile(
      key: ValueKey((model, model.organization!.id)),
      organization: model.organization!,
      subscriptionLimitsApplied: model.subscriptionLimitsApplied,
      onPublisherSignIn:
          model.isPublicPreview &&
              const bool.fromEnvironment('REFIT_SHOWROOM_LIVE')
          ? () => _router.go('${WorkMenu.profile.path}?method=google')
          : null,
      showroom: switch (model.repository) {
        final FirebaseRepository repository => repository.showroom,
        _ => null,
      },
    ),
    WorkMenu.companyDeck when model.isPublicPreview => VendorCompanyDeckPreview(
      key: ValueKey((model, model.organization!.id)),
      onSignIn: () => _router.go('${WorkMenu.companyDeck.path}?method=google'),
    ),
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
      subscriptionLimitsApplied: model.subscriptionLimitsApplied,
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
    final localRolePreview = _canChooseLocalRole(model, state.uri);
    final rolePreview = localRolePreview || _canChoosePublicRole(state.uri)
        ? _onboardingWorkspaceRole(state.uri)
        : null;
    return WorkspaceAccessView(
      key: ValueKey((state.uri.path, invite)),
      path: state.uri.path,
      invite: invite,
      model: model,
      preview: _rfpReviewBuild,
      unavailable: _unavailable,
      onHome: _openHome,
      onSignIn: model == null ? null : () => _signIn(model),
      onContinueAccount: _isLoginLanding(state.uri)
          ? () => context.go(workspaceAccountPath)
          : null,
      onPublicRolePreview:
          _entryConfig.publicRolePreview &&
              (_isLoginLanding(state.uri) ||
                  state.uri.path == workspaceAccountPath)
          ? (role) => _startSample(
              role,
              origin: state.uri,
              publicData: _entryConfig.publicSourceData,
            )
          : null,
      onOpenRolePreview: rolePreview == null
          ? null
          : localRolePreview
          ? () => _signIn(model!, localRole: rolePreview)
          : () => _startSample(
              rolePreview,
              origin: state.uri,
              publicData: _entryConfig.publicSourceData,
            ),
      rolePreviewLabel: rolePreview == null
          ? null
          : localRolePreview
          ? '로컬 테스트 업무 공간 열기'
          : '공개 자료 둘러보기',
      showAdmin: _workspaceAdminEnabled,
      onOpenSample: _entryConfig.showSampleEntries
          ? () => context.go('/sample', extra: state.uri)
          : null,
      onSample: (role) => _startSample(
        role,
        origin: state.extra is Uri ? state.extra as Uri : state.uri,
        publicData:
            _entryConfig.publicSourceData && _canChoosePublicRole(state.uri),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: '리핏 | 역할별 업무 공간',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      fontFamily: 'Pretendard',
      fontFamilyFallback: const ['NotoSansKR'],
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

AppBar _workspaceHeader({bool compact = false, List<Widget>? actions}) =>
    AppBar(
      automaticallyImplyLeading: false,
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: workspaceLine)),
      centerTitle: false,
      title: TextButton(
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
      ),
      actions: actions,
    );

class _WorkShell extends StatefulWidget {
  const _WorkShell({
    required this.model,
    required this.organization,
    required this.selected,
    required this.comparisonRecommendation,
    required this.notice,
    required this.onLeave,
    required this.scrollStorage,
    required this.buyerSidebarCollapsed,
    required this.onBuyerSidebarChanged,
    required this.onMenuNavigate,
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
  final PageStorageBucket scrollStorage;
  final bool buyerSidebarCollapsed;
  final ValueChanged<bool> onBuyerSidebarChanged;
  final ValueChanged<String> onMenuNavigate;
  final bool inspection;
  final VoidCallback? onAdmin;
  final Widget child;

  @override
  State<_WorkShell> createState() => _WorkShellState();
}

class _WorkShellState extends State<_WorkShell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _launch = FocusNode();
  late bool _comparisonExpanded = widget.selected == WorkMenu.compare;
  bool _workspaceExpanded = true;
  late bool _buyerSidebarCollapsed = widget.buyerSidebarCollapsed;

  @override
  void didUpdateWidget(covariant _WorkShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.model != widget.model ||
        oldWidget.organization.id != widget.organization.id) {
      _buyerSidebarCollapsed = widget.buyerSidebarCollapsed;
    }
  }

  @override
  void dispose() {
    _launch.dispose();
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
    final model = widget.model;
    final organization = widget.organization;
    final selected = widget.selected;
    final buyer = organization.role == CompanyRole.buyer;
    final showAdminLink = widget.onAdmin != null && !widget.inspection;
    final showLeaveLink = !model.isPublicPreview || widget.inspection;
    final chatOpen = buyer && model.buyerAssistantOpen;
    final fullChat = width < 1320;
    void closeChat() {
      model.setBuyerAssistantOpen(false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (narrow) _scaffold.currentState?.openDrawer();
        _launch.requestFocus();
      });
    }

    final contentTheme = workspaceContentTheme(Theme.of(context));
    final tone = buyer
        ? WorkspaceTone.buyer
        : switch (selected) {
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
      widget.onMenuNavigate(path);
    }

    final leaveLabel = widget.inspection
        ? '관리자 콘솔로'
        : model.isDemo
        ? '샘플 체험 종료'
        : '로그아웃';
    final planLabel = widget.inspection
        ? (organization.plan == 'paid' ? '관리자 점검 · 유료' : '관리자 점검 · 일반')
        : model.isDemo
        ? (model.isPublicPreview ? '공개 자료 검수' : '샘플 체험 · 무료 플랜')
        : (organization.hasPremiumAlerts ? '유료 플랜' : '무료 플랜');

    Widget buyerNavigation(BuildContext navContext, {required bool expanded}) {
      final comparisonLinks =
          _comparisonExpanded || model.previewRepository == null;
      const accountColor = Color(0xFFC8BED3);
      const navLine = Color(0xFF42414D);
      Widget menuRow(WorkMenu menu) => BuyerNavItem(
        key: ValueKey('role-menu-${menu.name}'),
        label: menu.label,
        icon: menu.icon,
        expanded: expanded,
        active:
            menu == selected && (menu != WorkMenu.compare || !comparisonLinks),
        trailing: menu == WorkMenu.compare && model.previewRepository != null
            ? Icon(
                _comparisonExpanded ? Icons.expand_less : Icons.expand_more,
                size: 17,
                color: accountColor,
              )
            : null,
        onPressed: () {
          if (menu != WorkMenu.compare || model.previewRepository == null) {
            navigate(
              navContext,
              menu == WorkMenu.rfp ? buyerRfpRegisterPath : menu.path,
            );
            return;
          }
          setState(() => _comparisonExpanded = !_comparisonExpanded);
          if (_comparisonExpanded && selected != WorkMenu.compare) {
            navigate(navContext, menu.path);
          }
        },
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              expanded ? 19 : 4,
              8,
              expanded ? 10 : 4,
              4,
            ),
            child: Row(
              mainAxisAlignment: expanded
                  ? MainAxisAlignment.spaceBetween
                  : MainAxisAlignment.center,
              children: [
                if (expanded)
                  Expanded(
                    child: Text(
                      organization.role.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                IconButton(
                  key: const ValueKey('buyer-sidebar-toggle'),
                  tooltip: narrow
                      ? '업무 메뉴 닫기'
                      : _buyerSidebarCollapsed
                      ? '사이드바 펼치기'
                      : '사이드바 접기',
                  onPressed: narrow
                      ? () => Scaffold.of(navContext).closeDrawer()
                      : () {
                          setState(
                            () => _buyerSidebarCollapsed =
                                !_buyerSidebarCollapsed,
                          );
                          widget.onBuyerSidebarChanged(_buyerSidebarCollapsed);
                        },
                  icon: Icon(
                    narrow
                        ? Icons.close
                        : _buyerSidebarCollapsed
                        ? Icons.keyboard_double_arrow_right
                        : Icons.keyboard_double_arrow_left,
                    color: buyerLavender,
                    size: 21,
                  ),
                ),
              ],
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 0, 12, 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    organization.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: accountColor, fontSize: 13),
                  ),
                  if (model.subscriptionLimitsApplied)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        planLabel,
                        style: const TextStyle(
                          color: accountColor,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: ListView(
              key: const PageStorageKey('buyer-sidebar'),
              primary: false,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              children: [
                BuyerNavGroup('업체 탐색', expanded: expanded),
                menuRow(WorkMenu.companies),
                menuRow(WorkMenu.compare),
                AnimatedSize(
                  alignment: Alignment.topCenter,
                  duration: buyerTransition(navContext),
                  child: comparisonLinks
                      ? Column(
                          children: [
                            BuyerNavItem(
                              key: const ValueKey(comparisonDirectPath),
                              label: comparisonDirectLabel,
                              icon: Icons.fact_check_outlined,
                              expanded: expanded,
                              nested: true,
                              active:
                                  selected == WorkMenu.compare &&
                                  !widget.comparisonRecommendation,
                              onPressed: () =>
                                  navigate(navContext, comparisonDirectPath),
                            ),
                            BuyerNavItem(
                              key: const ValueKey(comparisonRecommendationPath),
                              label: comparisonRecommendationLabel,
                              icon: Icons.tune,
                              expanded: expanded,
                              nested: true,
                              active:
                                  selected == WorkMenu.compare &&
                                  widget.comparisonRecommendation,
                              onPressed: () => navigate(
                                navContext,
                                comparisonRecommendationPath,
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
                menuRow(WorkMenu.showroom),
                menuRow(WorkMenu.contracts),
                BuyerNavGroup('입찰 관리', expanded: expanded),
                menuRow(WorkMenu.rfp),
                menuRow(WorkMenu.consulting),
                BuyerNavGroup('정보·소통', expanded: expanded),
                menuRow(WorkMenu.news),
                if (_canReadBuyerQa(model) || model.isPublicPreview)
                  menuRow(WorkMenu.buyerCommunity),
                if (showAdminLink || showLeaveLink)
                  const Divider(height: 16, color: navLine),
                if (showAdminLink)
                  BuyerNavItem(
                    label: '관리자 콘솔',
                    icon: Icons.admin_panel_settings_outlined,
                    expanded: expanded,
                    onPressed: widget.onAdmin,
                  ),
                if (showLeaveLink)
                  BuyerNavItem(
                    label: leaveLabel,
                    icon: Icons.logout,
                    expanded: expanded,
                    onPressed: model.busy
                        ? null
                        : () {
                            if (narrow) Scaffold.of(navContext).closeDrawer();
                            widget.onLeave();
                          },
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: navLine),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: BuyerNavItem(
              key: const ValueKey('buyer-assistant-launch'),
              focusNode: _launch,
              label: 'AI 도우미',
              icon: Icons.auto_awesome,
              expanded: expanded,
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
        ],
      );
    }

    Widget navigationList(BuildContext navContext) => ListView(
      primary: false,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 9),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                organization.role.title,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                organization.name,
                style: const TextStyle(color: Color(0xFFD6E3F4)),
              ),
              if (model.subscriptionLimitsApplied) ...[
                const SizedBox(height: 5),
                Text(
                  planLabel,
                  style: const TextStyle(
                    color: Color(0xFFD6E3F4),
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
        for (final menu in WorkMenu.values.where(
          (menu) =>
              menu.role == organization.role &&
              menu != WorkMenu.history &&
              menu != WorkMenu.alerts &&
              menu != WorkMenu.profile &&
              (menu != WorkMenu.vendorCommunity ||
                  model.previewRepository != null),
        )) ...[
          ListTile(
            key: ValueKey('role-menu-${menu.name}'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
            selected: menu == selected && menu != WorkMenu.inbox,
            leading: Icon(menu.icon, size: 20),
            title: Text(
              menu == WorkMenu.companyDeck ? 'AI Company Deck' : menu.label,
            ),
            trailing: model.previewRepository == null
                ? null
                : switch (menu) {
                    WorkMenu.inbox => Icon(
                      _workspaceExpanded
                          ? Icons.expand_less
                          : Icons.expand_more,
                    ),
                    _ => null,
                  },
            onTap: () {
              if (model.previewRepository != null && menu == WorkMenu.inbox) {
                setState(() => _workspaceExpanded = !_workspaceExpanded);
              } else {
                navigate(navContext, menu.path);
              }
            },
          ),
          if (menu == WorkMenu.inbox)
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              alignment: Alignment.topCenter,
              child: _workspaceExpanded || model.previewRepository == null
                  ? Column(
                      children: [
                        for (final (label, path, active) in [
                          (
                            'Active RFPs',
                            vendorProgressPath,
                            selected == WorkMenu.inbox,
                          ),
                          (
                            'Bid History',
                            vendorHistoryPath,
                            selected == WorkMenu.history,
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(left: 18),
                            child: ListTile(
                              key: ValueKey(path),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                              selected: active,
                              minLeadingWidth: 20,
                              leading: const Icon(
                                Icons.chevron_right,
                                size: 16,
                              ),
                              title: Text(
                                label,
                                style: const TextStyle(fontSize: 14),
                              ),
                              onTap: () => navigate(navContext, path),
                            ),
                          ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
        ],
        if (showAdminLink || showLeaveLink)
          const Divider(height: 24, color: Color(0xFF496682)),
        if (showAdminLink)
          ListTile(
            leading: const Icon(Icons.admin_panel_settings_outlined, size: 20),
            title: const Text('관리자 콘솔'),
            onTap: widget.onAdmin,
          ),
        if (showLeaveLink)
          ListTile(
            leading: const Icon(Icons.logout, size: 20),
            title: Text(leaveLabel),
            onTap: model.busy
                ? null
                : () {
                    if (narrow) Scaffold.of(navContext).closeDrawer();
                    widget.onLeave();
                  },
          ),
      ],
    );
    Widget sidebar() => buyer
        ? Theme(
            data: contentTheme,
            child: Material(
              color: buyerSidebarColor,
              child: LayoutBuilder(
                builder: (navContext, size) => buyerNavigation(
                  navContext,
                  expanded: narrow || size.maxWidth >= 204,
                ),
              ),
            ),
          )
        : Theme(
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
              child: Builder(builder: navigationList),
            ),
          );
    final chat = !chatOpen
        ? null
        : ListenableBuilder(
            listenable: model.buyerComparison,
            builder: (_, _) => BuyerAssistantChat(
              key: ValueKey(model.buyerAssistant),
              session: model.buyerAssistant,
              modal: fullChat,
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
                widget.onMenuNavigate(path);
              },
            ),
          );
    final workspace = Scaffold(
      key: _scaffold,
      appBar: _workspaceHeader(
        compact: narrow,
        actions: [
          if (widget.inspection)
            TextButton(onPressed: widget.onAdmin, child: const Text('관리자 콘솔로')),
          if (narrow)
            Builder(
              builder: (context) => IconButton(
                onPressed: Scaffold.of(context).openDrawer,
                icon: const Icon(Icons.menu),
                tooltip: '업무 메뉴 열기',
              ),
            ),
          if (model.isDemo && !narrow)
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.visibility_outlined,
                      size: 17,
                      color: workspaceMuted,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      model.isPublicPreview ? '공개 자료 검수' : '샘플 체험',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: workspaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      drawer: narrow
          ? Drawer(
              backgroundColor: buyer ? buyerSidebarColor : workspaceNavy,
              child: SafeArea(child: sidebar()),
            )
          : null,
      body: SafeArea(
        child: Row(
          children: [
            if (!narrow)
              if (buyer)
                AnimatedContainer(
                  duration: buyerTransition(context),
                  curve: Curves.easeOutCubic,
                  width: _buyerSidebarCollapsed ? 60 : 244,
                  child: sidebar(),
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
                        Expanded(
                          child: PageStorage(
                            key: ObjectKey(widget.scrollStorage),
                            bucket: widget.scrollStorage,
                            child: widget.child,
                          ),
                        ),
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
        ),
      ),
    );
    final modalChat = fullChat && chat != null;
    return Stack(
      children: [
        ExcludeSemantics(
          excluding: modalChat,
          child: ExcludeFocus(
            excluding: modalChat,
            child: IgnorePointer(ignoring: modalChat, child: workspace),
          ),
        ),
        if (modalChat)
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
