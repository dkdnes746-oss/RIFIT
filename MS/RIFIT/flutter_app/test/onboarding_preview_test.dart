import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/company_summary/dashboard.dart';
import 'package:rifit/onboarding/motion.dart';
import 'package:rifit/onboarding_preview.dart';

void main() {
  testWidgets('company charts highlight the selected year and its comparison', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await _openPreview(tester, const Size(1280, 980), settle: false);
      final entrance =
          _chartAnimations(tester).first.animation as Animation<double>;
      expect(entrance.value, 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(entrance.value, allOf(greaterThan(0), lessThan(1)));
      await tester.pumpAndSettle();
      expect(entrance.value, 1);
      await tester.tap(find.text('기업요약 샘플 보기').first);
      await tester.pumpAndSettle();

      expect(find.text('2025년 · +7.85%'), findsOneWidget);
      expect(find.text('2025년 · −8.33%'), findsOneWidget);
      final bar = find.bySemanticsLabel('2024년 688억 원');
      await _scrollTo(tester, bar);
      await tester.tap(bar);
      await tester.pumpAndSettle();

      expect(find.text('2024년 · +10.97%'), findsOneWidget);
      expect(find.text('2025년 · −8.33%'), findsOneWidget);
      tester.view.physicalSize = const Size(320, 840);
      await tester.pumpAndSettle();
      expect(find.text('2024년 · +10.97%'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('chart bars appear immediately with reduced motion', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    await _openPreview(tester, const Size(320, 840), settle: false);

    final chartAnimations = _chartAnimations(tester);
    expect(chartAnimations, hasLength(3));
    expect(
      chartAnimations.map(
        (item) => (item.animation as Animation<double>).value,
      ),
      everyElement(1),
    );
  });

  testWidgets(
    'introduces both roles and opens the company summary without signing in',
    (tester) async {
      await _openPreview(tester, const Size(1440, 980));
      expect(find.text('아웃소싱 업체를\n고르는 일,\n근거부터 확인하세요.'), findsOneWidget);
      expect(find.text('기업요약'), findsOneWidget);
      expect(find.text('매출액 추이'), findsOneWidget);
      expect(find.text('742억'), findsOneWidget);
      await tester.tap(find.text('입찰 업무함'));
      await tester.pumpAndSettle();
      expect(find.text('동남 물류센터 운영 용역'), findsOneWidget);
      tester.view.physicalSize = const Size(320, 840);
      await tester.pumpAndSettle();
      expect(find.text('동남 물류센터 운영 용역'), findsOneWidget);
      tester.view.physicalSize = const Size(1440, 980);
      await tester.pumpAndSettle();

      await tester.tap(find.text('기업요약 샘플 보기').first);
      await tester.pumpAndSettle();
      expect(find.text('기업요약'), findsOneWidget);
      expect(find.text('샘플 · 가상 데이터'), findsOneWidget);
      expect(find.text('매출액 추이'), findsOneWidget);
      expect(find.text('영업이익 추이'), findsOneWidget);
      expect(find.text('29.7억'), findsOneWidget);
      expect(find.text('▼ 7.36% · 전년 대비'), findsOneWidget);

      tester.view.physicalSize = const Size(320, 840);
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.text('핵심 재무지표'));
      expect(find.text('159.40%'), findsOneWidget);
      expect(find.text('종합평가 예시'), findsOneWidget);

      final start = find.text('BPO 사용기업으로 시작');
      await _scrollTo(tester, start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(find.text('가입 단계 미리보기'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('BPO 사용기업'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('combines all filters, then opens a bid and its reuse example', (
    tester,
  ) async {
    await _openPreview(tester, const Size(1280, 980));
    final sector = find.text('의료 운영지원');
    await _scrollTo(tester, sector);
    await tester.tap(sector);
    await tester.tap(find.text('근로자파견'));
    final browse = find.text('선택한 조건으로 공고 보기');
    await _scrollTo(tester, browse);
    await tester.tap(browse);
    await tester.pumpAndSettle();

    final bid = find.text('의료기관 접수·안내 지원');
    await _scrollTo(tester, bid);
    expect(find.text('샘플 공고 1건'), findsOneWidget);
    expect(find.text('동남 물류센터 운영 용역'), findsNothing);
    await tester.tap(bid);
    await tester.pumpAndSettle();
    expect(find.text('2026.12.28 18:00 (KST)'), findsOneWidget);
    expect(find.text('RFP 제출서류'), findsOneWidget);

    final reuse = find.text('기존 서류 재사용 예시');
    await _scrollTo(tester, reuse);
    await tester.tap(reuse);
    await tester.pumpAndSettle();
    expect(find.text('보관 파일 · 사업자등록증_샘플.pdf'), findsOneWidget);

    final start = find.text('BPO 운영기업으로 시작');
    await _scrollTo(tester, start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('BPO 운영기업'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a 320px viewport and resets when filters find no matches', (
    tester,
  ) async {
    await _openPreview(tester, const Size(320, 720));
    expect(find.text('기업요약 샘플 보기').first.hitTestable(), findsOneWidget);
    await tester.tap(find.text('입찰공고'));
    await tester.pumpAndSettle();

    final logistics = find.text('물류');
    await _scrollTo(tester, logistics);
    await tester.tap(logistics);
    await tester.pumpAndSettle();
    final dispatch = find.text('근로자파견');
    await _scrollTo(tester, dispatch);
    await tester.tap(dispatch);
    await tester.pumpAndSettle();

    final reset = find.text('필터 초기화');
    await _scrollTo(tester, reset);
    await tester.tap(reset);
    await tester.pumpAndSettle();

    final bid = find.text('동남 물류센터 운영 용역');
    await _scrollTo(tester, bid);
    await tester.tap(bid);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('RFP 제출서류'));
    expect(find.text('RFP 제출서류'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home signup carries the selected role to the next step', (
    tester,
  ) async {
    await _openPreview(tester, const Size(375, 780));
    await tester.tap(find.text('회원가입'));
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    final role = find.descendant(of: dialog, matching: find.text('BPO 사용기업'));
    await tester.tap(role);
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    expect(find.text('선택한 역할'), findsOneWidget);
    expect(role, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('entry motion leaves the primary button ready to use', (
    tester,
  ) async {
    await _openPreview(tester, const Size(1280, 820), settle: false);
    final action = find.text('기업요약 샘플 보기').first;
    expect(_arrivalFor(tester, action).progress.value, lessThan(1));
    final button = find.ancestor(
      of: action,
      matching: find.byType(FilledButton),
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('기업요약'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab fades for 200 ms without resizing the preview', (
    tester,
  ) async {
    await _openPreview(tester, const Size(1280, 820));
    final fade = find.byType(AnimatedCrossFade);
    final bounds = tester.getRect(fade);
    await tester.tap(find.text('입찰 업무함'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final transition = tester.widget<AnimatedCrossFade>(fade);
    expect(transition.duration, const Duration(milliseconds: 200));
    expect(transition.crossFadeState, CrossFadeState.showSecond);
    expect(tester.getRect(fade), bounds);
    final layers = tester.widgetList<FadeTransition>(
      find.descendant(of: fade, matching: find.byType(FadeTransition)),
    );
    expect(
      layers.where(
        (layer) => layer.opacity.value > 0 && layer.opacity.value < 1,
      ),
      hasLength(2),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(fade), bounds);
  });

  testWidgets('major sections reveal only on their first viewport entry', (
    tester,
  ) async {
    await _openPreview(tester, const Size(1280, 710));
    final title = find.text('리핏이 돕는 두 가지 업무', skipOffstage: false);
    expect(_arrivalFor(tester, title).progress.value, 0);
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    scrollable.position.jumpTo(750);
    await tester.pumpAndSettle();
    expect(_arrivalFor(tester, title).progress.value, 1);
    scrollable.position.jumpTo(0);
    await tester.pump();
    scrollable.position.jumpTo(750);
    await tester.pump();
    expect(_arrivalFor(tester, title).progress.value, 1);
  });

  testWidgets(
    'reduced motion renders the hero, sections, and tabs immediately',
    (tester) async {
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
      await _openPreview(tester, const Size(320, 760), settle: false);
      final action = find.text('기업요약 샘플 보기').first;
      final services = find.text('리핏이 돕는 두 가지 업무', skipOffstage: false);
      expect(_arrivalFor(tester, action).progress.value, 1);
      expect(_arrivalFor(tester, services).progress.value, 1);
      expect(find.byType(AnimatedCrossFade), findsNothing);
      final tab = find.text('입찰 업무함');
      await _scrollTo(tester, tab);
      await tester.tap(tab);
      await tester.pump();
      expect(find.text('동남 물류센터 운영 용역'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Iterable<AnimatedBuilder> _chartAnimations(WidgetTester tester) =>
    tester.widgetList<AnimatedBuilder>(
      find.descendant(
        of: find.byType(CompanySummaryDashboard),
        matching: find.byType(AnimatedBuilder),
      ),
    );

ArrivalMotion _arrivalFor(WidgetTester tester, Finder content) {
  ArrivalMotion? result;
  tester.element(content).visitAncestorElements((element) {
    if (element.widget case final ArrivalMotion motion) {
      result = motion;
      return false;
    }
    return true;
  });
  return result!;
}

Future<void> _openPreview(
  WidgetTester tester,
  Size size, {
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(const RifitOnboardingPreview());
  if (settle) await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 150);
    await tester.pumpAndSettle();
  }
}
