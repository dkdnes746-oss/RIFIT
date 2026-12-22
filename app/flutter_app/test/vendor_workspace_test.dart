import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/vendor_workspace.dart';
import 'package:rifit/data/vendor_workspace_demo.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/vendor_workspace_view.dart';

void main() {
  test('A and B keep non-file and future-stage requirements distinct', () {
    final samples = vendorWorkspaceSamples();
    final a = RfpWorkspacePlan(samples['sample-case-a']!);
    expect(a.progress, '필수 2/3 완료');
    expect(
      a.required.any((item) => item.phase == RfpPhase.qualification),
      isFalse,
    );
    expect(a.required.first.method, RfpMethod.electronic);
    expect(a.required.first.attachment, isNull);
    final b = RfpWorkspacePlan(samples['sample-case-b']!);
    expect(b.required.first.status, RfpStatus.supplement);
    expect(b.required.first.attachment, isNotNull);
    expect(b.completed, 0);
    expect(
      b.required.where((item) => item.method == RfpMethod.onsite),
      hasLength(2),
    );
    expect(
      () => changeDemoWorkflow(b.archive, 'attach', {
        'id': 'b-print',
        'path': 'vws-sample-b-report',
      }),
      throwsException,
    );
  });

  test('C readiness does not record a submission and versions preserve earlier files', () {
    var archive = vendorWorkspaceSamples()['sample-case-c']!;
    expect(RfpWorkspacePlan(archive).progress, '필수 4/5 완료');
    archive = changeDemoWorkflow(archive, 'review', {
      'id': 'c-price',
      'complete': true,
      'checked': true,
    });
    expect(RfpWorkspacePlan(archive).ready, isTrue);
    expect(archive.submittedAt, isNull);
    final record = {
      'id': 'one',
      'channel': '나라장터',
      'submissionType': 'proposal',
      'checked': true,
      'at': DateTime.now().toUtc().toIso8601String(),
      'files': ['vws-sample-c-price-v1'],
      'receipts': ['vws-sample-c-receipt'],
    };
    archive = changeDemoWorkflow(archive, 'submit', record);
    expect(RfpWorkspacePlan(archive).inProgress, isTrue);
    expect(
      RfpWorkspacePlan(archive).submissionCoverage,
      '제안서 기록 있음 · 가격입찰 미기록',
    );
    archive = changeDemoWorkflow(archive, 'attach', {
      'id': 'c-price',
      'path': 'vws-sample-c-price-v2',
    });
    expect(RfpWorkspacePlan(archive).current.last.status, RfpStatus.registered);
    expect(
      RfpWorkspacePlan(archive).versions.last.files.last.name,
      '가격제안서_V1.pdf',
    );
    archive = changeDemoWorkflow(archive, 'submit', {
      ...record,
      'id': 'two',
      'submissionType': 'price',
      'files': ['vws-sample-c-price-v2'],
    });
    expect(
      RfpWorkspacePlan(archive).versions.map((item) => item.files.last.name),
      ['가격제안서_V1.pdf', '가격제안서_V2.pdf'],
    );
    expect(RfpWorkspacePlan(archive).inProgress, isFalse);
    expect(RfpWorkspacePlan(archive).hasPrice, isTrue);
    archive = changeDemoWorkflow(archive, 'correction', {'note': '마감 변경'});
    expect(RfpWorkspacePlan(archive).current.first.status, RfpStatus.recheck);
    expect(RfpWorkspacePlan(archive).versions, hasLength(2));
  });

  for (final width in [1440.0, 360.0]) {
    testWidgets('supplier Workspace menus and readiness at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 875);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RoleWorkspaceApp(
          repository: () async => throw StateError('offline fixture'),
          entryConfig: () async => const EntryConfig(showSampleEntries: true),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('로그인 없이 샘플 체험'));
      await tap(find.text('공급기업 샘플 체험'));
      expect(find.text('새 입찰 준비'), findsOneWidget);
      final router = GoRouter.of(
        tester.element(find.byType(VendorProgressView)),
      );
      await tap(find.byKey(const ValueKey('progress-sample-case-a')));
      final checklist = find.text('제출서류 체크리스트');
      final sourceHeading = find.text('원본 RFP');
      expect(checklist, findsOneWidget);
      expect(find.text('필수 2/3 완료'), findsWidgets);
      expect(find.text('실제 제출 기록 없음'), findsOneWidget);
      final current = find.byKey(const ValueKey('a-price'));
      expect(
        find.descendant(of: current, matching: find.text('다음 할 일')),
        findsOneWidget,
      );
      if (width == 1440) {
        expect(
          tester.getTopLeft(sourceHeading).dx,
          greaterThan(tester.getTopLeft(checklist).dx),
        );
      } else {
        expect(
          tester.getTopLeft(sourceHeading).dy,
          greaterThan(tester.getTopLeft(checklist).dy),
        );
      }
      await tap(find.byKey(const ValueKey('progress-sample-case-b')));
      expect(find.byKey(const ValueKey('a-price')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('b-evidence')),
          matching: find.text('보완 필요'),
        ),
        findsOneWidget,
      );
      final model = tester
          .widget<VendorProgressView>(find.byType(VendorProgressView))
          .model;
      const name =
          '2026_Hospital_RFP_Operational_Certification_and_Facilities_Staffing_Replacement_Document.pdf';
      if (width == 360) {
        final file = await model.uploadVendorFile(
          'sample-case-b',
          name,
          FileKind.other,
          File('assets/rfp/review-example.pdf').readAsBytesSync(),
        );
        expect(file, isNotNull);
        final attached = await model.updateVendorWorkflow(
          'sample-case-b',
          'attach',
          {'id': 'b-evidence', 'path': file!.path},
        );
        await tester.pumpAndSettle();
        expect(attached, isTrue);
        final row = find.byKey(const ValueKey('b-evidence'));
        expect(
          find.descendant(of: row, matching: find.text(name)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.text('등록됨 · 확인 대기')),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
      if (width < 820) await tap(find.byTooltip('업무 메뉴 열기'));
      expect(find.text('Workspace'), findsOneWidget);
      expect(find.byKey(const ValueKey('role-menu-alerts')), findsNothing);
      expect(find.text('Company Profile'), findsNothing);
      expect(find.text('AI Company Deck'), findsOneWidget);
      final bids = find.byKey(const ValueKey('role-menu-bids'));
      final workspace = find.byKey(const ValueKey('role-menu-inbox'));
      final progress = find.byKey(const ValueKey(vendorProgressPath));
      final history = find.byKey(const ValueKey(vendorHistoryPath));
      expect(
        tester.getTopLeft(bids).dy,
        lessThan(tester.getTopLeft(workspace).dy),
      );
      expect(
        tester.getTopLeft(workspace).dy,
        lessThan(tester.getTopLeft(progress).dy),
      );
      expect(
        tester.getTopLeft(progress).dy,
        lessThan(tester.getTopLeft(history).dy),
      );
      await tap(find.byKey(const ValueKey(vendorHistoryPath)));
      expect(find.text('Bid History'), findsWidgets);
      expect(find.text('입찰 기록'), findsOneWidget);
      if (width == 1440) {
        expect(find.text('가격입찰서.pdf'), findsOneWidget);
        expect(find.text('가격입찰 접수증.pdf', skipOffstage: false), findsNothing);
        await tap(find.text('제출 타임라인'));
        expect(find.text('접수 자료 · 제안서 접수증.pdf'), findsOneWidget);
        expect(find.text('접수 자료 · 가격입찰 접수증.pdf'), findsOneWidget);
        await tap(find.text('최종 제출본'));
        final version = find.widgetWithText(
          DropdownButtonFormField<String>,
          '제출본 버전',
        );
        await tap(version);
        await tap(find.text('제출본 V1').last);
        expect(find.text('물류 거점 운영 용역 제안서.pdf'), findsOneWidget);
        expect(find.text('가격입찰서.pdf'), findsNothing);

        final year = find.widgetWithText(DropdownButtonFormField<int?>, '연도');
        await tap(year);
        await tap(find.text('2025년').last);
        expect(find.text('시설 통합관리 용역'), findsOneWidget);
        expect(find.text('의료 지원 인력 운영'), findsNothing);

        final month = find.widgetWithText(DropdownButtonFormField<int?>, '월');
        await tap(month);
        await tap(find.text('12월').last);
        expect(find.text('2025년 12월 제출본'), findsOneWidget);
        expect(find.text('물류 거점 운영 용역 제안서.pdf'), findsOneWidget);
        expect(find.text('가격입찰서.pdf'), findsNothing);
        expect(
          find.byKey(const ValueKey('history-sample-history-logistics')),
          findsOneWidget,
        );
        expect(find.text('시설 통합관리 용역'), findsNothing);

        await tester.enterText(find.byType(TextField), '시설서비스원');
        await tester.pumpAndSettle();
        expect(find.text('선택한 조건에 해당하는 제출본이 없습니다.'), findsOneWidget);
        expect(find.text('물류 거점 운영 용역 제안서.pdf'), findsNothing);
        await tap(find.text('초기화'));
        final partial = find.byKey(
          const ValueKey('history-sample-history-facilities'),
        );
        expect(partial, findsOneWidget);
        expect(
          find.byKey(const ValueKey('history-sample-history-healthcare')),
          findsOneWidget,
        );
        await tap(partial);
        expect(find.textContaining('제안서 기록 있음 · 가격입찰 미기록'), findsOneWidget);
      } else {
        final search = find.byType(TextField);
        await tester.enterText(search, '물류사업단');
        await tester.pumpAndSettle();
        final year = find.widgetWithText(DropdownButtonFormField<int?>, '연도');
        await tap(year);
        await tap(find.text('2025년').last);
        final matching = find.byKey(
          const ValueKey('history-sample-history-logistics'),
        );
        await tap(matching);
        expect(find.text('물류 거점 운영 용역 제안서.pdf'), findsOneWidget);
        await tap(find.text('제출 타임라인'));
        expect(find.text('접수 자료 · 가격입찰 접수증.pdf'), findsOneWidget);
        await tap(find.text('입찰 이력으로'));
        expect(matching, findsOneWidget);
        expect(tester.widget<TextField>(search).controller?.text, '물류사업단');
        expect(find.text('2025년 제출본'), findsOneWidget);

        expect(
          await model.updateVendorWorkflow('sample-case-b', 'disposition', {
            'disposition': RfpDisposition.notSubmitted.name,
          }),
          isTrue,
        );
        await tester.pumpAndSettle();
        await tap(find.text('초기화'));
        await tap(find.widgetWithText(ChoiceChip, '미제출'));
        await tap(find.text('병원 인력파견'));
        expect(find.text('제출 기록 없음'), findsOneWidget);
        expect(find.text('제출 기록 있음'), findsNothing);
        await tap(find.text(name));
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('원본 다운로드'), findsOneWidget);
        await tap(find.text('닫기'));
      }
      router.go('/archive/sample-case-c');
      await tester.pumpAndSettle();
      expect(find.text('필수 4/5 완료'), findsOneWidget);
      expect(find.text('실제 제출 기록 없음'), findsOneWidget);
      final progressAnimation = find.ancestor(
        of: find.byType(LinearProgressIndicator),
        matching: find.byType(TweenAnimationBuilder<double>),
      );
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(progressAnimation)
            .duration,
        const Duration(milliseconds: 260),
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(progressAnimation)
            .duration,
        Duration.zero,
      );
      final row = find.byKey(const ValueKey('c-price'));
      final pageScroll = find
          .descendant(
            of: find.byType(VendorArchiveWorkspace),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(row, 300, scrollable: pageScroll);
      expect(
        find.descendant(of: row, matching: find.text('가격제안서 및 산출내역서')),
        findsOneWidget,
      );
      final check = find.descendant(of: row, matching: find.text('서류 확인'));
      await tap(check);
      await tap(find.text('서식·유효기간·필수 기재사항을 확인했습니다.'));
      await tap(find.widgetWithText(FilledButton, '저장'));
      await tester.scrollUntilVisible(
        find.text('서류 준비 완료'),
        -360,
        scrollable: pageScroll,
      );
      expect(find.text('필수 5/5 완료'), findsOneWidget);
      expect(find.text('실제 제출 기록 없음'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
