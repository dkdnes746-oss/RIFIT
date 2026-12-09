import 'package:catdog/psig_device.dart';
import 'package:catdog/psig_palette.dart';
import 'package:catdog/psig_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'health_ui.dart';

Future<void> showRecordEditor(
  BuildContext context,
  PsigStore store,
  String petId, {
  HealthRow? record,
  DateTime? day,
  HealthKind? initialKind,
  bool medication = false,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: recordPaper,
  builder: (context) => _RecordEditor(
    store: store,
    petId: petId,
    record: record,
    day: day,
    initialKind: initialKind,
    medication: medication,
  ),
);

class _RecordEditor extends StatefulWidget {
  const _RecordEditor({
    required this.store,
    required this.petId,
    this.record,
    this.day,
    this.initialKind,
    required this.medication,
  });

  final PsigStore store;
  final String petId;
  final HealthRow? record;
  final DateTime? day;
  final HealthKind? initialKind;
  final bool medication;

  @override
  State<_RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<_RecordEditor> {
  final _form = GlobalKey<FormState>();
  late final _note = TextEditingController(
    text: valueOf(widget.record?['note']),
  );
  late final _measurement = TextEditingController(
    text: widget.record?['value']?.toString() ?? '',
  );
  bool get _medication =>
      widget.medication || widget.record?['reminderKind'] == 'medication';
  late bool _notify = widget.record?['notifyEnabled'] != false;
  bool get _nativeAlerts =>
      !kIsWeb &&
      const {
        TargetPlatform.android,
        TargetPlatform.iOS,
      }.contains(defaultTargetPlatform);
  late HealthKind _kind = widget.record == null
      ? (_futureDay || _medication
            ? HealthKind.reminder
            : widget.initialKind ?? HealthKind.note)
      : HealthKind.of(widget.record!);
  late DateTime _at = readTime(widget.record?['at']) ?? _makeInitialDay();
  late DateTime? _due =
      readTime(widget.record?['dueAt']) ??
      (_futureDay
          ? DateTime(widget.day!.year, widget.day!.month, widget.day!.day, 9)
          : null);
  late String _repeat = switch ((widget.record?['repeat'] as Map?)?['unit']) {
    'day' => 'day',
    'week' => 'week',
    _ => 'none',
  };
  bool _busy = false;
  String? _error;

  bool get _futureDay =>
      widget.record == null &&
      (widget.day?.isAfter(dayOf(DateTime.now())) ?? false);

  DateTime _makeInitialDay() {
    final now = DateTime.now();
    final day = widget.day;
    if (day == null || dayOf(day).isAfter(dayOf(now))) return now;
    return DateTime(day.year, day.month, day.day, now.hour, now.minute);
  }

  @override
  void dispose() {
    _note.dispose();
    _measurement.dispose();
    super.dispose();
  }

  Future<void> _chooseTime({required bool reminder}) async {
    final now = DateTime.now();
    final earlier = DateTime(2000);
    final latest = reminder ? DateTime(2100, 12, 31) : dayOf(now);
    final existing = reminder ? _due ?? now : _at;
    final initial = existing.isBefore(earlier)
        ? earlier
        : dayOf(existing).isAfter(latest)
        ? latest
        : existing;
    final date = await showHealthDatePicker(
      context: context,
      initialDate: initial,
      firstDate: earlier,
      lastDate: latest,
      fieldLabelText: '날짜',
      helpText: reminder ? '일정 날짜 선택' : '기록 날짜 선택',
      confirmText: '다음',
    );
    if (!mounted || date == null) return;
    final initialTime = TimeOfDay.fromDateTime(existing);
    final timeTitle = reminder ? '일정 시간 선택' : '기록 시간 선택';
    final largeText = MediaQuery.textScalerOf(context).scale(14) >= 20;
    final timeResult = largeText
        ? showDialog<TimeOfDay>(
            context: context,
            builder: (context) =>
                _RecordTimeInput(title: timeTitle, initial: initialTime),
          )
        : showTimePicker(
            context: context,
            initialTime: initialTime,
            helpText: timeTitle,
            cancelText: '취소',
            confirmText: '선택',
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(alwaysUse24HourFormat: true),
              child: child!,
            ),
          );
    final selected = await timeResult;
    if (!mounted || selected == null) return;
    final result = DateTime(
      date.year,
      date.month,
      date.day,
      selected.hour,
      selected.minute,
    );
    setState(() {
      if (reminder) {
        _due = result;
      } else {
        _at = result;
      }
      _error = null;
    });
  }

  double? get _amount =>
      double.tryParse(_measurement.text.trim().replaceAll(',', '.'));

  String? _measurementError() {
    final amount = _amount;
    final limit = _kind == HealthKind.walk ? 1440 : 1000000;
    if (amount == null || !amount.isFinite || amount <= 0 || amount > limit) {
      return '0보다 크고 $limit 이하인 값을 입력해 주세요.';
    }
    return null;
  }

  Future<void> _save() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    if (_kind == HealthKind.reminder && _due == null) {
      setState(() => _error = '일정 날짜와 시간을 선택해 주세요.');
      return;
    }
    if (_at.isAfter(DateTime.now())) {
      setState(() => _error = '기록 시간은 현재 시간 이전으로 선택해 주세요.');
      return;
    }
    final id = widget.record?['id'];
    final previous = widget.record;
    final sameSchedule =
        _medication &&
        previous != null &&
        readTime(previous['dueAt'])?.isAtSameMomentAs(_due!) == true &&
        ((previous['repeat'] as Map?)?['unit'] ?? 'none') == _repeat;
    final active = !sameSchedule || previous['taskStatus'] == null;
    if (_medication &&
        active &&
        _notify &&
        !widget.store.preview &&
        _nativeAlerts) {
      setState(() => _busy = true);
      bool allowed;
      try {
        allowed = await PsigReminders().requestMedicationPermission();
      } catch (_) {
        allowed = false;
      }
      if (!mounted) return;
      setState(() => _busy = false);
      if (!allowed) {
        final save = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: const Text('기기 알림을 확인해 주세요'),
            content: const Text(
              '이 기기에서는 복약 알림을 보낼 수 없어요. 일정을 먼저 저장한 뒤 기기 설정에서 PSIG 알림을 허용해 주세요.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('돌아가기'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('일정 저장'),
              ),
            ],
          ),
        );
        if (!mounted || save != true) return;
      }
    }
    await _write('record.save', {
      if (id is String) 'id': id,
      'petId': widget.petId,
      'type': _kind.name,
      'note': _note.text.trim(),
      'at': _at.toUtc().toIso8601String(),
      if (_kind.unit != null) 'value': _amount,
      if (_kind == HealthKind.reminder) ...{
        'dueAt': _due!.toUtc().toIso8601String(),
        'repeat': _repeat == 'none' ? null : {'unit': _repeat, 'interval': 1},
        'taskStatus': sameSchedule ? previous['taskStatus'] : null,
        'taskResolvedAt': sameSchedule ? previous['taskResolvedAt'] : null,
        'repeatAnchorAt': sameSchedule ? previous['repeatAnchorAt'] : null,
        'lastOccurrence': _medication && previous != null
            ? previous['lastOccurrence']
            : null,
        if (_medication) ...{
          'reminderKind': 'medication',
          'notifyEnabled': _notify,
          if (previous != null) 'expectedDueAt': previous['dueAt'],
        },
      },
    });
  }

  Future<void> _delete() async {
    final id = widget.record?['id'];
    if (_busy || id is! String) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(_medication ? '복약 일정을 삭제할까요?' : '이 기록을 삭제할까요?'),
        content: Text(
          _medication ? '이 약의 일정과 예약한 알림이 삭제됩니다.' : '타임라인과 달력에서 이 기록이 사라집니다.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    await _write('record.delete', {'id': id, 'petId': widget.petId});
  }

  Future<void> _write(String action, Map<String, dynamic> payload) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.action(action, payload);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = actionError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      19,
      3,
      19,
      MediaQuery.viewInsetsOf(context).bottom + 24,
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HealthHeading(
                _medication
                    ? widget.record == null
                          ? '복약 일정 추가'
                          : '복약 일정 수정'
                    : widget.record == null
                    ? '건강 기록 추가'
                    : '건강 기록 수정',
                color: recordInk,
              ),
              const SizedBox(height: 15),
              if (_medication)
                const Text(
                  '동물병원에서 안내받은 약과 복용 시각을 입력하세요. 하루에 두 번 이상이면 복용 시각별로 일정을 추가하세요.',
                )
              else
                DropdownButtonFormField<HealthKind>(
                  isExpanded: true,
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: '기록 유형'),
                  items: [
                    for (final type in HealthKind.values)
                      DropdownMenuItem(value: type, child: Text(type.title)),
                  ],
                  onChanged: _busy
                      ? null
                      : (type) {
                          if (type == null) return;
                          setState(() {
                            if (_kind != type) _measurement.clear();
                            _kind = type;
                            _error = null;
                          });
                        },
                ),
              if (_kind.unit case final unit?) ...[
                const SizedBox(height: 11),
                TextFormField(
                  controller: _measurement,
                  enabled: !_busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: _kind.title,
                    suffixText: unit,
                  ),
                  validator: (_) => _measurementError(),
                ),
              ],
              const SizedBox(height: 11),
              TextFormField(
                controller: _note,
                enabled: !_busy,
                minLines: 2,
                maxLines: 5,
                maxLength: 2200,
                decoration: InputDecoration(
                  labelText: _medication
                      ? '약 이름 또는 구분'
                      : _kind == HealthKind.reminder
                      ? '일정 내용'
                      : '기록 메모',
                  alignLabelWithHint: true,
                ),
                validator: (value) {
                  final required = _kind.unit == null;
                  return required && (value == null || value.trim().isEmpty)
                      ? '내용을 입력해 주세요.'
                      : null;
                },
              ),
              if (!_medication)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _chooseTime(reminder: false),
                  icon: const Icon(Icons.history_rounded),
                  label: Text('기록 ${shortDate(_at)} ${timeLabel(_at)}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                ),
              if (_kind == HealthKind.reminder) ...[
                const SizedBox(height: 7),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _chooseTime(reminder: true),
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    _due == null
                        ? '일정 날짜와 시간 선택'
                        : '일정 ${shortDate(_due!)} ${timeLabel(_due!)}',
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _repeat,
                  decoration: const InputDecoration(labelText: '반복'),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('반복 안 함')),
                    DropdownMenuItem(value: 'day', child: Text('매일')),
                    DropdownMenuItem(value: 'week', child: Text('매주')),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _repeat = value ?? 'none'),
                ),
              ],
              if (_medication)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _notify,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _notify = value),
                  title: const Text('복약 알림'),
                  subtitle: Text(
                    widget.store.preview || !_nativeAlerts
                        ? '이 화면에서는 일정을 확인할 수 있어요. 기기 알림은 Android·iOS 앱에서 받을 수 있어요.'
                        : '이 기기가 예약한 시각에 알려드려요. 잠금 화면에는 약 이름을 표시하지 않아요.',
                  ),
                ),
              if (_medication &&
                  _notify &&
                  _nativeAlerts &&
                  !widget.store.preview &&
                  _repeat != 'none' &&
                  _due != null &&
                  _due!.difference(DateTime.now()) >
                      Duration(days: _repeat == 'week' ? 7 : 1))
                const Text(
                  '먼 날짜에 시작하는 반복 알림은 먼저 최대 8회까지 예약해요. 시작일 무렵 앱을 열면 계속 반복됩니다.',
                ),
              if (_error case final message?) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: const TextStyle(color: recordPlum),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _save,
                style: healthButton(recordPlum),
                child: Text(
                  _busy
                      ? '처리하는 중'
                      : _medication
                      ? '복약 일정 저장'
                      : '기록 저장',
                ),
              ),
              if (widget.record?['id'] is String)
                TextButton(
                  onPressed: _busy ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: psigPlum,
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(_medication ? '복약 일정 삭제' : '기록 삭제'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _RecordTimeInput extends StatefulWidget {
  const _RecordTimeInput({required this.title, required this.initial});

  final String title;
  final TimeOfDay initial;

  @override
  State<_RecordTimeInput> createState() => _RecordTimeInputState();
}

class _RecordTimeInputState extends State<_RecordTimeInput> {
  final _form = GlobalKey<FormState>();
  late final _hour = TextEditingController(
    text: _twoDigits(widget.initial.hour),
  );
  late final _minute = TextEditingController(
    text: _twoDigits(widget.initial.minute),
  );

  String _twoDigits(int number) => number.toString().padLeft(2, '0');

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  void _finish() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      TimeOfDay(hour: int.parse(_hour.text), minute: int.parse(_minute.text)),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    title: Text(widget.title),
    content: Form(
      key: _form,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (label, limit, controller) in [
            ('시', 23, _hour),
            ('분', 59, _minute),
          ]) ...[
            if (label == '분') const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 2,
                textInputAction: label == '시'
                    ? TextInputAction.next
                    : TextInputAction.done,
                onFieldSubmitted: label == '분' ? (_) => _finish() : null,
                decoration: InputDecoration(
                  labelText: label,
                  counterText: '',
                  errorMaxLines: 2,
                ),
                validator: (raw) {
                  final value = int.tryParse(raw ?? '');
                  return value == null || value > limit ? '0~$limit' : null;
                },
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      TextButton(onPressed: _finish, child: const Text('선택')),
    ],
  );
}
