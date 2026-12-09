import 'package:catdog/psig_store.dart';
import 'package:catdog/screens/health_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('birthday alert preference is saved and cleared with the date', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = PsigStore.demo();
    addTearDown(store.dispose);
    await store.action('pet.save', {
      'id': 'mocha',
      'name': '모카',
      'species': 'dog',
      'birthday': '2020-02-29',
      'birthdayReminderEnabled': false,
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPetEditor(context, store, activePet(store)),
              child: const Text('프로필 열기'),
            ),
          ),
        ),
      ),
    );

    Future<void> tap(String label) async {
      final finder = find.text(label);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap('프로필 열기');
    final reminder = find.widgetWithText(SwitchListTile, '생일 알림 받기');
    expect(tester.widget<SwitchListTile>(reminder).value, false);
    await tap('생일 알림 받기');
    await tap('반려동물 저장');
    expect(activePet(store)?['birthdayReminderEnabled'], true);

    await tap('프로필 열기');
    await tap('생일 입력 지우기');
    expect(reminder, findsNothing);
    await tap('반려동물 저장');
    expect(activePet(store)?['birthday'], isNull);
    expect(activePet(store)?['birthdayReminderEnabled'], isNot(true));
    expect(tester.takeException(), isNull);
  });
}
