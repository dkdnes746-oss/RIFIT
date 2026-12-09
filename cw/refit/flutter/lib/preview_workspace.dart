import 'dart:convert';

import 'preview_directory.dart';
import 'preview_services.dart';
import 'preview_resources.dart';
import 'preview_specialty.dart';
import 'preview_account.dart';
import 'workspace.dart';

typedef _Data = Map<String, dynamic>;

const _buyer = 'preview-buyer';
const _operator = 'preview-operator';
const _buyerName = '라온서비스 구매팀 (예시)';
const _operatorName = '한결 인력운영 (예시)';
const _rivalName = '새봄 운영파트너 (예시)';

List<_Data> _rows(dynamic value) =>
    value is List ? value.whereType<_Data>().toList() : <_Data>[];
List<String> _ids(dynamic value) =>
    value is List ? value.whereType<String>().toList() : <String>[];
_Data _data(dynamic value) => value is _Data ? value : <String, dynamic>{};
String _id(dynamic value) => value?.toString() ?? '';
int _number(dynamic value) => value is int ? value : 0;
String _now() => DateTime.now().toUtc().toIso8601String();

const _rubric = [
  <String, dynamic>{'id': 'staff', 'label': '운영 인력 계획', 'weight': 40},
  <String, dynamic>{'id': 'experience', 'label': '유사 운영 실적', 'weight': 35},
  <String, dynamic>{'id': 'cost', 'label': '비용과 별도 조건', 'weight': 25},
];
const _requirements = [
  <String, dynamic>{
    'id': 'scope',
    'label': '인력 운영 계획과 일정',
    'kind': 'text',
    'required': true,
  },
  <String, dynamic>{
    'id': 'offer',
    'label': '운영 제안서 PDF',
    'kind': 'pdf',
    'required': true,
  },
];

String _samplePdf() {
  const drawing = 'BT /F1 14 Tf 40 740 Td (RIFIT example proposal) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>',
    '<< /Length ${drawing.length} >>\nstream\n$drawing\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final pdf = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (final (index, value) in objects.indexed) {
    offsets.add(pdf.length);
    pdf.write('${index + 1} 0 obj\n$value\nendobj\n');
  }
  final xref = pdf.length;
  pdf.write('xref\n0 6\n0000000000 65535 f \n');
  for (final offset in offsets) {
    pdf.write('${'$offset'.padLeft(10, '0')} 00000 n \n');
  }
  pdf.write('trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return base64Encode(ascii.encode(pdf.toString()));
}

class _PreviewBid {
  _PreviewBid(this.rfp);
  final _Data rfp;
  final Map<String, _Data> proposals = {};
  final Map<String, List<_Data>> revisions = {};
  final List<_Data> questions = [];
  final List<_Data> history = [];
}

