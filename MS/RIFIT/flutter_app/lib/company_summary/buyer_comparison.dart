import 'package:flutter/foundation.dart';

import '../data/dart_company_profile.dart';
import 'buyer_company_catalog.dart';
import 'data.dart';
import 'dashboard.dart' show summaryNumber;

const comparisonYear = 2025;
const comparisonLimit = 3;
const comparisonDirectPath = '/work/buyer/compare';
const comparisonRecommendationPath = '$comparisonDirectPath/recommend';
const comparisonDirectLabel = '직접선택';
const comparisonRecommendationLabel = '업체추천';
const hyosungItxProfileId = 'dart-00414850';
const contactCenterComparisonProfileIds = [
  hyosungItxProfileId,
  'dart-00372873', // KT is
  'dart-00372882', // KT CS
];

String? comparisonReturnPath(Uri location) =>
    switch (location.queryParameters['fromComparison']) {
      'direct' => comparisonDirectPath,
      'recommend' => comparisonRecommendationPath,
      _ => null,
    };

enum FinancialScope { standalone, consolidated }

const comparisonScope = FinancialScope.standalone;

typedef ComparisonCell = ({double? amount, String? text, bool differentScope});

enum ComparisonMetric {
  sales('전체 매출액', unit: '억 원'),
  profit('영업이익', unit: '억 원'),
  margin('영업이익률', unit: '%', digits: 2),
  fieldSales('선택 분야 매출액', unit: '억 원', digits: 1),
  fieldShare('전체 매출 중 해당 분야 비중', unit: '%'),
  experience('유사 수행 실적'),
  work('수행 업무');

  const ComparisonMetric(this.label, {this.unit, this.digits});

  final String label;
  final String? unit;
  final int? digits;

  bool get isFinancial => unit != null;
  bool get isFieldFinancial => this == fieldSales || this == fieldShare;

  bool differentYear(ComparisonCompany company, RevenueField field) =>
      isFinancial &&
      ((company.financialYear == null &&
              company.company.summary.years.isNotEmpty) ||
          (isFieldFinancial &&
              (company.company.fieldRevenues[field]?.year ?? comparisonYear) !=
                  comparisonYear));

  String display(
    ComparisonCell cell, {
    bool includeAmountUnit = false,
    bool wholeNumbers = false,
  }) {
    if (cell.differentScope) return '기준 다름';
    final amount = cell.amount;
    if (amount == null) return cell.text ?? '미확인';
    final decimals = digits;
    final value = wholeNumbers
        ? summaryWholeNumber(amount)
        : decimals == null
        ? summaryNumber(amount)
        : amount.toStringAsFixed(decimals);
    return switch (unit) {
      '%' => '$value%',
      final amountUnit? when includeAmountUnit => '$value$amountUnit',
      _ => value,
    };
  }

  ComparisonCell read(ComparisonCompany company, RevenueField field) {
    final tasks = company.work[field];
    final amount = switch (this) {
      sales => company.sales,
      profit => company.profit,
      margin => company.margin,
      fieldSales => company.fieldSales(field),
      fieldShare => company.fieldShare(field),
      experience || work => null,
    };
    final text = switch (this) {
      experience when tasks != null => company.project,
      work => tasks?.join('·') ?? company.company.supplier?.expertise,
      _ => null,
    };
    final differentScope =
        isFinancial &&
        ((company.scope != null && company.scope != comparisonScope) ||
            (isFieldFinancial &&
                company.fieldScope != null &&
                company.fieldScope != comparisonScope));
    return (
      amount: amount?.isFinite == true ? amount : null,
      text: text,
      differentScope: differentScope,
    );
  }

