import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/aurora_landing.dart';
import 'package:rifit/aurora_style.dart';
import 'package:rifit/home_logo.dart';
import 'package:rifit/main.dart';
import 'package:rifit/spatial_surfaces.dart';

RouterDelegate<Object> _routes(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).routerDelegate!;

void main() {
  testWidgets('retired links use the current adaptive landing', (tester) async {
    await tester.pumpWidget(const RifitApp());
    await tester.pumpAndSettle();
    final router = _routes(tester);

    expect(router.currentConfiguration, '');
    for (final route in [
      'flow',
      'studio/buyer/home',
      'board/onboarding-operator',
    ]) {
      await router.setNewRoutePath('aurora/onboarding-buyer');
      await tester.pumpAndSettle();
      await router.setNewRoutePath(route);
      await tester.pumpAndSettle();
      expect(router.currentConfiguration, '');
      expect(find.byType(AuroraLanding), findsOneWidget);
      expect(find.byTooltip('디자인 선택'), findsNothing);
    }
  });

  testWidgets('automatic layout switches without changing the route', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 840);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const RifitApp());
    await tester.pumpAndSettle();
    final router = _routes(tester);

    expect(find.byType(SpatialEntry), findsOneWidget);
    await router.setNewRoutePath('onboarding-buyer');
    await tester.pumpAndSettle();
    expect(find.text('사용기업 이용 안내'), findsOneWidget);

    tester.view.physicalSize = const Size(1200, 840);
    await tester.pumpAndSettle();
    expect(router.currentConfiguration, 'onboarding-buyer');
    expect(find.text('운영 파트너를\n찾고 있어요.'), findsOneWidget);

    await router.setNewRoutePath('spatial');
    await tester.pumpAndSettle();
    expect(find.byType(SpatialEntry), findsOneWidget);

    tester.view.physicalSize = const Size(390, 840);
    await router.setNewRoutePath('aurora');
    await tester.pumpAndSettle();
    expect(find.byType(AuroraLanding), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('brand links return each entry screen to its landing', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const RifitApp());
    await tester.pumpAndSettle();

    final router = _routes(tester);
    for (final section in [
      'onboarding-buyer',
      'onboarding-operator',
      'legal',
      'login',
    ]) {
      await router.setNewRoutePath('spatial/$section');
      await tester.pumpAndSettle();
      await tester.tap(
        section.startsWith('onboarding')
            ? find.byType(AuroraBrand)
            : find.byType(RifitHomeLogo),
      );
      await tester.pumpAndSettle();

      expect(router.currentConfiguration, 'spatial');
      expect(find.byType(SpatialEntry), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
