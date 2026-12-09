import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/concepts.dart';
import 'package:rifit/home_logo.dart';
import 'package:rifit/main.dart';

void main() {
  testWidgets(
    'design menu keeps the original numbers and reopens old links on 6',
    (tester) async {
      await tester.pumpWidget(const RifitApp());
      await tester.pumpAndSettle();
      final router = tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .routerDelegate!;
      await router.setNewRoutePath('studio');
      await tester.pumpAndSettle();
      await router.setNewRoutePath('spatial/buyer/home');
      await tester.pumpAndSettle();

      expect(router.currentConfiguration, 'flow');
      await tester.tap(find.byType(ConceptMenu));
      await tester.pumpAndSettle();

      final entries = find.byType(PopupMenuItem<Concept>);
      expect(entries, findsNWidgets(4));
      for (final label in [
        '6안 · AI 심사 흐름',
        '8안 · 입찰 워크플로',
        '9안 · 업무 공간',
        '12안 · 오로라',
      ]) {
        expect(
          find.widgetWithText(PopupMenuItem<Concept>, label),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets('brand links open the selected concept landing', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const RifitApp());
    await tester.pumpAndSettle();

    final router = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerDelegate!;
    final logo = find.byType(RifitHomeLogo);
    for (final section in ['onboarding-operator', 'legal', 'login']) {
      await router.setNewRoutePath('studio/$section');
      await tester.pumpAndSettle();
      await tester.tap(
        section == 'onboarding-operator' ? find.text('RIFIT 첫 화면') : logo,
      );
      await tester.pumpAndSettle();

      expect(router.currentConfiguration, 'studio');
      expect(logo, findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