class _PreviewData {
  _PreviewData() {
    final current = DateTime.now().toUtc();
    final open = makeBid(
      'preview-rfp-open',
      '채용 운영 및 현장 인력 지원 (예시)',
      'open',
      current.add(const Duration(days: 6)),
    );
    final review = makeBid(
      'preview-rfp-review',
      '고객센터 운영 사업자 심사 (예시)',
      'review',
      current.subtract(const Duration(days: 1)),
    );
    final public = makeBid(
      'preview-rfp-public',
      '교육센터 상담 운영 공고 (예시)',
      'open',
      current.add(const Duration(days: 11)),
    );
    public.rfp.addAll({
      'buyerId': 'preview-public-buyer',
      'buyerName': '나래교육센터 (예시)',
      'category': '공공 운영',
      'sector': 'public',
      'invited': <String>[],
    });
    final sample = _samplePdf();
    for (final (operator, name, price, score) in [
      (_operator, _operatorName, 17500000, (35, 31, 22)),
      ('preview-rival', _rivalName, 18300000, (33, 31, 21)),
    ]) {
      final fileId = operator == _operator
          ? 'preview-review-operator-pdf'
          : 'preview-review-rival-pdf';
      files[fileId] = sample;
      final submitted = {
        'operatorId': operator,
        'operatorName': name,
        'status': 'submitted',
        'version': 1,
        'revision': 1,
        'submittedAt': current
            .subtract(const Duration(days: 2))
            .toIso8601String(),
        'updatedAt': _now(),
        'price': price,
        'answers': {'scope': '주간 운영 인력 12명과 교육 계획을 제출했습니다.'},
        'notes': '내부 데이터 대신 체험용으로 만든 제안서입니다.',
        'files': [
          {
            'id': fileId,
            'name': '${name.split(' ').first} 운영 제안서 (예시).pdf',
            'size': base64Decode(sample).length,
            'requirementId': 'offer',
            'fixture': true,
          },
        ],
        'assessment': {
          'scores': {
            'staff': score.$1,
            'experience': score.$2,
            'cost': score.$3,
          },
          'total': score.$1 + score.$2 + score.$3,
          'notes': '체험 화면에 표시되는 심사 메모입니다.',
          'updatedAt': _now(),
        },
      };
      review.proposals[operator] = submitted;
      review.revisions[operator] = [_savedSubmission(submitted)];
    }
    open.history.add({
      'id': 'preview-event-open',
      'type': 'publish',
      'at': _now(),
      'summary': '체험용 입찰 공고 게시',
    });
    open.questions.add({
      'id': 'preview-question',
      'operatorId': _operator,
      'text': '현장 책임자는 전담 인력으로 배치하나요?',
      'answer': '전담 목록에 책임자 한 명을 포함해 주세요. (예시)',
      'visibility': 'public',
      'createdAt': _now(),
      'answeredAt': _now(),
    });
  }

  final Map<String, _PreviewBid> bids = {};
  final Map<String, String> files = {};
  final Set<String> favorites = {};
  final _Data alerts = {
    'publicEnabled': true,
    'privateEnabled': false,
    'category': '',
  };
  int sequence = 0;

  String next(String kind) => 'preview-$kind-${++sequence}';

  _PreviewBid makeBid(String id, String title, String status, DateTime due) {
    final bid = _PreviewBid({
      'id': id,
      'buyerId': _buyer,
      'buyerName': _buyerName,
      'title': title,
      'description': '대표 운영 경험, 근무 인력 구성과 월간 비용을 제안해 주세요. 체험용 업무입니다.',
      'category': '인력파견',
      'region': '경기',
      'sector': 'private',
      'visibility': 'public',
      'status': status,
      'due': due.toIso8601String(),
      'invited': <String>[_operator, 'preview-rival'],
      'rubric': _rubric,
      'requirements': _requirements,
      'files': <_Data>[],
      'version': 1,
      'rubricVersion': 1,
      'updatedAt': _now(),
    });
    bids[id] = bid;
    return bid;
  }
}

_Data _savedSubmission(_Data proposal) => {
  ...proposal,
  'assessment': null,
  'aiEvaluation': null,
};

/// Uses demonstration records shared only among workspaces in the current tab.
class PreviewWorkspace extends Workspace {
  PreviewWorkspace(String role)
    : _role = role == 'operator' ? 'operator' : 'buyer',
      _directory = PreviewDirectory(role == 'operator' ? 'operator' : 'buyer'),
      _services = PreviewServices(role == 'operator' ? 'operator' : 'buyer'),
      super(token: _noToken) {
    _sync();
  }

  static final _shared = _PreviewData();
  final String _role;
  final PreviewDirectory _directory;
  final PreviewServices _services;
  late final _resources = PreviewResources(_role);
  late final _specialty = PreviewSpecialty(_role);
  late final _reviewer = PreviewSpecialty('reviewer');
  late final _account = PreviewAccount(_role);

  void resetAccount() => _account.resetAfterWithdrawal();

  _Data _directoryProfile(_Data item) {
    final summary = _specialty.publicSummary(
      item['id']?.toString() ?? _company,
    );
    return {
      ...item,
      'specialtyVerification': summary,
      'specialties': summary?['rows'] ?? [],
    };
  }

