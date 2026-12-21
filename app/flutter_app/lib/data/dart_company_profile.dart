import 'models.dart';

Json dartMap(Object? data) =>
    data is Map ? Map<String, dynamic>.from(data) : const {};

List<Json> dartRows(Object? data) =>
    data is List ? data.whereType<Map>().map(dartMap).toList() : const [];

String dartText(Object? value, [String missing = '미확인']) =>
    value is String && value.trim().isNotEmpty ? value : missing;

String companyDisplayName(String name) {
  const stockCompany = '주식회사';
  final text = name.trim().replaceAll('㈜', '(주)');
  if (text != stockCompany && text.startsWith(stockCompany)) {
    return '(주)${text.substring(stockCompany.length).trimLeft()}';
  }
  if (text != stockCompany && text.endsWith(stockCompany)) {
    return '${text.substring(0, text.length - stockCompany.length).trimRight()}(주)';
  }
  return text;
}

abstract interface class DartCompanyRepository {
  Future<List<DartCompanyProfile>> approvedDartCompanies();
  Future<int?> authorizeDartComparison(String field, List<String> companyIds);
}

class DartFinancialPeriod {
  const DartFinancialPeriod(this.data);

  final Json data;
  int get year => (data['year'] as num).toInt();
  String get scope => dartText(data['scope']);
  String get scopeLabel => scope == 'CFS' ? '연결' : '별도';
  String? get currency => data['currency'] as String?;
  String? get accounting => data['accounting'] as String?;
  Json get period => dartMap(data['period']);
  Json get filing => dartMap(data['filing']);
  num? get sales => data['sales'] as num?;
  num? get profit => data['profit'] as num?;
  bool get hasAmounts => sales != null || profit != null;
  String get basis => '$year년 $scopeLabel · ${currency ?? '통화 미확인'}';

  bool sameBasis(DartFinancialPeriod other) =>
      year == other.year &&
      scope == other.scope &&
      currency != null &&
      currency == other.currency &&
      accounting != null &&
      accounting == other.accounting &&
      period['start'] != null &&
      period['end'] != null &&
      period['start'] == other.period['start'] &&
      period['end'] == other.period['end'];
}

class DartCompanyProfile {
  const DartCompanyProfile(this.data);
  final Json data;
  String get id => dartText(data['companyId'], '');
  String get listedName => dartText(data['name'], '등록 공급기업');
  String get name => companyDisplayName(dartText(overview['name'], listedName));
  bool get isPublicSource => data['publicSource'] == true;
  bool get isCatalog => data['catalogProfile'] == true;
  String? get sourceCheckedAt => data['sourceCheckedAt'] as String?;
  List<String> get aliases => (data['aliases'] as List? ?? const [])
      .whereType<String>()
      .toList(growable: false);
  Json get overview => dartMap(data['overview']);
  List<Json> get filings => dartRows(data['filings']);
  List<Json> get operations => dartRows(data['operations']);
  List<Json> get purposes => dartRows(data['purposes']);
  List<Json> get segments => dartRows(data['segments']);
  List<Json> get customers => dartRows(data['customers']);

  String? operationEvidence(String field) {
    final matches = operations.where((row) => row['field'] == field);
    if (matches.any((row) => row['sourceType'] != 'company-website')) {
      return '공시상 운영 확인';
    }
    return matches.isNotEmpty ? '공식 홈페이지에서 운영 확인' : null;
  }

  List<DartFinancialPeriod> get years => [
    for (final row in dartRows(data['years']))
      if (row['year'] is num && ['CFS', 'OFS'].contains(row['scope']))
        DartFinancialPeriod(row),
  ];
  DartFinancialPeriod? get reference {
    final rows = years.where((period) => period.hasAmounts);
    return rows.where((row) => row.scope == 'CFS').firstOrNull ??
        rows.where((row) => row.scope == 'OFS').firstOrNull;
  }

  List<Json> disclosedSegments(String field) => [
    for (final row in segments)
      if (row['field'] == field && row['mixed'] != true && row['amount'] is num)
        row,
  ];

  static DartFinancialPeriod? commonPeriod(List<DartCompanyProfile> profiles) {
    if (profiles.length < 2) return null;
    final candidates =
        profiles.first.years
            .where((row) => row.sales != null && row.profit != null)
            .toList()
          ..sort((a, b) {
            final year = b.year.compareTo(a.year);
            return year == 0 ? a.scope.compareTo(b.scope) : year;
          });
    return candidates
        .where(
          (basis) => profiles
              .skip(1)
              .every(
                (profile) => profile.years.any(
                  (row) =>
                      row.sales != null &&
                      row.profit != null &&
                      row.sameBasis(basis),
                ),
              ),
        )
        .firstOrNull;
  }

  Json? comparableSegment(String field) {
    final row = reportedSegment(field);
    return row?['share'] is num ? row : null;
  }

  List<Json> referenceSegments(String field) {
    final period = reference;
    return disclosedSegments(field)
        .where(
          (row) =>
              row['year'] == period?.year &&
              row['scope'] == period?.scope &&
              row['currency'] == period?.currency,
        )
        .toList();
  }

  Json? reportedSegment(String field) {
    final rows = referenceSegments(field);
    return rows.length == 1 ? rows.first : null;
  }
}
