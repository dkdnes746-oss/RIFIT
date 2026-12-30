import 'dart:math' as math;
import 'dart:ui' show FontFeature, PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart';
import '../company_summary/dashboard.dart';
import '../company_summary/data.dart' show summaryWholeNumber;
import '../company_summary/pdf_report.dart';
import '../data/dart_company_profile.dart';
import '../data/models.dart' show Json;
import '../onboarding/components.dart' show navy, selectedFill;
import 'app.dart' show Panel;
import 'dart_company_summary.dart'
    show DartExternalLink, dartAmountLabel, dartPdfFiling;
import 'pdf_download_button.dart';

Widget comparisonHeading(BuildContext context, String title) => Semantics(
  container: true,
  header: true,
  child: Text(
    title,
    style: Theme.of(context).textTheme.titleMedium
        ?.copyWith(color: navy, fontWeight: FontWeight.w800),
  ),
);

class _ComparisonEvidenceRow extends StatelessWidget {
  const _ComparisonEvidenceRow({
    super.key,
    required this.profile,
    required this.field,
    required this.period,
    required this.hasCommonBasis,
  });

  final DartCompanyProfile profile;
  final RevenueField field;
  final DartFinancialPeriod? period;
  final bool hasCommonBasis;

  static String _scope(Object? value) => switch (value) {
    'CFS' => '연결',
    'OFS' => '별도',
    _ => '범위 미확인',
  };

  static String _segmentLabel(Json segment, {required bool showShare}) {
    final amount = dartAmountLabel(
      segment['amount'],
      segment['currency'],
      wholeNumbers: true,
    );
    final share = segment['share'];
    return '${dartText(segment['label'])} $amount'
        '${showShare && share is num ? ' · 매출 비중 ${summaryWholeNumber(share)}%' : ''}';
  }

  List<Json> get _segments => profile
      .disclosedSegments(field.name)
      .where((row) => row['year'] == profile.reference?.year)
      .toList();

  Json get _source {
    final filing = period?.filing ?? const {};
    return filing.isNotEmpty
        ? filing
        : (profile.filings.firstOrNull ?? const {});
  }

  bool get _needsReview => profile.data['segmentStatus'] == 'unverified';

  PdfReportSection get reportSection {
    final segments = _segments;
    return PdfReportSection(
      profile.name,
      paragraphs: [
        period?.basis ?? 'DART 재무 미확인',
        if (segments.isEmpty)
          '${field.label} 매출 ${_needsReview ? '미확인' : '미공시'}',
        for (final row in segments) ...[
          '${row['year']}년 · ${_scope(row['scope'])} · ${_segmentLabel(row, showShare: true)}',
          if (row['scopeDescription'] case final String description)
            description,
        ],
      ],
      links: [dartPdfFiling(_source, '${profile.name} 공시 원문')],
    );
  }

  @override
  Widget build(BuildContext context) {
    final segments = _segments;
    final scopes = {for (final row in segments) _scope(row['scope'])};
    final needsReview = _needsReview;
    final badgeText = switch (scopes.length) {
      0 => needsReview ? '확인 필요' : '미공시',
      1 => scopes.single,
      _ => '복수 기준',
    };
    final summaries = [
      for (final segment in segments)
        '${scopes.length > 1 ? '${_scope(segment['scope'])} ' : ''}'
            '${_segmentLabel(segment, showShare: segments.length == 1)}',
    ];
    final details = [
      for (final segment in segments) ...[
        _segmentLabel(segment, showShare: true),
        if (segment['scopeDescription'] case final String description)
          description,
      ],
    ];
    final source = _source;
    final name = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          profile.name,
          style: const TextStyle(color: navy, fontWeight: FontWeight.w700),
        ),
        if (!hasCommonBasis)
          Text(
            period?.basis ?? 'DART 재무 미확인',
            style: const TextStyle(color: summarySecondary, fontSize: 12),
          ),
      ],
    );
    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: needsReview && segments.isEmpty
            ? const Color(0xFFFAEEE0)
            : selectedFill,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          badgeText,
          style: TextStyle(
            color: needsReview && segments.isEmpty
                ? const Color(0xFF80511A)
                : navy,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    final summaryContent = Text(
      summaries.isEmpty
          ? '${field.label} 매출 ${needsReview ? '미확인' : '미공시'}'
          : summaries.join(' · '),
      style: const TextStyle(color: summaryText, height: 1.45),
    );
    final summary = details.isEmpty
        ? summaryContent
        : Tooltip(message: details.join('\n'), child: summaryContent);
    final reportLink = DartExternalLink(
      url: source['url'],
      label: '원문 보기',
      unavailableLabel: '원문 미확인',
      compact: true,
      showExternalIcon: true,
    );
    final report = source.isEmpty
        ? reportLink
        : Tooltip(
            message: [
              profile.name,
              dartText(source['title'], '공시 원문'),
              if (source['filedAt'] case final String date) '$date 접수',
            ].join(' · '),
            child: reportLink,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          if (constraints.maxWidth >= 700 * scale) {
            return Row(
              children: [
                SizedBox(width: 140 * scale, child: name),
                SizedBox(
                  width: 84 * scale,
                  child: Align(alignment: Alignment.centerLeft, child: badge),
                ),
                const SizedBox(width: 12),
                Expanded(child: summary),
                const SizedBox(width: 12),
                report,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [name, badge, report],
              ),
              summary,
            ],
          );
        },
      ),
    );
  }
}