  _Data _directoryData(_Data data) => {
    ...data,
    for (final key in ['operators', 'sponsors', 'favorites'])
      if (data[key] is List)
        key: _rows(data[key]).map(_directoryProfile).toList(),
    if (data['profile'] is Map<String, dynamic>)
      'profile': _directoryProfile(data['profile']),
    if (data['promotion'] is Map<String, dynamic>)
      'promotion': _directoryProfile(data['promotion']),
  };
  bool _disposed = false;
  bool get _isBuyer => _role == 'buyer';
  String get _company => _isBuyer ? _buyer : _operator;
  String get _companyName => _isBuyer ? _buyerName : _operatorName;

  static Future<String> _noToken() async =>
      throw const WorkspaceError('체험 화면은 서버에 접속하지 않습니다.');

  void setInstantAccess(bool active) {
    _services.instantAccess = active;
    _directory.instantPromotion = active;
    _sync();
  }

  /// Applies only to the current example session.
  void setExampleEntitlements({bool? workPro, bool? promoPro}) {
    _services.setExampleEntitlements(workPro: workPro, promoPro: promoPro);
    _sync();
  }

  @override
  Future<void> refresh() async => _sync();

  String _status(_PreviewBid bid) {
    final status = _id(bid.rfp['status']);
    final deadline = DateTime.tryParse(_id(bid.rfp['due']));
    return status == 'open' &&
            deadline != null &&
            !deadline.isAfter(DateTime.now())
        ? 'review'
        : status;
  }

  bool _mayRead(_PreviewBid bid) {
    if (_isBuyer) return bid.rfp['buyerId'] == _buyer;
    return bid.rfp['status'] != 'draft' &&
        (_ids(bid.rfp['invited']).contains(_operator) ||
            bid.proposals.containsKey(_operator) ||
            (bid.rfp['visibility'] == 'public' && _status(bid) == 'open'));
  }

  bool _hasRelatedRfp(String operator) =>
      _isBuyer &&
      _shared.bids.values.any(
        (bid) =>
            bid.rfp['buyerId'] == _buyer &&
            ['open', 'review'].contains(_status(bid)) &&
            (_ids(bid.rfp['invited']).contains(operator) ||
                bid.proposals[operator]?['status'] == 'submitted'),
      );

  _Data _rfpView(_PreviewBid bid) => {
    ...bid.rfp,
    'effectiveStatus': _status(bid),
    'invited': _isBuyer
        ? _ids(bid.rfp['invited'])
        : _ids(bid.rfp['invited']).where((id) => id == _company).toList(),
    if (_isBuyer) ...{
      'invitedCount': _ids(bid.rfp['invited']).length,
      'submittedCount': bid.proposals.values
          .where((item) => _number(item['revision']) > 0)
          .length,
    },
    if (!_isBuyer) 'selectedOperatorId': null,
  };

  _Data _proposalView(_Data value, _PreviewBid bid) {
    final result = Map<String, dynamic>.from(value);
    if (_isBuyer) {
      result.remove('draft');
      if (!_services.workPro) result.remove('aiEvaluation');
    } else {
      result.remove('assessment');
      result.remove('aiEvaluation');
      result['selected'] = bid.rfp['selectedOperatorId'] == _operator;
    }
    return result;
  }

  _Data _detail(String id) {
    final bid = _shared.bids[id];
    if (bid == null || !_mayRead(bid)) {
      throw const WorkspaceError('열람할 수 있는 예시 입찰을 찾을 수 없습니다.');
    }
    final own = bid.proposals[_operator];
    return {
      'rfp': _rfpView(bid),
      'proposals': _isBuyer
          ? bid.proposals.values
                .where((item) => item['status'] == 'submitted')
                .map((value) => _proposalView(value, bid))
                .toList()
          : [if (own != null) _proposalView(own, bid)],
      'questions': [
        for (final item in bid.questions)
          if (_isBuyer ||
              item['operatorId'] == _operator ||
              (item['visibility'] == 'public' && item['answer'] != null))
            {...item, 'own': item['operatorId'] == _operator},
      ],
      'history': [
        for (final item in bid.history.reversed)
          if (_isBuyer ||
              (item['buyerOnly'] != true &&
                  (item['operatorId'] == null ||
                      item['operatorId'] == _operator)))
            item,
      ],
    };
  }

