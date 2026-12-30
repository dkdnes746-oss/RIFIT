import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart' show hyosungItxProfileId;
import '../company_summary/dashboard.dart' show summaryNumber;
import '../company_summary/data.dart' show summaryWholeNumber;
import '../company_summary/pdf_report.dart';
import '../data/dart_company_profile.dart';
import '../data/models.dart';
import '../data/trade_relations.dart';
import '../onboarding/components.dart' show navy;
import 'app.dart' show Panel, StatusLabel;
import 'buyer_workspace_style.dart';
import 'pdf_download_button.dart';

String dartAmountLabel(
  Object? value,
  Object? currency, {
  bool wholeNumbers = false,
}) {
  if (value is! num) return '미공시';
  if (currency == 'KRW') {
    if (value != 0 && value.abs() < (wholeNumbers ? 5e7 : 1e7)) {
      return '${wholeNumbers ? summaryWholeNumber(value) : value.round()}원';
    }
    final inHundredMillionWon = value / 1e8;
    return '${wholeNumbers ? summaryWholeNumber(inHundredMillionWon) : inHundredMillionWon.toStringAsFixed(2)}억 원';
  }
  return '${wholeNumbers ? summaryWholeNumber(value) : summaryNumber(value.toDouble())} ${dartText(currency, '')}'
      .trim();
}

String _dashboardAmount(Object? value, Object? currency) =>
    dartAmountLabel(value, currency, wholeNumbers: true);

String dartFieldLabel(Object? value) =>
    RevenueField.values
        .where((field) => field.name == value)
        .firstOrNull
        ?.label ??
    '분야 범위 확인 필요';

typedef _DashboardOpinion = ({List<TextSpan> paragraphs, Json filing});

const _opinionBasis = '2023~2025년 연결 공시 기준';
const _opinionEmphasis = TextStyle(fontWeight: FontWeight.w700);

_DashboardOpinion? _hyosungDashboardOpinion(DartCompanyProfile profile) {
  if (profile.id != hyosungItxProfileId) return null;

  const annualReceipt = '20260318001001';
  final years = profile.years.where((row) => row.scope == 'CFS').toList()
    ..sort((a, b) => b.year.compareTo(a.year));
  final periods = years.take(3).toList().reversed.toList();
  if (periods.length != 3 ||
      periods[0].year != 2023 ||
      periods[1].year != 2024 ||
      periods[2].year != 2025 ||
      periods.last.filing['receipt'] != annualReceipt ||
      periods.any(
        (row) =>
            row.currency != 'KRW' || row.sales == null || row.profit == null,
      )) {
    return null;
  }
  final segment = profile
      .disclosedSegments(RevenueField.contactCenter.name)
      .where(
        (row) =>
            row['label'] == '컨택센터 서비스' &&
            row['scope'] == 'CFS' &&
            row['currency'] == 'KRW' &&
            row['year'] == 2025 &&
            dartMap(row['filing'])['receipt'] == annualReceipt,
      )
      .firstOrNull;
  final share = segment?['share'];
  if (segment == null ||
      share is! num ||
      !share.isFinite ||
      share < 0 ||
      share > 100) {
    return null;
  }

  String series(num? Function(DartFinancialPeriod) amount) => periods
      .map((row) => '${summaryWholeNumber(amount(row)! / 1e8)}억')
      .join(' → ');

  // The annual report's consolidated cash flow statement supplies the
  // supplemental cash measures used here alongside the approved profile.
  return (
    filing: periods.last.filing,
    paragraphs: [
      TextSpan(
        children: [
          TextSpan(text: '${profile.name}는 '),
          const TextSpan(
            text: '컨택센터 시스템 구축과 상담 운영을 함께 맡기는 사업',
            style: _opinionEmphasis,
          ),
          const TextSpan(text: '에서 검토할 만한 업체입니다. 2025년 컨택센터 서비스 매출은 '),
          TextSpan(
            text:
                '${_dashboardAmount(segment['amount'], 'KRW')}으로 전사 매출의 ${summaryWholeNumber(share)}%',
            style: _opinionEmphasis,
          ),
          const TextSpan(
            text: '를 차지했습니다. 상담 운영과 컨설팅, 시스템 구축, AI 컨택센터 인프라 운영을 함께 제공합니다.',
          ),
        ],
      ),
      TextSpan(
        children: [
          const TextSpan(text: '2023~2025년 연결 매출은 '),
          TextSpan(
            text: '${series((row) => row.sales)} 원',
            style: _opinionEmphasis,
          ),
          const TextSpan(text: '으로 늘었고, 영업이익은 '),
          TextSpan(
            text: '${series((row) => row.profit)} 원',
            style: _opinionEmphasis,
          ),
          const TextSpan(text: '으로 2025년에 일부 회복했습니다. 영업활동 현금흐름은 '),
          const TextSpan(text: '406억 → 351억 → 351억 원', style: _opinionEmphasis),
          const TextSpan(text: '으로, 2024년 감소한 뒤 비슷한 수준을 유지했습니다.'),
        ],
      ),
      const TextSpan(
        children: [
          TextSpan(text: '상담 운영만 위탁할 경우', style: _opinionEmphasis),
          TextSpan(text: ' 유사 업종의 월 상담량, 상담사 배치, 응답률과 품질관리 실적을 살펴봅니다. '),
          TextSpan(text: '시스템 구축까지 포함할 경우', style: _opinionEmphasis),
          TextSpan(text: ' 기존 시스템과의 연동 범위, AI 적용 업무, 구축 완료 기준을 제안서에 명시합니다. '),
          TextSpan(text: '인건비 선지급 부담이 큰 계약', style: _opinionEmphasis),
          TextSpan(text: '은 2025년 말 현금및현금성자산이 전년 말 '),
          TextSpan(text: '62억 원에서 29억 원', style: _opinionEmphasis),
          TextSpan(text: '으로 줄어든 점도 함께 고려합니다.'),
        ],
      ),
    ],
  );
}

