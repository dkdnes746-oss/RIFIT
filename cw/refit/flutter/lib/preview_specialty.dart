import 'dart:convert';

const _operator = 'preview-operator';
const _operatorName = '한결 인력운영 (예시)';
const _maxPdfBytes = 4 * 1024 * 1024;
const _maxWon = 9007199254740991;
const _fields = {'고객센터 운영', '채용대행', '급여·인사관리', '현장·물류 운영', 'IT·백오피스', '기타 서비스'};

typedef _Data = Map<String, dynamic>;

/// The public preview stores evidence and decisions in the current tab only.
class PreviewSpecialty {
  PreviewSpecialty(this.role);

  final String role;
  static final _state = _SampleRecords();

  Map<String, dynamic>? publicSummary(String operatorId) {
    final summary = _state.summaries[operatorId];
    return summary == null ? null : _copy(summary);
  }

  dynamic execute(String action, Map<String, dynamic> input) {
    if (role == 'operator') {
      switch (action) {
        case 'specialty.mine':
          final latest = _state.latest(_operator);
          return latest == null ? null : _operatorView(latest.data);
        case 'specialty.submit':
          return _submit(input);
        case 'specialty.exampleFile':
          return {
            'name': 'RIFIT-검증증빙-예시.pdf',
            'base64': _samplePdf([
              ('Customer center', 5400),
              ('Recruitment', 1800),
              ('Payroll', 1600),
            ]),
          };
      }
    } else if (role == 'reviewer') {
      switch (action) {
        case 'specialty.queue':
          return {
            'items': [
              for (final revisions in _state.records.values)
                if (revisions.last.data['status'] == 'submitted')
                  {
                    for (final key in [
                      'id',
                      'operatorId',
                      'orgName',
                      'year',
                      'status',
                      'claimedField',
                      'revision',
                    ])
                      key: revisions.last.data[key],
                  },
            ],
            'nextCursor': null,
          };
        case 'specialty.detail':
          return _copy(_find(input).data);
        case 'specialty.download':
          return _download(input);
        case 'specialty.dartRevenue':
          return _dartRevenue(input);
        case 'specialty.review':
          return _review(input);
      }
    }
    throw StateError('현재 체험 역할에서 사용할 수 없는 검증 기능입니다.');
  }

  _Data _submit(_Data input) {
    final requestId = _required(input['requestId'], '요청 번호', 128);
    final year = _year(input['year']);
    final claimedField = _field(input['claimedField']);
    final corpCode = _corpCode(input['corpCode'], required: false) ?? '';
    final projects = _projects(input['projects']);
    final file = _map(input['file']);
    final fileName = _required(file['name'], 'PDF 파일명', 180);
    final base64 = _required(
      file['base64'],
      'PDF 첨부',
      ((_maxPdfBytes + 2) ~/ 3) * 4,
    );
    final bytes = _decodePdf(base64);
    if (!fileName.toLowerCase().endsWith('.pdf') ||
        RegExp(r'[\x00-\x1f/\\]').hasMatch(fileName) ||
        bytes == null) {
      throw StateError('4MB 이하의 PDF 파일을 첨부해 주세요.');
    }
    final previousRequest = _state.requests[requestId];
    if (previousRequest != null) {
      final previous = previousRequest.data;
      if (previous['year'] != year ||
          previous['claimedField'] != claimedField ||
          previous['corpCode'] != corpCode ||
          previous['fileName'] != fileName ||
          previousRequest.base64 != base64 ||
          jsonEncode(previous['projects']) != jsonEncode(projects)) {
        throw StateError('같은 요청 번호로 다른 증빙을 제출할 수 없습니다.');
      }
      return _operatorView(previous);
    }
    final revisions = _state.records[_operator]!;
    final current = revisions.last.data;
    if (current['status'] == 'submitted') {
      throw StateError('심사 중인 제출본이 있습니다.');
    }
    if ((current['year'] as int) > year) {
      throw StateError('최근에 제출한 연도 이후의 자료를 선택해 주세요.');
    }
    final evidence = _Evidence({
      'id': _operator,
      'operatorId': _operator,
      'orgName': _operatorName,
      'year': year,
      'revision': revisions.length + 1,
      'status': 'submitted',
      'claimedField': claimedField,
      'corpCode': corpCode,
      'projects': projects,
      'fileName': fileName,
      'submittedAt': _now(),
      'note': '',
      'decision': null,
    }, base64);
    revisions.add(evidence);
    _state.requests[requestId] = evidence;
    return _copy(evidence.data);
  }

