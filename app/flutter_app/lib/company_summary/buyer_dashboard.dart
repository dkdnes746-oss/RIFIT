part of 'dashboard.dart';

const _buyerLogisticsColor = Color(0xFF126D74);
const _buyerOtherColor = Color(0xFFE8D4B4);
const _buyerAttention = Color(0xFF853947);
const _buyerMetrics = [
  (label: '매출액', unit: '억 원', select: _revenue),
  (label: '영업이익', unit: '억 원', select: _profit),
  (label: '유동비율', unit: '%', select: _liquidity),
];

double? _liquidity(CompanyFinancialYear year) => year.currentRatio;

String _buyerNumber(double? value, String unit) => switch (value) {
  null => '미확인',
  _ when unit == '%' => value.toStringAsFixed(2),
  _ => summaryNumber(value),
};

class BuyerCompanySummary extends StatelessWidget {
  const BuyerCompanySummary({
    super.key,
    this.company = buyerLogisticsCompany,
    this.specialty,
    this.project,
  });

  final BuyerCompanyRecord company;
  final String? specialty;
  final String? project;

  @override
  Widget build(BuildContext context) {
    final years = company.summary.years;
    final latest = years.lastOrNull;
    final previous = years.length < 2 ? null : years[years.length - 2];
    final isLogisticsSample = identical(company.summary, companySummarySample);
    final focus = isLogisticsSample
        ? '물류 운영 아웃소싱'
        : specialty ?? company.supplier?.expertise;
    final caseSummary = company.supplier?.performance ?? project;
    final field = company.fieldRevenues.keys
        .where((field) => company.revenueShare(field) != null)
        .firstOrNull;
    final evidence = company.supplier?.source ?? '체험용 가상 데이터';
    final kpis = [
      for (final metric in _buyerMetrics)
        _BuyerKpi(
          label: metric.label,
          unit: metric.unit,
          value: latest == null ? null : metric.select(latest),
          previous: previous == null ? null : metric.select(previous),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 670;
        final charts = [
          if (field != null && latest != null)
            _BuyerRevenueShare(
              year: latest.year,
              total: latest.revenue!,
              field: field.label,
              amount: company.fieldRevenues[field]!.amount,
              share: company.revenueShare(field)! / 100,
            )
          else
            const _BuyerMissingChart(
              title: '전체 매출 중 분야별 비중',
              message: '분야별 매출 비중 미확인',
            ),
          if (years.isEmpty)
            const _BuyerMissingChart(title: '매출액 추이', message: '연도별 매출 미확인')
          else
            _CompanyTrendChart(
              title: '매출액 추이',
              immediate: true,
              data: [
                for (final year in years.skip(math.max(0, years.length - 3)))
                  (year: year.year, value: year.revenue),
              ],
              kind: _TrendKind.revenue,
            ),
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BuyerSummaryHeader(
              companyName: company.name,
              specialty: focus,
              isSample: company.summary.isSample,
            ),
            const SizedBox(height: 22),
            _buyerHeading(latest == null ? '핵심 재무' : '${latest.year}년 핵심 재무'),
            Text(
              '출처 · $evidence',
              style: const TextStyle(color: summarySecondary, fontSize: 13),
            ),
            const SizedBox(height: 10),
            if (narrow) ...[
              _buyerCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    for (final (index, kpi) in kpis.indexed) ...[
                      if (index > 0)
                        const Divider(height: 1, color: summaryBorder),
                      kpi,
                    ],
                  ],
                ),
              ),
            ] else
              Row(
                children: [
                  for (final (index, kpi) in kpis.indexed) ...[
                    if (index > 0) const SizedBox(width: 16),
                    Expanded(child: _buyerCard(child: kpi)),
                  ],
                ],
              ),
            const SizedBox(height: 16),
            if (narrow) ...[
              charts.first,
              const SizedBox(height: 12),
              charts.last,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: charts.first),
                  const SizedBox(width: 16),
                  Expanded(child: charts.last),
                ],
              ),
            const SizedBox(height: 22),
            _buyerHeading('종합 의견'),
            const SizedBox(height: 6),
            if (isLogisticsSample) ...[
              const Text(
                '물류 운영 매출은 445.2억 원으로 전사 매출의 60%를 차지합니다. '
                '대표 사례는 물류센터 2곳에서 입고 검수·피킹·포장을 12개월간 수행한 건입니다.',
              ),
              const SizedBox(height: 4),
              const Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '전사 매출은 전년 대비 7.85% 늘었지만 '),
                    TextSpan(
                      text: '영업이익은 8.33% 감소',
                      style: TextStyle(
                        color: _buyerAttention,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    TextSpan(text: '했습니다. 물류 운영 부문의 수익성은 별도 손익 자료가 없어 미확인입니다.'),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '발주 전 유사 현장의 실적증명서로 업무 범위와 운영 규모를 대조하고, 인건비 등 주요 비용 내역으로 전사 이익 감소 원인을 점검하세요.',
              ),
            ] else ...[
              Text('전문 업무 · ${focus ?? '미확인'}'),
              Text('수행 사례 · ${caseSummary ?? '미확인'}'),
            ],
            const SizedBox(height: 16),
            if (isLogisticsSample)
              const _BuyerSampleDetails()
            else
              ExpansionTile(
                initiallyExpanded: true,
                title: const Text('대표 수행 사례·고객사'),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  Text('수행 사례 · ${caseSummary ?? '미확인'}'),
                  const Text('고객사 · 미확인'),
                ],
              ),
            if (years.isNotEmpty)
              _BuyerFinancialDetails(
                years: years,
                narrow: narrow,
                source: company.supplier?.source,
                verifiedAt: company.supplier?.verifiedAt,
              ),
            if (company.summary.isSample) ...[
              const SizedBox(height: 14),
              const Text(
                '고객사명·수행 사례·재무 수치는 모두 체험용 가상 데이터입니다.',
                style: TextStyle(color: summarySecondary, fontSize: 13),
              ),
            ],
          ],
        );
      },
    );
  }
}

