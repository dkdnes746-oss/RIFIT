import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/workspace_account.dart';
import 'package:rifit/role_workspace.dart';

const buyer = AccountWorkspace(
  id: 'qa-buyer',
  name: '테스트 리핏',
  role: CompanyRole.buyer,
  pending: false,
);
const vendor = AccountWorkspace(
  id: 'qa-vendor',
  name: '테스트 리핏',
  role: CompanyRole.vendor,
  pending: false,
);
const pending = AccountWorkspace(
  id: 'qa-pending',
  name: '승인 전 기업',
  role: CompanyRole.vendor,
  pending: true,
);

void main() {
  testWidgets('hosted workflow keeps the existing Google sign-in path', (
    tester,
  ) async {
    final repo = _AccountReview(workspaces: [buyer], passwordEnabled: false);
    await repo.signOut();
    await tester.pumpWidget(
      RoleWorkspaceApp(
        hostedWorkflow: true,
        repository: () async => repo,
        entryConfig: () async => const EntryConfig(publicRolePreview: true),
      ),
    );
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.text('리핏에 로그인')));
    expect(find.text('사용기업 로그인'), findsNothing);
    expect(find.text('공급기업 로그인'), findsNothing);
    expect(find.text('사용기업 미리보기'), findsOneWidget);
    expect(find.text('공급기업 미리보기'), findsOneWidget);
    expect(find.text('비밀번호'), findsNothing);
    expect(find.text('비밀번호 찾기'), findsNothing);
    await _tap(tester, '로그인');
    expect(repo.selected, buyer);
    expect(
      router.routeInformationProvider.value.uri.path,
      WorkMenu.companies.path,
    );
    expect(find.text('계약·후기'), findsNothing);
  });

  testWidgets(
    'an existing account can see login and explore both menus separately',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _AccountReview(workspaces: [buyer], passwordEnabled: false);
      await repo.signIn();
      await tester.pumpWidget(
        RoleWorkspaceApp(
          hostedWorkflow: true,
          repository: () async => repo,
          entryConfig: () async => const EntryConfig(publicRolePreview: true),
        ),
      );
      await tester.pumpAndSettle();

      final heading = find.text('리핏에 로그인');
      final router = GoRouter.of(tester.element(heading));
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(find.text('내 업무 공간 열기'), findsOneWidget);

      await _tap(tester, '공급기업 미리보기');
      expect(find.byKey(const ValueKey('role-menu-inbox')), findsOneWidget);
      expect(find.byKey(const ValueKey('role-menu-companies')), findsNothing);
      expect(repo.selected, buyer);

      router.go('/login');
      await tester.pumpAndSettle();
      expect(heading, findsOneWidget);
      await _tap(tester, '사용기업 미리보기');
      expect(find.byKey(const ValueKey('role-menu-companies')), findsOneWidget);
      expect(find.byKey(const ValueKey('role-menu-inbox')), findsNothing);

      router.go('/login');
      await tester.pumpAndSettle();
      await _tap(tester, '내 업무 공간 열기');
      expect(
        router.routeInformationProvider.value.uri.path,
        WorkMenu.companies.path,
      );
      expect(repo.selected, buyer);
      router.go(WorkMenu.history.path);
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        WorkMenu.companies.path,
      );
      expect(find.byKey(const ValueKey('role-menu-inbox')), findsNothing);
    },
  );

  testWidgets('multi-workspace selection lists roles after login', (
    tester,
  ) async {
    final repo = _AccountReview(workspaces: [buyer, vendor, pending]);
    final router = await _open(tester, repo, const Size(1440, 900));
    router.go(WorkMenu.rfp.path);
    await tester.pumpAndSettle();
    await _tap(tester, 'Google 계정으로 계속');
    expect(find.text('업무 공간 선택'), findsOneWidget);
    expect(find.text('테스트 리핏 · 사용기업'), findsOneWidget);
    expect(find.text('테스트 리핏 · 공급기업'), findsOneWidget);
    expect(find.textContaining('승인 대기'), findsOneWidget);
    expect(repo.selected, isNull);
    await _tap(tester, '테스트 리핏 · 공급기업');
    expect(router.routeInformationProvider.value.uri.path, WorkMenu.inbox.path);
    expect(repo.selected, vendor);
    expect(find.byKey(const ValueKey('role-menu-rfp')), findsNothing);
  });

  for (final (company, home) in [
    (buyer, WorkMenu.companies.path),
    (vendor, WorkMenu.inbox.path),
  ]) {
    testWidgets('email login opens ${company.role.name} based on the account', (
      tester,
    ) async {
      final repo = _AccountReview(workspaces: [company]);
      final router = await _open(tester, repo, const Size(1440, 900));
      await _enter(tester, '이메일', 'member@example.test');
      await _enter(tester, '비밀번호', 'incorrect-qa');
      await _tap(tester, '로그인');
      expect(find.text('이메일 또는 비밀번호를 확인해 주세요.'), findsOneWidget);
      await _tap(tester, '비밀번호 찾기');
      await _tap(tester, '재설정 메일 보내기');
      expect(repo.resetEmail, 'member@example.test');
      await _tap(tester, '닫기');
      await _enter(tester, '비밀번호', 'synthetic-qa');
      await tester.tap(find.byTooltip('비밀번호 표시'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
        isFalse,
      );
      await _tap(tester, '로그인');
      expect(repo.selected, company);
      expect(router.routeInformationProvider.value.uri.path, home);
    });

    testWidgets(
      '360px signup verifies email before registering ${company.role.name}',
      (tester) async {
        final repo = _AccountReview(emailVerified: false);
        final router = await _open(tester, repo, const Size(360, 780));
        await _tap(tester, '리핏 회원이 아니신가요? 회원가입');
        expect(router.routeInformationProvider.value.uri.path, '/signup');
        await _enter(tester, '이름', '검수 사용자');
        await _enter(tester, '이메일', 'member@example.test');
        await _enter(tester, '비밀번호', 'synthetic-qa');
        await _enter(tester, '비밀번호 확인', 'different-qa');
        await _tap(tester, '필수 · 계정 정보 사용 확인');
        await _tap(tester, '회원가입');
        expect(find.text('비밀번호가 일치하지 않습니다.'), findsOneWidget);
        await _enter(tester, '비밀번호 확인', 'synthetic-qa');
        await _tap(tester, '회원가입');
        expect(find.text('이메일 확인'), findsOneWidget);
        expect(repo.registrations, 0);
        await _tap(tester, '인증 메일 다시 보내기');
        expect(repo.verificationRequests, 1);
        repo.emailVerified = true;
        await _tap(tester, '이메일 상태 다시 확인');
        expect(find.text('기업 유형 선택'), findsOneWidget);
        await _tap(tester, company.role.name == 'buyer' ? '사용기업' : '공급기업');
        await _tap(tester, '다음');
        expect(find.text('기업 정보 입력'), findsOneWidget);
        await _tap(tester, '기업 등록');
        expect(find.text('회사명을 두 글자 이상 입력하세요.'), findsOneWidget);
        await _enter(tester, '회사명', 'QA Sample');
        await _tap(tester, '기업 등록');
        expect(repo.registrations, 1);
        expect(find.text('가입 완료'), findsOneWidget);
        await _tap(tester, '업무 공간 열기');
        expect(router.routeInformationProvider.value.uri.path, home);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'invite link survives signup/login and requires explicit acceptance',
    (tester) async {
      final repo = _AccountReview();
      final router = await _open(tester, repo, const Size(390, 844));
      router.go('/invite?invite=VALID');
      await tester.pumpAndSettle();
      await _tap(tester, '리핏 회원이 아니신가요? 회원가입');
      expect(
        router.routeInformationProvider.value.uri.queryParameters['invite'],
        'VALID',
      );
      await _tap(tester, '이미 계정이 있으신가요? 로그인');
      await _tap(tester, 'Google 계정으로 계속');
      expect(router.routeInformationProvider.value.uri.path, '/invite');
      expect(find.text('VALID'), findsOneWidget);
      expect(repo.acceptances, 0);
      await _tap(tester, '초대 확인');
      expect(find.textContaining('테스트 리핏 · 공급기업'), findsOneWidget);
      expect(repo.acceptances, 0);
      await _tap(tester, '초대 수락');
      expect(repo.acceptances, 1);
      expect(find.text('가입 완료'), findsOneWidget);
      await _tap(tester, '업무 공간 열기');
      expect(
        router.routeInformationProvider.value.uri.path,
        WorkMenu.inbox.path,
      );
      router.go('/invite?invite=VALID');
      await tester.pumpAndSettle();
      await _tap(tester, '초대 확인');
      expect(find.text('이미 사용된 초대입니다.'), findsOneWidget);
      expect(find.text('초대 수락'), findsNothing);
    },
  );

  testWidgets('expired invite and approval pending do not grant access', (
    tester,
  ) async {
    final repo = _AccountReview(workspaces: [pending]);
    final router = await _open(tester, repo, const Size(390, 844));
    router.go('/invite?invite=EXPIRED');
    await tester.pumpAndSettle();
    await _tap(tester, 'Google 계정으로 계속');
    await _tap(tester, '초대 확인');
    expect(find.text('만료된 초대입니다.'), findsOneWidget);
    expect(find.text('초대 수락'), findsNothing);
    await _tap(tester, '계정 화면으로 돌아가기');
    expect(find.text('기업 소속 승인 대기'), findsOneWidget);
    router.go(WorkMenu.inbox.path);
    await tester.pumpAndSettle();
    expect(find.text('기업 소속 승인 대기'), findsOneWidget);
    expect(repo.selected, isNull);
    expect(find.byKey(const ValueKey('role-menu-inbox')), findsNothing);
  });
}

Future<GoRouter> _open(
  WidgetTester tester,
  _AccountReview repo,
  Size size,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await repo.signOut();
  await tester.pumpWidget(RoleWorkspaceApp(repository: () async => repo));
  await tester.pumpAndSettle();
  return GoRouter.of(tester.element(find.text('리핏에 로그인')));
}

Future<void> _tap(WidgetTester tester, String label) async {
  final control = find.text(label).last;
  await tester.ensureVisible(control);
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

class _AccountReview extends DemoRepository
    implements WorkspaceAccountRepository, EmailWorkspaceAuth {
  _AccountReview({
    this.emailVerified = true,
    this.passwordEnabled = true,
    List<AccountWorkspace> workspaces = const [],
  }) : workspaces = [...workspaces];

  bool emailVerified;
  final bool passwordEnabled;
  final List<AccountWorkspace> workspaces;
  AccountWorkspace? selected;
  int registrations = 0;
  int acceptances = 0;
  int verificationRequests = 0;
  String? resetEmail;

  @override
  bool get emailPasswordAuthAvailable => passwordEnabled;

  @override
  Future<void> signInWithEmail(String email, String password) async {
    if (email != 'member@example.test' || password != 'synthetic-qa') {
      throw const WorkspaceException('이메일 또는 비밀번호를 확인해 주세요.');
    }
    await signIn();
  }

  @override
  Future<void> registerEmail(String name, String email, String password) =>
      signInWithEmail(email, password);

  @override
  Future<void> sendVerificationEmail() async => verificationRequests++;

  @override
  Future<void> sendPasswordReset(String email) async => resetEmail = email;

  @override
  bool get isDemo => false;

  @override
  Future<WorkspaceAccount> readAccount({bool refreshEmail = false}) async =>
      WorkspaceAccount(emailVerified: emailVerified, workspaces: workspaces);

  @override
  Future<void> selectAccountWorkspace(String id) async {
    selected = workspaces.singleWhere(
      (entry) => entry.id == id && !entry.pending,
    );
  }

  @override
  Future<WorkspaceData> loadWorkspace() async {
    final company = selected;
    return company == null
        ? const WorkspaceData()
        : WorkspaceData(
            organization: Organization(
              id: company.id,
              name: company.name,
              role: company.role,
              access: 'member',
              plan: 'free',
              hasPublishedRfp: false,
            ),
          );
  }

  @override
  Future<void> createWorkspace(String name, CompanyRole role) async {
    registrations++;
    workspaces.add(
      AccountWorkspace(
        id: 'registered',
        name: name,
        role: role,
        pending: false,
      ),
    );
  }

  @override
  Future<WorkspaceInvite> inspectWorkspaceInvite(String code) async {
    if (code == 'EXPIRED') throw const WorkspaceException('만료된 초대입니다.');
    if (acceptances > 0) throw const WorkspaceException('이미 사용된 초대입니다.');
    return const WorkspaceInvite(name: '테스트 리핏', role: CompanyRole.vendor);
  }

  @override
  Future<void> joinWorkspace(String code) async {
    await inspectWorkspaceInvite(code);
    acceptances++;
    workspaces.add(vendor);
  }
}
