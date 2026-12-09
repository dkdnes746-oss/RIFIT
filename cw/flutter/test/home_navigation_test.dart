import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/aurora_style.dart';
import 'package:rifit/home_logo.dart';
import 'package:rifit/main.dart';

void main() {
  testWidgets('default and retired design links load Aurora', (tester) async {
    await tester.pumpWidget(const RifitApp());
    await tester.pumpAndSettle();
    final router = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerDelegate!;

    expect(router.currentConfiguration, 'aurora');
    for (final route in [
      '',
      'flow',
      'studio/buyer/home',
      'board/onboarding-operator',
      'spatial',
    ]) {
      await router.setNewRoutePath('aurora/onboarding-buyer');
      await tester.pumpAndSettle();
      await router.setNewRoutePath(route);
      await tester.pumpAndSettle();
      expect(router.currentConfiguration, 'aurora');
      expect(find.text('사용기업으로 시작'), findsOneWidget);
      expect(find.byTooltip('디자인 선택'), findsNothing);
    }
  });

  testWidgets('brand links return each entry screen to Aurora', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const RifitApp());
    await tester.pumpAndSettle();

    final router = tester
        .widget<MaterialApp>(find.byType(MaterialApp))
        .routerDelegate!;
    for (final section in [
      'onboarding-buyer',
      'onboarding-operator',
      'legal',
      'login',
    ]) {
      await router.setNewRoutePath('aurora/$section');
      await tester.pumpAndSettle();
      await tester.tap(
        section.startsWith('onboarding')
            ? find.byType(AuroraBrand)
            : find.byType(RifitHomeLogo),
      );
      await tester.pumpAndSettle();

      expect(router.currentConfiguration, 'aurora');
      expect(find.byType(AuroraBrand), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
