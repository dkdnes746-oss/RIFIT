import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';

import '../onboarding/components.dart'
    show blue, mist, navy, paper, selectedFill;
import '../ui/buyer_workspace_style.dart' show BuyerFocusSurface;
import 'data.dart';

part 'trend_chart.dart';
part 'buyer_dashboard.dart';

const summaryBorder = Color(0xFFDFE8F3);
const summaryText = Color(0xFF152D4D);
const summarySecondary = Color(0xFF506681);
const summaryPositive = Color(0xFF127251);
const summaryNegative = Color(0xFFA43A35);
const _kpiBackground = Color(0xFFF8FAFD);
const _series = [
  (label: '매출액', select: _revenue),
  (label: '영업이익', select: _profit),
  (label: '순이익', select: _net),
];

double? _revenue(CompanyFinancialYear year) => year.revenue;
double? _profit(CompanyFinancialYear year) => year.operatingProfit;
double? _net(CompanyFinancialYear year) => year.netIncome;

String _amount(double? value, bool wholeNumbers) => value == null
    ? '미확인'
    : '${wholeNumbers ? summaryWholeNumber(value) : summaryNumber(value)}억';
String _percentage(double? value, bool wholeNumbers) => value == null
    ? '미확인'
    : '${wholeNumbers ? summaryWholeNumber(value) : value.toStringAsFixed(2)}%';

String summaryNumber(double value) =>
    value.toStringAsFixed(value == value.truncateToDouble() ? 0 : 1);

BoxDecoration summaryCard({Color color = paper}) => BoxDecoration(
  color: color,
  border: Border.all(color: summaryBorder),
  borderRadius: BorderRadius.circular(15),
);

class CompanySummaryDashboard extends StatelessWidget {
  const CompanySummaryDashboard({
    super.key,
    required this.data,
    this.compact = false,
    this.wholeNumbers = false,
    this.workspaceOverview,
  });

  final CompanySummaryData data;
  final bool compact;
  final bool wholeNumbers;
  final Widget? workspaceOverview;

  @override
  Widget build(BuildContext context) {
    final ordered = [...data.years]..sort((a, b) => a.year.compareTo(b.year));
    final years = ordered.skip(math.max(0, ordered.length - 3)).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final overview = workspaceOverview;
        final narrow = constraints.maxWidth < 620;
        final gap = compact || narrow ? 8.0 : 16.0;
        final kpis = years.isEmpty
            ? const Text(
                '표시할 재무 자료가 없습니다.',
                style: TextStyle(color: summarySecondary),
              )
            : _KpiCards(
                years: years,
                gap: gap,
                small: compact || narrow,
                wholeNumbers: wholeNumbers,
                flat: overview != null,
              );
        final layout = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (overview != null)
              BuyerFocusSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    overview,
                    const Divider(height: 26, color: summaryBorder),
                    _SummaryHeading(
                      years: years,
                      sample: data.isSample,
                      compact: true,
                    ),
                    const SizedBox(height: 8),
                    kpis,
                  ],
                ),
              )
            else ...[
              _SummaryHeading(
                years: years,
                sample: data.isSample,
                compact: compact,
              ),
              SizedBox(
                height: compact
                    ? 10
                    : narrow
                    ? 15
                    : 22,
              ),
              kpis,
            ],
            if (years.isNotEmpty) ...[
              SizedBox(height: overview == null ? gap : 22),
              _Trends(
                years: years,
                gap: gap,
                compact: compact,
                wholeNumbers: wholeNumbers,
                flat: overview != null,
              ),
              if (!compact) ...[
                SizedBox(height: gap),
                _Metrics(
                  years: years,
                  ratings: data.ratings,
                  wholeNumbers: wholeNumbers,
                  flat: overview != null,
                ),
              ],
            ],
            if (!compact &&
                (data.assessmentHeadline != null ||
                    data.assessmentDetail != null)) ...[
              SizedBox(height: gap),
              _Assessment(data: data, flat: overview != null),
            ],
            if (!compact && data.isSample) ...[
              const SizedBox(height: 12),
              const Text(
                '모든 수치와 평가는 화면 설명을 위해 만든 가상 예시입니다. 실제 기업의 공시나 재무평가가 아닙니다.',
                style: TextStyle(
                  color: summarySecondary,
                  fontSize: 13,
                  height: 1.55,
                ),
              ),
            ],
          ],
        );
        if (compact || overview != null) return layout;
        return Container(
          padding: EdgeInsets.all(narrow ? 13 : 26),
          decoration: BoxDecoration(
            color: paper,
            border: Border.all(color: summaryBorder),
            borderRadius: BorderRadius.circular(narrow ? 15 : 25),
          ),
          child: layout,
        );
      },
    );
  }
}

