import 'package:catdog/psig_daily_care.dart';
import 'package:catdog/psig_palette.dart';
import 'package:catdog/psig_store.dart';
import 'package:flutter/material.dart';

import 'health_ui.dart';
import 'medication_schedule.dart';
import 'record_editor.dart';
import 'record_insights.dart';

enum _RecordView {
  timeline('타임라인'),
  calendar('달력'),
  medication('복약 일정'),
  insights('7일 요약');

  const _RecordView(this.title);
  final String title;
}

class PsigRecords extends StatefulWidget {
  const PsigRecords({
    super.key,
    required this.store,
    required this.onShop,
    this.onTrends,
    this.care,
  });

  final PsigStore store;
  final PsigDailyCare? care;
  final VoidCallback onShop;
  final VoidCallback? onTrends;

  @override
  State<PsigRecords> createState() => _PsigRecordsState();
}

class _PsigRecordsState extends State<PsigRecords> {
  _RecordView _view = _RecordView.timeline;
  DateTime _chosen = dayOf(DateTime.now());

  void _record(
    BuildContext context,
    HealthRow? pet, {
    HealthRow? item,
    DateTime? day,
    bool medication = false,
  }) {
    final id = pet?['id'];
    if (id is String && id.isNotEmpty) {
      showRecordEditor(
        context,
        widget.store,
        id,
        record: item,
        day: day,
        medication: medication,
      );
      return;
    }
    showPetEditor(context, widget.store);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final pet = activePet(widget.store);
      final health = petRecords(widget.store, pet);
      final collection = _view == _RecordView.medication
          ? 'medications'
          : 'records';
      return ColoredBox(
        color: recordPaper,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(17, 14, 17, 26),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PetControls(store: widget.store, pet: pet, plum: true),
                    const SizedBox(height: 11),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const HealthHeading(
                          '건강 기록',
                          color: recordInk,
                          large: true,
                        ),
                        FilledButton.icon(
                          onPressed: () => _record(
                            context,
                            pet,
                            day: _view == _RecordView.calendar ? _chosen : null,
                            medication: _view == _RecordView.medication,
                          ),
                          style: healthButton(recordPlum),
                          icon: const Icon(Icons.add_rounded, size: 19),
                          label: Text(
                            pet == null
                                ? '반려동물 등록'
                                : _view == _RecordView.medication
                                ? '복약 일정 추가'
                                : _view == _RecordView.calendar &&
                                      _chosen.isAfter(dayOf(DateTime.now()))
                                ? '일정 추가'
                                : '기록 추가',
                          ),
                        ),
                      ],
                    ),
                    if (pet == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          '반려동물을 등록하면 건강 기록을 남길 수 있습니다.',
                          style: TextStyle(color: recordQuiet),
                        ),
                      )
                    else ...[
                      const SizedBox(height: 11),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (widget.onTrends case final onTrends?)
                            OutlinedButton.icon(
                              onPressed: onTrends,
                              icon: const Icon(
                                Icons.show_chart_rounded,
                                size: 18,
                              ),
                              label: const Text('건강 추이'),
                            ),
                          for (final option in _RecordView.values)
                            Semantics(
                              selected: option == _view,
                              child: OutlinedButton(
                                onPressed: () => setState(() => _view = option),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: option == _view
                                      ? Colors.white
                                      : recordPlum,
                                  backgroundColor: option == _view
                                      ? recordPlum
                                      : Colors.transparent,
                                  minimumSize: const Size(48, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  side: BorderSide(
                                    color: recordPlum.withValues(
                                      alpha: option == _view ? 1 : .34,
                                    ),
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                child: Text(option.title),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      switch (_view) {
                        _RecordView.timeline => _Timeline(
                          records: health,
                          edit: (item) => _record(context, pet, item: item),
                        ),
                        _RecordView.calendar => _Calendar(
                          chosen: _chosen,
                          records: health,
                          pick: (value) => setState(() => _chosen = value),
                          edit: (item) => _record(context, pet, item: item),
                        ),
                        _RecordView.medication => MedicationSchedule(
                          key: ValueKey(pet['id']),
                          store: widget.store,
                          care: widget.care,
                          edit: (item) => _record(context, pet, item: item),
                        ),
                        _RecordView.insights => RecordInsights(
                          key: ValueKey(pet['id']),
                          pet: pet,
                          records: health,
                          subscribed:
                              widget.store.entitlements['subscription'] == true,
                          onShop: widget.onShop,
                        ),
                      },
                      if (widget.store.hasMore(collection) &&
                          _view != _RecordView.insights)
                        TextButton(
                          onPressed: widget.store.loadingMore(collection)
                              ? null
                              : () => widget.store.loadMore(collection),
                          child: Text(
                            widget.store.loadingMore(collection)
                                ? '불러오는 중'
                                : '이전 기록 더 보기',
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.records, required this.edit});

  final List<HealthRow> records;
  final ValueChanged<HealthRow> edit;

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 13),
        child: Text(
          '아직 건강 기록이 없습니다. 식사나 산책처럼 오늘의 일상부터 기록해 보세요.',
          style: TextStyle(color: recordQuiet, height: 1.6),
        ),
      );
    }
    final groups = <DateTime?, List<HealthRow>>{};
    for (final row in records) {
      final at = readTime(row['at']);
      (groups[at == null ? null : dayOf(at)] ??= []).add(row);
    }
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in groups.keys) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 13, 0, 6),
            child: Semantics(
              header: true,
              child: Text(
                day == null
                    ? '날짜 미확인'
                    : sameDay(now, day)
                    ? '오늘 · ${shortDate(day)}'
                    : '${day.year != now.year ? '${day.year}년 ' : ''}${shortDate(day)}',
                style: const TextStyle(
                  color: recordPlum,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          for (final row in groups[day]!) _RecordLine(row: row, edit: edit),
        ],
      ],
    );
  }
}

