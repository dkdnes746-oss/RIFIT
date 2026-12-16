import 'dart:math' as math;
import 'dart:ui' show FontFeature, PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart';
import '../company_summary/dashboard.dart';
import '../data/dart_company_profile.dart';
import '../onboarding/components.dart' show blue, navy, selectedFill;
import 'app.dart' show Panel;
import 'dart_company_summary.dart' show DartFilingLink, dartAmountLabel;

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

  @override
  Widget build(BuildContext context) {
    final rows = ComparisonMetric.values.map((metric) => metric.label).toList();
    final profiles = widget.companies
        .map((company) => company.dartProfile)
        .whereType<DartCompanyProfile>()
        .toList();
    final official = profiles.isNotEmpty;
    final basisPeriod = profiles.length == widget.companies.length
        ? DartCompanyProfile.commonPeriod(profiles)
        : null;
    DartFinancialPeriod? periodFor(DartCompanyProfile? profile) =>
        basisPeriod == null
        ? profile?.reference
        : profile?.years.where(basisPeriod.sameBasis).firstOrNull;
    final values = [
      for (final company in widget.companies)
        [
          for (final metric in ComparisonMetric.values)
            metric.displayApproved(
              company,
              widget.field,
              comparisonPeriod: periodFor(company.dartProfile),
            ),
        ],
    ];
    final textScale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    final sameBasis = basisPeriod != null;
    final basis = [
      for (final company in widget.companies)
        if (company.dartProfile case final profile?)
          '${company.name} · ${periodFor(profile)?.basis ?? 'DART 자료 미확인'}'
        else if (company.scope == null)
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
              Text(
                official
                    ? '금액 · 원화는 억 원, 외화는 원문 통화'
                    : '$comparisonYear 회계연도 · 금액 단위: 억 원',
                style: const TextStyle(color: summarySecondary, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${official ? (sameBasis ? '동일 공시 재무 기준' : '공시 기준이 다르거나 미확인 · 개별 수치 표시') : '별도 재무 기준'} · ${widget.field.label}',
            style: const TextStyle(color: summarySecondary, fontSize: 13),
          ),
          if (basis.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              basis.join(' / '),
              style: const TextStyle(color: summarySecondary),
            ),
          ],
          if (official)
            for (final company in widget.companies)
              if (company.dartProfile case final profile?) ...[
                if (periodFor(profile) case final DartFinancialPeriod reference)
                  DartFilingLink(filing: reference.filing, lead: company.name),
                for (final row
                    in profile
                        .disclosedSegments(widget.field.name)
                        .where(
                          (row) => row['year'] == profile.reference?.year,
                        )) ...[
                  Text(
                    '${company.name} · ${dartText(row['label'])} · ${dartAmountLabel(row['amount'], row['currency'])} · '
                    '${row['scope'] == 'CFS'
                        ? '연결'
                        : row['scope'] == 'OFS'
                        ? '별도'
                        : '범위 미확인'}'
                    '${row['share'] is num ? ' · ${(row['share'] as num).toStringAsFixed(2)}%' : ''}',
                  ),
                  if (row['scopeDescription'] case final String description)
                    Text(description),
                ],
              ],
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              final labelWidth = box.maxWidth < 490
                  ? math.min(132.0, box.maxWidth * .44)
                  : 185.0;
              final available = box.maxWidth - labelWidth;
              final fixedMinimum = 145.0 * math.min(textScale, 1.6);
              final columnsWidth = math.max(
                available,
                fixedMinimum * widget.companies.length,
              );
              final overflow = columnsWidth > available + 1;
              final dataWidth = columnsWidth / widget.companies.length;
              final compact = box.maxWidth < 490;

              Widget cell(
                Widget child, {
                required int row,
                bool label = false,
                bool number = false,
              }) => Container(
                height:
                    (row == 4
                        ? (compact ? 70.0 : 54.0)
                        : compact
                        ? 60.0
                        : 52.0) *
                    textScale,
                alignment: label ? Alignment.centerLeft : Alignment.center,
                padding: EdgeInsets.symmetric(horizontal: label ? 8 : 12),
                decoration: BoxDecoration(
                  color: switch (row) {
                    -1 => const Color(0xFFEAF1FA),
                    3 => selectedFill,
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
                      border: Border(top: BorderSide(color: summaryBorder)),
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
                                    style: const TextStyle(
                                      color: navy,
                                      fontWeight: FontWeight.w700,
                                    ),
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
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              row: -1,
                                              number: true,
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
                                                    textAlign: row < 5
                                                        ? TextAlign.center
                                                        : TextAlign.left,
                                                    style: TextStyle(
                                                      color: row == 3
                                                          ? blue
                                                          : summaryText,
                                                      fontWeight: row == 3
                                                          ? FontWeight.w800
                                                          : FontWeight.w600,
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                                row: row,
                                                number: row < 5,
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
