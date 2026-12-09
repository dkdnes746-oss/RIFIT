import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path/path.dart' as paths;
import 'package:sqflite/sqflite.dart';
import 'package:timezone/timezone.dart' as tz;

import 'psig_demo.dart';

class PsigDeviceData {
  Future<Database>? _database;

  Future<Database> get _db => _database ??= _open();

  Future<Database> _open() async {
    return openDatabase(
      paths.join(await getDatabasesPath(), 'psig.db'),
      version: 2,
      onCreate: (database, version) async {
        await database.execute(
          'CREATE TABLE cache (uid TEXT PRIMARY KEY, body TEXT NOT NULL)',
        );
        await database.execute(
          'CREATE TABLE drafts (uid TEXT, id TEXT, operation TEXT NOT NULL, body TEXT NOT NULL, '
          'PRIMARY KEY (uid, id))',
        );
        await _createCareState(database);
      },
      onUpgrade: (database, previous, _) async {
        if (previous < 2) await _createCareState(database);
      },
    );
  }

  Future<void> _createCareState(Database database) => database.execute(
    'CREATE TABLE care_state (uid TEXT PRIMARY KEY, body TEXT NOT NULL)',
  );

  Future<PsigJson> readCareState(String uid) async {
    final db = await _db;
    final rows = await db.query(
      'care_state',
      where: 'uid = ?',
      whereArgs: [uid],
    );
    return rows.isEmpty
        ? {}
        : jsonDecode(rows.first['body'] as String) as PsigJson;
  }

