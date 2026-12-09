import 'package:catdog/psig_palette.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'health_ui.dart';

class RecordInsights extends StatefulWidget {
  const RecordInsights({
    super.key,
    required this.pet,
    required this.records,
    required this.subscribed,
    required this.onShop,
  });

  final HealthRow pet;
  final List<HealthRow> records;
  final bool subscribed;
  final VoidCallback onShop;

  @override
  State<RecordInsights> createState() => _RecordInsightsState();
}

class _RecordInsightsState extends State<RecordInsights> {
  bool _sharing = false;
  String? _error;

  Future<void> _share() async {
    if (_sharing || !widget.subscribed) return;
    final pet = widget.pet;
    final records = widget.records;
    final now = DateTime.now();
    setState(() {
      _sharing = true;
      _error = null;
    });
    try {
      final bytes = await buildHealthPdf(pet, records, now);
      if (!mounted || !widget.subscribed || widget.pet['id'] != pet['id']) {
        return;
      }
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'psig-health-${now.year}-${now.month}-${now.day}.pdf',
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'PDF를 공유할 수 없습니다. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.subscribed) {
      return _InsightSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const HealthHeading('7일 건강 요약', color: recordInk),
            const SizedBox(height: 7),
            const Text(
              '구독하면 최근 7일 기록과 체중·활동 추이를 보고, 진료용 PDF를 공유할 수 있어요.',
              style: TextStyle(color: recordQuiet, height: 1.55),
            ),
            const SizedBox(height: 11),
            FilledButton.icon(
              onPressed: widget.onShop,
              style: healthButton(recordPlum),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              label: const Text('건강 리포트 구독 보기'),
            ),
          ],
        ),
      );
    }
    final week = _Week(widget.records, DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InsightSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const HealthHeading('7일 건강 요약', color: recordInk),
              const SizedBox(height: 6),
              Text(
                '${shortDate(week.days.first)} ~ ${shortDate(week.days.last)}',
                style: const TextStyle(color: recordQuiet),
              ),
              const SizedBox(height: 13),
              if (week.records.isEmpty)
                const Text(
                  '최근 7일간 저장된 건강 기록이 없습니다.',
                  style: TextStyle(color: recordQuiet),
                )
              else
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    for (final kind in HealthKind.values)
                      if (kind != HealthKind.reminder && week.count(kind) > 0)
                        Text(
                          '${kind.title} ${week.count(kind)}건',
                          style: const TextStyle(
                            color: recordInk,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 13),
        _InsightSurface(child: _WeightTrend(week: week)),
        const SizedBox(height: 13),
        _InsightSurface(child: _ActivityTrend(week: week)),
        const SizedBox(height: 15),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _sharing ? null : _share,
            style: healthButton(recordPlum),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
            label: Text(_sharing ? 'PDF를 준비하는 중' : '진료용 PDF 공유'),
          ),
        ),
        if (_error case final message?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(message, style: const TextStyle(color: recordPlum)),
            ),
          ),
      ],
    );
  }
}

class _Week {
  _Week(List<HealthRow> all, DateTime now)
    : days = List.generate(
        7,
        (index) => DateTime(now.year, now.month, now.day - 6 + index),
      ) {
    records =
        all.where((row) {
            final date = readTime(row['at']);
            return date != null &&
                !dayOf(date).isBefore(days.first) &&
                !dayOf(date).isAfter(days.last) &&
                HealthKind.of(row) != HealthKind.reminder;
          }).toList()
          ..sort((a, b) => readTime(b['at'])!.compareTo(readTime(a['at'])!));
  }

  final List<DateTime> days;
  late final List<HealthRow> records;

  int count(HealthKind kind) =>
      records.where((row) => HealthKind.of(row) == kind).length;

  List<double?> get weights => [
    for (final day in days)
      records
          .where(
            (row) =>
                HealthKind.of(row) == HealthKind.weight &&
                sameDay(readTime(row['at'])!, day),
          )
          .map((row) => row['value'])
          .whereType<num>()
          .where((value) => value.isFinite && value > 0)
          .firstOrNull
          ?.toDouble(),
  ];

  List<int> get activities => [
    for (final day in days)
      records
          .where(
            (row) =>
                HealthKind.of(row) == HealthKind.activity &&
                sameDay(readTime(row['at'])!, day),
          )
          .length,
  ];
}

String _kg(num value) =>
    '${value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} kg';

class _InsightSurface extends StatelessWidget {
  const _InsightSurface({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: recordLilac,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(padding: const EdgeInsets.all(14), child: child),
  );
}

class _WeightTrend extends StatelessWidget {
  const _WeightTrend({required this.week});
  final _Week week;

