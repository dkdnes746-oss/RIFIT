// In-memory company examples for explicitly selected preview workspaces.
// These profiles never enter Firebase, the user's device storage, or a real bid.
class PreviewDirectory {
  PreviewDirectory(this.role);
  final String role;

  static const _own = 'preview-operator';
  static const _categories = [
    '물류센터',
    '제조공장',
    '시설관리',
    '인력파견',
    '급여·인사관리',
    '채용대행',
    '공공 운영',
    '고객센터',
    '교육·급식',
    'IT',
    '기타',
  ];
  static const _regions = [
    '전국',
    '서울',
    '경기',
    '인천',
    '부산',
    '대구',
    '광주',
    '대전',
    '울산',
    '세종',
    '강원',
    '충북',
    '충남',
    '전북',
    '전남',
    '경북',
    '경남',
    '제주',
  ];

  static final _profiles = {
    for (final record in [
      _profile(
        'preview-payroll',
        '모아 급여운영 (예시)',
        '급여·인사관리',
        '전국',
        '급여 자료와 근태 마감 관리',
        '다사업장 급여 자료 수합과 근태 예외 검토를 맡습니다.',
        [('급여 운영', 70), ('근태 검토', 20), ('인사 지원', 10)],
        '서비스 기업 급여 마감',
        '지점별 근태 기록의 마감 일정을 맞추고 예외 항목을 확인하는 예시입니다.',
      ),
      _profile(
        'preview-recruit',
        '마루 채용파트너 (예시)',
        '채용대행',
        '서울',
        '공고부터 면접 일정까지',
        '상시 채용 기업의 지원자 접수와 면접 조율을 운영합니다.',
        [('채용 운영', 75), ('면접 지원', 25)],
        '지역 거점 동시 채용',
        '지역별 지원자 모집과 면접 일정을 통합 관리한 예시입니다.',
      ),
      _profile(
        _own,
        '한결 인력운영 (예시)',
        '인력파견',
        '전국',
        '매장의 채용부터 첫 출근까지',
        '여러 지점의 채용, 교육과 결원 대응을 통합해 운영합니다.',
        [('매장 인력 운영', 55), ('채용 대행', 30), ('현장 교육', 15)],
        '유통사 다점포 채용 운영',
        '지점별 출근 확인과 결원 대체를 한 팀으로 묶어 주말 인력 공백에 대응한 예시입니다.',
      ),
      _profile(
        'preview-rival',
        '새봄 운영파트너 (예시)',
        '고객센터',
        '서울',
        '상담 현장의 배치와 교육',
        '상담 수요에 맞춰 근무 인원을 배치하고 응대 품질을 관리합니다.',
        [('고객 상담', 65), ('교육·품질 관리', 25), ('백오피스', 10)],
        '유통 문의 집중 기간 운영',
        '주문·환불 문의가 몰리는 시간대에 상담조를 재배치하고 교육 내용을 갱신한 예시입니다.',
      ),
      _profile(
        'preview-works',
        '도담 현장운영 (예시)',
        '물류센터',
        '경기',
        '물동량에 맞춘 교대 근무',
        '공정과 시간대에 따라 현장 인력을 배치합니다.',
        [('물류 현장 운영', 70), ('입출고 검수', 20), ('안전 교육', 10)],
        '수도권 물류 거점 운영',
        '입고와 출고의 시간차를 반영해 검수조와 포장조를 재편한 예시입니다.',
      ),
      _profile(
        'preview-coast',
        '해온 HR서비스 (예시)',
        '인력파견',
        '부산',
        '지역 인재 모집과 온보딩',
        '지역 채용과 서비스 직군의 첫 근무 정착을 지원합니다.',
        [('지역 인력파견', 60), ('채용 운영', 35), ('초기 교육', 5)],
        '복합시설 고객 안내 운영',
        '행사 일정에 맞춰 안내 인력을 모집하고 현장 교육을 진행한 예시입니다.',
      ),
      _profile(
        'preview-plant',
        '온담 생산지원 (예시)',
        '제조공장',
        '인천',
        '생산 공정별 지원 인력 운영',
        '포장·검품 인력의 배치와 현장 안전 교육을 담당합니다.',
        [('생산 지원', 72), ('검품', 20), ('현장 교육', 8)],
        '제조 라인 생산 지원',
        '작업 표준을 바탕으로 신규 배치 인력의 첫 주 교육을 맡은 예시입니다.',
      ),
      _profile(
        'preview-facilities',
        '늘봄 시설운영 (예시)',
        '시설관리',
        '대전',
        '사업장 시설·미화 팀 운영',
        '사업장별 점검표와 근무 인수인계를 함께 관리합니다.',
        [('시설 운영', 50), ('미화 운영', 35), ('교육', 15)],
        '복합 사업장 시설 인수인계',
        '교대조 간 점검 결과와 처리 지연 항목을 기록으로 넘긴 예시입니다.',
      ),
    ])
      record['id'] as String: record,
  };

