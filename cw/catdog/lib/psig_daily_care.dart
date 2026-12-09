import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:speech_to_text/speech_to_text.dart';

import 'psig_device.dart';
import 'psig_store.dart';

class PsigDailyCare extends ChangeNotifier {
  PsigDailyCare(
    this.store, {
    PsigDeviceData? device,
    DateTime Function()? clock,
    this.onBirthdayOpened,
  }) : _device = device ?? PsigDeviceData(),
       _clock = clock ?? DateTime.now {
    store.addListener(_storeChanged);
    _ready = _restore();
    if (_live && _nativeNotifications) {
      _lifecycle = AppLifecycleListener(
        onResume: () {
          _reconcileMedication(force: true);
          _reconcileBirthdays(force: true);
        },
      );
      _notificationSubscription = _reminders.actions.listen(
        (_) => _dispatchReminderActions(),
      );
      unawaited(_initializeNotificationActions());
    }
  }

  final PsigStore store;
  final ValueChanged<String>? onBirthdayOpened;
  Map<String, (Object?, bool)>? _birthdayVersions;
  bool _birthdayCoverage = false;
  final PsigDeviceData _device;
  final DateTime Function() _clock;
  final _reminders = PsigReminders();
  final _speech = SpeechToText();
  final _queue = <PsigJson>[];
  final _waterDefaults = <String, num>{};
  final _demoUndo = <String, PsigJson>{};
  final _waiting = <String>{};
  final _results = <String, PsigJson>{};
  final _errors = <String, Object>{};
  late final Future<void> _ready;
  Future<void> _writes = Future.value();
  Future<void>? _flushing;
  Future<PsigJson>? _endingWalk;
  StreamSubscription<void>? _notificationSubscription;
  AppLifecycleListener? _lifecycle;
  bool _notificationsReady = false;
  Set<String>? _lastActiveMedicationIds;
  final _medicationVersions =
      <String, (Object?, Object?, Object?, Object?, Object?)>{};
  Future<void>? _dispatching;
  List<PsigJson> _reviewDrafts = [];
  PsigJson? _walk;
  String? _batchId;
  bool _closed = false, _speechReady = false;
  String? interpretationSummary, syncError;
  bool listening = false;

