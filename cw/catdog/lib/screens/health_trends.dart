import 'package:catdog/psig_palette.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../psig_store.dart';
import 'health_ui.dart';

const _surface = psigWhite;
const _border = psigPlum;
const _line = psigPlum;

const _previewScores = {
  'mocha': [
    67,
    64,
    68,
    71,
    69,
    66,
    73,
    70,
    73,
    72,
    76,
    75,
    70,
    72,
    74,
    73,
    77,
    75,
    78,
    76,
    77,
    74,
    71,
    72,
    78,
    75,
    81,
    87,
    85,
    82,
  ],
  'gureum': [
    73,
    76,
    72,
    73,
    75,
    77,
    76,
    79,
    78,
    79,
    77,
    76,
    73,
    75,
    77,
    74,
    73,
    76,
    78,
    75,
    77,
    80,
    82,
    79,
    81,
    78,
    80,
    79,
    82,
    83,
  ],
};

typedef _TrendPoint = ({DateTime day, int? value, _ReportBadge? badge});

const _previewResultDays = {
  2: _ReportBadge.ready,
  1: _ReportBadge.insufficient,
  0: _ReportBadge.urgent,
};

class PsigHealthTrends extends StatefulWidget {
  const PsigHealthTrends({
    super.key,
    required this.store,
    required this.onRecords,
  });

  final PsigStore store;
  final VoidCallback onRecords;

  @override
  State<PsigHealthTrends> createState() => _PsigHealthTrendsState();
}

class _PsigHealthTrendsState extends State<PsigHealthTrends> {
  int _days = 7;
  int? _selected;

  List<_TrendPoint> _points(List<int>? scores, List<HealthRow> records) {
    final today = DateTime.now();
    final counts = <DateTime, int>{};
    for (final row in records) {
      if (readTime(row['at']) case final at?) {
        counts.update(dayOf(at), (old) => old + 1, ifAbsent: () => 1);
      }
    }

    // The server pages across pets. Days older than its loaded cursor may
    // contain records for this pet even when none appear in the local list.
    final canPage = widget.store.hasMore('records');
    DateTime? oldest;
    if (canPage) {
      for (final row in widget.store.records) {
        if (row['pending'] == true) continue;
        final at = readTime(row['at']);
        if (at != null && (oldest == null || at.isBefore(oldest))) oldest = at;
      }
    }

    return List.generate(_days, (index) {
      final day = DateTime(
        today.year,
        today.month,
        today.day - _days + index + 1,
      );
      final covered =
          !canPage || (oldest != null && day.isAfter(dayOf(oldest)));
      return (
        day: day,
        value:
            scores?[scores.length - _days + index] ??
            (covered ? counts[day] ?? 0 : null),
        badge: scores == null ? null : _previewResultDays[_days - index - 1],
      );
    });
  }