class _SummaryHeading extends StatelessWidget {
  const _SummaryHeading({
    required this.years,
    required this.sample,
    required this.compact,
  });

  final List<CompanyFinancialYear> years;
  final bool sample;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final period = switch (years.length) {
      0 => '재무 요약',
      1 => '${years.first.year}년 재무 요약',
      _ => '${years.first.year}~${years.last.year}년 재무 요약',
    };
    if (compact) {
      return Text(
        period,
        style: const TextStyle(
          color: navy,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: blue, width: 5)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      '기업요약',
                      style: TextStyle(
                        color: summaryText,
                        fontSize: constraints.maxWidth < 620 ? 26 : 35,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                        height: 1.25,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    period,
                    style: const TextStyle(
                      color: summarySecondary,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              if (sample)
                const _Badge(
                  '샘플 · 가상 데이터',
                  foreground: Color(0xFF174DAA),
                  background: selectedFill,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {required this.foreground, required this.background});

  final String text;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(40),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        text,
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    ),
  );
}

class _KpiCards extends StatelessWidget {
  const _KpiCards({
    required this.years,
    required this.gap,
    required this.small,
    required this.wholeNumbers,
    required this.flat,
  });

  final List<CompanyFinancialYear> years;
  final double gap;
  final bool small;
  final bool wholeNumbers;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final current = years.last;
    final previous =
        years.length > 1 && years[years.length - 2].year == current.year - 1
        ? years[years.length - 2]
        : null;
    final cards = [
      for (final series in _series)
        _Kpi(
          label: series.label,
          current: series.select(current),
          previous: previous == null ? null : series.select(previous),
          small: small,
          wholeNumbers: wholeNumbers,
          flat: flat,
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context).scale(1);
        return constraints.maxWidth < 205 * scaled
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, card) in cards.indexed) ...[
                    if (index > 0) SizedBox(height: gap),
                    card,
                  ],
                ],
              )
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, card) in cards.indexed) ...[
                      if (index > 0) SizedBox(width: gap),
                      Expanded(child: card),
                    ],
                  ],
                ),
              );
      },
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.label,
    required this.current,
    required this.previous,
    required this.small,
    required this.wholeNumbers,
    required this.flat,
  });

  final String label;
  final double? current;
  final double? previous;
  final bool small;
  final bool wholeNumbers;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final value = current;
    final baseline = previous;
    final change = value != null && baseline != null && baseline != 0
        ? (value - baseline) / baseline.abs() * 100
        : null;
    final captionStyle = TextStyle(
      color: summarySecondary,
      fontSize: small ? 11 : 14,
      fontWeight: FontWeight.w700,
      height: 1.35,
    );
    return Container(
      decoration: flat ? null : summaryCard(color: _kpiBackground),
      padding: EdgeInsets.all(small ? 8 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: captionStyle),
          const SizedBox(height: 3),
          Text(
            _amount(value, wholeNumbers),
            style: TextStyle(
              color: navy,
              fontWeight: FontWeight.w800,
              fontSize: small ? 18 : 33,
              height: 1.25,
              letterSpacing: -.35,
            ),
          ),
          const SizedBox(height: 4),
          if (change case final delta?)
            Text(
              '${delta > 0
                  ? '▲ '
                  : delta < 0
                  ? '▼ '
                  : ''}${_percentage(delta.abs(), wholeNumbers)} · 전년 대비',
              style: captionStyle.copyWith(
                color: delta > 0
                    ? summaryPositive
                    : delta < 0
                    ? summaryNegative
                    : summarySecondary,
              ),
            )
          else
            Text('전년 대비 미확인', style: captionStyle),
        ],
      ),
    );
  }
}

class _Trends extends StatelessWidget {
  const _Trends({
    required this.years,
    required this.gap,
    required this.compact,
    required this.wholeNumbers,
    required this.flat,
  });

  final List<CompanyFinancialYear> years;
  final double gap;
  final bool compact;
  final bool wholeNumbers;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final revenue = _CompanyTrendChart(
      title: '매출액 추이',
      data: [for (final year in years) (year: year.year, value: year.revenue)],
      compact: compact,
      kind: _TrendKind.revenue,
      immediate: flat,
      wholeNumbers: wholeNumbers,
    );
    if (compact) return revenue;
    final profit = _CompanyTrendChart(
      title: '영업이익 추이',
      data: [
        for (final year in years)
          (year: year.year, value: year.operatingProfit),
      ],
      kind: _TrendKind.operatingProfit,
      immediate: flat,
      wholeNumbers: wholeNumbers,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final chartWidth = width < 580 ? width : (width - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            SizedBox(width: chartWidth, child: revenue),
            SizedBox(width: chartWidth, child: profit),
          ],
        );
      },
    );
  }
}