  void _sync() {
    if (_disposed) return;
    if (!_isBuyer) {
      _directory.operatorPromotionActive = _services.promoSubscriptionActive;
    }
    final visible = _shared.bids.values.where(_mayRead).toList();
    data = {
      'preview': true,
      'instantAccess': _services.instantAccess,
      'role': _role,
      'orgId': _company,
      'orgName': _companyName,
      'admin': true,
      'platformAdmin': false,
      'workPro': _services.workPro,
      'promoPro': _services.promoPro,
      'directory': _directoryData(_directory.snapshot),
      'commerce': _services.commerceSnapshot,
      'rfps': visible.map(_rfpView).toList(),
      'tenderFavorites': _shared.favorites.toList(),
      'bidFolder': [
        if (!_isBuyer)
          for (final bid in visible)
            if (bid.proposals[_operator] case final proposal?)
              {
                'rfpId': bid.rfp['id'],
                'title': bid.rfp['title'],
                for (final key in [
                  'status',
                  'version',
                  'revision',
                  'updatedAt',
                  'submittedAt',
                ])
                  key: proposal[key],
              },
      ],
      'bidAlerts': [
        if (!_isBuyer)
          for (final bid in visible)
            if (_status(bid) == 'open' && _alertEnabled(bid))
              {
                'rfpId': bid.rfp['id'],
                'title': bid.rfp['title'],
                'due': bid.rfp['due'],
                'sector': bid.rfp['sector'],
                'message': '체험 알림',
              },
      ],
      'bidAlertSettings': {
        ..._shared.alerts,
        'privateEnabled':
            _services.workPro && _shared.alerts['privateEnabled'] == true,
      },
    };
    error = null;
    loading = false;
    notifyListeners();
  }

  bool _alertEnabled(_PreviewBid bid) {
    final category = _id(_shared.alerts['category']);
    if (category.isNotEmpty && !_id(bid.rfp['category']).contains(category)) {
      return false;
    }
    return bid.rfp['sector'] == 'public'
        ? _shared.alerts['publicEnabled'] == true
        : _services.workPro && _shared.alerts['privateEnabled'] == true;
  }