class DartFilingLink extends StatelessWidget {
  const DartFilingLink({super.key, required this.filing, this.lead});

  final Json filing;
  final String? lead;

  @override
  Widget build(BuildContext context) {
    if (filing.isEmpty) return const Text('공시출처 미확인');
    return DartExternalLink(
      url: filing['url'],
      label: [
        ?lead,
        dartText(filing['title'], '공시 원문'),
        '${dartText(filing['filedAt'])} 접수',
        if (filing['receipt'] case final String receipt) receipt,
      ].join(' · '),
    );
  }
}

class DartExternalLink extends StatelessWidget {
  const DartExternalLink({
    super.key,
    required this.url,
    required this.label,
    this.compact = false,
    this.showExternalIcon = false,
    this.unavailableLabel,
  });
  final Object? url;
  final String label;
  final bool compact;
  final bool showExternalIcon;
  final String? unavailableLabel;

  @override
  Widget build(BuildContext context) {
    final link = url is String ? Uri.tryParse(url as String) : null;
    if (link == null ||
        !['https', 'http'].contains(link.scheme) ||
        link.host.isEmpty) {
      return Text(unavailableLabel ?? label);
    }
    Future<void> open() async {
      final opened = await launchUrl(
        link,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(const SnackBar(content: Text('원문을 열 수 없습니다.')));
      }
    }

    final button = showExternalIcon
        ? TextButton.icon(
            onPressed: open,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.north_east, size: 14),
            label: Text(label),
          )
        : TextButton(onPressed: open, child: Text(label));
    return compact
        ? button
        : Align(alignment: Alignment.centerLeft, child: button);
  }
}

class DartCompanySummary extends StatefulWidget {
  const DartCompanySummary({
    super.key,
    required this.profile,
    this.loadTradeRelations,
  });
  final DartCompanyProfile profile;
  final Future<List<TradeRelation>> Function(String companyId)?
  loadTradeRelations;

  @override
  State<DartCompanySummary> createState() => _DartCompanySummaryState();
}

class _DartCompanySummaryState extends State<DartCompanySummary> {
  late String _scope = widget.profile.reference?.scope ?? 'CFS';
  late var _tradeRelations = _loadTradeRelations();

  Future<List<TradeRelation>> _loadTradeRelations() async {
    final id = widget.profile.id;
    final preview = loadLocalTradeRelations(id);
    if (preview.isNotEmpty) return preview;
    final approved =
        await widget.loadTradeRelations?.call(id) ?? const <TradeRelation>[];
    List<TradeRelation> references;
    try {
      references = await loadPublishedTradeReferences(id);
    } on Exception {
      if (approved.isEmpty) rethrow;
      return approved;
    }
    final keys = {
      for (final row in approved) (row.displayName, row.field, row.work),
    };
    return [
      ...approved,
      for (final row in references)
        if (keys.add((row.displayName, row.field, row.work))) row,
    ];
  }