  _Data _review(_Data input) {
    final evidence = _find(input);
    final item = evidence.data;
    if (item['revision'] != input['revision'] ||
        item['status'] != 'submitted') {
      throw StateError('최신 제출본을 다시 열어 주세요.');
    }
    final status = input['status'];
    if (status != 'approved' && status != 'correction') {
      throw StateError('검토 결과를 선택해 주세요.');
    }
    final note = _optional(input['note'], '검토 메모', 1000) ?? '';
    final hiringNote = _optional(input['hiringNote'], '채용 대조 메모', 600) ?? '';
    final checkedAt = _now();
    if (status == 'correction') {
      if (note.isEmpty) throw StateError('보완할 사항을 입력해 주세요.');
      item.addAll({'status': status, 'note': note, 'decision': null});
      return _copy(item);
    }

    final totalWon = _whole(input['totalWon'], '기준 총매출', _maxWon);
    final source = input['source'];
    if (source != 'dart' && source != 'documents') {
      throw StateError('총매출 기준 자료를 선택해 주세요.');
    }
    final reference = _required(input['reference'], '기준 자료 출처', 600);
    if (source == 'dart' &&
        (evidence.dartRevenue?['totalWon'] != totalWon ||
            evidence.dartRevenue?['reference'] != reference)) {
      throw StateError('조회된 DART 매출액과 근거를 사용해 주세요.');
    }
    final projects = (item['projects'] as List).cast<_Data>();
    final indices = input['rowIndices'];
    if (indices is! List ||
        indices.any((i) => i is! int || i < 0 || i >= projects.length) ||
        indices.toSet().length != indices.length) {
      throw StateError('근거를 확인한 프로젝트를 선택해 주세요.');
    }
    final approved = indices.cast<int>().toList()..sort();
    final sums = <String, int>{};
    int verifiedWon = 0;
    for (final index in approved) {
      final row = projects[index];
      final field = row['field'] as String;
      final won = row['won'] as int;
      if (won > totalWon - verifiedWon) {
        throw StateError('확인된 프로젝트 매출의 합계가 총매출을 초과합니다.');
      }
      verifiedWon += won;
      sums.update(field, (previous) => previous + won, ifAbsent: () => won);
    }
    final fields = sums.entries.toList()
      ..sort(
        (a, b) => a.value == b.value
            ? a.key.compareTo(b.key)
            : b.value.compareTo(a.value),
      );
    final unclassified = totalWon - verifiedWon;
    final runnerUp = fields.length > 1 ? fields[1].value : 0;
    final leader =
        fields.isNotEmpty && fields.first.value > runnerUp + unclassified
        ? fields.first.key
        : null;
    final shares = _shares([
      for (final field in fields) field.value,
      unclassified,
    ], totalWon);
    final summary = <String, dynamic>{
      'year': item['year'],
      'status': leader == null ? 'unresolved' : 'verified',
      'leader': leader,
      'checkedAt': checkedAt,
      'rows': [
        for (final (index, field) in fields.indexed)
          {'name': field.key, 'share': shares[index]},
      ],
      'unclassifiedShare': shares.last,
    };
    item.addAll({
      'status': status,
      'note': note,
      'decision': {
        'totalWon': totalWon,
        'source': source,
        'reference': reference,
        'rowIndices': approved,
        'hiringNote': hiringNote,
        'publicSummary': summary,
      },
    });
    _state.summaries[item['operatorId'] as String] = summary;
    return _copy(item);
  }

  _Evidence _find(_Data input) {
    final operatorId = _required(input['operatorId'], '운영기업', 128);
    final latest = _state.latest(operatorId);
    if (latest == null) throw StateError('체험 검증 기록을 찾을 수 없습니다.');
    return latest;
  }

  _Data _download(_Data input) {
    final latest = _find(input);
    final requested = input['revision'];
    if (requested is! int ||
        requested < 1 ||
        requested > (latest.data['revision'] as int)) {
      throw StateError('검증 제출본을 찾을 수 없습니다.');
    }
    final evidence = _state.records[latest.data['operatorId']]![requested - 1];
    return {'name': evidence.data['fileName'], 'base64': evidence.base64};
  }

