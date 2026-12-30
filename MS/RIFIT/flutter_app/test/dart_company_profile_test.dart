import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_company_catalog.dart';
import 'package:rifit/company_summary/buyer_comparison.dart';
import 'package:rifit/company_summary/data.dart' show summaryWholeNumber;
import 'package:rifit/data/dart_company_profile.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/platform_admin.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/buyer_comparison_table.dart';
import 'package:rifit/ui/dart_company_summary.dart';
import 'package:rifit/ui/dart_review_panel.dart';
import 'package:rifit/ui/pdf_download_button.dart';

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
  test('whole numbers group thousands after rounding', () {
    expect(summaryWholeNumber(999.5), '1,000');
    expect(summaryWholeNumber(-1234567.8), '-1,234,568');
    expect(summaryWholeNumber(0), '0');
  });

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
        ComparisonMetric.fieldSales.displayApproved(
          company,
          RevenueField.contactCenter,
          wholeNumbers: true,
        ),
        '3,901',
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

  for (final width in [1040.0, 390.0]) {
    testWidgets(
      'comparison keeps disclosure evidence in company rows at $width',
      (tester) async {
        _resize(tester, width);
        final second = DartCompanyProfile({
          ..._second.data,
          'years': [
            {..._year, 'scope': 'OFS'},
          ],
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: BuyerComparisonTable(
                  companies: [
                    ComparisonCompany.fromDart(_first),
                    ComparisonCompany.fromDart(second),
                  ],
                  field: RevenueField.contactCenter,
                  onOpen: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('2025년 별도 재무 · 컨택센터'), findsOneWidget);
        final evidence = find.byKey(
          const ValueKey('comparison-evidence-qa-contact'),
        );
        expect(
          find.descendant(of: evidence, matching: find.text('연결')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: evidence, matching: find.text('원문 보기')),
          findsOneWidget,
        );
        expect(find.text('컨택센터 서비스 3,901억 원'), findsOneWidget);
        if (width < 500) {
          final fixed = find.byKey(const ValueKey('comparison-fixed-column'));
          final x = tester.getTopLeft(fixed).dx;
          final supplier = find.byKey(
            const ValueKey('comparison-open-qa-contact'),
          );
          final start = tester.getTopLeft(supplier).dx;
          await _press(tester, find.byTooltip('다음 업체'));
          expect(tester.getTopLeft(supplier).dx, lessThan(start));
          expect(tester.getTopLeft(fixed).dx, x);
          await _press(tester, find.byTooltip('이전 업체'));
          expect(tester.getTopLeft(supplier).dx, closeTo(start, .1));
        }
        expect(
          find.byKey(const ValueKey('comparison-horizontal-scroll')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('charts preserve a missing fiscal year and reported zero', (
    tester,
  ) async {
    _resize(tester, 360);
    final profile = DartCompanyProfile({
      ..._first.data,
      'years': [
        _year,
        {..._year, 'year': 2023, 'sales': 500000000000, 'profit': 100000000},
      ],
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DartCompanySummary(profile: profile),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('PDF 다운로드'), findsOneWidget);
    expect(find.text('대표자'), findsNothing);
    await _press(tester, find.text('기업 기본 정보'));
    expect(find.text('대표자'), findsOneWidget);
    await _press(tester, find.text('기업 기본 정보'));
    expect(find.text('대표자'), findsNothing);
    expect(find.text('2024년'), findsNWidgets(2));
    expect(find.text('0'), findsOneWidget);
    expect(find.text('미확인'), findsAtLeastNWidgets(2));
    expect(find.text('5,190'), findsOneWidget);
    expect(find.text('5,000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'financial sources reopen after the dashboard saves its scroll position',
    (tester) async {
      _resize(tester, 390);
      final bucket = PageStorageBucket();
      Widget page(Widget child) => MaterialApp(
        home: Scaffold(
          body: PageStorage(
            bucket: bucket,
            child: KeyedSubtree(
              key: const PageStorageKey('/work/buyer/companies'),
              child: child,
            ),
          ),
        ),
      );

      const marker = Text('dashboard scroll state');
      await tester.pumpWidget(page(marker));
      bucket.writeState(tester.element(find.byWidget(marker)), 283.333);

      final summary = SingleChildScrollView(
        child: DartCompanySummary(profile: _first),
      );
      await tester.pumpWidget(page(summary));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final sources = find.text('재무 출처 및 결산기간');
      await _press(tester, sources);
      expect(find.textContaining('2025-01-01 ~ 2025-12-31'), findsOneWidget);

      await tester.pumpWidget(page(marker));
      bucket.writeState(tester.element(find.byWidget(marker)), 310.0);
      await tester.pumpWidget(page(summary));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(sources, findsOneWidget);
      expect(find.textContaining('2025-01-01 ~ 2025-12-31'), findsOneWidget);
    },
  );

  testWidgets(
    'Hyosung shows the approved consolidated opinion on screen and in the PDF',
    (tester) async {
      _resize(tester, 390);
      await tester.runAsync(() async {
        final font = FontLoader('NotoSansKR')
          ..addFont(rootBundle.load('assets/fonts/NotoSansKR-Variable.ttf'));
        await font.load();
      });
      const annualFiling = {
        'receipt': '20260318001001',
        'title': '사업보고서 (2025.12)',
        'filedAt': '2026-03-18',
        'url': 'https://dart.fss.or.kr/dsaf001/main.do?rcpNo=20260318001001',
      };
      final profile = DartCompanyProfile({
        ..._first.data,
        'companyId': hyosungItxProfileId,
        'name': '효성ITX',
        'years': [
          for (final (year, sales, profit) in [
            (2025, 519013909878, 18958791370),
            (2024, 506354423294, 18749635222),
            (2023, 503774955158, 19190293316),
          ])
            {
              ..._year,
              'year': year,
              'sales': sales,
              'profit': profit,
              'filing': annualFiling,
            },
          {..._year, 'scope': 'OFS'},
        ],
        'segments': [
          {..._segment, 'share': 75.1565598871, 'filing': annualFiling},
        ],
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'NotoSansKR'),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DartCompanySummary(profile: profile),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pdf = find.byType(PdfDownloadButton);
      final opinion = tester
          .widget<PdfDownloadButton>(pdf)
          .report()
          .sections
          .last;
      expect(opinion.title, '종합 의견 · 2023~2025년 연결 공시 기준');
      expect(opinion.paragraphs, hasLength(3));
      expect(opinion.paragraphs[0], contains('3,901억 원으로 전사 매출의 75%'));
      expect(opinion.paragraphs[1], contains('5,038억 → 5,064억 → 5,190억 원'));
      expect(opinion.paragraphs[2], contains('62억 원에서 29억 원'));
      for (final paragraph in opinion.paragraphs) {
        expect(find.text(paragraph, findRichText: true), findsOneWidget);
      }
      expect(find.text('발주 전 확인'), findsNothing);

      await _press(tester, find.text('별도 기준'));
      final standalone = tester.widget<PdfDownloadButton>(pdf).report();
      expect(standalone.sections[1].title, contains('별도 기준'));
      expect(standalone.sections.last.paragraphs, opinion.paragraphs);
      expect(find.text('2023~2025년 연결 공시 기준'), findsOneWidget);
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
        await _press(tester, find.text('내 업무 공간 열기'));
        final nameSearch = find.byKey(const ValueKey('buyer-company-name'));
        await tester.enterText(nameSearch, '효성');
        await _press(tester, find.text('검색'));
        await _press(tester, find.text('효성아이티엑스(주)'));
        expect(nameSearch, findsNothing);
        expect(find.text('효성아이티엑스(주)'), findsOneWidget);
        expect(find.text('OpenDART · 관리자 검토 완료'), findsOneWidget);
        await _press(tester, find.text('별도 기준'));
        expect(find.text('4,750억 원'), findsNWidgets(2));
        await _press(tester, find.text('연결 기준'));
        expect(find.text('0억 원'), findsNWidgets(2));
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
        expect(find.text('효성아이티엑스(주)'), findsOneWidget);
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
      await _press(tester, find.text('내 업무 공간 열기'));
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