  @override
  void didUpdateWidget(covariant DartCompanySummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.profile.id != oldWidget.profile.id) {
      _scope = widget.profile.reference?.scope ?? 'CFS';
      _tradeRelations = _loadTradeRelations();
    } else if (widget.loadTradeRelations != oldWidget.loadTradeRelations) {
      _tradeRelations = _loadTradeRelations();
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final periods = profile.years.where((row) => row.scope == _scope).toList()
      ..sort((a, b) => b.year.compareTo(a.year));
    final recent = periods.take(3).toList().reversed.toList();
    final latest = recent.lastOrNull;
    final series = recent
        .where(
          (row) =>
              row.hasAmounts &&
              row.currency != null &&
              row.currency == latest?.currency &&
              row.accounting != null &&
              row.accounting == latest?.accounting,
        )
        .toList();
    // Keep fiscal gaps on the time axis. Incompatible years are not zero.
    final trendYears = <int>[
      if (recent.isNotEmpty)
        for (
          var y = recent.first.year;
          y <= recent.last.year && y - recent.first.year < 3;
          y++
        )
          y,
    ];
    final operations = profile.operations
        .where((row) => row['field'] != 'staffing')
        .map((row) => dartFieldLabel(row['field']))
        .toSet();
    final opinion = _hyosungDashboardOpinion(profile);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CompanyOverview(
          profile: profile,
          scope: _scope,
          periods: recent,
          opinion: opinion,
        ),
        const SizedBox(height: 20),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                spacing: 10,
                children: [
                  const _DetailTitle('최근 3개년 재무'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final (code, label) in [
                        ('CFS', '연결 기준'),
                        ('OFS', '별도 기준'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _scope == code,
                          onSelected: (_) => setState(() => _scope = code),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (latest == null)
                const Text('선택한 회계 범위의 DART 자료 미확인')
              else ...[
                LayoutBuilder(
                  builder: (context, size) {
                    final table = _FinanceTable(periods: recent);
                    final supportsTrend =
                        series.where((row) => row.sales != null).length >= 2 ||
                        series.where((row) => row.profit != null).length >= 2;
                    if (!supportsTrend || trendYears.last != recent.last.year) {
                      return table;
                    }
                    final trend = _FinanceTrend(
                      periods: series,
                      years: trendYears,
                    );
                    if (size.maxWidth < 720) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [table, const SizedBox(height: 20), trend],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: trend),
                        const SizedBox(width: 28),
                        Expanded(child: table),
                      ],
                    );
                  },
                ),
                if (series.length >= 2 && series.length != recent.length) ...[
                  const SizedBox(height: 10),
                  const Text('추이는 같은 통화·회계 기준의 연도만 표시합니다.', style: _detailMeta),
                ],
                const SizedBox(height: 8),
                const Divider(color: _detailLine),
                ExpansionTile(
                  // Separate the disclosure state from PageSurface's scroll offset.
                  key: PageStorageKey(('dart-financial-sources', profile.id)),
                  tilePadding: EdgeInsets.zero,
                  title: const Text('재무 출처 및 결산기간'),
                  children: [
                    for (final row in recent)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${row.year}년 · ${row.scopeLabel}'),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${dartText(row.period['start'])} ~ ${dartText(row.period['end'])} · '
                              '${row.accounting ?? '회계 기준 미확인'}',
                            ),
                            if (row.data['status'] == 'unverified')
                              const Text('수치의 결산기간 확인 필요'),
                            DartFilingLink(filing: row.filing),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
              const Text('현금유동비율 · 정의와 산식 미확인', style: _detailMeta),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _OperatingDetails(profile: profile),
        const SizedBox(height: 20),
        FutureBuilder<List<TradeRelation>>(
          key: ValueKey(('trade-relations', profile.id)),
          future: _tradeRelations,
          builder: (context, snapshot) => TradeRelationsSection(
            rows: snapshot.data ?? const [],
            loading: snapshot.connectionState == ConnectionState.waiting,
            onRetry:
                snapshot.hasError &&
                    snapshot.connectionState == ConnectionState.done
                ? () => setState(() => _tradeRelations = _loadTradeRelations())
                : null,
          ),
        ),
        const SizedBox(height: 20),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _DetailTitle('종합 의견'),
              const SizedBox(height: 14),
              if (opinion != null) ...[
                const Text(_opinionBasis, style: _detailMeta),
                for (final paragraph in opinion.paragraphs) ...[
                  const SizedBox(height: 10),
                  Text.rich(
                    paragraph,
                    style: const TextStyle(fontSize: 15, height: 1.6),
                  ),
                ],
              ] else ...[
                _DetailFact(
                  '확인된 운영 분야',
                  operations.isEmpty
                      ? '확인된 운영 분야 자료가 없습니다.'
                      : operations.join(' · '),
                ),
                const SizedBox(height: 12),
                const _DetailFact(
                  '발주 전 확인',
                  '현장별 수행 범위, 계약의 현재 상태와 분야 매출의 집계 기준을 추가로 확인하세요.',
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class TradeRelationsSection extends StatelessWidget {
  const TradeRelationsSection({
    super.key,
    required this.rows,
    this.loading = false,
    this.onRetry,
  });
  final List<TradeRelation> rows;
  final bool loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final references = rows.where((row) => row.source != null);
    final sourceLabel =
        rows.any((row) => row.evidence == TradeEvidence.officialCase)
        ? '근거 자료'
        : '채용공고';
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _DetailTitle('거래업체 현황'),
          if (loading) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(semanticsLabel: '거래업체 자료 불러오는 중'),
          ] else if (onRetry case final retry?) ...[
            const SizedBox(height: 16),
            const Text('거래업체 자료를 불러오지 못했습니다.'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: retry, child: const Text('다시 불러오기')),
            ),
          ] else if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('채용공고에서 확인된 고객사 정보가 없습니다'),
            )
          else ...[
            const SizedBox(height: 8),
            Text(
              references.isNotEmpty
                  ? '출처 참고 자료 · $sourceLabel ${references.fold(0, (count, row) => count + row.sources.length)}건을 ${references.length}개 항목으로 묶었습니다. 현재 계약 여부는 미확인입니다.'
                  : '확인된 출처에 기재된 고객사와 업무입니다. 현재 계약 여부는 별도로 확인하세요.',
              style: _detailMeta,
            ),
            const SizedBox(height: 16),
            _relations(context),
          ],
        ],
      ),
    );
  }

