import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_comparison.dart';
import 'package:rifit/data/dart_company_profile.dart';
import 'package:rifit/data/trade_relations.dart';
import 'package:rifit/ui/dart_company_summary.dart';

Map<String, Object?> posting(
  String id, {
  String publisher = hyosungItxProfileId,
  String workKey = 'billing',
  String? date,
  String? url,
  String evidence = 'searchCandidate',
}) => {
  'publisherCompanyId': publisher,
  'customerKey': 'fictional-client',
  'customerName': '가상 고객사',
  'workKey': workKey,
  'work': workKey == 'billing' ? '납부 상담' : '신청 안내',
  'field': workKey == 'billing' ? 'contactCenter' : null,
  'url': url ?? 'https://www.albamon.com/jobs/detail/$id',
  'postedOn': date,
  'evidence': evidence,
};

void main() {
  final combined = {
    'companyId': hyosungItxProfileId,
    'postings': [
      posting('123', date: '2026-12-19'),
      {
        ...posting('124', date: '2026-12-21', evidence: 'postingDetail'),
        'customerLegalName': '주식회사 가상 고객사',
      },
      posting(
        '123',
        date: '2026-12-22',
        url: 'https://www.albamon.com/jobs/detail/123?ng=1',
      ),
      {
        ...posting(
          '125',
          workKey: 'signup',
          date: '2026-02-30',
          evidence: 'identityUnconfirmed',
        ),
        'customerLegalName': '주식회사 다른 기업',
      },
      posting('126', publisher: 'different-company', date: '2026-12-23'),
      posting('127', url: 'https://example.com/jobs/detail/127'),
    ],
  };

  test(
    'trade relations keep distinct sources per work and isolate the publisher',
    () {
      final rows = parseTradeRelations(
        combined,
        companyId: hyosungItxProfileId,
      );
      expect(rows.map((row) => row.postingId), ['124', '125']);
      expect(rows.map((row) => row.displayName), ['(주)가상 고객사', '가상 고객사']);
      expect(rows[0].postedOn, '2026-12-21');
      expect(rows[0].sources.map((source) => source['postingId']), [
        '124',
        '123',
      ]);
      expect(rows[0].sources.last['postedOn'], '2026-12-22');
      expect(rows[1].postedOn, isNull);
      expect(rows[1].fieldLabel, '분류 미확인');
      expect(
        parseTradeRelations(combined, companyId: 'different-company'),
        isEmpty,
      );
      expect(
        parseTradeRelations(
          combined,
          companyId: hyosungItxProfileId,
        ).map((row) => row.postingId),
        rows.map((row) => row.postingId),
      );
    },
  );

  for (final width in [1440.0, 360.0]) {
    testWidgets(
      'trade relations arrange rows and preserve source information at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const longWork = '새로운 이용 신청에 필요한 서류와 접수 절차에 대한 전화 상담';
        final rows = parseTradeRelations({
          ...combined,
          'postings': [
            ...combined['postings'] as List<Map<String, Object?>>,
            {...posting('128', workKey: 'another-work'), 'work': longWork},
          ],
        }, companyId: hyosungItxProfileId);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TradeRelationsSection(rows: rows),
              ),
            ),
          ),
        );
        expect(find.text('거래업체 현황'), findsOneWidget);
        expect(find.text('컨택센터'), findsOneWidget);
        expect(find.text('분류 미확인'), findsNothing);
        expect(find.text('신청 안내'), findsOneWidget);
        expect(find.text('법인 미확인'), findsOneWidget);
        expect(find.textContaining('채용공고 4건을 3개 항목'), findsOneWidget);
        expect(find.byType(DartExternalLink), findsNWidgets(2));
        final names = find.text('가상 고객사');
        expect(names, findsNWidgets(2));
        final first = tester.getTopLeft(find.text('(주)가상 고객사'));
        final second = tester.getTopLeft(names.at(0));
        final third = tester.getTopLeft(names.at(1));
        if (width == 360) {
          expect(second.dx, first.dx);
          expect(second.dy, greaterThan(first.dy));
        } else {
          expect(second.dy, first.dy);
          expect(second.dx, greaterThan(first.dx));
        }
        expect(third.dx, first.dx);
        expect(third.dy, greaterThan(second.dy));
        expect(tester.getRect(find.text(longWork)).right, lessThan(width));
        final sources = find.text('출처 2건');
        await tester.ensureVisible(sources);
        await tester.tap(sources);
        await tester.pumpAndSettle();
        expect(find.text('공고일 2026-12-21'), findsOneWidget);
        expect(find.text('공고일 2026-12-22'), findsOneWidget);
        expect(find.byType(DartExternalLink), findsNWidgets(4));
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'review sources are isolated by profile and keep required identifiers',
    () {
      const other = 'dart-00300520';
      final data = {
        'companies': {
          hyosungItxProfileId: combined,
          other: {
            'companyId': other,
            'postings': [
              posting(
                '123',
                publisher: other,
                url: 'https://m.saramin.co.kr/job-search/view?rec_idx=123&tracking=1',
              ),
              posting(
                '124',
                publisher: other,
                workKey: 'case',
                url: 'https://webzine.samkoo.com/page/vol04/04.html',
                evidence: 'officialCase',
              ),
              posting(
                '126',
                publisher: other,
                workKey: 'invalid',
                url: 'https://m.saramin.co.kr/job-search/view?rec_idx=not-a-number',
              ),
            ],
          },
        },
      };
      expect(
        parseTradeRelations(data, companyId: hyosungItxProfileId).length,
        2,
      );
      final rows = parseTradeRelations(data, companyId: other);
      expect(rows.map((row) => row.evidence), [
        TradeEvidence.officialCase,
        TradeEvidence.searchCandidate,
      ]);
      expect(rows.last.postingId, '123');
      expect(rows.last.source?.queryParameters, {'rec_idx': '123'});
      expect(
        parseTradeRelations(data, companyId: 'unrelated-company'),
        isEmpty,
      );
    },
  );

  testWidgets('each DART dashboard requests only its own trade relations', (
    tester,
  ) async {
    final requested = <String>[];
    Future<List<TradeRelation>> load(String id) async {
      requested.add(id);
      return id == 'another-company'
          ? [
              TradeRelation.fromReview({
                'customerName': '(주)가상 거래처',
                'work': '입고 검수',
                'field': 'logistics',
                'evidence': 'hiring',
              }),
            ]
          : [];
    }

    Future<void> open(String id) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DartCompanySummary(
                profile: DartCompanyProfile({'companyId': id}),
                loadTradeRelations: load,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open(hyosungItxProfileId);
    expect(find.text('채용공고에서 확인된 고객사 정보가 없습니다'), findsOneWidget);
    await open('another-company');
    expect(find.text('거래업체 현황'), findsOneWidget);
    expect(find.text('(주)가상 거래처'), findsOneWidget);
    await open('future-company');
    expect(find.text('채용공고에서 확인된 고객사 정보가 없습니다'), findsOneWidget);
    expect(find.text('(주)가상 거래처'), findsNothing);
    expect(requested, [
      hyosungItxProfileId,
      'another-company',
      'future-company',
    ]);
    expect(tester.takeException(), isNull);
  });
}
