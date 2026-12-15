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
  const DartExternalLink({super.key, required this.url, required this.label});
  final Object? url;
  final String label;

  @override
  Widget build(BuildContext context) {
    final link = url is String ? Uri.tryParse(url as String) : null;
    if (link == null ||
        !['https', 'http'].contains(link.scheme) ||
        link.host.isEmpty) {
      return Text(label);
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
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
      ),
    );
  }
}

class DartCompanySummary extends StatefulWidget {
  const DartCompanySummary({super.key, required this.profile});
  final DartCompanyProfile profile;

  @override
  State<DartCompanySummary> createState() => _DartCompanySummaryState();
}

class _DartCompanySummaryState extends State<DartCompanySummary> {
  String _scope = 'CFS';

  @override
  void initState() {
    super.initState();
    if (widget.profile.isCatalog && widget.profile.reference?.scope == 'OFS') {
      _scope = 'OFS';
    }
  }

  Widget _section(String title, List<Widget> children) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 20,
              color: navy,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final overview = profile.overview;
    final periods = profile.years
        .where((row) => row.scope == _scope)
        .take(3)
        .toList()
        .reversed
        .toList();
    final latest = periods.lastOrNull;
    // Separate the chart when the currency, accounting standard or scope changed.
    final series = periods
        .where(
          (row) =>
              row.hasAmounts &&
              row.currency == latest?.currency &&
              row.accounting != null &&
              row.accounting == latest?.accounting,
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section(profile.name, [
          StatusLabel(
            profile.isPublicSource
                ? 'OpenDART 공개 공시'
                : profile.data['qaReviewed'] == true
                ? 'QA · OpenDART 원문 검증'
                : profile.isCatalog
                ? '공시 기반 정보'
                : 'OpenDART · 관리자 검토 완료',
          ),
          if (profile.sourceCheckedAt case final date?)
            Text(
              '자료 기준일 · ${DateTime.tryParse(date)?.toUtc().add(const Duration(hours: 9)).toIso8601String().split('T').first ?? date} (KST)',
            ),
          const SizedBox(height: 8),
          for (final (label, key) in [
            ('공시 법인명', 'name'),
            ('대표자', 'representative'),
            ('설립일', 'established'),
            ('본점 소재지', 'address'),
            ('DART 업종 코드', 'industry'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text('$label · ${dartText(overview[key])}'),
            ),
          if (overview['homepage'] case final String homepage)
            DartExternalLink(url: homepage, label: '공시 기재 홈페이지'),
          if (overview['url'] != null)
            DartExternalLink(url: overview['url'], label: 'OpenDART 기업개황'),
          if (profile.filings.isEmpty) const Text('DART 자료 미확인'),
          if (profile.data['lastCheckFailed'] == true)
            const Text('최근 DART 조회 실패 · 마지막 승인 자료 표시'),
        ]),
        const SizedBox(height: 16),
        _section('최근 3개년 재무', [
          Wrap(
            spacing: 8,
            children: [
              for (final (code, label) in [('CFS', '연결 기준'), ('OFS', '별도 기준')])
                ChoiceChip(
                  label: Text(label),
                  selected: _scope == code,
                  onSelected: (_) => setState(() => _scope = code),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (periods.isEmpty) const Text('DART 자료 미확인'),
          if (periods.isNotEmpty)
            Table(
              columnWidths: const {0: FlexColumnWidth(.8)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: const TableBorder(
                horizontalInside: BorderSide(color: Color(0xffe4ebf5)),
              ),
              children: [
                TableRow(
                  children: [
                    for (final label in ['회계연도', '매출액', '영업이익'])
                      _financeCell(label, heading: true),
                  ],
                ),
                for (final row in periods)
                  TableRow(
                    children: [
                      _financeCell('${row.year}년'),
                      _financeCell(dartAmountLabel(row.sales, row.currency)),
                      _financeCell(dartAmountLabel(row.profit, row.currency)),
                    ],
                  ),
              ],
            ),
          for (final row in periods) ...[
            const Divider(),
            Text(
              '${row.year}년 · 결산기간 ${dartText(row.period['start'])} ~ ${dartText(row.period['end'])} · '
              '${row.accounting ?? '회계 기준 미확인'}',
            ),
            if (row.data['status'] == 'unverified')
              const Text('수치의 결산기간 확인 필요'),
            DartFilingLink(filing: row.filing),
          ],
          if (series.length >= 2) ...[
            const SizedBox(height: 10),
            const Text('재무 추이 · 매출액(블루) / 영업이익(네이비)'),
            Semantics(
              label: '같은 통화와 회계 기준의 재무 추이',
              child: SizedBox(
                height: 130,
                child: CustomPaint(painter: _DartTrend(series)),
              ),
            ),
            Wrap(
              spacing: 14,
              children: [for (final row in series) Text('${row.year}년')],
            ),
            if (series.length != periods.length)
              const Text('기준이 다른 연도는 위 연도별 수치에서 확인하세요.'),
          ],
          const Text('현금유동비율 · 정의와 산식 미확인'),
        ]),
        const SizedBox(height: 16),
        _section('운영 분야 · 분야별 매출', [
          if (profile.operations.isEmpty) const Text('공시상 운영 근거 미확인'),
          for (final row in profile.operations)
            if (row['sourceType'] == 'company-website')
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '공식 홈페이지 운영 안내 · ${dartFieldLabel(row['field'])}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(dartText(row['excerpt'])),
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
            const Text('근로자파견 · 허가 여부 미확인'),
          if (profile.segments.isEmpty)
            Text(
              profile.data['segmentStatus'] == 'unverified'
                  ? '분야별 매출 확인 필요'
                  : '분야별 매출 미공시',
            ),
          for (final row in profile.segments) ...[
            _evidence(
              row,
              row['mixed'] == true
                  ? '분야별 매출 미공시 · 공시 묶음 항목'
                  : '분야 매출 확인 · ${dartFieldLabel(row['field'])}',
              body:
                  '${dartText(row['label'])} · ${dartAmountLabel(row['amount'], row['currency'])} · '
                  '${row['year'] ?? '연도 미확인'} · ${switch (row['scope']) {
                    'CFS' => '연결',
                    'OFS' => '별도',
                    _ => '범위 미확인',
                  }} · '
                  '공시 ${dartText(row['reportedValue'])} ${dartText(row['unit'], '')}',
            ),
            if (row['scopeDescription'] case final String scopeDescription)
              Text(scopeDescription),
            if (row['share'] case final num share)
              Align(
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 46,
                      child: CircularProgressIndicator(
                        value: (share / 100).clamp(0.0, 1.0),
                        color: blue,
                        backgroundColor: const Color(0xffe4ebf5),
                        strokeWidth: 7,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('전체 매출 대비 ${share.toStringAsFixed(2)}%'),
                    ),
                  ],
                ),
              )
            else
              const Text('전체 매출과 동일 기준 여부 미확인 · 비중 미표시'),
          ],
          for (final row in profile.customers)
            _evidence(
              row,
              '공시에서 확인된 계약 · ${dartText(row['label'])}',
              body:
                  '${dartText(row['excerpt'])} · 공시 계약기간 ${dartText(row['contractPeriod'])}',
            ),
        ]),
        const SizedBox(height: 16),
        _section('종합 의견', [
          Text(
            profile.operations
                    .where((row) => row['field'] != 'staffing')
                    .isEmpty
                ? '확인된 운영 분야 자료가 없습니다.'
                : '출처가 확인된 운영 분야는 ${profile.operations.where((row) => row['field'] != 'staffing').map((row) => dartFieldLabel(row['field'])).toSet().join(', ')}입니다.',
          ),
          const Text('발주 전 현장별 수행 범위, 계약의 현재 상태와 분야 매출의 집계 기준을 추가로 확인하세요.'),
        ]),
      ],
    );
  }