  Widget _relations(BuildContext context) {
    final nameStyle = Theme.of(context).textTheme.titleMedium
        ?.copyWith(fontSize: 16, fontWeight: FontWeight.w700);
    Widget item(TradeRelation row) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 5,
              children: [
                Text(row.displayName, style: nameStyle),
                if (row.field != null) StatusLabel(row.fieldLabel),
              ],
            ),
            const SizedBox(height: 6),
            Text(row.work),
            if (row.source != null) ...[
              const SizedBox(height: 4),
              Text(row.evidence.label, style: _detailMeta),
            ],
            if (row.sources.length == 1) _tradeSource(row.sources.single),
            if (row.sources.length > 1)
              ExpansionTile(
                key: PageStorageKey((
                  'trade-sources',
                  row.sources.first['url'],
                  row.work,
                )),
                tilePadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                title: Text('출처 ${row.sources.length}건', style: _detailMeta),
                children: [
                  for (final source in row.sources)
                    _tradeSource(source, showEvidence: row.source != null),
                ],
              ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, size) {
        final columns = size.maxWidth >= 600 ? 2 : 1;
        return Column(
          children: [
            for (var index = 0; index < rows.length; index += columns) ...[
              const Divider(height: 1, color: _detailLine),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: item(rows[index])),
                  if (columns == 2) ...[
                    const SizedBox(width: 24),
                    Expanded(
                      child: index + 1 < rows.length
                          ? item(rows[index + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

Widget _tradeSource(Map<String, Object?> source, {bool showEvidence = false}) {
  final url = source['url'];
  final posted = source['postedOn'];
  final evidence = TradeEvidence.values.asNameMap()[source['evidence']];
  final official = evidence == TradeEvidence.officialCase;
  final platform =
      tradePlatforms[source['platform']] ??
      switch (url is String ? Uri.tryParse(url)?.host : null) {
        'jobkorea.co.kr' ||
        'www.jobkorea.co.kr' ||
        'm.jobkorea.co.kr' => '잡코리아',
        'albamon.com' || 'www.albamon.com' || 'm.albamon.com' => '알바몬',
        'saramin.co.kr' || 'www.saramin.co.kr' || 'm.saramin.co.kr' => '사람인',
        'www.s1.co.kr' => '에스원',
        'webzine.samkoo.com' => '삼구 웹진',
        'www.lguplus.com' => 'LG유플러스',
        _ => '출처',
      };
  return Wrap(
    spacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (showEvidence && evidence != null)
        Text(evidence.label, style: _detailMeta),
      if (posted is String)
        Text('${official ? '게시일' : '공고일'} $posted', style: _detailMeta),
      if (posted == null && evidence != null)
        const Text('게시일 미확인', style: _detailMeta),
      if (url is String)
        DartExternalLink(
          url: url,
          label: official ? '$platform 운영 사례' : '$platform 원문',
          compact: true,
        ),
    ],
  );
}

const _detailLine = Color(0xffdce5ef);
const _detailTint = Color(0xfff4f7fb);
const _detailMeta = TextStyle(
  color: Color(0xff475569),
  fontSize: 13,
  height: 1.45,
);
const _detailValue = TextStyle(
  color: navy,
  fontWeight: FontWeight.w700,
  fontFeatures: [FontFeature.tabularFigures()],
);

class _DetailTitle extends StatelessWidget {
  const _DetailTitle(this.text, {this.size = 21});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: _detailValue.copyWith(fontSize: size, height: 1.2),
    ),
  );
}

class _DetailFact extends StatelessWidget {
  const _DetailFact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: _detailMeta),
      const SizedBox(height: 3),
      Text(value, style: const TextStyle(fontSize: 15, height: 1.5)),
    ],
  );
}

class _CompanyOverview extends StatelessWidget {
  const _CompanyOverview({
    required this.profile,
    required this.scope,
    required this.periods,
    required this.opinion,
  });
  final DartCompanyProfile profile;
  final String scope;
  final List<DartFinancialPeriod> periods;
  final _DashboardOpinion? opinion;

  @override
  Widget build(BuildContext context) {
    final overview = profile.overview;
    final source = profile.isPublicSource
        ? 'OpenDART 공개 공시'
        : profile.data['qaReviewed'] == true
        ? 'QA · OpenDART 원문 검증'
        : profile.isCatalog
        ? '공시 기반 정보'
        : 'OpenDART · 관리자 검토 완료';
    final checkedAt = profile.sourceCheckedAt;
    final date = checkedAt == null ? null : DateTime.tryParse(checkedAt);
    final koreanDate =
        date
            ?.toUtc()
            .add(const Duration(hours: 9))
            .toIso8601String()
            .split('T')
            .first ??
        checkedAt;
    return LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= 650;
        final facts = [
          if (dartText(overview['name'], '').isEmpty) ('공시 법인명', '미확인'),
          ('대표자', dartText(overview['representative'])),
          ('설립일', dartText(overview['established'])),
          ('DART 업종 코드', dartText(overview['industry'])),
          ('본점 소재지', dartText(overview['address'])),
        ];
        final inline =
            size.maxWidth >= 864 &&
            MediaQuery.textScalerOf(context).scale(14) <= 17;
        final companyDetails = <Widget>[
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              for (final (label, value) in facts)
                SizedBox(
                  width: inline
                      ? (size.maxWidth - 16 * (facts.length - 1)) *
                            (label == '본점 소재지' ? .43 : .57 / (facts.length - 1))
                      : label == '본점 소재지' ||
                            (!wide && label == '대표자') ||
                            size.maxWidth < 275
                      ? size.maxWidth
                      : (size.maxWidth - 16) / 2,
                  child: _DetailFact(label, value),
                ),
            ],
          ),
          if (overview['homepage'] != null || overview['url'] != null)
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                if (overview['homepage'] case final String homepage)
                  DartExternalLink(
                    url: homepage,
                    label: '공시 기재 홈페이지',
                    compact: true,
                    showExternalIcon: true,
                  ),
                if (overview['url'] != null)
                  DartExternalLink(
                    url: overview['url'],
                    label: 'OpenDART 기업개황',
                    compact: true,
                    showExternalIcon: true,
                  ),
              ],
            ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BuyerFocusSurface(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 24 : 16,
                vertical: wide ? 20 : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 14,
                    runSpacing: 8,
                    children: [
                      _DetailTitle(profile.name, size: wide ? 26 : 22),
                      PdfDownloadButton(
                        compact: !wide,
                        key: ValueKey(('company-pdf', profile.id, scope)),
                        report: () => _disclosureReport(
                          source: source,
                          checkedDate: koreanDate,
                          facts: facts,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusLabel(source, accent: true),
                      if (periods.lastOrNull case final latest?)
                        Text(
                          '${latest.year}년 · ${latest.scopeLabel}',
                          style: _detailMeta,
                        ),
                      if (koreanDate != null)
                        Text('자료 기준일 $koreanDate (KST)', style: _detailMeta),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(color: _detailLine),
                  const SizedBox(height: 8),
                  if (periods.lastOrNull case final latest?)
                    _FinanceHighlights(
                      period: latest,
                      segment: profile.segments
                          .where(
                            (row) =>
                                row['mixed'] != true &&
                                row['year'] == latest.year &&
                                row['scope'] == latest.scope &&
                                row['currency'] == latest.currency &&
                                row['amount'] is num,
                          )
                          .singleOrNull,
                    )
                  else
                    const Text('선택한 회계 범위의 DART 자료 미확인', style: _detailMeta),
                ],
              ),
            ),
            if (wide) ...[
              const SizedBox(height: 16),
              ...companyDetails,
            ] else
              ExpansionTile(
                key: PageStorageKey(('company-facts', profile.id)),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                title: const Text(
                  '기업 기본 정보',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                children: companyDetails,
              ),
            if (profile.filings.isEmpty)
              const Text('DART 자료 미확인', style: _detailMeta),
            if (profile.data['lastCheckFailed'] == true)
              const Text('최근 DART 조회 실패 · 마지막 승인 자료 표시', style: _detailMeta),
          ],
        );
      },
    );
  }

  PdfReport _disclosureReport({
    required String source,
    required String? checkedDate,
    required List<(String, String)> facts,
  }) => PdfReport(
    title: '기업정보 대시보드',
    subject: profile.name,
    sections: [
      PdfReportSection(
        '기업 개요',
        paragraphs: [
          [
            source,
            if (checkedDate != null) '자료 기준일 $checkedDate (KST)',
          ].join(' · '),
          if (profile.data['lastCheckFailed'] == true)
            '최근 DART 조회 실패 · 마지막 승인 자료',
          for (final (label, value) in facts) '$label · $value',
        ],
      ),
      PdfReportSection(
        '최근 3개년 재무 · ${_scopeLabel(scope)} 기준',
        paragraphs: [
          if (periods.isEmpty) '선택한 회계 범위의 DART 자료 미확인',
          '현금유동비율 · 정의와 산식 미확인',
        ],
        columns: periods.isEmpty ? [] : ['회계연도', '매출액', '영업이익', '공시 기준'],
        rows: [
          for (final row in periods)
            [
              '${row.year}년',
              _dashboardAmount(row.sales, row.currency),
              _dashboardAmount(row.profit, row.currency),
              '${row.currency ?? '통화 미확인'} · ${row.accounting ?? '회계 기준 미확인'}\n'
                  '${dartText(row.period['start'])} ~ ${dartText(row.period['end'])}'
                  '${row.data['status'] == 'unverified' ? '\n결산기간 확인 필요' : ''}',
            ],
        ],
        links: [
          for (final row in periods)
            dartPdfFiling(row.filing, '${row.year}년 재무'),
        ],
      ),
      PdfReportSection(
        '운영 분야 · 분야별 매출',
        paragraphs: [
          if (profile.segments.isEmpty)
            profile.data['segmentStatus'] == 'unverified'
                ? '분야별 매출 확인 필요'
                : '분야별 매출 미공시',
        ],
        columns: profile.segments.isEmpty
            ? []
            : ['공시 항목', '사업연도 · 범위', '매출액', '비중'],
        rows: [
          for (final row in profile.segments)
            [
              dartText(row['label']),
              '${row['year'] ?? '연도 미확인'} · ${_scopeLabel(row['scope'])}',
              row['mixed'] == true
                  ? '분야별 매출 미공시 · 공시 묶음 항목'
                  : _dashboardAmount(row['amount'], row['currency']),
              if (row['share'] case final num share
                  when row['mixed'] != true && share >= 0 && share <= 100)
                '${summaryWholeNumber(share)}%'
              else
                '미공시',
            ],
        ],
        links: [
          for (final row in profile.segments)
            dartPdfFiling(dartMap(row['filing']), dartText(row['label'])),
        ],
      ),
      PdfReportSection(
        opinion == null ? '운영 근거와 발주 전 확인' : '운영 근거',
        paragraphs: [
          if (profile.operations.isEmpty) '공시상 운영 근거 미확인',
          for (final row in profile.operations)
            '${row['sourceType'] == 'company-website' ? '공식 홈페이지 운영 안내' : '공시상 운영 확인'} · '
                '${dartFieldLabel(row['field'])} · ${dartText(row['excerpt'])}',
          for (final row in profile.purposes)
            '정관 목적 기재 · ${dartFieldLabel(row['field'])} · ${dartText(row['excerpt'])}',
          for (final row in profile.customers)
            '공시에서 확인된 계약 · ${dartText(row['label'])} · ${dartText(row['excerpt'])} · '
                '공시 계약기간 ${dartText(row['contractPeriod'])}',
          if ([
            ...profile.operations,
            ...profile.purposes,
          ].any((row) => row['field'] == 'staffing'))
            '근로자파견 · 허가 여부 미확인',
          if (opinion == null) '현장별 수행 범위, 계약의 현재 상태와 분야 매출의 집계 기준을 추가로 확인하세요.',
        ],
        links: [
          for (final row in profile.operations)
            if (row['sourceType'] == 'company-website')
              (label: dartText(row['label'], '공식 홈페이지 확인'), url: row['url'])
            else
              dartPdfFiling(
                dartMap(row['filing']),
                dartFieldLabel(row['field']),
              ),
          for (final row in profile.customers)
            dartPdfFiling(dartMap(row['filing']), dartText(row['label'])),
        ],
      ),
      if (opinion case final assessment?)
        PdfReportSection(
          '종합 의견 · $_opinionBasis',
          paragraphs: assessment.paragraphs
              .map((paragraph) => paragraph.toPlainText())
              .toList(),
          links: [dartPdfFiling(assessment.filing, '종합 의견 출처')],
        ),
    ],
  );
}