  String displayApproved(
    ComparisonCompany company,
    RevenueField field, {
    DartFinancialPeriod? comparisonPeriod,
    bool wholeNumbers = false,
  }) {
    final profile = company.dartProfile;
    if (profile == null) {
      return display(read(company, field), wholeNumbers: wholeNumbers);
    }
    final period = comparisonPeriod ?? profile.reference;
    final segment = profile.reportedSegment(field.name);
    if (isFieldFinancial &&
        segment != null &&
        period != null &&
        (segment['scope'] != period.scope ||
            segment['year'] != period.year ||
            segment['currency'] != period.currency)) {
      return '공시 기준 다름 · 별도 표시';
    }
    final segmentCurrency = segment?['currency'];
    final currency = isFieldFinancial ? segmentCurrency : period?.currency;
    final amount = switch (this) {
      sales => period?.sales,
      profit => period?.profit,
      margin
          when period?.sales != null &&
              period!.sales! > 0 &&
              period.profit != null =>
        period.profit! / period.sales! * 100,
      fieldSales => segment?['amount'] as num?,
      fieldShare => segment?['share'] as num?,
      _ => null,
    };
    if (amount != null) {
      if (this == margin || this == fieldShare) {
        if (wholeNumbers) return '${summaryWholeNumber(amount)}%';
        return '${amount != 0 && amount.abs() < 0.1 ? amount.toStringAsPrecision(2) : amount.toStringAsFixed(2)}%';
      }
      if (currency == 'KRW') {
        if (amount != 0 && amount.abs() < (wholeNumbers ? 5e7 : 1e7)) {
          return '${wholeNumbers ? summaryWholeNumber(amount) : amount.round()}원';
        }
        final inHundredMillionWon = amount / 1e8;
        return wholeNumbers
            ? summaryWholeNumber(inHundredMillionWon)
            : inHundredMillionWon.toStringAsFixed(2);
      }
      return '${wholeNumbers ? summaryWholeNumber(amount) : summaryNumber(amount.toDouble())} ${currency ?? ''}'
          .trim();
    }
    return switch (this) {
      work => profile.operationEvidence(field.name) ?? '미확인',
      fieldShare when segment != null => '비중 기준 미확인',
      fieldSales || fieldShare
          when profile.data['segmentStatus'] == 'unverified' =>
        '분야별 매출 확인 필요',
      fieldSales || fieldShare =>
        profile.disclosedSegments(field.name).isEmpty
            ? '분야별 매출 미공시'
            : '공시 항목 별도 표시',
      sales || profit => period == null ? 'DART 자료 미확인' : '미공시',
      _ => '미확인',
    };
  }
}

class ComparisonCompany {
  const ComparisonCompany({
    required this.company,
    this.scope,
    this.fieldScope,
    this.project,
    this.work = const {},
    this.dartProfile,
    this.followUp = '같은 회계 범위의 재무 자료와 유사 실적 근거를 확인하세요.',
  });

  final BuyerCompanyRecord company;
  final FinancialScope? scope;
  final FinancialScope? fieldScope;
  final String? project;
  final Map<RevenueField, List<String>> work;
  final String followUp;
  final DartCompanyProfile? dartProfile;

  factory ComparisonCompany.fromDart(DartCompanyProfile profile) =>
      ComparisonCompany(
        company: BuyerCompanyRecord.fromDart(profile),
        dartProfile: profile,
      );

  String get id => company.id;
  String get name => company.name;
  CompanyFinancialYear? get financialYear => company.summary.years
      .where((row) => row.year == comparisonYear)
      .firstOrNull;

  double? get sales => scope == comparisonScope ? financialYear?.revenue : null;
  double? get profit =>
      scope == comparisonScope ? financialYear?.operatingProfit : null;
  double? get margin =>
      scope == comparisonScope ? financialYear?.operatingMargin : null;

  double? fieldSales(RevenueField field) {
    final segment = company.fieldRevenues[field];
    final total = sales;
    if (fieldScope != comparisonScope ||
        segment == null ||
        segment.year != comparisonYear ||
        total == null ||
        !total.isFinite ||
        !segment.amount.isFinite ||
        segment.amount <= 0 ||
        segment.amount > total) {
      return null;
    }
    return segment.amount;
  }

  double? fieldShare(RevenueField field) {
    final value = fieldSales(field);
    return value == null ? null : value / sales! * 100;
  }
}

const logisticsComparisonA = ComparisonCompany(
  company: BuyerCompanyRecord(
    id: 'comparison-logistics-a',
    name: '샘플 물류 A',
    summary: companySummarySample,
    fieldRevenues: buyerLogisticsFieldRevenues,
  ),
  scope: comparisonScope,
  fieldScope: comparisonScope,
  project: '물류센터 2곳 · 12개월',
  work: {
    RevenueField.logistics: ['입고 검수', '피킹', '포장'],
  },
  followUp: '현장별 인력 배치표와 교대 운영 이력을 확인하세요.',
);

