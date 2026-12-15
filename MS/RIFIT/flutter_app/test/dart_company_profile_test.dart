import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_company_catalog.dart';
import 'package:rifit/company_summary/buyer_comparison.dart';
import 'package:rifit/data/dart_company_profile.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/platform_admin.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/dart_review_panel.dart';

const _filing = <String, dynamic>{
  'receipt': '20260318006285',
  'title': '사업보고서 (2025.12)',
  'filedAt': '2026-03-18',
  'url': 'https://dart.fss.or.kr/dsaf001/main.do?rcpNo=20260318006285',
};
const _year = <String, dynamic>{
  'year': 2025,
  'scope': 'CFS',
  'currency': 'KRW',
  'accounting': 'K-IFRS',
  'period': {'start': '2025-01-01', 'end': '2025-12-31'},
  'sales': 519014000000,
  'profit': 0,
  'filing': _filing,
};
const _segment = <String, dynamic>{
  'id': '010101010101010101010101',
  'field': 'contactCenter',
  'year': 2025,
  'scope': 'CFS',
  'currency': 'KRW',
  'unit': '백만원',
  'amount': 390073000000,
  'reportedValue': '390,073',
  'label': '컨택센터 서비스',
  'filing': _filing,
};
final _first = DartCompanyProfile({
  'companyId': 'qa-contact',
  'name': '효성ITX 검수 기업',
  'overview': {'name': '효성아이티엑스 주식회사', 'industry': '검수'},
  'filings': [_filing],
  'years': [
    _year,
    {..._year, 'scope': 'OFS', 'sales': 475000000000},
  ],
  'operations': [
    {'field': 'contactCenter', 'excerpt': '구축·운영 공시 사례', 'filing': _filing},
  ],
  'purposes': [
    {'field': 'staffing', 'excerpt': '근로자파견', 'filing': _filing},
  ],
  'segments': [_segment],
});
final _second = DartCompanyProfile({
  'companyId': 'qa-other',
  'name': '별도 검수 기업',
  'filings': [_filing],
  'years': [
    {..._year, 'scope': 'OFS', 'sales': 10000000000, 'profit': null},
  ],
});

class _Buyer extends DemoRepository implements DartCompanyRepository {
  _Buyer() : super(role: CompanyRole.buyer);
  final authorizations = <List<String>>[];

  @override
  bool get isDemo => false;

  @override
  Future<List<DartCompanyProfile>> approvedDartCompanies() async => [
    _first,
    _second,
  ];

  @override
  Future<int?> authorizeDartComparison(String field, List<String> ids) async {
    authorizations.add([field, ...ids]);
    return 2;
  }
}