class BuyerComparisonTable extends StatefulWidget {
  const BuyerComparisonTable({
    super.key,
    required this.companies,
    required this.field,
    required this.onOpen,
    this.reportTitle = '업체 비교',
    this.reportSections,
  });

  final List<ComparisonCompany> companies;
  final RevenueField field;
  final ValueChanged<ComparisonCompany> onOpen;
  final String reportTitle;
  final List<PdfReportSection> Function()? reportSections;

  @override
  State<BuyerComparisonTable> createState() => _BuyerComparisonTableState();
}

class _BuyerComparisonTableState extends State<BuyerComparisonTable> {
  final _horizontal = ScrollController();

  void _stepColumn(BuildContext context, double width, int direction) {
    if (!_horizontal.hasClients) return;
    final offset = _horizontal.offset / width;
    final column = direction > 0
        ? (offset + .01).floor() + 1
        : (offset - .01).ceil() - 1;
    final target = (width * column)
        .clamp(0.0, _horizontal.position.maxScrollExtent)
        .toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _horizontal.jumpTo(target);
    } else {
      _horizontal.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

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
              wholeNumbers: true,
            ),
        ],
    ];
    final textScale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    final basisLabel = switch (basisPeriod) {
      final period? => '${period.year}년 ${period.scopeLabel} 재무',
      _ when official => '공시 기준이 다르거나 미확인 · 개별 수치 표시',
      _ => '별도 재무 기준',
    };
    final basis = [
      for (final company in widget.companies)
        if (company.dartProfile == null)
          if (company.scope == null)
            '${company.name} · 회계 범위 미확인'
          else if (company.scope != comparisonScope)
            '${company.name} · 연결 재무'
          else if (company.fieldScope != company.scope)
            '${company.name} · 분야 매출 범위 ${company.fieldScope == null ? '미확인' : '다름'}',
    ];
    final unitLabel = basisPeriod?.currency == 'KRW'
        ? '금액 단위 · 억 원'
        : official
        ? '금액 · 원화는 억 원, 외화는 원문 통화'
        : '$comparisonYear 회계연도 · 금액 단위: 억 원';
    final evidence = [
      for (final profile in profiles)
        _ComparisonEvidenceRow(
          key: ValueKey('comparison-evidence-${profile.id}'),
          profile: profile,
          field: widget.field,
          period: periodFor(profile),
          hasCommonBasis: basisPeriod != null,
        ),
    ];

    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 12),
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
              PdfDownloadButton(
                key: ValueKey((
                  'comparison-pdf',
                  widget.field,
                  widget.companies.map((company) => company.id).join(','),
                )),
                report: () => PdfReport(
                  title: widget.reportTitle,
                  subject: widget.field.label,
                  landscape: true,
                  sections: [
                    PdfReportSection(
                      '${widget.companies.length}개 업체 핵심 지표',
                      paragraphs: [
                        '$basisLabel · $unitLabel',
                        official ? 'OpenDART 공시 자료' : '샘플 · 가상 데이터',
                        ...basis,
                      ],
                      columns: [
                        '비교 항목',
                        for (final company in widget.companies) company.name,
                      ],
                      rows: [
                        for (final (index, label) in rows.indexed)
                          [label, for (final column in values) column[index]],
                      ],
                    ),
                    if (evidence.isNotEmpty) _reportEvidence(evidence),
                    ...?widget.reportSections?.call(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Text(
                '$basisLabel · ${widget.field.label}',
                style: const TextStyle(
                  color: summarySecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                unitLabel,
                style: const TextStyle(color: summarySecondary, fontSize: 13),
              ),
            ],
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
                  ? math.min(125.0, box.maxWidth * .39)
                  : 185.0;
              final available = box.maxWidth - labelWidth;
              final compact = box.maxWidth < 490;
              // Start narrow tables with one whole supplier visible.
              final fixedMinimum = compact
                  ? math.max(available, 160.0 * math.min(textScale, 1.6))
                  : 145.0 * math.min(textScale, 1.6);
              final columnsWidth = math.max(
                available,
                fixedMinimum * widget.companies.length,
              );
              final overflow = columnsWidth > available + 1;
              final dataWidth = columnsWidth / widget.companies.length;
              final nameStyle = Theme.of(context).textTheme.labelLarge
                  ?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    letterSpacing: -.2,
                  );
              final direction = Directionality.of(context);
              final scaler = MediaQuery.textScalerOf(context);
              var headingHeight = (compact ? 60.0 : 52.0) * textScale;
              for (final company in widget.companies) {
                final painter = TextPainter(
                  text: TextSpan(text: company.name, style: nameStyle),
                  textDirection: direction,
                  textScaler: scaler,
                )..layout(maxWidth: dataWidth - 32);
                headingHeight = math.max(headingHeight, painter.height + 16);
                painter.dispose();
              }

              Widget cell(
                Widget child, {
                required int row,
                bool label = false,
                bool number = false,
              }) => Container(
                height: row == -1
                    ? headingHeight
                    : (row == 4
                              ? (compact ? 70.0 : 54.0)
                              : compact
                              ? 60.0
                              : 52.0) *
                          textScale,
                alignment: label ? Alignment.centerLeft : Alignment.center,
                padding: EdgeInsets.symmetric(horizontal: label ? 8 : 12),
                decoration: BoxDecoration(
                  color: switch (row) {
                    -1 => const Color(0xFFEEF1F7),
                    3 || 4 => const Color(0xFFF5F8FC),
                    _ => label ? const Color(0xFFFAFBFC) : Colors.white,
                  },
                  border: Border(
                    bottom: const BorderSide(color: summaryBorder),
                    right: const BorderSide(color: Color(0xFFE2E8F0)),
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
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '표를 좌우로 밀어 업체를 비교하세요.',
                            style: TextStyle(
                              color: summarySecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        ListenableBuilder(
                          listenable: _horizontal,
                          builder: (context, _) {
                            final offset = _horizontal.hasClients
                                ? _horizontal.offset
                                : 0.0;
                            return Row(
                              children: [
                                IconButton(
                                  tooltip: '이전 업체',
                                  onPressed: offset > .5
                                      ? () =>
                                            _stepColumn(context, dataWidth, -1)
                                      : null,
                                  icon: const Icon(Icons.chevron_left),
                                ),
                                IconButton(
                                  tooltip: '다음 업체',
                                  onPressed:
                                      offset < columnsWidth - available - .5
                                      ? () => _stepColumn(context, dataWidth, 1)
                                      : null,
                                  icon: const Icon(Icons.chevron_right),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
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
                                primary: false,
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
                                                  style: nameStyle,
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
                                                      color: row < 3
                                                          ? navy
                                                          : summaryText,
                                                      fontSize: row < 3
                                                          ? (compact ? 16 : 18)
                                                          : 14,
                                                      height: 1.28,
                                                      fontWeight: row < 3
                                                          ? FontWeight.w700
                                                          : FontWeight.w500,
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
          if (official) ...[
            const SizedBox(height: 20),
            const Text(
              '업체별 공시 근거',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: summaryText,
              ),
            ),
            const SizedBox(height: 10),
            for (final item in evidence) ...[
              const Divider(height: 1, color: summaryBorder),
              item,
            ],
          ],
        ],
      ),
    );
  }
}

PdfReportSection _reportEvidence(List<_ComparisonEvidenceRow> evidence) {
  final sources = evidence.map((item) => item.reportSection).toList();
  return PdfReportSection(
    '업체별 공시 근거',
    columns: ['업체', '공시 기준', '분야 매출과 범위'],
    rows: [
      for (final source in sources)
        [
          source.title,
          source.paragraphs.first,
          source.paragraphs.skip(1).join('\n'),
        ],
    ],
    links: [for (final source in sources) ...source.links],
  );
}
