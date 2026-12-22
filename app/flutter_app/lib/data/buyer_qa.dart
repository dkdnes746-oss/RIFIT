import 'dart:math';

import '../company_summary/buyer_company_catalog.dart';
import 'models.dart';

const buyerQaPath = '/work/buyer/buyerCommunity';
const buyerQaFields = [
  RevenueField.logistics,
  RevenueField.manufacturing,
  RevenueField.retail,
  RevenueField.contactCenter,
  RevenueField.facilities,
  RevenueField.healthcare,
];

abstract interface class QaTopic {
  String get key;
  String get label;
}

enum BuyerQaTopic implements QaTopic {
  selection('도입·업체 선정'),
  operations('운영·품질'),
  labor('인력·노무'),
  transition('계약 종료·인수인계');

  const BuyerQaTopic(this.label);
  @override
  final String label;

  @override
  String get key => name;
}

enum BuyerQaStatus {
  all('전체'),
  waiting('답변 대기'),
  answered('답변 있음');

  const BuyerQaStatus(this.label);
  final String label;
}

class BuyerQaFilter {
  const BuyerQaFilter({
    this.title = '',
    this.topic,
    this.status = BuyerQaStatus.all,
    this.path = buyerQaPath,
    this.publicPreview = false,
  });

  factory BuyerQaFilter.fromUri(
    Uri uri, {
    String path = buyerQaPath,
    List<QaTopic> topics = BuyerQaTopic.values,
    bool publicPreview = false,
  }) => BuyerQaFilter(
    path: path,
    publicPreview: publicPreview,
    title: uri.queryParameters['q'] ?? '',
    topic: topics
        .where((topic) => topic.key == uri.queryParameters['topic'])
        .firstOrNull,
    status:
        BuyerQaStatus.values.asNameMap()[uri.queryParameters['status']] ??
        BuyerQaStatus.all,
  );

  final String title;
  final QaTopic? topic;
  final String path;
  final bool publicPreview;
  final BuyerQaStatus status;

  bool get active =>
      title.trim().isNotEmpty || topic != null || status != BuyerQaStatus.all;

  Uri location({String? questionId}) {
    final parameters = {
      if (publicPreview) 'view': 'public',
      if (title.trim().isNotEmpty) 'q': title.trim(),
      'topic': ?topic?.key,
      if (status != BuyerQaStatus.all) 'status': status.name,
      'question': ?questionId,
    };
    return Uri(
      path: path,
      queryParameters: parameters.isEmpty ? null : parameters,
    );
  }
}

String newBuyerQaId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class BuyerQaQuestion {
  BuyerQaQuestion.fromJson(Json json, {required List<QaTopic> topics})
    : id = json['id'] as String,
      title = json['title'] as String,
      field = RevenueField.values.asNameMap()[json['field']],
      topic = topics.firstWhere((topic) => topic.key == json['topic']),
      situation = json['situation'] as String? ?? '',
      question = json['question'] as String? ?? '',
      nickname = json['nickname'] as String? ?? '',
      createdAt = (json['createdAt'] as num?)?.toInt(),
      replyCount = (json['replyCount'] as num).toInt(),
      version = (json['version'] as num).toInt(),
      canEdit = json['canEdit'] == true,
      isExample = json['isExample'] == true;

  final String id, title, situation, question, nickname;
  final RevenueField? field;
  final QaTopic topic;
  final int? createdAt;
  final int replyCount, version;
  final bool canEdit, isExample;
}

class BuyerQaReply {
  BuyerQaReply.fromJson(Json json)
    : id = json['id'] as String,
      text = json['text'] as String,
      nickname = json['nickname'] as String? ?? '',
      createdAt = (json['createdAt'] as num?)?.toInt(),
      version = (json['version'] as num).toInt(),
      canEdit = json['canEdit'] == true;

  final String id, text, nickname;
  final int? createdAt;
  final int version;
  final bool canEdit;
}

typedef BuyerQaPage = ({List<BuyerQaQuestion> rows, Json? next});
typedef BuyerQaThread = ({
  BuyerQaQuestion question,
  List<BuyerQaReply> replies,
  Json? next,
});

Json? _cursor(Object? value) => value is Map ? Json.from(value) : null;

class BuyerQaStore {
  const BuyerQaStore(this.call, {this.topics = BuyerQaTopic.values});
  final Future<Json> Function(Json body) call;
  final List<QaTopic> topics;

  Future<BuyerQaPage> list(BuyerQaFilter filter, {Json? cursor}) async {
    final result = await call({
      'action': 'list',
      'title': filter.title,
      'topic': ?filter.topic?.key,
      'status': filter.status.name,
      'cursor': ?cursor,
    });
    return (
      rows: [
        for (final row in result['rows'] as List)
          BuyerQaQuestion.fromJson(Json.from(row as Map), topics: topics),
      ],
      next: _cursor(result['next']),
    );
  }

  Future<BuyerQaThread> thread(String id, {Json? cursor}) async {
    final result = await call({
      'action': 'thread',
      'questionId': id,
      'cursor': ?cursor,
    });
    return (
      question: BuyerQaQuestion.fromJson(
        Json.from(result['question'] as Map),
        topics: topics,
      ),
      replies: [
        for (final row in result['replies'] as List)
          BuyerQaReply.fromJson(Json.from(row as Map)),
      ],
      next: _cursor(result['next']),
    );
  }

  Future<void> saveQuestion(
    String id, {
    int? version,
    required Json draft,
  }) async {
    await call({
      ...draft,
      'action': version == null ? 'addQuestion' : 'editQuestion',
      'questionId': id,
      'version': ?version,
    });
  }

  Future<void> saveReply(
    String questionId,
    String replyId,
    String text, {
    int? version,
  }) async {
    await call({
      'action': version == null ? 'addReply' : 'editReply',
      'questionId': questionId,
      'replyId': replyId,
      'text': text,
      'version': ?version,
    });
  }

  Future<void> remove(String questionId, int version, {String? replyId}) async {
    await call({
      'action': replyId == null ? 'deleteQuestion' : 'deleteReply',
      'questionId': questionId,
      'replyId': ?replyId,
      'version': version,
    });
  }
}
