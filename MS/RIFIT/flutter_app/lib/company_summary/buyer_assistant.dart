import 'buyer_company_catalog.dart';
import 'buyer_comparison.dart';

const buyerAssistantTitle = '리핏 AI 도우미';
const buyerAssistantExamples = ['RFP는 어디서 등록해요?', 'A업체와 B업체 중 어디를 먼저 검토할까요?'];

enum AssistantDestination {
  companies,
  comparison,
  favorites,
  recommendation,
  rfpRegistration,
  rfpList,
  showroom,
  consulting,
}

typedef AssistantMenu = ({String label, String path, String action});
typedef AssistantMenus = Map<AssistantDestination, AssistantMenu>;
typedef AssistantComparison = ({
  List<ComparisonCompany> companies,
  RevenueField field,
});

class AssistantMessage {
  const AssistantMessage(this.text, {this.fromUser = false, this.destination});

  final String text;
  final bool fromUser;
  final AssistantDestination? destination;
}

class BuyerAssistantSession {
  final List<AssistantMessage> _messages = [];
  String draft = '';
  bool _awaitingRfpIntent = false;
  ({String scope, List<String> ids})? _comparison;
  bool _askedPriority = false;

  List<AssistantMessage> get messages => List.unmodifiable(_messages);

  void send(
    String input, {
    required AssistantMenus menus,
    required AssistantComparison? current,
  }) {
    final question = input.trim();
    if (question.isEmpty) return;
    final scope = current == null
        ? null
        : '${current.field.name}:${(current.companies.map((company) => company.id).toList()..sort()).join(',')}';
    if (_comparison?.scope != scope) {
      _comparison = null;
      _askedPriority = false;
    }
    _messages.add(AssistantMessage(question, fromUser: true));
    _messages.add(_reply(question, menus, current, scope));
  }