ReportLink dartPdfFiling(Json filing, String label) => (
  label: [
    label,
    if (filing['title'] case final String title) title,
    if (filing['filedAt'] case final String date) '$date 접수',
  ].join(' · '),
  url: filing['url'],
);

class _FinanceHighlights extends StatelessWidget {
  const _FinanceHighlights({required this.period, this.segment});
  final DartFinancialPeriod period;
  final Json? segment;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      ('매출액', period.sales),
      ('영업이익', period.profit),
      if (segment case final row?)
        ('분야별 매출 · ${dartText(row['label'])}', row['amount'] as num?),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final columns = w >= 690 * scale
            ? metrics.length
            : w >= 270 * scale
            ? 2
            : 1;
        const gap = 12.0;
        final cellWidth = (w - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: 16,
          children: [
            for (final (idx, metric) in metrics.indexed)
              SizedBox(
                width: idx == 2 && columns < 3 ? w : cellWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: idx % columns == 0
                        ? null
                        : const Border(left: BorderSide(color: _detailLine)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: idx % columns == 0
                          ? 0
                          : w > 640
                          ? 22
                          : 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          metric.$1,
                          style: _detailMeta.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _dashboardAmount(metric.$2, period.currency),
                          style: _detailValue.copyWith(
                            letterSpacing: -.55,
                            fontSize: metric.$2 == null
                                ? 18
                                : columns == 3
                                ? 29
                                : 22,
                            color: idx == 2
                                ? const Color(0xFF116F70)
                                : const Color(0xFF172D46),
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _FinanceTable extends StatelessWidget {
  const _FinanceTable({required this.periods});
  final List<DartFinancialPeriod> periods;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _DetailTitle('연도별 수치', size: 16),
      const SizedBox(height: 8),
      Table(
        columnWidths: const {0: FlexColumnWidth(.72)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: const TableBorder(
          horizontalInside: BorderSide(color: _detailLine),
        ),
        children: [
          TableRow(
            decoration: const BoxDecoration(color: _detailTint),
            children: [
              _cell('회계연도', heading: true),
              _cell('매출액', heading: true, numeric: true),
              _cell('영업이익', heading: true, numeric: true),
            ],
          ),
          for (final row in periods)
            TableRow(
              children: [
                _cell('${row.year}년'),
                _cell(_dashboardAmount(row.sales, row.currency), numeric: true),
                _cell(
                  _dashboardAmount(row.profit, row.currency),
                  numeric: true,
                ),
              ],
            ),
        ],
      ),
    ],
  );

  Widget _cell(String value, {bool heading = false, bool numeric = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
        child: Text(
          value,
          textAlign: numeric ? TextAlign.right : TextAlign.left,
          style: heading
              ? _detailMeta.copyWith(fontWeight: FontWeight.w700)
              : _detailValue.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
        ),
      );
}

class _FinanceTrend extends StatelessWidget {
  const _FinanceTrend({required this.periods, required this.years});
  final List<int> years;
  final List<DartFinancialPeriod> periods;

  @override
  Widget build(BuildContext context) {
    final currency = periods.last.currency!;
    final unitFactor = currency == 'KRW' ? 1e8 : 1.0;
    final axis = [
      for (final year in years)
        periods.where((p) => p.year == year).firstOrNull,
    ];
    final plots = [
      for (final (label, color, values) in [
        ('매출액', const Color(0xFF3158C7), [for (final row in axis) row?.sales]),
        (
          '영업이익',
          const Color(0xFF087771),
          [for (final row in axis) row?.profit],
        ),
      ])
        if (values.whereType<num>().length >= 2)
          Semantics(
            label: [
              label,
              for (final (index, year) in years.indexed)
                '$year년 ${_dashboardAmount(values[index], currency)}',
            ].join(', '),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: _detailValue.copyWith(fontSize: 14, color: color),
                ),
                _TrendPlot(
                  color: color,
                  values: [
                    for (final value in values)
                      value == null ? null : value / unitFactor,
                  ],
                  years: years,
                ),
              ],
            ),
          ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const _DetailTitle('재무 추이', size: 16),
            Text(
              '${periods.last.scopeLabel} · ${currency == 'KRW' ? '억 원' : currency} · 지표별 눈금',
              style: _detailMeta,
            ),
          ],
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, size) {
            if (plots.length > 1 &&
                size.maxWidth >=
                    MediaQuery.textScalerOf(context).scale(14) * 32) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: plots.first),
                  const SizedBox(width: 28),
                  Expanded(child: plots.last),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: plots,
            );
          },
        ),
      ],
    );
  }
}

