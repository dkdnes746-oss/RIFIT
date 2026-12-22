import 'buyer_qa.dart';
import 'dart_company_profile.dart' show dartRows;
import 'models.dart';
import 'workspace_preview_storage.dart';

enum VendorQaTopic implements QaTopic {
  bids('입찰·RFP'),
  labor('인사·노무'),
  operations('현장 운영'),
  clients('계약·거래처 관리'),
  business('영업·기업 경영'),
  general('자유 Q&A');

  const VendorQaTopic(this.label);

  @override
  final String label;

  @override
  String get key => name;
}

final _preview = _VendorQaPreview();
final vendorQaPreviewStore = BuyerQaStore(
  _preview.call,
  topics: VendorQaTopic.values,
);

const _examples = [
  (
    id: 'vendor-qa-example-bids',
    topic: VendorQaTopic.bids,
    title: '신규 BPO 기업은 입찰 참여 실적이 부족할 때 어떻게 준비하시나요?',
    body: '공고가 요구하는 수행 실적의 범위와 제출할 수 있는 증빙을 어떤 순서로 확인하시나요?',
  ),
  (
    id: 'vendor-qa-example-labor',
    topic: VendorQaTopic.labor,
    title: '아웃소싱 현장의 갑작스러운 인력 결원은 어떻게 대응하시나요?',
    body: '교대 직전에 결원이 생기면 대체 인력 배치와 현장 공유를 어떻게 나누어 처리하시나요?',
  ),
  (
    id: 'vendor-qa-example-operations',
    topic: VendorQaTopic.operations,
    title: '신규 물류센터 운영을 시작할 때 가장 먼저 점검하는 사항은 무엇인가요?',
    body: '첫날 운영 전에 작업 동선, 출고 마감, 재고 인수 상태 중 무엇부터 보시나요?',
  ),
  (
    id: 'vendor-qa-example-clients',
    topic: VendorQaTopic.clients,
    title: '최저임금 인상에 따른 계약 단가 조정을 어떻게 협의하시나요?',
    body: '인건비 변경 영향을 거래처에 설명할 때 어떤 자료와 협의 일정을 준비하시나요?',
  ),
  (
    id: 'vendor-qa-example-business',
    topic: VendorQaTopic.business,
    title: '중소 BPO 기업이 신규 거래처를 확보하는 효과적인 방법은 무엇인가요?',
    body: '첫 미팅을 얻기 위해 업무 범위와 현장 대응 역량을 어떤 방식으로 보여주시나요?',
  ),
];

VendorQaTopic _topic(Object? key) =>
    VendorQaTopic.values.asNameMap()[key] ?? VendorQaTopic.general;

List<String> _comments(Json post) =>
    (post['comments'] as List? ?? const []).whereType<String>().toList();

Json _row(Json post) => {
  'id': post['id'],
  'title': post['title'],
  'topic': _topic(post['topic']).key,
  'createdAt': post['createdAt'],
  'question': post['body'],
  'replyCount': _comments(post).length,
  'version': 1,
  'isExample': post['isExample'] == true,
};

class _VendorQaPreview {
  // Use the same vendor-scoped key and post shape as the existing preview.
  final _storage = WorkspacePreviewStorage(CompanyRole.vendor);
  Future<void> _writes = Future.value();

  Future<Json> call(Json request) async {
    final action = request['action'];
    if (action == 'list' || action == 'thread') return _read(request);
    if (action != 'addQuestion' && action != 'addReply') {
      throw const WorkspaceException('지원하지 않는 작업입니다.');
    }
    final write = _writes.then((_) => _write(request));
    _writes = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }

  Future<Json> _read(Json request) async {
    await _writes;
    final data = await _storage.read('community');
    final posts = [
      ...dartRows(data['posts']),
      for (final sample in _examples)
        {
          'id': sample.id,
          'title': sample.title,
          'topic': sample.topic.key,
          'body': sample.body,
          'isExample': true,
        },
    ];
    if (request['action'] == 'list') {
      final title = (request['title'] as String? ?? '').trim().toLowerCase();
      final topic = request['topic'];
      final status = request['status'];
      return {
        'rows': [
          for (final post in posts)
            if ((topic == null || _topic(post['topic']).key == topic) &&
                (post['title'] as String).toLowerCase().contains(title) &&
                (status != BuyerQaStatus.waiting.name ||
                    _comments(post).isEmpty) &&
                (status != BuyerQaStatus.answered.name ||
                    _comments(post).isNotEmpty))
              _row(post),
        ],
      };
    }
    final id = request['questionId'];
    final post = posts.where((post) => post['id'] == id).firstOrNull;
    if (post == null) throw const WorkspaceException('질문을 찾을 수 없습니다.');
    return {
      'question': _row(post),
      'replies': [
        for (final (index, text) in _comments(post).indexed)
          {'id': '${id}-$index', 'text': text, 'version': 1},
      ],
    };
  }

  Future<Json> _write(Json request) async {
    final data = await _storage.read('community');
    final posts = [...dartRows(data['posts'])];
    final id = request['questionId'] as String;
    if (request['action'] == 'addQuestion') {
      if (posts.any((post) => post['id'] == id)) return {};
      posts.insert(0, {
        'id': id,
        'title': request['title'],
        'topic': _topic(request['topic']).key,
        'body': request['question'],
        'comments': [],
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
    } else {
      final index = posts.indexWhere((post) => post['id'] == id);
      if (index < 0) {
        throw const WorkspaceException('작성한 게시글에서만 답변을 등록할 수 있습니다.');
      }
      final post = posts[index];
      final replyId = request['replyId'] as String;
      final ids = (post['commentIds'] as List? ?? const []).whereType<String>();
      if (ids.contains(replyId)) return {};
      posts[index] = {
        ...post,
        'comments': [..._comments(post), request['text']],
        'commentIds': [...ids, replyId],
      };
    }
    await _storage.write('community', {...data, 'posts': posts});
    return {};
  }
}
