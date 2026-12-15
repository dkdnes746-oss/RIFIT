import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/dashboard.dart' show summaryNumber;
import '../data/dart_company_profile.dart';
import '../data/models.dart';
import '../onboarding/components.dart' show blue, navy;
import 'app.dart' show Panel, StatusLabel;

String dartAmountLabel(Object? value, Object? currency) {
  if (value is! num) return '미공시';
  if (currency == 'KRW') {
    return value != 0 && value.abs() < 1e7
        ? '${value.toStringAsFixed(0)}원'
        : '${(value / 1e8).toStringAsFixed(2)}억 원';
  }
  return '${summaryNumber(value.toDouble())} ${dartText(currency, '')}'.trim();
}

String dartFieldLabel(Object? value) =>
    RevenueField.values
        .where((field) => field.name == value)
        .firstOrNull
        ?.label ??
    '분야 범위 확인 필요';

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
  });
  final Object? url;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final link = url is String ? Uri.tryParse(url as String) : null;
    if (link == null ||
        !['https', 'http'].contains(link.scheme) ||
        link.host.isEmpty) {
      return Text(label);
    }
    final button = TextButton(
      onPressed: () async {
        final opened = await launchUrl(
          link,
          mode: LaunchMode.externalApplication,
        );
        if (!opened && context.mounted) {
          ScaffoldMessenger.maybeOf(context)
              ?.showSnackBar(const SnackBar(content: Text('원문을 열 수 없습니다.')));
        }
      },
      child: Text(label),
    );
    return compact
        ? button
        : Align(alignment: Alignment.centerLeft, child: button);
  }
}

class DartCompanySummary extends StatefulWidget {
  const DartCompanySummary({super.key, required this.profile});
  final DartCompanyProfile profile;

  @override
  State<DartCompanySummary> createState() => _DartCompanySummaryState();
}

class _DartCompanySummaryState extends State<DartCompanySummary> {
  late String _scope = widget.profile.reference?.scope ?? 'CFS';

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
    final operations = profile.operations
        .where((row) => row['field'] != 'staffing')
        .map((row) => dartFieldLabel(row['field']))
        .toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CompanyOverview(profile: profile),
        const SizedBox(height: 20),
        Panel(
          card: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _DetailTitle('최근 3개년 재무'),
              const SizedBox(height: 8),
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
              const SizedBox(height: 12),
              if (latest == null)
                const Text('선택한 회계 범위의 DART 자료 미확인')
              else ...[
                _FinanceHighlights(period: latest),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (context, size) {
                    final table = _FinanceTable(periods: recent);
                    if (series.length < 2) return table;
                    final trend = _FinanceTrend(periods: series);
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
        Panel(
          card: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _DetailTitle('종합 의견'),
              const SizedBox(height: 14),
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
          ),
        ),
      ],
    );
  }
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
  const _CompanyOverview({required this.profile});
  final DartCompanyProfile profile;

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
    return Panel(
      card: true,
      child: LayoutBuilder(
        builder: (context, size) {
          final wide = size.maxWidth >= 650;
          final facts = [
            if (overview['name'] != profile.name)
              ('공시 법인명', dartText(overview['name'])),
            ('대표자', dartText(overview['representative'])),
            ('설립일', dartText(overview['established'])),
            ('DART 업종 코드', dartText(overview['industry'])),
            ('본점 소재지', dartText(overview['address'])),
          ];
          final addressWidth = wide ? (size.maxWidth - 16) / 2 : size.maxWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DetailTitle(profile.name, size: wide ? 34 : 27),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusLabel(source, accent: true),
                  if (koreanDate != null)
                    Text('자료 기준일 $koreanDate (KST)', style: _detailMeta),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(color: _detailLine),
              const SizedBox(height: 6),
              Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  for (final (label, value) in facts)
                    SizedBox(
                      width: label == '본점 소재지'
                          ? addressWidth
                          : wide
                          ? (size.maxWidth - 48) / 4
                          : (size.maxWidth - 16) / 2,
                      child: _DetailFact(label, value),
                    ),
                ],
              ),
              if (overview['homepage'] != null || overview['url'] != null)
                Wrap(
                  spacing: 4,
                  children: [
                    if (overview['homepage'] case final String homepage)
                      DartExternalLink(
                        url: homepage,
                        label: '공시 기재 홈페이지',
                        compact: true,
                      ),
                    if (overview['url'] != null)
                      DartExternalLink(
                        url: overview['url'],
                        label: 'OpenDART 기업개황',
                        compact: true,
                      ),
                  ],
                ),
              if (profile.filings.isEmpty)
                const Text('DART 자료 미확인', style: _detailMeta),
              if (profile.data['lastCheckFailed'] == true)
                const Text('최근 DART 조회 실패 · 마지막 승인 자료 표시', style: _detailMeta),
            ],
          );
        },
      ),
    );
  }
}

