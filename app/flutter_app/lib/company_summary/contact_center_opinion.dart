import 'buyer_company_catalog.dart';
import 'buyer_comparison.dart';
import 'data.dart' show summaryWholeNumber;

typedef ContactCenterAnnualFigures = ({
  int sales,
  int operatingProfit,
  int operatingCashFlow,
  int cashEquivalents,
});

class ContactCenterOpinionSource {
  const ContactCenterOpinionSource._({
    required this.id,
    required this.name,
    required this.receipt,
    required this.years,
  });

  final String id;
  final String name;
  final String receipt;
  final List<ContactCenterAnnualFigures> years;

  String get filingUrl =>
      'https://dart.fss.or.kr/dsaf001/main.do?rcpNo=$receipt';

  String get salesGrowth => _growthSeries((year) => year.sales);
  String get profitGrowth => _growthSeries((year) => year.operatingProfit);
  String get cashFlow => _amountSeries((year) => year.operatingCashFlow);
  String get cashEquivalents => _amountSeries((year) => year.cashEquivalents);

  String _amountSeries(int Function(ContactCenterAnnualFigures) select) => years
      .map((year) => summaryWholeNumber(select(year) / 100000000))
      .join(' → ');

  String _growthSeries(int Function(ContactCenterAnnualFigures) select) => [
    for (var index = 1; index < years.length; index++)
      _growth(select(years[index - 1]), select(years[index])),
  ].join(' → ');

  String _growth(int previous, int current) {
    if (previous < 0 && current > 0) return '흑자 전환';
    if (previous > 0 && current < 0) return '적자 전환';
    if (previous <= 0) return '증감률 산정 제외';
    final rate = (100 * (current - previous) / previous).round();
    if (rate == 0) return '0%';
    return '${rate > 0 ? '+' : '−'}${summaryWholeNumber(rate.abs())}%';
  }

  bool matches(ComparisonCompany company) {
    final latest = years.last;
    final period = company.dartProfile?.years
        .where((period) => period.year == 2025 && period.scope == 'OFS')
        .firstOrNull;
    return period != null &&
        period.currency == 'KRW' &&
        period.accounting == 'K-IFRS' &&
        period.period['start'] == '2025-01-01' &&
        period.period['end'] == '2025-12-31' &&
        period.filing['receipt'] == receipt &&
        period.sales == latest.sales &&
        period.profit == latest.operatingProfit;
  }
}

// Public, separately verified 2025 annual reports. Each list is ordered 2023–2025.
// KT is sales and operating profit are restated for continuing operations.
const hyosungItxLegalName = '효성아이티엑스(주)';
const ktIsLegalName = '(주)케이티아이에스';
const ktCsLegalName = '(주)케이티씨에스';

const contactCenterOpinionSources = [
  ContactCenterOpinionSource._(
    id: hyosungItxProfileId,
    name: hyosungItxLegalName,
    receipt: '20260318001001',
    years: [
      (
        sales: 502817603628,
        operatingProfit: 19126449750,
        operatingCashFlow: 40507468738,
        cashEquivalents: 4045925366,
      ),
      (
        sales: 505444419782,
        operatingProfit: 18735054740,
        operatingCashFlow: 35159861601,
        cashEquivalents: 6174712766,
      ),
      (
        sales: 518102833803,
        operatingProfit: 18957975438,
        operatingCashFlow: 35109586342,
        cashEquivalents: 2831252917,
      ),
    ],
  ),
  ContactCenterOpinionSource._(
    id: 'dart-00372873',
    name: ktIsLegalName,
    receipt: '20260323001433',
    years: [
      (
        sales: 560148770109,
        operatingProfit: 24913537724,
        operatingCashFlow: 50594807083,
        cashEquivalents: 25328008273,
      ),
      (
        sales: 544410481821,
        operatingProfit: 23638365531,
        operatingCashFlow: 61274763290,
        cashEquivalents: 44413030545,
      ),
      (
        sales: 588759964114,
        operatingProfit: 24740241685,
        operatingCashFlow: 36209504065,
        cashEquivalents: 36528397238,
      ),
    ],
  ),
  ContactCenterOpinionSource._(
    id: 'dart-00372882',
    name: ktCsLegalName,
    receipt: '20260323000707',
    years: [
      (
        sales: 635196417163,
        operatingProfit: 11481904754,
        operatingCashFlow: 44375568300,
        cashEquivalents: 65084236346,
      ),
      (
        sales: 677735159368,
        operatingProfit: -2195352999,
        operatingCashFlow: 36405637112,
        cashEquivalents: 88914962595,
      ),
      (
        sales: 671592600322,
        operatingProfit: 19070760793,
        operatingCashFlow: 32808756661,
        cashEquivalents: 77672507195,
      ),
    ],
  ),
];

bool hasContactCenterOpinion(
  List<ComparisonCompany> companies,
  RevenueField field,
) {
  if (field != RevenueField.contactCenter ||
      companies.length != contactCenterOpinionSources.length) {
    return false;
  }
  final byId = {for (final company in companies) company.id: company};
  return contactCenterOpinionSources.every((source) {
    final company = byId[source.id];
    return company != null && source.matches(company);
  });
}
