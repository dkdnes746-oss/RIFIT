import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'jobs.dart';
import 'oneday_demo.dart';
import 'oneday_theme.dart';

const _dayMinutes = 24 * 60;
const _gridStep = 3 * 60;
const _minuteHeight = .34;
const _hourRailWidth = 33.0;
const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

DateTime scheduleWeekStart(DateTime day) =>
    day.subtract(Duration(days: day.weekday - DateTime.monday));

enum _ScheduleStatus {
  confirmed('확정', limeTint, limeInk),
  saved('찜', paperColor, mutedColor),
  complete('완료', quietColor, mutedColor);

  const _ScheduleStatus(this.label, this.background, this.foreground);
  final String label;
  final Color background;
  final Color foreground;
}

typedef _ShiftBlock = ({DemoJob job, _ScheduleStatus status, int from, int to});

class WeeklySchedule extends StatelessWidget {
  const WeeklySchedule({
    super.key,
    required this.demo,
    required this.selectedDay,
    required this.onSelectDay,
    required this.onExploreDay,
    required this.onOpenJob,
  });

  final OnedayDemo demo;
  final DateTime selectedDay;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<DateTime> onExploreDay;
  final ValueChanged<DemoJob> onOpenJob;

  @override
  Widget build(BuildContext context) {
    final monday = scheduleWeekStart(selectedDay);
    final sunday = monday.add(const Duration(days: 6));
    final days = List.generate(7, (index) => monday.add(Duration(days: index)));
    final scheduled = <DemoJob, _ScheduleStatus>{
      for (final job in demo.favorites.where(demo.isOpen))
        job: _ScheduleStatus.saved,
      for (final job in demo.applications)
        if (demo.status(job.id) == HireStatus.confirmed)
          job: _ScheduleStatus.confirmed
        else if (demo.status(job.id) == HireStatus.completed)
          job: _ScheduleStatus.complete,
    };
    final shifts = [for (final day in days) _dayShifts(day, scheduled)];
    final selectedShifts = shifts[selectedDay.weekday - DateTime.monday];
    var firstMinute = 9 * 60;
    var lastMinute = 21 * 60;
    for (final block in shifts.expand((day) => day)) {
      firstMinute = math.min(firstMinute, block.from ~/ _gridStep * _gridStep);
      lastMinute = math.max(
        lastMinute,
        (block.to / _gridStep).ceil() * _gridStep,
      );
    }

    return Surface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: '이전 주',
                onPressed: () =>
                    onSelectDay(selectedDay.subtract(const Duration(days: 7))),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '${monday.month}.${monday.day} – ${sunday.month}.${sunday.day}',
                  textAlign: TextAlign.center,
                  style: sectionTitleStyle,
                ),
              ),
              TextButton(
                onPressed: () => onSelectDay(demo.today),
                child: const Text('오늘'),
              ),
              IconButton(
                tooltip: '다음 주',
                onPressed: () =>
                    onSelectDay(selectedDay.add(const Duration(days: 7))),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text('찜한 틈알바를 한 주에 놓고 근무 시간을 비교해 보세요.', style: secondaryStyle),
          const SizedBox(height: 9),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final status in _ScheduleStatus.values) _ScheduleTag(status),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              const SizedBox(width: _hourRailWidth),
              for (final day in days) Expanded(child: _dayHeader(day)),
            ],
          ),
          const SizedBox(height: 8),
          _grid(shifts, firstMinute, lastMinute),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Text(dateLabel(selectedDay), style: sectionTitleStyle),
          const SizedBox(height: 6),
          if (selectedShifts.isEmpty)
            const Text('찜하거나 확정된 근무가 없어요.', style: secondaryStyle)
          else
            for (final block in selectedShifts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(block.job.title),
                subtitle: Text(
                  '${timeLabel(block.from)}–${timeLabel(block.to)}',
                ),
                trailing: _ScheduleTag(block.status),
                onTap: () => onOpenJob(block.job),
              ),
          if (!selectedDay.isBefore(demo.today)) ...[
            const SizedBox(height: 9),
            OutlinedButton.icon(
              onPressed: () => onExploreDay(selectedDay),
              icon: const Icon(Icons.search, size: 17),
              label: const Text('이날 틈알바 보기'),
            ),
          ],
        ],
      ),
    );
  }

  List<_ShiftBlock> _dayShifts(
    DateTime day,
    Map<DemoJob, _ScheduleStatus> scheduled,
  ) {
    final midnight = koreaShiftStart(day, 0);
    final nextMidnight = midnight.add(const Duration(days: 1));
    return [
      for (final entry in scheduled.entries)
        if (entry.key.start.isBefore(nextMidnight) &&
            entry.key.end.isAfter(midnight))
          (
            job: entry.key,
            status: entry.value,
            from: math.max(0, entry.key.start.difference(midnight).inMinutes),
            to: math.min(
              _dayMinutes,
              entry.key.end.difference(midnight).inMinutes,
            ),
          ),
    ]..sort((a, b) => a.from.compareTo(b.from));
  }

  Widget _dayHeader(DateTime day) {
    final selected = selectedDay == day;
    return Semantics(
      selected: selected,
      button: true,
      label: dateLabel(day),
      excludeSemantics: true,
      onTap: () => onSelectDay(day),
      child: Material(
        color: selected ? limeTint : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: ValueKey('week-day-${day.toIso8601String()}'),
          borderRadius: BorderRadius.circular(9),
          onTap: () => onSelectDay(day),
          child: SizedBox(
            height: 44,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(_weekdays[day.weekday - 1], style: secondaryStyle),
                Text(
                  '${day.day}',
                  style: smallLabelStyle.copyWith(
                    color: day == demo.today ? limeInk : inkColor,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _grid(
    List<List<_ShiftBlock>> shifts,
    int firstMinute,
    int lastMinute,
  ) {
    final height = (lastMinute - firstMinute) * _minuteHeight;
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (
            var minute = firstMinute;
            minute <= lastMinute;
            minute += _gridStep
          )
            Positioned(
              top: (minute - firstMinute) * _minuteHeight - 7,
              left: 0,
              right: 0,
              child: Row(
                children: [
                  SizedBox(
                    width: _hourRailWidth,
                    child: Text(
                      timeLabel(minute),
                      style: smallLabelStyle.copyWith(
                        fontSize: 9,
                        color: mutedColor,
                      ),
                    ),
                  ),
                  const Expanded(child: Divider(height: 1)),
                ],
              ),
            ),
          Positioned.fill(
            left: _hourRailWidth,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, day) in shifts.indexed)
                  Expanded(
                    child: _dayColumn(
                      day,
                      firstMinute,
                      index == selectedDay.weekday - 1,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayColumn(List<_ShiftBlock> shifts, int firstMinute, bool selected) {
    final laneEnds = <int>[];
    final positions = <({_ShiftBlock block, int lane})>[];
    for (final block in shifts) {
      var lane = laneEnds.indexWhere((end) => end <= block.from);
      if (lane == -1) {
        lane = laneEnds.length;
        laneEnds.add(block.to);
      } else {
        laneEnds[lane] = block.to;
      }
      positions.add((block: block, lane: lane));
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? const Color(0x18799c22) : null,
        border: const Border(left: BorderSide(color: lineColor)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final laneWidth = constraints.maxWidth / math.max(1, laneEnds.length);
          final gap = math.min(2.0, laneWidth / 6);
          return Stack(
            children: [
              for (final placement in positions)
                Positioned(
                  left: placement.lane * laneWidth + gap,
                  top: (placement.block.from - firstMinute) * _minuteHeight,
                  width: laneWidth - gap * 2,
                  height:
                      (placement.block.to - placement.block.from) *
                      _minuteHeight,
                  child: _event(placement.block),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _event(_ShiftBlock block) {
    final time = '${timeLabel(block.from)}–${timeLabel(block.to)}';
    final description = '${block.status.label}, ${block.job.title}, $time';
    final border = switch (block.status) {
      _ScheduleStatus.confirmed => limeBorder,
      _ScheduleStatus.saved => mutedColor,
      _ScheduleStatus.complete => lineColor,
    };
    return Semantics(
      button: true,
      label: description,
      excludeSemantics: true,
      onTap: () => onOpenJob(block.job),
      child: Tooltip(
        message: description,
        excludeFromSemantics: true,
        child: Material(
          color: block.status.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
            side: BorderSide(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onOpenJob(block.job),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 27 || constraints.maxHeight < 18) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 2,
                  ),
                  child: Text(
                    constraints.maxWidth >= 52
                        ? block.job.title
                        : block.status.label,
                    maxLines: constraints.maxHeight >= 30 ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: smallLabelStyle.copyWith(
                      color: block.status.foreground,
                      fontSize: 10,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ScheduleTag extends StatelessWidget {
  const _ScheduleTag(this.status);
  final _ScheduleStatus status;

  @override
  Widget build(BuildContext context) => Tag(
    status.label,
    color: status == _ScheduleStatus.saved ? quietColor : status.background,
    foreground: status.foreground,
    icon: switch (status) {
      _ScheduleStatus.confirmed => Icons.event_available_outlined,
      _ScheduleStatus.saved => Icons.favorite_border,
      _ScheduleStatus.complete => Icons.done_rounded,
    },
  );
}
