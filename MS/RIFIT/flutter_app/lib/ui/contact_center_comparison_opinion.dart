import 'package:material_ui/material_ui.dart';

import '../company_summary/contact_center_opinion.dart';
import '../company_summary/dashboard.dart' show summaryText;
import '../company_summary/pdf_report.dart';
import '../onboarding/components.dart' show blue, navy;
import 'app.dart' show Panel;
import 'buyer_comparison_table.dart' show comparisonHeading;
import 'dart_company_summary.dart' show DartExternalLink;

const _headingColor = Color(0xFFEDF3FC);
const _line = Color(0xFFDDE6F1);
const _text = TextStyle(color: summaryText, fontSize: 15, height: 1.55);
const _meta = TextStyle(color: summaryText, fontSize: 13, height: 1.5);
const _financialNote =
    '현금 단위는 억 원입니다. 성장률은 전년 대비이며, $ktIsLegalName의 매출과 영업이익은 계속영업 기준, 현금은 별도 재무제표 전사 기준입니다.';

class ContactCenterComparisonOpinion extends StatelessWidget {
  const ContactCenterComparisonOpinion({super.key});

  @override
  Widget build(BuildContext context) => const Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OpinionHeading(),
        SizedBox(height: 14),
        _FinancialHistory(),
        SizedBox(height: 20),
        Text(
          '발주 조건별 검토 의견',
          style: TextStyle(
            color: navy,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(height: 8),
        ..._conditions,
      ],
    ),
  );

  static const _conditions = [
    _ConditionOpinion(
      condition: '상담센터 운영 위탁',
      company: '$ktIsLegalName 우선 검토',
      rationale: '일반 컨택센터 위탁운영을 공시했고, 2025년 매출은 8%, 영업이익은 5% 늘었습니다. 매출에는 합병 효과가 반영됐고 영업활동 현금흐름은 613억 원에서 362억 원으로 줄었습니다.',
      followUp: '유사한 상담 채널과 규모의 운영 이력, 초기 인력 배치와 인건비 조달 계획을 확인하세요.',
    ),
    _ConditionOpinion(
      condition: '시스템 구축과 운영을 함께 위탁',
      company: '$hyosungItxLegalName 우선 검토',
      rationale: '컨택센터 구축·운영과 AICC 인프라 사업을 공시했습니다. 2023년부터 매출이 해마다 늘고 2025년 영업활동 현금흐름은 전년과 비슷했지만, 기말 현금및현금성자산은 62억 원에서 28억 원으로 줄었습니다.',
      followUp: '기존 시스템 연동 범위와 검수 기준을 정하고, 구축비와 운영비를 구분해 지급 일정을 확인하세요.',
    ),
    _ConditionOpinion(
      condition: '인건비 선지급과 긴 정산 주기',
      company: '$ktCsLegalName 조건부 우선 검토',
      rationale: '2025년 기말 현금및현금성자산은 777억 원으로 비교 업체 중 가장 많고, 영업이익은 22억 원 적자에서 191억 원 흑자로 돌아섰습니다. 다만 매출은 1% 감소했고 영업활동 현금흐름은 2023년부터 해마다 줄었습니다.',
      followUp: '실제로 사용할 수 있는 현금, 단기 지급 의무, 유사 현장의 운영 이력을 확인한 뒤 정산 조건을 협의하세요.',
    ),
  ];

  static List<PdfReportSection> get reportSections => [
    PdfReportSection(
      '종합 의견 · 2023~2025년 별도 재무',
      paragraphs: [_financialNote],
      columns: [
        '업체',
        for (final (title, period) in _FinancialHistory._columns)
          '$title\n$period',
      ],
      rows: [
        for (final source in contactCenterOpinionSources)
          [source.name, ..._FinancialHistory.values(source)],
      ],
      links: [
        for (final source in contactCenterOpinionSources)
          (label: '${source.name} 공시 원문', url: source.filingUrl),
      ],
    ),
    for (final opinion in _conditions)
      PdfReportSection(
        '${opinion.condition} · ${opinion.company}',
        paragraphs: [opinion.rationale, '확인할 점 · ${opinion.followUp}'],
      ),
  ];
}