const logisticsComparisonB = ComparisonCompany(
  company: BuyerCompanyRecord(
    id: 'comparison-logistics-b',
    name: '샘플 물류 B',
    summary: CompanySummaryData(
      isSample: true,
      years: [
        CompanyFinancialYear(
          year: comparisonYear,
          revenue: 588,
          operatingProfit: 33.5,
        ),
      ],
    ),
    fieldRevenues: {
      RevenueField.logistics: (year: comparisonYear, amount: 411.6),
    },
  ),
  scope: comparisonScope,
  fieldScope: comparisonScope,
  project: '유통센터 1곳 · 24개월',
  work: {
    RevenueField.logistics: ['피킹', '출고', '반품'],
  },
  followUp: '입고 검수 수행 사례를 확인하세요.',
);

const logisticsComparisonC = ComparisonCompany(
  company: BuyerCompanyRecord(
    id: 'comparison-logistics-c',
    name: '샘플 물류 C',
    summary: CompanySummaryData(
      isSample: true,
      years: [
        CompanyFinancialYear(
          year: comparisonYear,
          revenue: 860,
          operatingProfit: 31.2,
        ),
      ],
    ),
    fieldRevenues: {
      RevenueField.logistics: (year: comparisonYear, amount: 344),
    },
  ),
  scope: comparisonScope,
  fieldScope: comparisonScope,
  project: '광역 물류센터 3곳 · 18개월',
  work: {
    RevenueField.logistics: ['재고 관리', '출고', '검수'],
  },
  followUp: '비슷한 규모의 현장 운영 실적을 확인하세요.',
);

final buyerComparisonCatalog = [
  logisticsComparisonA,
  logisticsComparisonB,
  logisticsComparisonC,
  for (final company in buyerCompanyCatalog.skip(1))
    ComparisonCompany(company: company, project: company.supplier?.performance),
];

class RecommendationRequest {
  const RecommendationRequest(this.field, this.tasks);
  final RevenueField field;
  final Set<String> tasks;

  static const sample = RecommendationRequest(RevenueField.logistics, {
    '입고 검수',
    '피킹',
    '포장',
  });

  List<RecommendedCompany> get candidates {
    if (tasks.isEmpty) return const [];
    final matches = [
      for (final company in buyerComparisonCatalog)
        if (company.project != null &&
            (company.work[field] ?? const []).any(tasks.contains))
          RecommendedCompany(company, this),
    ];
    return [
      ...matches.where((match) => match.missing.isEmpty),
      ...matches.where((match) => match.missing.isNotEmpty),
    ].take(2).toList();
  }
}

class RecommendedCompany {
  const RecommendedCompany(this.company, this.request);
  final ComparisonCompany company;
  final RecommendationRequest request;

  Iterable<String> get matching =>
      request.tasks.where((company.work[request.field] ?? const []).contains);
  Iterable<String> get missing => request.tasks.where(
    (task) => !(company.work[request.field] ?? const []).contains(task),
  );
}

Iterable<String> availableRecommendationTasks(RevenueField field) => {
  for (final company in buyerComparisonCatalog)
    if (company.project != null) ...company.work[field] ?? const <String>[],
};

class BuyerComparisonSession extends ChangeNotifier {
  BuyerComparisonSession({bool sample = false})
    : _selection = [
        if (sample) ...[
          logisticsComparisonA,
          logisticsComparisonB,
          logisticsComparisonC,
        ],
      ];

  BuyerCompanyFilter _filter = const BuyerCompanyFilter();
  BuyerCompanyFilter get filter => _filter;
  set filter(BuyerCompanyFilter value) {
    final previousField = _filter.field;
    _filter = value;
    if (previousField != value.field) notifyListeners();
  }

  RecommendationRequest recommendation = RecommendationRequest.sample;
  final List<ComparisonCompany> _selection;

  List<ComparisonCompany> get companies => List.unmodifiable(_selection);
  bool contains(ComparisonCompany company) =>
      _selection.any((selected) => selected.id == company.id);

  void add(ComparisonCompany company) {
    if (_selection.length < comparisonLimit && !contains(company)) {
      _selection.add(company);
      notifyListeners();
    }
  }

  void remove(ComparisonCompany company) {
    if (!contains(company)) return;
    _selection.removeWhere((selected) => selected.id == company.id);
    notifyListeners();
  }
}
