import 'dart:math';

import 'psig_pass_demo.dart';
import 'psig_birthday_demo.dart';
import 'psig_shared_demo.dart';

typedef PsigJson = Map<String, dynamic>;

const psigProductIds = {
  'psig_plus_monthly',
  'psig_walk_case',
  'psig_behavior_case',
  'psig_vet_case',
  'psig_care_pass_14d',
};

const psigUrgentFlags = {
  'breathing_difficulty',
  'collapse',
  'seizure',
  'uncontrolled_bleeding',
  'poisoning',
};

final _random = Random.secure();

String psigId() => List.generate(
  16,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();

class PsigException implements Exception {
  const PsigException(this.message, {this.code = ''});

  final String message;
  final String code;

  @override
  String toString() => message;
}

class PsigDemo {
  PsigDemo() {
    final now = DateTime.now();
    final upcoming = DateTime(now.year, now.month, now.day + 3);
    pets.first['birthday'] = DateTime(
      upcoming.year - 4,
      upcoming.month,
      upcoming.day,
    ).toIso8601String().split('T').first;
    for (final pet in pets) {
      pet['birthdayReminderEnabled'] = false;
    }
    for (final (id, type, note, value, days) in [
      ('r1', 'activity', '산책할 때 왼쪽 뒷발을 자주 들었어요.', null, 0),
      ('r2', 'food', '평소만큼 먹었어요.', null, 1),
      ('r3', 'weight', '아침 식사 전에 쟀어요.', 8.2, 1),
      ('r4', 'weight', '지난주에 측정했어요.', 8.3, 5),
      ('r7', 'water', '아침부터 마신 물을 합산했어요.', 230, 0),
      ('r8', 'stool', '평소와 비슷해요', null, 0),
      ('r9', 'walk', '집 근처를 산책했어요.', 24, 0),
    ]) {
      records.add({
        'id': id,
        'petId': 'mocha',
        'type': type,
        'note': note,
        'value': ?value,
        'at': now.subtract(Duration(days: days)).toIso8601String(),
      });
    }
    records.add({
      'id': 'r5',
      'petId': 'mocha',
      'type': 'reminder',
      'note': '예방접종 일정',
      'at': now.toIso8601String(),
      'dueAt': now.add(const Duration(days: 7)).toIso8601String(),
    });
    records.add({
      'id': 'r10',
      'petId': 'mocha',
      'type': 'reminder',
      'note': '저녁 사료 주기',
      'at': now.toIso8601String(),
      'dueAt': DateTime(now.year, now.month, now.day, 19).toIso8601String(),
      'repeat': {'unit': 'day'},
    });
    records.add({
      'id': 'r6',
      'petId': 'gureum',
      'type': 'activity',
      'note': '낮에 창가에서 쉬었어요.',
      'at': now.toIso8601String(),
    });
  }

  final _shared = PsigSharedDemo();
  final _passes = PsigPassDemo();
  final _birthdays = PsigBirthdayDemo();
  bool isVet = false;
  final pets = <PsigJson>[
    {'id': 'mocha', 'name': '모카', 'species': 'dog', 'breed': '푸들'},
    {'id': 'gureum', 'name': '구름', 'species': 'cat', 'breed': '코리안 쇼트헤어'},
  ];
  final records = <PsigJson>[];
  final reports = <PsigJson>[];
  final consultations = <PsigJson>[];
  final vets = <PsigJson>[
    {
      'id': 'demo-vet',
      'name': '김하늘 수의사 (예시)',
      'clinic': 'PSIG 예시 동물병원',
      'available': true,
      'expectedHours': 24,
    },
  ];
  final entitlements = <String, dynamic>{
    'subscription': false,
    'textChecks': 1,
    'walkCredits': 0,
    'behaviorCredits': 0,
    'vetCredits': 0,
    'carePassCredits': 0,
  };

  PsigJson snapshot() => {
    'pets': List<PsigJson>.of(pets),
    'records': List<PsigJson>.of(records),
    'reports': List<PsigJson>.of(reports),
    'consultations': [
      for (final item in consultations) {...item, 'mine': !isVet},
    ],
    'vets': List<PsigJson>.of(vets),
    'entitlements': Map<String, dynamic>.of(entitlements),
    'isVet': isVet,
    'adviceEnabled': true,
  };

  void buy(String productId) {
    if (productId == 'psig_plus_monthly') {
      if (entitlements['subscription'] != true) {
        entitlements['subscription'] = true;
        entitlements['textChecks'] = (entitlements['textChecks'] as int) + 10;
      }
      return;
    }
    final key = switch (productId) {
      'psig_walk_case' => 'walkCredits',
      'psig_behavior_case' => 'behaviorCredits',
      'psig_vet_case' => 'vetCredits',
      'psig_care_pass_14d' => 'carePassCredits',
      _ => throw const PsigException('상품을 확인해 주세요.'),
    };
    entitlements[key] = (entitlements[key] as int) + 1;
  }

  bool _urgent(PsigJson data) =>
      (data['urgentFlags'] as List?)?.any(psigUrgentFlags.contains) ?? false;

  void _take(String credit) {
    final balance = entitlements[credit] as int;
    if (balance < 1) {
      throw const PsigException(
        '사용할 수 있는 이용권이 없습니다.',
        code: 'insufficient-credits',
      );
    }
    entitlements[credit] = balance - 1;
  }

  PsigJson _save(List<PsigJson> list, PsigJson item) {
    final index = list.indexWhere((row) => row['id'] == item['id']);
    if (index == -1) {
      list.insert(0, item);
    } else {
      list[index] = {...list[index], ...item};
    }
    return item;
  }

  PsigJson doAction(String action, PsigJson data) {
    if (action.startsWith('birthday.')) return _birthdays.action(action, data);
    final now = DateTime.now();
    final at = now.toIso8601String();
    final id = data['id']?.toString() ?? psigId();
    if (action.startsWith('shared.')) {
      return _shared.action(action, data, pets, records);
    }
    if (action.startsWith('carePass.')) {
      return _passes.action(
        action,
        data,
        isVet: isVet,
        pets: pets,
        vets: vets,
        records: records,
        entitlements: entitlements,
      );
    }
    switch (action) {
      case 'pet.save':
        final prior = pets.where((item) => item['id'] == id).firstOrNull;
        final birthday = data.containsKey('birthday')
            ? data['birthday']
            : prior?['birthday'];
        final enabled =
            data['birthdayReminderEnabled'] ??
            prior?['birthdayReminderEnabled'] ??
            false;
        if (enabled is! bool) throw const PsigException('생일 알림 설정을 확인해 주세요.');
        return _save(pets, {
          ...data,
          'id': id,
          'species': data['species'] == 'cat' ? 'cat' : 'dog',
          'birthday': birthday,
          'birthdayReminderEnabled': birthday != null && enabled,
        });
      case 'record.save':
        final previous = records.where((row) => row['id'] == id).firstOrNull;
        final row = <String, dynamic>{
          'value': null,
          'dueAt': null,
          ...data,
          'id': id,
          'at': data['at'] ?? at,
        };
        if (previous?['reminderKind'] == 'medication' ||
            data['reminderKind'] == 'medication') {
          final due = DateTime.tryParse('${data['dueAt'] ?? ''}');
          if (data['type'] != 'reminder' ||
              due == null ||
              '${data['note'] ?? ''}'.trim().isEmpty) {
            throw const PsigException('복약 이름과 예정 시각을 입력해 주세요.');
          }
          row['reminderKind'] = 'medication';
          row['notifyEnabled'] =
              data['notifyEnabled'] ?? previous?['notifyEnabled'] ?? true;
          // The demo's occurrence and undo actions also save records. Only
          // user-initiated edits carry the schedule they originally opened.
          if (data['expectedDueAt'] != null) {
            final before = DateTime.tryParse('${previous?['dueAt'] ?? ''}');
            final expected = DateTime.tryParse('${data['expectedDueAt']}');
            if (before == null ||
                expected == null ||
                !expected.isAtSameMomentAs(before)) {
              throw const PsigException('복약 일정이 변경되었습니다. 새로고침한 뒤 다시 확인해 주세요.');
            }
            final same =
                before.isAtSameMomentAs(due) &&
                data['repeat']?['unit'] == previous?['repeat']?['unit'];
            row['repeat'] = data['repeat'];
            row['lastOccurrence'] = previous?['lastOccurrence'];
            for (final key in [
              'taskStatus',
              'taskResolvedAt',
              'repeatAnchorAt',
              'careRevision',
            ]) {
              row[key] = same ? (previous?[key]) : null;
            }
            row.remove('expectedDueAt');
          }
        }
        return _save(records, row);
      case 'record.delete':
        records.removeWhere((row) => row['id'] == id);
        return {'id': id};
      case 'analysis.create':
        final kind = data['kind'] ?? 'text';
        final item = <String, dynamic>{
          'id': data['requestId'] ?? id,
          'petId': data['petId'],
          'kind': kind,
          'at': at,
        };
        if (_urgent(data)) {
          return {
            ...item,
            'status': 'urgent',
            'observations': <String>[],
            'followUp': <String>[],
            'nextAction': '지금 동물병원에 전화하고 이동 방법을 확인하세요.',
          };
        }
        final previous = reports
            .where((row) => row['id'] == item['id'])
            .firstOrNull;
        if (previous != null) return previous;
        _take(switch (kind) {
          'walk' => 'walkCredits',
          'behavior' => 'behaviorCredits',
          _ => 'textChecks',
        });
        return _save(reports, {
          ...item,
          'status': 'ready',
          'observations': [
            if (kind == 'text')
              '예시 문진에서 평소와 다른 반려동물의 움직임이 기록되었어요.'
            else
              '예시 영상에서 걸음의 간격이 달라 보이는 구간이 있어요.',
          ],
          'followUp': ['변화가 시작된 시각이나 반복되는 행동을 기록해 두세요.'],
          'nextAction': '관찰 내용을 수의사에게 공유하거나 병원에 문의할 수 있어요.',
        });
      case 'hospital.search':
        return {
          'items': [
            {
              'id': 'demo-clinic',
              'name': 'PSIG 예시 동물병원',
              'address': '예시 병원 정보',
              'lat': 37.5665,
              'lng': 126.978,
              'demo': true,
              'checkedAt': at,
            },
          ],
        };
      case 'advice.create':
        if (_urgent(data)) {
          throw const PsigException('지금 가까운 동물병원에 전화해 주세요.', code: 'urgent');
        }
        final caseId = data['requestId']?.toString() ?? id;
        final past = consultations
            .where((row) => row['id'] == caseId)
            .firstOrNull;
        if (past != null) return past;
        _take('vetCredits');
        final selectedIds = (data['recordIds'] as List?) ?? const [];
        final chosen = data['petId'];
        return _save(consultations, {
          'id': caseId,
          'petId': chosen,
          'question': data['question'],
          'vetId': 'demo-vet',
          'mine': true,
          'vetName': vets.first['name'],
          'status': 'requested',
          'createdAt': at,
          'expectedAt': now.add(const Duration(hours: 24)).toIso8601String(),
          'sharedRecords': records
              .where(
                (row) =>
                    row['petId'] == chosen && selectedIds.contains(row['id']),
              )
              .toList(),
          'report': reports
              .where(
                (row) =>
                    row['petId'] == chosen && row['id'] == data['reportId'],
              )
              .firstOrNull,
        });
      case 'advice.cancel':
      case 'advice.reply':
      case 'advice.askInfo':
      case 'advice.provideInfo':
        final item = consultations.where((row) => row['id'] == id).firstOrNull;
        if (item == null ||
            ['cancelled', 'answered', 'expired'].contains(item['status'])) {
          throw const PsigException('요청을 다시 확인해 주세요.');
        }
        final next = {...item};
        switch (action) {
          case 'advice.cancel':
            next['status'] = 'cancelled';
            entitlements['vetCredits'] =
                (entitlements['vetCredits'] as int) + 1;
          case 'advice.reply':
            next['status'] = 'answered';
            next['answer'] = data['answer'];
            next['answeredAt'] = at;
          case 'advice.askInfo':
            next['status'] = 'awaiting_info';
            next['infoQuestion'] = data['question'];
          case 'advice.provideInfo':
            next['status'] = 'requested';
            next['information'] = data['information'];
        }
        return _save(consultations, next);
      default:
        throw const PsigException('이 작업을 체험판에서 실행할 수 없습니다.');
    }
  }
}
