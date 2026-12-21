import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart';

const buyerShowroomPath = '/work/buyer/showroom';
const buyerShowroomDetailPath = '$buyerShowroomPath/:promotionId';
const buyerShowroomLabel = 'BPO 기업 홍보관';
const _featuredShowroomOrder = {'dart-00414850': 0, 'dart-00372873': 1};

const showroomFields = {
  RevenueField.logistics: '물류',
  RevenueField.manufacturing: '제조',
  RevenueField.retail: '유통',
  RevenueField.contactCenter: '컨택센터',
  RevenueField.facilities: '시설관리',
  RevenueField.healthcare: '의료 지원',
};

class ShowroomFilter {
  const ShowroomFilter({this.keyword = '', this.field});

  factory ShowroomFilter.fromLocation(Uri location) {
    final field = location.queryParameters['field'];
    return ShowroomFilter(
      keyword: location.queryParameters['q']?.trim() ?? '',
      field: showroomFields.keys
          .where((item) => item.name == field)
          .firstOrNull,
    );
  }

  final String keyword;
  final RevenueField? field;

  Uri location({String? promotionId}) => Uri(
    path: promotionId == null
        ? buyerShowroomPath
        : '$buyerShowroomPath/$promotionId',
    queryParameters: keyword.trim().isEmpty && field == null
        ? null
        : {
            if (keyword.trim().isNotEmpty) 'q': keyword.trim(),
            if (field case final sector?) 'field': sector.name,
          },
  );

  List<BuyerPromotion> results(Iterable<BuyerPromotion> entries, DateTime now) {
    final terms = keyword.toLowerCase().trim().split(RegExp(r'[\s,·]+'));
    return entries.where((entry) {
      if (!entry.activeAt(now) || (field != null && field != entry.field)) {
        return false;
      }
      final searchable = [
        entry.company,
        ...entry.companyAliases,
        entry.serviceSummary,
        ...entry.tasks,
        ...entry.services,
      ].join(' ').toLowerCase();
      return terms.every(searchable.contains);
    }).toList()..sort((a, b) {
      final featured = (_featuredShowroomOrder[a.companyId] ?? 2).compareTo(
        _featuredShowroomOrder[b.companyId] ?? 2,
      );
      return featured == 0 ? a.company.compareTo(b.company) : featured;
    });
  }
}

typedef IntroductionSlide = ({String title, String body});

const refitShowroomSampleLabel = '리핏 제작 · 공개자료 기반 샘플';

class BuyerPromotion {
  const BuyerPromotion({
    required this.id,
    required this.companyId,
    required this.company,
    required this.field,
    required this.serviceSummary,
    required this.caseTitle,
    required this.tasks,
    required this.scale,
    required this.duration,
    required this.services,
    required this.startsAt,
    required this.expiresAt,
    this.videoUrl,
    this.captionsUrl,
    this.posterUrl,
    this.sourceUrl,
    this.sourceLabel,
    this.publishedRevision,
    this.companyVideo = false,
    this.slides = const [],
    this.companyAliases = const [],
  });

  factory BuyerPromotion.fromPublished(Map row) {
    final companyId = row['companyId'] as String;
    return BuyerPromotion(
      id: 'profile-$companyId',
      companyId: companyId,
      company: row['company'] as String,
      field: RevenueField.values.byName(row['field'] as String),
      serviceSummary: row['summary'] as String,
      caseTitle: '',
      tasks: const [],
      scale: '',
      duration: '',
      services: const [],
      startsAt: DateTime.utc(1970),
      expiresAt: DateTime.utc(9999),
      publishedRevision: row['revision'] as String,
      companyVideo: row['kind'] == 'video',
      slides: [
        for (final Map slide in (row['slides'] as List? ?? const []))
          (title: slide['title'] as String, body: slide['body'] as String),
      ],
    );
  }

  final String id;
  final String companyId;
  final String company;
  final List<String> companyAliases;
  final RevenueField field;
  final String serviceSummary;
  final String caseTitle;
  final List<String> tasks;
  final String scale;
  final String duration;
  final List<String> services;
  final DateTime startsAt;
  final DateTime expiresAt;
  final String? videoUrl;
  final String? captionsUrl;
  final String? posterUrl;
  final String? sourceUrl;
  final String? sourceLabel;
  final String? publishedRevision;
  final bool companyVideo;
  final List<IntroductionSlide> slides;

  bool get hasVideo => videoUrl != null || companyVideo;
  bool get isRefitSample => sourceUrl != null;
  List<IntroductionSlide> get introduction => slides.isEmpty
      ? [
          (title: '기업 소개', body: serviceSummary),
          if (tasks.isNotEmpty) (title: caseTitle, body: tasks.join(' · ')),
          if (services.isNotEmpty)
            (title: '제공 서비스', body: services.join(' · ')),
        ]
      : slides;

  String get fieldLabel => showroomFields[field]!;

  bool activeAt(DateTime now) =>
      !now.isBefore(startsAt) && now.isBefore(expiresAt);

  Uri? get companyDashboard {
    if (isRefitSample) {
      return Uri(
        path: '/work/buyer/companies',
        queryParameters: {'company': companyId},
      );
    }
    final companyInfo = showroomCompany(companyId);
    return companyInfo.name == company ? companyInfo.dashboard : null;
  }

  String? get dashboardCompanyId =>
      companyDashboard?.queryParameters['company'];
}