  _Data _dartRevenue(_Data input) {
    final evidence = _find(input);
    final latest = evidence.data;
    if (input['revision'] != latest['revision'] ||
        latest['status'] != 'submitted') {
      throw StateError('최신 제출본을 다시 열어 주세요.');
    }
    final code = _corpCode(latest['corpCode'])!;
    final year = latest['year'];
    final revenue = evidence.dartRevenue ??= {
      'totalWon': code == '00000001' ? 10000000000 : 100000000,
      'reference': 'DART 공시 조회 예시 · $code · $year년',
      'sourceLabel': 'OpenDART 공시 (예시)',
    };
    return _copy(revenue);
  }
}

class _Evidence {
  _Evidence(this.data, this.base64);
  final _Data data;
  final String base64;
  _Data? dartRevenue;
}

class _SampleRecords {
  final records = <String, List<_Evidence>>{};
  final summaries = <String, _Data>{};
  final requests = <String, _Evidence>{};

  _SampleRecords() {
    _seed(_operator, _operatorName, '현장·물류 운영', '채용대행', 66, 21);
    _seed('preview-rival', '새봄 운영파트너 (예시)', '고객센터 운영', 'IT·백오피스', 71, 19);
    _seed(
      'preview-works',
      '도담 현장운영 (예시)',
      '현장·물류 운영',
      '급여·인사관리',
      58,
      29,
      approved: false,
    );
  }

  _Evidence? latest(String operatorId) => records[operatorId]?.last;

  void _seed(
    String id,
    String orgName,
    String first,
    String second,
    int firstShare,
    int secondShare, {
    bool approved = true,
  }) {
    final year = _koreaYear - 1;
    final checkedAt = DateTime.utc(year + 1, 4, 1).toIso8601String();
    final summary = <String, dynamic>{
      'year': year,
      'status': 'verified',
      'leader': first,
      'checkedAt': checkedAt,
      'rows': [
        {'name': first, 'share': firstShare},
        {'name': second, 'share': secondShare},
      ],
      'unclassifiedShare': 100 - firstShare - secondShare,
    };
    final evidence = _Evidence({
      'id': id,
      'operatorId': id,
      'orgName': orgName,
      'year': year,
      'revision': 1,
      'status': approved ? 'approved' : 'submitted',
      'claimedField': first,
      'corpCode': '00000000',
      'projects': [
        for (final (field, share) in [
          (first, firstShare),
          (second, secondShare),
        ])
          {
            'field': field,
            'name': '$field 운영 (예시)',
            'won': share * 1000000,
            'contractPage': 1,
            'settlementPage': 2,
          },
      ],
      'fileName': 'RIFIT-검증증빙-예시.pdf',
      'submittedAt': checkedAt,
      'note': approved ? '예시 계약·정산 자료를 확인했습니다.' : '',
      'decision': approved
          ? {
              'totalWon': 100000000,
              'source': 'documents',
              'reference': '예시 매출 증빙 1쪽',
              'rowIndices': [0, 1],
              'publicSummary': summary,
            }
          : null,
    }, _samplePdf([('Project A', firstShare), ('Project B', secondShare)]));
    records[id] = [evidence];
    if (approved) summaries[id] = summary;
  }
}

List<_Data> _projects(dynamic value) {
  if (value is! List || value.isEmpty || value.length > 60) {
    throw StateError('프로젝트를 1개 이상 60개 이하로 제출해 주세요.');
  }
  return value.map((entry) {
    final row = _map(entry);
    return <String, dynamic>{
      'field': _field(row['field']),
      'name': _required(row['name'], '프로젝트명', 120),
      'won': _whole(row['won'], '프로젝트 매출', _maxWon),
      'contractPage': _whole(row['contractPage'], '계약서 쪽', 1000),
      'settlementPage': _whole(row['settlementPage'], '정산 자료 쪽', 1000),
    };
  }).toList();
}

String _field(dynamic value) {
  if (value is! String || !_fields.contains(value)) {
    throw StateError('제공된 분류에서 주력 분야를 선택해 주세요.');
  }
  return value;
}

