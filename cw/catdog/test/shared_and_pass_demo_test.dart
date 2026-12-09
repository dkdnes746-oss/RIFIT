import 'package:catdog/psig_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'owner, family and staff see only their role and a stay stops accepting records after checkout',
    () async {
      final store = PsigStore.demo();
      addTearDown(store.dispose);
      Future<PsigJson> call(String verb, [PsigJson data = const {}]) =>
          store.action('shared.$verb', data);
      final now = DateTime.now();
      final requested = await call('requestStay', {
        'hotelId': 'demo-hotel',
        'petId': 'mocha',
        'startsAt': now.subtract(const Duration(minutes: 1)).toIso8601String(),
        'endsAt': now.add(const Duration(days: 1)).toIso8601String(),
        'consent': true,
        'familyView': false,
        'types': ['food'],
      });
      final stay = requested['session']['id'];
      await call('demoRole', {'role': 'staff'});
      await expectLater(
        call('addEntry', {'id': stay, 'type': 'food'}),
        throwsA(isA<PsigException>()),
      );
      await call('demoRole', {'role': 'manager'});
      await call('assign', {'id': stay, 'staffId': 'demo-staff'});
      await call('demoRole', {'role': 'staff'});
      const sameRequest = 'same-entry';
      final entry = {
        'id': stay,
        'type': 'food',
        'note': '간식 없이 사료를 잘 먹었어요.',
        'requestId': sameRequest,
      };
      await call('addEntry', entry);
      await call('addEntry', entry);
      await call('demoRole', {'role': 'family'});
      await call('accept', {'id': 'demo-family'});
      await call('addEntry', {
        'id': 'demo-family',
        'type': 'water',
        'value': 100,
      });
      final meal = store.records.firstWhere((row) => row['id'] == 'r10');
      final dueAt = meal['dueAt'];
      final task = {
        'id': 'demo-family',
        'recordId': 'r10',
        'dueAt': dueAt,
        'requestId': 'family-dinner-once',
      };
      await call('completeTask', task);
      final nextDue = meal['dueAt'];
      await call('completeTask', task);
      expect(meal['dueAt'], nextDue);
      expect(nextDue, isNot(dueAt));
      expect(meal['lastOccurrence']['actorName'], '가족 보호자');
      await expectLater(
        call('entries', {'id': stay}),
        throwsA(isA<PsigException>()),
      );
      await call('demoRole', {'role': 'owner'});
      expect((await call('entries', {'id': stay}))['entries'], hasLength(1));
      expect(
        store.records.any(
          (row) => row['petId'] == 'mocha' && row['actorName'] == '가족 보호자',
        ),
        isTrue,
      );
      await call('close', {'id': stay});
      expect((await call('entries', {'id': stay}))['entries'], hasLength(1));
      await call('demoRole', {'role': 'staff'});
      await expectLater(
        call('entries', {'id': stay}),
        throwsA(isA<PsigException>()),
      );
    },
  );

  test(
    'example pass debits one case and releases the report only after both reviews',
    () async {
      final store = PsigStore.demo();
      addTearDown(store.dispose);
      Future<PsigJson> call(String verb, [PsigJson data = const {}]) =>
          store.action('carePass.$verb', data);
      await store.buy('psig_care_pass_14d');
      final input = {
        'petId': 'mocha',
        'vetId': 'demo-vet',
        'consent': true,
        'instructions': ['오늘 식욕을 살펴보세요.'],
        'requestId': 'start-once',
      };
      final id = (await call('start', input))['pass']['id'];
      expect((await call('start', input))['pass']['id'], id);
      expect((await call('list'))['credits'], 0);
      await call('checkIn', {'id': id, 'day': 1, 'value': 'same'});
      await expectLater(
        call('report', {'id': id}),
        throwsA(isA<PsigException>()),
      );
      for (final day in [7, 14]) {
        final stage = 'D$day';
        await call('demoDay', {'id': id, 'day': day});
        await call('share', {
          'id': id,
          'stage': stage,
          'consent': true,
          'recordIds': ['r1'],
        });
        store.setDemoRole(true);
        await call('review', {
          'id': id,
          'stage': stage,
          'summary': '선택된 건강 기록을 확인했습니다.',
        });
        store.setDemoRole(false);
      }
      expect(
        (await call('report', {'id': id}))['report']['status'],
        'completed',
      );
    },
  );
}