class _OpinionHeading extends StatelessWidget {
  const _OpinionHeading();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      comparisonHeading(context, '종합 의견'),
      const SizedBox(height: 4),
      const Text('2023~2025년 별도 재무와 공시된 업무 범위를 바탕으로 검토했습니다.', style: _meta),
    ],
  );
}

class _FinancialHistory extends StatelessWidget {
  const _FinancialHistory();

  static const _columns = [
    ('매출 성장률', '2024 → 2025'),
    ('영업이익 성장률', '2024 → 2025'),
    ('영업활동 현금흐름', '2023 → 2024 → 2025'),
    ('기말 현금및현금성자산', '2023 → 2024 → 2025'),
  ];

  static List<String> values(ContactCenterOpinionSource source) => [
    source.salesGrowth,
    source.profitGrowth,
    source.cashFlow,
    source.cashEquivalents,
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth < 695 ? _stackedHistory() : _historyTable(),
      ),
      const SizedBox(height: 8),
      const Text(_financialNote, style: _meta),
      Wrap(
        spacing: 2,
        children: [
          for (final source in contactCenterOpinionSources)
            DartExternalLink(
              url: source.filingUrl,
              label: '${source.name} 공시 원문',
              compact: true,
              showExternalIcon: true,
            ),
        ],
      ),
    ],
  );

  Widget _historyTable() => Table(
    columnWidths: const {0: FlexColumnWidth(.95), 4: FlexColumnWidth(1.25)},
    border: const TableBorder(horizontalInside: BorderSide(color: _line)),
    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
    children: [
      TableRow(
        decoration: const BoxDecoration(color: _headingColor),
        children: [
          _tableCell('업체', emphasized: true),
          for (final (title, years) in _columns)
            _tableCell(title, emphasized: true, years: years),
        ],
      ),
      for (final source in contactCenterOpinionSources)
        TableRow(
          children: [
            _tableCell(source.name, emphasized: true),
            for (final value in values(source)) _tableCell(value),
          ],
        ),
    ],
  );

  Widget _tableCell(String value, {bool emphasized = false, String? years}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        child: Text.rich(
          TextSpan(
            text: value,
            children: [
              if (years != null) TextSpan(text: '\n$years', style: _meta),
            ],
          ),
          textAlign: TextAlign.center,
          style: emphasized
              ? _meta.copyWith(color: navy, fontWeight: FontWeight.w800)
              : _meta.copyWith(fontWeight: FontWeight.w600),
        ),
      );

  Widget _stackedHistory() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('성장률 2024 → 2025  ·  현금 2023 → 2024 → 2025', style: _meta),
      const SizedBox(height: 8),
      for (final source in contactCenterOpinionSources)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: _headingColor,
              borderRadius: BorderRadius.all(Radius.circular(8)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.name,
                    style: _text.copyWith(
                      color: navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  for (final (index, value) in values(source).indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text.rich(
                        TextSpan(
                          text: _columns[index].$1,
                          children: [
                            TextSpan(
                              text: '  $value',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        style: _meta,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class _ConditionOpinion extends StatelessWidget {
  const _ConditionOpinion({
    required this.condition,
    required this.company,
    required this.rationale,
    required this.followUp,
  });

  final String condition;
  final String company;
  final String rationale;
  final String followUp;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: _line)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                condition,
                style: _text.copyWith(color: navy, fontWeight: FontWeight.w800),
              ),
              Text(
                company,
                style: _text.copyWith(color: blue, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(rationale, style: _text),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              text: '확인할 점  ',
              style: const TextStyle(color: navy, fontWeight: FontWeight.w700),
              children: [
                TextSpan(
                  text: followUp,
                  style: _meta.copyWith(fontWeight: FontWeight.w500),
                ),
              ],
            ),
            style: _meta,
          ),
        ],
      ),
    ),
  );
}
