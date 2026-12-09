import 'dart:convert';

import 'package:catdog/psig_daily_care.dart';
import 'package:catdog/psig_device.dart';
import 'package:catdog/psig_store.dart';
import 'package:flutter_test/flutter_test.dart';

class _Device extends PsigDeviceData {
  PsigJson state = {};

  @override
  Future<PsigJson> readCareState(String uid) async =>
      jsonDecode(jsonEncode(state)) as PsigJson;

  @override
  Future<void> writeCareState(String uid, PsigJson value) async {
    state = jsonDecode(jsonEncode(value)) as PsigJson;
  }
}

class _Store extends PsigStore {
  _Store() : super.demo();

  @override
  bool get preview => false;

  final submitted = <PsigJson>[];
  bool dropWalkResponse = false;

  void connect() {
    offline = false;
    notifyListeners();
  }

  @override
  Future<PsigJson> action(String name, [PsigJson input = const {}]) async {
    if (name == 'record.saveBatch') {
      submitted.add(input);
      final items = (input['items'] as List).cast<PsigJson>();
      return {
        'items': [
          for (final row in items) await super.action('record.save', row),
        ],
      };
    }
    final result = await super.action(name, input);
    if (name == 'record.save' && input['type'] == 'walk' && dropWalkResponse) {
      dropWalkResponse = false;
      throw const PsigException('연결 오류', code: 'unavailable');
    }
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'compound text becomes separate editable drafts before confirmation',
    () async {
      final store = PsigStore.demo();
      final care = PsigDailyCare(store);
      addTearDown(care.dispose);
      addTearDown(store.dispose);

      final original = store.records.length;
      final drafts = await care.interpret('식사 반 + 산책 20분');
      expect(drafts.map((row) => row['type']), ['food', 'walk']);
      expect(drafts.last['value'], 20);
      expect(store.records, hasLength(original));
      final saved = await care.saveDrafts([drafts.first]);
      expect(saved.single['type'], 'food');
      expect(store.records, hasLength(original + 1));
      expect(care.reviewDrafts, isEmpty);
      final connected = await care.interpret('산책 20분 했고 물 100 mL 마셨어요.');
      expect(connected.map((row) => row['type']), ['walk', 'water']);
      expect(connected.last['value'], 100);
    },
  );

  test(
    'water amount is per pet, and quick undo removes the original log',
    () async {
      final store = _Store();
      final device = _Device();
      final care = PsigDailyCare(store, device: device);
      addTearDown(care.dispose);
      addTearDown(store.dispose);

      expect(care.waterDefault, 100);
      await care.setWaterDefault(180);
      final record = await care.quickRecord('water', note: '물');
      expect(record['value'], 180);
      store.selectPet('gureum');
      expect(care.waterDefault, 100);
      await care.undoRecord(record);
      expect(store.records.any((row) => row['id'] == record['id']), isFalse);
      expect(device.state['waterDefaults'], {'mocha': 180});
    },
  );

  test(
    'walk keeps the original pet and frozen finish time across restart and retry',
    () async {
      final store = _Store();
      final device = _Device();
      var clock = DateTime.utc(2026, 12, 9, 7);
      var care = PsigDailyCare(store, device: device, clock: () => clock);
      await care.startWalk();
      care.dispose();
      store.selectPet('gureum');
      clock = clock.add(const Duration(minutes: 20));
      care = PsigDailyCare(store, device: device, clock: () => clock);
      store.dropWalkResponse = true;
      await expectLater(care.endWalk(), throwsA(isA<PsigException>()));
      care.dispose();
      clock = clock.add(const Duration(hours: 10));
      care = PsigDailyCare(store, device: device, clock: () => clock);
      final saved = await care.endWalk();
      expect(saved['petId'], 'mocha');
      expect(saved['value'], 20);
      expect(care.walkStartedAt, isNull);
      expect(
        store.records.where((row) => row['id'] == saved['id']),
        hasLength(1),
      );
      care.dispose();
      store.dispose();
    },
  );

  test(
    'offline confirmed batch persists and drains with the same request ID',
    () async {
      final store = _Store()..offline = true;
      final device = _Device();
      var care = PsigDailyCare(store, device: device);
      final rows = [
        {
          'petId': 'mocha',
          'type': 'food',
          'note': '식사 반',
          'at': '2026-12-09T00:00:00Z',
        },
      ];
      await care.keepDrafts(rows);
      final pending = await care.saveDrafts(care.reviewDrafts);
      expect(pending.single['pending'], true);
      expect(care.pendingCareRecords, hasLength(1));
      expect(store.submitted, isEmpty);
      final queued = (device.state['queue'] as List).single as PsigJson;
      care.dispose();
      care = PsigDailyCare(store, device: device);
      await Future<void>.delayed(Duration.zero);
      store.connect();
      await Future<void>.delayed(Duration.zero);
      expect(store.submitted.single['requestId'], queued['requestId']);
      expect(care.pendingCount, 0);
      expect(device.state['queue'], isEmpty);
      care.dispose();
      store.dispose();
    },
  );

  test(
    'weekly reminder stays anchored after snooze, completion, and undo',
    () async {
      final store = PsigStore.demo();
      final care = PsigDailyCare(
        store,
        clock: () => DateTime.utc(2026, 12, 9, 7),
      );
      addTearDown(care.dispose);
      addTearDown(store.dispose);
      final original = await store.action('record.save', {
        'petId': 'mocha',
        'type': 'reminder',
        'note': '배변 용품 준비',
        'at': '2026-12-09T07:00:00.000Z',
        'dueAt': '2026-12-09T07:15:00.000Z',
        'repeat': {'unit': 'week', 'interval': 1},
      });
      final snoozed = await care.setTask(
        original,
        'snoozed',
        snoozeMinutes: 30,
      );
      final reminder = snoozed['record'] as PsigJson;
      expect(reminder['dueAt'], '2026-12-09T07:45:00.000Z');
      final complete = await care.setTask(reminder, 'done');
      expect(
        (complete['record'] as PsigJson)['dueAt'],
        '2026-12-16T07:15:00.000Z',
      );
      await care.undoTask(complete);
      expect(
        care.tasks.singleWhere((row) => row['id'] == original['id'])['dueAt'],
        reminder['dueAt'],
      );
    },
  );
}