  @override
  Future<dynamic> act(
    String action, [
    Map<String, dynamic> input = const {},
  ]) async {
    if (_disposed) throw const WorkspaceError('체험 세션을 다시 열어 주세요.');
    if (action.startsWith('account.')) return _account.execute(action, input);
    if (action.startsWith('specialty.')) {
      const ownerActions = {
        'specialty.mine',
        'specialty.submit',
        'specialty.exampleFile',
      };
      final service = ownerActions.contains(action) || !_isBuyer
          ? _specialty
          : _reviewer;
      final result = await service.execute(action, input);
      if (action == 'specialty.review') _sync();
      return result;
    }
    if (action.startsWith('resources.')) {
      return _resources.execute(action, input);
    }
    if (action.startsWith('directory.')) {
      final result = await _directory.act(
        action,
        input,
        hasRelatedRfp: _hasRelatedRfp(_id(input['operatorId'])),
        promoPro: _services.promoPro,
      );
      if (!{'directory.search', 'directory.favoritesList'}.contains(action)) {
        _sync();
      }
      return result is Map<String, dynamic> ? _directoryData(result) : result;
    }
    if (action.startsWith('ai.') || action.startsWith('commerce.')) {
      final result = await _services.act(
        action,
        input,
        _detail,
        operators: _directory.operators.map(_directoryProfile).toList(),
      );
      if (action == 'ai.evaluate') {
        final bid = _shared.bids[_id(input['rfpId'])];
        final proposal = bid?.proposals[_id(input['operatorId'])];
        if (_isBuyer && bid?.rfp['buyerId'] == _buyer && proposal != null) {
          proposal['aiEvaluation'] = result;
        }
      }
      if (action != 'commerce.list') _sync();
      return result;
    }
    final result = _bidAction(action, input);
    if (!{
      'bids.detail',
      'bids.revisions',
      'bids.lookupOperator',
      'bids.download',
      'bids.export',
    }.contains(action)) {
      _sync();
    }
    return result;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _needBuyer() {
    if (!_isBuyer) throw const WorkspaceError('사용기업 체험에서 할 수 있습니다.');
  }

  void _needOperator() {
    if (_isBuyer) throw const WorkspaceError('운영기업 체험에서 할 수 있습니다.');
  }

  _Data _knownOperator(String id) {
    if (id == _operator) {
      return {'operatorId': _operator, 'name': _operatorName};
    }
    final item = _directory.operators
        .where((item) => item['id'] == id)
        .firstOrNull;
    if (item == null) throw const WorkspaceError('예시 운영기업을 찾을 수 없습니다.');
    return {'operatorId': id, 'name': item['name']};
  }

  void _event(
    _PreviewBid bid,
    String type,
    String summary, {
    String? operatorId,
  }) {
    bid.history.add({
      'id': _shared.next('event'),
      'type': type,
      'summary': summary,
      'at': _now(),
      'operatorId': ?operatorId,
      if (type == 'review') 'buyerOnly': true,
    });
  }

  List<_Data> _addFiles(dynamic value) {
    final docs = _rows(value);
    if (docs.length > 4) {
      throw const WorkspaceError('PDF를 최대 4개 첨부할 수 있습니다.');
    }
    for (final doc in docs) {
      final name = _id(doc['name']);
      final base64 = _id(doc['base64']);
      final bytes = base64.length <= 5592408 ? _decodeFile(base64) : null;
      if (!name.toLowerCase().endsWith('.pdf') ||
          bytes == null ||
          bytes.length > 4 * 1024 * 1024 ||
          bytes.length < 5 ||
          String.fromCharCodes(bytes.take(5)) != '%PDF-') {
        throw const WorkspaceError('4MB 이하의 PDF 파일을 선택해 주세요.');
      }
    }
    return [for (final doc in docs) _saveFile(doc)];
  }

  List<int>? _decodeFile(String value) {
    try {
      return base64Decode(value);
    } on FormatException {
      return null;
    }
  }

  _Data _saveFile(_Data item) {
    final fileId = _shared.next('file');
    final base64 = _id(item['base64']);
    _shared.files[fileId] = base64;
    return {
      'id': fileId,
      'name': _id(item['name']),
      'size': base64Decode(base64).length,
      'requirementId': item['requirementId'],
    };
  }

  List<_Data> _chooseFiles(_Data input, List<_Data> previous) {
    final loaded = _addFiles(input['files']);
    final retains = input['retainFileIds'];
    if (retains == null) return loaded.isEmpty ? previous : loaded;
    final retainedIds = _ids(retains);
    final retained = previous.where((item) => retainedIds.contains(item['id']));
    final result = [...retained, ...loaded];
    if (result.length > 4) {
      for (final item in loaded) {
        _shared.files.remove(item['id']);
      }
      throw const WorkspaceError('기존 파일과 신규 파일은 합계 4개 이하여야 합니다.');
    }
    return result;
  }

  void _updateRfp(_PreviewBid bid, _Data input) {
    final due = DateTime.tryParse(_id(input['due']));
    if (due == null || !due.isAfter(DateTime.now())) {
      throw const WorkspaceError('마감일을 현재 이후로 설정해 주세요.');
    }
    final rubric = _rows(input['rubric'] ?? bid.rfp['rubric']);
    final total = rubric.fold<int>(
      0,
      (sum, row) => sum + _number(row['weight']),
    );
    if (total != 100) throw const WorkspaceError('항목 배점의 합계는 100점이어야 합니다.');
    final invited = _ids(input['invited'] ?? bid.rfp['invited']);
    for (final operator in invited) {
      _knownOperator(operator);
    }
    final files = _chooseFiles(input, _rows(bid.rfp['files']));
    for (final field in [
      'title',
      'description',
      'category',
      'region',
      'sector',
      'visibility',
    ]) {
      if (input.containsKey(field)) bid.rfp[field] = _id(input[field]);
    }
    bid.rfp.addAll({
      'due': due.toUtc().toIso8601String(),
      'invited': invited.toSet().toList(),
      'rubric': rubric,
      'requirements': _rows(input['requirements'] ?? bid.rfp['requirements']),
      'files': files,
    });
  }

  _Data _submit(_PreviewBid bid, String action, _Data input) {
    _needOperator();
    final previous = bid.proposals[_operator] ?? <String, dynamic>{};
    final revisionDue = DateTime.tryParse(
      _id(_data(previous['revisionRequest'])['due']),
    );
    final window = revisionDue?.isAfter(DateTime.now()) ?? false;
    if (_status(bid) != 'open' && (!window || _status(bid) == 'closed')) {
      throw const WorkspaceError('제안 접수가 종료되었습니다.');
    }
    if (action == 'bids.withdraw' && previous['status'] != 'submitted') {
      throw const WorkspaceError('철회할 제출본이 없습니다.');
    }
    final version = _number(previous['version']) + 1;
    final contents = {
      'answers': _data(input['answers']),
      'notes': _id(input['notes']),
      'price': input['price'],
    };
    final item = <String, dynamic>{
      ...previous,
      'operatorId': _operator,
      'operatorName': _operatorName,
      'version': version,
      'updatedAt': _now(),
    };
    if (action == 'bids.draft') {
      item['status'] = previous['status'] ?? 'draft';
      item['draft'] = contents;
    } else if (action == 'bids.withdraw') {
      item['status'] = 'withdrawn';
      item['draft'] = null;
      item['revisionRequest'] = null;
      _event(bid, 'withdrawn', '예시 제안 철회', operatorId: _operator);
    } else {
      final files = _chooseFiles(input, _rows(previous['files']));
      for (final requirement in _rows(bid.rfp['requirements'])) {
        final key = _id(requirement['id']);
        if (requirement['required'] != true) continue;
        final met = requirement['kind'] == 'pdf'
            ? files.any((file) => file['requirementId'] == key)
            : _id(_data(contents['answers'])[key]).trim().isNotEmpty;
        if (!met) {
          final oldIds = _rows(
            previous['files'],
          ).map((row) => row['id']).toSet();
          for (final file in files.where(
            (row) => !oldIds.contains(row['id']),
          )) {
            _shared.files.remove(file['id']);
          }
          throw WorkspaceError('필수 요구사항을 확인해 주세요. ${requirement['label']}');
        }
      }
      item.addAll({
        ...contents,
        'files': files,
        'status': 'submitted',
        'revision': _number(previous['revision']) + 1,
        'submittedAt': _now(),
        'draft': null,
        'revisionRequest': null,
        'assessment': null,
        'aiEvaluation': null,
      });
      (bid.revisions[_operator] ??= []).add(_savedSubmission(item));
      _event(bid, 'submitted', '예시 제안서 제출', operatorId: _operator);
    }
    bid.proposals[_operator] = item;
    return {'proposal': _proposalView(item, bid)};
  }

  dynamic _bidAction(String action, _Data input) {
    if (action == 'bids.lookupOperator') {
      _needBuyer();
      return _knownOperator(_id(input['operatorId']));
    }
    if (action == 'bids.saveAlerts') {
      _needOperator();
      _shared.alerts.addAll({
        'publicEnabled': input['publicEnabled'] != false,
        'privateEnabled': _services.workPro && input['privateEnabled'] == true,
        'category': _id(input['category']),
      });
      return {'alertSettings': _shared.alerts};
    }
    if (action == 'bids.create') {
      _needBuyer();
      final id = _shared.next('rfp');
      final bid = _PreviewBid({
        'id': id,
        'buyerId': _buyer,
        'buyerName': _buyerName,
        'invited': <String>[],
        'status': 'draft',
        'version': 1,
        'rubricVersion': 1,
        'updatedAt': _now(),
      });
      _updateRfp(bid, input);
      _shared.bids[id] = bid;
      _event(bid, 'created', '입찰 초안 생성');
      return {'id': id, 'rfp': _rfpView(bid)};
    }

    final id = _id(input['rfpId']);
    final bid = _shared.bids[id];
    if (bid == null || !_mayRead(bid)) {
      throw const WorkspaceError('열람할 수 있는 예시 입찰을 찾을 수 없습니다.');
    }
    final operatorId = _isBuyer ? _id(input['operatorId']) : _operator;
    final proposal = bid.proposals[operatorId];
    switch (action) {
      case 'bids.detail':
        return _detail(id);
      case 'bids.favorite':
        _needOperator();
        final enabled = input['enabled'] != false;
        enabled ? _shared.favorites.add(id) : _shared.favorites.remove(id);
        return {'enabled': enabled};
      case 'bids.submit':
      case 'bids.draft':
      case 'bids.withdraw':
        return _submit(bid, action, input);
      case 'bids.revisions':
        return {
          'revisions': [
            for (final version
                in (bid.revisions[operatorId] ?? <_Data>[]).reversed)
              _proposalView(version, bid),
          ],
        };
      case 'bids.download':
        if (!_isBuyer &&
            input['operatorId'] != null &&
            input['operatorId'] != _operator) {
          throw const WorkspaceError('이 체험 세션에서 첨부한 파일을 찾을 수 없습니다.');
        }
        final revisions = bid.revisions[operatorId] ?? <_Data>[];
        final revision = input['revision'];
        final submission = revision == null
            ? proposal
            : revisions
                  .where((item) => item['revision'] == revision)
                  .firstOrNull;
        final available = input['operatorId'] == null && revision == null
            ? _rows(bid.rfp['files'])
            : _rows(submission?['files']);
        final file = available
            .where((item) => item['id'] == input['fileId'])
            .firstOrNull;
        final content = _shared.files[file?['id']];
        if (file == null || content == null) {
          throw const WorkspaceError('이 체험 세션에서 첨부한 파일을 찾을 수 없습니다.');
        }
        return {'name': file['name'], 'base64': content};
      case 'bids.export':
        _needBuyer();
        if (!_services.workPro) {
          throw const WorkspaceError('업무 구독 체험에서 확인할 수 있습니다.');
        }
        return {'filename': 'RIFIT-체험-심사-보고서.csv', 'csv': _csv(bid)};
      case 'bids.question':
        _needOperator();
        if (_status(bid) != 'open') {
          throw const WorkspaceError('접수 중인 입찰에만 질문할 수 있습니다.');
        }
        final question = _shared.next('question');
        bid.questions.add({
          'id': question,
          'operatorId': _operator,
          'text': _id(input['text']),
          'visibility': input['visibility'] ?? 'public',
          'createdAt': _now(),
        });
        return {'id': question};
      case 'bids.answer':
        _needBuyer();
        final question = bid.questions
            .where((item) => item['id'] == input['questionId'])
            .firstOrNull;
        if (question == null) throw const WorkspaceError('질문이 없습니다.');
        question.addAll({'answer': _id(input['text']), 'answeredAt': _now()});
        return {'id': question['id']};
      case 'bids.review':
      case 'bids.requestRevision':
        _needBuyer();
        if (proposal == null ||
            _status(bid) != 'review' ||
            proposal['status'] != 'submitted') {
          throw const WorkspaceError('심사 중인 제출본을 선택해 주세요.');
        }
        if (action == 'bids.review') {
          final scores = _data(input['scores']);
          final total = scores.values.whereType<num>().fold<num>(
            0,
            (sum, score) => sum + score,
          );
          proposal['assessment'] = {
            'scores': scores,
            'total': total,
            'notes': _id(input['notes']),
            'updatedAt': _now(),
          };
        } else {
          proposal['revisionRequest'] = {
            'text': _id(input['text']),
            'due': input['due'],
            'requestedAt': _now(),
          };
        }
        proposal['version'] = _number(proposal['version']) + 1;
        _event(
          bid,
          action.split('.').last,
          action == 'bids.review' ? '심사 점수 확정' : '보완 요청 발송',
          operatorId: operatorId,
        );
        return {'proposal': _proposalView(proposal, bid)};
      default:
        return _buyerAction(bid, action, input, proposal);
    }
  }

  _Data _buyerAction(
    _PreviewBid bid,
    String action,
    _Data input,
    _Data? proposal,
  ) {
    _needBuyer();
    final status = _status(bid);
    String summary;
    switch (action) {
      case 'bids.update':
        if (status != 'draft') {
          throw const WorkspaceError('초안 상태에서만 변경할 수 있습니다.');
        }
        _updateRfp(bid, input);
        bid.rfp['rubricVersion'] = _number(bid.rfp['rubricVersion']) + 1;
        summary = '입찰 초안 수정';
      case 'bids.publish':
        if (status != 'draft') {
          throw const WorkspaceError('초안 상태에서만 게시할 수 있습니다.');
        }
        if (bid.rfp['visibility'] == 'invite' &&
            _ids(bid.rfp['invited']).isEmpty) {
          throw const WorkspaceError('초대할 운영기업을 지정해 주세요.');
        }
        bid.rfp['status'] = 'open';
        bid.rfp['publishedAt'] = _now();
        summary = '입찰 공고 게시';
      case 'bids.extend':
        final date = DateTime.tryParse(_id(input['due']));
        final previous = DateTime.tryParse(_id(bid.rfp['due']));
        if (bid.rfp['status'] != 'open' ||
            date == null ||
            previous == null ||
            !date.isAfter(previous) ||
            !date.isAfter(DateTime.now())) {
          throw const WorkspaceError('기존 마감일보다 늦은 일시를 선택해 주세요.');
        }
        bid.rfp['due'] = date.toUtc().toIso8601String();
        summary = '입찰 마감 연장';
      case 'bids.stage':
        final next = input['status'];
        if (!(status == 'open' && next == 'review') &&
            !(status == 'review' && next == 'closed') &&
            !(bid.rfp['status'] == 'open' && next == 'review')) {
          throw const WorkspaceError('현재 상태에서 변경할 수 없는 단계입니다.');
        }
        bid.rfp['status'] = next;
        summary = next == 'review' ? '접수 종료, 심사 시작' : '입찰 종료';
      case 'bids.invite':
        if (!['draft', 'open'].contains(status)) {
          throw const WorkspaceError('접수가 끝난 입찰입니다.');
        }
        final ids = _ids(input['operatorIds']);
        for (final id in ids) {
          _knownOperator(id);
        }
        bid.rfp['invited'] = {..._ids(bid.rfp['invited']), ...ids}.toList();
        summary = '운영기업 초대 목록 업데이트';
      case 'bids.select':
        if (status != 'review' || proposal?['status'] != 'submitted') {
          throw const WorkspaceError('심사 단계에서 제출한 운영기업을 선택해 주세요.');
        }
        bid.rfp['selectedOperatorId'] = proposal?['operatorId'];
        bid.rfp['status'] = 'closed';
        summary = '우선 협의 업체 선정';
      default:
        throw const WorkspaceError('이 기능은 실제 기업 로그인 후 사용할 수 있습니다.');
    }
    bid.rfp['version'] = _number(bid.rfp['version']) + 1;
    bid.rfp['updatedAt'] = _now();
    _event(bid, action.split('.').last, summary);
    return {'rfp': _rfpView(bid)};
  }

  String _csv(_PreviewBid bid) {
    String cell(dynamic input) {
      var value = _id(input);
      if (RegExp(r'^\s*[=+@-]').hasMatch(value)) value = "'$value";
      return '"${value.replaceAll('"', '""')}"';
    }

    final data = [
      ['구분', '운영기업', '제안액(원)', '심사 점수'],
      for (final row in bid.proposals.values.where(
        (row) => row['status'] == 'submitted',
      ))
        [
          '체험 예시',
          row['operatorName'],
          row['price'],
          _data(row['assessment'])['total'],
        ],
    ];
    return '\ufeff${data.map((row) => row.map(cell).join(',')).join('\r\n')}';
  }
}
