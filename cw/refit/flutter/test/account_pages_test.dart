import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/account_pages.dart';
import 'package:rifit/preview_account.dart';
import 'package:rifit/workspace.dart';

class _Account extends Workspace {
  _Account({this.lastAdmin = false}) : super(token: () async => 'unused') {
    data = {'role': 'buyer', 'orgName': '예시 기업', 'admin': true};
  }
  final bool lastAdmin;
  final account = PreviewAccount('buyer');
  @override
  Future<dynamic> act(
    String action, [
    Map<String, dynamic> input = const {},
  ]) async {
    if (lastAdmin && action == 'account.withdraw') {
      throw const WorkspaceError('기업의 마지막 관리자는 인계가 필요합니다.', status: 409);
    }
    return account.execute(action, input);
  }
}

Future<void> _mount(WidgetTester tester, Widget screen) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 700);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(child: SingleChildScrollView(child: screen)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'company settings save and withdrawal requires the exact confirmation',
    (tester) async {
      final ws = _Account();
      addTearDown(ws.dispose);
      var signedOut = false;
      await _mount(
        tester,
        SettingsPage(
          workspace: ws,
          signOut: () => signedOut = true,
          navigate: (_) {},
        ),
      );
      await _tap(tester, find.text('업무 알림 받기'));
      expect((await ws.act('account.settings'))['alertEnabled'], false);
      await _tap(tester, find.text('회원 탈퇴'));
      final confirm = find.widgetWithText(FilledButton, '탈퇴 확정');
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '탈퇴');
      await _tap(tester, confirm);
      expect(signedOut, true);
      expect(ws.account.withdrawn, true);
      ws.account.resetAfterWithdrawal();
      expect((await ws.act('account.settings'))['alertEnabled'], true);
    },
  );
  testWidgets('last administrator cannot withdraw and can reach support', (
    tester,
  ) async {
    final ws = _Account(lastAdmin: true);
    addTearDown(ws.dispose);
    String? route;
    await _mount(
      tester,
      SettingsPage(
        workspace: ws,
        signOut: () => fail('unexpected sign-out'),
        navigate: (v) => route = v,
      ),
    );
    await _tap(tester, find.text('회원 탈퇴'));
    await tester.enterText(find.byType(TextField), '탈퇴');
    await _tap(tester, find.text('탈퇴 확정'));
    expect(find.text('기업의 마지막 관리자는 인계가 필요합니다.'), findsOneWidget);
    await _tap(tester, find.text('관리자 인계 문의'));
    expect(route, 'support');
    expect(ws.account.withdrawn, false);
  });
  testWidgets('notifications track reads and navigate to scoped work', (
    tester,
  ) async {
    final ws = _Account();
    addTearDown(ws.dispose);
    String? route;
    await _mount(
      tester,
      NotificationsPage(workspace: ws, navigate: (v) => route = v),
    );
    expect(find.text('읽지 않음 2'), findsOneWidget);
    await _tap(tester, find.text('관련 화면 열기'));
    expect(route, 'review');
    expect(find.text('읽지 않음 1'), findsOneWidget);
    await _tap(tester, find.text('읽지 않음 1'));
    expect(find.text('기업 계정이 승인되었습니다.'), findsOneWidget);
    expect(find.text('심사를 기다리는 제안서가 있습니다.'), findsNothing);
    await _tap(tester, find.text('읽음 처리'));
    expect(find.text('모든 알림을 읽었습니다.'), findsOneWidget);
  });
  testWidgets('legal document navigation preserves readable draft notices', (
    tester,
  ) async {
    await _mount(tester, LegalPage(back: () {}, embedded: true));
    await _tap(tester, find.text('검증자료 제출·이용 안내'));
    expect(find.text('열람 범위'), findsOneWidget);
    expect(find.textContaining('제출한 증빙 원본은 공개하지 않습니다'), findsOneWidget);
    await _tap(tester, find.text('서비스 이용약관'));
    expect(find.text('시행 안내'), findsOneWidget);
    expect(find.textContaining('운영 법인명 · 정식 운영 전 공지'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