  Future<void> writeCareState(String uid, PsigJson state) async {
    final db = await _db;
    await db.insert('care_state', {
      'uid': uid,
      'body': jsonEncode(state),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<PsigJson> read(String uid) async {
    final db = await _db;
    final rows = await db.query('cache', where: 'uid = ?', whereArgs: [uid]);
    return rows.isEmpty
        ? <String, dynamic>{}
        : (jsonDecode(rows.first['body'] as String) as PsigJson);
  }

  Future<void> write(String uid, PsigJson snapshot) async {
    final db = await _db;
    await db.insert('cache', {
      'uid': uid,
      'body': jsonEncode({
        'pets': snapshot['pets'],
        'records': snapshot['records'],
      }),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<PsigJson>> drafts(String uid) async {
    final db = await _db;
    final rows = await db.query(
      'drafts',
      where: 'uid = ?',
      whereArgs: [uid],
      orderBy: 'rowid',
    );
    return [
      for (final row in rows) jsonDecode(row['body'] as String) as PsigJson,
    ];
  }

  Future<void> putDraft(String uid, PsigJson draft) async {
    final db = await _db;
    await db.insert('drafts', {
      'uid': uid,
      'id': draft['id'],
      'operation': draft['requestId'],
      'body': jsonEncode(draft),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> sent(String uid, PsigJson draft) async {
    final db = await _db;
    await db.delete(
      'drafts',
      where: 'uid = ? AND id = ? AND operation = ?',
      whereArgs: [uid, draft['id'], draft['requestId']],
    );
  }

  Future<void> clean(String uid) async {
    final db = await _db;
    await db.transaction((transaction) async {
      await transaction.delete('cache', where: 'uid = ?', whereArgs: [uid]);
      await transaction.delete('drafts', where: 'uid = ?', whereArgs: [uid]);
      await transaction.delete(
        'care_state',
        where: 'uid = ?',
        whereArgs: [uid],
      );
    });
  }
}

const _completeAction = 'psig_reminder_complete';
const _snoozeAction = 'psig_reminder_snooze';
const _reminderCategory = 'psig_care_reminder';

String _accountScope(String uid) => sha256.convert(utf8.encode(uid)).toString();

class PsigReminderAction {
  const PsigReminderAction._(
    this.scope,
    this.recordId,
    this.dueAt,
    this.status,
    this._token,
    this.medication,
  );

  final bool medication;
  final String scope, recordId, status, _token;
  final DateTime dueAt;

  String get requestId => sha256
      .convert(
        utf8.encode(
          'reminder:$scope:$recordId:${dueAt.millisecondsSinceEpoch}:$_token',
        ),
      )
      .toString();

  static PsigReminderAction? parse(NotificationResponse response) {
    final status = switch (response.actionId) {
      _completeAction => 'done',
      _snoozeAction => 'snoozed',
      _ => null,
    };
    final payload = response.payload;
    if (status == null || payload == null || payload.length > 400) return null;
    try {
      final data = jsonDecode(payload);
      if (data is! PsigJson ||
          data['v'] != 1 ||
          data['scope'] is! String ||
          data['id'] is! String ||
          data['token'] is! String ||
          data['due'] is! int) {
        return null;
      }
      final scope = data['scope'] as String;
      final id = data['id'] as String;
      final token = data['token'] as String;
      final due = data['due'] as int;
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(scope) ||
          !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id) ||
          !RegExp(r'^[a-f0-9]{32}$').hasMatch(token) ||
          due < 946684800000 ||
          due > 4165516799999) {
        return null;
      }
      return PsigReminderAction._(
        scope,
        id,
        DateTime.fromMillisecondsSinceEpoch(due, isUtc: true),
        status,
        token,
        data['m'] == true,
      );
    } on FormatException {
      return null;
    }
  }
}

class PsigReminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static final _events = StreamController<void>.broadcast();
  static final _pending = <String, PsigReminderAction>{};
  static final _openedBirthdays = <String, String>{};
  static Future<void>? _initialized;
  static Future<void> _updates = Future.value();
  static const _medicationChannel = 'psig_private_schedule';
  static const _maxMedicationSlots = 8;

  Stream<void> get actions => _events.stream;

  Future<void> initializeActions() => _initialized ??= _setup();

  PsigReminderAction? takeAction(String uid, {bool medicationReady = true}) {
    final scope = _accountScope(uid);
    final entry = _pending.entries
        .where(
          (entry) =>
              entry.value.scope == scope &&
              (medicationReady || !entry.value.medication),
        )
        .firstOrNull;
    return entry == null ? null : _pending.remove(entry.key);
  }

  String? takeBirthdayOpen(String uid, {required bool Function(String) ready}) {
    final scope = _accountScope(uid);
    final pet = _openedBirthdays[scope];
    return pet != null && ready(pet) ? _openedBirthdays.remove(scope) : null;
  }

  static ({String scope, String pet})? _birthdayPayload(String? payload) {
    if (payload == null || payload.length > 400) return null;
    try {
      final data = jsonDecode(payload);
      if (data is! Map ||
          data['v'] != 1 ||
          data['birthdayPet'] is! String ||
          data['scope'] is! String) {
        return null;
      }
      final pet = data['birthdayPet'] as String,
          scope = data['scope'] as String;
      return RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(pet) &&
              RegExp(r'^[a-f0-9]{64}$').hasMatch(scope)
          ? (scope: scope, pet: pet)
          : null;
    } on FormatException {
      return null;
    }
  }

  static void _receive(NotificationResponse response) {
    if (response.notificationResponseType ==
        NotificationResponseType.selectedNotification) {
      final birthday = _birthdayPayload(response.payload);
      if (birthday != null) {
        _openedBirthdays[birthday.scope] = birthday.pet;
        if (_openedBirthdays.length > 8) {
          _openedBirthdays.remove(_openedBirthdays.keys.first);
        }
        _events.add(null);
        return;
      }
    }
    final action = PsigReminderAction.parse(response);
    if (action == null) return;
    _pending.putIfAbsent(action.requestId, () => action);
    if (_pending.length > 32) _pending.remove(_pending.keys.first);
    _events.add(null);
  }

  static Future<void> _setup() async {
    final foreground = {DarwinNotificationActionOption.foreground};
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              _reminderCategory,
              actions: [
                DarwinNotificationAction.plain(
                  _completeAction,
                  '완료',
                  options: foreground,
                ),
                DarwinNotificationAction.plain(
                  _snoozeAction,
                  '30분 미루기',
                  options: foreground,
                ),
              ],
            ),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: _receive,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      final response = launch?.notificationResponse;
      if (response != null) _receive(response);
    }
  }

  int _id(String uid, String id) {
    final bytes = sha256.convert(utf8.encode('$uid:$id')).bytes;
    return ((bytes[0] & 127) << 24) |
        (bytes[1] << 16) |
        (bytes[2] << 8) |
        bytes[3];
  }

  Future<void> _serialize(Future<void> Function() update) {
    final next = _updates.then((_) => update());
    _updates = next.catchError((Object _) {});
    return next;
  }

  Future<bool> requestMedicationPermission() =>
      _privateSchedulePermission(prompt: true);

  Future<bool> requestBirthdayPermission() =>
      _privateSchedulePermission(prompt: true);

  Future<bool> _privateSchedulePermission({required bool prompt}) async {
    if (kIsWeb ||
        !const {
          TargetPlatform.android,
          TargetPlatform.iOS,
        }.contains(defaultTargetPlatform)) {
      return false;
    }
    try {
      await initializeActions();
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        if (await android.areNotificationsEnabled() != true &&
            (!prompt ||
                await android.requestNotificationsPermission() != true)) {
          return false;
        }
        final channels = await android.getNotificationChannels();
        return channels?.any(
              (channel) =>
                  channel.id == _medicationChannel &&
                  channel.importance == Importance.none,
            ) !=
            true;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios == null) return false;
      var state = await ios.checkPermissions();
      if (state?.isAlertEnabled == true && state?.isEnabled == true) {
        return true;
      }
      if (!prompt ||
          await ios.requestPermissions(alert: true, sound: true) != true) {
        return false;
      }
      state = await ios.checkPermissions();
      return state?.isEnabled == true && state?.isAlertEnabled == true;
    } catch (_) {
      return false;
    }
  }

  // Native calendar triggers match the next clock time immediately, even when their supplied
  // start date is much later. Use dated occurrences until the intended first date is within
  // one interval. Reconcile on app resume so the series becomes an indefinite native repeat.
  @visibleForTesting
  static List<({DateTime at, DateTimeComponents? repeat})> medicationAlarmPlan(
    PsigJson record,
    DateTime now,
  ) {
    final due = DateTime.tryParse(record['dueAt']?.toString() ?? '')?.toUtc();
    if (record['notifyEnabled'] == false ||
        record['taskStatus'] != null ||
        due == null) {
      return [];
    }
    final unit = record['repeat'] is Map ? record['repeat']['unit'] : null;
    final step = switch (unit) {
      'day' => const Duration(days: 1),
      'week' => const Duration(days: 7),
      _ => null,
    };
    DateTime roundUp(DateTime at) => DateTime.fromMillisecondsSinceEpoch(
      ((at.microsecondsSinceEpoch + 999999) ~/ 1000000) * 1000,
      isUtc: true,
    );
    if (step == null) {
      return due.isAfter(now) ? [(at: roundUp(due), repeat: null)] : [];
    }
    final anchor = DateTime.tryParse(
      record['repeatAnchorAt']?.toString() ?? '',
    )?.toUtc();
    final planned = <({DateTime at, DateTimeComponents? repeat})>[];
    var first = due;
    if (anchor != null) {
      if (due.isAfter(now)) planned.add((at: roundUp(due), repeat: null));
      final after = due.isAfter(now) ? due : now;
      final intervals =
          after.difference(anchor).inMicroseconds ~/ step.inMicroseconds;
      first = anchor.add(step * (intervals < 1 ? 1 : intervals + 1));
    } else if (!due.isAfter(now)) {
      final intervals =
          now.difference(due).inMicroseconds ~/ step.inMicroseconds + 1;
      first = due.add(step * intervals);
    }
    first = roundUp(first);
    if (first.difference(now) < step) {
      planned.add((
        at: first,
        repeat: unit == 'day'
            ? DateTimeComponents.time
            : DateTimeComponents.dayOfWeekAndTime,
      ));
    } else {
      while (planned.length < _maxMedicationSlots) {
        planned.add((at: first, repeat: null));
        first = first.add(step);
      }
    }
    return planned;
  }

  /// 00:00 UTC is 09:00 on the same calendar date in Korea throughout the year.
  /// Leap-day birthdays use the last day of February. Four dated reservations cover
  /// a complete leap cycle and are replenished on startup/resume.
  @visibleForTesting
  static List<({DateTime at, DateTimeComponents? repeat})> birthdayAlarmPlan(
    PsigJson pet,
    DateTime now,
  ) {
    final raw = pet['birthday'];
    if (pet['birthdayReminderEnabled'] != true ||
        raw is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
      return [];
    }
    final born = DateTime.tryParse('${raw}T00:00:00Z');
    if (born == null ||
        born.year < 1 ||
        born.toIso8601String().substring(0, 10) != raw) {
      return [];
    }
    final today = now.toUtc().add(const Duration(hours: 9));
    if (born.isAfter(DateTime.utc(today.year, today.month, today.day))) {
      return [];
    }
    final leapDay = born.month == 2 && born.day == 29;
    DateTime anniversary(int year) => DateTime.utc(
      year,
      born.month,
      leapDay ? DateTime.utc(year, 3, 0).day : born.day,
    );
    var year = today.year;
    if (!anniversary(year).isAfter(now)) year++;
    if (!leapDay) {
      return [(at: anniversary(year), repeat: DateTimeComponents.dateAndTime)];
    }
    return [
      for (var offset = 0; offset < 4; offset++)
        (at: anniversary(year + offset), repeat: null),
    ];
  }

  Future<void> syncBirthdays(
    String uid,
    List<PsigJson> pets, {
    required bool complete,
  }) => _serialize(() async {
    await initializeActions();
    final scope = _accountScope(uid);
    final known = {
      for (final pet in pets)
        if (pet['id'] is String) pet['id'] as String,
    };
    final pending = await _plugin.pendingNotificationRequests();
    final managed = <int, String?>{};
    for (final entry in pending) {
      final birthday = _birthdayPayload(entry.payload);
      if (birthday?.scope == scope &&
          (complete || known.contains(birthday!.pet))) {
        managed[entry.id] = entry.payload;
      }
    }
    final requested =
        <({int id, DateTime at, DateTimeComponents? repeat, String payload})>[];
    if (pets.any((pet) => pet['birthdayReminderEnabled'] == true) &&
        await _privateSchedulePermission(prompt: false)) {
      final now = DateTime.now();
      for (final pet in pets) {
        final petId = pet['id'];
        if (petId is! String ||
            !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(petId)) {
          continue;
        }
        for (final alarm in birthdayAlarmPlan(pet, now)) {
          final slot = alarm.repeat == null
              ? alarm.at.year.toString()
              : 'annual';
          final signature = sha256
              .convert(utf8.encode('${alarm.at.month}/${alarm.at.day}/$slot'))
              .toString()
              .substring(0, 12);
          requested.add((
            id: _id(uid, '#birthday/$petId/$slot'),
            at: alarm.at,
            repeat: alarm.repeat,
            payload: jsonEncode({
              'v': 1,
              'scope': scope,
              'birthdayPet': petId,
              'plan': signature,
            }),
          ));
        }
      }
    }
    requested.sort((a, b) => a.at.compareTo(b.at));
    final maximum = defaultTargetPlatform == TargetPlatform.iOS
        ? (64 - (pending.length - managed.length)).clamp(0, 64)
        : requested.length;
    final plan = requested.take(maximum).toList();
    final desiredIds = plan.map((alarm) => alarm.id).toSet();
    for (final id in managed.keys.where((id) => !desiredIds.contains(id))) {
      await _plugin.cancel(id: id);
    }
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _medicationChannel,
        '예약 알림',
        channelDescription: '앱에서 설정한 개인 일정 알림',
        visibility: NotificationVisibility.private,
      ),
      iOS: DarwinNotificationDetails(),
    );
    for (final alarm in plan) {
      if (managed[alarm.id] == alarm.payload) continue;
      await _plugin.zonedSchedule(
        id: alarm.id,
        title: 'PSIG 기념일 알림',
        body: '앱에서 오늘의 기념일을 확인하세요.',
        scheduledDate: tz.TZDateTime.from(alarm.at, tz.UTC),
        notificationDetails: details,
        payload: alarm.payload,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: alarm.repeat,
      );
    }
  });

  List<int> _slotIds(String uid, String id) => [
    _id(uid, id),
    for (var i = 1; i < _maxMedicationSlots; i++) _id(uid, '$id#med:$i'),
  ];

  Future<void> _cancelRecord(String uid, String id) async {
    await initializeActions();
    final ids = _slotIds(uid, id);
    // cancel also dismisses outstanding delivered actions from this reminder.
    await Future.wait(ids.map((value) => _plugin.cancel(id: value)));
  }

  // Called only after a complete server medication page (never a cache or partial page).
  // The tagged payload also identifies alarms left by a prior process after a remote deletion.
  Future<void> cancelMissingMedication(String uid, Set<String> activeIds) =>
      _serialize(() async {
        await initializeActions();
        final scope = _accountScope(uid);
        for (final pending in await _plugin.pendingNotificationRequests()) {
          final raw = pending.payload;
          if (raw == null || raw.length > 400) continue;
          try {
            final data = jsonDecode(raw);
            if (data is Map &&
                data['m'] == true &&
                data['scope'] == scope &&
                data['id'] is String &&
                !activeIds.contains(data['id'])) {
              await _plugin.cancel(id: pending.id);
            }
          } on FormatException {
            continue;
          }
        }
        _pending.removeWhere(
          (_, action) =>
              action.scope == scope &&
              action.medication &&
              !activeIds.contains(action.recordId),
        );
      });

  Future<void> _scheduleMedication(
    String uid,
    String id,
    PsigJson record,
  ) async {
    if (record['notifyEnabled'] == false ||
        record['taskStatus'] != null ||
        !await _privateSchedulePermission(prompt: false)) {
      await _cancelRecord(uid, id);
      return;
    }
    final ids = _slotIds(uid, id);
    final pending = await _plugin.pendingNotificationRequests();
    final otherCount = pending.where((row) => !ids.contains(row.id)).length;
    final limit = defaultTargetPlatform == TargetPlatform.iOS
        ? (64 - otherCount).clamp(0, _maxMedicationSlots)
        : _maxMedicationSlots;
    final plan = medicationAlarmPlan(
      record,
      DateTime.now(),
    ).take(limit).toList();
    final due = DateTime.tryParse(record['dueAt']?.toString() ?? '');
    for (final entry in pending.where(
      (entry) => ids.skip(plan.length).contains(entry.id),
    )) {
      await _plugin.cancel(id: entry.id);
    }
    if (due == null || plan.isEmpty) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _medicationChannel,
        '예약 알림',
        channelDescription: '앱에서 설정한 개인 일정 알림',
        visibility: NotificationVisibility.private,
        actions: [
          AndroidNotificationAction(
            _completeAction,
            '완료',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            _snoozeAction,
            '30분 미루기',
            showsUserInterface: true,
          ),
        ],
      ),
      iOS: DarwinNotificationDetails(categoryIdentifier: _reminderCategory),
    );
    for (var i = 0; i < plan.length; i++) {
      final alarm = plan[i];
      final current = DateTime.now();
      final at = alarm.at.isAfter(current)
          ? alarm.at
          : current.add(const Duration(seconds: 1));
      await _plugin.zonedSchedule(
        id: ids[i],
        title: 'PSIG 예약 알림',
        body: '앱에서 예약한 일정을 확인하세요.',
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: alarm.repeat,
        payload: jsonEncode({
          'v': 1,
          'm': true,
          'scope': _accountScope(uid),
          'id': id,
          'due': due.millisecondsSinceEpoch,
          'token': psigId(),
        }),
      );
    }
  }

  Future<void> schedule(String uid, PsigJson record) {
    final id = record['id'];
    if (record['type'] != 'reminder' || id is! String) return Future.value();
    return _serialize(
      () => record['reminderKind'] == 'medication'
          ? _scheduleMedication(uid, id, record)
          : _scheduleGeneral(uid, id, record),
    );
  }

  Future<void> _scheduleGeneral(String uid, String id, PsigJson record) async {
    final dueAt = DateTime.tryParse(record['dueAt']?.toString() ?? '');
    final now = DateTime.now();
    final unit = (record['repeat'] as PsigJson?)?['unit'];
    final interval = switch (unit) {
      'day' => const Duration(days: 1),
      'week' => const Duration(days: 7),
      _ => null,
    };
    final repeatOnSchedule =
        interval != null && record['repeatAnchorAt'] == null;
    if (dueAt == null ||
        record['taskStatus'] != null ||
        (!dueAt.isAfter(now) && !repeatOnSchedule)) {
      await _cancelRecord(uid, id);
      return;
    }
    var nextAt = dueAt;
    if (!dueAt.isAfter(now) && interval != null) {
      final steps =
          now.difference(dueAt).inMilliseconds ~/ interval.inMilliseconds + 1;
      nextAt = dueAt.add(interval * steps);
    }
    final recurring = repeatOnSchedule && nextAt.difference(now) <= interval;

    await initializeActions();
    final extraIds = _slotIds(uid, id).skip(1).toSet();
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (extraIds.contains(pending.id)) await _plugin.cancel(id: pending.id);
    }
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null &&
        await android.requestNotificationsPermission() == false) {
      return;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null &&
        await ios.requestPermissions(alert: true, sound: true) == false) {
      return;
    }
    await _plugin.zonedSchedule(
      id: _id(uid, id),
      title: 'PSIG 돌봄 일정',
      body: '앱에서 예정된 반려동물 돌봄 일정을 확인하세요.',
      scheduledDate: tz.TZDateTime.from(nextAt, tz.UTC),
      payload: jsonEncode({
        'v': 1,
        'scope': _accountScope(uid),
        'id': id,
        'due': dueAt.millisecondsSinceEpoch,
        'token': psigId(),
      }),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'psig_reminders',
          '돌봄 일정',
          channelDescription: '예방접종과 검진 일정 알림',
          actions: [
            AndroidNotificationAction(
              _completeAction,
              '완료',
              showsUserInterface: true,
            ),
            AndroidNotificationAction(
              _snoozeAction,
              '30분 미루기',
              showsUserInterface: true,
            ),
          ],
        ),
        iOS: DarwinNotificationDetails(categoryIdentifier: _reminderCategory),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: recurring
          ? (unit == 'day'
                ? DateTimeComponents.time
                : DateTimeComponents.dayOfWeekAndTime)
          : null,
    );
  }

  Future<void> cancel(String uid, String id) =>
      _serialize(() => _cancelRecord(uid, id));

  Future<void> cancelAll() => _serialize(() async {
    _openedBirthdays.clear();
    await initializeActions();
    await _plugin.cancelAllPendingNotifications();
  });
}