  AssistantMessage _reply(
    String question,
    AssistantMenus menus,
    AssistantComparison? current,
    String? scope,
  ) {
    final query = _compact(question);
    final asksRfp = _has(query, ['rfp', '제안요청서', '발주문서']);
    final asksTemplate = _has(query, ['양식', '템플릿', '작성본받', '표준워드']);
    final asksRegistration = _has(query, ['등록', '첨부', '새로', '작성', '올리']);
    final asksRecords = _has(query, [
      '목록',
      '등록본',
      '등록한',
      '등록했던',
      '이미',
      '다시',
      '찾',
    ]);
    final wasWaiting = _awaitingRfpIntent;
    _awaitingRfpIntent = false;
    if (asksRfp ||
        (wasWaiting && (asksTemplate || asksRegistration || asksRecords))) {
      final registration = menus[AssistantDestination.rfpRegistration];
      final records = menus[AssistantDestination.rfpList];
      if (registration == null || records == null) {
        return const AssistantMessage('현재 워크스페이스에서는 RFP 등록 화면을 이용할 수 없어요.');
      }
      if (asksTemplate) {
        return AssistantMessage(
          '${registration.label} 화면의 ‘RFP가 없다면’에서 ‘리핏 표준 RFP 양식 받기 (.docx)’를 누르세요. Word에서 편집한 뒤 작성본을 첨부할 수 있어요.',
          destination: AssistantDestination.rfpRegistration,
        );
      }
      if (asksRecords) {
        return AssistantMessage(
          '${records.label} 메뉴의 내 RFP 목록에서 등록한 제목을 눌러 문서와 첨부를 확인하세요.',
          destination: AssistantDestination.rfpList,
        );
      }
      if (asksRegistration) {
        return AssistantMessage(
          '${registration.label}에서 제목과 파일을 첨부한 뒤 등록할 수 있어요.',
          destination: AssistantDestination.rfpRegistration,
        );
      }
      if (!wasWaiting) {
        _awaitingRfpIntent = true;
        return const AssistantMessage(
          'RFP를 새로 등록하려는 건가요, 이미 등록한 문서를 찾으시는 건가요?',
        );
      }
      return AssistantMessage(
        '${records.label} 메뉴에서 새 등록과 기존 문서 목록을 확인할 수 있어요.',
        destination: AssistantDestination.rfpList,
      );
    }

    final direct = menus[AssistantDestination.comparison];
    if (_has(query, ['찜', '즐겨찾기', '저장한후보', '저장해둔기업'])) {
      final favorites = menus[AssistantDestination.favorites];
      if (favorites == null) {
        return const AssistantMessage('찜한 기업은 샘플 체험에서 불러올 수 있어요.');
      }
      return AssistantMessage(
        '${favorites.label}에서 ‘찜한 기업 불러오기’를 누르세요. 남은 비교 자리만큼 골라 ‘선택한 기업 추가’를 누르면 비교표에 반영돼요.',
        destination: AssistantDestination.favorites,
      );
    }
    final asksNavigation = _has(query, [
      '어디서',
      '어디에',
      '열어',
      '가는법',
      '어떻게',
      '메뉴',
      '이동',
      '보고싶',
    ]);
    if (asksNavigation ||
        !_has(query, ['중', '어디가', '해본', '나아', '낫', '더높', '더크'])) {
      final destination = switch (query) {
        _ when _has(query, ['직접선택', '업체비교어디', '비교표어디', '비교메뉴']) =>
          AssistantDestination.comparison,
        _ when _has(query, ['업체추천', '비교업체추천']) =>
          AssistantDestination.recommendation,
        _ when _has(query, ['기업요약', '기업정보', '기업검색']) =>
          AssistantDestination.companies,
        _ when _has(query, ['홍보관', '유료홍보', '홍보상세']) =>
          AssistantDestination.showroom,
        _ when _has(query, ['컨설팅', 'consulting']) =>
          AssistantDestination.consulting,
        _ => null,
      };
      final menu = menus[destination];
      if (menu != null) {
        return AssistantMessage(
          '${menu.label}에서 확인할 수 있어요.',
          destination: destination,
        );
      }
    }

    final metrics = _metrics(query, current?.field);
    final compared = _has(query, [
      '비교',
      '어디가',
      '어느업체',
      '어느회사',
      '나아',
      '낫',
      '유리',
      '우선검토',
      '둘중',
      '중누가',
      '가장',
      '더높',
      '더크',
      '매출',
      '수익',
      '실적',
      '업무경험',
    ]);
    final tasks = current == null ? const <String>[] : _tasks(query, current);
    final hours = _workHours(query);
    if (!compared &&
        metrics.isEmpty &&
        tasks.isEmpty &&
        hours.isEmpty &&
        !_pair.hasMatch(question.toLowerCase())) {
      return const AssistantMessage(
        '이 체험에서는 리핏 메뉴와 현재 비교표에 있는 수치·수행 실적을 안내할 수 있어요. RFP 양식, 찜한 기업 비교, 필요한 수행 업무처럼 구체적으로 물어보세요.',
      );
    }
    if (current == null || current.companies.length < 2 || scope == null) {
      return _chooseCompanies(direct);
    }

    final followUp = query.replaceFirst(
      RegExp(
        r'^(?:(?:그럼|그러면|그리고|이번현장은|이번발주는|이번에는|이번엔|우선|필수는|조건은|필요한업무는)[,·\s]*)+',
      ),
      '',
    );
    final relative =
        tasks.any((task) => followUp.startsWith(_compact(task))) ||
        (hours.isNotEmpty &&
            RegExp(r'^(?:주말|토요일|일요일|휴일|야간|심야|밤샘)').hasMatch(followUp)) ||
        const [
          '전사',
          '전체매출',
          '분야매출',
          '물류매출',
          '물류운영매출',
          '비중',
          '영업이익',
          '회사규모',
          '매출',
          '아직',
          '두업체',
          '두회사',
          '둘중',
        ].any(followUp.startsWith);
    final companies = _resolve(
      question,
      current,
      remembered: relative
          ? _comparison?.ids ??
                current.companies.map((company) => company.id).toList()
          : null,
    );
    if (companies == null || companies.length < 2) {
      return _chooseCompanies(direct);
    }
    final ids = companies.map((company) => company.id).toList()..sort();
    if (_comparison?.ids.join(',') != ids.join(',')) _askedPriority = false;
    _comparison = (scope: scope, ids: ids);

    if (_has(query, [
      '견적',
      '가격',
      '비용',
      '입찰적격',
      '자격요건',
      '고객후기',
      '검증등급',
      '수익성',
    ])) {
      return const AssistantMessage(
        '현재 비교표만으로는 그 조건을 확인할 수 없어 먼저 검토할 곳을 정하기 어려워요. 견적, 공고 요건 또는 분야별 손익 등 해당 근거를 먼저 확인하세요.',
      );
    }
    var withoutNames = query;
    for (final company in companies) {
      withoutNames = withoutNames.replaceAll(_compact(company.name), '');
    }
    final otherField = RevenueField.values
        .where(
          (field) =>
              field != current.field &&
              withoutNames.contains(_compact(field.label)),
        )
        .firstOrNull;
    if (otherField != null) {
      return AssistantMessage(
        '현재 비교 분야는 ${current.field.label}이에요. ${otherField.label}의 수치를 확인하려면 직접선택에서 분야를 바꿔 주세요.',
        destination: AssistantDestination.comparison,
      );
    }
    if (hours.isNotEmpty) {
      return _compareWork(companies, current.field, tasks, hours: hours);
    }
    if (tasks.isNotEmpty &&
        _has(query, ['경험', '필수', '중요', '실적', '필요', '우선', '해봤', '해본', '조건'])) {
      return _compareWork(companies, current.field, tasks);
    }
    if (metrics.isNotEmpty) {
      return _compareNumbers(companies, current.field, metrics);
    }
    if (tasks.isNotEmpty) {
      return _compareWork(companies, current.field, tasks);
    }
    if (_askedPriority) {
      return const AssistantMessage(
        '먼저 검토할 업체를 고르려면 필수 수행 업무나 비교할 재무 항목이 필요해요. 현재 표에서 확인할 수 있는 조건을 알려주세요.',
      );
    }
    _askedPriority = true;
    return AssistantMessage(
      query.contains('매출')
          ? '전사 매출액, 해당 분야 매출액, 전사 매출 중 분야 비중 중 어떤 항목을 우선 보시나요?'
          : current.field == RevenueField.logistics
          ? '이번 현장은 입고 검수 경험이 꼭 필요한가요, 아니면 다른 업무가 더 중요한가요?'
          : '이번 발주에서 꼭 확인해야 하는 수행 업무나 재무 항목은 무엇인가요?',
    );
  }

