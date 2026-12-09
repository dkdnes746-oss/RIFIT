typedef _Data = Map<String, dynamic>;

/// Synthetic services for the public design previews. All state lives in this
/// object; this library imports no HTTP, Firebase, file or payment clients.
class PreviewServices {
  PreviewServices(this.role);

  final String role;
  final List<_Data> _orders = [];
  final Map<String, String> _requestIds = {};
  final Map<String, DateTime> _terms = {};
  int _nextId = 1;

  bool instantAccess = false;
  bool get workPro => instantAccess || _active('work');
  bool get promoSubscriptionActive =>
      role == 'operator' && _active('promotion');
  bool get promoPro =>
      role == 'operator' && (instantAccess || promoSubscriptionActive);

  bool _active(String key) => _terms[key]?.isAfter(DateTime.now()) ?? false;

  void setExampleEntitlements({bool? workPro, bool? promoPro}) {
    void set(String sku, bool? enabled) {
      if (enabled == true) {
        _terms[sku] = DateTime.now().toUtc().add(const Duration(days: 30));
      } else if (enabled == false) {
        _terms.remove(sku);
      }
    }

    set('work', workPro);
    if (role == 'operator') set('promotion', promoPro);
  }

  static const _catalog = [
    {'id': 'work', 'role': 'both', 'type': 'subscription', 'title': '업무 구독'},
    {
      'id': 'promotion',
      'role': 'operator',
      'type': 'subscription',
      'title': '홍보 구독',
    },
    {'id': 'adoption', 'role': 'buyer', 'type': 'case', 'title': 'BPO 도입 컨설팅'},
    {'id': 'agency', 'role': 'buyer', 'type': 'case', 'title': '입찰 운영 대행'},
    {
      'id': 'presentation',
      'role': 'buyer',
      'type': 'case',
      'title': '발표 심사 지원',
    },
    {'id': 'onsite', 'role': 'buyer', 'type': 'case', 'title': '현장 평가 지원'},
    {'id': 'feedback', 'role': 'operator', 'type': 'case', 'title': '제안서 피드백'},
    {'id': 'rehearsal', 'role': 'operator', 'type': 'case', 'title': '발표 리허설'},
    {
      'id': 'preparation',
      'role': 'operator',
      'type': 'case',
      'title': '현장심사 준비 지원',
    },
  ];

  Map<String, dynamic> get commerceSnapshot => {
    'services': _catalog
        .where((s) => s['role'] == 'both' || s['role'] == role)
        .toList(),
    'canManage': false,
    'canPurchase': true,
    'terms': _terms.map((k, v) => MapEntry(k, v.toIso8601String())),
    'freeFeatures': role == 'buyer'
        ? [
            '운영기업 홍보관 열람·찜·제안 요청',
            '입찰 공고·제안서 비교',
            '월 3개 기업 분석 리포트',
            '유효 발주의 관련 기업 리포트·업체 매칭',
          ]
        : ['회사 소개·운영 사례 공개', '공공 입찰 알림', '입찰 폴더와 제안서 제출'],
    'workFeatures': role == 'buyer'
        ? ['제안서 요약과 근거 페이지', '평가 기준별 AI 예비 점수', '심사 보고서 내보내기']
        : ['민간 공개입찰 알림', '초청입찰 후보 추천', '공개 기준을 활용한 입찰 준비 분석'],
    'promoFeatures': role == 'operator'
        ? ['상단 광고 노출', '추가 홍보 콘텐츠', '노출·열람·찜 성과']
        : [],
  };

  dynamic act(
    String action,
    Map<String, dynamic> input,
    Map<String, dynamic> Function(String id) detail, {
    List<dynamic>? operators,
  }) {
    if (action.startsWith('commerce.')) {
      return _commerce(action, input);
    }
    final selected = detail(input['rfpId']?.toString() ?? '');
    final rfp = selected['rfp'] as Map?;
    if (rfp == null) throw StateError('입찰을 먼저 선택해 주세요.');
    switch (action) {
      case 'ai.match':
        if (role != 'buyer' ||
            ![
              'open',
              'review',
            ].contains(rfp['effectiveStatus'] ?? rfp['status'])) {
          throw StateError('기업이 진행 중인 발주에서 업체를 추천받을 수 있습니다.');
        }
        return _match(rfp, operators);
      case 'ai.guidance':
        if (role != 'operator' || !workPro) {
          throw StateError('운영기업 업무 구독 체험을 시작해 주세요.');
        }
        return _guidance(rfp);
      case 'ai.evaluate':
        if (role != 'buyer' || !workPro) {
          throw StateError('사용기업 업무 구독 체험을 시작해 주세요.');
        }
        final submissions = selected['proposals'] as List? ?? [];
        final submission = submissions
            .whereType<Map>()
            .where(
              (p) =>
                  p['operatorId'] == input['operatorId'] &&
                  p['status'] == 'submitted',
            )
            .firstOrNull;
        if (submission == null) throw StateError('제출 완료된 예시 제안을 선택해 주세요.');
        final result = _evaluate(rfp, submission);
        submission['aiEvaluation'] = result;
        return result;
      default:
        throw StateError('이 시안에서 지원하는 분석을 선택해 주세요.');
    }
  }