  Widget _financeCell(String value, {bool heading = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
    child: Text(
      value,
      style: TextStyle(fontWeight: heading ? FontWeight.w700 : FontWeight.w400),
    ),
  );

  Widget _evidence(Json row, String title, {String? body}) {
    final filing = dartMap(row['filing']);
    final year = row['year'] ?? filing['year'];
    final scope = switch (row['scope'] ?? filing['scope']) {
      'CFS' => '연결',
      'OFS' => '별도',
      _ => '연결·별도 범위 미확인',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(body ?? dartText(row['excerpt'])),
          Text('${year == null ? '사업연도 미확인' : '$year 사업연도'} · $scope'),
          DartFilingLink(filing: filing),
        ],
      ),
    );
  }
}

class _DartTrend extends CustomPainter {
  _DartTrend(this.periods);
  final List<DartFinancialPeriod> periods;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [
      0,
      for (final row in periods) ...[?row.sales, ?row.profit],
    ];
    final low = values.reduce(math.min);
    final range = math.max(1, values.reduce(math.max) - low);
    double y(num value) =>
        size.height - 8 - (value - low) / range * (size.height - 16);
    for (final (color, values) in [
      (blue, periods.map((row) => row.sales)),
      (navy, periods.map((row) => row.profit)),
    ]) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = 2.5;
      Offset? previous;
      for (final (index, value) in values.indexed) {
        if (value == null) {
          previous = null;
          continue;
        }
        final point = Offset(
          8 + (size.width - 16) * index / (periods.length - 1),
          y(value),
        );
        if (previous != null) canvas.drawLine(previous, point, paint);
        canvas.drawCircle(point, 3.5, paint);
        previous = point;
      }
    }
  }

  @override
  bool shouldRepaint(_DartTrend oldDelegate) => oldDelegate.periods != periods;
}
