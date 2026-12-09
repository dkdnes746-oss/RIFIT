import 'psig_demo.dart' show PsigException, PsigJson, psigId;

class PsigPassDemo {
  final _passes = <PsigJson>[];
  final _started = <String, PsigJson>{};

  Never _invalid() => throw const PsigException('돌봄 패스 진행 상태를 확인해 주세요.');

  PsigJson action(
    String action,
    PsigJson data, {
    required bool isVet,
    required List<PsigJson> pets,
    required List<PsigJson> vets,
    required List<PsigJson> records,
    required PsigJson entitlements,
  }) {
    final now = DateTime.now();
    final at = now.toIso8601String();
    PsigJson view(PsigJson pass) => {
      ...pass,
      'mine': !isVet,
      if (isVet) 'checkIns': <String, dynamic>{},
    };
    if (action == 'carePass.list') {
      return {
        'enabled': true,
        'credits': entitlements['carePassCredits'] ?? 0,
        'passes': _passes.map(view).toList(),
        'vets': vets,
        'isVet': isVet,
      };
    }
    if (action == 'carePass.draft') {
      final source = data['sourceText'];
      if (source is! String || source.trim().isEmpty) _invalid();
      return {
        'items': source
            .split(RegExp(r'[\n;]+'))
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .take(8)
            .toList(),
        'source': 'text',
      };
    }
    if (action == 'carePass.start') {
      if (isVet || data['consent'] != true) _invalid();
      final key = data['requestId']?.toString() ?? psigId();
      if (_started[key] case final prior?) return {'pass': view(prior)};
      final pet = pets.where((row) => row['id'] == data['petId']).firstOrNull;
      final vet = vets.where((row) => row['id'] == data['vetId']).firstOrNull;
      final credits = (entitlements['carePassCredits'] as int?) ?? 0;
      final instructions = data['instructions'];
      if (pet == null ||
          vet == null ||
          credits < 1 ||
          instructions is! List ||
          instructions.isEmpty) {
        _invalid();
      }
      final pass = <String, dynamic>{
        'id': psigId(),
        'petId': pet['id'],
        'pet': {...pet},
        'vetId': vet['id'],
        'vetName': vet['name'],
        'startedAt': at,
        'status': 'active',
        'instructions': List<String>.from(instructions),
        'demoDay': 1,
        'currentDay': 1,
        'checkIns': <String, dynamic>{},
        'checkpoints': <String, PsigJson>{
          for (final day in [7, 14])
            'D$day': {
              'dueAt': now.add(Duration(days: day - 1)).toIso8601String(),
              'status': 'scheduled',
            },
        },
      };
      entitlements['carePassCredits'] = credits - 1;
      _passes.insert(0, pass);
      _started[key] = pass;
      return {'pass': view(pass)};
    }
    final pass = _passes.where((row) => row['id'] == data['id']).firstOrNull;
    if (pass == null) _invalid();
    final checkpoints = pass['checkpoints'] as Map<String, PsigJson>;
    final checkIns = pass['checkIns'] as PsigJson;
    final day = data['day'];
    final value = data['value'];
    final stage = data['stage'];
    final checkpoint = checkpoints[stage];
    switch (action) {
      case 'carePass.demoDay':
        if (day is! int ||
            day < 1 ||
            day > 14 ||
            day < (pass['demoDay'] as int)) {
          _invalid();
        }
        pass.addAll({'demoDay': day, 'currentDay': day});
      case 'carePass.checkIn':
        if (isVet ||
            pass['status'] != 'active' ||
            day is! int ||
            day < 1 ||
            day > (pass['demoDay'] as int) ||
            checkpoints[day <= 7 ? 'D7' : 'D14']?['status'] != 'scheduled' ||
            !['same', 'better', 'worse', 'unsure'].contains(value)) {
          _invalid();
        }
        final prior = checkIns['$day'] as Map?;
        final done = data['done'] ?? prior?['done'] ?? const <int>[];
        final itemCount = (pass['instructions'] as List).length;
        if (done is! List ||
            done.any((item) => item is! int || item < 0 || item >= itemCount) ||
            done.toSet().length != done.length) {
          _invalid();
        }
        checkIns['$day'] = {
          'day': day,
          'value': value,
          'at': at,
          'done': [...done],
        };
      case 'carePass.share':
        if (isVet ||
            data['consent'] != true ||
            checkpoint == null ||
            checkpoint['status'] != 'scheduled' ||
            (stage == 'D14' && checkpoints['D7']?['status'] == 'scheduled') ||
            (pass['demoDay'] as int) < (stage == 'D7' ? 7 : 14)) {
          _invalid();
        }
        final ids = data['recordIds'];
        if (ids is! List) _invalid();
        checkpoint.addAll({
          'status': 'submitted',
          'sharedAt': at,
          'sharedCheckIns': checkIns.values.whereType<PsigJson>().where((
            entry,
          ) {
            final checkDay = entry['day'] as int;
            return stage == 'D7' ? checkDay <= 7 : checkDay >= 8;
          }).toList(),
          'sharedRecords': records
              .where(
                (row) =>
                    row['petId'] == pass['petId'] && ids.contains(row['id']),
              )
              .map((row) => {...row})
              .toList(),
        });
      case 'carePass.review':
        final summary = data['summary'];
        if (!isVet ||
            checkpoint == null ||
            checkpoint['status'] != 'submitted' ||
            (stage == 'D14' && checkpoints['D7']?['status'] != 'reviewed') ||
            summary is! String ||
            summary.trim().isEmpty) {
          _invalid();
        }
        checkpoint.addAll({
          'status': 'reviewed',
          'review': {
            'summary': summary,
            'nextSteps': data['nextSteps'] ?? '',
            'clinicQuestions': data['clinicQuestions'] ?? '',
            'reviewedAt': at,
          },
        });
        if (checkpoints.values.every((row) => row['status'] == 'reviewed')) {
          pass.addAll({'status': 'completed', 'completedAt': at});
        }
      case 'carePass.report':
        if (isVet || pass['status'] != 'completed') _invalid();
        return {
          'report': {
            ...view(pass),
            'checkIns': [
              for (final point in checkpoints.values)
                ...((point['sharedCheckIns'] as List?) ?? []),
            ],
          },
        };
      default:
        _invalid();
    }
    return {'pass': view(pass)};
  }
}
