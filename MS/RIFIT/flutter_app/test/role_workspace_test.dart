import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_company_catalog.dart';
import 'package:rifit/company_summary/buyer_comparison.dart';
import 'package:rifit/data/buyer_showroom.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/public_workspace_repository.dart';
import 'package:rifit/data/vendor_bids.dart';
import 'package:rifit/data/workspace_account.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/buyer_rfp_view.dart';
import 'package:rifit/ui/buyer_showroom_view.dart';
import 'package:rifit/ui/vendor_bids_view.dart';

void main() {
  test('vendor notices preserve Nuri source, multiple fields and collection failure', () {
    final page = VendorBidPage.fromJson({
      'access': 'allowed',
      'feed': {
        'status': 'failed',
        'lastSuccessAt': '2026-12-12T23:00:00.000Z',
        'newCount': 0,
      },
      'notices': [
        {
          'id': 'nuri-demo',
          'kind': 'private',
          'source': 'nuri',
          'title': '물류센터 운영 및 매장 운영',
          'agency': '가상 발주기업',
          'field': '물류 운영',
          'fields': ['물류 운영', '유통 운영'],
          'engagement': '근로자파견',
          'status': 'open',
        },
      ],
    });
    expect(page.notices.single.sourceLabel, '누리장터 · 민간');
    expect(page.notices.single.fieldLabel, '물류 운영 · 유통 운영');
    expect(page.feed?.needsAttention, isTrue);
    expect(page.lastSuccessAt, DateTime.utc(2026, 12, 12, 23));
  });

  testWidgets('sample link is hidden by default but route remains available', (tester) async {
    final repo = _AccountFixture(CompanyRole.buyer);
    await repo.signOut();
    await tester.pumpWidget(RoleWorkspaceApp(repository: () async => repo));
    await tester.pumpAndSettle();
    expect(find.text('로그인 없이 샘플 체험'), findsNothing);
    expect(find.text('사용기업 로그인'), findsNothing);
    expect(find.text('공급기업 로그인'), findsNothing);
    final router = GoRouter.of(tester.element(find.text('리핏에 로그인')));
    router.go('/sample');
    await tester.pumpAndSettle();
    expect(find.text('공급기업 샘플 체험'), findsOneWidget);
  });

  for (final role in CompanyRole.values) {
    testWidgets('public role preview does not sign in the live repository for ${role.name}', (
      tester,
    ) async {
      _resize(tester, Size(role == CompanyRole.buyer ? 1440 : 390, 900));
      final live = _AccountFixture(CompanyRole.buyer);
      await live.signOut();
      await tester.pumpWidget(
        RoleWorkspaceApp(
          repository: () async => live,
          entryConfig: () async => const EntryConfig(publicRolePreview: true),
        ),
      );
      await tester.pumpAndSettle();
      final router = _loginRouter(tester);
      expect(find.text('공개 자료 둘러보기'), findsNothing);
      await _openRolePreview(tester, router, role);
      expect(
        router.routeInformationProvider.value.uri.path,
        WorkMenu.first(role).path,
      );
      expect(await live.sessions.first, isNull);
      if (role == CompanyRole.vendor) {
        await tester.tap(find.byTooltip('업무 메뉴 열기'));
        await tester.pumpAndSettle();
      }
      expect(
        find.byKey(ValueKey('role-menu-${WorkMenu.first(role).name}')),
        findsOneWidget,
      );
      expect(find.text('온보딩으로'), findsNothing);
      expect(find.text('공개 자료 닫기'), findsNothing);
      if (role == CompanyRole.vendor) {
        expect(
          find.byKey(const ValueKey('role-menu-buyerCommunity')),
          findsNothing,
        );
      }

      router.go('/admin');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/admin');
      expect(find.text('사용기업 로그인'), findsNothing);
      expect(find.text('공급기업 로그인'), findsNothing);
      expect(await live.sessions.first, isNull);

      router.go('/login?method=google');
      await tester.pumpAndSettle();
      expect(find.text('사용기업 로그인'), findsNothing);
      expect(find.text('로그인'), findsOneWidget);
      expect(await live.sessions.first, isNull);
    });
  }

  testWidgets(
    'buyer preview Q&A reads examples before verified sign-in',
    (tester) async {
      _resize(tester, const Size(1440, 900));
      final live = _AccountFixture(CompanyRole.buyer);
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
            load: () async => {'schema': 1},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final router = _loginRouter(tester);
      await _openRolePreview(tester, router, CompanyRole.buyer);
      expect(find.text('Q&A Community'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('role-menu-buyerCommunity')));
      await tester.pumpAndSettle();
      expect(find.text('예시 콘텐츠 · 로그인 없이 읽을 수 있습니다.'), findsOneWidget);
      expect(find.text('질문하기'), findsNothing);
      expect(await live.sessions.first, isNull);

      final title = find.text('물류센터 운영사를 고를 때 성수기 대응은 어떻게 확인하시나요?');
      await tester.enterText(find.widgetWithText(TextField, '제목 검색'), '성수기');
      await tester.tap(find.byTooltip('검색'));
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
      expect(find.textContaining('생산라인 외주 운영에서'), findsNothing);
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(find.text('현장 상황'), findsOneWidget);
      expect(find.textContaining('같은 예상 물량과 출고 마감 조건'), findsOneWidget);
      expect(find.text('답변 작성'), findsNothing);
      await tester.tap(find.text('질문 목록'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.queryParameters['q'], '성수기');
      expect(title, findsOneWidget);

      await tester.tap(find.text('Google로 로그인'));
      await tester.pumpAndSettle();
      final destination = router.routeInformationProvider.value.uri;
      expect(destination.path, WorkMenu.buyerCommunity.path);
      expect(destination.queryParameters['method'], 'google');
      expect(find.text('로그인'), findsOneWidget);
      expect(find.text('질문하기'), findsNothing);
      expect(await live.sessions.first, isNull);
    },
  );

  testWidgets(
    'company profile sends the public preview through Google sign-in',
    (tester) async {
      _resize(tester, const Size(1440, 900));
      final live = _AccountFixture(CompanyRole.vendor);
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
            load: () async => {'schema': 1},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final router = _loginRouter(tester);
      await _openRolePreview(tester, router, CompanyRole.vendor);
      expect(find.byKey(const ValueKey('role-menu-profile')), findsNothing);
      router.go(WorkMenu.profile.path);
      await tester.pumpAndSettle();

      router.go('${WorkMenu.profile.path}?method=google');
      await tester.pumpAndSettle();
      final signIn = router.routeInformationProvider.value.uri;
      expect(signIn.path, WorkMenu.profile.path);
      expect(signIn.queryParameters['method'], 'google');
      expect(find.text('공개 자료 둘러보기'), findsNothing);
      expect(await live.sessions.first, isNull);

      await tester.tap(find.text('로그인'));
      await tester.pumpAndSettle();
      expect(await live.sessions.first, isNotNull);
      expect(find.text('Company Profile'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
    skip: !const bool.fromEnvironment('REFIT_SHOWROOM_LIVE'),
  );

  for (final role in CompanyRole.values) {
    testWidgets('local role login opens the signed-in ${role.name} workspace', (tester) async {
      _resize(tester, Size(role == CompanyRole.buyer ? 1440 : 390, 900));
      final repo = _LocalRoleFixture();
      await repo.signOut();
      await tester.pumpWidget(RoleWorkspaceApp(repository: () async => repo));
      await tester.pumpAndSettle();
      final router = _loginRouter(tester);
      expect(find.text('로컬 테스트 업무 공간 열기'), findsNothing);
      await tester.ensureVisible(find.text('관리자 콘솔'));
      await tester.tap(find.text('관리자 콘솔'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/admin');
      expect(find.text('리핏 관리자 로그인'), findsOneWidget);
      expect(find.text('사용기업 로그인'), findsNothing);
      expect(find.text('공급기업 로그인'), findsNothing);
      router.go('/login');
      await tester.pumpAndSettle();
      await _openRolePreview(tester, router, role, local: true);
      expect(repo.selected, role);
      expect(router.routeInformationProvider.value.uri.path, WorkMenu.first(role).path);
      expect(find.text('샘플 체험 종료'), findsNothing);

      await repo.signOut();
      router.go('/login');
      await tester.pumpAndSettle();
      final next = role == CompanyRole.buyer ? CompanyRole.vendor : CompanyRole.buyer;
      await _openRolePreview(tester, router, next, local: true);
      expect(repo.selected, next);
      expect(router.routeInformationProvider.value.uri.path, WorkMenu.first(next).path);
    });
  }

  testWidgets(
    'onboarding opens only the requested workspace after role selection',
    (tester) async {
      _resize(tester, const Size(1440, 900));
      final live = _AccountFixture(CompanyRole.buyer);
      await live.signOut();
      await tester.pumpWidget(
        RoleWorkspaceApp(
          repository: () async => live,
          entryConfig: () async => const EntryConfig(publicRolePreview: true),
        ),
      );
      await tester.pumpAndSettle();
      final preview = find.text('공개 자료 둘러보기');
      final router = _loginRouter(tester);

      router.go('/rfp/register?entry=onboarding');
      await tester.pumpAndSettle();
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/rfp/register');
      expect(find.text('RFP 등록'), findsWidgets);
      expect(await live.sessions.first, isNull);

      router.go('/login?method=google');
      await tester.pumpAndSettle();
      router.go('/work/vendor/history?entry=onboarding&method=google');
      await tester.pumpAndSettle();
      final googleReturn = router.routeInformationProvider.value.uri;
      expect(googleReturn.path, '/work/vendor/history');
      expect(googleReturn.queryParameters['method'], 'google');
      expect(preview, findsNothing);

      router.go('/work/vendor/history?entry=onboarding');
      await tester.pumpAndSettle();
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/work/vendor/history',
      );
      expect(find.text('Bid History'), findsWidgets);
      expect(await live.sessions.first, isNull);

      router.go('/login?method=google');
      await tester.pumpAndSettle();
      router.go('/work/buyer/showroom?entry=onboarding');
      await tester.pumpAndSettle();
      expect(find.text('사용기업 로그인'), findsNothing);
      expect(preview, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'buyer assistant preserves its draft and returns keyboard focus',
    (tester) async {
      _resize(tester, const Size(1440, 1000));
      await _openSample(tester, '사용기업');
      final launch = find.byKey(const ValueKey('buyer-assistant-launch'));
      final close = find.byKey(const ValueKey('buyer-assistant-close'));
      final input = find.byKey(const ValueKey('buyer-assistant-input'));
      await tester.tap(launch);
      await tester.pumpAndSettle();
      await tester.enterText(input, '아직 보내지 않은 질문');
      await tester.pumpAndSettle();
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(close, findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller?.text, '아직 보내지 않은 질문');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(close, findsNothing);
    },
  );

  test('promotion expiry does not change general search or candidate data', () {
    final at = DateTime.utc(2026, 12, 10);
    final entries = showroomSamplesAt(at);
    final expired = entries.singleWhere(
      (entry) => entry.id == 'sample-operator-a',
    );
    final advertising = entries.singleWhere(
      (entry) => entry.id == 'sample-logistics-a',
    );
    const filter = BuyerCompanyFilter(name: '  운영사 A  ');
    final saved = BuyerComparisonSession(sample: true);
    final beforeSearch = filter
        .applyTo(buyerCompanyCatalog)
        .map((company) => company.id)
        .toList();
    final beforeRecommendations = RecommendationRequest.sample.candidates
        .map((candidate) => candidate.company.id)
        .toList();
    final beforeSaved = saved.companies.map((company) => company.id).toList();
    expect(
      const ShowroomFilter().results(
        entries,
        expired.expiresAt.subtract(const Duration(seconds: 1)),
      ),
      contains(expired),
    );
    expect(
      const ShowroomFilter().results(entries, expired.expiresAt),
      isNot(contains(expired)),
    );
    expect(
      const ShowroomFilter().results(entries, advertising.expiresAt),
      isNot(contains(advertising)),
    );
    expect(
      filter.applyTo(buyerCompanyCatalog).map((company) => company.id),
      beforeSearch,
    );
    expect(beforeSearch, contains(expired.dashboardCompanyId));
    expect(
      RecommendationRequest.sample.candidates.map(
        (candidate) => candidate.company.id,
      ),
      beforeRecommendations,
    );
    expect(beforeRecommendations, contains(logisticsComparisonA.id));
    expect(saved.companies.map((company) => company.id), beforeSaved);
  });

  testWidgets(
    'buyer showroom opens the card list and returns from promotion details',
    (tester) async {
      _resize(tester, const Size(1440, 1000));
      await _openSample(tester, '사용기업');
      final showroomMenu = find.byKey(const ValueKey('role-menu-showroom'));
      final rfpMenu = find.byKey(const ValueKey('role-menu-rfp'));
      final consultingMenu = find.byKey(const ValueKey('role-menu-consulting'));
      expect(
        tester.getTopLeft(showroomMenu).dy,
        lessThan(tester.getTopLeft(rfpMenu).dy),
      );
      expect(
        tester.getTopLeft(showroomMenu).dy,
        lessThan(tester.getTopLeft(consultingMenu).dy),
      );
      await tester.tap(showroomMenu);
      await tester.pumpAndSettle();
      for (final (width, columns) in [
        (1440.0, 4),
        (1100.0, 3),
        (700.0, 2),
        (390.0, 1),
      ]) {
        tester.view.physicalSize = Size(width, 1000);
        await tester.pumpAndSettle();
        final cards = find.byType(BuyerPromotionCard);
        expect(cards, findsAtLeastNWidgets(columns + 1));
        final first = tester.getRect(cards.first);
        for (var i = 1; i < columns; i++) {
          final card = tester.getRect(cards.at(i));
          expect(card.top, first.top);
          expect(card.width, closeTo(first.width, 0.1));
          expect(card.left, greaterThan(first.left));
        }
        final next = tester.getRect(cards.at(columns));
        expect(next.top, greaterThan(first.bottom));
        expect(next.left, closeTo(first.left, 0.1));
        expect(next.width, closeTo(first.width, 0.1));
        final thumbnail = tester.getSize(
          find.descendant(of: cards.first, matching: find.byType(AspectRatio)),
        );
        expect(thumbnail.aspectRatio, closeTo(16 / 9, 0.01));
        expect(tester.takeException(), isNull);
      }
      tester.view.physicalSize = const Size(1440, 1000);
      await tester.pumpAndSettle();
      final listing = find.byKey(
        const ValueKey('open-promotion-sample-logistics-a'),
      );
      expect(listing, findsOneWidget);
      expect(find.textContaining('유료 홍보'), findsNothing);
      expect(find.text('업무 분야별 공급기업의 서비스와 운영 사례를 살펴보세요.'), findsNothing);
      expect(find.textContaining('리핏의 업체 추천이나 검증과 무관합니다'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('홍보 상세 보기'), findsNothing);
      expect(find.text('기업소개 보기'), findsNothing);

      final preview = find.byKey(
        const ValueKey('showroom-media-sample-logistics-a'),
      );
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await tester.tap(find.descendant(
        of: find.byType(Dialog),
        matching: find.byTooltip('닫기'),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      final favorite = find.byKey(
        const ValueKey('showroom-favorite-sample-logistics-a'),
      );
      await tester.tap(favorite);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(favorite).isSelected, isTrue);
      expect(
        find.byKey(const ValueKey('showroom-card-sample-operator-a')),
        findsNothing,
      );
      await tester.tap(listing);
      await tester.pumpAndSettle();
      expect(find.text('공급기업 제공'), findsOneWidget);
      expect(find.textContaining('유료 홍보'), findsNothing);
      expect(find.text('물류센터 2곳 운영 지원'), findsWidgets);
      expect(find.text('찜한 기업'), findsOneWidget);
      await tester.tap(favorite);
      await tester.pumpAndSettle();
      expect(find.text('찜하기'), findsOneWidget);
      await tester.tap(favorite);
      await tester.pumpAndSettle();
      await tester.tap(find.text('홍보관 목록'));
      await tester.pumpAndSettle();
      expect(find.byType(BuyerPromotionCard), findsAtLeastNWidgets(4));
      expect(tester.widget<IconButton>(favorite).isSelected, isTrue);

      await tester.tap(listing);
      await tester.pumpAndSettle();
      await _scrollAndTap(tester, find.text('기업요약 보기'));
      final router = GoRouter.of(tester.element(find.text('검색 결과로 돌아가기')));
      expect(
        router.routeInformationProvider.value.uri.queryParameters['company'],
        logisticsComparisonA.id,
      );
      expect(find.text(logisticsComparisonA.name), findsOneWidget);
      router.go('$buyerShowroomPath/sample-operator-a');
      await tester.pumpAndSettle();
      expect(find.text('종료된 홍보입니다'), findsOneWidget);
      expect(find.text('기업요약 보기'), findsNothing);

      router.go(comparisonDirectPath);
      await tester.pumpAndSettle();
      final remove = find.byTooltip('${logisticsComparisonA.name} 제거');
      if (remove.evaluate().isNotEmpty) {
        await tester.tap(remove);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('찜한 기업 불러오기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('favorite-choice-${logisticsComparisonA.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('선택한 기업 추가'));
      await tester.pumpAndSettle();
      expect(remove, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('a supplier cannot enter a buyer promotion detail', (
    tester,
  ) async {
    _resize(tester, const Size(1050, 900));
    await _openSample(tester, '공급기업');
    expect(find.byKey(const ValueKey('role-menu-showroom')), findsNothing);
    final router = GoRouter.of(
      tester.element(find.byKey(const ValueKey('role-menu-inbox'))),
    );
    router.go('$buyerShowroomPath/sample-logistics-a');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, WorkMenu.inbox.path);
    expect(find.text('공급기업 제공'), findsNothing);
  });

  test(
    'comparison uses the shared period and recommendation uses exact work',
    () {
      expect(logisticsComparisonA.sales, 742);
      expect(
        logisticsComparisonB.fieldShare(RevenueField.logistics),
        closeTo(70, 0.0001),
      );
      expect(logisticsComparisonC.fieldSales(RevenueField.logistics), 344);
      expect(buyerComparisonCatalog.last.sales, isNull);
      expect(
        RecommendationRequest.sample.candidates.map((item) => item.company.id),
        [logisticsComparisonA.id, logisticsComparisonB.id],
      );
      expect(
        const RecommendationRequest(RevenueField.logistics, {
          '포장',
        }).candidates.map((item) => item.company.id),
        [logisticsComparisonA.id],
      );
      expect(
        const RecommendationRequest(RevenueField.manufacturing, {
          '포장',
        }).candidates,
        isEmpty,
      );
    },
  );

  testWidgets(
    'choose two or three, cap, replace and reopen the same comparison',
    (tester) async {
      _resize(tester, const Size(1440, 960));
      await _openSample(tester, '사용기업');
      await tester.tap(find.byKey(const ValueKey(comparisonDirectPath)));
      await tester.pumpAndSettle();

      expect(find.text('3개 업체 핵심 지표'), findsOneWidget);
      expect(find.text('기업 검색'), findsNothing);
      for (final name in ['샘플 물류 A', '샘플 물류 B', '샘플 물류 C']) {
        await tester.tap(find.byTooltip('$name 제거'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('업체 선택'));
      await tester.pumpAndSettle();

      Finder add(String id) => find.byKey(ValueKey('comparison-add-$id'));
      final a = add(logisticsComparisonA.id);
      final b = add(logisticsComparisonB.id);
      final c = add(logisticsComparisonC.id);
      final fourth = add('sample-operator-1');
      await _scrollAndTap(tester, a);
      expect(
        find.byKey(const ValueKey('comparison-fixed-column')),
        findsNothing,
      );
      expect(tester.widget<OutlinedButton>(a).onPressed, isNull);
      await _scrollAndTap(tester, b);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('comparison-fixed-column')),
        170,
        scrollable: _verticalPage,
      );
      expect(find.text('선택 분야 매출액'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('기업 검색'),
        -200,
        scrollable: _verticalPage,
      );
      await _scrollAndTap(tester, c);
      expect(tester.widget<OutlinedButton>(fourth).onPressed, isNull);
      tester.state<ScrollableState>(_verticalPage).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('3/3곳 선택'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('종합 의견'),
        200,
        scrollable: _verticalPage,
      );
      expect(
        find.textContaining('샘플 물류 C (860억 원)', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('샘플 물류 A (445억 원)', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('샘플 물류 B (70%)', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('최고·최저 간 차이는 272억 원입니다', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('샘플 물류 B (6%)', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('유사 운영 업체 현황'), findsOneWidget);
      expect(
        find.text('샘플 물류 A · 물류센터 2곳 · 12개월 · 입고 검수·피킹·포장'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('3개 업체 핵심 지표'),
        -160,
        scrollable: _verticalPage,
      );
      await _scrollAndTap(
        tester,
        find.byKey(ValueKey('comparison-open-${logisticsComparisonB.id}')),
      );
      expect(find.text('업체 비교로 돌아가기'), findsOneWidget);
      expect(find.text('수행 사례 · 유통센터 1곳 · 24개월'), findsOneWidget);
      await _scrollAndTap(tester, find.text('업체 비교로 돌아가기'));
      tester.state<ScrollableState>(_verticalPage).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('3/3곳 선택'), findsOneWidget);
      await tester.tap(find.byTooltip('샘플 물류 C 제거'));
      await tester.pumpAndSettle();
      expect(find.text('2/3곳 선택'), findsOneWidget);
      await tester.tap(find.text('선택 변경'));
      await tester.pumpAndSettle();
      await _scrollAndTap(tester, fourth);
      tester.state<ScrollableState>(_verticalPage).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('3/3곳 선택'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('예시 운영사 A · 회계 범위 미확인'),
        200,
        scrollable: _verticalPage,
      );
      expect(find.text('예시 운영사 A · 회계 범위 미확인'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('유사 운영 업체 현황'),
        200,
        scrollable: _verticalPage,
      );
      expect(find.text('예시 운영사 A · 물류 운영 수행 사례 미확인'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mobile recommendation scrolls the table beside a fixed label column',
    (tester) async {
      _resize(tester, const Size(390, 844));
      await _openSample(tester, '사용기업');
      await tester.tap(find.byTooltip('업무 메뉴 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey(comparisonDirectPath)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('샘플 물류 B 제거'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('업무 메뉴 열기'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey(comparisonRecommendationPath)),
      );
      await tester.pumpAndSettle();
      expect(find.text('추천 업체 2곳'), findsOneWidget);
      expect(find.text('추천 조건'), findsOneWidget);
      expect(find.byKey(const ValueKey('recommendation-field')), findsNothing);
      final scroller = find.byKey(
        const ValueKey('comparison-horizontal-scroll'),
      );
      await tester.scrollUntilVisible(scroller, 160, scrollable: _verticalPage);
      final label = find.byKey(const ValueKey('comparison-fixed-column'));
      final start = tester.getTopLeft(label).dx;
      final visible = tester
          .getRect(scroller)
          .intersect(const Rect.fromLTWH(0, 58, 390, 782));
      expect(visible.height, greaterThan(10));
      await tester.dragFrom(visible.center, const Offset(-125, 0));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SingleChildScrollView>(scroller).controller!.offset,
        greaterThan(0),
      );
      expect(tester.getTopLeft(label).dx, start);
      await tester.scrollUntilVisible(
        find.text('추천 근거와 추가 확인'),
        165,
        scrollable: _verticalPage,
      );
      expect(find.text('종합 의견'), findsOneWidget);
      expect(find.text('유사 운영 업체 현황'), findsOneWidget);
      tester.state<ScrollableState>(_verticalPage).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('조건 변경'));
      await tester.pumpAndSettle();
      final receiving = find.byKey(const ValueKey('recommendation-task-입고 검수'));
      await tester.tap(receiving);
      await tester.pumpAndSettle();
      await tester.tap(find.text('조건 닫기'));
      await tester.pumpAndSettle();
      expect(find.text('추천 업체 2곳'), findsOneWidget);
      await tester.tap(find.text('조건 변경'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(receiving).selected, isTrue);
      for (final task in ['입고 검수', '피킹']) {
        await tester.tap(find.byKey(ValueKey('recommendation-task-$task')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('업체 추천 보기'));
      await tester.pumpAndSettle();
      expect(find.text('추천 업체 1곳'), findsOneWidget);
      expect(find.text('선택한 업무와 겹치는 수행 이력이 확인된 업체가 1곳입니다.'), findsOneWidget);
      expect(find.byKey(const ValueKey('recommendation-field')), findsNothing);
      await tester.tap(find.text('조건 변경'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recommendation-task-포장')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('업체 추천 보기'));
      await tester.pumpAndSettle();
      expect(find.text('추천 업체 0곳'), findsOneWidget);
      expect(find.text('추천을 받으려면 필요한 업무를 1개 이상 선택하세요.'), findsOneWidget);
      await tester.tap(find.byTooltip('업무 메뉴 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey(comparisonDirectPath)));
      await tester.pumpAndSettle();
      expect(find.text('2/3곳 선택'), findsOneWidget);
      expect(find.byTooltip('샘플 물류 B 제거'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'revenue buckets have exclusive boundaries and use confirmed sectors',
    () {
      for (final (amount, expected) in [
        (99.99, RevenueScale.under100),
        (100.0, RevenueScale.under500),
        (500.0, RevenueScale.under1000),
        (1000.0, RevenueScale.atLeast1000),
      ]) {
        expect(
          RevenueScale.values.skip(1).where((scale) => scale.includes(amount)),
          [expected],
        );
      }
      expect(RevenueScale.under100.includes(null), isFalse);
      expect(
        const BuyerCompanyFilter(field: RevenueField.logistics)
            .applyTo(buyerCompanyCatalog)
            .map((company) => company.id),
        [buyerLogisticsCompany.id],
      );
      expect(
        buyerCompanyCatalog.last.revenueShare(RevenueField.logistics),
        isNull,
      );
      const staffing = BuyerCompanyFilter(field: RevenueField.staffing);
      expect(
        BuyerCompanyFilter.fromQuery(staffing.query).field,
        staffing.field,
      );
      expect(staffing.applyTo(buyerCompanyCatalog), isEmpty);
    },
  );

  for (final width in [1050.0, 390.0]) {
    testWidgets('company search and list return work at ${width.toInt()}px', (
      tester,
    ) async {
      _resize(tester, Size(width, 900));
      await _openSample(tester, '사용기업');
      final name = find.byKey(const ValueKey('buyer-company-name'));
      final search = find.widgetWithText(FilledButton, '검색');
      expect(tester.widget<TextField>(name).controller!.text, isEmpty);
      for (final label in ['매출규모', '매출포지션', '모든업무분야']) {
        expect(find.text(label), findsNothing);
      }
      final sameRow =
          tester.getTopLeft(search).dx > tester.getTopLeft(name).dx;
      expect(sameRow, isTrue);
      expect(tester.getRect(search).left, greaterThanOrEqualTo(tester.getRect(name).right));
      expect(tester.getRect(search).right, lessThanOrEqualTo(width));

      await tester.enterText(name, '  운영사  ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('검색 결과 2건'), findsOneWidget);
      expect(find.text('분야별 매출 비중 미확인'), findsNWidgets(2));
      expect(find.byKey(ValueKey(buyerLogisticsCompany.id)), findsNothing);
      await tester.ensureVisible(
        find.byKey(const ValueKey('sample-operator-2')),
      );
      await tester.tap(find.byKey(const ValueKey('sample-operator-2')));
      await tester.pumpAndSettle();
      expect(find.text('예시 운영사 B'), findsOneWidget);
      expect(find.text('예시 운영사 A'), findsNothing);
      await tester.tap(find.text('검색 결과로 돌아가기'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(name).controller!.text, '운영사');
      expect(find.text('검색 결과 2건'), findsOneWidget);

      await tester.enterText(name, 'BPO');
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(find.text('검색 결과 1건'), findsOneWidget);
      expect(find.text('2025년 전체 매출 742억 원'), findsOneWidget);
      expect(find.text('물류 운영 60%'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey(buyerLogisticsCompany.id)));
      await tester.pumpAndSettle();
      expect(find.text('445억 원 (60%)'), findsOneWidget);
      await tester.tap(find.text('검색 결과로 돌아가기'));
      await tester.pumpAndSettle();
      expect(find.text('검색 결과 1건'), findsOneWidget);
      expect(tester.widget<TextField>(name).controller!.text, 'BPO');

      await tester.enterText(name, '없는 기업');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('조건에 맞는 기업이 없습니다'), findsOneWidget);
      await tester.tap(find.text('조건 초기화'));
      await tester.pumpAndSettle();
      expect(find.text('검색 결과 3건'), findsOneWidget);
      expect(tester.widget<TextField>(name).controller!.text, isEmpty);

      final router = GoRouter.of(tester.element(name));
      router.go(
        '${WorkMenu.companies.path}?search=1&name=BPO&scale=under100'
        '&field=manufacturing&operation=manufacturing',
      );
      await tester.pumpAndSettle();
      expect(find.text('검색 결과 1건'), findsOneWidget);
      expect(find.byKey(ValueKey(buyerLogisticsCompany.id)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'the shared mobile header keeps the brand and menu without page titles',
    (tester) async {
      _resize(tester, const Size(390, 844));
      await _openSample(tester, '사용기업');

      final bar = find.byType(AppBar);
      void expectBrandHeader() {
        expect(
          find.descendant(of: bar, matching: find.bySemanticsLabel('리핏 홈')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: bar, matching: find.byType(Text)),
          findsNothing,
        );
        expect(
          find.descendant(of: bar, matching: find.byType(BackButtonIcon)),
          findsNothing,
        );
      }

      expectBrandHeader();
      await tester.tap(find.byTooltip('업무 메뉴 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('role-menu-compare')));
      await tester.pumpAndSettle();
      expect(find.text(comparisonDirectLabel), findsOneWidget);
      expectBrandHeader();

      final router = GoRouter.of(
        tester.element(find.text(comparisonDirectLabel)),
      );
      router.go('/login');
      await tester.pumpAndSettle();
      expect(find.text('리핏에 로그인'), findsOneWidget);
      expect(find.bySemanticsLabel('리핏 홈'), findsOneWidget);
      await tester.tap(find.text('로그인 없이 샘플 체험'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('사용기업 샘플 체험'));
      await tester.pumpAndSettle();
      expect(find.text('BPO 기업 샘플'), findsOneWidget);
      expectBrandHeader();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'buyer sample moves through buyer menus and rejects supplier routes',
    (tester) async {
      _resize(tester, const Size(1280, 920));
      await _openSample(tester, '사용기업');
      expect(find.text('BPO 기업 샘플'), findsOneWidget);
      expect(find.text('445억 원 (60%)'), findsOneWidget);
      expect(find.textContaining('미확인'), findsWidgets);
      expect(find.byKey(const ValueKey('role-menu-inbox')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('role-menu-compare')));
      await tester.pumpAndSettle();
      expect(find.text(comparisonDirectLabel), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('role-menu-rfp')));
      await tester.pumpAndSettle();
      final editor = find.byType(BuyerRfpView);
      final rfpRouter = GoRouter.of(tester.element(editor));
      expect(
        rfpRouter.routeInformationProvider.value.uri.path,
        buyerRfpRegisterPath,
      );
      expect(find.text('RFP 등록'), findsOneWidget);
      expect(find.text('제안요청서를 첨부하고 내용을 확인하세요.'), findsOneWidget);
      expect(find.text('내 RFP 목록'), findsNothing);
      await tester.tap(find.widgetWithText(TextButton, '내 RFP·발주 관리'));
      await tester.pumpAndSettle();
      expect(rfpRouter.routeInformationProvider.value.uri.path, buyerRfpListPath);
      expect(find.text('비공개 RFP와 작성 중인 문서를 확인하세요.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('role-menu-consulting')));
      await tester.pumpAndSettle();
      expect(find.text('샘플 상담 문의'), findsOneWidget);

      final router = GoRouter.of(tester.element(find.text('샘플 상담 문의')));
      router.go(WorkMenu.profile.path);
      await tester.pumpAndSettle();
      expect(find.text('이 계정에 부여된 사용기업 권한으로 이동했습니다.'), findsOneWidget);
      expect(find.text('BPO 기업 샘플'), findsOneWidget);
      expect(find.text('기업 소개 편집·공개 프로필'), findsNothing);
    },
  );

  testWidgets(
    'supplier sample closes its mobile drawer and combines independent filters',
    (tester) async {
      _resize(tester, const Size(360, 860));
      await _openSample(tester, '공급기업');
      expect(find.text('Active RFPs'), findsWidgets);
      expect(find.text('새 입찰 준비'), findsOneWidget);
      await tester.tap(find.byTooltip('업무 메뉴 열기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('role-menu-companies')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('role-menu-bids')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('role-menu-bids')), findsNothing);
      expect(find.text('나라장터 미연동 · 체험용'), findsOneWidget);
      final toggle = find.text('필터 및 정렬');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final filters = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(filters.first);
      await tester.tap(filters.first);
      await tester.pumpAndSettle();
      for (final label in ['물류운영', '제조운영', '유통운영', '의료지원', '확인필요']) {
        expect(find.text(label), findsWidgets);
      }
      await tester.tap(find.text('유통운영').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(filters.at(1));
      await tester.tap(filters.at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('근로자파견').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.textContaining('유통운영 · 근로자파견'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('지역 매장 고객안내 인력 파견'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('공고 1건'), findsOneWidget);
      final resultButton = find.widgetWithText(InkWell, '지역 매장 고객안내 인력 파견');
      await tester.ensureVisible(resultButton);
      await tester.pumpAndSettle();
      await tester.tap(resultButton);
      await tester.pumpAndSettle();
      expect(find.text('공고 목록으로'), findsOneWidget);
      expect(find.text('원문 공고 보기'), findsNothing);
      await tester.tap(find.text('공고 목록으로'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('공고 1건'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop bid cards replace their detail and prepare one workspace',
    (tester) async {
      _resize(tester, const Size(1440, 1000));
      await _openSample(tester, '공급기업');
      final menu = find.byKey(const ValueKey('role-menu-bids'));
      await tester.tap(menu);
      await tester.pumpAndSettle();
      final model = tester
          .widget<VendorBidsView>(find.byType(VendorBidsView))
          .model;
      final router = GoRouter.of(tester.element(menu));

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(find.byType(VendorBidDetailView), findsOneWidget);
      final changedTitle = find.descendant(
        of: find.byType(InkWell),
        matching: find.text('물류센터 인력운영 위탁'),
      ).first;
      await tester.ensureVisible(changedTitle);
      Focus.of(tester.element(changedTitle)).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('변경 내용'), findsOneWidget);
      expect(find.textContaining('로 변경됐습니다.'), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, vendorBidsPath);
      const title = '민원 콜센터 상담 업무위탁';
      await tap(find.widgetWithText(InkWell, title));
      expect(find.text('변경 내용'), findsNothing);
      expect(find.text('공고 요약'), findsOneWidget);
      expect(model.archiveById('sample-contact'), isNull);
      final transition = find.descendant(
        of: find.byType(VendorBidDetailView),
        matching: find.byType(TweenAnimationBuilder<double>),
      );
      expect(
        tester.widget<TweenAnimationBuilder<double>>(transition).duration,
        const Duration(milliseconds: 180),
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TweenAnimationBuilder<double>>(transition).duration,
        Duration.zero,
      );

      final start = find.text('Workspace에서 준비 시작');
      await tap(start);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/archive/sample-contact',
      );
      expect(find.text('실제 제출 기록 없음'), findsOneWidget);
      await tap(menu);
      await tap(find.widgetWithText(InkWell, title));
      await tap(start);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/archive/sample-contact',
      );
      expect(
        model.workspace.archives.where(
          (archive) => archive.id == 'sample-contact',
        ),
        hasLength(1),
      );
      expect(model.archiveById('sample-contact')!.submittedAt, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('supplier Community Q&A opens from a saved buyer preview', (
    tester,
  ) async {
    _resize(tester, const Size(1440, 950));
    final live = _AccountFixture(CompanyRole.buyer);
    await live.signOut();
    await tester.pumpWidget(
      RoleWorkspaceApp(
        repository: () async => live,
        hostedWorkflow: true,
        entryConfig: () async =>
            const EntryConfig(publicRolePreview: true, publicSourceData: true),
      ),
    );
    await tester.pumpAndSettle();
    final router = _loginRouter(tester);
    await _openRolePreview(tester, router, CompanyRole.buyer);
    router.go('${WorkMenu.vendorCommunity.path}?view=public');
    await tester.pumpAndSettle();
    expect(find.text('공급기업끼리 입찰과 운영 경험을 나누세요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('role-menu-profile')), findsNothing);
    expect(
      find.byKey(const ValueKey('role-menu-buyerCommunity')),
      findsNothing,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, '입찰·RFP'));
    await tester.pumpAndSettle();
    final location = router.routeInformationProvider.value.uri;
    expect(location.path, WorkMenu.vendorCommunity.path);
    expect(location.queryParameters, {'view': 'public', 'topic': 'bids'});
    expect(find.text('신규 BPO 기업은 입찰 참여 실적이 부족할 때 어떻게 준비하시나요?'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey(WorkMenu.inbox.path)));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, WorkMenu.inbox.path);
    expect(find.text('제출서류 체크리스트'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey(WorkMenu.history.path)));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, WorkMenu.history.path);
    expect(find.text('입찰 이력 및 보관 서류를 한곳에서 관리하세요.'), findsOneWidget);
    expect(await live.sessions.first, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an account role takes precedence over a requested direct URL', (
    tester,
  ) async {
    _resize(tester, const Size(1280, 920));
    final repo = _AccountFixture(CompanyRole.vendor);
    await repo.signOut();
    await tester.pumpWidget(RoleWorkspaceApp(repository: () async => repo));
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.text('리핏에 로그인')));
    router.go(WorkMenu.rfp.path);
    await tester.pumpAndSettle();
    expect(find.text('리핏에 로그인'), findsOneWidget);
    expect(find.text('입찰 등록'), findsNothing);
    await tester.tap(find.text('로그인'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, WorkMenu.inbox.path);
    expect(find.text('이 계정에 부여된 공급기업 권한으로 이동했습니다.'), findsOneWidget);
    expect(find.byKey(const ValueKey('role-menu-rfp')), findsNothing);
    expect(find.text('BPO 기업 샘플'), findsNothing);
  });

  testWidgets('buyer dashboard is shown only after account access resolves', (
    tester,
  ) async {
    _resize(tester, const Size(390, 844));
    final repo = _AccountFixture(CompanyRole.buyer);
    await repo.signOut();
    await tester.pumpWidget(RoleWorkspaceApp(repository: () async => repo));
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.text('리핏에 로그인')));
    router.go(WorkMenu.companies.path);
    await tester.pumpAndSettle();
    expect(find.text('리핏에 로그인'), findsOneWidget);
    expect(find.text('BPO 기업 샘플'), findsNothing);

    await tester.tap(find.text('로그인'));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      WorkMenu.companies.path,
    );
    expect(find.text('BPO 기업 샘플'), findsOneWidget);
    expect(find.text('297억 원 (40%)'), findsOneWidget);
    expect(find.byKey(const ValueKey('role-menu-inbox')), findsNothing);

    final sampleCustomer = find.text('샘플리테일 · 매장 출고·반품 처리');
    final liquidity = find.text('유동비율 · 159 %');
    expect(sampleCustomer, findsOneWidget);
    expect(liquidity, findsOneWidget);

    final financialDetails = find.text('연도별 재무표·출처');
    await _scrollAndTap(tester, financialDetails);
    expect(liquidity, findsNothing);
    await _scrollAndTap(tester, financialDetails);
    expect(liquidity, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _AccountFixture extends DemoRepository {
  _AccountFixture(CompanyRole role) : super(role: role);
  @override
  bool get isDemo => false;
}

class _LocalRoleFixture extends _AccountFixture implements LocalRoleLoginRepository {
  _LocalRoleFixture() : super(CompanyRole.buyer);

  CompanyRole? selected;

  @override
  bool get localRoleLoginAvailable => true;

  @override
  Future<void> signInAsLocalRole(CompanyRole role) async {
    selected = role;
    await createWorkspace('QA 기업', role);
    await signIn();
  }
}

Finder get _verticalPage => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .last;

Future<void> _scrollAndTap(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 150, scrollable: _verticalPage);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _resize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openSample(WidgetTester tester, String role) async {
  await tester.pumpWidget(
    RoleWorkspaceApp(
      repository: () async => throw StateError('offline fixture'),
      entryConfig: () async => const EntryConfig(showSampleEntries: true),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('로그인 없이 샘플 체험'));
  await tester.pumpAndSettle();
  expect(find.text('리핏 샘플 체험'), findsOneWidget);
  await tester.tap(find.text('$role 샘플 체험'));
  await tester.pumpAndSettle();
}

GoRouter _loginRouter(WidgetTester tester) =>
    GoRouter.of(tester.element(find.text('리핏에 로그인')));

Future<void> _openRolePreview(
  WidgetTester tester,
  GoRouter router,
  CompanyRole role, {
  bool local = false,
}) async {
  router.go('${WorkMenu.first(role).path}?entry=onboarding');
  await tester.pumpAndSettle();
  final button = find.text(local ? '로컬 테스트 업무 공간 열기' : '공개 자료 둘러보기');
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}
