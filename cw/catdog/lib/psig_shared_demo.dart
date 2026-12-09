import 'psig_demo.dart' show PsigException, PsigJson, psigId;

const _types = [
  'food',
  'water',
  'stool',
  'walk',
  'activity',
  'weight',
  'note',
  'reminder',
];

class PsigSharedDemo {
  PsigSharedDemo() {
    final now = DateTime.now();
    _sessions.addAll([
      {
        'id': 'demo-family',
        'kind': 'family',
        'petId': 'mocha',
        'petName': '모카',
        'status': 'pending',
        'role': 'caregiver',
        'phone': '01000000000',
        'types': _types,
      },
      {
        'id': 'demo-stay',
        'kind': 'hotel',
        'petId': 'mocha',
        'petName': '모카',
        'status': 'active',
        'hotelId': 'demo-hotel',
        'hotelName': '포근숲 반려동물 호텔',
        'staffId': 'demo-staff',
        'staffName': '한지우',
        'startsAt': now.subtract(const Duration(hours: 3)).toIso8601String(),
        'endsAt': now.add(const Duration(days: 2)).toIso8601String(),
        'instructions': '아침에 사료 반 컵, 산책은 저녁에 20분 부탁해요.',
        'familyView': true,
        'sharePhotos': true,
        'types': _types,
      },
    ]);
    _entries['demo-stay'] = [
      {
        'id': 'sample-water',
        'type': 'water',
        'value': 100,
        'note': '객실 입실 후 물을 마셨어요.',
        'at': now.subtract(const Duration(hours: 1)).toIso8601String(),
        'authorName': '한지우',
        'actorName': '한지우',
      },
    ];
  }

  String role = 'owner';
  final _sessions = <PsigJson>[];
  final _entries = <String, List<PsigJson>>{};
  final _photos = <String, String>{};
  final _requests = <String, PsigJson>{};

  static const _hotel = {
    'id': 'demo-hotel',
    'name': '포근숲 반려동물 호텔',
    'region': '서울 성동',
    'verified': true,
  };
  static const _staff = {
    'id': 'demo-staff',
    'uid': 'demo-staff',
    'name': '한지우',
    'role': 'staff',
  };

  bool _visible(PsigJson row) {
    if (role == 'owner') return true;
    if (row['status'] == 'revoked') return false;
    if (row['kind'] == 'family') return role == 'family';
    if (role == 'manager') return row['hotelId'] == _hotel['id'];
    if (role == 'staff') return row['staffId'] == _staff['id'];
    return role == 'family' &&
        row['familyView'] == true &&
        _sessions.any(
          (grant) =>
              grant['kind'] == 'family' &&
              grant['petId'] == row['petId'] &&
              grant['status'] == 'active',
        );
  }

  bool _inStay(PsigJson row) {
    final now = DateTime.now();
    final starts = DateTime.tryParse(row['startsAt']?.toString() ?? '');
    final ends = DateTime.tryParse(row['endsAt']?.toString() ?? '');
    return starts != null &&
        ends != null &&
        !now.isBefore(starts) &&
        now.isBefore(ends);
  }

  PsigJson _view(PsigJson row) {
    final hotel = row['kind'] == 'hotel';
    final active = row['status'] == 'active' && (!hotel || _inStay(row));
    final expired =
        hotel &&
        DateTime.tryParse('${row['endsAt']}')?.isBefore(DateTime.now()) == true;
    final viewerRole = role == 'family' && !hotel ? row['role'] : role;
    return {
      ...row,
      'role': viewerRole,
      if (!hotel) 'grantRole': row['role'],
      'status': expired && row['status'] != 'revoked'
          ? 'closed'
          : row['status'],
      'canRead': role == 'owner' || active,
      'canWrite':
          active &&
          (hotel
              ? role == 'staff' || (role == 'manager' && row['staffId'] != null)
              : role == 'owner' || viewerRole == 'caregiver'),
    };
  }

  PsigJson _snapshot() => {
    'demoRole': role,
    if (role == 'manager' || role == 'staff') 'hotelRole': role,
    'sessions': _sessions.where(_visible).map(_view).toList(),
    'hotels': [_hotel],
    'staff': [_staff],
    if (role == 'manager' || role == 'staff') 'hotelId': _hotel['id'],
  };

  Never _denied() => throw const PsigException('이 체험 역할에서는 이 동작을 할 수 없어요.');

