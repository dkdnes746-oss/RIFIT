import 'dart:math' as math;
import 'dart:ui' show FontFeature, PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart';
import '../company_summary/dashboard.dart';
import '../onboarding/components.dart' show blue, navy, selectedFill;
import 'app.dart' show Panel;

Widget comparisonHeading(BuildContext context, String title) => Semantics(
  container: true,
  header: true,
  child: Text(
    title,
    style: Theme.of(context).textTheme.titleMedium
        ?.copyWith(color: navy, fontWeight: FontWeight.w800),
  ),
);

class BuyerComparisonTable extends StatefulWidget {
  const BuyerComparisonTable({
    super.key,
    required this.companies,
    required this.field,
    required this.onOpen,
  });

  final List<ComparisonCompany> companies;
  final RevenueField field;
  final ValueChanged<ComparisonCompany> onOpen;

  @override
  State<BuyerComparisonTable> createState() => _BuyerComparisonTableState();
}

class _BuyerComparisonTableState extends State<BuyerComparisonTable> {
  final _horizontal = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  List<String> _values(ComparisonCompany company) {
    final field = widget.field;
    return [
      for (final metric in ComparisonMetric.values)
        metric.display(metric.read(company, field)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rows = ComparisonMetric.values.map((metric) => metric.label).toList();
    final values = [for (final company in widget.companies) _values(company)];
    final textScale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    final basis = [
      for (final company in widget.companies)
        if (company.scope == null)
          '${company.name} · 회계 범위 미확인'
        else if (company.scope != comparisonScope)
          '${company.name} · 연결 재무'
        else if (company.fieldScope != company.scope)
          '${company.name} · 분야 매출 범위 ${company.fieldScope == null ? '미확인' : '다름'}',
    ];

    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              comparisonHeading(
                context,
                '${widget.companies.length}개 업체 핵심 지표',
              ),
              const Text(
                '$comparisonYear 회계연도 · 금액 단위: 억 원',
                style: TextStyle(color: summarySecondary, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '별도 재무 기준 · ${widget.field.label}',
            style: const TextStyle(color: summarySecondary, fontSize: 13),
          ),
          if (basis.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              basis.join(' / '),
              style: const TextStyle(color: summarySecondary),
            ),
          ],
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              final labelWidth = box.maxWidth < 490
                  ? math.min(136.0, box.maxWidth * .43)
                  : 190.0;
              final available = box.maxWidth - labelWidth;
              final fixedMinimum = 145.0 * math.min(textScale, 1.6);
              final columnsWidth = math.max(
                available,
                fixedMinimum * widget.companies.length,
              );
              final overflow = columnsWidth > available + 1;
              final dataWidth = columnsWidth / widget.companies.length;
              final baseHeight = (box.maxWidth < 490 ? 48.0 : 44.0) * textScale;
              final baseStyle = DefaultTextStyle.of(context).style;
              final labelStyle = baseStyle.copyWith(color: navy, fontWeight: FontWeight.w700);
              final headerStyle = baseStyle.copyWith(fontWeight: FontWeight.w800);
              const shareRow = ComparisonMetric.fieldShare;
              final shareIndex = shareRow.index;

              TextStyle valueStyle(int row) => baseStyle.copyWith(
                color: row == shareIndex ? blue : summaryText,
                fontWeight: row == shareIndex ? FontWeight.w800 : FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              );

              double measure(String value, TextStyle style, double width) {
                final painter = TextPainter(
                  text: TextSpan(text: value, style: style),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout(maxWidth: width);
                final height = painter.height.ceilToDouble();
                painter.dispose();
                return height;
              }

              final headerHeight = widget.companies.fold(
                math.max(baseHeight, 50.0),
                (height, company) => math.max(
                  height,
                  measure(company.name, headerStyle, dataWidth - 32) + 16,
                ),
              );
              final rowHeights = [
                for (final (row, label) in rows.indexed)
                  values.fold(
                    math.max(baseHeight, measure(label, labelStyle, labelWidth - 16) + 16),
                    (height, column) => math.max(
                      height,
                      measure(column[row], valueStyle(row), dataWidth - 24) + 16,
                    ),
                  ),
              ];

              Widget cell(
                Widget child, {
                required int row,
                bool label = false,
                bool centered = false,
              }) => Container(
                height: row == -1 ? headerHeight : rowHeights[row],
                alignment: centered ? Alignment.center : Alignment.centerLeft,
                padding: EdgeInsets.symmetric(horizontal: label ? 8 : 12),
                decoration: BoxDecoration(
                  color: switch (row) {
                    -1 => const Color(0xFFEAF1FA),
                    _ when row == shareIndex => selectedFill,
                    _ => Colors.white,
                  },
                  border: Border(
                    bottom: const BorderSide(color: summaryBorder),
                    right: const BorderSide(color: summaryBorder),
                  ),
                ),
                child: child,
              );

              final scrollBehavior = ScrollConfiguration.of(context).copyWith(
                scrollbars: false,
                dragDevices: {
                  ...ScrollConfiguration.of(context).dragDevices,
                  PointerDeviceKind.mouse,
                },
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (overflow) ...[
                    const Text(
                      '표를 좌우로 밀어 업체를 비교하세요.',
                      style: TextStyle(color: summarySecondary, fontSize: 12),
                    ),
                    const SizedBox(height: 5),
                  ],
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: summaryBorder),
                        left: BorderSide(color: summaryBorder),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          key: const ValueKey('comparison-fixed-column'),
                          width: labelWidth,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              cell(
                                const Text(
                                  '비교 항목',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                row: -1,
                                label: true,
                              ),
                              for (final (index, label) in rows.indexed)
                                cell(
                                  Text(
                                    label,
                                    style: labelStyle,
                                  ),
                                  row: index,
                                  label: true,
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Scrollbar(
                            controller: _horizontal,
                            thumbVisibility: overflow,
                            child: ScrollConfiguration(
                              behavior: scrollBehavior,
                              child: SingleChildScrollView(
                                key: const ValueKey(
                                  'comparison-horizontal-scroll',
                                ),
                                controller: _horizontal,
                                scrollDirection: Axis.horizontal,
                                padding: EdgeInsets.only(
                                  bottom: overflow ? 8 : 0,
                                ),
                                child: Row(
                                  children: [
                                    for (final (column, company)
                                        in widget.companies.indexed)
                                      SizedBox(
                                        width: dataWidth,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            cell(
                                              TextButton(
                                                key: ValueKey(
                                                  'comparison-open-${company.id}',
                                                ),
                                                onPressed: () =>
                                                    widget.onOpen(company),
                                                style: TextButton.styleFrom(
                                                  foregroundColor: navy,
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 4,
                                                      ),
                                                ),
                                                child: Text(
                                                  company.name,
                                                  textAlign: TextAlign.center,
                                                  style: headerStyle,
                                                ),
                                              ),
                                              row: -1,
                                              centered: true,
                                            ),
                                            for (final (row, value)
                                                in values[column].indexed)
                                              cell(
                                                Semantics(
                                                  container: true,
                                                  excludeSemantics: true,
                                                  label:
                                                      '${company.name}, ${rows[row]}, $value',
                                                  child: Text(
                                                    value,
                                                    textAlign: ComparisonMetric.values[row]
                                                            .isFinancial
                                                        ? TextAlign.center
                                                        : TextAlign.left,
                                                    style: valueStyle(row),
                                                  ),
                                                ),
                                                row: row,
                                                centered: ComparisonMetric
                                                    .values[row].isFinancial,
                                              ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
