import 'package:material_ui/material_ui.dart';

import 'jobs.dart';
import 'oneday_theme.dart';

class AvailabilityPicker extends StatefulWidget {
  const AvailabilityPicker({
    super.key,
    required this.today,
    required this.current,
  });

  final DateTime today;
  final AvailabilityWindow current;

  @override
  State<AvailabilityPicker> createState() => _AvailabilityPickerState();
}

class _AvailabilityPickerState extends State<AvailabilityPicker> {
  late DateTime _day = widget.current.day;
  late int _start = widget.current.startMinute;
  late int _end = widget.current.endMinute;
  late bool _nextDay = _end > 1440;
  late DateTime _calendarStart = _firstVisibleDay(_day);
  late final ScrollController _dates = ScrollController(
    initialScrollOffset:
        (_day.difference(_calendarStart).inDays - 1).clamp(0, 9) * 62.0,
  );

  bool get _valid => !_day.isBefore(widget.today) && _start < _end;

  DateTime _firstVisibleDay(DateTime day) =>
      day.difference(widget.today).inDays >= 15 ? day : widget.today;

  @override
  void dispose() {
    _dates.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(widget.today) ? widget.today : _day,
      firstDate: widget.today,
      lastDate: widget.today.add(const Duration(days: 368)),
    );
    if (!mounted || picked == null) return;
    final day = DateTime.utc(picked.year, picked.month, picked.day);
    setState(() {
      _day = day;
      _calendarStart = _firstVisibleDay(day);
    });
    if (_dates.hasClients) {
      final offset =
          (day.difference(_calendarStart).inDays - 1).clamp(0, 9) * 62.0;
      _dates.jumpTo(offset.clamp(0.0, _dates.position.maxScrollExtent));
    }
  }

  Future<void> _pickTime({required bool ending}) async {
    final value = (ending ? _end : _start) % 1440;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: value ~/ 60, minute: value % 60),
      initialEntryMode: TimePickerEntryMode.input,
      helpText: ending ? '종료 시간' : '시작 시간',
      cancelText: '취소',
      confirmText: '선택',
      hourLabelText: '시',
      minuteLabelText: '분',
      errorInvalidText: '시간을 다시 확인해 주세요',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || time == null) return;
    final minutes = time.hour * 60 + time.minute;
    setState(() {
      if (ending) {
        _end = minutes + (_nextDay ? 1440 : 0);
      } else {
        _start = minutes;
      }
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('일할 시간 고르기', style: sectionTitleStyle),
          const SizedBox(height: 5),
          const Text(
            '근무 전체가 이 시간 안에 들어오는 공고를 찾아요. 시간은 한국 기준이에요.',
            style: secondaryStyle,
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('날짜 · ${_day.month}월', style: smallLabelStyle),
              TextButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_month_outlined, size: 17),
                label: const Text('달력'),
              ),
            ],
          ),
          SizedBox(
            height: 70,
            child: ListView.separated(
              controller: _dates,
              scrollDirection: Axis.horizontal,
              itemCount: 15,
              separatorBuilder: (context, index) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final date = _calendarStart.add(Duration(days: index));
                final selected = date == _day;
                final weekday = [
                  '월',
                  '화',
                  '수',
                  '목',
                  '금',
                  '토',
                  '일',
                ][date.weekday - 1];
                return MergeSemantics(
                  child: Semantics(
                    selected: selected,
                    child: OutlinedButton(
                      key: ValueKey('availability-day-$index'),
                      onPressed: () => setState(() => _day = date),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(56, 60),
                        backgroundColor: selected ? brandColor : paperColor,
                        foregroundColor: selected ? paperColor : inkColor,
                        side: BorderSide(
                          color: selected ? brandBorder : lineColor,
                        ),
                      ),
                      child: Semantics(
                        label: dateLabel(date),
                        excludeSemantics: true,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(weekday, style: smallLabelStyle),
                            const SizedBox(height: 3),
                            Text(
                              '${date.day}',
                              style: payStyle.copyWith(
                                fontSize: 20,
                                color: selected ? paperColor : inkColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _timeField('시작 시간', _start, ending: false)),
              const SizedBox(width: 8),
              Expanded(child: _timeField('종료 시간', _end, ending: true)),
            ],
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            children: [
              FilterChip(
                label: const Text('익일 종료'),
                selected: _nextDay,
                onSelected: (next) => setState(() {
                  _nextDay = next;
                  _end = _end % 1440 + (next ? 1440 : 0);
                }),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _start = 0;
                  _end = 1440;
                  _nextDay = false;
                }),
                child: const Text('하루 종일'),
              ),
            ],
          ),
          if (!_valid)
            Text(
              _day.isBefore(widget.today)
                  ? '오늘 이후 날짜를 선택해 주세요.'
                  : '종료 시간을 늦추거나 익일 종료를 선택해 주세요.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('apply-availability'),
            onPressed: _valid
                ? () => Navigator.pop(context, (
                    window: AvailabilityWindow(
                      _day,
                      startMinute: _start,
                      endMinute: _end,
                    ),
                  ))
                : null,
            child: const Text('시간에 맞는 공고 보기'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, (window: null as AvailabilityWindow?)),
            child: const Text('전체 공고 보기'),
          ),
        ],
      ),
    ),
  );

  Widget _timeField(String label, int value, {required bool ending}) {
    final display = value == 1440 && !_nextDay
        ? '24:00'
        : timeLabel(value % 1440);
    return OutlinedButton(
      onPressed: () => _pickTime(ending: ending),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ending && _nextDay ? '익일 종료 시간' : label,
              style: secondaryStyle,
            ),
            const SizedBox(height: 3),
            Text(display, style: payStyle.copyWith(fontSize: 20)),
          ],
        ),
      ),
    );
  }
}
