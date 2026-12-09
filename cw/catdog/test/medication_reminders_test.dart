import 'dart:convert';

import 'package:catdog/psig_device.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 12, 8, 10);
  Map<String, dynamic> medication(DateTime due, [String? repeat]) => {
    'id': 'schedule-1',
    'type': 'reminder',
    'reminderKind': 'medication',
    'dueAt': due.toIso8601String(),
    'note': '비공개 약 이름',
    if (repeat != null) 'repeat': {'unit': repeat},
  };

  test('one-off, disabled, completed and missing schedules', () {
    final record = medication(now.add(const Duration(minutes: 15)));
    final one = PsigReminders.medicationAlarmPlan(record, now).single;
    expect(one.at, now.add(const Duration(minutes: 15)));
    expect(one.repeat, isNull);
    for (final row in [
      {...record, 'notifyEnabled': false},
      {...record, 'taskStatus': 'done'},
      {...record, 'dueAt': 'invalid'},
      medication(now),
    ]) {
      expect(PsigReminders.medicationAlarmPlan(row, now), isEmpty);
    }
  });

  test('near daily/weekly and overdue series use the original clock time', () {
    final close = now.add(const Duration(hours: 2));
    expect(
      PsigReminders.medicationAlarmPlan(medication(close, 'day'), now).single,
      (at: close, repeat: DateTimeComponents.time),
    );
    final week = now.add(const Duration(days: 5));
    expect(
      PsigReminders.medicationAlarmPlan(medication(week, 'week'), now).single,
      (at: week, repeat: DateTimeComponents.dayOfWeekAndTime),
    );
    final previous = now.subtract(const Duration(days: 9, hours: 1));
    expect(
      PsigReminders.medicationAlarmPlan(
        medication(previous, 'day'),
        now,
      ).single.at,
      now.add(const Duration(hours: 23)),
    );
  });

  test(
    'distant first dates never cause an earlier matching calendar alert',
    () {
      for (final unit in ['day', 'week']) {
        final due = now.add(
          const Duration(days: 22, minutes: 2, milliseconds: 20),
        );
        final step = Duration(days: unit == 'day' ? 1 : 7);
        final record = medication(due, unit);
        final planned = PsigReminders.medicationAlarmPlan(record, now);
        expect(planned.length, 8);
        for (var i = 0; i < planned.length; i++) {
          expect(planned[i].repeat, isNull);
          expect(planned[i].at.isBefore(due.add(step * i)), isFalse);
          expect(planned[i].at.difference(due.add(step * i)).inSeconds, 0);
        }
        final rearmed = PsigReminders.medicationAlarmPlan(
          record,
          due.subtract(const Duration(hours: 1)),
        );
        expect(rearmed.single.repeat, isNotNull);
      }
    },
  );

  test('snoozed dose alerts once and returns to the original repeat time', () {
    final original = now.subtract(const Duration(minutes: 4));
    final snoozed = now.add(const Duration(minutes: 30));
    final record = {
      ...medication(snoozed, 'day'),
      'repeatAnchorAt': original.toIso8601String(),
    };
    final plan = PsigReminders.medicationAlarmPlan(record, now);
    expect(plan.length, 2);
    expect(plan.first, (at: snoozed, repeat: null));
    expect(plan.last, (
      at: original.add(const Duration(days: 1)),
      repeat: DateTimeComponents.time,
    ));
    final afterSnooze = PsigReminders.medicationAlarmPlan(
      record,
      snoozed.add(const Duration(minutes: 1)),
    );
    expect(afterSnooze, [plan.last]);
  });

  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'Android permission, private scheduled text, and cancellation of every occurrence',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      var allowed = false;
      var prompts = 0;
      final scheduled = <int, Map>{};
      final cancelled = <int>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'initialize':
            return true;
          case 'getNotificationAppLaunchDetails':
            return {'notificationLaunchedApp': false};
          case 'areNotificationsEnabled':
            return allowed;
          case 'requestNotificationsPermission':
            prompts++;
            return allowed;
          case 'getNotificationChannels':
            return [];
          case 'pendingNotificationRequests':
            return [
              for (final entry in scheduled.values)
                {
                  'id': entry['id'],
                  'title': entry['title'],
                  'body': entry['body'],
                  'payload': entry['payload'],
                },
            ];
          case 'zonedSchedule':
            final args = call.arguments as Map;
            scheduled[args['id'] as int] = args;
            return null;
          case 'cancel':
            final id = (call.arguments as Map)['id'] as int;
            cancelled.add(id);
            scheduled.remove(id);
            return null;
          default:
            return null;
        }
      });
      final reminders = PsigReminders();
      expect(await reminders.requestMedicationPermission(), isFalse);
      expect(prompts, 1);
      allowed = true;
      expect(await reminders.requestMedicationPermission(), isTrue);
      final due = DateTime.now().toUtc().add(const Duration(days: 15));
      final row = medication(due, 'day');
      await reminders.schedule('owner-1', row);
      expect(scheduled.length, 8);
      for (final call in scheduled.values) {
        expect(call['title'], 'PSIG 예약 알림');
        expect(call['body'], '앱에서 예약한 일정을 확인하세요.');
        final payload = jsonDecode(call['payload'] as String) as Map;
        expect(payload['id'], row['id']);
        expect(payload['due'], due.millisecondsSinceEpoch);
        expect(payload['m'], isTrue);
        expect(call.toString().contains('비공개 약 이름'), isFalse);
        expect(call.toString().contains('owner-1'), isFalse);
      }
      // A complete page for one signed-in account may only remove that account's tagged alarms.
      await reminders.cancelMissingMedication('another-owner', {});
      expect(scheduled.length, 8);
      await reminders.cancelMissingMedication('owner-1', {'schedule-1'});
      expect(scheduled.length, 8);
      // Simulates reconciliation after a cold start with no in-memory list of old reminder IDs.
      await PsigReminders().cancelMissingMedication('owner-1', {});
      expect(scheduled, isEmpty);
      await reminders.schedule('owner-1', row);
      final ids = scheduled.keys.toSet();
      await reminders.schedule('owner-1', {...row, 'notifyEnabled': false});
      expect(scheduled, isEmpty);
      expect(cancelled, containsAll(ids));
    },
  );

  test(
    'iOS verifies the resulting alert permission; unsupported platforms return false',
    () async {
      final reminders = PsigReminders();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      IOSFlutterLocalNotificationsPlugin.registerWith();
      var enabled = false;
      var prompts = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'checkPermissions') {
          return {'isEnabled': enabled, 'isAlertEnabled': enabled};
        }
        if (call.method == 'requestPermissions') {
          prompts++;
          return true;
        }
        return null;
      });
      expect(await reminders.requestMedicationPermission(), isFalse);
      expect(prompts, 1);
      enabled = true;
      expect(await reminders.requestMedicationPermission(), isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(await reminders.requestMedicationPermission(), isFalse);
    },
  );
}
