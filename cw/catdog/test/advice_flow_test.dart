import 'package:catdog/psig_store.dart';
import 'package:catdog/screens/advice.dart';
import 'package:catdog/screens/shop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester t, Widget child, double width) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 760);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets(
    '320px consent and role roundtrip shares only selected Mocha record, separate vet response',
    (t) async {
      final store = PsigStore.demo();
      addTearDown(store.dispose);
      await store.buy('psig_vet_case');
      final report = await store.action('analysis.create', {
        'kind': 'text',
        'petId': 'mocha',
        'urgentFlags': [],
      });
      await show(
        t,
        PsigAdvice(
          store: store,
          report: report,
          onShop: () {},
          onHospitals: () {},
        ),
        320,
      );
      expect(find.textContaining('예시 문진에서'), findsWidgets);
      await tap(t, find.byType(DropdownButtonFormField<String>).first);
      await tap(t, find.textContaining('김하늘 수의사').last);
      expect(find.textContaining('약 24시간'), findsOneWidget);
      await tap(t, find.textContaining('건강 기록 선택').first);
      final row = find.widgetWithText(
        CheckboxListTile,
        find.textContaining('왼쪽 뒷발').evaluate().isNotEmpty
            ? (t.widget<Text>(find.textContaining('왼쪽 뒷발').first).data!)
            : '',
      );
      await tap(t, row);
      final q = find.byType(TextField);
      await t.ensureVisible(q);
      await t.enterText(q, '어제부터 왼쪽 뒷발을 들어요. 무엇을 관찰할까요?');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await tap(t, find.text('상담권 1회로 질문 보내기'));
      expect(find.textContaining('동의해 주세요.'), findsOneWidget);
      expect(store.consultations, isEmpty);
      await tap(t, find.text('선택한 수의사에게 자료를 전달하는 데 동의합니다.'));
      await tap(t, find.text('상담권 1회로 질문 보내기'));
      expect(store.consultations.single['status'], 'requested');
      expect(
        (store.consultations.single['sharedRecords'] as List).single['id'],
        'r1',
      );
      expect(store.entitlements['vetCredits'], 0);
      store.setDemoRole(true);
      await t.pumpAndSettle();
      expect(find.text('담당 상담함'), findsOneWidget);
      await tap(t, find.text('답변 작성'));
      await t.enterText(find.byType(TextField), '담당 수의사가 확인한 예시 답변입니다.');
      await tap(t, find.text('답변 보내기'));
      expect(store.consultations.single['status'], 'answered');
      store.setDemoRole(false);
      await t.pumpAndSettle();
      expect(find.text('담당 수의사가 확인한 예시 답변입니다.'), findsOneWidget);
      expect(find.text('보호자가 공유한 AI 요약'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'urgent report or a selected emergency sends to hospital and spends no credit',
    (t) async {
      final store = PsigStore.demo();
      addTearDown(store.dispose);
      await store.buy('psig_vet_case');
      int hospital = 0;
      final report = await store.action('analysis.create', {
        'kind': 'text',
        'petId': 'mocha',
        'urgentFlags': ['collapse'],
      });
      await show(
        t,
        PsigAdvice(
          store: store,
          report: report,
          onShop: () {},
          onHospitals: () => hospital++,
        ),
        320,
      );
      await tap(t, find.text('지금 동물병원 찾기'));
      expect(hospital, 1);
      expect(store.entitlements['vetCredits'], 1);
      expect(find.text('상담권 1회로 질문 보내기'), findsNothing);
      await show(
        t,
        PsigAdvice(store: store, onShop: () {}, onHospitals: () => hospital++),
        768,
      );
      await tap(t, find.text('응급 신호 확인'));
      await tap(t, find.text('경련'));
      await tap(t, find.text('지금 동물병원 찾기'));
      expect(store.entitlements['vetCredits'], 1);
      expect(hospital, 2);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('store shows separate subscription and veterinary credit demos', (
    t,
  ) async {
    final store = PsigStore.demo();
    addTearDown(store.dispose);
    await show(t, PsigShop(store: store), 320);
    Future<void> buy(String name) async {
      final finder = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == name,
      );
      await t.scrollUntilVisible(
        finder,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(
        t,
        find.descendant(of: finder, matching: find.byType(FilledButton)),
      );
    }

    await buy('PSIG 플러스');
    expect(store.entitlements['subscription'], true);
    expect(store.entitlements['vetCredits'], 0);
    await buy('수의사 서면 상담');
    expect(store.entitlements['vetCredits'], 1);
    expect(store.entitlements['walkCredits'], 0);
    expect(t.takeException(), isNull);
  });
}