  PsigJson action(
    String action,
    PsigJson data,
    List<PsigJson> pets,
    List<PsigJson> records,
  ) {
    if (action == 'shared.demoRole') {
      final next = data['role'];
      if (!['owner', 'family', 'manager', 'staff'].contains(next)) _denied();
      role = next as String;
      return _snapshot();
    }
    if (action == 'shared.snapshot') return _snapshot();
    final requestId = data['requestId'];
    final key = requestId is String ? '$role:$action:$requestId' : null;
    if (key != null && _requests.containsKey(key)) return _requests[key]!;
    PsigJson result;
    if (action == 'shared.invite' || action == 'shared.requestStay') {
      if (role != 'owner' || data['consent'] != true) _denied();
      final pet = pets.where((row) => row['id'] == data['petId']).firstOrNull;
      if (pet == null) _denied();
      final isHotel = action == 'shared.requestStay';
      if (isHotel) {
        final start = DateTime.tryParse('${data['startsAt']}');
        final end = DateTime.tryParse('${data['endsAt']}');
        if (start == null ||
            end == null ||
            !end.isAfter(start) ||
            data['hotelId'] != _hotel['id']) {
          throw const PsigException('호텔과 입·퇴실 날짜를 확인해 주세요.');
        }
      }
      final row = <String, dynamic>{
        ...data,
        'id': psigId(),
        'kind': isHotel ? 'hotel' : 'family',
        'petName': pet['name'],
        'types': data['types'] ?? _types,
        'status': 'pending',
        if (isHotel) 'hotelName': _hotel['name'],
      };
      _sessions.insert(0, row);
      result = {'session': _view(row)};
    } else {
      final row = _sessions.where((row) => row['id'] == data['id']).firstOrNull;
      if (row == null || !_visible(row)) _denied();
      final hotel = row['kind'] == 'hotel';
      switch (action) {
        case 'shared.accept':
          if (row['status'] != 'pending' ||
              (hotel ? role != 'manager' : role != 'family')) {
            _denied();
          }
          row['status'] = 'active';
          result = {'session': _view(row)};
        case 'shared.assign':
          if (role != 'manager' ||
              !hotel ||
              !['pending', 'active'].contains(row['status']) ||
              data['staffId'] != _staff['id']) {
            _denied();
          }
          row.addAll({
            'staffId': _staff['id'],
            'staffName': _staff['name'],
            'status': 'active',
          });
          result = {'session': _view(row)};
        case 'shared.revoke':
        case 'shared.close':
          if (role != 'owner' &&
              !(role == 'manager' && hotel && action == 'shared.close') &&
              !(role == 'family' && !hotel && action == 'shared.revoke')) {
            _denied();
          }
          row['status'] = action == 'shared.close' ? 'closed' : 'revoked';
          result = {'session': _view(row)};
        case 'shared.entries':
          if (_view(row)['canRead'] != true) _denied();
          final source = hotel
              ? (_entries[row['id']] ?? [])
              : records.where(
                  (entry) =>
                      entry['petId'] == row['petId'] &&
                      entry['reminderKind'] != 'medication' &&
                      (row['types'] as List).contains(entry['type']),
                );
          result = {
            'entries': [
              for (final entry in source)
                {'authorName': '대표 보호자', 'actorName': '대표 보호자', ...entry},
            ],
          };
        case 'shared.completeTask':
          if (hotel ||
              _view(row)['canWrite'] != true ||
              !(row['types'] as List).contains('reminder')) {
            _denied();
          }
          final task = records
              .where(
                (item) =>
                    item['id'] == data['recordId'] &&
                    item['petId'] == row['petId'] &&
                    item['type'] == 'reminder' &&
                    item['reminderKind'] != 'medication',
              )
              .firstOrNull;
          if (task == null) _denied();
          final due = DateTime.tryParse('${data['dueAt']}');
          final current = DateTime.tryParse('${task['dueAt']}');
          final previous = task['lastOccurrence'] as Map?;
          if (due == null ||
              current == null ||
              (!due.isAtSameMomentAs(current) &&
                  previous?['dueAt'] != data['dueAt'])) {
            _denied();
          }
          if (previous?['dueAt'] != data['dueAt'] &&
              task['taskStatus'] != 'done') {
            final now = DateTime.now();
            final name = role == 'family' ? '가족 보호자' : '대표 보호자';
            task['lastOccurrence'] = {
              'dueAt': data['dueAt'],
              'status': 'done',
              'resolvedAt': now.toIso8601String(),
              'actorName': name,
            };
            if (task['repeat'] case final Map repeat) {
              final interval = Duration(days: repeat['unit'] == 'week' ? 7 : 1);
              final anchor =
                  DateTime.tryParse('${task['repeatAnchorAt']}') ?? current;
              final elapsed = now.difference(anchor).inSeconds;
              final periods = elapsed < 0
                  ? 1
                  : elapsed ~/ interval.inSeconds + 1;
              task['dueAt'] = anchor.add(interval * periods).toIso8601String();
              task.remove('repeatAnchorAt');
            } else {
              task['taskStatus'] = 'done';
              task['taskResolvedAt'] = now.toIso8601String();
            }
          }
          result = {
            'record': {...task},
            'entry': {...task},
          };
        case 'shared.photo':
          final photoId = data['photoId'];
          if (_view(row)['canRead'] != true ||
              row['sharePhotos'] != true ||
              !(_entries[row['id']] ?? []).any(
                (entry) => entry['photoId'] == photoId,
              ) ||
              !_photos.containsKey(photoId)) {
            _denied();
          }
          result = {'base64': _photos[photoId], 'contentType': 'image/jpeg'};
        case 'shared.addEntry':
          if (_view(row)['canWrite'] != true ||
              !(row['types'] as List).contains(data['type'])) {
            _denied();
          }
          final name = switch (role) {
            'family' => '가족 보호자',
            'staff' || 'manager' => '한지우',
            _ => '대표 보호자',
          };
          final photo = data['photoBase64'];
          if (photo is String &&
              photo.isNotEmpty &&
              row['sharePhotos'] != true) {
            _denied();
          }
          final photoId = photo is String && photo.isNotEmpty ? psigId() : null;
          if (photoId != null) _photos[photoId] = photo as String;
          final entry = <String, dynamic>{
            'id': psigId(),
            'petId': row['petId'],
            'type': data['type'],
            'value': data['value'],
            'note': data['note'] ?? '',
            'at': DateTime.now().toIso8601String(),
            'authorName': name,
            'actorName': name,
            'photoId': ?photoId,
          };
          _entries.putIfAbsent(row['id'] as String, () => []).insert(0, entry);
          if (!hotel) records.insert(0, entry);
          result = {'entry': entry};
        default:
          _denied();
      }
    }
    if (key != null) _requests[key] = result;
    return result;
  }
}
