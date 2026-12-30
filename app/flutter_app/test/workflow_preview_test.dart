import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_comparison.dart';
import 'package:rifit/company_summary/contact_center_opinion.dart';
import 'package:rifit/company_summary/pdf_report.dart';
import 'package:rifit/data/buyer_qa.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/public_workspace_repository.dart';
import 'package:rifit/data/vendor_bids.dart';
import 'package:rifit/data/vendor_qa_preview.dart';
import 'package:rifit/data/vendor_workspace.dart';
import 'package:rifit/data/workspace_preview_storage.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/pdf_download_button.dart';
import 'package:rifit/ui/buyer_compare_view.dart';
import 'package:rifit/ui/buyer_qa_view.dart';

const _notice = VendorBidNotice(
  id: 'preview-persistence-fixture',
  kind: BidKind.private,
  title: '구비서류가 명시된 검수 공고',
  agency: '검수 발주처',
  field: '물류 운영',
  engagement: '도급',
  status: VendorBidStatus.open,
  requiredDocuments: ['입찰참가신청서', '사업자등록증'],
  sample: true,
);

class _Catalog extends DemoRepository {
  _Catalog(WorkspacePreviewStorage storage)
    : super(role: CompanyRole.vendor, previewStorage: storage);

  @override
  Future<VendorBidNotice> vendorBidDetail(BidKind kind, String id) async =>
      _notice;
}

