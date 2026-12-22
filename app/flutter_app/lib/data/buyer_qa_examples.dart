import '../company_summary/buyer_company_catalog.dart' show RevenueField;
import 'buyer_qa.dart';
import 'models.dart' show Json, WorkspaceException;

const buyerQaExampleStore = BuyerQaStore(_readExamples);

final _exampleDay = DateTime.utc(2026, 12, 20).millisecondsSinceEpoch;

const _examples = {
  'qa-example-warehouse-peak': _Example(
    field: RevenueField.logistics,
    topic: BuyerQaTopic.selection,
    title: '물류센터 운영사를 고를 때 성수기 대응은 어떻게 확인하시나요?',
    situation: '출고가 특정 행사 기간에 몰리는 물류센터의 운영사를 비교하고 있습니다.',
    question: '제안서에 어떤 자료를 요청하면 성수기 운영 능력을 객관적으로 비교할 수 있을까요?',
    answer:
        '같은 예상 물량과 출고 마감 조건을 주고 시간대별 인력 배치와 추가 인력 투입 시점을 받았습니다. '
        '평시 자료와 성수기 자료를 나눠 출고 준수율과 오출고율을 같은 기간·기준으로 비교했습니다.',
  ),
  'qa-example-line-defects': _Example(
    field: RevenueField.manufacturing,
    topic: BuyerQaTopic.operations,
    title: '생산라인 외주 운영에서 불량 원인은 어떤 방식으로 기록하시나요?',
    situation: '생산 보조와 검사 업무는 운영사가 맡고, 설비와 자재는 발주사가 관리합니다.',
    question: '불량이 발생했을 때 원인 확인이 늦어지지 않도록 일지를 어떻게 구성하시나요?',
    answer:
        '발견 시각과 공정, 작업 단위, 발생 수량을 먼저 남기고 원인은 확인 뒤에 입력하도록 했습니다. '
        '설비·자재·작업 중 어디에서 발생했는지 양측이 교대 때 검토하고, 원인 미확인 건은 열린 상태로 관리했습니다.',
  ),
  'qa-example-retail-handoff': _Example(
    field: RevenueField.retail,
    topic: BuyerQaTopic.transition,
    title: '매장 운영사를 교체할 때 재고와 반품은 어떻게 인계하시나요?',
    situation: '월말에 매장 운영사가 교체되는데, 입고는 됐지만 시스템에 아직 반영되지 않은 상품과 진행 중인 반품이 있습니다.',
    question: '인수인계 때 재고 차이나 미처리 반품이 빠지지 않도록 어떤 절차를 쓰셨나요?',
    answer:
        '기준 시각을 정해 양측 담당자가 실재고를 함께 확인했습니다. '
        '전산 미반영 입고와 미처리 반품을 별도 목록으로 만들고, 건별 담당자와 처리 기한을 붙여 다음 주에 종결 여부를 점검했습니다.',
  ),
  'qa-example-facilities-shifts': _Example(
    field: RevenueField.facilities,
    topic: BuyerQaTopic.labor,
    title: '시설관리 위탁에서 야간 결원 대응은 어떻게 점검하시나요?',
    situation: '한 사업장에서 야간 순찰과 긴급 출동 요청이 같은 시간대에 들어오는 경우가 있습니다.',
    question: '야간 결원이나 업무가 겹치는 상황을 대비해 운영사와 어떤 항목을 확인하시나요?',
    answer:
        '운영사에 대체 인력 호출 순서와 기준 시간을 요청했습니다. '
        '순찰과 긴급 출동이 겹치는 상황을 정해 누구에게 어떻게 연락하고 각 업무의 처리 결과를 어디에 남기는지 함께 점검했습니다.',
  ),
  'qa-example-reception-queue': _Example(
    field: RevenueField.healthcare,
    topic: BuyerQaTopic.operations,
    title: '병원 접수 지원의 대기시간은 어떤 단위로 관리하시나요?',
    situation: '오전 첫 진료 시간에 접수 요청이 몰리고, 일부는 추가 안내나 서류 확인이 필요합니다.',
    question: '월평균만으로는 혼잡 시간대가 잘 보이지 않습니다. 실제로 도움이 된 지표가 있나요?',
    answer:
        '30분 단위로 접수 건수와 대기시간 중앙값을 봤고, 오래 기다린 사례를 놓치지 않도록 90백분위도 함께 확인했습니다. '
        '추가 안내가 필요한 건은 일반 접수와 구분했고, 회의에는 개인을 식별할 수 없는 건수와 시간만 사용했습니다.',
  ),
};

String _searchText(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

Future<Json> _readExamples(Json request) async {
  switch (request['action']) {
    case 'list':
      final title = _searchText(request['title'] as String? ?? '');
      final topic = request['topic'];
      final status = request['status'];
      return {
        'rows': [
          if (request['cursor'] == null && status != BuyerQaStatus.waiting.name)
            for (final entry in _examples.entries)
              if ((topic == null || entry.value.topic.name == topic) &&
                  _searchText(entry.value.title).contains(title))
                entry.value.row(entry.key),
        ],
        'next': null,
      };
    case 'thread':
      final id = request['questionId'] as String;
      final example = _examples[id];
      if (example == null) {
        throw const WorkspaceException('공개 예시에서 질문을 찾을 수 없습니다.');
      }
      return {
        'question': {
          ...example.row(id),
          'situation': example.situation,
          'question': example.question,
        },
        'replies': [
          if (request['cursor'] == null)
            {
              'id': 'sample-answer',
              'text': example.answer,
              'nickname': '예시 답변',
              'createdAt': _exampleDay,
              'version': 1,
              'canEdit': false,
            },
        ],
        'next': null,
      };
    default:
      throw const WorkspaceException('공개 예시는 읽기만 할 수 있습니다.');
  }
}

class _Example {
  const _Example({
    required this.field,
    required this.topic,
    required this.title,
    required this.situation,
    required this.question,
    required this.answer,
  });

  final RevenueField field;
  final BuyerQaTopic topic;
  final String title, situation, question, answer;

  Json row(String id) => {
    'id': id,
    'title': title,
    'field': field.name,
    'topic': topic.name,
    'nickname': '예시 질문',
    'createdAt': _exampleDay,
    'replyCount': 1,
    'version': 1,
    'canEdit': false,
  };
}
