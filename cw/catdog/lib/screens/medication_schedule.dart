import 'package:catdog/psig_daily_care.dart';
import 'package:catdog/psig_store.dart';
import 'package:flutter/material.dart';

import 'health_ui.dart';

class MedicationSchedule extends StatefulWidget {
  const MedicationSchedule({
    required this.store,
    required this.care,
    required this.edit,
    super.key,
  });

  final PsigStore store;
  final PsigDailyCare? care;
  final ValueChanged<HealthRow> edit;

  @override
  State<MedicationSchedule> createState() => _MedicationScheduleState();
}

class _MedicationScheduleState extends State<MedicationSchedule> {
  late PsigDailyCare _care = widget.care ?? PsigDailyCare(widget.store);
  String? _busy;
  String? _message;

  @override
  void didUpdateWidget(MedicationSchedule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store || oldWidget.care != widget.care) {
      if (oldWidget.care == null) _care.dispose();
      _care = widget.care ?? PsigDailyCare(widget.store);
      _message = null;
    }
  }

  @override
  void dispose() {
    if (widget.care == null) _care.dispose();
    super.dispose();
  }

  String _when(DateTime d) => '${d.year}년 ${shortDate(d)} ${timeLabel(d)}';

  Future<void> _complete(HealthRow row) async {
    if (_busy != null) return;
    final due = readTime(row['dueAt']);
    if (due == null) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('복용한 것으로 기록할까요?'),
        content: Text(
          '${row['note']}\n${_when(due)}에 예정된 복약을 실제로 마쳤을 때 기록해 주세요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('돌아가기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('복용 완료'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true || _busy != null) return;
    setState(() {
      _busy = row['id'] as String;
      _message = null;
    });
    try {
      final receipt = await _care.setTask(row, 'done');
      if (!mounted) return;
      setState(
        () => _message = receipt['pending'] == true
            ? '기기에 복용 기록을 저장했어요. 연결되면 동기화합니다.'
            : '복용을 기록했어요.',
      );
    } catch (error) {
      if (mounted) setState(() => _message = actionError(error));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _care,
    builder: (context, _) {
      final rows = _care.tasks
          .where((row) => row['reminderKind'] == 'medication')
          .toList();
      final today = dayOf(DateTime.now());
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_message != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(_message!),
              ),
            ),
          if (rows.isEmpty)
            const Text('등록한 복약 일정이 없습니다. 약 이름과 복용 시각을 추가해 주세요.')
          else
            for (final row in rows) ...[
              const Divider(height: 22),
              if (readTime(row['dueAt']) case final DateTime due) ...[
                Text(
                  valueOf(row['note'], '복약 일정'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${switch ((row['repeat'] as Map?)?['unit']) {
                    'day' => '매일',
                    'week' => '매주 ${const ['월', '화', '수', '목', '금', '토', '일'][due.weekday - 1]}요일',
                    _ => '한 번',
                  }} · ${row['notifyEnabled'] == false ? '알림 꺼짐' : '알림 켜짐'}',
                ),
                Text(
                  '${row['taskStatus'] == null ? '예정' : '종료된 일정'} · ${_when(due)}',
                ),
                if (row['lastOccurrence'] case final Map last)
                  if (last['status'] == 'done')
                    if (readTime(last['resolvedAt']) case final DateTime at)
                      Text('최근 복용 기록 · ${_when(at)}'),
                if (row['pending'] == true) const Text('동기화 대기'),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 8,
                  runSpacing: 5,
                  children: [
                    if (row['taskStatus'] == null && !dayOf(due).isAfter(today))
                      FilledButton(
                        onPressed: _busy != null || row['pending'] == true
                            ? null
                            : () => _complete(row),
                        child: const Text('복용했어요'),
                      ),
                    OutlinedButton(
                      onPressed: _busy != null || row['pending'] == true
                          ? null
                          : () => widget.edit(row),
                      child: const Text('일정 수정'),
                    ),
                  ],
                ),
              ],
            ],
        ],
      );
    },
  );
}
