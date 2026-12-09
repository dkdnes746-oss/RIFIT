import 'package:catdog/firebase/firebase_setup.dart';
import 'package:catdog/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('PSIG boots into the phone-login entry on a narrow phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      CatDogApp(firebaseSetup: Future.value(FirebaseSetupStatus.unconfigured)),
    );
    await tester.pumpAndSettle();

    expect(find.text('PSIG'), findsOneWidget);
    expect(find.text('반려동물 건강 체크와 돌봄 기록'), findsOneWidget);
    expect(find.text('Firebase 앱 연결 대기'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final preview = find.text('예시로 둘러보기');
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(find.text('예시 데이터 · 체험 모드'), findsOneWidget);
    expect(find.text('건강 체크 시작'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, '기록'));
    await tester.pumpAndSettle();
    expect(find.text('기록'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