  static Map<String, dynamic> _profile(
    String id,
    String name,
    String category,
    String region,
    String headline,
    String summary,
    List<(String, int)> specialties,
    String title,
    String story,
  ) => {
    'id': id,
    'name': name,
    'category': category,
    'region': region,
    'headline': headline,
    'summary': summary,
    'specialties': [
      for (final item in specialties) {'name': item.$1, 'share': item.$2},
    ],
    'cases': [
      {'title': title, 'description': story},
    ],
    'hasFinance': true,
    'status': 'published',
  };

  static final _saved = <String>{'preview-rival'};
  static final _reportIds = <String>{};
  static final _viewed = <String>{};
  static final _adViews = <String>{};
  static final _adClicks = <String>{};
  static final _campaigns = <String, Map<String, dynamic>>{
    'preview-rival': {
      'title': '유통 고객센터 성수기 운영 사례',
      'body': '시간대별 문의량에 맞춰 전담 상담조를 배치한 운영 사례를 확인하세요.',
    },
  };
  static int _ownFavorites = 7;
  static bool _sponsored = false;
  bool instantPromotion = false;
  static String _period = _month;
  static String get _day => DateTime.now()
      .toUtc()
      .add(const Duration(hours: 9))
      .toIso8601String()
      .substring(0, 10);
  static String get _month => _day.substring(0, 7);

  set operatorPromotionActive(bool value) => _sponsored = value;

  void _rollMonth() {
    if (_period == _month) return;
    _period = _month;
    _reportIds.clear();
    _viewed.clear();
    _adViews.clear();
    _adClicks.clear();
    _ownFavorites = 0;
  }

  Iterable<Map<String, dynamic>> get operators =>
      _profiles.values.where((row) => row['status'] == 'published');
  Map<String, dynamic> get _quota => {
    'month': _month,
    'used': _reportIds.length,
    'limit': 3,
    'remaining': 3 - _reportIds.length,
  };
  Map<String, dynamic> get _favorites => {
    'favorites': [
      for (final id in _saved) {'id': id, 'name': _profiles[id]?['name'] ?? ''},
    ],
    'favoriteIds': _saved.toList(),
    'favoriteNextCursor': null,
  };
  bool _ad(String id) =>
      id == 'preview-rival' || (id == _own && (_sponsored || instantPromotion));

  Map<String, dynamic> _listing(Map<String, dynamic> filter) {
    final matches = operators
        .where(
          (row) => ['region', 'category'].every(
            (key) =>
                filter[key] == null ||
                filter[key] == '' ||
                filter[key] == row[key],
          ),
        )
        .toList();
    return {
      'operators': [
        for (final row in matches) {...row, 'isSponsored': false},
      ],
      'sponsors': [
        for (final row in matches)
          if (_ad(row['id']))
            {
              ...row,
              'isSponsored': true,
              if (_campaigns[row['id']] != null)
                'campaign': _campaigns[row['id']],
            },
      ],
      'nextCursor': null,
    };
  }

  Map<String, dynamic> get snapshot {
    _rollMonth();
    return {
      'categories': _categories,
      'regions': _regions,
      if (role == 'buyer') ...{
        ..._listing({}),
        ..._favorites,
        'quota': _quota,
      } else ...{
        'promotion': Map<String, dynamic>.of(_profiles[_own]!),
        'hasFinance': true,
        'campaign': _campaigns[_own],
        'metrics': {
          'month': _month,
          'impressions':
              42 + _adViews.where((item) => item.endsWith('/$_own')).length,
          'clicks':
              4 + _adClicks.where((item) => item.endsWith('/$_own')).length,
          'views': 16 + (_viewed.contains(_own) ? 1 : 0),
          'favorites': _ownFavorites,
        },
      },
    };
  }

  Map<String, dynamic> _find(dynamic id) {
    final company = _profiles[id];
    if (company == null || company['status'] != 'published') {
      throw Exception('공개된 운영기업을 찾을 수 없습니다.');
    }
    return company;
  }

  Map<String, dynamic> _finance(String id, bool hasRelatedRfp) {
    final profile = _find(id);
    if (!hasRelatedRfp && !_reportIds.contains(id)) {
      if (_reportIds.length >= 3) {
        throw Exception(
          '이번 달 무료 기업 분석 리포트 3건을 모두 열람했습니다. 열어본 리포트와 진행 중인 관련 입찰의 리포트는 계속 볼 수 있습니다.',
        );
      }
      _reportIds.add(id);
    }
    final lastYear = DateTime.now().year - 1;
    final offset = _profiles.keys.toList().indexOf(id) * 2;
    return {
      'year': lastYear,
      'grade': offset < 4 ? 'A' : 'B+',
      'source': 'RIFIT 가상 재무·운영 자료',
      'summary':
          "${profile['name']}의 ${profile['category']} 운영 실적과 최근 3개년 재무 지표 예시입니다.",
      'reviewedAt': '${lastYear + 1}-04-01T00:00:00.000Z',
      'asOf': '$lastYear-12-31',
      'periods': [
        for (var i = 0; i < 3; i++)
          {
            'year': lastYear - 2 + i,
            'revenueMillionKrw': (48 + offset + 6 * i) * 100,
            'operatingProfitMillionKrw': (260 + offset * 10 + i * 45),
            'cashLiquidityRatio': null,
          },
      ],
      'indicators': [
        for (var i = 0; i < 3; i++) ...[
          {
            'label': '${lastYear - 2 + i}년 매출',
            'value': 48 + offset + 6 * i,
            'unit': '억 원',
          },
          {
            'label': '${lastYear - 2 + i}년 영업이익',
            'value': (2.6 + offset * .1 + i * .45).toStringAsFixed(1),
            'unit': '억 원',
          },
          {
            'label': '${lastYear - 2 + i}년 현금유동비율',
            'value': '확인 필요',
            'unit': '',
          },
        ],
      ],
      'quota': _quota,
    };
  }