({
  String name,
  String? specialty,
  ComparisonCompany? comparable,
  Uri? dashboard,
})
showroomCompany(String companyId) {
  final comparable = buyerComparisonCatalog
      .where((company) => company.id == companyId)
      .firstOrNull;
  final record =
      comparable?.company ??
      buyerCompanyCatalog
          .where((company) => company.id == companyId)
          .firstOrNull;
  final promotion = buyerShowroomSamples
      .where((entry) => entry.companyId == companyId)
      .firstOrNull;
  final fields = comparable?.work.keys.map((field) => field.label).join(' · ');
  return (
    name: record?.name ?? promotion?.company ?? '열람할 수 없는 기업',
    specialty: fields != null && fields.isNotEmpty
        ? fields
        : record?.supplier?.expertise ?? promotion?.fieldLabel,
    comparable:
        comparable ??
        (record == null ? null : ComparisonCompany(company: record)),
    dashboard: record == null
        ? null
        : Uri(
            path: '/work/buyer/companies',
            queryParameters: {'company': companyId},
          ),
  );
}

final buyerShowroomSamples = showroomSamplesAt(
  DateTime.utc(2026, 12, 10),
  activeWindow: const Duration(days: 365),
);

List<BuyerPromotion> showroomSamplesAt(
  DateTime reference, {
  Duration activeWindow = const Duration(days: 14),
}) {
  final started = reference.subtract(const Duration(days: 14));
  final activeUntil = reference.add(activeWindow);
  final expiredOperator = buyerCompanyCatalog.firstWhere(
    (company) => company.id == 'sample-operator-1',
  );
  return List.unmodifiable([
    BuyerPromotion(
      id: 'sample-logistics-a',
      company: logisticsComparisonA.name,
      companyId: logisticsComparisonA.id,
      field: RevenueField.logistics,
      serviceSummary: '입고부터 포장까지 물류센터 현장 운영',
      caseTitle: '물류센터 2곳 운영 지원',
      tasks: ['입고 검수', '피킹', '포장'],
      scale: '물류센터 2곳',
      duration: '12개월',
      services: ['입고·출고 인력 배치', '피킹·포장 공정 운영', '작업량 및 품질 점검'],
      startsAt: started,
      expiresAt: activeUntil,
    ),
    BuyerPromotion(
      id: 'sample-manufacturing',
      companyId: 'showroom-manufacturing-company',
      company: '샘플 제조 운영',
      field: RevenueField.manufacturing,
      serviceSummary: '조립과 출하 공정의 현장 운영 지원',
      caseTitle: '생활용품 조립라인 운영 지원',
      tasks: ['부품 투입', '조립', '출하 검수'],
      scale: '조립라인 2개',
      duration: '10개월',
      services: ['조립라인 인력 배치', '공정 전환 지원', '출하 전 품질 점검'],
      startsAt: started,
      expiresAt: activeUntil,
    ),
    BuyerPromotion(
      id: 'sample-retail',
      companyId: 'showroom-retail-company',
      company: '샘플 유통 운영',
      field: RevenueField.retail,
      serviceSummary: '매장 입고, 진열, 재고 관리를 지원',
      caseTitle: '지역 판매점 상품 운영 지원',
      tasks: ['상품 입고', '진열', '재고 조사'],
      scale: '판매점 5곳',
      duration: '9개월',
      services: ['매장 진열 운영', '정기 재고 조사', '상품 반품 지원'],
      startsAt: started,
      expiresAt: activeUntil,
    ),
    BuyerPromotion(
      id: 'sample-contact',
      companyId: 'showroom-contact-company',
      company: '샘플 컨택 운영',
      field: RevenueField.contactCenter,
      serviceSummary: '고객 문의 응대와 상담 품질 관리',
      caseTitle: '온라인 주문 문의 상담 운영',
      tasks: ['문의 접수', '고객 상담', '품질 점검'],
      scale: '상담석 18개',
      duration: '8개월',
      services: ['고객 상담 운영', '상담원 교육', '응대 이력 관리'],
      startsAt: started,
      expiresAt: activeUntil,
    ),
    BuyerPromotion(
      id: 'sample-facilities',
      companyId: 'showroom-facilities-company',
      company: '샘플 시설 운영',
      field: RevenueField.facilities,
      serviceSummary: '건물 순회 점검과 환경 운영 지원',
      caseTitle: '업무시설 공용 구역 관리',
      tasks: ['순회 점검', '환경 관리', '점검 기록'],
      scale: '업무시설 3곳',
      duration: '12개월',
      services: ['시설 순회 점검', '공용 구역 관리', '점검 보고서 작성'],
      startsAt: started,
      expiresAt: activeUntil,
    ),
    BuyerPromotion(
      id: 'sample-healthcare',
      companyId: 'showroom-healthcare-company',
      company: '샘플 의료 운영지원',
      field: RevenueField.healthcare,
      serviceSummary: '방문객 안내와 의료기관 행정 운영 지원',
      caseTitle: '의료기관 원무 창구 운영 지원',
      tasks: ['방문객 안내', '접수 지원', '행정 자료 정리'],
      scale: '원무 창구 3곳',
      duration: '6개월',
      services: ['안내 인력 배치', '창구 운영 지원', '행정 자료 분류'],
      startsAt: started,
      expiresAt: activeUntil,
    ),
    BuyerPromotion(
      id: 'sample-operator-a',
      company: expiredOperator.name,
      companyId: expiredOperator.id,
      field: RevenueField.facilities,
      serviceSummary: '교대 인력 운영과 현장 안전교육',
      caseTitle: '업무시설 교대 운영 지원',
      tasks: ['교대 배치', '안전교육', '현장 점검'],
      scale: '업무시설 2곳',
      duration: '10개월',
      services: ['교대 인력 배치', '현장 안전교육'],
      startsAt: started,
      expiresAt: reference.subtract(const Duration(days: 1)),
    ),
  ]);
}