_Data _map(dynamic value) {
  if (value is! Map<String, dynamic>) throw StateError('입력 형식을 확인해 주세요.');
  return value;
}

String _required(dynamic value, String label, int max) {
  final text = _optional(value, label, max);
  if (text == null) throw StateError('$label 항목을 입력해 주세요.');
  return text;
}

String? _optional(dynamic value, String label, int max) {
  if (value == null) return null;
  if (value is! String || value.trim().length > max) {
    throw StateError('$label 항목을 확인해 주세요.');
  }
  final text = value.trim();
  return text.isEmpty ? null : text;
}

int _whole(dynamic value, String label, int max) {
  if (value is! int || value < 1 || value > max) {
    throw StateError('$label 항목에 범위 내 숫자를 입력해 주세요.');
  }
  return value;
}

int get _koreaYear => DateTime.now().toUtc().add(const Duration(hours: 9)).year;
int _year(dynamic value) {
  final year = _whole(value, '신고 연도', _koreaYear);
  if (year < 2000) throw StateError('신고 연도를 확인해 주세요.');
  return year;
}

String? _corpCode(dynamic value, {bool required = true}) {
  final code = _optional(value, 'DART 고유번호', 8);
  if (code == null && !required) return null;
  if (code == null || !RegExp(r'^\d{8}$').hasMatch(code)) {
    throw StateError('DART 고유번호 8자리를 입력해 주세요.');
  }
  return code;
}

List<int>? _decodePdf(String value) {
  try {
    final bytes = base64Decode(value);
    if (bytes.length < 5 ||
        bytes.length > _maxPdfBytes ||
        String.fromCharCodes(bytes.take(5)) != '%PDF-') {
      return null;
    }
    return bytes;
  } on FormatException {
    return null;
  }
}

String _now() => DateTime.now().toUtc().toIso8601String();
_Data _copy(_Data input) => jsonDecode(jsonEncode(input)) as _Data;

_Data _operatorView(_Data input) {
  final view = _copy(input);
  (view['decision'] as _Data?)?.remove('hiringNote');
  return view;
}

List<double> _shares(List<int> amounts, int totalWon) {
  final denominator = BigInt.from(totalWon);
  final scaled = [
    for (final won in amounts) BigInt.from(won) * BigInt.from(1000),
  ];
  final tenths = [for (final won in scaled) (won ~/ denominator).toInt()];
  final rows = List<int>.generate(scaled.length, (index) => index)
    ..sort((a, b) {
      final rank = (scaled[b] % denominator).compareTo(scaled[a] % denominator);
      return rank == 0 ? a.compareTo(b) : rank;
    });
  final remaining = 1000 - tenths.reduce((a, b) => a + b);
  for (final row in rows.take(remaining)) {
    tenths[row]++;
  }
  return tenths.map((points) => points / 10).toList();
}

String _samplePdf(List<(String, int)> projects) {
  String pageContent(String document) {
    final contents = StringBuffer(
      'BT /F1 12 Tf 40 740 Td '
      '(RIFIT synthetic specialty evidence - $document) Tj ',
    );
    for (final (name, amount) in projects) {
      contents.write('0 -20 Td ($name: $amount million KRW) Tj ');
    }
    contents.write('ET');
    return contents.toString();
  }

  String page(int content) =>
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
      '/Resources << /Font << /F1 7 0 R >> >> /Contents $content 0 R >>';
  String stream(String drawing) =>
      '<< /Length ${drawing.length} >>\nstream\n$drawing\nendstream';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>',
    page(5),
    page(6),
    stream(pageContent('Contract')),
    stream(pageContent('Settlement')),
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final pdf = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (final (index, value) in objects.indexed) {
    offsets.add(pdf.length);
    pdf.write('${index + 1} 0 obj\n$value\nendobj\n');
  }
  final xref = pdf.length;
  final size = objects.length + 1;
  pdf.write('xref\n0 $size\n0000000000 65535 f \n');
  for (final offset in offsets) {
    pdf.write('${'$offset'.padLeft(10, '0')} 00000 n \n');
  }
  pdf.write(
    'trailer\n<< /Size $size /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
  );
  return base64Encode(ascii.encode(pdf.toString()));
}
