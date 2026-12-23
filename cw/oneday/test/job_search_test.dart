import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneday/main.dart';

void main() {
  testWidgets('filters demo posts and opens details when Maps is unavailable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const maps = MethodChannel('com.rifit.oneday/maps');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(maps, (_) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(maps, null));

    await tester.pumpWidget(const OnedayApp());
    await tester.pumpAndSettle();
    expect(find.text('공고 위치 미리보기'), findsOneWidget);
    expect(find.text('공고 8개'), findsOneWidget);

    await tester.tap(find.text('카페'));
    await tester.pumpAndSettle();
    expect(find.text('공고 2개'), findsOneWidget);

    final search = find.byKey(const Key('job-search'));
    await tester.enterText(search, '모모');
    await tester.pumpAndSettle();
    expect(find.text('공고 1개'), findsOneWidget);
    await tester.tap(find.text('테이크아웃 카페 마감 보조').first);
    await tester.pumpAndSettle();
    expect(find.text('업무 내용'), findsOneWidget);

    await tester.enterText(search, '일치하지 않는 검색어');
    await tester.pumpAndSettle();
    expect(find.text('조건에 맞는 공고가 없어요'), findsOneWidget);
    await tester.tap(find.text('초기화').first);
    await tester.pumpAndSettle();
    expect(find.text('공고 8개'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
