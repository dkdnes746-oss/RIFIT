import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/public_workspace_repository.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/vendor_bids_view.dart';

const _title = '시설관리 민간 공고 확인 자료';

Json _publicData() => {
  'schema': 1,
  'notices': [],
  'privateNotices': [
    {
      'id': 'published-review',
      'kind': 'private',
      'source': 'private-bpo-csv',
      'review': true,
      'title': _title,
      'agency': '검수용 발주처',
      'field': '시설관리',
      'fields': ['시설관리'],
      'engagement': '확인 필요',
      'sourceUrl': 'https://example.org/notices/1',
      'research': {'buyerType': '민간기업'},
    },
  ],
};

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('one click opens published private bids at $width px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final live = DemoRepository(role: CompanyRole.vendor);
      await live.signOut();
      await tester.pumpWidget(
        RoleWorkspaceApp(
          repository: () async => live,
          entryConfig: () async => const EntryConfig(
            publicRolePreview: true,
            publicSourceData: true,
          ),
          publishedRepository: ({required role}) => PublicWorkspaceRepository(
            role: role,
            load: () async => _publicData(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.text('리핏에 로그인')));
      router.go('$vendorBidsPath?entry=onboarding');
      await tester.pumpAndSettle();
      final openVendor = find.text('공개 자료 둘러보기');
      await tester.ensureVisible(openVendor);
      await tester.tap(openVendor);
      await tester.pumpAndSettle();

      final location = router.routeInformationProvider.value.uri;
      expect(location.path, vendorBidsPath);
      expect(location.queryParameters, containsPair('tab', 'private'));
      expect(await live.sessions.first, isNull);
      expect(find.text('구독 전용'), findsNothing);
      expect(find.text('기업 소속 연결'), findsNothing);

      if (width < 500) {
        final filters = find.text('필터 및 정렬');
        expect(find.text('업무 분야'), findsNothing);
        await tester.ensureVisible(filters);
        await tester.tap(filters);
        await tester.pumpAndSettle();
        expect(find.text('업무 분야'), findsOneWidget);
        await tester.tap(filters);
        await tester.pumpAndSettle();
        expect(find.text('업무 분야'), findsNothing);
        expect(router.routeInformationProvider.value.uri, location);
      } else {
        expect(find.text('업무 분야'), findsOneWidget);
      }
      final notice = find.text(_title).first;
      if (width < 500) {
        await tester.scrollUntilVisible(
          notice,
          180,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(notice);
      await tester.tap(notice);
      await tester.pumpAndSettle();
      expect(find.text(_title), findsWidgets);
      expect(find.text('제출 일정'), findsOneWidget);
      expect(find.text('조사 출처 보기'), findsWidgets);
      expect(find.text('Workspace에서 준비 시작'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('published private bid detail also opens directly', (
    tester,
  ) async {
    final live = DemoRepository(role: CompanyRole.vendor);
    await live.signOut();
    await tester.pumpWidget(
      RoleWorkspaceApp(
        repository: () async => live,
        entryConfig: () async =>
            const EntryConfig(publicRolePreview: true, publicSourceData: true),
        publishedRepository: ({required role}) => PublicWorkspaceRepository(
          role: role,
          load: () async => _publicData(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.text('리핏에 로그인')));
    router.go('/bids/private/published-review?view=public');
    await tester.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);
    expect(find.text('기업 소속 연결'), findsNothing);
    expect(await live.sessions.first, isNull);
  });
}