  AssistantMessage _chooseCompanies(AssistantMenu? direct) => AssistantMessage(
    '현재 비교표에서 확인할 수 있는 업체 2곳 이상을 골라 주세요. 이미 골랐다면 표에 표시된 업체 이름을 알려주세요.',
    destination: direct == null ? null : AssistantDestination.comparison,
  );
}

String _compact(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'\s+'), '');

bool _has(String text, Iterable<String> words) => words.any(text.contains);

List<String> _workHours(String query) {
  bool requested(RegExp pattern) => pattern
      .allMatches(query)
      .any(
        (match) =>
            !RegExp(r'^(?:은|는|이|가)?(?:말고|제외|빼고|필요없|필수가아니)')
                .hasMatch(query.substring(match.end)),
      );
  return [
    if (requested(RegExp(r'주말|토요일|일요일|휴일'))) '주말',
    if (requested(RegExp(r'야간|심야|밤샘'))) '야간',
  ];
}

final _sampleAlias = RegExp(r'^샘플\s+.+\s+([a-z])$', caseSensitive: false);
final _letter = RegExp(r'(?:^|[^a-z0-9])([a-z])(?=[^a-z0-9]|$)');
final _pair = RegExp(
  r'^(.+?)(?:\s+vs\.?\s+|\s*/\s*|와|과|랑|하고)\s*(.+?)\s+중(?:에서|에)?',
);

