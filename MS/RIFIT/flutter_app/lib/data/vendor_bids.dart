import 'dart:typed_data';

import 'models.dart';

const vendorBidFields = ['물류 운영', '제조 운영', '유통 운영', '컨택센터', '시설관리', '의료 지원'];
const vendorContractTypes = ['도급', '근로자파견', '확인 필요'];

enum VendorBidStatus {
  open('진행 중'),
  upcoming('접수 예정'),
  registrationClosed('신규 신청 마감'),
  review('확인 필요'),
  closed('마감'),
  cancelled('취소');

  const VendorBidStatus(this.label);
  final String label;
  bool get active => this == open || this == upcoming;
}

enum PublicBidFeedStatus {
  ready,
  stale,
  failed,
  unconfigured;

  bool get needsAttention => this == stale || this == failed;
}

enum VendorBidSort {
  earliest('빠른 마감순'),
  latest('늦은 마감순');

  const VendorBidSort(this.label);
  final String label;
}

class VendorBidQuery {
  const VendorBidQuery({
    this.search = '',
    this.field,
    this.engagement,
    this.closed = false,
    this.review = false,
    this.allStatuses = false,
    this.sort,
  });

  final String search;
  final String? field;
  final String? engagement;
  final bool closed;
  final bool review;
  final bool allStatuses;
  final VendorBidSort? sort;

  Json toJson() => {
    'search': search,
    'field': field,
    'engagement': engagement,
    'status': review
        ? 'review'
        : closed
        ? 'closed'
        : 'active',
    if (sort != null) 'sort': sort!.name,
  };
}

class VendorBidAttachment {
  const VendorBidAttachment(this.id, this.name, this.original);

  factory VendorBidAttachment.fromJson(Json data) => VendorBidAttachment(
    data['id'] as String,
    data['name'] as String,
    data['original'] == true,
  );

  final String id;
  final String name;
  final bool original;
}

class VendorBidResearch {
  VendorBidResearch.fromJson(Json data)
    : buyerType = data['buyerType'] as String,
      nextDeadline = _parseDate(data['nextDeadlineAt']),
      sourceType = data['sourceType'] as String?,
      checkedOn = data['sourceCheckedOn'] as String?,
      verification = data['verification'] as String?,
      postedOn = data['postedOn'] as String?,
      applicationLabel = data['preApplicationLabel'] as String?,
      applicationDay = data['preApplicationOn'] as String?,
      applicationAt = _parseDate(data['preApplicationAt']),
      proposalMeetingAt = _parseDate(data['proposalMeetingAt']),
      finalLabel = data['finalLabel'] as String?,
      reviewReasons = List<String>.from(
        data['reviewReasons'] as List? ?? const [],
      );

  final String buyerType;
  final DateTime? nextDeadline;
  final String? sourceType;
  final String? checkedOn;
  final String? verification;
  final String? postedOn;
  final String? applicationLabel;
  final String? applicationDay;
  final DateTime? applicationAt;
  final DateTime? proposalMeetingAt;
  final String? finalLabel;
  final List<String> reviewReasons;
}

class VendorBidNotice {
  const VendorBidNotice({
    required this.id,
    required this.kind,
    required this.title,
    required this.agency,
    required this.field,
    required this.engagement,
    required this.status,
    this.fields = const [],
    this.source,
    this.deadline,
    this.updatedAt,
    this.number,
    this.revision,
    this.eligibility = const [],
    this.requiredDocuments = const [],
    this.sourceUrl,
    this.attachments = const [],
    this.corrected = false,
    this.changeNotice,
    this.previousDeadline,
    this.reissued = false,
    this.originalId,
    this.originalNumber,
    this.supersededBy,
    this.research,
    this.sample = false,
  });