  HealthRow? _recentReport(HealthRow pet) {
    final reports = widget.store.reports
        .where((row) => row['petId'] == pet['id'])
        .toList();
    reports.sort(
      (a, b) => (readTime(b['at'])?.millisecondsSinceEpoch ?? 0).compareTo(
        readTime(a['at'])?.millisecondsSinceEpoch ?? 0,
      ),
    );
    return reports.firstOrNull;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: homePaper,
    appBar: AppBar(
      title: const Text('건강 추이'),
      backgroundColor: homePaper,
      foregroundColor: homeInk,
      surfaceTintColor: Colors.transparent,
    ),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final pet = activePet(widget.store);
          final scores = widget.store.preview
              ? _previewScores[pet?['id']]
              : null;
          final records = petRecords(
            widget.store,
            pet,
          ).where((row) => HealthKind.of(row) != HealthKind.reminder).toList();
          final points = _points(scores, records);
          final selected = _selected ?? points.length - 1;
          final report = pet == null ? null : _recentReport(pet);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PetControls(store: widget.store, pet: pet),
                    const SizedBox(height: 12),
                    if (pet == null)
                      const _TrendSurface(
                        child: Text(
                          '반려동물을 등록하면 관찰 추이를 볼 수 있어요.',
                          style: TextStyle(color: homeQuiet, height: 1.45),
                        ),
                      )
                    else ...[
                      _TrendSurface(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 16,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const HealthHeading('관찰 추이', color: homeInk),
                                SegmentedButton<int>(
                                  showSelectedIcon: false,
                                  segments: const [
                                    ButtonSegment(value: 7, label: Text('7일')),
                                    ButtonSegment(
                                      value: 30,
                                      label: Text('30일'),
                                    ),
                                  ],
                                  selected: {_days},
                                  style: SegmentedButton.styleFrom(
                                    selectedBackgroundColor: psigPlum,
                                    selectedForegroundColor: psigWhite,
                                    foregroundColor: homeQuiet,
                                    side: const BorderSide(color: _border),
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onSelectionChanged: (days) => setState(() {
                                    _days = days.single;
                                    _selected = null;
                                  }),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            DefaultTextStyle.merge(
                              style: const TextStyle(color: homeQuiet),
                              child: Wrap(
                                spacing: 5,
                                children: [
                                  Text(shortDate(points.first.day)),
                                  Text('~ ${shortDate(points.last.day)}'),
                                ],
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              scores != null ? '미리보기용 예시 점수' : '일별 관찰 기록 수 · 건',
                              style: const TextStyle(
                                color: homeGreen,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 7),
                            _ObservationChart(
                              points: points,
                              selected: selected,
                              isPreview: scores != null,
                              onSelect: (index) =>
                                  setState(() => _selected = index),
                            ),
                            if (scores == null &&
                                points.any((point) => point.value == null))
                              const Text(
                                '아직 불러오지 않은 날짜는 그래프에 표시되지 않아요.',
                                style: TextStyle(
                                  color: homeQuiet,
                                  height: 1.45,
                                ),
                              ),
                            if (scores == null &&
                                points.every((point) => point.value == 0))
                              const Text(
                                '이 기간에 저장된 관찰 기록이 없습니다.',
                                style: TextStyle(
                                  color: homeQuiet,
                                  height: 1.45,
                                ),
                              ),
                            if (scores == null && widget.store.offline)
                              const Text(
                                '오프라인 · 이 기기에 있는 기록 기준',
                                style: TextStyle(
                                  color: homeQuiet,
                                  height: 1.45,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (scores != null || report != null) ...[
                        const SizedBox(height: 20),
                        _ReportStatus(
                          report: report,
                          isPreview: scores != null,
                        ),
                      ],
                      const SizedBox(height: 23),
                      _RecentObservation(record: records.firstOrNull),
                      const SizedBox(height: 14),
                    ],
                    FilledButton.icon(
                      style: healthButton(homeGreen),
                      onPressed: widget.onRecords,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      iconAlignment: IconAlignment.end,
                      label: const Text('건강 기록 보기'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _TrendSurface extends StatelessWidget {
  const _TrendSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _surface,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(padding: const EdgeInsets.all(14), child: child),
  );
}

class _ObservationChart extends StatelessWidget {
  const _ObservationChart({
    required this.points,
    required this.selected,
    required this.isPreview,
    required this.onSelect,
  });

  final List<_TrendPoint> points;
  final int selected;
  final bool isPreview;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final point = points[selected];
    final unit = isPreview ? '점' : '건';
    final value = point.value;
    final text = value == null ? '아직 집계되지 않았어요' : '$value$unit';
    final painter = _TrendPainter(
      points: points,
      selected: selected,
      isPreview: isPreview,
      scaler: MediaQuery.textScalerOf(context),
      direction: Directionality.of(context),
      axisStyle: Theme.of(
        context,
      ).textTheme.labelSmall!.copyWith(color: homeQuiet),
    );
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, layout) {
            final size = Size(layout.maxWidth, 174 + painter.labelHeight);
            return ExcludeSemantics(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (event) =>
                      onSelect(painter.indexAt(event.localPosition.dx, size)),
                  child: CustomPaint(size: size, painter: painter),
                ),
              ),
            );
          },
        ),
        Row(
          children: [
            IconButton(
              tooltip: '이전 날짜',
              onPressed: selected > 0 ? () => onSelect(selected - 1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
              color: homeGreen,
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  [
                    shortDate(point.day),
                    text,
                    if (point.badge case final badge?) badge.previewText,
                  ].join(' · '),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: homeInk,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: '다음 날짜',
              onPressed: selected < points.length - 1
                  ? () => onSelect(selected + 1)
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
              color: homeGreen,
            ),
          ],
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.points,
    required this.selected,
    required this.isPreview,
    required this.scaler,
    required this.direction,
    required this.axisStyle,
  });

  final List<_TrendPoint> points;
  final int selected;
  final bool isPreview;
  final TextScaler scaler;
  final TextDirection direction;
  final TextStyle axisStyle;

  int get _min => isPreview ? 40 : 0;
  int get _divisions => isPreview ? 3 : 4;
  late final int _step = isPreview
      ? 20
      : math.max(
          1,
          (points.map((p) => p.value ?? 0).reduce(math.max) / _divisions)
              .ceil(),
        );
  int get _max => _min + _divisions * _step;

  TextPainter _label(String text) => TextPainter(
    text: TextSpan(text: text, style: axisStyle),
    textDirection: direction,
    textScaler: scaler,
  )..layout();

  late final double labelHeight = _label('0').height;
  late final double _axisWidth = _label('$_max').width;
  late final double _dateWidth = _label('12/28').width;

  Rect _plot(Size size) => Rect.fromLTRB(
    math.min(_axisWidth + 12, size.width / 3),
    labelHeight / 2 + 4,
    size.width - 9,
    size.height - labelHeight - 12,
  );

  int indexAt(double x, Size size) {
    final plot = _plot(size);
    return ((x - plot.left) / plot.width * (points.length - 1)).round().clamp(
      0,
      points.length - 1,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plot = _plot(size);
    double xAt(int index) =>
        plot.left + plot.width * index / (points.length - 1);
    double yAt(int value) =>
        plot.bottom - plot.height * (value - _min) / (_max - _min);
    final grid = Paint()..color = _border;
    for (var value = _min; value <= _max; value += _step) {
      final y = yAt(value);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final label = _label('$value');
      label.paint(
        canvas,
        Offset(plot.left - label.width - 8, y - label.height / 2),
      );
    }

    final labels = math.max(
      2,
      math.min(4, (plot.width / (_dateWidth + 14)).floor()),
    );
    for (var i = 0; i < labels; i++) {
      final index = ((points.length - 1) * i / (labels - 1)).round();
      final date = points[index].day;
      final label = _label('${date.month}/${date.day}');
      final left = (xAt(index) - label.width / 2).clamp(
        0.0,
        math.max(0.0, size.width - label.width),
      );
      label.paint(canvas, Offset(left.toDouble(), plot.bottom + 8));
    }

    final segments = <List<Offset>>[];
    var current = <Offset>[];
    for (final (index, point) in points.indexed) {
      if (point.value case final value?) {
        current.add(Offset(xAt(index), yAt(value)));
      } else if (current.isNotEmpty) {
        segments.add(current);
        current = [];
      }
    }
    if (current.isNotEmpty) segments.add(current);

    final stroke = Paint()
      ..color = _line
      ..strokeWidth = 2.7
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final marker = Paint()..color = _line;
    for (final segment in segments) {
      final line = Path()..moveTo(segment.first.dx, segment.first.dy);
      for (var index = 1; index < segment.length; index++) {
        final before = segment[index - 1];
        final after = segment[index];
        final middle = (before.dx + after.dx) / 2;
        line.cubicTo(middle, before.dy, middle, after.dy, after.dx, after.dy);
      }
      canvas.drawPath(line, stroke);
      if (points.length == 7 || segment.length == 1) {
        for (final offset in segment) {
          canvas.drawCircle(offset, 3, marker);
        }
      }
    }

    for (final (index, point) in points.indexed) {
      if (point case (badge: final badge?, value: final value?, day: _)) {
        final at = Offset(xAt(index), yAt(value));
        canvas.drawCircle(at, 5.5, Paint()..color = _surface);
        final ink = Paint()..color = badge.ink;
        switch (badge) {
          case _ReportBadge.ready:
            canvas.drawCircle(at, 3.8, ink);
          case _ReportBadge.insufficient:
            final square = Rect.fromCenter(center: at, width: 7, height: 7);
            canvas.drawRect(
              square,
              ink
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
          case _ReportBadge.urgent:
            canvas.drawPath(
              Path()
                ..moveTo(at.dx, at.dy - 4.7)
                ..lineTo(at.dx + 4.7, at.dy)
                ..lineTo(at.dx, at.dy + 4.7)
                ..lineTo(at.dx - 4.7, at.dy)
                ..close(),
              ink,
            );
        }
      }
    }

    final x = xAt(selected);
    canvas.drawLine(
      Offset(x, plot.top),
      Offset(x, plot.bottom),
      Paint()..color = psigPlum,
    );
    if (points[selected].value case final value?) {
      final at = Offset(x, yAt(value));
      canvas.drawCircle(
        at,
        7.5,
        Paint()
          ..color = _line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.selected != selected ||
      oldDelegate.isPreview != isPreview ||
      oldDelegate.scaler != scaler ||
      oldDelegate.direction != direction ||
      oldDelegate.axisStyle != axisStyle;
}

enum _ReportBadge {
  ready('결과 확인', '안정', Icons.check_circle_outline, psigPlum),
  insufficient('정보 보완 필요', '주의', Icons.warning_amber_rounded, psigBlackberry),
  urgent('긴급 진료 권장', '병원 권장', Icons.local_hospital_outlined, psigBlackberry);

  const _ReportBadge(this.text, this.previewText, this.icon, this.ink);

  final String text;
  final String previewText;
  final Color ink;
  final IconData icon;
}

class _ReportStatus extends StatelessWidget {
  const _ReportStatus({required this.report, required this.isPreview});

  final HealthRow? report;
  final bool isPreview;

  @override
  Widget build(BuildContext context) {
    final latest = _ReportBadge.values
        .where((badge) => badge.name == report?['status'])
        .firstOrNull;
    final date = readTime(report?['at']);
    if (latest == null && !isPreview) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HealthHeading(isPreview ? '상태 표시 예시' : '최근 AI 결과', color: homeInk),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final badge in isPreview ? _ReportBadge.values : [latest!])
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: psigWhite,
                  border: Border.all(color: badge.ink),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(badge.icon, size: 17, color: badge.ink),
                    const SizedBox(width: 5),
                    Text(
                      isPreview ? badge.previewText : badge.text,
                      style: TextStyle(
                        color: badge.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            if (!isPreview && date != null)
              Text(shortDate(date), style: const TextStyle(color: homeQuiet)),
          ],
        ),
      ],
    );
  }
}

class _RecentObservation extends StatelessWidget {
  const _RecentObservation({required this.record});

  final HealthRow? record;

  @override
  Widget build(BuildContext context) {
    final row = record;
    final kind = row == null ? null : HealthKind.of(row);
    final time = readTime(row?['at']);
    final note = valueOf(row?['note']);
    final value = row?['value'];
    final unit = kind?.unit;
    final details = [
      if (unit != null && value is num && value.isFinite) '$value $unit',
      if (time != null) '${shortDate(time)} ${timeLabel(time)}',
      if (row?['pending'] == true) '동기화 대기',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HealthHeading('최근 관찰 기록', color: homeInk),
        const SizedBox(height: 8),
        _TrendSurface(
          child: kind == null
              ? const Text(
                  '저장된 관찰 기록이 없습니다.',
                  style: TextStyle(color: homeQuiet),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(kind.icon, color: homeGreen, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            kind.title,
                            style: const TextStyle(
                              color: homeInk,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (details.isNotEmpty)
                            Text(
                              details.join(' · '),
                              style: const TextStyle(
                                color: homeQuiet,
                                height: 1.45,
                              ),
                            ),
                          if (note.isNotEmpty)
                            Text(
                              note,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: homeInk,
                                height: 1.45,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
