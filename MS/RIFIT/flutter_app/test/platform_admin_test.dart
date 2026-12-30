import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/platform_admin.dart';
import 'package:rifit/data/repository.dart';
import 'package:rifit/data/workspace_account.dart';
import 'package:rifit/role_workspace.dart';

void main() {
  testWidgets('a company administrator cannot open the platform console', (
    tester,
  ) async {
    final repo = _AdminAccount(granted: false, customer: true);
    await _open(tester, repo);
    expect(find.text('관리자 콘솔'), findsNothing);
    GoRouter.of(tester.element(find.byKey(const ValueKey('role-menu-inbox'))))
        .go('/admin');
    await tester.pumpAndSettle();
    expect(find.text('활성 플랫폼 관리자 권한이 필요합니다.'), findsOneWidget);
    expect(repo.requests, isEmpty);
  });

  testWidgets(
    'admin can choose buyer and paid vendor inspections and return safely',
    (tester) async {
      final repo = _AdminAccount(granted: true);
      await _open(tester, repo);
      final router = GoRouter.of(tester.element(find.text('기업 소속 연결')));
      router.go('/admin');
      await tester.pumpAndSettle();
      expect(find.text('운영 현황'), findsOneWidget);
      await _tap(tester, find.text('사용기업 화면 확인'));
      expect(
        router.routeInformationProvider.value.uri.path,
        WorkMenu.companies.path,
      );
      expect(
        router.routeInformationProvider.value.uri.queryParameters['inspection'],
        'buyer-free',
      );
      expect(find.textContaining('관리자 점검 기업 · 고객 운영과 분리'), findsOneWidget);
      await _tap(tester, find.text('관리자 콘솔로').first);
      expect(router.routeInformationProvider.value.uri.path, '/admin');
      await _tap(tester, find.text('유료'));
      await _tap(tester, find.text('공급기업 화면 확인'));
      expect(
        router.routeInformationProvider.value.uri.path,
        WorkMenu.inbox.path,
      );
      expect(
        router.routeInformationProvider.value.uri.queryParameters['inspection'],
        'vendor-paid',
      );
      await _tap(tester, find.byKey(const ValueKey('role-menu-companyDeck')));
      expect(
        router.routeInformationProvider.value.uri.path,
        WorkMenu.companyDeck.path,
      );
      expect(
        router.routeInformationProvider.value.uri.queryParameters['inspection'],
        'vendor-paid',
      );
      await _tap(tester, find.text('관리자 콘솔로').first);
      router.go('${WorkMenu.companyDeck.path}?inspection=vendor-paid');
      await tester.pumpAndSettle();
      expect(find.textContaining('점검 세션은 종료되었습니다'), findsOneWidget);
      expect(find.text('AI 회사소개서 만들기'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a revoked account cannot reload console data', (tester) async {
    final repo = _AdminAccount(granted: true);
    await _open(tester, repo, size: const Size(390, 844));
    GoRouter.of(tester.element(find.text('기업 소속 연결'))).go('/admin');
    await tester.pumpAndSettle();
    expect(find.text('관리자 기능 점검'), findsOneWidget);
    repo.granted = false;
    final item = find.text('새로고침');
    await tester.scrollUntilVisible(item, 160);
    await _tap(tester, item);
    expect(find.text('활성 플랫폼 관리자 권한이 필요합니다.'), findsOneWidget);
    expect(find.text('공급기업 화면 확인'), findsNothing);
  });
}

Future<void> _open(
  WidgetTester tester,
  _AdminAccount repo, {
  Size size = const Size(1440, 900),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(RoleWorkspaceApp(repository: () async => repo));
  await tester.pumpAndSettle();
  await _tap(tester, find.text('내 업무 공간 열기'));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

class _AdminAccount extends DemoRepository
    implements PlatformAdminRepository, WorkspaceAccountRepository {
  _AdminAccount({required this.granted, this.customer = false});
  bool granted;
  final bool customer;
  final requests = <String>[];

  @override
  bool get isDemo => false;

  @override
  PlatformAdminStore get platformAdmin => PlatformAdminStore(_call);

  Future<Json> _call(String action, [Json data = const {}]) async {
    requests.add(action);
    if (!granted) {
      throw const WorkspaceException('활성 플랫폼 관리자 권한이 필요합니다.');
    }
    return switch (action) {
      'platformAdminOverview' => {
        'buyerCount': 0,
        'vendorCount': 0,
        'publicBids': 0,
        'privateApproved': 0,
        'companies': [],
        'next': null,
      },
      'startPlatformInspection' => {'id': '${data['role']}-${data['plan']}'},
      _ => throw StateError('Unexpected request: $action'),
    };
  }

  @override
  RifitRepository forInspection(String id) => DemoRepository(
    role: id.startsWith('buyer') ? CompanyRole.buyer : CompanyRole.vendor,
  );

  @override
  Future<WorkspaceAccount> readAccount({bool refreshEmail = false}) async =>
      WorkspaceAccount(
        emailVerified: true,
        platformAdmin: granted,
        workspaces: [
          if (customer)
            const AccountWorkspace(
              id: 'demo',
              name: '테스트 기업',
              role: CompanyRole.vendor,
              pending: false,
            ),
        ],
      );

  @override
  Future<void> selectAccountWorkspace(String id) async {}

  @override
  Future<WorkspaceInvite> inspectWorkspaceInvite(String code) async =>
      throw UnimplementedError();
}