Widget _buyerHeading(String text) => Semantics(
  header: true,
  child: Text(
    text,
    style: const TextStyle(
      fontSize: 21,
      color: navy,
      fontWeight: FontWeight.w700,
    ),
  ),
);

Widget _buyerCard({
  required Widget child,

  EdgeInsetsGeometry padding = const EdgeInsets.all(18),
}) => Container(decoration: summaryCard(), padding: padding, child: child);

class _BuyerSummaryHeader extends StatelessWidget {
  const _BuyerSummaryHeader({
    required this.companyName,
    required this.specialty,
    required this.isSample,
  });
  final String companyName;
  final String? specialty;
  final bool isSample;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: paper,
      border: Border(bottom: BorderSide(color: summaryBorder)),
    ),
    padding: const EdgeInsets.all(20),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      runSpacing: 10,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                companyName,
                style: const TextStyle(
                  color: navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '주력 업무 · ${specialty ?? '미확인'}',
              style: const TextStyle(color: summarySecondary),
            ),
          ],
        ),
        if (isSample)
          const _Badge('샘플 · 가상 데이터', foreground: navy, background: selectedFill),
      ],
    ),
  );
}

class _BuyerKpi extends StatelessWidget {
  const _BuyerKpi({
    required this.label,
    required this.unit,
    required this.value,
    required this.previous,
  });

  final String label;
  final String unit;
  final double? value;
  final double? previous;

  @override
  Widget build(BuildContext context) {
    final current = value;
    final baseline = previous;
    final change = current == null || baseline == null
        ? null
        : unit == '%'
        ? current - baseline
        : baseline == 0
        ? null
        : (current - baseline) / baseline * 100;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 4,
        spacing: 8,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: summarySecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: _buyerNumber(value, unit),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: navy,
                      ),
                    ),
                    if (current != null)
                      TextSpan(
                        text: ' $unit',
                      style: const TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (change != null)
                Text(
                  '${change < 0 ? '−' : '+'}${change.abs().toStringAsFixed(2)}'
                  '${unit == '%' ? '%p' : '%'} '
                  '${change < 0 ? '감소' : unit == '%' ? '상승' : '증가'}',
                  style: TextStyle(
                    color: change < 0 ? _buyerAttention : const Color(0xFF244E91),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BuyerMissingChart extends StatelessWidget {
  const _BuyerMissingChart({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => _buyerCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buyerHeading(title),
        const SizedBox(height: 8),
        Text(message, style: const TextStyle(color: summarySecondary)),
      ],
    ),
  );
}

class _BuyerRevenueShare extends StatelessWidget {
  const _BuyerRevenueShare({
    required this.year,
    required this.total,
    required this.field,
    required this.amount,
    required this.share,
  });

  final int year;
  final double total;
  final String field;
  final double amount;
  final double share;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buyerHeading('전체 매출 중 $field 비중'),
        const SizedBox(height: 4),
        Text(
          '$year년 전체 매출 ${summaryNumber(total)}억 원',
          style: const TextStyle(color: summarySecondary),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final ring = ExcludeSemantics(
              child: SizedBox.square(
                dimension: 124,
                child: CustomPaint(
                  painter: _BuyerDonut(share),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(share * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(
                            color: navy,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          field,
                          style: const TextStyle(
                            color: summarySecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            final legend = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BuyerShareItem(
                  field,
                  amount,
                  share,
                  _buyerLogisticsColor,
                ),
                const SizedBox(height: 10),
                _BuyerShareItem(
                  '기타 사업',
                  total - amount,
                  1 - share,
                  _buyerOtherColor,
                ),
              ],
            );
            return constraints.maxWidth < 330
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: ring),
                      const SizedBox(height: 16),
                      legend,
                    ],
                  )
                : Row(
                    children: [
                      ring,
                      const SizedBox(width: 16),
                      Expanded(child: legend),
                    ],
                  );
          },
        ),
      ],
    ),
  );
}