  @override
  Widget build(BuildContext context) {
    final values = week.weights;
    final measured = values.whereType<double>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HealthHeading('체중 변화', color: recordInk),
        const SizedBox(height: 9),
        if (measured.isEmpty)
          const Text(
            '이 기간에 측정한 체중이 없습니다.',
            style: TextStyle(color: recordQuiet),
          )
        else ...[
          Text(
            '마지막 측정 ${_kg(measured.last)}',
            style: const TextStyle(
              color: recordPlum,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 9),
          Semantics(
            label: [
              for (var i = 0; i < values.length; i++)
                if (values[i] case final weight?)
                  '${shortDate(week.days[i])} ${_kg(weight)}',
            ].join(', '),
            child: SizedBox(
              height: 88,
              width: double.infinity,
              child: CustomPaint(painter: _WeightPainter(values)),
            ),
          ),
          _DateAxis(week.days),
        ],
      ],
    );
  }
}

class _WeightPainter extends CustomPainter {
  const _WeightPainter(this.values);
  final List<double?> values;

  @override
  void paint(Canvas canvas, Size size) {
    final measured = values.whereType<double>().toList();
    if (measured.isEmpty) return;
    final low = measured.reduce(math.min);
    final high = measured.reduce(math.max);
    final line = Paint()..color = psigPlum;
    for (final fraction in [.1, .5, .9]) {
      final y = size.height * fraction;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final path = Path();
    final marks = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) continue;
      final ratio = low == high ? .5 : (value - low) / (high - low);
      final point = Offset(
        size.width * (i + .5) / values.length,
        size.height * (.9 - .8 * ratio),
      );
      if (marks.isEmpty) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
      marks.add(point);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = recordPlum
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    for (final point in marks) {
      canvas.drawCircle(point, 4, Paint()..color = recordPlum);
    }
  }

  @override
  bool shouldRepaint(covariant _WeightPainter oldDelegate) =>
      oldDelegate.values != values;
}

class _ActivityTrend extends StatelessWidget {
  const _ActivityTrend({required this.week});
  final _Week week;

  @override
  Widget build(BuildContext context) {
    final values = week.activities;
    final highest = values.reduce(math.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HealthHeading('활동 기록 횟수', color: recordInk),
        const SizedBox(height: 9),
        if (highest == 0)
          const Text(
            '이 기간에 저장한 활동 기록이 없습니다.',
            style: TextStyle(color: recordQuiet),
          )
        else ...[
          Text(
            '7일간 활동 기록 ${values.fold<int>(0, (a, b) => a + b)}건',
            style: const TextStyle(
              color: recordPlum,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < values.length; i++)
                Expanded(
                  child: Semantics(
                    label: '${shortDate(week.days[i])} 활동 기록 ${values[i]}건',
                    excludeSemantics: true,
                    child: Column(
                      children: [
                        Text(
                          '${values[i]}',
                          style: const TextStyle(
                            color: recordQuiet,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          height: values[i] == 0 ? 2 : 47 * values[i] / highest,
                          width: 12,
                          decoration: BoxDecoration(
                            color: recordPlum,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          _DateAxis(week.days),
        ],
      ],
    );
  }
}

class _DateAxis extends StatelessWidget {
  const _DateAxis(this.days);
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          for (final day in days)
            Expanded(
              child: Text(
                '${day.day}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: recordQuiet, fontSize: 11),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Exports only the selected pet's records passed in by the account view.
Future<Uint8List> buildHealthPdf(
  HealthRow pet,
  List<HealthRow> records,
  DateTime now,
) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansKR-Regular.ttf'),
  );
  final week = _Week(
    records.where((row) => row['petId'] == pet['id']).toList(),
    now,
  );
  final weights = week.weights;
  final activity = week.activities;
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(34),
      build: (context) => [
        pw.Text('PSIG 진료 공유용 건강 기록', style: const pw.TextStyle(fontSize: 22)),
        pw.SizedBox(height: 8),
        pw.Text(
          '${valueOf(pet['name'], '반려동물')} · ${pet['species'] == 'cat' ? '고양이' : '강아지'}',
        ),
        pw.Text(
          '${week.days.first.year}년 ${shortDate(week.days.first)} ~ ${shortDate(week.days.last)}',
        ),
        pw.SizedBox(height: 18),
        pw.Text('일별 체중과 활동 기록', style: const pw.TextStyle(fontSize: 15)),
        pw.SizedBox(height: 5),
        for (var i = 0; i < week.days.length; i++)
          pw.Text(
            '${shortDate(week.days[i])} · 체중 ${weights[i] == null ? '미기록' : _kg(weights[i]!)} · 활동 기록 ${activity[i]}건',
          ),
        pw.SizedBox(height: 18),
        pw.Text('건강 기록', style: const pw.TextStyle(fontSize: 15)),
        pw.SizedBox(height: 7),
        if (week.records.isEmpty) pw.Text('기간 내 저장된 건강 기록이 없습니다.'),
        for (final row in week.records)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Text(
              '${shortDate(readTime(row['at'])!)} ${timeLabel(readTime(row['at'])!)} · ${HealthKind.of(row).title}'
              '${row['value'] is num && HealthKind.of(row) == HealthKind.weight ? ' · ${_kg(row['value'] as num)}' : ''}'
              '${valueOf(row['note']).isEmpty ? '' : ' · ${valueOf(row['note'])}'}',
            ),
          ),
      ],
    ),
  );
  return document.save();
}
