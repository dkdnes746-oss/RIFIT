import 'package:catdog/firebase/firebase_setup.dart';
import 'package:catdog/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(320, 520), const Size(560, 320)]) {
    testWidgets('main navigation stays usable at $size with 200% type', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        CatDogApp(
          firebaseSetup: Future.value(FirebaseSetupStatus.unconfigured),
          startInPreview: true,
        ),
      );
      await tester.pumpAndSettle();
      final base = find.byType(NavigationBar);
      final navBounds = tester.getRect(base);
      final bannerBounds = tester.getRect(find.text('예시 데이터 · 체험 모드'));
      expect(navBounds.top, greaterThan(bannerBounds.bottom));
      for (final (index, label) in ['홈', '체크', '기록', '마이'].indexed) {
        final destination = find.widgetWithText(NavigationDestination, label);
        expect(tester.getRect(destination).height, greaterThanOrEqualTo(48));
        await tester.tap(destination);
        await tester.pumpAndSettle();
        expect(
          tester.widget<NavigationBar>(base).selectedIndex,
          index == 3 ? 4 : index,
        );
        expect(tester.takeException(), isNull);
      }
    });
  }
}