void _resize(WidgetTester tester, double width) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'approved segment money keeps its disclosed scope and zero is a value',
    () {
      final company = ComparisonCompany.fromDart(_first);
      expect(
        company.dartProfile!.reference!.sameBasis(_second.reference!),
        isFalse,
      );
      expect(
        ComparisonMetric.profit.displayApproved(
          company,
          RevenueField.contactCenter,
        ),
        '0.00',
      );
      expect(
        ComparisonMetric.fieldSales.displayApproved(
          company,
          RevenueField.contactCenter,
        ),
        '3900.73',
      );
      expect(
        ComparisonMetric.fieldShare.displayApproved(
          company,
          RevenueField.contactCenter,
        ),
        '비중 기준 미확인',
      );
      expect(_first.reportedSegment('contactCenter')!['label'], '컨택센터 서비스');
    },
  );

  test(
    'two disclosed items qualify for sector search without adding their shares',
    () {
      final profile = DartCompanyProfile({
        ..._first.data,
        'segments': [
          _segment,
          {..._segment, 'label': '일반컨택센터사업'},
        ],
      });
      final company = BuyerCompanyRecord.fromDart(profile);
      expect(company.hasFieldRevenue(RevenueField.contactCenter), isTrue);
      expect(company.revenueShare(RevenueField.contactCenter), isNull);
      expect(profile.reportedSegment('contactCenter'), isNull);
    },
  );

  for (final width in [1440.0, 390.0]) {
    testWidgets(
      'buyer opens an approved company and switches scope at ${width.toInt()}px',
      (tester) async {
        _resize(tester, width);
        final repo = _Buyer();
        await repo.signIn();
        await tester.pumpWidget(RoleWorkspaceApp(repository: () async => repo));
        await tester.pumpAndSettle();
        final nameSearch = find.byKey(const ValueKey('buyer-company-name'));
        await tester.enterText(nameSearch, '효성');
        await _press(tester, find.text('검색'));
        await _press(tester, find.text('효성ITX 검수 기업'));
        expect(nameSearch, findsNothing);
        expect(find.text('OpenDART · 관리자 검토 완료'), findsOneWidget);
        await _press(tester, find.text('별도 기준'));
        expect(find.text('4750.00억 원'), findsNWidgets(2));
        await _press(tester, find.text('연결 기준'));
        expect(find.text('0.00억 원'), findsNWidgets(2));
        final detailScroll = find
            .byKey(const PageStorageKey('dart-company-qa-contact'))
            .descendantScroll();
        await tester.scrollUntilVisible(
          find.text('재무 출처 및 결산기간'),
          210,
          scrollable: detailScroll,
        );
        await _press(tester, find.text('재무 출처 및 결산기간'));
        expect(find.textContaining('2025-01-01 ~ 2025-12-31'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.textContaining('390,073 백만원'),
          270,
          scrollable: detailScroll,
        );
        expect(find.text('컨택센터 서비스'), findsOneWidget);
        expect(find.textContaining('상담 인력 운영 전용 매출'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('검색 결과로 돌아가기'),
          -280,
          scrollable: detailScroll,
        );
        await _press(tester, find.text('검색 결과로 돌아가기'));
        expect(tester.widget<TextField>(nameSearch).controller!.text, '효성');
        expect(find.text('효성ITX 검수 기업'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'approved comparison requires the existing usage check and flags incompatible scopes',
    (tester) async {
      _resize(tester, 1440);
      final repo = _Buyer();
      await repo.signIn();
      await tester.pumpWidget(RoleWorkspaceApp(repository: () async => repo));
      await tester.pumpAndSettle();
      final menu = find.text('기업정보 대시보드').first;
      GoRouter.of(tester.element(menu)).go(comparisonDirectPath);
      await tester.pumpAndSettle();
      await _press(tester, find.text('업체 선택'));
      for (final id in ['qa-contact', 'qa-other']) {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('comparison-add-$id')),
          260,
          scrollable: find
              .byKey(const PageStorageKey(comparisonDirectPath))
              .descendantScroll(),
        );
        await _press(tester, find.byKey(ValueKey('comparison-add-$id')));
      }
      await tester.scrollUntilVisible(
        find.text('공시 비교 보기'),
        220,
        scrollable: find
            .byKey(const PageStorageKey(comparisonDirectPath))
            .descendantScroll(),
      );
      expect(repo.authorizations, isEmpty);
      await _press(tester, find.text('공시 비교 보기'));
      expect(repo.authorizations.single, [
        'logistics',
        'qa-contact',
        'qa-other',
      ]);
      expect(find.textContaining('공시 기준이 다르거나 미확인'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'admin preview publishes only the checked disclosure components',
    (tester) async {
      _resize(tester, 390);
      Json? payload;
      final store = PlatformAdminStore((_, [data = const {}]) async {
        if (data['action'] == 'publish') payload = data;
        return {
          'configured': true,
          'corpCode': '00991001',
          'state': 'pending',
          'revision': 'test-revision',
          'pending': {
            'overview': {'name': '검수 법인'},
            'years': [_year],
            'segments': [_segment],
          },
        };
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DartReviewPanel(companyId: 'qa-contact', store: store),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, '검토한 DART 자료 공개'),
            )
            .onPressed,
        isNull,
      );
      await _press(tester, find.text('컨택센터 서비스 · 컨택센터'));
      await _press(tester, find.text('원문, 결산 기준과 선택 자료의 공개 범위를 검토했습니다.'));
      await _press(tester, find.text('검토한 DART 자료 공개'));
      expect(payload?['segments'], [_segment['id']]);
      expect(payload?['sameBasisSegments'], isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}

extension on Finder {
  Finder descendantScroll() =>
      find.descendant(of: this, matching: find.byType(Scrollable)).first;
}
