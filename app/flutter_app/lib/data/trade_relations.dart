import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../company_summary/buyer_company_catalog.dart';
import 'dart_company_profile.dart';
import 'models.dart' show Json, WorkspaceException;

const _localPreviewData = String.fromEnvironment(
  'REFIT_TRADE_RELATIONS_PREVIEW',
);

enum TradeEvidence {
  identityUnconfirmed('법인 미확인'),
  searchCandidate('검색목록 후보'),
  postingDetail('채용공고 원문 확인'),
  officialCase('기업 공개 사례'),
  contractConfirmed('계약 확인');

  const TradeEvidence(this.label);
  final String label;
}

const tradeFields = [
  RevenueField.logistics,
  RevenueField.manufacturing,
  RevenueField.retail,
  RevenueField.contactCenter,
  RevenueField.facilities,
  RevenueField.healthcare,
];

const tradePlatforms = {
  'supplier': '공급기업 제공',
  'jobkorea': '잡코리아',
  'saramin': '사람인',
  'albamon': '알바몬',
  'other': '기타 허용 자료',
};

const tradeChecks = {
  'usageAllowed': '공고를 저장하고 출처를 표시할 권한을 확인했습니다.',
  'publisherMatches': '공고 게시기업이 해당 공급기업과 일치합니다.',
  'namedCustomerAndRoles': '고객사의 실명과 두 회사의 역할이 명시돼 있습니다.',
  'specificWork': '해당 고객사에 제공하는 구체적인 업무가 명시돼 있습니다.',
};

String tradeFieldLabel(RevenueField? field) => field?.label ?? '분류 미확인';

abstract interface class TradeRelationsRepository {
  Future<List<TradeRelation>> approvedTradeRelations(String companyId);
}

class TradeRelation {
  const TradeRelation({
    required this.customerName,
    required this.field,
    required this.work,
    required this.evidence,
    required this.source,
    required this.postingId,
    required this.postedOn,
    this.customerLegalName,
    this.sources = const [],
  });

  factory TradeRelation.fromReview(Json row) {
    final sources = dartRows(row['sources']);
    final field = RevenueField.values.asNameMap()[row['field']];
    return TradeRelation(
      customerName: dartText(row['customerName'], '고객사 미확인'),
      field: tradeFields.contains(field) ? field : null,
      work: dartText(row['work'], '업무 확인 필요'),
      evidence: row['evidence'] == 'contract'
          ? TradeEvidence.contractConfirmed
          : TradeEvidence.postingDetail,
      source: null,
      postingId: dartText(row['id'], ''),
      postedOn: null,
      sources: sources,
    );
  }

  final String customerName;
  final String? customerLegalName;
  final RevenueField? field;
  final String work;
  final TradeEvidence evidence;
  final Uri? source;
  final String postingId;
  final String? postedOn;
  final List<Json> sources;

  String get displayName =>
      companyDisplayName(customerLegalName ?? customerName);

  String get fieldLabel => switch (field) {
    RevenueField.logistics => '물류 운영',
    RevenueField.manufacturing => '제조 운영',
    RevenueField.retail => '유통 운영',
    RevenueField.contactCenter => '컨택센터',
    RevenueField.facilities => '시설관리',
    RevenueField.healthcare => '의료 지원',
    _ => '분류 미확인',
  };
}

Future<List<TradeRelation>> loadPublishedTradeReferences(
  String companyId,
) async {
  if (!kIsWeb) return const [];
  final response = await http
      .get(Uri.base.resolve('/public-trade-references.json'))
      .timeout(const Duration(seconds: 6));
  if (response.statusCode == 404) return const [];
  if (response.statusCode != 200) {
    throw const WorkspaceException('거래업체 참고 자료를 불러오지 못했습니다.');
  }
  final data = dartMap(jsonDecode(utf8.decode(response.bodyBytes)));
  if (data['schema'] != 1) {
    throw const WorkspaceException('거래업체 참고 자료의 형식을 확인해 주세요.');
  }
  return parseTradeRelations(data, companyId: companyId);
}

List<TradeRelation> loadLocalTradeRelations(String companyId) {
  // The source excerpts are for review in a loopback preview only.
  if (_localPreviewData.isEmpty ||
      !const {'localhost', '127.0.0.1', '::1'}.contains(Uri.base.host)) {
    return const [];
  }
  return parseTradeRelations(
    jsonDecode(utf8.decode(base64Decode(_localPreviewData))),
    companyId: companyId,
  );
}

