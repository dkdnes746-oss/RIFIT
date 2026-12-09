import 'psig_demo.dart';

class PsigBirthdayDemo {
  PsigBirthdayDemo() {
    final now = DateTime.now().toUtc();
    for (final (id, shop, title, category, species, status) in [
      ('demo-cake', '달빛 베이크숍 (예시)', '예약 제작 생일 케이크', 'cake', 'dog', 'approved'),
      (
        'demo-treat',
        '봄날 간식공방 (예시)',
        '고양이 생일 간식 세트',
        'treat',
        'cat',
        'approved',
      ),
      (
        'demo-invoice',
        '동그란 공방 (예시)',
        '직접 수령하는 기념일 간식',
        'treat',
        'dog',
        'awaiting_payment',
      ),
    ]) {
      _applications[id] = {
        'id': id,
        'demo': true,
        'mine': id == 'demo-invoice',
        'shopName': shop,
        'title': title,
        'description': category == 'cake'
            ? '반려견 생일 케이크를 예약하는 예시 업체입니다.'
            : '생일 간식 상품을 보여주는 예시 업체입니다.',
        'categories': [category],
        'species': [species],
        'region': '서울',
        'url': 'https://example.com',
        'contactEmail': 'demo@example.com',
        'status': status,
        'submittedAt': now.subtract(const Duration(days: 3)).toIso8601String(),
        'startsAt': now.subtract(const Duration(days: 1)).toIso8601String(),
        'endsAt': now.add(const Duration(days: 30)).toIso8601String(),
        'amountKrw': 30000,
        'currency': 'KRW',
        'invoiceRef': 'DEMO-$id',
        'paymentInstructions': '체험용 청구 안내입니다.',
        if (status == 'approved') ...{
          'receivedAt': now.toIso8601String(),
          'paymentRef': '예시입금-$id',
        },
      };
    }
  }

  final _applications = <String, PsigJson>{};
  final _requests = <String, String>{};

  Never _invalid() => throw const PsigException('신청 상태와 입력 내용을 확인해 주세요.');
  String _now() => DateTime.now().toUtc().toIso8601String();
  PsigJson _copy(PsigJson row) => Map<String, dynamic>.of(row)..remove('mine');
  PsigJson action(String action, PsigJson data) {
    if (action == 'birthday.shops') {
      final now = DateTime.now();
      return {
        'canManageAds': true,
        'nextCursor': null,
        'shops': [
          for (final row in _applications.values)
            if (row['status'] == 'approved' &&
                row['paymentRef'] != null &&
                !DateTime.parse(row['startsAt']).isAfter(now) &&
                DateTime.parse(row['endsAt']).isAfter(now) &&
                (data['category'] == null ||
                    row['categories'].contains(data['category'])) &&
                (data['species'] == null ||
                    row['species'].contains(data['species'])))
              {
                'demo': true,
                'label': '유료 광고',
                for (final key in [
                  'id',
                  'shopName',
                  'title',
                  'description',
                  'region',
                  'url',
                  'categories',
                  'species',
                ])
                  key: row[key],
              },
        ],
      };
    }
    if (action == 'birthday.adMine' || action == 'birthday.adAdminList') {
      final rows =
          _applications.values
              .where(
                (row) =>
                    (action != 'birthday.adMine' || row['mine'] == true) &&
                    (data['status'] == null || data['status'] == row['status']),
              )
              .map(_copy)
              .toList()
            ..sort(
              (a, b) => b['submittedAt'].toString().compareTo(
                a['submittedAt'].toString(),
              ),
            );
      return {'applications': rows, 'nextCursor': null, 'canManageAds': true};
    }
    if (action == 'birthday.adApply') {
      final req = data['requestId']?.toString();
      if (req == null || req.isEmpty) _invalid();
      final key = _requests.putIfAbsent(req, psigId);
      final row = _applications.putIfAbsent(
        key,
        () => {
          'id': key,
          'mine': true,
          'demo': true,
          'status': 'submitted',
          'submittedAt': _now(),
          for (final field in [
            'shopName',
            'title',
            'description',
            'categories',
            'species',
            'region',
            'contactEmail',
            'url',
          ])
            field: data[field],
        },
      );
      return {'application': _copy(row)};
    }
    final row = _applications[data['id']];
    if (row == null) _invalid();
    final status = row['status'];
    switch (action) {
      case 'birthday.adAdminQuote':
        if (status != 'submitted' ||
            data['amountKrw'] is! int ||
            data['amountKrw'] <= 0 ||
            data['currency'] != 'KRW') {
          _invalid();
        }
        for (final key in [
          'amountKrw',
          'currency',
          'invoiceRef',
          'paymentInstructions',
          'startsAt',
          'endsAt',
        ]) {
          row[key] = data[key];
        }
        row['status'] = 'awaiting_payment';
      case 'birthday.adAdminApprove':
        final ref = data['paymentRef']?.toString().trim() ?? '';
        if (status != 'awaiting_payment' ||
            data['received'] != true ||
            ref.isEmpty ||
            _applications.values.any((app) => app['paymentRef'] == ref)) {
          _invalid();
        }
        row.addAll({
          'status': 'approved',
          'paymentRef': ref,
          'receivedAt': _now(),
        });
      case 'birthday.adAdminPause':
        if (status != 'approved') _invalid();
        row['status'] = 'paused';
      case 'birthday.adAdminResume':
        if (status != 'paused' ||
            row['paymentRef'] == null ||
            !DateTime.parse(row['endsAt']).isAfter(DateTime.now())) {
          _invalid();
        }
        row['status'] = 'approved';
      case 'birthday.adAdminDecline':
        if (!{'submitted', 'awaiting_payment'}.contains(status)) _invalid();
        row.addAll({'status': 'declined', 'reason': data['reason']});
      default:
        _invalid();
    }
    return {'application': _copy(row)};
  }
}
