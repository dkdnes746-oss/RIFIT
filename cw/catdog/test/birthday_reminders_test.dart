import 'dart:convert';

import 'package:catdog/psig_device.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> pet(
    String birthday, {
    bool enabled = true,
    String id = 'pet-a',
  }) => {
    'id': id,
    'name': '비공개 이름',
    'birthday': birthday,
    'birthdayReminderEnabled': enabled,
  };

  test('09:00 Korea time and Jan 1 rollover use the Korea calendar date', () {
    final row = pet('2020-01-01');
    final justBefore = DateTime.utc(2026, 12, 31, 23, 59);
    expect(PsigReminders.birthdayAlarmPlan(row, justBefore).single, (
      at: DateTime.utc(2027, 1, 1),
      repeat: DateTimeComponents.dateAndTime,
    ));
    expect(
      PsigReminders.birthdayAlarmPlan(row, DateTime.utc(2027, 1, 1)).single.at,
      DateTime.utc(2028, 1, 1),
    );
    expect(
      PsigReminders.birthdayAlarmPlan(pet('2019-12-31'), justBefore).single.at,
      DateTime.utc(2027, 12, 31),
    );
  });

  test(
    'February 29 is observed every year on last day of February, including century rollover',
    () {
      final row = pet('2020-02-29');
      expect(
        PsigReminders.birthdayAlarmPlan(
          row,
          DateTime.utc(2026, 2, 26),
        ).map((alarm) => (alarm.at, alarm.repeat)),
        [
          (DateTime.utc(2026, 2, 28), null),
          (DateTime.utc(2027, 2, 28), null),
          (DateTime.utc(2028, 2, 29), null),
          (DateTime.utc(2029, 2, 28), null),
        ],
      );
      expect(
        PsigReminders.birthdayAlarmPlan(
          row,
          DateTime.utc(2099, 12, 31),
        ).first.at,
        DateTime.utc(2100, 2, 28),
      );
    },
  );

  test(
    'unset, disabled, invalid and future dates do not create reservations',
    () {
      final now = DateTime.utc(2026, 12, 8);
      for (final row in [
        pet('2020-02-29', enabled: false),
        pet('2024-9-8'),
        pet('2021-02-29'),
        pet('2027-02-01'),
        pet('2020-00-00'),
        {'birthday': '2020-01-01'},
        {'birthdayReminderEnabled': true},
      ]) {
        expect(PsigReminders.birthdayAlarmPlan(row, now), isEmpty);
      }
    },
  );

  test(
    'native cold tap, annual/leap edits, opt-out and remote removal preserve other notifications',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final uid = 'guardian-example';
      final cold = jsonEncode({
        'v': 1,
        'scope': sha256.convert(utf8.encode(uid)).toString(),
        'birthdayPet': 'pet-a',
      });
      final pending = <int, Map>{
        123: {
          'id': 123,
          'title': '기존 일정',
          'body': '기존 일정',
          'payload': jsonEncode({'v': 1, 'm': true, 'id': 'medication'}),
        },
      };
      var grants = 0, schedules = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'initialize':
            return true;
          case 'getNotificationAppLaunchDetails':
            return {
              'notificationLaunchedApp': true,
              'notificationResponse': {
                'notificationId': 45,
                'notificationResponseType': 0,
                'payload': cold,
              },
            };
          case 'areNotificationsEnabled':
            return true;
          case 'getNotificationChannels':
            return [];
          case 'requestNotificationsPermission':
            grants++;
            return true;
          case 'pendingNotificationRequests':
            return [
              for (final item in pending.values)
                {
                  'id': item['id'],
                  'title': item['title'],
                  'body': item['body'],
                  'payload': item['payload'],
                },
            ];
          case 'zonedSchedule':
            final args = call.arguments as Map;
            pending[args['id'] as int] = args;
            schedules++;
            return null;
          case 'cancel':
            pending.remove((call.arguments as Map)['id'] as int);
            return null;
          default:
            return null;
        }
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      });
      final service = PsigReminders();
      await service.initializeActions();
      expect(
        service.takeBirthdayOpen('another-account', ready: (_) => true),
        isNull,
      );
      expect(service.takeBirthdayOpen(uid, ready: (_) => false), isNull);
      expect(service.takeBirthdayOpen(uid, ready: (_) => true), 'pet-a');
      expect(service.takeBirthdayOpen(uid, ready: (_) => true), isNull);

      final a = pet('2020-03-12');
      await service.syncBirthdays(uid, [a], complete: true);
      final annual = pending.values.singleWhere((item) => item['id'] != 123);
      expect(
        annual['matchDateTimeComponents'],
        DateTimeComponents.dateAndTime.index,
      );
      expect(annual['payload'], isNot(contains('2020')));
      expect(annual.toString(), isNot(contains('비공개 이름')));
      expect(annual.toString(), isNot(contains(uid)));
      expect(annual['title'], 'PSIG 기념일 알림');
      await service.syncBirthdays(uid, [a], complete: true);
      expect(schedules, 1);
      expect(grants, 0);

      await service.syncBirthdays(uid, [pet('2020-04-15')], complete: true);
      expect(schedules, 2);
      expect(pending.length, 2);
      expect(pending.containsKey(annual['id']), isTrue);
      await service.syncBirthdays(uid, [pet('2020-02-29')], complete: true);
      expect(pending.length, 5);
      expect(pending.containsKey(annual['id']), isFalse);
      await service.syncBirthdays(uid, [], complete: false);
      await service.syncBirthdays('another-account', [], complete: true);
      expect(pending.length, 5);
      await service.syncBirthdays(uid, [
        pet('2020-02-29', enabled: false),
      ], complete: false);
      expect(pending.keys, [123]);
      await service.syncBirthdays(uid, [a], complete: true);
      await service.syncBirthdays(uid, [], complete: true);
      expect(pending.keys, [123]);
    },
  );
}
