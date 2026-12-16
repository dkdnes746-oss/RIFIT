final _thousandsSeparator = RegExp(r'\B(?=(?:\d{3})+(?!\d))');

String summaryWholeNumber(num value) =>
    value.round().toString().replaceAll(_thousandsSeparator, ',');

class CompanyFinancialYear {
  const CompanyFinancialYear({
    required this.year,
    this.revenue,
    this.operatingProfit,
    this.netIncome,
    this.debtRatio,
    this.currentRatio,
    this.retainedRatio,
    this.operatingCashProfit,
  });

  final int year;
  final double? revenue;
  final double? operatingProfit;
  final double? netIncome;
  final double? debtRatio;
  final double? currentRatio;
  final double? retainedRatio;
  final double? operatingCashProfit;

  double? get operatingMargin {
    final sales = revenue;
    final profit = operatingProfit;
    if (sales == null || sales <= 0 || profit == null) return null;
    return profit / sales * 100;
  }
}

enum CompanyRatingLevel {
  favorable('양호'),
  monitor('관찰');

  const CompanyRatingLevel(this.label);
  final String label;
}

class CompanyRating {
  const CompanyRating(this.label, this.level);

  final String label;
  final CompanyRatingLevel level;
}

class CompanySummaryData {
  const CompanySummaryData({
    required this.years,
    this.ratings = const [],
    this.assessmentHeadline,
    this.assessmentDetail,
    this.isSample = false,
  });

  final List<CompanyFinancialYear> years;
  final List<CompanyRating> ratings;
  final String? assessmentHeadline;
  final String? assessmentDetail;
  final bool isSample;
}

const buyerSampleCompanyName = 'BPO 기업 샘플';
const buyerSampleLogisticsRevenue = 445.2;

const companySummarySample = CompanySummaryData(
  isSample: true,
  years: [
    CompanyFinancialYear(
      year: 2023,
      revenue: 620,
      operatingProfit: 28.5,
      debtRatio: 82.40,
      currentRatio: 142.50,
      retainedRatio: 71.20,
      operatingCashProfit: 37.2,
    ),
    CompanyFinancialYear(
      year: 2024,
      revenue: 688,
      operatingProfit: 32.4,
      netIncome: 23.1,
      debtRatio: 78.60,
      currentRatio: 151.80,
      retainedRatio: 74.80,
      operatingCashProfit: 41.5,
    ),
    CompanyFinancialYear(
      year: 2025,
      revenue: 742,
      operatingProfit: 29.7,
      netIncome: 21.4,
      debtRatio: 75.20,
      currentRatio: 159.40,
      retainedRatio: 77.30,
      operatingCashProfit: 34.8,
    ),
  ],
  ratings: [
    CompanyRating('성장성', CompanyRatingLevel.favorable),
    CompanyRating('안정성', CompanyRatingLevel.favorable),
    CompanyRating('수익성', CompanyRatingLevel.monitor),
  ],
  assessmentHeadline:
      '매출은 전년보다 7.85% 늘었지만, 영업이익은 8.33% 줄고 영업이익률도 4.71%에서 4.00%로 낮아졌어요.',
  assessmentDetail: '유동비율은 개선됐으나, 매출 증가가 이익으로 이어지지 않은 원인을 확인할 필요가 있습니다.',
);