class _BuyerShareItem extends StatelessWidget {
  const _BuyerShareItem(this.label, this.amount, this.share, this.color);

  final String label;
  final double amount;
  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 3,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(color: navy, fontWeight: FontWeight.w700),
          ),
        ],
      ),
      Text(
        '${summaryNumber(amount)}억 원 (${(share * 100).toStringAsFixed(0)}%)',
      ),
    ],
  );
}

class _BuyerDonut extends CustomPainter {
  const _BuyerDonut(this.share);

  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    const thickness = 15.0;
    final shape = (Offset.zero & size).deflate(thickness / 2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness;
    canvas.drawOval(shape, stroke..color = _buyerOtherColor);
    canvas.drawArc(
      shape,
      -math.pi / 2,
      2 * math.pi * share,
      false,
      stroke..color = _buyerLogisticsColor,
    );
  }

  @override
  bool shouldRepaint(covariant _BuyerDonut oldDelegate) =>
      oldDelegate.share != share;
}

class _BuyerSampleDetails extends StatelessWidget {
  const _BuyerSampleDetails();

  @override
  Widget build(BuildContext context) => const ExpansionTile(
    key: PageStorageKey('company-summary-sample-details'),
    initiallyExpanded: true,
    title: Text('대표 수행 사례·고객사'),
    subtitle: Text('물류센터 2곳 · 12개월'),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    childrenPadding: EdgeInsets.fromLTRB(16, 4, 16, 16),
    children: [
      Text(
        '물류센터 운영 지원 · 입고 검수·피킹·포장',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      SizedBox(height: 8),
      Text('가상 고객사'),
      Text('예시커머스(대표 사례) · 입고 검수·피킹·포장'),
      Text('샘플리테일 · 매장 출고·반품 처리'),
      Text('데모유통 · 재고 관리·출고 검수'),
      SizedBox(height: 8),
      Text(
        '실제 고객사는 수행 근거와 공개 가능 여부가 확인된 경우 실명으로 표시합니다. 공개가 제한되면 고객사 비공개, 수행 관계를 확인할 수 없으면 미확인으로 표시합니다.',
        style: TextStyle(color: summarySecondary, fontSize: 13),
      ),
    ],
  );
}

class _BuyerFinancialDetails extends StatelessWidget {
  const _BuyerFinancialDetails({
    required this.years,
    required this.narrow,
    this.source,
    this.verifiedAt,
  });

  final List<CompanyFinancialYear> years;
  final bool narrow;
  final String? source;
  final String? verifiedAt;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: const PageStorageKey('company-summary-financial-details'),
    initiallyExpanded: true,
    title: const Text('연도별 재무표·출처'),
    subtitle: Text('${years.first.year}~${years.last.year}년'),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
    children: [
      if (narrow)
        for (final year in years) ...[
          Text(
            '${year.year}년',
            style: const TextStyle(fontWeight: FontWeight.w700, color: navy),
          ),
          for (final metric in _buyerMetrics)
            Text(
              '${metric.label} · ${_buyerNumber(metric.select(year), metric.unit)} ${metric.unit}',
            ),
          const SizedBox(height: 10),
        ]
      else
        Table(
          border: const TableBorder(
            horizontalInside: BorderSide(color: summaryBorder),
          ),
          columnWidths: const {0: FlexColumnWidth(1.6)},
          children: [
            TableRow(
              children: [
                _cell('항목'),
                for (final year in years) _cell('${year.year}년'),
              ],
            ),
            for (final metric in _buyerMetrics)
              TableRow(
                children: [
                  _cell('${metric.label} (${metric.unit})'),
                  for (final year in years)
                    _cell(_buyerNumber(metric.select(year), metric.unit)),
                ],
              ),
          ],
        ),
      const SizedBox(height: 8),
      Text(
        '출처 · ${source ?? '미확인'}   /   기준일 · ${verifiedAt ?? '미확인'}',
        style: const TextStyle(color: summarySecondary, fontSize: 13),
      ),
    ],
  );

  Widget _cell(String text) =>
      Padding(padding: const EdgeInsets.all(7), child: Text(text));
}
