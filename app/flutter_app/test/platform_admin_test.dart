import 'dart:math';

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
  testWidgets(
    'hosting without password activation keeps Google sign-in usable',
    (tester) async {
      final repo = _AdminAccount(granted: true, adminPasswordAvailable: false);
      await repo.signOut();
      await _open(tester, repo);
      await _tap(tester, find.text('관리자 콘솔'));
      expect(find.text('리핏 관리자 로그인'), findsOneWidget);

      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '로그인'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '비밀번호 재설정'))
            .onPressed,
        isNull,
      );
      await _tap(tester, find.text('Google로 관리자 로그인'));
      expect(find.text('운영 현황'), findsOneWidget);
    },
  );

  testWidgets(
    'admin tab signs in, resets and checks direct access after logout',
    (tester) async {
      final repo = _AdminAccount(granted: true);
      await repo.signOut();
      await _open(tester, repo, size: const Size(390, 844));
      final router = GoRouter.of(tester.element(find.text('일반 로그인')));

      expect(find.text('리핏에 로그인'), findsOneWidget);
      await _tap(tester, find.text('관리자 로그인'));
      expect(router.routeInformationProvider.value.uri.path, '/admin');
      expect(find.text('리핏 관리자 로그인'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, '관리자 아이디'),
        '0930',
      );
      await _tap(tester, find.text('비밀번호 재설정'));
      expect(find.widgetWithText(TextFormField, '비밀번호'), findsNothing);
      await _tap(tester, find.text('재설정 링크 요청'));
      expect(repo.resetAlias, '0930');
      expect(find.textContaining('재설정할 수 있는 계정이라면'), findsOneWidget);
      await _tap(tester, find.text('관리자 로그인으로 돌아가기'));

      final random = Random.secure();
      final ephemeral = List.generate(
        20,
        (_) => random.nextInt(36).toRadixString(36),
      ).join();
      await tester.enterText(
        find.widgetWithText(TextFormField, '비밀번호'),
        ephemeral,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(repo.signInAlias, '0930');
      expect(find.text('운영 현황'), findsOneWidget);
      expect(repo.requests, contains('platformAdminOverview'));

      await _tap(tester, find.text('로그아웃'));
      router.go('/admin');
      await tester.pumpAndSettle();
      expect(find.text('운영 현황'), findsNothing);
      expect(find.text('리핏 관리자 로그인'), findsOneWidget);

      await _tap(tester, find.text('일반 로그인'));
      expect(find.text('리핏에 로그인'), findsOneWidget);
      await _tap(tester, find.text('리핏 회원이 아니신가요? 회원가입'));
      expect(find.text('리핏 계정 만들기'), findsOneWidget);
      expect(find.text('필수 · 계정 정보 사용 확인'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a company administrator cannot open the platform console', (
    tester,
  ) async {
    final repo = _AdminAccount(granted: false, customer: true);
    await _open(tester, repo);
    await _tap(tester, find.text('내 업무 공간 열기'));
    expect(find.text('관리자 콘솔'), findsNothing);
    GoRouter.of(tester.element(find.byKey(const ValueKey('role-menu-inbox'))))
        .go('/admin');
    await tester.pumpAndSettle();
    expect(find.text(adminLoginError), findsOneWidget);
    expect(repo.requests, isEmpty);
  });

  testWidgets(
    'admin can choose buyer and paid vendor inspections and return safely',
    (tester) async {
      final repo = _AdminAccount(granted: true);
      await _open(tester, repo);
      await _tap(tester, find.text('내 업무 공간 열기'));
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
    await _tap(tester, find.text('내 업무 공간 열기'));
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
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

class _AdminAccount extends DemoRepository
    implements
        AdminCredentialsRepository,
        PlatformAdminRepository,
        WorkspaceAccountRepository {
  _AdminAccount({
    required this.granted,
    this.customer = false,
    this.adminPasswordAvailable = true,
  });
  @override
  final bool adminPasswordAvailable;
  bool granted;
  final bool customer;
  final requests = <String>[];
  String? signInAlias;
  String? resetAlias;

  @override
  Future<void> signInAsAdmin(String alias, String password) async {
    signInAlias = alias;
    await signIn();
  }

  @override
  Future<void> resetAdminPassword(String alias) async {
    resetAlias = alias;
  }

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
