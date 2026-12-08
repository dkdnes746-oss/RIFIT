import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/home_logo.dart';
import 'package:rifit/main.dart';

void main() {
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