  dynamic _commerce(String action, _Data input) {
    if (input['management'] == true) {
      throw StateError('기업용 시안에서는 우리 회사의 신청만 조회할 수 있습니다.');
    }
    if (action == 'commerce.list') {
      return {'orders': _orders.reversed.toList(), 'next': null};
    }
    final now = DateTime.now().toUtc();
    if (action == 'commerce.request') {
      final service = _catalog
          .where(
            (s) =>
                s['id'] == input['sku'] &&
                (s['role'] == 'both' || s['role'] == role),
          )
          .firstOrNull;
      if (service == null) throw StateError('이 기업 유형에서 신청할 수 없는 상품입니다.');
      final sku = service['id']!;
      final scope = input['purpose']?.toString().trim() ?? '';
      final date = input['desiredDate']?.toString() ?? '';
      if (scope.isEmpty || DateTime.tryParse(date) == null) {
        throw StateError('원하는 범위와 시작일을 입력해 주세요.');
      }
      final request = input['requestId']?.toString() ?? '';
      if (request.isNotEmpty && _requestIds.containsKey(request)) {
        return {'id': _requestIds[request]};
      }
      if ((sku == 'work' && workPro) || (sku == 'promotion' && promoPro)) {
        throw StateError('이미 체험 중인 구독입니다.');
      }
      if (service['type'] == 'subscription' &&
          _orders.any((o) => o['sku'] == sku && o['status'] == 'quoted')) {
        throw StateError('이미 도착한 예시 견적을 신청 내역에서 열어 주세요.');
      }
      final id = 'preview-order-${_nextId++}';
      _orders.add({
        'id': id,
        'sku': sku,
        'title': '${service['title']} · 예시',
        'type': service['type'],
        'status': 'quoted',
        'purpose': scope,
        'desiredDate': date,
        'createdAt': now.toIso8601String(),
        'quote': {
          'scope': scope,
          'totalKrw': 0,
          'schedule': '$date 시작 예시',
          'deliverables': service['type'] == 'subscription'
              ? '${service['title']} 기능 30일 체험'
              : '${service['title']} 검토 결과 예시',
          'paymentInstructions':
              '체험 견적입니다. 승인하면 이 화면에서만 이용 상태가 바뀌며 결제는 발생하지 않습니다.',
          if (service['type'] == 'subscription') 'termDays': 30,
        },
      });
      if (request.isNotEmpty) _requestIds[request] = id;
      return {'id': id};
    }
    final order = _orders.where((o) => o['id'] == input['orderId']).firstOrNull;
    if (order == null) throw StateError('이 시안에서 만든 신청을 선택해 주세요.');
    final sku = order['sku'] as String;
    switch (action) {
      case 'commerce.accept':
        if (['settled', 'completed'].contains(order['status'])) {
          return {'id': order['id']};
        }
        if (order['status'] != 'quoted') {
          throw StateError('승인할 수 있는 견적을 선택해 주세요.');
        }
        if (order['type'] == 'subscription') {
          _terms[sku] = now.add(const Duration(days: 30));
          order['status'] = 'settled';
          order['termEnd'] = _terms[sku]!.toIso8601String();
        } else {
          order['status'] = 'completed';
          order['delivery'] = '예시 제공 범위가 확정되었습니다. 실제 상담 예약이나 현장 일정은 생성되지 않습니다.';
        }
      case 'commerce.cancel':
        if (order['status'] != 'quoted') {
          throw StateError('승인 전 체험 신청을 선택해 주세요.');
        }
        order['status'] = 'cancelled';
      case 'commerce.end':
        if (order['status'] != 'settled' || order['type'] != 'subscription') {
          throw StateError('이용 중인 구독을 선택해 주세요.');
        }
        _terms.remove(sku);
        order['status'] = 'ended';
        order['endedAt'] = now.toIso8601String();
      default:
        throw StateError('기업용 시안에서 처리할 수 없는 신청 단계입니다.');
    }
    return {'id': order['id']};
  }

