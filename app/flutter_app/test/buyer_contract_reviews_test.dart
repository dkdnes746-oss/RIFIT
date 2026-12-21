import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_company_catalog.dart';
import 'package:rifit/company_summary/buyer_comparison.dart';
import 'package:rifit/data/buyer_contract_reviews.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/workspace_preview_storage.dart';
import 'package:rifit/ui/buyer_contract_reviews_view.dart';

void main() {
  final longName = List.filled(5, '가상 공급기업 장기 운영 사례').join(' ');
  final longText = List.filled(
    12,
    '현장별 운영 시간에 맞춰 입고 물량과 작업 인력을 조정했습니다.',
  ).join(' ');
  const standard = ContractReview(
    id: 'standard',
    supplierName: '가상 공급기업',
    work: '입고 검수와 재고 관리',
    startMonth: '2025-01',
    endMonth: '2025-12',
    strengths: '입고 마감 준수',
    cautions: '성수기 인력 확인',
    intent: ReviewIntent.yes,
    status: ReviewStatus.published,
  );
  final long = ContractReview(
    id: 'long',
    supplierName: longName,
    work: standard.work,
    startMonth: standard.startMonth,
    endMonth: standard.endMonth,
    strengths: longText,
    cautions: standard.cautions,
    status: ReviewStatus.published,
  );
  const missing = ContractReview(
    id: 'missing',
    supplierName: '가상 공급기업',
    startMonth: '2025-01',
    work: ' ',
    status: ReviewStatus.published,
  );
  for (final width in [1440.0, 360.0]) {
    for (final row in [standard, long, missing]) {
      testWidgets('comparison review card ${row.id} at $width', (tester) async {
        tester.view.physicalSize = Size(width, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final sample = row.id == standard.id;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BuyerContractReviewsView(
                store: _ReviewFixture(rows: [row]),
                location: Uri.parse('/work/buyer/contracts'),
                buyerName: '가상 사용기업',
                sample: sample,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final title = find.text(row.supplierName);
        final period = find.text('계약기간');
        final strengths = find.text('장점');
        final cautions = find.text('단점');
        expect(find.text('샘플'), sample ? findsOneWidget : findsNothing);
        expect(find.text('동일 업무 재이용 의향'), findsNothing);
        expect(find.text('기타 의견'), findsOneWidget);

        final companyRect = tester.getRect(title);
        final periodRect = tester.getRect(period);
        final strengthsRect = tester.getRect(strengths);
        final cautionsRect = tester.getRect(cautions);
        if (width == 360) {
          expect(periodRect.top, greaterThan(companyRect.bottom));
          expect(cautionsRect.top, greaterThan(strengthsRect.bottom));
          expect(cautionsRect.left, closeTo(strengthsRect.left, 1));
        } else {
          expect(periodRect.left, greaterThan(companyRect.left));
          expect(cautionsRect.left, greaterThan(strengthsRect.left));
          expect(cautionsRect.top, closeTo(strengthsRect.top, 1));
        }
        if (row == missing) {
          expect(find.text('2025.01 ~ 미기재'), findsOneWidget);
          expect(find.text('미기재'), findsNWidgets(4));
        } else {
          expect(find.text('2025.01 ~ 2025.12'), findsOneWidget);
        }
        if (row == long) {
          expect(tester.widget<Text>(find.text(longName)).maxLines, isNull);
          expect(tester.widget<Text>(find.text(longText)).maxLines, isNull);
          expect(tester.getRect(find.text(longText)).height, greaterThan(60));
        }
        final bodyScrollable = find.descendant(
          of: find.byType(ListView),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        );
        expect(
          tester.state<ScrollableState>(bodyScrollable).position.axis,
          Axis.vertical,
        );
        await tester.scrollUntilVisible(
          find.text('상세 보기'),
          260,
          scrollable: bodyScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('상세 보기').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [1440.0, 390.0]) {
    testWidgets('review details preserve company and field at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _ReviewFixture();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: BuyerContractReviewLink(
                supplierId: logisticsComparisonA.id,
                field: RevenueField.logistics,
              ),
            ),
          ),
          GoRoute(
            path: '/work/buyer/contracts',
            builder: (context, state) => Scaffold(
              body: BuyerContractReviewsView(
                store: store,
                location: state.uri,
                buyerName: '비공개 가상 구매사',
                sample: true,
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('이 기업 계약후기 보기'));
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.queryParameters, {
        'supplier': logisticsComparisonA.id,
        'field': 'logistics',
      });
      expect(find.text('1건 · 최신순'), findsOneWidget);
      expect(find.text('원무 운영 사례'), findsNothing);
      expect(find.text('다른 업체의 물류 사례'), findsNothing);
      final detail = find.text('상세 보기');
      if (width == 390) {
        await tester.drag(find.byType(ListView), const Offset(0, -520));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(detail);
      await tester.pumpAndSettle();
      await tester.tap(detail);
      await tester.pumpAndSettle();
      expect(find.text('계약후기 상세'), findsOneWidget);
      expect(
        router.routeInformationProvider.value.uri.queryParameters['review'],
        'matching',
      );
      final panel = tester.getRect(
        find.byKey(const ValueKey('contract-review-panel')),
      );
      expect(panel.right, closeTo(width, 1));
      expect(panel.width, closeTo(width == 390 ? 390 : 552, 1));
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.text('1건 · 최신순'), findsOneWidget);
      expect(detail.hitTestable(), findsOneWidget);
      final list = router.routeInformationProvider.value.uri;
      await tester.tap(detail);
      await tester.pumpAndSettle();
      router.go(list.toString());
      await tester.pumpAndSettle();
      expect(find.text('계약후기 상세'), findsNothing);
      expect(detail.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a buyer searches suppliers and can register a review for an outside supplier after confirming direct use',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = PreviewContractReviewStore(
        WorkspacePreviewStorage(CompanyRole.buyer),
        '비공개 가상 구매사',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BuyerContractReviewsView(
              store: store,
              location: Uri.parse('/work/buyer/contracts'),
              buyerName: '비공개 가상 구매사',
              sample: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> fill(String label, String content) async {
        final target = find.widgetWithText(TextFormField, label);
        await tester.ensureVisible(target);
        await tester.enterText(target, content);
        await tester.pumpAndSettle();
      }

      expect(find.text('아직 등록된 계약후기가 없습니다'), findsOneWidget);
      await tap('후기 작성');
      final search = find.widgetWithText(TextField, '이용한 공급기업명 검색');
      await tester.enterText(search, '샘플물류 A');
      await tester.pumpAndSettle();
      await tap(logisticsComparisonA.name);
      expect(find.text('선택한 공급기업'), findsOneWidget);
      await tap('변경');
      await tester.enterText(search, '가상 외부 공급기업');
      await tester.pumpAndSettle();
      expect(find.text('검색 결과가 없습니다.'), findsOneWidget);
      await tap('검색 목록에 없는 업체 직접 입력');
      expect(find.text('직접 입력한 공급기업'), findsOneWidget);
      await tap('다음');
      await fill('맡긴 업무', '가상 테스트 입고 검수');
      await fill('장점', '가상 사례 인수인계');
      await fill('단점', '지원 근무 조건 확인');
      await fill('계약 시작월', '2025-01');
      await fill('계약 종료월', '2025-12');
      await fill('기타 의견 (선택)', '주간 운영 회의 진행');
      await tap('미리보기');
      expect(find.text('3/3 · 02 · 비교형 카드 미리보기'), findsOneWidget);
      expect(find.text('2025.01 ~ 2025.12'), findsOneWidget);
      expect(find.text('주간 운영 회의 진행'), findsOneWidget);
      expect(find.text('이용 관계 확인'), findsNothing);
      final consent = tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, '작성 기업명 공개에 동의합니다 · 비공개 가상 구매사'),
      );
      expect(consent.value, false);
      final register = find.widgetWithText(FilledButton, '등록');
      expect(tester.widget<FilledButton>(register).onPressed, isNull);
      await tap('임시저장');
      expect((await store.list(mine: true)).single.status, ReviewStatus.draft);

      await tap('후기 수정');
      await tap('다음');
      await tap('미리보기');
      await tap('우리 회사가 직접 이용한 업체에 대한 후기입니다');
      expect(tester.widget<FilledButton>(register).onPressed, isNotNull);
      await tap('등록');
      final pending = (await store.list(mine: true)).single;
      expect(pending.status, ReviewStatus.pending);
      expect(pending.authorLabel, '사용기업');
      expect(pending.externalSupplier, true);
      expect(pending.supplierName, '가상 외부 공급기업');
      expect(pending.directUseConfirmed, true);
      expect(pending.otherOpinion, '주간 운영 회의 진행');
      await tap('공개 후기');
      expect(find.text('아직 등록된 계약후기가 없습니다'), findsOneWidget);
      expect(find.text('가상 테스트 입고 검수'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

class _ReviewFixture implements ContractReviewStore {
  _ReviewFixture({this.rows});

  final List<ContractReview>? rows;

  @override
  Future<List<ReviewSupplier>> catalog() async => [
    (id: logisticsComparisonA.id, name: logisticsComparisonA.name),
  ];

  @override
  Future<List<ContractReview>> list({required bool mine}) async =>
      rows ??
      [
        ContractReview(
          id: 'matching',
          supplierId: logisticsComparisonA.id,
          supplierName: logisticsComparisonA.name,
          field: RevenueField.logistics,
          work: '물류센터 운영 사례',
          status: ReviewStatus.published,
        ),
        ContractReview(
          id: 'other-work',
          supplierId: logisticsComparisonA.id,
          supplierName: logisticsComparisonA.name,
          field: RevenueField.healthcare,
          work: '원무 운영 사례',
          status: ReviewStatus.published,
        ),
        ContractReview(
          id: 'other-supplier',
          supplierId: buyerComparisonCatalog[1].id,
          supplierName: buyerComparisonCatalog[1].name,
          field: RevenueField.logistics,
          work: '다른 업체의 물류 사례',
          status: ReviewStatus.published,
        ),
      ];

  @override
  Future<void> save(ContractReview review, String action) async {}
}
