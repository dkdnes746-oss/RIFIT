import 'package:catdog/firebase/firebase_setup.dart';
import 'package:catdog/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(WidgetTester tester, Size size, {double scale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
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
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'dashboard measurements update and switch with the selected pet',
    (tester) async {
      await open(tester, const Size(390, 844));
      final portrait = find.byWidgetPredicate(
        (widget) => widget is Image && widget.semanticLabel == '모카 사진',
      );
      expect(tester.widget<Image>(portrait).fit, BoxFit.cover);
      final frame = find
          .ancestor(of: portrait, matching: find.byType(ClipRRect))
          .first;
      final pictureBounds = tester.getRect(portrait);
      final frameBounds = tester.getRect(frame);
      expect(pictureBounds, frameBounds);
      expect(pictureBounds.height, greaterThanOrEqualTo(220));
      expect(find.text('230 mL'), findsOneWidget);
      expect(find.text('24분'), findsOneWidget);
      final bounds = tester.getBottomLeft(find.text('산책 시작'));
      expect(
        tester.getTopLeft(find.text('AI 카메라 열기')).dy,
        greaterThan(bounds.dy),
      );
      final navigation = tester.getTopLeft(find.byType(NavigationBar));
      expect(bounds.dy, lessThan(navigation.dy));

      await tap(tester, find.text('230 mL'));
      final amount = find.byType(TextFormField).first;
      await tester.enterText(amount, '0');
      await tap(tester, find.text('기록 저장'));
      expect(find.textContaining('0보다 크고'), findsOneWidget);
      await tester.enterText(amount, '70');
      await tap(tester, find.text('기록 저장'));
      expect(find.text('300 mL'), findsOneWidget);
      await tap(tester, find.text('구름'));
      expect(find.text('구름의 오늘'), findsOneWidget);
      expect(find.text('300 mL'), findsNothing);
      await tap(tester, find.text('모카'));
      expect(find.text('300 mL'), findsOneWidget);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('home controls compress on press and recover on cancellation', (
    tester,
  ) async {
    await open(tester, const Size(390, 844));
    final action = find.text('산책 시작');
    await tester.ensureVisible(action);
    final scale = find.ancestor(
      of: action,
      matching: find.byType(AnimatedScale),
    );
    final touch = await tester.startGesture(tester.getCenter(action));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<AnimatedScale>(scale).scale, .97);
    await touch.cancel();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(scale).scale, 1);
  });

  testWidgets(
    'camera preview modes, take, result, and retake fit a narrow screen',
    (tester) async {
      await open(tester, const Size(320, 640), scale: 1.45);
      await tap(tester, find.text('AI 카메라 열기'));
      await tap(tester, find.text('피부'));
      expect(find.textContaining('피부가 보이는 부분'), findsOneWidget);
      await tap(tester, find.byTooltip('사진 촬영'));
      expect(find.text('촬영 확인'), findsOneWidget);
      await tap(tester, find.text('예시 결과 보기'));
      expect(find.text('피부 촬영 결과 예시'), findsOneWidget);
      await tap(tester, find.text('확인'));
      await tap(tester, find.text('다시 촬영'));
      await tap(tester, find.text('치아'));
      expect(find.textContaining('입이 자연스럽게'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('weekly and monthly charts route back to health records', (
    tester,
  ) async {
    await open(tester, const Size(390, 844));
    await tap(tester, find.text('건강 추세 보기'));
    expect(find.text('관찰 추이'), findsOneWidget);
    await tap(tester, find.text('30일'));
    expect(
      tester
          .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
          .selected,
      {30},
    );
    await tap(tester, find.text('7일'));
    expect(
      tester
          .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
          .selected,
      {7},
    );
    await tap(tester, find.text('건강 기록 보기'));
    expect(find.text('타임라인'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