class _Metrics extends StatelessWidget {
  const _Metrics({
    required this.years,
    required this.ratings,
    required this.wholeNumbers,
    required this.flat,
  });

  final List<CompanyFinancialYear> years;
  final List<CompanyRating> ratings;
  final bool wholeNumbers;
  final bool flat;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final narrow = constraints.maxWidth < 560;
      final rows = [
        (
          label: '영업이익률',
          values: [
            for (final year in years)
              _percentage(year.operatingMargin, wholeNumbers),
          ],
        ),
        (
          label: '부채비율',
          values: [
            for (final year in years) _percentage(year.debtRatio, wholeNumbers),
          ],
        ),
        (
          label: '유동비율',
          values: [
            for (final year in years)
              _percentage(year.currentRatio, wholeNumbers),
          ],
        ),
        (
          label: '유보율',
          values: [
            for (final year in years)
              _percentage(year.retainedRatio, wholeNumbers),
          ],
        ),
        (
          label: '현금영업이익',
          values: [
            for (final year in years)
              _amount(year.operatingCashProfit, wholeNumbers),
          ],
        ),
      ];
      return Container(
        padding: EdgeInsets.all(narrow ? 11 : 18),
        decoration: flat ? null : summaryCard(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text('핵심 재무지표', style: _sectionTitle),
            ),
            const SizedBox(height: 10),
            Table(
              columnWidths: {0: FlexColumnWidth(narrow ? 1.38 : 1.72)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: const TableBorder(
                horizontalInside: BorderSide(color: summaryBorder),
              ),
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: mist),
                  children: [
                    _MetricCell(
                      '지표',
                      narrow: narrow,
                      leading: true,
                      header: true,
                    ),
                    for (final year in years)
                      _MetricCell('${year.year}', narrow: narrow, header: true),
                  ],
                ),
                for (final row in rows)
                  TableRow(
                    children: [
                      _MetricCell(row.label, narrow: narrow, leading: true),
                      for (final (index, value) in row.values.indexed)
                        Semantics(
                          label: '${row.label}, ${years[index].year}년 $value',
                          excludeSemantics: true,
                          child: _MetricCell(
                            value,
                            narrow: narrow,
                            emphasized: index == years.length - 1,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            if (ratings.isNotEmpty) ...[
              const SizedBox(height: 13),
              Wrap(
                spacing: narrow ? 12 : 28,
                runSpacing: 8,
                children: [for (final rating in ratings) _Rating(rating)],
              ),
            ],
          ],
        ),
      );
    },
  );
}

class _MetricCell extends StatelessWidget {
  const _MetricCell(
    this.text, {
    required this.narrow,
    this.leading = false,
    this.header = false,
    this.emphasized = false,
  });

  final String text;
  final bool narrow;
  final bool leading;
  final bool header;
  final bool emphasized;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: narrow ? 1 : 8, vertical: 8),
    child: Text(
      text,
      textAlign: leading ? TextAlign.start : TextAlign.center,
      style: TextStyle(
        color: header ? summarySecondary : summaryText,
        fontSize: narrow ? 11.5 : 14,
        fontWeight: header || emphasized ? FontWeight.w700 : FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

class _Rating extends StatelessWidget {
  const _Rating(this.rating);

  final CompanyRating rating;

  @override
  Widget build(BuildContext context) {
    final favorable = rating.level == CompanyRatingLevel.favorable;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          rating.label,
          style: const TextStyle(color: summarySecondary, fontSize: 13),
        ),
        const SizedBox(width: 5),
        _Badge(
          rating.level.label,
          foreground: favorable
              ? const Color(0xFF147151)
              : const Color(0xFF97472D),
          background: favorable
              ? const Color(0xFFEAF7F1)
              : const Color(0xFFFCF1EB),
        ),
      ],
    );
  }
}

class _Assessment extends StatelessWidget {
  const _Assessment({required this.data, required this.flat});

  final CompanySummaryData data;
  final bool flat;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
    decoration: flat
        ? null
        : BoxDecoration(
            color: selectedFill,
            borderRadius: BorderRadius.circular(15),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(data.isSample ? '종합평가 예시' : '종합평가', style: _sectionTitle),
        ),
        if (data.assessmentHeadline case final headline?) ...[
          const SizedBox(height: 5),
          Text(
            headline,
            style: const TextStyle(
              color: summaryText,
              fontWeight: FontWeight.w700,
              height: 1.55,
            ),
          ),
        ],
        if (data.assessmentDetail case final detail?) ...[
          const SizedBox(height: 5),
          Text(
            detail,
            style: const TextStyle(color: summaryText, height: 1.55),
          ),
        ],
      ],
    ),
  );
}

const _sectionTitle = TextStyle(
  color: navy,
  fontSize: 20,
  fontWeight: FontWeight.w700,
  letterSpacing: -.45,
);