void main() {
  testWidgets(
    'public workspace opens Hyosung and shows all three contact center opinions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const companies = ['효성ITX', 'KT is', 'KT CS'];
      const annualFilings = [
        ('20260318001001', 518102833803, 18957975438),
        ('20260323001433', 588759964114, 24740241685),
        ('20260323000707', 671592600322, 19070760793),
      ];
      await tester.pumpWidget(
        RoleWorkspaceApp(
          repository: () async => throw StateError('offline fixture'),
          entryConfig: () async => const EntryConfig(
            publicRolePreview: true,
            publicSourceData: true,
          ),
          publishedRepository: ({required role}) => PublicWorkspaceRepository(
            role: role,
            load: () async => {
              'schema': 1,
              'profiles': [
                for (final (index, name) in companies.indexed)
                  {
                    'companyId': contactCenterComparisonProfileIds[index],
                    'name': name,
                    'publicSource': true,
                    'years': [
                      {
                        'year': 2025,
                        'scope': 'OFS',
                        'currency': 'KRW',
                        'accounting': 'K-IFRS',
                        'period': {'start': '2025-01-01', 'end': '2025-12-31'},
                        'filing': {'receipt': annualFilings[index].$1},
                        'sales': annualFilings[index].$2,
                        'profit': annualFilings[index].$3,
                      },
                    ],
                  },
              ],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final accessRouter = GoRouter.of(tester.element(find.text('리핏에 로그인')));
      accessRouter.go('${WorkMenu.companies.path}?entry=onboarding');
      await tester.pumpAndSettle();
      await tester.tap(find.text('공개 자료 둘러보기'));
      await tester.pumpAndSettle();
      expect(find.text('효성ITX'), findsOneWidget);
      expect(find.text('기업 검색'), findsOneWidget);
      expect(find.text('BPO 기업 샘플'), findsNothing);
      PdfReport selectedReport() => tester
          .widget<PdfDownloadButton>(find.byType(PdfDownloadButton))
          .report();
      final standalone = selectedReport();
      expect(standalone.subject, '효성ITX');
      expect(standalone.sections[1].title, contains('별도 기준'));
      expect(standalone.sections[1].rows.single, contains('5,181억 원'));
      final consolidatedTab = find.text('연결 기준');
      await tester.ensureVisible(consolidatedTab);
      await tester.tap(consolidatedTab);
      await tester.pumpAndSettle();
      final consolidated = selectedReport();
      expect(consolidated.sections[1].title, contains('연결 기준'));
      expect(consolidated.sections[1].rows, isEmpty);

      await tester.tap(find.byKey(const ValueKey('role-menu-compare')));
      await tester.pumpAndSettle();
      expect(find.text('3/3곳 선택'), findsOneWidget);
      expect(find.text('3개 업체 핵심 지표'), findsOneWidget);
      for (final name in companies) {
        expect(find.byTooltip('$name 제거'), findsOneWidget);
      }
      final comparison = selectedReport();
      expect(comparison.sections.first.columns.skip(1), companies);
      expect(
        comparison.sections.last.title,
        contains('$ktCsLegalName 조건부 우선 검토'),
      );
      await tester.runAsync(() async {
        for (final report in [standalone, comparison]) {
          final bytes = await buildPdfReport(report);
          expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        }
      });

      final opinions = [
        find.text('$ktIsLegalName 우선 검토'),
        find.text('$hyosungItxLegalName 우선 검토'),
        find.text('$ktCsLegalName 조건부 우선 검토'),
      ];
      final scroll = find
          .descendant(
            of: find.byType(BuyerCompareView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(opinions.first, 350, scrollable: scroll);
      for (final opinion in opinions) {
        await tester.ensureVisible(opinion);
        expect(opinion, findsOneWidget);
      }
      expect(find.text('적자 전환 → 흑자 전환'), findsOneWidget);
      expect(find.text('506 → 613 → 362'), findsOneWidget);
      expect(find.text('651 → 889 → 777'), findsOneWidget);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(
        find.text('성장률 2024 → 2025  ·  현금 2023 → 2024 → 2025'),
        findsOneWidget,
      );
      for (final opinion in opinions) {
        await tester.ensureVisible(opinion);
        expect(opinion, findsOneWidget);
      }
      expect(tester.takeException(), isNull);

      final remove = find.byTooltip('KT CS 제거');
      await tester.scrollUntilVisible(remove, -580, scrollable: scroll);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('2/3곳 선택'), findsOneWidget);
      expect(
        selectedReport().sections.first.columns.skip(1),
        companies.take(2),
      );
      for (final opinion in opinions) {
        expect(opinion, findsNothing);
      }
    },
  );

  test(
    'saved bid, imported requirements, attachment and review reopen together',
    () async {
      final storage = WorkspacePreviewStorage(CompanyRole.vendor);
      final repository = _Catalog(storage);
      await repository.saveNotice(_notice, true);
      expect((await repository.bookmarkedNotices()).single.id, _notice.id);
      final id = await repository.prepareNotice(_notice);
      expect(await repository.prepareNotice(_notice), id);
      final bytes = Uint8List.fromList('%PDF-example'.codeUnits);
      final file = await repository.uploadVendorDocument(
        id,
        '등록 서류.pdf',
        FileKind.other,
        bytes,
      );
      await repository.updateVendorWorkflow(id, 'attach', {
        'id': 'notice-0',
        'path': file.path,
      });
      await repository.updateVendorWorkflow(id, 'review', {
        'id': 'notice-0',
        'checked': true,
        'complete': true,
      });

      final reopened = _Catalog(storage);
      final workspace = await reopened.loadWorkspace();
      expect(workspace.saved, contains(_notice.id));
      final plan = RfpWorkspacePlan(
        await reopened.loadArchive(workspace.organization!.id, id),
      );
      expect(plan.agency, _notice.agency);
      expect(plan.current.map((item) => item.title), _notice.requiredDocuments);
      expect(plan.current.first.attachment, file.path);
      expect(plan.current.first.status, RfpStatus.complete);
      expect(plan.current.last.status, RfpStatus.missing);
      expect(await reopened.download(plan.archive.files.single), bytes);
      expect(plan.archive.submittedAt, isNull);
    },
  );

  testWidgets(
    'vendor Q&A keeps legacy posts, isolates their role and offers five read-only examples',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 960);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final buyer = WorkspacePreviewStorage(CompanyRole.buyer);
      final vendor = WorkspacePreviewStorage(CompanyRole.vendor);
      final oldBuyer = await buyer.read('community');
      final oldVendor = await vendor.read('community');
      addTearDown(() async {
        await buyer.write('community', oldBuyer);
        await vendor.write('community', oldVendor);
      });
      final buyerFixture = {
        'posts': [
          {
            'id': 'buyer-post',
            'title': '사용기업 검수 글',
            'body': '사용기업 본문',
            'comments': ['사용기업 검수 댓글'],
          },
        ],
      };
      await buyer.write('community', buyerFixture);
      await vendor.write('community', {
        'posts': [
          {
            'id': 'vendor-legacy',
            'title': '기존 공급기업 검수 글',
            'body': '기존 공급기업 본문',
            'comments': ['기존 공급기업 댓글'],
          },
        ],
      });
      final path = WorkMenu.vendorCommunity.path;
      final router = GoRouter(
        initialLocation: path,
        routes: [
          GoRoute(
            path: path,
            builder: (context, state) => Scaffold(
              body: BuyerQaView.vendorPreview(
                store: vendorQaPreviewStore,
                location: state.uri,
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      Future<void> tap(Finder control) async {
        await tester.ensureVisible(control);
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      final initial = await vendorQaPreviewStore.list(const BuyerQaFilter());
      expect(initial.rows.where((row) => row.isExample), hasLength(5));
      expect(initial.rows.map((row) => row.id), isNot(contains('buyer-post')));
      expect(initial.rows.first.title, '기존 공급기업 검수 글');
      expect(initial.rows.first.topic, VendorQaTopic.general);

      await tap(find.widgetWithText(ChoiceChip, '입찰·RFP'));
      final sampleTitle = find.text('신규 BPO 기업은 입찰 참여 실적이 부족할 때 어떻게 준비하시나요?');
      expect(sampleTitle, findsOneWidget);
      expect(find.text('기존 공급기업 검수 글'), findsNothing);
      await tap(sampleTitle);
      expect(find.text('예시'), findsOneWidget);
      expect(find.text('아직 등록된 답변이 없습니다.'), findsOneWidget);
      expect(find.text('답변 등록'), findsNothing);
      await tap(find.text('질문 목록'));
      expect(
        router.routeInformationProvider.value.uri.queryParameters['topic'],
        VendorQaTopic.bids.key,
      );
      await tap(find.widgetWithText(ChoiceChip, '전체 주제'));

      await tester.enterText(find.byType(TextField), '기존 공급기업');
      await tap(find.byTooltip('검색'));
      expect(sampleTitle, findsNothing);
      await tap(find.text('기존 공급기업 검수 글'));
      expect(find.text('기존 공급기업 댓글'), findsOneWidget);
      await tap(find.text('질문 목록'));
      expect(
        router.routeInformationProvider.value.uri.queryParameters['q'],
        '기존 공급기업',
      );

      await tap(find.text('질문하기'));
      await tap(find.byType(DropdownButtonFormField<QaTopic>));
      await tap(find.text('자유 Q&A').last);
      final form = find.byType(AlertDialog);
      final inputs = find.descendant(
        of: form,
        matching: find.byType(TextFormField),
      );
      await tester.enterText(inputs.at(0), '새 공급기업 검수 글');
      await tester.enterText(inputs.at(1), '새 공급기업 본문');
      await tap(find.widgetWithText(FilledButton, '등록'));
      expect(find.text('새 공급기업 검수 글'), findsOneWidget);
      final answer = find.byType(TextField);
      await tester.ensureVisible(answer);
      await tester.enterText(answer, '새 공급기업 검수 댓글');
      await tap(find.text('답변 등록'));
      expect(find.text('새 공급기업 검수 댓글'), findsOneWidget);
      final savedPath = router.routeInformationProvider.value.uri.toString();
      router.go(path);
      await tester.pumpAndSettle();
      router.go(savedPath);
      await tester.pumpAndSettle();
      expect(find.text('새 공급기업 검수 댓글'), findsOneWidget);
      expect(await buyer.read('community'), buyerFixture);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [390.0, 1440.0]) {
    testWidgets('the default buyer preview centers both tables at $width px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1250);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RoleWorkspaceApp(
          workflowPreview: true,
          entryConfig: () async => const EntryConfig(publicRolePreview: true),
        ),
      );
      await tester.pumpAndSettle();
      final accessRouter = GoRouter.of(tester.element(find.text('리핏에 로그인')));
      accessRouter.go('${WorkMenu.companies.path}?entry=onboarding');
      await tester.pumpAndSettle();
      await tester.tap(find.text('공개 자료 둘러보기'));
      await tester.pumpAndSettle();
      Future<void> openMenu(Finder menuItem) async {
        if (width < 600) {
          await tester.tap(find.byTooltip('업무 메뉴 열기'));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(menuItem);
        await tester.tap(menuItem);
        await tester.pumpAndSettle();
      }

      void verifyTable() {
        final fixed = find.byKey(const ValueKey('comparison-fixed-column'));
        final scroller = find.byKey(
          const ValueKey('comparison-horizontal-scroll'),
        );
        expect(fixed, findsOneWidget);
        expect(scroller, findsOneWidget);
        final td = find.descendant(
          of: scroller,
          matching: find.byWidgetPredicate(
            (widget) => widget is Text && widget.textAlign == TextAlign.center,
          ),
        );
        expect(td, findsWidgets);
        expect(find.text('전체 매출 중 해당 분야 비중'), findsOneWidget);
      }

      await openMenu(find.byKey(const ValueKey('role-menu-compare')));
      verifyTable();
      await openMenu(
        find.byKey(const ValueKey('/work/buyer/compare/recommend')),
      );
      verifyTable();
      expect(tester.takeException(), isNull);
    });
  }
}