List<TradeRelation> parseTradeRelations(
  Object? data, {
  required String companyId,
}) {
  final raw = dartMap(data);
  final document = raw.containsKey('companies')
      ? dartMap(dartMap(raw['companies'])[companyId])
      : raw;
  if (document['companyId'] != companyId) return const [];
  final grouped = <(String, String), Map<Uri, TradeRelation>>{};
  for (final row in dartRows(document['postings'])) {
    final customerKey = dartText(row['customerKey'], '').trim();
    final workKey = dartText(row['workKey'], '').trim();
    final name = dartText(row['customerName'], '').trim();
    final work = dartText(row['work'], '').trim();
    final evidence = TradeEvidence.values.asNameMap()[row['evidence']];
    final source = _reviewSourceUri(dartText(row['url'], ''), evidence);
    if (row['publisherCompanyId'] != companyId ||
        customerKey.isEmpty ||
        workKey.isEmpty ||
        name.isEmpty ||
        work.isEmpty ||
        evidence == null ||
        source == null) {
      continue;
    }

    final field = RevenueField.values.asNameMap()[row['field']];
    final legalName = dartText(row['customerLegalName'], '').trim();
    final candidate = TradeRelation(
      customerName: name,
      customerLegalName:
          evidence != TradeEvidence.identityUnconfirmed && legalName.isNotEmpty
          ? legalName
          : null,
      field: tradeFields.contains(field) ? field : null,
      work: work,
      evidence: evidence,
      source: source,
      postingId: source.queryParameters['rec_idx'] ?? source.pathSegments.last,
      postedOn: _publishedDay(row['postedOn']),
    );
    final key = (customerKey, workKey);
    final sources = grouped.putIfAbsent(key, () => {});
    final existing = sources[source];
    if (existing == null || _prefer(candidate, existing)) {
      sources[source] = candidate;
    }
  }

  final relations = grouped.values
      .map((group) {
        final postings = group.values.toList()
          ..sort((a, b) => _prefer(a, b) ? -1 : (_prefer(b, a) ? 1 : 0));
        final first = postings.first;
        return TradeRelation(
          customerName: first.customerName,
          customerLegalName: first.customerLegalName,
          field: first.field,
          work: first.work,
          evidence: first.evidence,
          source: first.source,
          postingId: first.postingId,
          postedOn: first.postedOn,
          sources: [
            for (final posting in postings)
              {
                'postingId': posting.postingId,
                'url': posting.source.toString(),
                'postedOn': posting.postedOn,
                'evidence': posting.evidence.name,
              },
          ],
        );
      })
      .toList(growable: false);
  return relations..sort((a, b) {
    final byEvidence = b.evidence.index.compareTo(a.evidence.index);
    if (byEvidence != 0) return byEvidence;
    final byCustomer = a.customerName.compareTo(b.customerName);
    return byCustomer != 0 ? byCustomer : a.work.compareTo(b.work);
  });
}

Uri? _reviewSourceUri(String value, TradeEvidence? evidence) {
  final url = Uri.tryParse(value);
  if (url == null ||
      url.scheme != 'https' ||
      url.userInfo.isNotEmpty ||
      url.port != 443 ||
      url.pathSegments.isEmpty ||
      url.queryParameters.keys.any(
        RegExp(
          r'token|secret|auth|api.?key|password',
          caseSensitive: false,
        ).hasMatch,
      )) {
    return null;
  }
  if (evidence == TradeEvidence.officialCase) {
    final allowed = switch (url.host) {
      'www.s1.co.kr' => url.path == '/estate/manage/PM',
      'webzine.samkoo.com' => RegExp(
        r'^/page/vol\d+/\d+\.html$',
      ).hasMatch(url.path),
      'www.lguplus.com' => RegExp(
        r'^/biz/insight/success-case/\d+$',
      ).hasMatch(url.path),
      _ => false,
    };
    return allowed ? Uri.https(url.host, url.path) : null;
  }
  if (const {
    'saramin.co.kr',
    'www.saramin.co.kr',
    'm.saramin.co.kr',
  }.contains(url.host)) {
    final id = url.queryParameters['rec_idx'];
    if (id == null ||
        !RegExp(r'^\d+$').hasMatch(id) ||
        !const {
          '/job-search/view',
          '/zf_user/jobs/relay/view',
        }.contains(url.path)) {
      return null;
    }
    return Uri.https(url.host, url.path, {'rec_idx': id});
  }
  final issuer = switch (url.host) {
    'albamon.com' ||
    'www.albamon.com' ||
    'm.albamon.com' => RegExp(r'^/jobs/detail/[0-9]+$'),
    'jobkorea.co.kr' || 'www.jobkorea.co.kr' || 'm.jobkorea.co.kr' => RegExp(
      r'^/Recruit/GI_Read/[0-9]+$',
      caseSensitive: false,
    ),
    _ => null,
  };
  return issuer?.hasMatch(url.path) == true
      ? Uri.https(url.host, url.path)
      : null;
}

String? _publishedDay(Object? value) {
  if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return null;
  }
  final parsed = DateTime.tryParse('${value}T00:00:00Z');
  return parsed?.toIso8601String().startsWith(value) == true ? value : null;
}

bool _prefer(TradeRelation candidate, TradeRelation existing) {
  final byEvidence = candidate.evidence.index.compareTo(
    existing.evidence.index,
  );
  if (byEvidence != 0) return byEvidence > 0;
  final byDate = (candidate.postedOn ?? '').compareTo(existing.postedOn ?? '');
  if (byDate != 0) return byDate > 0;
  return candidate.postingId.compareTo(existing.postingId) < 0;
}
