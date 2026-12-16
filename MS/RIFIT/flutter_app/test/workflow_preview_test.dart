import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_comparison.dart';
import 'package:rifit/company_summary/pdf_report.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/public_workspace_repository.dart';
import 'package:rifit/data/vendor_bids.dart';
import 'package:rifit/data/vendor_workspace.dart';
import 'package:rifit/data/workspace_preview_storage.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/pdf_download_button.dart';
import 'package:rifit/ui/workspace_preview_activity.dart';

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
      await tester.tap(find.text('사용기업 로그인'));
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
      expect(comparison.sections.last.title, contains('KT CS 조건부 우선 검토'));
      await tester.runAsync(() async {
        for (final report in [standalone, comparison]) {
          final bytes = await buildPdfReport(report);
          expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        }
      });

      final opinions = [
        find.text('KT is 우선 검토'),
        find.text('효성ITX 우선 검토'),
        find.text('KT CS 조건부 우선 검토'),
      ];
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
      await tester.scrollUntilVisible(
        remove,
        -580,
        scrollable: find.byType(Scrollable).first,
      );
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
    'community posts and comments are stored separately for each role',
    (tester) async {
      Future<void> show(CompanyRole role) async {
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => Scaffold(
                body: WorkspaceCommunity(
                  key: ValueKey(role),
                  role: role,
                  storage: WorkspacePreviewStorage(role),
                ),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(key: ValueKey(role), routerConfig: router),
        );
        await tester.pumpAndSettle();
      }

      Future<void> post(String title, String reply) async {
        await tester.tap(find.text('글쓰기'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, title);
        await tester.enterText(
          find.byType(TextFormField).last,
          '별도 미리보기 검수 본문',
        );
        await tester.tap(find.text('게시글 등록'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('community-comment')),
          reply,
        );
        await tester.ensureVisible(find.text('댓글 등록'));
        await tester.tap(find.text('댓글 등록'));
        await tester.pumpAndSettle();
        expect(find.text(reply), findsOneWidget);
      }

      await show(CompanyRole.buyer);
      await post('사용기업 검수 글', '사용기업 검수 댓글');
      await show(CompanyRole.vendor);
      expect(find.text('사용기업 검수 글'), findsNothing);
      await post('공급기업 검수 글', '공급기업 검수 댓글');
      await show(CompanyRole.buyer);
      expect(find.text('공급기업 검수 글'), findsNothing);
      await tester.tap(find.text('사용기업 검수 글'));
      await tester.pumpAndSettle();
      expect(find.text('사용기업 검수 댓글'), findsOneWidget);
      expect(find.text('공급기업 검수 댓글'), findsNothing);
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
      await tester.tap(find.text('사용기업 로그인'));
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