class _FinanceHighlights extends StatelessWidget {
  const _FinanceHighlights({required this.period});
  final DartFinancialPeriod period;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: ColoredBox(
      color: _detailTint,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${period.year}년 · ${period.scopeLabel}', style: _detailMeta),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, entry) in [
                  ('매출액', period.sales),
                  ('영업이익', period.profit),
                ].indexed) ...[
                  if (i != 0) const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.$1, style: _detailMeta),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              dartAmountLabel(entry.$2, period.currency),
                              maxLines: 1,
                              style: _detailValue.copyWith(
                                fontSize: 24,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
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
                _cell(dartAmountLabel(row.sales, row.currency), numeric: true),
                _cell(dartAmountLabel(row.profit, row.currency), numeric: true),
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
  const _FinanceTrend({required this.periods});
  final List<DartFinancialPeriod> periods;

  @override
  Widget build(BuildContext context) {
    final currency = periods.last.currency!;
    final unitFactor = currency == 'KRW' ? 1e8 : 1.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DetailTitle('재무 추이', size: 16),
        const SizedBox(height: 4),
        Text(
          '${periods.last.scopeLabel} · ${currency == 'KRW' ? '억 원' : currency} · 지표별 눈금',
          style: _detailMeta,
        ),
        for (final (label, color, values) in [
          ('매출액', blue, [for (final row in periods) row.sales]),
          ('영업이익', navy, [for (final row in periods) row.profit]),
        ])
          if (values.whereType<num>().length >= 2) ...[
            const SizedBox(height: 10),
            Text(
              label,
              style: _detailValue.copyWith(fontSize: 13, color: color),
            ),
            ExcludeSemantics(
              child: _TrendPlot(
                color: color,
                values: [
                  for (final value in values)
                    value == null ? null : value / unitFactor,
                ],
                years: [for (final row in periods) row.year],
              ),
            ),
          ],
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
    final step = span == 0
        ? 1.0
        : math.pow(10, (math.log(span) / math.ln10).floor()).toDouble();
    final min = ((lower - span * .15) / step).floor() * step;
    final max = math.max(
      min + step,
      ((upper + span * .15) / step).ceil() * step,
    );
    final decimals = step < 1
        ? (-math.log(step) / math.ln10).round().clamp(0, 8)
        : 0;
    String tick(double value) => value.toStringAsFixed(decimals);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 64,
          height: 67,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(tick(max), style: _detailMeta),
              Text(tick(min), style: _detailMeta),
            ],
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: SizedBox(
                  height: 51,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _DartTrend(values, min, max, color),
                  ),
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
          ),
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
      if (previous != null) canvas.drawLine(previous, point, line);
      canvas.drawCircle(point, 3, line);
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
    card: true,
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
              : dartAmountLabel(row['amount'], row['currency']),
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
                label: '전체 매출 대비 ${share.toStringAsFixed(2)}%',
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
                              color: blue,
                              backgroundColor: _detailLine,
                              strokeWidth: 7,
                            ),
                            Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${share.toStringAsFixed(2)}%',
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
