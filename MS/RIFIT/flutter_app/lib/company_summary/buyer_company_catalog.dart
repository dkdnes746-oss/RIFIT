import '../data/dart_company_profile.dart';
import '../data/demo_repository.dart';
import '../data/models.dart';
import 'data.dart';

enum RevenueScale {
  all('전체'),
  under100('100억 원 미만', maximum: 100),
  under500('100억~500억 원 미만', minimum: 100, maximum: 500),
  under1000('500억~1,000억 원 미만', minimum: 500, maximum: 1000),
  atLeast1000('1,000억 원 이상', minimum: 1000);

  const RevenueScale(this.label, {this.minimum, this.maximum});
  final String label;
  final int? minimum;
  final int? maximum;

  bool includes(double? revenue) =>
      this == all ||
      (revenue != null &&
          revenue >= (minimum ?? 0) &&
          (maximum == null || revenue < maximum!));
}

enum RevenueField {
  logistics('물류 운영'),
  manufacturing('제조 운영'),
  retail('유통 운영'),
  contactCenter('컨택센터'),
  facilities('시설관리'),
  healthcare('의료 지원'),
  staffing('근로자파견');

  const RevenueField(this.label);
  final String label;
}

class BuyerCompanyRecord {
  const BuyerCompanyRecord({
    required this.id,
    required this.name,
    required this.summary,
    this.supplier,
    this.fieldRevenues = const {},
    this.reportedFields = const {},
    this.names = const [],
    this.operationalFields = const {},
    this.isCatalog = false,
  });

  final String id;
  final String name;
  final CompanySummaryData summary;
  final Supplier? supplier;
  final Map<RevenueField, ({int year, double amount})> fieldRevenues;
  final Set<RevenueField> reportedFields;
  final List<String> names;
  final Set<RevenueField> operationalFields;
  final bool isCatalog;
  bool hasFieldRevenue(RevenueField field) =>
      reportedFields.contains(field) || revenueShare(field) != null;
  CompanyFinancialYear? get referenceYear => summary.years.lastOrNull;
  String get referenceSalesLabel {
    final year = referenceYear;
    final revenue = year?.revenue;
    return '${year == null ? '' : '${year.year}년 '}전체 매출 '
        '${revenue == null ? '미확인' : '${summaryWholeNumber(revenue)}억 원'}';
  }

  factory BuyerCompanyRecord.fromDart(DartCompanyProfile profile) {
    final reference = profile.reference;
    return BuyerCompanyRecord(
      id: profile.id,
      name: profile.name,
      isCatalog: profile.isCatalog,
      names: [
        profile.listedName,
        dartText(profile.overview['name'], ''),
        ...profile.aliases,
      ],
      operationalFields: {
        for (final row in profile.operations)
          if (RevenueField.values.byNameOrNull(row['field'] as String?)
              case final field?)
            if (field != RevenueField.staffing) field,
      },
      summary: CompanySummaryData(
        years: [
          if (reference != null)
            CompanyFinancialYear(
              year: reference.year,
              revenue: reference.currency == 'KRW' && reference.sales != null
                  ? reference.sales! / 1e8
                  : null,
              operatingProfit:
                  reference.currency == 'KRW' && reference.profit != null
                  ? reference.profit! / 1e8
                  : null,
            ),
        ],
      ),
      fieldRevenues: {
        for (final field in RevenueField.values)
          if (reference?.currency == 'KRW')
            if (profile.comparableSegment(field.name) case final row?)
              field: (
                year: reference!.year,
                amount: (row['amount'] as num) / 1e8,
              ),
      },
      reportedFields: {
        for (final field in RevenueField.values)
          if (profile.referenceSegments(field.name).isNotEmpty) field,
      },
    );
  }

  double? revenueShare(RevenueField field) {
    final segment = fieldRevenues[field];
    final total = referenceYear?.revenue;
    if (segment == null ||
        segment.year != referenceYear?.year ||
        total == null ||
        !total.isFinite ||
        !segment.amount.isFinite ||
        total <= 0 ||
        segment.amount < 0 ||
        segment.amount > total) {
      return null;
    }
    return segment.amount / total * 100;
  }
}

const buyerLogisticsFieldRevenues = {
  RevenueField.logistics: (year: 2025, amount: buyerSampleLogisticsRevenue),
};

const buyerLogisticsCompany = BuyerCompanyRecord(
  id: 'sample-logistics',
  name: buyerSampleCompanyName,
  summary: companySummarySample,
  fieldRevenues: buyerLogisticsFieldRevenues,
  operationalFields: {RevenueField.logistics},
);

final buyerCompanyCatalog = [
  buyerLogisticsCompany,
  for (final (index, supplier) in DemoRepository.sampleSuppliers.indexed)
    BuyerCompanyRecord(
      id: 'sample-operator-${index + 1}',
      name: supplier.name,
      supplier: supplier,
      summary: CompanySummaryData(
        isSample: true,
        years: [
          for (final (index, year)
              in DemoRepository.sampleSupplierYears.indexed)
            CompanyFinancialYear(
              year: year,
              revenue: supplier.metrics['sales']?.elementAtOrNull(index),
              operatingProfit: supplier.metrics['profit']?.elementAtOrNull(
                index,
              ),
            ),
        ],
      ),
    ),
];

class BuyerCompanyFilter {
  const BuyerCompanyFilter({
    this.name = '',
    this.scale = RevenueScale.all,
    this.field,
    this.operation,
  });

  factory BuyerCompanyFilter.fromQuery(
    Map<String, String> query,
  ) => BuyerCompanyFilter(
    name: query['name'] ?? '',
    scale: RevenueScale.values.byNameOrNull(query['scale']) ?? RevenueScale.all,
    field: RevenueField.values.byNameOrNull(query['field']),
    operation: RevenueField.values.byNameOrNull(query['operation']),
  );

  final String name;
  final RevenueScale scale;
  final RevenueField? field;
  final RevenueField? operation;

  Map<String, String> get query => {
    'search': '1',
    if (name.trim().isNotEmpty) 'name': name.trim(),
    if (scale != RevenueScale.all) 'scale': scale.name,
    if (field case final sector?) 'field': sector.name,
    if (operation case final sector?) 'operation': sector.name,
  };

  Iterable<BuyerCompanyRecord> applyTo(Iterable<BuyerCompanyRecord> catalog) {
    final term = _searchName(name);
    final sector = field;
    return catalog.where(
      (company) =>
          [
            company.name,
            ...company.names,
          ].any((value) => _searchName(value).contains(term)) &&
          scale.includes(company.referenceYear?.revenue) &&
          (operation == null ||
              company.operationalFields.contains(operation)) &&
          (sector == null || company.hasFieldRevenue(sector)),
    );
  }
}

String _searchName(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[\s·().㈜_-]'), '');

extension<T extends Enum> on List<T> {
  T? byNameOrNull(String? name) =>
      where((value) => value.name == name).firstOrNull;
}