DateTime? _calendarTime(HealthRow row) =>
    HealthKind.of(row) == HealthKind.reminder
    ? readTime(row['dueAt']) ?? readTime(row['at'])
    : readTime(row['at']);

class _Calendar extends StatelessWidget {
  const _Calendar({
    required this.chosen,
    required this.records,
    required this.pick,
    required this.edit,
  });

  final DateTime chosen;
  final List<HealthRow> records;
  final ValueChanged<DateTime> pick;
  final ValueChanged<HealthRow> edit;

  @override
  Widget build(BuildContext context) {
    final month = DateTime(chosen.year, chosen.month);
    final first = month.weekday % 7;
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final weeks = (first + lastDay + 6) ~/ 7;
    final byDay = <DateTime, List<HealthRow>>{};
    for (final row in records) {
      final date = _calendarTime(row);
      if (date != null) (byDay[dayOf(date)] ??= []).add(row);
    }
    final selected = byDay[chosen] ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: recordLilac,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: () => pick(DateTime(month.year, month.month - 1)),
                tooltip: '이전 달',
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                icon: const Icon(Icons.chevron_left_rounded, color: recordPlum),
              ),
              Expanded(
                child: Text(
                  '${month.year}년 ${month.month}월',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: recordInk,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => pick(DateTime(month.year, month.month + 1)),
                tooltip: '다음 달',
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                icon: const Icon(
                  Icons.chevron_right_rounded,
                  color: recordPlum,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        LayoutBuilder(
          builder: (context, box) {
            final cell = (box.maxWidth / 7).clamp(48.0, 140.0);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (box.maxWidth < 336)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 7),
                    child: Text(
                      '옆으로 밀어 날짜를 선택하세요.',
                      style: TextStyle(color: recordQuiet, fontSize: 12),
                    ),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          for (final name in [
                            '일',
                            '월',
                            '화',
                            '수',
                            '목',
                            '금',
                            '토',
                          ])
                            SizedBox(
                              width: cell,
                              child: Text(
                                name,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: recordQuiet),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      for (var row = 0; row < weeks; row++)
                        Row(
                          children: [
                            for (var column = 0; column < 7; column++)
                              SizedBox(
                                width: cell,
                                height: 48,
                                child: _calendarCell(
                                  month,
                                  row * 7 + column - first + 1,
                                  lastDay,
                                  byDay,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        HealthHeading('${shortDate(chosen)} 기록과 일정', color: recordInk),
        const SizedBox(height: 5),
        if (selected.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              '선택한 날짜의 기록이 없습니다.',
              style: TextStyle(color: recordQuiet),
            ),
          )
        else
          for (final row in selected) _RecordLine(row: row, edit: edit),
      ],
    );
  }

  Widget? _calendarCell(
    DateTime month,
    int day,
    int last,
    Map<DateTime, List<HealthRow>> byDay,
  ) {
    if (day < 1 || day > last) return null;
    final date = DateTime(month.year, month.month, day);
    final entries = byDay[date]?.length ?? 0;
    final current = sameDay(date, chosen);
    return Semantics(
      selected: current,
      label: '${shortDate(date)} 기록 $entries건',
      child: TextButton(
        onPressed: () => pick(date),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.all(2),
          minimumSize: const Size(48, 48),
          foregroundColor: current ? Colors.white : recordInk,
          backgroundColor: current ? recordPlum : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
        child: ExcludeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$day'),
              if (entries > 0)
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: current ? Colors.white : recordPlum,
                  ),
                  child: const SizedBox(width: 4, height: 4),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordLine extends StatelessWidget {
  const _RecordLine({required this.row, required this.edit});
  final HealthRow row;
  final ValueChanged<HealthRow> edit;

  @override
  Widget build(BuildContext context) {
    final kind = HealthKind.of(row);
    final now = DateTime.now();
    final date = readTime(row['at']);
    final due = readTime(row['dueAt']);
    final measurement = row['value'];
    final notes = valueOf(row['note']);
    final details = [
      if (kind.unit case final unit?)
        if (measurement is num) '$measurement $unit',
      if (kind == HealthKind.reminder && due != null)
        '${due.isBefore(now) ? '지난 일정' : '예정 일정'} · ${shortDate(due)} ${timeLabel(due)}'
      else if (date != null)
        timeLabel(date),
      if (row['pending'] == true || row['syncStatus'] == 'pending') '동기화 대기',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: psigWhite,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          minTileHeight: 57,
          minLeadingWidth: 20,
          onTap: () => edit(row),
          leading: Icon(
            row['reminderKind'] == 'medication'
                ? Icons.medication_outlined
                : kind.icon,
            color: recordPlum,
            size: 21,
          ),
          title: Text(
            row['reminderKind'] == 'medication' ? '복약 일정' : kind.title,
            style: const TextStyle(
              color: recordInk,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: notes.isEmpty && details.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (notes.isNotEmpty)
                      Text(
                        notes,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: recordQuiet,
                          height: 1.38,
                        ),
                      ),
                    if (details.isNotEmpty)
                      Text(
                        details.join(' · '),
                        style: const TextStyle(
                          color: recordQuiet,
                          height: 1.38,
                        ),
                      ),
                  ],
                ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: recordPlum,
            size: 20,
          ),
        ),
      ),
    );
  }
}
