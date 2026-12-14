import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/ui/app.dart';

void main() {
  testWidgets('the homepage explains different work paths and expands a FAQ', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RifitApp(repository: DemoRepository()));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(
          of: find.byKey(const PageStorageKey('rifit-home')),
          matching: find.byType(Scrollable),
        )
        .first;
    final buyer = find.widgetWithText(ChoiceChip, '도입기업');
    await tester.scrollUntilVisible(buyer, 440, scrollable: scroll);
    await tester.ensureVisible(buyer);
    await tester.pumpAndSettle();
    await tester.tap(buyer);
    await tester.pumpAndSettle();
    expect(find.text('운영사 매칭'), findsOneWidget);

    final question = find.widgetWithText(
      ExpansionTile,
      'RFP 보관함에서 무엇을 확인할 수 있나요?',
    );
    await tester.scrollUntilVisible(question, 200, scrollable: scroll);
    await tester.ensureVisible(question);
    await tester.pumpAndSettle();
    await tester.tap(question);
    await tester.pumpAndSettle();
    expect(find.textContaining('제안서와 견적서 등의 제출본과 제출 일시'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'desktop menus follow the requested order and open registration and matching',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 840);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RifitApp(repository: DemoRepository(role: CompanyRole.buyer)),
      );
      await tester.pumpAndSettle();
      const labels = ['입찰 등록', '입찰 찾기', '업체 찾기', '이용 방법', 'RFP 기록', '비즈니스 솔루션'];
      final menu = find.byType(MenuBar);
      final bounds = labels
          .map(
            (label) => tester.getRect(
              find.descendant(of: menu, matching: find.text(label)),
            ),
          )
          .toList();
      for (var index = 0; index < bounds.length; index++) {
        expect(bounds[index].height, lessThan(30));
        if (index > 0) {
          expect(
            bounds[index].left,
            greaterThanOrEqualTo(bounds[index - 1].right),
          );
        }
      }
      expect(find.text('회원가입'), findsOneWidget);

      await tester.tap(find.widgetWithText(SubmenuButton, '입찰 찾기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('운영사 AI 매칭').last);
      await tester.pumpAndSettle();
      expect(find.text('입찰 먼저 등록하기'), findsOneWidget);

      await tester.tap(find.descendant(of: menu, matching: find.text('입찰 등록')));
      await tester.pumpAndSettle();
      expect(find.text('공개할 입찰명'), findsOneWidget);
      expect(find.text('마감일 선택'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('mobile navigation opens archived submissions', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 790);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RifitApp(repository: DemoRepository()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('전체 메뉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ExpansionTile, 'RFP 기록'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '제출 이력'));
    await tester.pumpAndSettle();
    expect(find.text('우리 회사 제출 기록'), findsOneWidget);
    expect(find.text('제출본 보관 2건'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mobile homepage search carries filters to the bid list', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RifitApp(repository: DemoRepository()));
    await tester.pumpAndSettle();
    expect(find.text('입찰 공고 찾기'), findsOneWidget);

    final search = find.byType(TextField).first;
    await tester.scrollUntilVisible(
      search,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(search, '물류');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('표시 1건 · 마감순'), findsOneWidget);
    expect(find.text('고객센터 운영 파트너 모집'), findsNothing);

    final reset = find.widgetWithText(TextButton, '필터 초기화');
    await Scrollable.ensureVisible(tester.element(reset), alignment: .35);
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(find.text('표시 3건 · 마감순'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the boot screen preserves a direct link to a saved RFP', (
    tester,
  ) async {
    tester.binding.platformDispatcher.defaultRouteNameTestValue =
        '/archive/logistics';
    addTearDown(
      tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
    );
    final repository = Completer<DemoRepository>();
    await tester.pumpWidget(RifitBootstrap(repository: repository.future));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repository.complete(DemoRepository());
    await tester.pumpAndSettle();
    expect(find.text('물류센터 인력운영 위탁'), findsOneWidget);
    expect(find.text('6 / 8 확인 완료'), findsOneWidget);
  });

  test(
    'the submission record remains after handoff and requirement edits',
    () async {
      final repo = DemoRepository();
      final member = (await repo.listTeam()).last;
      await repo.assignArchive('logistics', member);
      await repo.recordSubmission('logistics');
      final before = await repo.loadArchive('demo', 'logistics');
      await repo.updateRequirement(
        'logistics',
        before.requirements.first.withStatus(RequirementStatus.review),
      );
      await repo.revokeMember(member);
      await repo.recordSubmission('logistics');
      final after = await repo.loadArchive('demo', 'logistics');
      expect(after.submittedAt, isNotNull);
      expect(after.submittedAt, before.submittedAt);
      expect(after.assignments.single.name, member.name);
      expect(after.files, hasLength(3));
    },
  );

  testWidgets(
    'mobile users can save a public bid and verify an RFP requirement',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 820);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(RifitApp(repository: DemoRepository()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '입찰 공고 찾기'));
      await tester.pumpAndSettle();
      expect(find.text('통합 검색'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, '공공'));
      await tester.pumpAndSettle();
      expect(find.text('고객센터 운영 파트너 모집'), findsNothing);
      final save = find.widgetWithText(OutlinedButton, '저장').first;
      await Scrollable.ensureVisible(tester.element(save), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('저장됨'), findsOneWidget);

      final prepare = find.widgetWithText(TextButton, 'RFP 준비').first;
      await Scrollable.ensureVisible(tester.element(prepare), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(prepare);
      await tester.pumpAndSettle();
      expect(find.text('6 / 8 확인 완료'), findsOneWidget);

      final status = find.byType(DropdownButton<RequirementStatus>).first;
      await Scrollable.ensureVisible(tester.element(status), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(status);
      await tester.pumpAndSettle();
      await tester.tap(find.text('확인 완료').last);
      await tester.pumpAndSettle();
      expect(find.text('7 / 8 확인 완료'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('buyer can compare three-year metrics and see unknown data', (
    tester,
  ) async {
    await tester.pumpWidget(
      RifitApp(repository: DemoRepository(role: CompanyRole.buyer)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('업체 비교').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('업체 비교 보기'));
    await tester.pumpAndSettle();
    expect(find.text('이번 달 남은 무료 조회 2회'), findsOneWidget);
    expect(find.text('예시 운영사 A'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '현금유동비'));
    await tester.pumpAndSettle();
    expect(find.text('미확인'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