class _TrendPlot extends StatelessWidget {
  const _TrendPlot({
    required this.color,
    required this.values,
    required this.years,
  });
  final Color color;
  final List<double?> values;
  final List<int> years;

  @override
  Widget build(BuildContext context) {
    final observed = values.whereType<double>();
    final lower = observed.reduce(math.min);
    final upper = observed.reduce(math.max);
    final span = math.max(upper - lower, (upper.abs() + lower.abs()) * .01);
    final step = span <= 1
        ? 1.0
        : math.pow(10, (math.log(span) / math.ln10).floor()).toDouble();
    final min = ((lower - span * .15) / step).floor() * step;
    final max = math.max(
      min + step,
      ((upper + span * .15) / step).ceil() * step,
    );
    return Column(
      children: [
        SizedBox(
          height: 94,
          child: Stack(
            children: [
              Positioned.fill(
                top: 26,
                bottom: 8,
                child: CustomPaint(
                  painter: _DartTrend(values, min, max, color),
                ),
              ),
              Row(
                children: [
                  for (final value in values)
                    Expanded(
                      child: Align(
                        alignment: Alignment(
                          0,
                          value == null
                              ? 0
                              : 2 * (max - value) / (max - min) - 1,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(
                            bottom: 12,
                            left: 2,
                            right: 2,
                          ),
                          child: SizedBox(
                            height: 22,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                value == null
                                    ? '미확인'
                                    : value != 0 && value.abs() < .5
                                    ? (value < 0 ? '−1 초과' : '1 미만')
                                    : summaryWholeNumber(value),
                                style: _detailValue.copyWith(
                                  fontSize: 14,
                                  color: value == null
                                      ? _detailMeta.color
                                      : color,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Row(
          children: [
            for (final year in years)
              Expanded(
                child: Text(
                  '$year년',
                  textAlign: TextAlign.center,
                  style: _detailMeta,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DartTrend extends CustomPainter {
  const _DartTrend(this.values, this.min, this.max, this.color);

  final List<double?> values;
  final double min;
  final double max;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    double y(double amount) => size.height * (max - amount) / (max - min);
    final grid = Paint()..color = _detailLine;
    for (final height in {0.0, if (min < 0 && max > 0) y(0), size.height}) {
      canvas.drawLine(Offset(0, height), Offset(size.width, height), grid);
    }
    final line = Paint()
      ..color = color
      ..strokeWidth = 2;
    Offset? previous;
    for (final (index, value) in values.indexed) {
      if (value == null) {
        previous = null;
        continue;
      }
      final point = Offset(size.width * (index + .5) / values.length, y(value));
      if (previous != null) {
        if (min >= 0) {
          final area = Path()
            ..moveTo(previous.dx, size.height)
            ..lineTo(previous.dx, previous.dy)
            ..lineTo(point.dx, point.dy)
            ..lineTo(point.dx, size.height)
            ..close();
          canvas.drawPath(area, Paint()..color = color.withValues(alpha: .065));
        }
        canvas.drawLine(previous, point, line);
      }
      canvas.drawCircle(point, 4.5, line);
      canvas.drawCircle(point, 2, Paint()..color = Colors.white);
      previous = point;
    }
  }

  @override
  bool shouldRepaint(_DartTrend oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.min != min ||
      oldDelegate.max != max ||
      oldDelegate.color != color;
}

class _OperatingDetails extends StatelessWidget {
  const _OperatingDetails({required this.profile});
  final DartCompanyProfile profile;

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DetailTitle('운영 분야 · 분야별 매출'),
        const SizedBox(height: 14),
        if (profile.segments.isEmpty)
          Text(
            profile.data['segmentStatus'] == 'unverified'
                ? '분야별 매출 확인 필요'
                : '분야별 매출 미공시',
          ),
        for (final (index, row) in profile.segments.indexed) ...[
          if (index > 0) const Divider(height: 24, color: _detailLine),
          _RevenueSegment(row: row),
        ],
        const Divider(height: 28, color: _detailLine),
        const _DetailTitle('운영 근거', size: 16),
        if (profile.operations.isEmpty) ...[
          const SizedBox(height: 8),
          const Text('공시상 운영 근거 미확인'),
        ],
        for (final row in profile.operations)
          if (row['sourceType'] == 'company-website')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DetailFact(
                    '공식 홈페이지 운영 안내 · ${dartFieldLabel(row['field'])}',
                    dartText(row['excerpt']),
                  ),
                  DartExternalLink(
                    url: row['url'],
                    label: dartText(row['label'], '공식 홈페이지 확인'),
                  ),
                ],
              ),
            )
          else
            _evidence(row, '공시상 운영 확인 · ${dartFieldLabel(row['field'])}'),
        for (final row in profile.purposes)
          _evidence(row, '정관 목적 기재 · ${dartFieldLabel(row['field'])}'),
        if ([
          ...profile.purposes,
          ...profile.operations,
        ].any((row) => row['field'] == 'staffing'))
          const Text('근로자파견 · 허가 여부 미확인', style: _detailMeta),
        for (final row in profile.customers)
          _evidence(
            row,
            '공시에서 확인된 계약 · ${dartText(row['label'])}',
            body:
                '${dartText(row['excerpt'])} · 공시 계약기간 ${dartText(row['contractPeriod'])}',
          ),
      ],
    ),
  );

  Widget _evidence(Json row, String label, {String? body}) {
    final filing = dartMap(row['filing']);
    final year = row['year'] ?? filing['year'];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DetailFact(label, body ?? dartText(row['excerpt'])),
          Text(
            '${year == null ? '사업연도 미확인' : '$year 사업연도'} · '
            '${_scopeLabel(row['scope'] ?? filing['scope'])}',
            style: _detailMeta,
          ),
          DartFilingLink(filing: filing),
        ],
      ),
    );
  }
}

String _scopeLabel(Object? scope) => switch (scope) {
  'CFS' => '연결',
  'OFS' => '별도',
  _ => '연결·별도 범위 미확인',
};

class _RevenueSegment extends StatelessWidget {
  const _RevenueSegment({required this.row});
  final Json row;

  @override
  Widget build(BuildContext context) {
    final mixed = row['mixed'] == true;
    final share = row['share'];
    final showShare = !mixed && share is num && share >= 0 && share <= 100;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DetailTitle(dartText(row['label']), size: 18),
        const SizedBox(height: 5),
        Text(
          mixed
              ? '분야별 매출 미공시 · 공시 묶음 항목'
              : _dashboardAmount(row['amount'], row['currency']),
          style: _detailValue.copyWith(fontSize: 19),
        ),
        Text(
          '${row['year'] ?? '연도 미확인'} · ${_scopeLabel(row['scope'])} · '
          '공시 ${dartText(row['reportedValue'])} ${dartText(row['unit'], '')}',
          style: _detailMeta,
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showShare)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: details),
              const SizedBox(width: 10),
              Semantics(
                label: '전체 매출 대비 ${summaryWholeNumber(share)}%',
                excludeSemantics: true,
                child: SizedBox(
                  width: 92,
                  child: Column(
                    children: [
                      SizedBox.square(
                        dimension: 80,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CircularProgressIndicator(
                              value: share / 100,
                              color: const Color(0xFF087771),
                              backgroundColor: _detailLine,
                              strokeWidth: 7,
                            ),
                            Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${summaryWholeNumber(share)}%',
                                  style: _detailValue.copyWith(fontSize: 15),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        '전체 매출 대비',
                        style: _detailMeta,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          )
        else ...[
          details,
          if (!mixed)
            const Text('전체 매출과 동일 기준 여부 미확인 · 비중 미표시', style: _detailMeta),
        ],
        if (row['scopeDescription'] case final String scopeDescription) ...[
          const SizedBox(height: 7),
          Text(scopeDescription, style: const TextStyle(height: 1.5)),
        ],
        DartFilingLink(filing: dartMap(row['filing'])),
      ],
    );
  }
}
