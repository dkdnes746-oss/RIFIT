import 'package:catdog/psig_daily_care.dart';
import 'package:catdog/psig_store.dart';
import 'package:catdog/screens/records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> openRecords(
    WidgetTester t,
    PsigStore store,
    PsigDailyCare care,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 700);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: PsigRecords(store: store, care: care, onShop: () {}),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.widgetWithText(OutlinedButton, '복약 일정'));
  }

  testWidgets(
    '200% medication form validates, schedules, and completes only the chosen pet and occurrence',
    (t) async {
      final store = PsigStore.demo();
      final care = PsigDailyCare(store);
      addTearDown(store.dispose);
      addTearDown(care.dispose);
      await openRecords(t, store, care);
      await tap(t, find.widgetWithText(FilledButton, '복약 일정 추가'));
      await tap(t, find.widgetWithText(FilledButton, '복약 일정 저장'));
      expect(find.text('내용을 입력해 주세요.'), findsOneWidget);
      final name = find.widgetWithText(TextFormField, '약 이름 또는 구분');
      await t.ensureVisible(name);
      await t.enterText(name, '아침 약');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await tap(t, find.widgetWithText(FilledButton, '복약 일정 저장'));
      expect(find.text('일정 날짜와 시간을 선택해 주세요.'), findsOneWidget);
      await tap(t, find.text('일정 날짜와 시간 선택'));
      await tap(t, find.text('다음'));
      await tap(t, find.text('선택'));
      await tap(t, find.byType(DropdownButtonFormField<String>));
      await tap(t, find.text('매일').last);
      await tap(t, find.widgetWithText(FilledButton, '복약 일정 저장'));
      final first = store.records.singleWhere(
        (r) => r['reminderKind'] == 'medication',
      );
      expect(first['petId'], 'mocha');
      expect(first['notifyEnabled'], true);
      expect(first['repeat'], {'unit': 'day', 'interval': 1});
      await tap(t, find.widgetWithText(FilledButton, '복용했어요'));
      await tap(t, find.widgetWithText(TextButton, '돌아가기'));
      expect(
        store.records.singleWhere(
          (r) => r['id'] == first['id'],
        )['lastOccurrence'],
        isNull,
      );
      await tap(t, find.widgetWithText(FilledButton, '복용했어요'));
      await tap(t, find.widgetWithText(FilledButton, '복용 완료'));
      final next = store.records.singleWhere((r) => r['id'] == first['id']);
      expect(next['lastOccurrence']['status'], 'done');
      expect(
        DateTime.parse(
          next['dueAt'],
        ).difference(DateTime.parse(first['dueAt'])),
        const Duration(days: 1),
      );
      expect(find.text('복용했어요'), findsNothing);
      await tap(t, find.widgetWithText(OutlinedButton, '일정 수정'));
      await tap(t, find.byType(SwitchListTile));
      await tap(t, find.widgetWithText(FilledButton, '복약 일정 저장'));
      final changed = store.records.singleWhere((r) => r['id'] == first['id']);
      expect(changed['notifyEnabled'], false);
      expect(changed['lastOccurrence'], next['lastOccurrence']);
      expect(changed['dueAt'], next['dueAt']);
      expect(find.text('매일 · 알림 꺼짐'), findsOneWidget);
      store.selectPet('gureum');
      await t.pumpAndSettle();
      expect(find.text('아침 약'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'editing a completed, one-time medication does not re-open its occurrence',
    (t) async {
      final store = PsigStore.demo();
      final care = PsigDailyCare(store);
      addTearDown(store.dispose);
      addTearDown(care.dispose);
      final at = DateTime.now()
          .subtract(const Duration(minutes: 60))
          .toUtc()
          .toIso8601String();
      final med = await store.action('record.save', {
        'petId': 'mocha',
        'type': 'reminder',
        'note': '저녁 약',
        'at': at,
        'dueAt': at,
        'notifyEnabled': true,
        'reminderKind': 'medication',
      });
      await care.setTask(med, 'done');
      await openRecords(t, store, care);
      expect(find.text('복용했어요'), findsNothing);
      await tap(t, find.widgetWithText(OutlinedButton, '일정 수정'));
      await tap(t, find.byType(SwitchListTile));
      await tap(t, find.widgetWithText(FilledButton, '복약 일정 저장'));
      final updated = store.records.singleWhere((r) => r['id'] == med['id']);
      expect(updated['notifyEnabled'], false);
      expect(updated['taskStatus'], 'done');
      expect(updated['lastOccurrence']['status'], 'done');
      expect(find.text('복용했어요'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'independent weekly times keep separate alerts and removing one leaves the other',
    (t) async {
      final store = PsigStore.demo();
      final care = PsigDailyCare(store);
      addTearDown(store.dispose);
      addTearDown(care.dispose);
      final date = DateTime.now().add(const Duration(days: 2));
      for (final hour in [8, 20]) {
        await store.action('record.save', {
          'petId': 'mocha',
          'type': 'reminder',
          'reminderKind': 'medication',
          'note': '병원 약',
          'at': DateTime.now().toUtc().toIso8601String(),
          'dueAt': DateTime(
            date.year,
            date.month,
            date.day,
            hour,
          ).toUtc().toIso8601String(),
          'repeat': {'unit': 'week', 'interval': 1},
          'notifyEnabled': true,
        });
      }
      await openRecords(t, store, care);
      expect(find.textContaining('매주'), findsNWidgets(2));
      expect(find.textContaining('08:00'), findsOneWidget);
      expect(find.textContaining('20:00'), findsOneWidget);
      expect(find.text('복용했어요'), findsNothing);
      await tap(t, find.widgetWithText(OutlinedButton, '일정 수정').first);
      await tap(t, find.widgetWithText(TextButton, '복약 일정 삭제'));
      await tap(t, find.widgetWithText(FilledButton, '삭제'));
      final left = store.records.where(
        (r) => r['reminderKind'] == 'medication',
      );
      expect(left.length, 1);
      expect(DateTime.parse(left.single['dueAt']).toLocal().hour, 20);
      expect(left.single['notifyEnabled'], true);
      expect(t.takeException(), isNull);
    },
  );
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
