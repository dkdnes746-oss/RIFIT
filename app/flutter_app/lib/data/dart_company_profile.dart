import 'models.dart';

Json dartMap(Object? data) =>
    data is Map ? Map<String, dynamic>.from(data) : const {};

List<Json> dartRows(Object? data) =>
    data is List ? data.whereType<Map>().map(dartMap).toList() : const [];

String dartText(Object? value, [String missing = '미확인']) =>
    value is String && value.trim().isNotEmpty ? value : missing;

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
  String get name => dartText(data['name'], '등록 공급기업');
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

  Json? comparableSegment(String field) {
    final row = reportedSegment(field);
    return row?['share'] is num ? row : null;
  }

  Json? reportedSegment(String field) {
    final period = reference;
    final rows = segments.where(
      (row) =>
          row['field'] == field &&
          row['mixed'] != true &&
          row['year'] == period?.year &&
          row['scope'] == period?.scope &&
          row['currency'] == period?.currency &&
          row['amount'] is num,
    );
    return rows.length == 1 ? rows.first : null;
  }
}