  Map<String, dynamic> _saveProfile(Map<String, dynamic> input) {
    final fields = input['specialties'];
    final cases = input['cases'];
    if (!_categories.contains(input['category']) ||
        !_regions.contains(input['region']) ||
        (input['summary'] as String? ?? '').trim().isEmpty) {
      throw Exception('업종, 운영 지역과 회사 소개를 입력해 주세요.');
    }
    if (fields is! List ||
        fields.length > 8 ||
        fields.any(
          (item) =>
              item is! Map ||
              item['share'] is! int ||
              item['share'] < 1 ||
              item['share'] > 100 ||
              (item['name'] as String? ?? '').trim().isEmpty,
        )) {
      throw Exception('주력 분야명과 매출 비중을 확인해 주세요.');
    }
    if (fields.isNotEmpty &&
        (fields.fold<int>(0, (a, r) => a + (r['share'] as int)) != 100 ||
            fields.map((item) => item['name'].trim()).toSet().length !=
                fields.length)) {
      throw Exception('주력 분야를 중복 없이 입력하고 비중 합계를 100%로 맞춰 주세요.');
    }
    if (cases is! List ||
        cases.length > 6 ||
        cases.any(
          (item) =>
              item is! Map ||
              (item['title'] as String? ?? '').trim().isEmpty ||
              (item['description'] as String? ?? '').trim().isEmpty,
        )) {
      throw Exception('운영 사례의 제목과 설명을 입력해 주세요.');
    }
    _profiles[_own] = {
      ..._profiles[_own]!,
      for (final key in [
        'category',
        'region',
        'headline',
        'summary',
        'specialties',
        'cases',
      ])
        key: input[key],
      'status': 'published',
    };
    return {'published': true};
  }

  dynamic act(
    String action,
    Map<String, dynamic> input, {
    required bool hasRelatedRfp,
    required bool promoPro,
  }) {
    _rollMonth();
    if (role == 'operator') {
      if (!instantPromotion) _sponsored = promoPro;
      if (action == 'directory.saveProfile') return _saveProfile(input);
      if (action == 'directory.savePromotion') {
        if (!promoPro) throw Exception('홍보 구독이 필요합니다.');
        final title = (input['title'] as String? ?? '').trim();
        final body = (input['body'] as String? ?? '').trim();
        if (title.isEmpty || body.isEmpty) {
          throw Exception('홍보 콘텐츠 제목과 내용을 입력해 주세요.');
        }
        _campaigns[_own] = {'title': title, 'body': body};
        return {'published': true};
      }
      if (action == 'directory.unpublish') {
        _profiles[_own]!['status'] = 'private';
        return {'published': false};
      }
      throw Exception('사용기업이 이용하는 기능입니다.');
    }
    final id = input['operatorId'];
    switch (action) {
      case 'directory.search':
        return _listing(input);
      case 'directory.favoritesList':
        return _favorites;
      case 'directory.detail':
        final profile = _find(id);
        _viewed.add(id);
        if (input['ad'] == true && _ad(id)) _adClicks.add('$_day/$id');
        return {
          'profile': {
            ...profile,
            'isSponsored': input['ad'] == true && _ad(id),
            if (_ad(id) && _campaigns[id] != null) 'campaign': _campaigns[id],
          },
          'saved': _saved.contains(id),
        };
      case 'directory.favorite':
        final saved = input['saved'] == true;
        if (saved) {
          _find(id);
          if (_saved.add(id) && id == _own) _ownFavorites++;
        } else {
          _saved.remove(id);
        }
        return {'saved': saved};
      case 'directory.finance':
        return _finance(id, hasRelatedRfp);
      case 'directory.impressions':
        var count = 0;
        for (final id
            in (input['operatorIds'] as List).whereType<String>().take(3)) {
          if (_profiles[id]?['status'] == 'published' &&
              _ad(id) &&
              _adViews.add('$_day/$id')) {
            count++;
          }
        }
        return {'counted': count};
      default:
        throw Exception('지원하는 홍보관 기능을 찾을 수 없습니다.');
    }
  }
}