  _Data _match(Map rfp, List<dynamic>? operators) {
    final category = rfp['category']?.toString() ?? '';
    final choices = [
      for (final item in (operators ?? _exampleOperators).whereType<Map>())
        {
          'operatorId': item['id'],
          'name': item['name'],
          'score': item['category'] == category ? 92 : 71,
          'reason': item['category'] == category
              ? '예시 프로필의 ${item['category']} 실적이 발주 분야와 일치합니다.'
              : '예시 주력 분야는 ${item['category']}입니다. 해당 발주 실적은 추가 확인이 필요합니다.',
        },
    ]..sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));
    return {
      'matches': choices,
      'candidateCount': choices.length,
      'summary': '공개된 예시 프로필의 주력 분야로 계산한 참고 점수입니다.',
    };
  }

  _Data _guidance(Map rfp) {
    final rubrics = rfp['visibility'] == 'public'
        ? _rubric(rfp)
        : <Map>[
            {'label': '운영 인력 계획', 'weight': 40},
            {'label': '유사 운영 실적', 'weight': 35},
            {'label': '비용과 별도 조건', 'weight': 25},
          ];
    final rows = [...rubrics]
      ..sort((a, b) => (b['weight'] as num).compareTo(a['weight'] as num));
    return {
      'summary': rfp['visibility'] == 'public'
          ? '시안에 공개된 배점을 큰 순서로 정리했습니다.'
          : '시안의 공개 공고 예시에 나타난 항목으로 만든 준비 목록입니다.',
      'publicRfpCount': 1,
      'tips': [
        for (final row in rows)
          {
            'label': '${row['label']} · ${row['weight']}점',
            'advice': '${row['label']} 항목을 설명하는 자료, 담당자, 수행 기간을 제안서에 표시하세요.',
          },
      ],
    };
  }

  List<Map> _rubric(Map rfp) =>
      (rfp['rubric'] as List? ?? []).whereType<Map>().toList();

  _Data _evaluate(Map rfp, Map proposal) {
    final answers =
        (proposal['answers'] as Map?)?.values
            .where((v) => v.toString().trim().isNotEmpty)
            .length ??
        0;
    final hasPrice = proposal['price'] is num;
    final hasPlan =
        answers > 0 ||
        (proposal['notes']?.toString().trim().isNotEmpty ?? false);
    final files = (proposal['files'] as List? ?? []).whereType<Map>().toList();
    final sample = files.where((f) => f['fixture'] == true).firstOrNull;
    final criteria = <_Data>[];
    for (final criterion in _rubric(rfp)) {
      final label = criterion['label'].toString();
      final weight = criterion['weight'] as int;
      final hasEvidence = label.contains('비용') ? hasPrice : hasPlan;
      final score = hasEvidence
          ? (weight * (sample == null ? 0.60 : 0.84)).round()
          : 0;
      criteria.add({
        'id': criterion['id'],
        'label': label,
        'weight': weight,
        'score': score,
        'reason': hasEvidence
            ? (label.contains('비용')
                  ? '예시 제출 양식의 비용 기재를 반영했습니다.'
                  : '작성된 예시 계획·요구사항 답변을 반영했습니다.')
            : '해당 내용을 확인할 예시 자료가 비어 있습니다.',
        'fileName': hasEvidence && sample != null ? sample['name'] : null,
        'fileId': hasEvidence && sample != null ? sample['id'] : null,
        'page': hasEvidence && sample != null ? 1 : null,
      });
    }
    return {
      'summary':
          '제출 양식과 배점으로 계산한 예시입니다. 1쪽 표시는 예시 PDF의 인용 형식이며, 업로드 파일은 분석하거나 외부로 보내지 않습니다.',
      'criteria': criteria,
      'total': criteria.fold<int>(0, (sum, c) => sum + (c['score'] as int)),
      'proposalVersion': proposal['revision'] ?? proposal['version'],
      'rubricVersion': rfp['rubricVersion'] ?? 1,
    };
  }

  static const _exampleOperators = [
    {'id': 'preview-operator', 'name': '한결 인력운영 (예시)', 'category': '고객센터'},
    {'id': 'preview-rival', 'name': '새봄 운영파트너 (예시)', 'category': '인력파견'},
  ];
}
