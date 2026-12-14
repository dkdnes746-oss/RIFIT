import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/workspace_community_preview.dart';

void main() {
  const buyerPost = '협력사 제안서, 어떤 항목부터 비교하시나요?';
  const vendorPost = '다른 사업장의 물류 실적도 제출할 수 있나요?';

  test('suppliers have the community after all other feature menus', () {
    expect(
      WorkMenu.values.where((menu) => menu.role == CompanyRole.vendor).last,
      WorkMenu.vendorCommunity,
    );
  });

  test('one role cannot append a comment to another role’s post', () {
    final post = CommunityPreview(CompanyRole.buyer).read().last;
    expect(
      () => CommunityPreview(CompanyRole.vendor).addComment(
        post.id,
        (author: '공급기업', body: '다른 역할의 댓글'),
      ),
      throwsStateError,
    );
  });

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

      final newTitle = '$role 새 게시글';
      final newReply = '$role 댓글 내용';
      await tester.tap(find.text('글쓰기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('게시글 등록'));
      await tester.pumpAndSettle();
      expect(find.text('제목을 입력해 주세요.'), findsOneWidget);
      expect(find.text('내용을 입력해 주세요.'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), newTitle);
      await tester.enterText(fields.at(1), '게시글 본문');
      await tester.tap(find.text('게시글 등록'));
      await tester.pumpAndSettle();
      expect(find.text(newTitle), findsOneWidget);

      await tester.tap(find.text(newTitle));
      await tester.pumpAndSettle();
      expect(find.text('게시글 본문'), findsOneWidget);
      await tester.tap(find.text('댓글 쓰기').first);
      await tester.pumpAndSettle();
      await tester.enterText(fields, newReply);
      await tester.tap(find.text('댓글 등록'));
      await tester.pumpAndSettle();
      expect(find.text(newReply), findsOneWidget);
      final saved = CommunityPreview(menu.role).read().first;
      expect(saved.title, newTitle);
      expect(saved.comments.single.body, newReply);
      expect(
        CommunityPreview(otherMenu.role).read().any((post) => post.title == newTitle),
        isFalse,
      );

      final router = GoRouter.of(tester.element(title));
      router.go(otherMenu.path);
      await tester.pumpAndSettle();
      expect(find.text(otherPost), findsNothing);
      expect(router.routeInformationProvider.value.uri.path, WorkMenu.first(menu.role).path);
      expect(tester.takeException(), isNull);
    });
  }
}