  bool get _live => !store.preview && !store.guest;
  bool get _nativeNotifications =>
      !kIsWeb &&
      const {
        TargetPlatform.android,
        TargetPlatform.iOS,
      }.contains(defaultTargetPlatform);
  bool get speechAvailable => store.preview || _nativeNotifications;
  int get pendingCount => _queue.length;
  List<PsigJson> get reviewDrafts => List.unmodifiable(
    _reviewDrafts.where((row) => row['petId'] == store.petId),
  );
  String? get walkPetId => _walk?['petId'] as String?;
  DateTime? get walkStartedAt =>
      DateTime.tryParse(_walk?['startedAt']?.toString() ?? '')?.toLocal();
  Duration get walkElapsed {
    final start = walkStartedAt;
    if (start == null) return Duration.zero;
    final end = DateTime.tryParse(_walk?['finishedAt']?.toString() ?? '');
    final elapsed = (end ?? _clock()).difference(start);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  num get waterDefault => _waterDefaults[store.petId] ?? 100;

  List<PsigJson> get pendingCareRecords => [
    for (final command in _queue)
      for (final item in _items((command['optimistic'] as PsigJson)['items']))
        {...item, 'pending': true},
  ];

  List<PsigJson> get tasks {
    final reminders = {
      for (final row in store.records)
        if (row['type'] == 'reminder' && row['id'] is String) row['id']: row,
      for (final row in pendingCareRecords)
        if (row['type'] == 'reminder') row['id']: row,
      for (final command in _queue)
        if ((command['optimistic'] as PsigJson)['record']
            case final PsigJson row)
          row['id']: {...row, 'pending': true},
    };
    return reminders.values
        .where((row) => row['petId'] == store.petId && row['dueAt'] is String)
        .toList()
      ..sort((left, right) => _due(left).compareTo(_due(right)));
  }

  DateTime _due(PsigJson row) =>
      DateTime.tryParse(row['dueAt']?.toString() ?? '') ?? _clock();
  String _now() => _clock().toUtc().toIso8601String();
  List<PsigJson> _items(Object? value) =>
      value is List ? value.whereType<PsigJson>().toList() : [];

  void _emit() {
    if (!_closed) notifyListeners();
  }

  String _pet() {
    final selected = store.petId;
    if (selected == null || !store.pets.any((pet) => pet['id'] == selected)) {
      throw const PsigException('먼저 반려동물을 선택해 주세요.');
    }
    return selected;
  }

  Future<void> _restore() async {
    if (!_live) return;
    try {
      final state = await _device.readCareState(store.uid);
      if (_closed) return;
      _walk = state['walk'] as PsigJson?;
      _reviewDrafts = _items(state['review']);
      _batchId = state['batchId'] as String?;
      _queue.addAll(_items(state['queue']));
      final defaults = state['waterDefaults'] as PsigJson? ?? {};
      for (final entry in defaults.entries) {
        if (entry.value is num) _waterDefaults[entry.key] = entry.value as num;
      }
      _emit();
      _storeChanged();
    } catch (_) {
      syncError = '이 기기의 돌봄 상태를 불러오지 못했어요.';
      _emit();
    }
  }

  Future<void> _persist() {
    if (!_live || _closed) return Future.value();
    final state = <String, dynamic>{
      'walk': _walk,
      'review': List<PsigJson>.of(_reviewDrafts),
      'batchId': _batchId,
      'queue': List<PsigJson>.of(_queue),
      'waterDefaults': Map<String, num>.of(_waterDefaults),
    };
    final written = _writes.then((_) async {
      if (!_closed) await _device.writeCareState(store.uid, state);
    });
    _writes = written.catchError((Object _) {
      syncError = '이 기기의 돌봄 정보를 저장하지 못했어요.';
      _emit();
    });
    return written;
  }

  void _storeChanged() {
    _emit();
    _reconcileMedication();
    _reconcileBirthdays();
    if (_notificationsReady) _dispatchReminderActions();
    if (_live &&
        _queue.isNotEmpty &&
        _flushing == null &&
        !store.busy &&
        !store.offline) {
      unawaited(_sync());
    }
  }

  @override
  void dispose() {
    _closed = true;
    _lifecycle?.dispose();
    store.removeListener(_storeChanged);
    unawaited(_notificationSubscription?.cancel());
    if (_speechReady) unawaited(_speech.cancel());
    super.dispose();
  }

  Future<void> _initializeNotificationActions() async {
    try {
      await _ready;
      if (_closed) return;
      await _reminders.initializeActions();
      _notificationsReady = true;
      _reconcileMedication();
      _reconcileBirthdays();
      _dispatchReminderActions();
    } catch (_) {
      // The app's in-app reminders still work without a native notification channel.
    }
  }

  void _reconcileBirthdays({bool force = false}) {
    if (!_notificationsReady || _closed) return;
    final pets = store.pets;
    final versions = <String, (Object?, bool)>{
      for (final pet in pets)
        if (pet['id'] is String)
          pet['id'] as String: (
            pet['birthday'],
            pet['birthdayReminderEnabled'] == true,
          ),
    };
    final complete = store.petSnapshotComplete;
    if (!force &&
        mapEquals(_birthdayVersions, versions) &&
        (_birthdayCoverage || !complete)) {
      return;
    }
    _birthdayVersions = versions;
    _birthdayCoverage = complete;
    unawaited(
      _reminders.syncBirthdays(store.uid, pets, complete: complete).catchError((
        Object _,
      ) {
        if (identical(_birthdayVersions, versions)) _birthdayVersions = null;
      }),
    );
  }

  void _openBirthdayFromNotification() {
    if (_closed || store.busy || onBirthdayOpened == null) return;
    final existing = store.pets.map((pet) => pet['id']).toSet();
    final id = _reminders.takeBirthdayOpen(
      store.uid,
      ready: (id) => existing.contains(id) || store.petSnapshotComplete,
    );
    if (id != null && existing.contains(id)) onBirthdayOpened!(id);
  }

  void _reconcileMedication({bool force = false}) {
    if (!_notificationsReady || _closed) return;
    final active = <String>{};
    final seen = <String>{};
    for (final row in store.records) {
      final id = row['id'];
      if (id is! String) continue;
      if (row['type'] != 'reminder' || row['reminderKind'] != 'medication') {
        _medicationVersions.remove(id);
        continue;
      }
      seen.add(id);
      if (row['taskStatus'] == null && row['notifyEnabled'] != false) {
        active.add(id);
      }
      final repeat = row['repeat'];
      final version = (
        row['dueAt'],
        repeat is Map ? repeat['unit'] : null,
        row['repeatAnchorAt'],
        row['taskStatus'],
        row['notifyEnabled'],
      );
      if (!force && _medicationVersions[id] == version) continue;
      _medicationVersions[id] = version;
      unawaited(
        _reminders.schedule(store.uid, row).catchError((Object _) {
          if (_medicationVersions[id] == version) {
            _medicationVersions.remove(id);
          }
        }),
      );
    }
    if (!store.medicationSnapshotComplete) {
      _lastActiveMedicationIds = null;
      return;
    }
    for (final id
        in _medicationVersions.keys
            .where((id) => !seen.contains(id))
            .toList()) {
      _medicationVersions.remove(id);
      unawaited(_reminders.cancel(store.uid, id).catchError((Object _) {}));
    }
    if (force || !setEquals(_lastActiveMedicationIds, active)) {
      _lastActiveMedicationIds = active;
      unawaited(
        _reminders.cancelMissingMedication(store.uid, active).catchError((
          Object _,
        ) {
          if (identical(_lastActiveMedicationIds, active)) {
            _lastActiveMedicationIds = null;
          }
        }),
      );
    }
  }

  void _dispatchReminderActions() {
    if (_closed || _dispatching != null) return;
    _dispatching = Future<void>.microtask(
      _receiveReminderActions,
    ).whenComplete(() => _dispatching = null);
  }

  Future<void> _receiveReminderActions() async {
    await _ready;
    _openBirthdayFromNotification();
    while (!_closed) {
      final action = _reminders.takeAction(
        store.uid,
        medicationReady:
            !store.busy &&
            !store.offline &&
            (store.medicationSnapshotComplete || store.hasMore('medications')),
      );
      if (action == null) return;
      final task = store.records
          .where((row) => row['id'] == action.recordId)
          .firstOrNull;
      if (action.medication &&
          task == null &&
          store.medicationSnapshotComplete) {
        continue;
      }
      if (task != null &&
          (task['type'] != 'reminder' ||
              (action.medication && task['reminderKind'] != 'medication') ||
              (task['reminderKind'] == 'medication' &&
                  task['notifyEnabled'] == false) ||
              task['taskStatus'] != null ||
              task['pending'] == true ||
              DateTime.tryParse(
                    task['dueAt']?.toString() ?? '',
                  )?.isAtSameMomentAs(action.dueAt) !=
                  true)) {
        continue;
      }
      if (_queue.any((row) => row['requestId'] == action.requestId)) continue;
      try {
        await _send('reminder.occurrence', {
          'requestId': action.requestId,
          'source': 'notification',
          'id': action.recordId,
          'dueAt': action.dueAt.toIso8601String(),
          'status': action.status,
          if (action.status == 'snoozed') 'snoozeMinutes': 30,
        }, const {});
      } on PsigException catch (error) {
        if (const {
          'not-found',
          'failed-precondition',
          'already-exists',
        }.contains(error.code)) {
          continue;
        }
        syncError = error.message;
        _emit();
      } catch (_) {
        syncError = '알림에서 돌봄 일정을 변경하지 못했어요.';
        _emit();
      }
    }
  }

  bool _network(Object error) =>
      error is PsigException &&
      const {
        'unavailable',
        'deadline-exceeded',
        'network-request-failed',
      }.contains(error.code);

  Future<void> _sync() => _flushing ??= Future<void>.microtask(
    _drain,
  ).whenComplete(() => _flushing = null);

  Future<void> _drain() async {
    while (!_closed && _queue.isNotEmpty) {
      final command = _queue.first;
      final request = command['requestId'] as String;
      try {
        final result = await store.action(
          command['action'] as String,
          command['input'] as PsigJson,
        );
        if (_closed) return;
        if (_waiting.contains(request)) _results[request] = result;
        _reschedule(result);
        syncError = null;
      } catch (error) {
        if (_closed) return;
        if (_network(error)) return;
        syncError = error is PsigException
            ? error.message
            : '돌봄 기록을 동기화하지 못했어요.';
        if (_waiting.contains(request)) _errors[request] = error;
      }
      _queue.remove(command);
      try {
        await _persist();
      } catch (_) {
        // The last durable copy uses the same request ID and is safe to replay.
        return;
      }
      _emit();
    }
  }

  void _reschedule(PsigJson result) {
    final record = result['record'];
    final reminders = [
      ..._items(result['items']),
      if (record is PsigJson) record,
    ].where((row) => row['type'] == 'reminder');
    for (final row in reminders) {
      final taskId = row['id'];
      if (taskId is! String) continue;
      final change = row['taskStatus'] == null
          ? _reminders.schedule(store.uid, row)
          : _reminders.cancel(store.uid, taskId);
      unawaited(change.catchError((Object _) {}));
    }
  }

  Future<PsigJson> _send(
    String action,
    PsigJson input,
    PsigJson optimistic, {
    bool clearReview = false,
  }) async {
    await _ready;
    if (store.preview) {
      final result = await _demoAction(action, input, optimistic);
      if (clearReview) {
        _reviewDrafts = [];
        _batchId = null;
      }
      _emit();
      return result;
    }
    final request = input['requestId'] as String? ?? psigId();
    final command = <String, dynamic>{
      'requestId': request,
      'action': action,
      'input': input,
      'optimistic': optimistic,
    };
    final existing = _queue.any((row) => row['requestId'] == request);
    final oldReview = _reviewDrafts;
    final oldBatch = _batchId;
    if (!existing) _queue.add(command);
    if (clearReview) {
      _reviewDrafts = [];
      _batchId = null;
    }
    try {
      await _persist();
    } catch (_) {
      if (!existing) _queue.remove(command);
      if (clearReview) {
        _reviewDrafts = oldReview;
        _batchId = oldBatch;
      }
      throw const PsigException('돌봄 기록을 이 기기에 저장할 수 없어요.');
    }
    _emit();
    if (store.offline) {
      _reschedule(optimistic);
      return _pendingResult(optimistic);
    }
    _waiting.add(request);
    try {
      await _sync();
    } finally {
      _waiting.remove(request);
    }
    if (_errors.remove(request) case final error?) {
      if (clearReview) {
        _reviewDrafts = oldReview;
        _batchId = oldBatch;
        await _persist();
        _emit();
      }
      throw error;
    }
    final result = _results.remove(request);
    if (result != null) return result;
    _reschedule(optimistic);
    return _pendingResult(optimistic);
  }

  PsigJson _pendingResult(PsigJson optimistic) => {
    ...optimistic,
    if (optimistic['items'] case final List value)
      'items': [
        for (final item in _items(value)) {...item, 'pending': true},
      ],
    'pending': true,
  };

  Future<PsigJson> _demoAction(
    String action,
    PsigJson input,
    PsigJson optimistic,
  ) async {
    switch (action) {
      case 'record.saveBatch':
        return {
          'items': [
            for (final row in _items(input['items']))
              await store.action('record.save', row),
          ],
        };
      case 'reminder.occurrence':
        final row = optimistic['record'] as PsigJson;
        await store.action('record.save', row);
        return optimistic;
      case 'reminder.undo':
        await store.action('record.save', optimistic['record'] as PsigJson);
        return optimistic;
      default:
        throw const PsigException('체험할 돌봄 기능을 찾을 수 없어요.');
    }
  }

  Future<void> setWaterDefault(num value) async {
    await _ready;
    if (!value.isFinite || value <= 0 || value > 10_000) {
      throw const PsigException('물 섭취량을 확인해 주세요.');
    }
    _waterDefaults[_pet()] = value;
    await _persist();
    _emit();
  }

  Future<PsigJson> quickRecord(
    String type, {
    required String note,
    num? value,
  }) {
    if (!const {'food', 'water', 'stool', 'note', 'activity'}.contains(type)) {
      throw const PsigException('기록 종류를 확인해 주세요.');
    }
    return store.action('record.save', {
      'id': psigId(),
      'petId': _pet(),
      'type': type,
      'at': _now(),
      'note': note.trim(),
      if (type == 'water') 'value': value ?? waterDefault else 'value': ?value,
    });
  }

  Future<void> undoRecord(PsigJson record) async {
    if (record['id'] case final String recordId) {
      await store.action('record.delete', {'id': recordId});
    }
  }

  Future<void> startWalk() async {
    await _ready;
    if (_walk != null) throw const PsigException('이미 산책 시간이 기록 중이에요.');
    final walk = {'id': psigId(), 'petId': _pet(), 'startedAt': _now()};
    _walk = walk;
    try {
      await _persist();
    } catch (_) {
      _walk = null;
      rethrow;
    }
    _emit();
  }

  Future<PsigJson> endWalk({String note = ''}) =>
      _endingWalk ??= _endWalk(note).whenComplete(() => _endingWalk = null);

  Future<PsigJson> _endWalk(String note) async {
    await _ready;
    final walk = _walk;
    if (walk == null) throw const PsigException('진행 중인 산책이 없어요.');
    final content = note.trim();
    if (content.length > 2200) {
      throw const PsigException('산책 메모를 2,200자 이내로 입력해 주세요.');
    }
    if (walk['finishedAt'] == null) {
      _walk = {
        ...walk,
        'finishedAt': _now(),
        'note': content.isEmpty ? '산책' : content,
      };
      await _persist();
    }
    final duration = (walkElapsed.inSeconds / 60).ceil().clamp(1, 1440);
    final saved = await store.action('record.save', {
      'id': walk['id'],
      'requestId': walk['id'],
      'petId': walk['petId'],
      'type': 'walk',
      'at': walk['startedAt'],
      'note': _walk?['note'] ?? '산책',
      'value': duration,
    });
    if (_walk?['id'] == walk['id']) {
      _walk = null;
      await _persist();
      _emit();
    }
    return saved;
  }

  Future<void> cancelWalk() async {
    await _ready;
    if (_endingWalk != null) return;
    _walk = null;
    await _persist();
    _emit();
  }

  Future<PsigJson> setTask(
    PsigJson task,
    String status, {
    int? snoozeMinutes,
  }) async {
    await _ready;
    if (!const {'done', 'skipped', 'snoozed'}.contains(status) ||
        task['dueAt'] is! String) {
      throw const PsigException('돌봄 일정을 확인해 주세요.');
    }
    if (status == 'snoozed' && snoozeMinutes != null && snoozeMinutes != 30) {
      throw const PsigException('돌봄 일정은 30분 미룰 수 있어요.');
    }
    if (task['pending'] == true) {
      throw const PsigException('이 일정의 이전 변경을 동기화하고 다시 시도해 주세요.');
    }
    final request = psigId();
    final dueAt = _due(task).toUtc().toIso8601String();
    final next = _nextTask(task, status);
    final receipt = <String, dynamic>{'record': next, 'undoToken': request};
    final result = await _send('reminder.occurrence', {
      'requestId': request,
      'id': task['id'],
      'dueAt': dueAt,
      'status': status,
      if (status == 'snoozed') 'snoozeMinutes': snoozeMinutes ?? 30,
    }, receipt);
    if (store.preview) _demoUndo[request] = task;
    return {...result, 'previous': task};
  }

  PsigJson _nextTask(PsigJson task, String status) {
    final now = _clock();
    final due = _due(task);
    final anchor =
        DateTime.tryParse(task['repeatAnchorAt']?.toString() ?? '') ?? due;
    final repeat = task['repeat'] as PsigJson?;
    final next = <String, dynamic>{
      ...task,
      'taskStatus': null,
      'taskResolvedAt': null,
      'repeatAnchorAt': null,
      'lastOccurrence': {
        'dueAt': due.toUtc().toIso8601String(),
        'status': status,
        'resolvedAt': _now(),
      },
    };
    if (status == 'snoozed') {
      next['dueAt'] = (due.isAfter(now) ? due : now)
          .add(const Duration(minutes: 30))
          .toUtc()
          .toIso8601String();
      if (repeat != null) {
        next['repeatAnchorAt'] = anchor.toUtc().toIso8601String();
      }
    } else if (repeat != null) {
      final interval = Duration(days: repeat['unit'] == 'week' ? 7 : 1);
      final elapsed = now.difference(anchor).inMilliseconds;
      final turns = (elapsed / interval.inMilliseconds).floor() + 1;
      next['dueAt'] = anchor
          .add(interval * (turns < 1 ? 1 : turns))
          .toUtc()
          .toIso8601String();
    } else {
      next['taskStatus'] = status;
      next['taskResolvedAt'] = _now();
    }
    return next;
  }

  Future<void> undoTask(PsigJson receipt) async {
    final token = receipt['undoToken'];
    if (token is! String) return;
    final before = store.preview
        ? _demoUndo.remove(token)
        : receipt['previous'];
    if (before is! PsigJson) throw const PsigException('실행 취소할 일정을 찾지 못했어요.');
    await _send(
      'reminder.undo',
      {'undoToken': token},
      {
        'record': {
          'taskStatus': null,
          'taskResolvedAt': null,
          'repeatAnchorAt': null,
          'lastOccurrence': null,
          ...before,
        },
      },
    );
  }

  Future<List<PsigJson>> interpret(String input) async {
    await _ready;
    final text = input.trim();
    if (text.isEmpty || text.length > 1600) {
      throw const PsigException('돌봄 내용을 1~1,600자로 입력해 주세요.');
    }
    final pet = _pet();
    final response = store.preview
        ? _sampleDrafts(text, pet)
        : await store.action('care.interpret', {
            'petId': pet,
            'text': text,
            'timeZoneOffsetMinutes': _clock().timeZoneOffset.inMinutes,
          });
    interpretationSummary = response['summary'] as String?;
    _batchId = psigId();
    _reviewDrafts = _items(
      response['items'],
    ).map((row) => {'id': psigId(), ...row, 'petId': pet}).toList();
    await _persist();
    _emit();
    return reviewDrafts;
  }

  PsigJson _sampleDrafts(String input, String pet) {
    final items = <PsigJson>[];
    void add(String type, String note, {num? amount}) {
      items.add({
        'type': type,
        'note': note,
        'at': _now(),
        'petId': pet,
        'value': ?amount,
      });
    }

    final separators = RegExp(r'[+\n;]|,\s+|그리고|했으며|했고|하고|마셨으며|마셨고|먹었으며|먹었고');
    for (final entry in input.split(separators)) {
      final note = entry.trim();
      if (note.isEmpty) continue;
      final walk = RegExp(r'산책.*?(\d+(?:\.\d+)?)\s*분').firstMatch(note);
      final water = RegExp(
        r'(?:물|음수).*?(\d+(?:\.\d+)?)\s*(?:m[Ll]|ml|밀리리터)',
      ).firstMatch(note);
      if (walk != null) {
        add('walk', note, amount: num.parse(walk.group(1)!));
      } else if (water != null) {
        add('water', note, amount: num.parse(water.group(1)!));
      } else if (note.contains('식사') ||
          note.contains('사료') ||
          note.contains('밥')) {
        add('food', note);
      } else if (note.contains('배변') || note.contains('대변')) {
        add('stool', note);
      } else {
        add('note', note);
      }
    }
    return {
      'items': items.take(12).toList(),
      'summary': '입력한 돌봄 내용으로 예시 초안을 만들었어요.',
    };
  }

  Future<void> keepDrafts(List<PsigJson> drafts) async {
    await _ready;
    final pet = _pet();
    _reviewDrafts = [
      for (final row in drafts)
        {'id': row['id'] ?? psigId(), ...row, 'petId': pet},
    ];
    _batchId ??= psigId();
    await _persist();
    _emit();
  }

  Future<List<PsigJson>> saveDrafts(List<PsigJson> drafts) async {
    await _ready;
    final pet = _pet();
    if (drafts.isEmpty ||
        drafts.length > 12 ||
        drafts.any((row) => row['petId'] != null && row['petId'] != pet)) {
      throw const PsigException('현재 반려동물의 저장할 초안을 확인해 주세요.');
    }
    final items = [
      for (final row in drafts)
        {
          ...row,
          'id': row['id'] ?? psigId(),
          'petId': pet,
          'at':
              DateTime.tryParse(
                row['at']?.toString() ?? '',
              )?.toUtc().toIso8601String() ??
              _now(),
          if (DateTime.tryParse(row['dueAt']?.toString() ?? '')
              case final date?)
            'dueAt': date.toUtc().toIso8601String(),
        },
    ];
    final result = await _send(
      'record.saveBatch',
      {'requestId': _batchId ??= psigId(), 'items': items},
      {'items': items},
      clearReview: true,
    );
    return _items(result['items']);
  }

  Future<void> startListening(ValueChanged<String> onTranscript) async {
    if (store.preview) {
      onTranscript('식사 반 + 산책 20분');
      return;
    }
    if (!speechAvailable || listening) return;
    try {
      _speechReady =
          _speechReady ||
          await _speech.initialize(
            onStatus: (status) {
              listening = status == SpeechToText.listeningStatus;
              _emit();
            },
            onError: (_) {
              listening = false;
              _emit();
            },
            options: [SpeechToText.androidNoBluetooth],
          );
      if (!_speechReady) {
        throw const PsigException('음성 입력을 사용할 수 없어요. 마이크 권한을 확인해 주세요.');
      }
      if (_closed) return;
      await _speech.listen(
        onResult: (result) {
          if (!_closed) onTranscript(result.recognizedWords);
        },
        listenOptions: SpeechListenOptions(
          localeId: 'ko-KR',
          listenFor: const Duration(seconds: 30),
          onDevice: true,
          listenMode: ListenMode.dictation,
          cancelOnError: true,
        ),
      );
      listening = _speech.isListening;
      _emit();
    } catch (error) {
      if (error is PsigException) rethrow;
      throw const PsigException('기기의 음성 입력을 사용할 수 없어요. 글로 입력해 주세요.');
    }
  }

  Future<void> stopListening() async {
    if (_speechReady) await _speech.stop();
    listening = false;
    _emit();
  }
}
