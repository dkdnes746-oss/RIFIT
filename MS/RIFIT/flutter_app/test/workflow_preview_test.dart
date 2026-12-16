import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/vendor_bids.dart';
import 'package:rifit/data/vendor_workspace.dart';
import 'package:rifit/data/workspace_preview_storage.dart';
import 'package:rifit/role_workspace.dart';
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