  factory VendorBidNotice.fromJson(Json data) => VendorBidNotice(
    id: data['id'] as String,
    kind: BidKind.values.byName(data['kind'] as String),
    title: data['title'] as String,
    agency: data['agency'] as String,
    field: data['field'] as String,
    fields: List<String>.from(data['fields'] as List? ?? const []),
    source: data['source'] as String?,
    engagement: data['engagement'] as String,
    status: VendorBidStatus.values.byName(data['status'] as String),
    deadline: _parseDate(data['deadline']),
    updatedAt: _parseDate(data['updatedAt']),
    number: data['number'] as String?,
    revision: data['revision'] as String?,
    eligibility: List<String>.from(data['eligibility'] as List? ?? const []),
    requiredDocuments: (data['requiredDocuments'] as List? ?? const [])
        .whereType<String>()
        .map((title) => title.trim())
        .where((title) => title.isNotEmpty && title.length <= 160)
        .take(40)
        .toSet()
        .toList(),
    sourceUrl: Uri.tryParse(data['sourceUrl'] as String? ?? ''),
    attachments: (data['attachments'] as List? ?? const [])
        .map(
          (item) => VendorBidAttachment.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList(growable: false),
    corrected: data['correction'] == true,
    changeNotice: data['changeNotice'] as String?,
    previousDeadline: _parseDate(data['previousDeadline']),
    reissued: data['reissued'] == true,
    originalId: data['originalId'] as String?,
    originalNumber: data['originalNumber'] as String?,
    supersededBy: data['supersededBy'] as String?,
    research: data['research'] is Map
        ? VendorBidResearch.fromJson(
            Map<String, dynamic>.from(data['research'] as Map),
          )
        : null,
  );

  final String id;
  final BidKind kind;
  final String title;
  final String agency;
  final String field;
  final List<String> fields;
  final String? source;
  final String engagement;
  final VendorBidStatus status;
  final DateTime? deadline;
  final DateTime? updatedAt;
  final String? number;
  final String? revision;
  final List<String> eligibility;
  final List<String> requiredDocuments;
  final Uri? sourceUrl;
  final List<VendorBidAttachment> attachments;
  final bool corrected;
  final String? changeNotice;
  final DateTime? previousDeadline;
  final bool reissued;
  final String? originalId;
  final String? originalNumber;
  final String? supersededBy;
  final VendorBidResearch? research;
  final bool sample;

  List<String> get fieldTags => fields.isNotEmpty
      ? fields
      : vendorBidFields.contains(field)
      ? [field]
      : const [];

  String get fieldLabel =>
      fieldTags.isEmpty ? '분류 확인 필요' : fieldTags.join(' · ');

  String? get sourceLabel => switch (source) {
    'nara' => '나라장터 · 공공',
    'nuri' => '누리장터 · 민간',
    'private-bpo-csv' => status == VendorBidStatus.review ? '조사 자료' : '발주처 원문',
    _ => null,
  };

  Bid? get archiveBid {
    final closes = deadline;
    if (closes == null || kind != BidKind.public || !status.active) return null;
    return Bid(
      id: id,
      title: title,
      agency: agency,
      field: field,
      kind: kind,
      deadline: closes,
      sourceUrl: sourceUrl,
      engagement: engagement,
    );
  }
}

DateTime? _parseDate(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

List<VendorBidNotice> vendorNotices(Json data) =>
    (data['notices'] as List? ?? const [])
        .map(
          (row) =>
              VendorBidNotice.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false);

class VendorBidPage {
  const VendorBidPage({
    this.notices = const [],
    this.subscriptionRequired = false,
    this.feed,
    this.lastSuccessAt,
    this.newCount,
    this.next,
    this.total,
  });

  factory VendorBidPage.fromJson(Json data) {
    final feed = (data['feed'] as Map?)?.cast<String, dynamic>();
    return VendorBidPage(
      notices: vendorNotices(data),
      subscriptionRequired: data['access'] == 'subscription',
      feed: feed == null
          ? null
          : PublicBidFeedStatus.values.byName(feed['status'] as String),
      lastSuccessAt: _parseDate(feed?['lastSuccessAt']),
      newCount: (feed?['newCount'] as num?)?.toInt(),
      next: (data['next'] as Map?)?.cast<String, dynamic>(),
    );
  }

  final List<VendorBidNotice> notices;
  final bool subscriptionRequired;
  final PublicBidFeedStatus? feed;
  final DateTime? lastSuccessAt;
  final int? newCount;
  final Json? next;
  final int? total;

  VendorBidPage append(VendorBidPage page) => VendorBidPage(
    notices: [
      ...notices,
      ...page.notices.where(
        (notice) => !notices.any((old) => old.id == notice.id),
      ),
    ],
    subscriptionRequired: page.subscriptionRequired,
    feed: page.feed,
    lastSuccessAt: page.lastSuccessAt,
    newCount: page.newCount,
    next: page.next,
    total: page.total,
  );
}

class VendorBidAlertsData {
  const VendorBidAlertsData({
    this.subscriptionRequired = false,
    this.fields = const [],
    this.notices = const [],
  });

  factory VendorBidAlertsData.fromJson(Json data) => VendorBidAlertsData(
    subscriptionRequired: data['access'] == 'subscription',
    fields: List<String>.from(data['fields'] as List? ?? const []),
    notices: vendorNotices(data),
  );

  final bool subscriptionRequired;
  final List<String> fields;
  final List<VendorBidNotice> notices;
}

typedef VendorBidDownload = ({String name, Uint8List bytes});

abstract interface class VendorBidCatalog {
  Future<bool> vendorBidPrivateAccess();
  Future<VendorBidPage> vendorBidPage(
    BidKind kind,
    VendorBidQuery query, {
    Json? cursor,
  });
  Future<VendorBidNotice> vendorBidDetail(BidKind kind, String id);
  Future<VendorBidDownload> vendorBidDownload(String id, String fileId);
  Future<VendorBidAlertsData> vendorBidAlerts();
  Future<void> saveVendorBidInterests(List<String> fields);
}

List<VendorBidNotice> sampleVendorBids(BidKind kind, {DateTime? currentTime}) {
  final today = (currentTime ?? DateTime.now()).toUtc().add(
    const Duration(hours: 9),
  );
  final afternoon = DateTime.utc(today.year, today.month, today.day, 7);
  DateTime date(int days) => afternoon.add(Duration(days: days));

  return [
    for (final (
          id,
          title,
          agency,
          field,
          engagement,
          days,
          status,
          updated,
          number,
          revision,
          corrected,
          originalId,
          supersededBy,
          eligibility,
        )
        in kind == BidKind.public
            ? const [
                (
                  'logistics',
                  '물류센터 인력운영 위탁',
                  '예시 물류지원기관',
                  '물류 운영',
                  '도급',
                  5,
                  VendorBidStatus.open,
                  -1,
                  '샘플-P01',
                  '001',
                  true,
                  null,
                  null,
                  ['유사 물류센터 운영 사례 제출', '현장 인력 배치 계획 포함'],
                ),
                (
                  'sample-contact',
                  '민원 콜센터 상담 업무위탁',
                  '예시 시정안내센터',
                  '컨택센터',
                  '확인 필요',
                  7,
                  VendorBidStatus.open,
                  -2,
                  '샘플-P02',
                  '000',
                  false,
                  null,
                  null,
                  ['상담 운영 계획서 제출', '개인정보 관리 절차 명시'],
                ),
                (
                  'sample-facility-reissue',
                  '공공시설 안내·미화 운영 용역',
                  '예시 공공시설 운영단',
                  '시설관리',
                  '도급',
                  9,
                  VendorBidStatus.open,
                  -1,
                  '샘플-P03',
                  '002',
                  false,
                  'sample-facility-original',
                  null,
                  ['시설관리 수행 사례 제출', '교대 근무 계획 포함'],
                ),
                (
                  'sample-manufacture',
                  '시험 생산라인 포장 운영 업무위탁',
                  '예시 산업지원기관',
                  '제조 운영',
                  '확인 필요',
                  12,
                  VendorBidStatus.upcoming,
                  -1,
                  '샘플-P04',
                  '000',
                  false,
                  null,
                  null,
                  ['작업 안전 관리 계획 및 운영 일정 제출'],
                ),
                (
                  'sample-health',
                  '병원 원무 지원 파견',
                  '예시 공공의료원',
                  '의료 지원',
                  '근로자파견',
                  14,
                  VendorBidStatus.open,
                  -3,
                  '샘플-P05',
                  '000',
                  false,
                  null,
                  null,
                  ['원무 지원 인력 배치 계획', '샘플 자격에서 근로자파견사업 허가 확인'],
                ),
                (
                  'sample-license-dispatch',
                  '현장관리 용역',
                  '예시 현장지원단',
                  '확인 필요',
                  '근로자파견',
                  15,
                  VendorBidStatus.open,
                  -1,
                  '샘플-P10',
                  '000',
                  false,
                  null,
                  null,
                  ['샘플 면허 제한에서 업종코드 1172 확인'],
                ),
                (
                  'sample-retail',
                  '지역 매장 고객안내 인력 파견',
                  '예시 지역유통지원단',
                  '유통 운영',
                  '근로자파견',
                  16,
                  VendorBidStatus.open,
                  -3,
                  '샘플-P06',
                  '000',
                  false,
                  null,
                  null,
                  ['샘플 참가조건에 명시된 근로자파견사업 등록 확인'],
                ),
                (
                  'sample-long-operations',
                  '광역 생활물류 공동배송센터 입고·검수 및 반품 처리 통합 운영 지원 용역 사업',
                  '예시 광역 생활물류 공동배송 운영 및 현장지원 사업단',
                  '물류 운영',
                  '확인 필요',
                  22,
                  VendorBidStatus.open,
                  -1,
                  '샘플-P08',
                  '000',
                  false,
                  null,
                  null,
                  <String>[],
                ),
                (
                  'sample-missing-deadline',
                  '공공시설 운영 지원 업무위탁',
                  '예시 지역시설지원단',
                  '시설관리',
                  '확인 필요',
                  null,
                  VendorBidStatus.open,
                  -2,
                  '샘플-P09',
                  '000',
                  false,
                  null,
                  null,
                  <String>[],
                ),
                (
                  'sample-facility-original',
                  '공공시설 안내·미화 운영 용역',
                  '예시 공공시설 운영단',
                  '시설관리',
                  '도급',
                  -3,
                  VendorBidStatus.closed,
                  -4,
                  '샘플-P03',
                  '001',
                  false,
                  null,
                  'sample-facility-reissue',
                  ['시설관리 수행 사례 제출'],
                ),
                (
                  'sample-cancelled',
                  '물류 출고 지원 인력 업무위탁',
                  '예시 유통지원원',
                  '물류 운영',
                  '확인 필요',
                  3,
                  VendorBidStatus.cancelled,
                  -1,
                  '샘플-P07',
                  '001',
                  false,
                  null,
                  null,
                  ['공고 취소로 접수가 종료됐습니다.'],
                ),
              ]
            : const [
                (
                  'sample-private-logistics',
                  '온라인 주문 물류센터 운영 협력사 모집',
                  '예시커머스',
                  '물류 운영',
                  '도급',
                  8,
                  VendorBidStatus.open,
                  -1,
                  '샘플-M01',
                  '000',
                  false,
                  null,
                  null,
                  ['입고·피킹·포장 수행 사례 및 피크 기간 운영 계획 제출'],
                ),
                (
                  'sample-private-contact',
                  '고객센터 상담 운영 협력사 모집',
                  '샘플리테일',
                  '컨택센터',
                  '도급',
                  11,
                  VendorBidStatus.open,
                  -2,
                  '샘플-M02',
                  '000',
                  false,
                  null,
                  null,
                  ['고객센터 운영 이력과 상담 인력 교육 계획 제출'],
                ),
              ])
      VendorBidNotice(
        id: id,
        kind: kind,
        title: title,
        agency: agency,
        field: field,
        engagement: engagement,
        status: status,
        deadline: days == null ? null : date(days),
        updatedAt: date(updated),
        number: number,
        revision: revision,
        corrected: corrected,
        changeNotice: corrected ? '마감일 변경' : null,
        previousDeadline: corrected ? date(3) : null,
        reissued: originalId != null,
        originalId: originalId,
        supersededBy: supersededBy,
        eligibility: eligibility,
        sample: true,
      ),
  ];
}

VendorBidPage sampleVendorBidPage(
  BidKind kind,
  VendorBidQuery query, {
  DateTime? now,
}) => VendorBidPage(
  feed: kind == BidKind.public ? PublicBidFeedStatus.unconfigured : null,
  notices: filterVendorNotices(sampleVendorBids(kind, currentTime: now), query),
);

List<VendorBidNotice> filterVendorNotices(
  Iterable<VendorBidNotice> source,
  VendorBidQuery query, {
  VendorBidSort? defaultSort,
}) {
  final search = query.search.trim().toLowerCase().replaceAll(
    RegExp(r'[\s·ㆍ・‧∙⋅]'),
    '',
  );
  final notices = source.where((notice) {
    final review = notice.status == VendorBidStatus.review;
    return (query.allStatuses ||
            (query.review
                ? review
                : !review && query.closed != notice.status.active)) &&
        (query.field == null ||
            (query.field == '확인 필요'
                ? notice.fieldTags.isEmpty
                : notice.fieldTags.contains(query.field))) &&
        (query.engagement == null || notice.engagement == query.engagement) &&
        [notice.title, notice.agency, notice.number]
            .join(' ')
            .toLowerCase()
            .replaceAll(RegExp(r'[\s·ㆍ・‧∙⋅]'), '')
            .contains(search);
  }).toList();
  if ((query.sort ?? defaultSort) case final sort?) {
    notices.sort((left, right) {
      final first = left.deadline;
      final second = right.deadline;
      if (first == null || second == null) {
        return first == second
            ? left.id.compareTo(right.id)
            : first == null
            ? 1
            : -1;
      }
      final order = first.compareTo(second);
      return order == 0
          ? left.id.compareTo(right.id)
          : sort == VendorBidSort.earliest
          ? order
          : -order;
    });
  }
  return notices;
}
