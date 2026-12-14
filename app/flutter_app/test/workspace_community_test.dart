import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/role_workspace.dart';

void main() {
  const buyerPost = '협력사 제안서, 어떤 항목부터 비교하시나요?';
  const vendorPost = '다른 사업장의 물류 실적도 제출할 수 있나요?';

  for (final (role, menu, otherMenu, post, otherPost, body) in [
    (
      '사용기업',
      WorkMenu.buyerCommunity,
      WorkMenu.vendorCommunity,
      buyerPost,
      vendorPost,
      '제안서마다 인력 배치',
    ),
    (
      '공급기업',
      WorkMenu.vendorCommunity,
      WorkMenu.buyerCommunity,
      vendorPost,
      buyerPost,
      '같은 법인이 다른 사업장에서',
    ),
  ]) {
    testWidgets('$role opens only its own community posts and details', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 920);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RoleWorkspaceApp(repository: () async => throw StateError('fixture')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('로그인 없이 샘플 체험'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('$role 샘플 체험'));
      await tester.pumpAndSettle();

      final nav = find.byKey(ValueKey('role-menu-${menu.name}'));
      await tester.ensureVisible(nav);
      await tester.tap(nav);
      await tester.pumpAndSettle();
      final title = find.text('$role 커뮤니티');
      expect(title, findsOneWidget);
      expect(find.text(post), findsOneWidget);
      expect(find.text(otherPost), findsNothing);

      await tester.tap(find.text(post));
      await tester.pumpAndSettle();
      expect(find.textContaining(body), findsOneWidget);
      expect(find.text(otherPost), findsNothing);

      final router = GoRouter.of(tester.element(title));
      router.go(otherMenu.path);
      await tester.pumpAndSettle();
      expect(find.text(otherPost), findsNothing);
      expect(router.routeInformationProvider.value.uri.path, WorkMenu.first(menu.role).path);
      expect(tester.takeException(), isNull);
    });
  }
}