List<ComparisonCompany>? _resolve(
  String question,
  AssistantComparison comparison, {
  required List<String>? remembered,
}) {
  final companies = comparison.companies;
  final aliases = <String, List<ComparisonCompany>>{};
  for (final company in companies) {
    final alias = _sampleAlias
        .firstMatch(company.name)
        ?.group(1)
        ?.toLowerCase();
    if (alias != null) (aliases[alias] ??= []).add(company);
  }
  ComparisonCompany? exact(String value) {
    final name = _compact(
      value.replaceFirst(RegExp(r'^(그럼|그러면|혹시|이번에는)\s*'), ''),
    );
    final trimmed = name.replaceFirst(RegExp(r'(업체|회사|기업|사)$'), '');
    return companies
            .where((company) => _compact(company.name) == name)
            .firstOrNull ??
        companies
            .where((company) => _compact(company.name) == trimmed)
            .firstOrNull ??
        (aliases[trimmed]?.length == 1 ? aliases[trimmed]!.single : null);
  }

  final query = question.toLowerCase().trim();
  if (_pair.firstMatch(query) case final match?) {
    final first = exact(match.group(1)!);
    final second = exact(match.group(2)!);
    return first == null || second == null || first.id == second.id
        ? null
        : [first, second];
  }
  final letters = _letter
      .allMatches(query)
      .map((match) => match.group(1)!)
      .toSet();
  if (letters.any((letter) => aliases[letter]?.length != 1)) return null;
  final exacts = [
    for (final company in companies)
      if (letters.any((letter) => aliases[letter]!.single.id == company.id) ||
          RegExp('${RegExp.escape(_compact(company.name))}(?![a-z0-9])')
              .hasMatch(_compact(query)))
        company,
  ];
  if (exacts.isNotEmpty) return exacts;
  if (_has(_compact(query), ['선택한업체', '선택한기업', '현재비교', '이업체들', '세곳', '두곳'])) {
    return companies;
  }
  if (remembered != null) {
    return companies
        .where((company) => remembered.contains(company.id))
        .toList();
  }
  return null;
}

List<ComparisonMetric> _metrics(String query, RevenueField? field) => [
  if (_has(query, ['전사매출', '전체매출액', '총매출', '회사규모', '전사규모']))
    ComparisonMetric.sales,
  if (_has(query, ['영업이익률']))
    ComparisonMetric.margin
  else if (_has(query, ['영업이익']))
    ComparisonMetric.profit,
  if (_has(query, [
        '분야매출액',
        '물류매출액',
        '물류매출은',
        '물류운영매출액',
        '부문매출액',
        '${_compact(field?.label ?? '')}매출액',
      ]) &&
      !_has(query, ['분야매출액비중', '분야매출액의비중', '물류매출액비중', '물류매출액의비중']))
    ComparisonMetric.fieldSales,
  if (_has(query, ['비중', '매출에서차지', '몇퍼센트'])) ComparisonMetric.fieldShare,
];

List<String> _tasks(String query, AssistantComparison comparison) {
  final terms = {
    for (final company in comparison.companies)
      ...company.work[comparison.field] ?? const [],
    ...[
      '입고 검수',
      '피킹',
      '포장',
      '재고 관리',
      '출고',
      '검수',
      '반품',
      '배송',
      '통관',
      '냉동 보관',
      '냉장 보관',
      '재고 조사',
    ],
  }.toList()..sort((a, b) => _compact(b).length.compareTo(_compact(a).length));
  var remaining = query;
  final matches = <({int index, String task})>[];
  for (final task in terms) {
    final token = _compact(task);
    final index = remaining.indexOf(token);
    if (index < 0) continue;
    final end = index + token.length;
    final after = remaining.substring(end);
    if (!RegExp(r'^(?:은|는|이|가)?(?:말고|제외|빼고|필요없|필수가아니)').hasMatch(after)) {
      matches.add((index: index, task: task));
    }
    remaining = remaining.replaceAll(token, ' ' * token.length);
  }
  matches.sort((a, b) => a.index.compareTo(b.index));
  return matches.map((item) => item.task).toList();
}

AssistantMessage _compareWork(
  List<ComparisonCompany> companies,
  RevenueField field,
  List<String> tasks, {
  List<String> hours = const [],
}) {
  final evidence = [
    for (final company in companies)
      (
        company: company,
        confirmed: tasks
            .where(
              (task) =>
                  company.project?.trim().isNotEmpty == true &&
                  (company.work[field] ?? const []).any(
                    (known) => _compact(known) == _compact(task),
                  ),
            )
            .toList(),
      ),
  ];
  final fullyMatched = evidence
      .where((item) => item.confirmed.length == tasks.length)
      .toList();
  final start = switch (fullyMatched.length) {
    _ when hours.isNotEmpty =>
      '현재 비교표에서 ${hours.join('·')} 운영 시간대를 확인할 수 없어 추천을 보류해요.',
    0 => '필수 업무를 모두 확인할 수 있는 업체가 없어 추천을 보류해요.',
    1 =>
      '${tasks.join('·')} 업무가 모두 필수라면, 표에서 확인된 실적을 기준으로 ${fullyMatched.single.company.name}부터 검토하세요.',
    _ => '여러 업체에서 필수 업무 사례가 확인돼요. 현재 표만으로는 한 곳을 우선하기 어려워요.',
  };
  final detail = [
    for (final item in evidence)
      '${item.company.name} · '
              '${item.confirmed.isEmpty ? '' : '${item.confirmed.join('·')} 수행 사례가 있어요. '}'
              '${item.confirmed.length == tasks.length ? '' : '${tasks.where((task) => !item.confirmed.contains(task)).join('·')} 미확인. '}'
              '${hours.isEmpty ? '' : '${hours.join('·')} 운영 시간 미확인.'}'
          .trimRight(),
  ].join('\n');
  return AssistantMessage(
    '$start\n\n근거\n$detail\n\n아직 확인할 것\n'
    '${hours.isEmpty ? '실적증명서에서 실제 수행 범위와 현장 규모를 대조하고, 현장별 인력 배치표를 받아 보세요.' : '${hours.join('·')} 시간대에 해당 업무를 수행한 이력과 교대별 인력 배치표를 확인하세요.'}',
  );
}

AssistantMessage _compareNumbers(
  List<ComparisonCompany> companies,
  RevenueField field,
  List<ComparisonMetric> metrics,
) {
  final groups = <String>[];
  final leadersByMetric = <String>[];
  for (final metric in metrics) {
    final rows = [
      for (final company in companies)
        (
          company: company,
          cell: metric.read(company, field),
          differentYear: metric.differentYear(company, field),
        ),
    ];
    final label = switch (metric) {
      ComparisonMetric.sales => '전사 매출액',
      ComparisonMetric.fieldSales => '${field.label} 매출액',
      ComparisonMetric.fieldShare => '전사 매출 중 ${field.label} 비중',
      _ => metric.label,
    };
    var result = '같은 기준의 수치가 모두 확인되기 전까지 우열을 정하기 어려워요.';
    if (rows.every(
      (row) =>
          !row.differentYear &&
          !row.cell.differentScope &&
          row.cell.amount != null,
    )) {
      final highest = rows
          .map((row) => row.cell.amount!)
          .reduce((a, b) => a > b ? a : b);
      final leaders = rows.where((row) => row.cell.amount == highest).toList();
      final names = leaders.map((row) => row.company.name).join('·');
      result = leaders.length == 1 ? '$names의 수치가 가장 높아요.' : '$names의 수치가 같아요.';
      if (leaders.length == 1) leadersByMetric.add('$label · $names');
    }
    groups.add(
      [
        '$label · $comparisonYear년 별도',
        for (final row in rows)
          '${row.company.name} · ${row.differentYear ? '미확인 (기준연도 다름)' : metric.display(row.cell, includeAmountUnit: true)}',
        result,
      ].join('\n'),
    );
  }
  final start = leadersByMetric.isEmpty
      ? '동일 기준의 수치가 부족하거나 같아 추천을 보류해요.'
      : '우선 확인할 항목별 최고 수치예요. ${leadersByMetric.join(', ')}.';
  return AssistantMessage(
    '$start\n\n근거\n${groups.join('\n\n')}\n\n아직 확인할 것\n같은 연도와 회계 범위의 자료를 대조하세요. 분야 매출 비중과 수익성·수행 역량은 별도로 확인해야 해요.',
  );
}
