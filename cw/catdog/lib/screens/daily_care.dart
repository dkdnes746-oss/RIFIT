import 'package:catdog/psig_palette.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../psig_daily_care.dart';
import '../psig_store.dart';
import 'health_ui.dart';
import 'meal_photo.dart';

class PsigDailyCarePanel extends StatefulWidget {
  const PsigDailyCarePanel({
    super.key,
    required this.store,
    required this.onRegister,
    required this.onGuidedCheck,
    required this.onCamera,
    required this.onHospitals,
    required this.onRecords,
    required this.onSchedule,
    this.care,
    this.onSharedCare,
    this.onCarePass,
  });

  final PsigStore store;
  final PsigDailyCare? care;
  final VoidCallback onRegister, onCamera, onHospitals, onRecords, onSchedule;
  final ValueChanged<String> onGuidedCheck;
  final VoidCallback? onSharedCare, onCarePass;

  @override
  State<PsigDailyCarePanel> createState() => _PsigDailyCarePanelState();
}

class _PsigDailyCarePanelState extends State<PsigDailyCarePanel> {
  late PsigDailyCare _care = widget.care ?? PsigDailyCare(widget.store);
  bool _busy = false;

  @override
  void didUpdateWidget(covariant PsigDailyCarePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.care != widget.care || oldWidget.store != widget.store) {
      if (oldWidget.care == null) _care.dispose();
      _care = widget.care ?? PsigDailyCare(widget.store);
    }
  }

  @override
  void dispose() {
    if (widget.care == null) _care.dispose();
    super.dispose();
  }

  bool _choosePet() {
    final id = activePet(widget.store)?['id'];
    if (id is! String || id.isEmpty) {
      widget.onRegister();
      return false;
    }
    if (widget.store.petId != id) widget.store.selectPet(id);
    return true;
  }

  void _notice(String message, {Future<void> Function()? undo}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: undo == null
              ? null
              : SnackBarAction(
                  label: '실행 취소',
                  onPressed: () async {
                    try {
                      await undo();
                      _notice('기록을 되돌렸어요.');
                    } catch (error) {
                      _notice(actionError(error));
                    }
                  },
                ),
        ),
      );
  }

  Future<void> _do(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } catch (error) {
      _notice(actionError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _quick(
    String kind,
    String title,
    String note, [
    num? value,
  ]) async {
    if (!_choosePet()) return;
    final care = _care;
    await _do(() async {
      final record = await care.quickRecord(kind, note: note, value: value);
      _notice(
        record['pending'] == true
            ? '$title 기록을 기기에 저장했어요.'
            : '$title 기록을 저장했어요.',
        undo: () => care.undoRecord(record),
      );
    });
  }

  Future<void> _waterSetting() async {
    if (!_choosePet()) return;
    final amount = await showDialog<num>(
      context: context,
      builder: (dialog) => _WaterAmount(current: _care.waterDefault),
    );
    if (!mounted || amount == null) return;
    await _do(() => _care.setWaterDefault(amount));
  }

  Future<void> _task(PsigJson task, String status) async {
    final care = _care;
    await _do(() async {
      final receipt = await care.setTask(
        task,
        status,
        snoozeMinutes: status == 'snoozed' ? 30 : null,
      );
      _notice(switch (status) {
        'done' => '일정을 완료했어요.',
        'skipped' => '이번 일정을 건너뛰었어요.',
        _ => '일정을 30분 뒤로 미뤘어요.',
      }, undo: () => care.undoTask(receipt));
    });
  }

  Future<void> _walk() async {
    if (!_choosePet()) return;
    final care = _care;
    await _do(() async {
      if (care.walkStartedAt == null) {
        await care.startWalk();
        return;
      }
      final record = await care.endWalk();
      _notice(
        record['pending'] == true ? '산책을 기기에 저장했어요.' : '산책을 기록했어요.',
        undo: () => care.undoRecord(record),
      );
    });
  }

  Future<void> _cancelWalk() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('이번 산책을 취소할까요?'),
        content: const Text('지금까지 잰 시간은 기록에 저장되지 않아요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('계속 재기'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('산책 취소'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _do(_care.cancelWalk);
  }

  Future<void> _assist() async {
    if (!_choosePet()) return;
    final results = await showModalBottomSheet<List<PsigJson>>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: homePaper,
      builder: (context) => _AssistSheet(care: _care),
    );
    if (results == null || results.isEmpty) return;
    _notice(
      results.any((row) => row['pending'] == true)
          ? '기기에 저장했어요. 연결되면 동기화합니다.'
          : '기록 ${results.length}건을 저장했어요.',
    );
  }

  Future<void> _meal() async {
    if (!_choosePet()) return;
    final store = widget.store;
    final pet = activePet(store);
    final petId = pet?['id'];
    if (petId is! String) return;
    final care = _care;
    final record = await showModalBottomSheet<PsigJson>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: homePaper,
      builder: (context) => PsigMealPhotoSheet(
        store: store,
        petId: petId,
        petName: valueOf(pet?['name'], '반려동물'),
      ),
    );
    if (!mounted || widget.store != store || record == null) return;
    _notice(
      record['pending'] == true ? '식사 기록을 기기에 저장했어요.' : '식사 기록을 저장했어요.',
      undo: () => care.undoRecord(record),
    );
  }

  void _concern() {
    if (!_choosePet()) return;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: homePaper,
      builder: (context) => _ConcernSheet(
        onCheck: widget.onGuidedCheck,
        onCamera: widget.onCamera,
        onHospitals: widget.onHospitals,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _care,
    builder: (context, _) {
      final today = dayOf(DateTime.now());
      final tasks =
          _care.tasks.where((task) {
            final due = readTime(task['dueAt']);
            return due != null && sameDay(today, due);
          }).toList()..sort(
            (left, right) =>
                readTime(left['dueAt'])!.compareTo(readTime(right['dueAt'])!),
          );
      final activeWalk = _care.walkStartedAt != null;
      final waterDefault = _care.waterDefault;
      final waterText = waterDefault == waterDefault.roundToDouble()
          ? waterDefault.toStringAsFixed(0)
          : waterDefault.toString();
      final walker = widget.store.pets
          .where((pet) => pet['id'] == _care.walkPetId)
          .firstOrNull;
      const heading = HealthHeading('오늘 돌봄', color: homeInk);
      final schedule = TextButton(
        onPressed: _busy ? null : widget.onSchedule,
        style: TextButton.styleFrom(
          foregroundColor: homeGreen,
          minimumSize: const Size(48, 48),
        ),
        child: const Text('일정 추가'),
      );
      final waterSetting = IconButton(
        onPressed: _busy ? null : _waterSetting,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        tooltip: '빠른 음수량 설정',
        icon: const Icon(Icons.tune_rounded, color: homeGreen),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final headerWidth = MediaQuery.textScalerOf(context).scale(205);
              if (constraints.maxWidth < headerWidth) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    Wrap(children: [schedule, waterSetting]),
                  ],
                );
              }
              return Row(
                children: [
                  const Expanded(child: heading),
                  schedule,
                  waterSetting,
                ],
              );
            },
          ),
          if (tasks.isNotEmpty) ...[
            for (final task in tasks.take(2)) _taskLine(task),
            if (tasks.length > 2)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: widget.onRecords,
                  child: const Text('전체 일정 보기'),
                ),
              ),
          ] else
            const Text('오늘 확인할 일정이 없어요.', style: TextStyle(color: homeQuiet)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _Action(
                label: '물 $waterText mL 기록',
                icon: Icons.water_drop_outlined,
                onTap: _busy
                    ? null
                    : () => _quick('water', '음수량', '빠른 음수 기록', waterDefault),
              ),
              _Action(
                label: '배변 기록',
                icon: Icons.eco_outlined,
                onTap: _busy ? null : () => _quick('stool', '배변', '배변했어요.'),
              ),
              _Action(
                label: '식사 기록',
                icon: Icons.restaurant_outlined,
                onTap: _busy ? null : _meal,
              ),
            ],
          ),
          const SizedBox(height: 11),
          Material(
            color: psigLavender,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: psigPlum),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (activeWalk) ...[
                    Text(
                      '${valueOf(walker?['name'], '반려동물')} 산책 중',
                      style: const TextStyle(
                        color: homeInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    _Elapsed(read: () => _care.walkElapsed),
                  ],
                  Wrap(
                    spacing: 7,
                    runSpacing: 4,
                    children: [
                      PsigPressFeedback(
                        enabled: !_busy,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _walk,
                          style: healthButton(homeGreen),
                          icon: Icon(
                            activeWalk
                                ? Icons.stop_rounded
                                : Icons.directions_walk_rounded,
                            size: 19,
                          ),
                          label: Text(activeWalk ? '산책 끝내기' : '산책 시작'),
                        ),
                      ),
                      if (activeWalk)
                        TextButton(
                          onPressed: _busy ? null : _cancelWalk,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            foregroundColor: homeGreen,
                          ),
                          child: const Text('산책 취소'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_care.pendingCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(
                '돌봄 기록 동기화 대기 ${_care.pendingCount}건',
                style: const TextStyle(color: homeQuiet),
              ),
            ),
          if (_care.syncError case final message?)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(message, style: const TextStyle(color: recordPlum)),
            ),
          const SizedBox(height: 17),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    psigPlum.withValues(alpha: .19),
                    psigLavender,
                  ),
                  psigLavender,
                  psigWhite,
                ],
                stops: const [0, .63, 1],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: psigPlum),
              boxShadow: [
                BoxShadow(
                  blurRadius: 16,
                  offset: const Offset(3, 6),
                  color: psigPlum.withValues(alpha: .22),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const HealthHeading('AI 비서', color: homeInk),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    children: [
                      PsigPressFeedback(
                        enabled: !_busy,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _assist,
                          style: healthButton(psigPlum),
                          icon: const Icon(Icons.mic_none_rounded, size: 19),
                          label: const Text('PSIG에게 말하기'),
                        ),
                      ),
                      _Action(
                        label: '걱정되는 변화',
                        icon: Icons.favorite_outline_rounded,
                        onTap: _busy ? null : _concern,
                        background: psigWhite,
                      ),
                      if (widget.onSharedCare case final shared?)
                        _Action(
                          label: '공동 돌봄',
                          icon: Icons.people_outline_rounded,
                          onTap: shared,
                          background: psigWhite,
                        ),
                      if (widget.onCarePass case final pass?)
                        _Action(
                          label: '케어 패스',
                          icon: Icons.badge_outlined,
                          onTap: pass,
                          background: psigWhite,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _taskLine(PsigJson task) {
    final status = valueOf(task['taskStatus']);
    final finished = status == 'done' || status == 'skipped';
    final due = readTime(task['dueAt'])!;
    final detail = switch (status) {
      'done' => '완료',
      'skipped' => '건너뜀',
      'snoozed' => '미룸 · ${timeLabel(due)}',
      _ => timeLabel(due),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 52,
      leading: finished
          ? Icon(
              status == 'done'
                  ? Icons.check_circle_outline
                  : Icons.remove_circle_outline,
              color: homeGreen,
            )
          : IconButton(
              onPressed: _busy ? null : () => _task(task, 'done'),
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              tooltip: '일정 완료',
              icon: const Icon(Icons.radio_button_unchecked, color: homeGreen),
            ),
      title: Text(
        valueOf(task['note'], '돌봄 일정'),
        style: const TextStyle(color: homeInk),
      ),
      subtitle: Text(detail, style: const TextStyle(color: homeQuiet)),
      trailing: finished
          ? null
          : PopupMenuButton<String>(
              enabled: !_busy,
              tooltip: '일정 처리',
              onSelected: (value) => _task(task, value),
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'done', child: Text('완료')),
                PopupMenuItem(value: 'snoozed', child: Text('30분 뒤에')),
                PopupMenuItem(value: 'skipped', child: Text('건너뛰기')),
              ],
            ),
    );
  }
}

class _WaterAmount extends StatefulWidget {
  const _WaterAmount({required this.current});
  final num current;

  @override
  State<_WaterAmount> createState() => _WaterAmountState();
}

class _WaterAmountState extends State<_WaterAmount> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.current.toString());

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  num? get _value => num.tryParse(_amount.text.trim().replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('빠른 음수량 설정'),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _amount,
        decoration: const InputDecoration(
          labelText: '한 번에 기록할 양',
          suffixText: 'mL',
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (_) {
          final value = _value;
          return value != null && value.isFinite && value > 0
              ? null
              : '0보다 큰 양을 입력해 주세요.';
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState?.validate() ?? false) {
            Navigator.pop(context, _value);
          }
        },
        child: const Text('설정 저장'),
      ),
    ],
  );
}

class _Elapsed extends StatefulWidget {
  const _Elapsed({required this.read});
  final Duration Function() read;
  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final length = widget.read();
    final minutes = length.inMinutes.toString().padLeft(2, '0');
    final seconds = (length.inSeconds % 60).toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        '$minutes:$seconds',
        style: const TextStyle(
          color: homeInk,
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.icon,
    required this.onTap,
    this.background,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color? background;

  @override
  Widget build(BuildContext context) => PsigPressFeedback(
    enabled: onTap != null,
    child: OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: homeGreen,
        backgroundColor: background,
        side: BorderSide(color: homeGreen.withValues(alpha: .34)),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      icon: Icon(icon, size: 19),
      label: Text(label),
    ),
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      18,
      2,
      18,
      MediaQuery.viewInsetsOf(context).bottom + 26,
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 530),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class _AssistSheet extends StatefulWidget {
  const _AssistSheet({required this.care});
  final PsigDailyCare care;
  @override
  State<_AssistSheet> createState() => _AssistSheetState();
}

class _AssistSheetState extends State<_AssistSheet> {
  final _source = TextEditingController();
  final _form = GlobalKey<FormState>();
  late final List<PsigJson> _drafts = widget.care.reviewDrafts
      .map(PsigJson.of)
      .toList();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    final care = widget.care;
    unawaited(
      Future<void>.microtask(care.stopListening).catchError((Object _) {}),
    );
    _source.dispose();
    super.dispose();
  }

  Future<void> _try(Future<void> Function() run) async {
    if (_busy) return;
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await run();
    } catch (problem) {
      if (mounted) setState(() => _error = actionError(problem));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _voice() => _try(() async {
    if (widget.care.listening) {
      await widget.care.stopListening();
      return;
    }
    await widget.care.startListening((text) {
      if (!mounted) return;
      _source.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    });
  });

  Future<void> _interpret() async {
    final text = _source.text.trim();
    if (text.isEmpty) {
      setState(() => _error = '말하거나 입력한 내용이 없어요.');
      return;
    }
    await _try(() async {
      if (widget.care.listening) await widget.care.stopListening();
      final parsed = await widget.care.interpret(text);
      if (!mounted) return;
      setState(() {
        _drafts
          ..clear()
          ..addAll(parsed.map(PsigJson.of));
        if (_drafts.isEmpty) _error = '기록할 내용을 찾지 못했어요. 내용을 조금 더 구체적으로 적어 주세요.';
      });
    });
  }

  Future<void> _save() async {
    if (_drafts.isEmpty || !(_form.currentState?.validate() ?? false)) return;
    if (_drafts.any(
      (draft) =>
          draft['type'] == 'reminder' && readTime(draft['dueAt']) == null,
    )) {
      setState(() => _error = '일정의 날짜와 시간을 선택해 주세요.');
      return;
    }
    await _try(() async {
      final saved = await widget.care.saveDrafts(
        _drafts.map(PsigJson.of).toList(),
      );
      if (mounted) Navigator.pop(context, saved);
    });
  }

  Future<void> _keep() => _try(() async {
    await widget.care.keepDrafts(_drafts.map(PsigJson.of).toList());
    if (mounted) Navigator.pop(context);
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.care,
    builder: (context, _) => _Sheet(
      children: [
        const HealthHeading('PSIG에게 말하기', color: homeInk),
        const SizedBox(height: 12),
        TextField(
          controller: _source,
          minLines: 2,
          maxLines: 4,
          maxLength: 700,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: '문장 입력',
            hintText: '예: 산책 20분 했고 물 100 mL 마셨어요.',
            hintMaxLines: 3,
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (widget.care.speechAvailable)
              _Action(
                label: widget.care.listening ? '음성 입력 멈추기' : '음성 입력 시작',
                icon: widget.care.listening
                    ? Icons.stop_rounded
                    : Icons.mic_none_rounded,
                onTap: _busy ? null : _voice,
              ),
            FilledButton(
              style: healthButton(homeGreen),
              onPressed: _busy ? null : _interpret,
              child: const Text('내용 정리하기'),
            ),
          ],
        ),
        if (widget.care.interpretationSummary case final summary?)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Text(summary, style: const TextStyle(color: homeQuiet)),
          ),
        if (_drafts.isNotEmpty) ...[
          const SizedBox(height: 15),
          const HealthHeading('저장할 기록 확인', color: homeInk),
          const SizedBox(height: 8),
          Form(
            key: _form,
            child: Column(
              children: [
                for (final draft in _drafts)
                  _DraftEditor(
                    key: ObjectKey(draft),
                    draft: draft,
                    onRemove: _busy
                        ? null
                        : () => setState(() => _drafts.remove(draft)),
                  ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton(
                style: healthButton(homeGreen),
                onPressed: _busy ? null : _save,
                child: const Text('확인하고 저장'),
              ),
              TextButton(
                onPressed: _busy ? null : _keep,
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('나중에 검토'),
              ),
            ],
          ),
        ],
        if (_error case final message?) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(message, style: const TextStyle(color: recordPlum)),
          ),
        ],
      ],
    ),
  );
}

class _DraftEditor extends StatefulWidget {
  const _DraftEditor({super.key, required this.draft, required this.onRemove});
  final PsigJson draft;
  final VoidCallback? onRemove;

  @override
  State<_DraftEditor> createState() => _DraftEditorState();
}

class _DraftEditorState extends State<_DraftEditor> {
  late HealthKind _kind = HealthKind.of(widget.draft);

  Future<void> _date() async {
    final today = dayOf(DateTime.now());
    final due = readTime(widget.draft['dueAt']);
    final initial = due != null && !dayOf(due).isBefore(today)
        ? dayOf(due)
        : today;
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(today.year + 20),
      helpText: '예정 날짜 선택',
      cancelText: '취소',
      confirmText: '다음',
    );
    if (!mounted || day == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: due == null
          ? const TimeOfDay(hour: 9, minute: 0)
          : TimeOfDay.fromDateTime(due),
      helpText: '예정 시간 선택',
      cancelText: '취소',
      confirmText: '선택',
    );
    if (!mounted || time == null) return;
    setState(() {
      widget.draft['dueAt'] = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      ).toUtc().toIso8601String();
    });
  }

  @override
  Widget build(BuildContext context) {
    final due = readTime(widget.draft['dueAt']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: homeLeaf,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<HealthKind>(
                      isExpanded: true,
                      isDense: false,
                      itemHeight: null,
                      initialValue: _kind,
                      decoration: const InputDecoration(labelText: '기록 종류'),
                      items: [
                        for (final kind in HealthKind.values)
                          DropdownMenuItem(
                            value: kind,
                            child: Text(kind.title),
                          ),
                      ],
                      onChanged: widget.onRemove == null
                          ? null
                          : (next) {
                              if (next == null || next == _kind) return;
                              setState(() {
                                _kind = next;
                                widget.draft
                                  ..['type'] = next.name
                                  ..remove('value')
                                  ..remove('dueAt')
                                  ..remove('repeat');
                              });
                            },
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    tooltip: '이 항목 제외',
                    onPressed: widget.onRemove,
                    icon: const Icon(Icons.close_rounded, color: homeGreen),
                  ),
                ],
              ),
              TextFormField(
                enabled: widget.onRemove != null,
                initialValue: valueOf(widget.draft['note']),
                decoration: const InputDecoration(labelText: '기록 메모'),
                maxLines: 3,
                minLines: 1,
                onChanged: (value) => widget.draft['note'] = value,
                validator: (value) =>
                    _kind.unit == null && (value?.trim().isEmpty ?? true)
                    ? '기록 내용을 입력해 주세요.'
                    : null,
              ),
              if (_kind.unit case final unit?) ...[
                const SizedBox(height: 8),
                TextFormField(
                  key: ValueKey(_kind),
                  enabled: widget.onRemove != null,
                  initialValue: widget.draft['value']?.toString(),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: _kind.title,
                    suffixText: unit,
                  ),
                  onChanged: (value) => widget.draft['value'] = num.tryParse(
                    value.trim().replaceAll(',', '.'),
                  ),
                  validator: (_) {
                    final value = widget.draft['value'];
                    final limit = _kind == HealthKind.walk ? 1440 : 1000000;
                    return value is num &&
                            value.isFinite &&
                            value > 0 &&
                            value <= limit
                        ? null
                        : '0보다 크고 $limit 이하인 값을 입력해 주세요.';
                  },
                ),
              ],
              if (_kind == HealthKind.reminder)
                TextButton.icon(
                  onPressed: widget.onRemove == null ? null : _date,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    due == null
                        ? '예정 날짜와 시간 선택'
                        : '${shortDate(due)} ${timeLabel(due)}',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

const _concerns = ['식사·음수', '배변', '활동·행동', '걸음걸이', '그 밖의 변화'];
const _periods = ['오늘', '최근 며칠', '일주일 이상', '잘 모르겠어요'];

class _ConcernSheet extends StatefulWidget {
  const _ConcernSheet({
    required this.onCheck,
    required this.onCamera,
    required this.onHospitals,
  });
  final ValueChanged<String> onCheck;
  final VoidCallback onCamera, onHospitals;
  @override
  State<_ConcernSheet> createState() => _ConcernSheetState();
}

class _ConcernSheetState extends State<_ConcernSheet> {
  final _details = TextEditingController();
  String? _topic;
  String? _period;
  bool _urgent = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  void _go(VoidCallback action) {
    Navigator.pop(context);
    action();
  }

  @override
  Widget build(BuildContext context) => _Sheet(
    children: [
      const HealthHeading('걱정되는 변화', color: homeInk),
      const SizedBox(height: 8),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('지금 긴급 신호가 있어요'),
        subtitle: const Text(
          '숨쉬기 어려움, 쓰러짐, 반복 경련, 멈추지 않는 출혈 또는 독성 물질을 먹었을 가능성',
        ),
        value: _urgent,
        onChanged: (value) => setState(() => _urgent = value ?? false),
      ),
      const SizedBox(height: 8),
      if (_urgent) ...[
        const Text(
          '지금 가까운 동물병원에 전화하고 방문하세요.',
          style: TextStyle(color: psigPlum, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          style: healthButton(psigPlum),
          onPressed: () => _go(widget.onHospitals),
          icon: const Icon(Icons.local_hospital_outlined),
          label: const Text('바로 동물병원 찾기'),
        ),
      ] else ...[
        DropdownButtonFormField<String>(
          isExpanded: true,
          isDense: false,
          itemHeight: null,
          initialValue: _topic,
          decoration: const InputDecoration(labelText: '무엇이 달라졌나요?'),
          items: [
            for (final item in _concerns)
              DropdownMenuItem(value: item, child: Text(item)),
          ],
          onChanged: (value) => setState(() => _topic = value),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          isExpanded: true,
          isDense: false,
          itemHeight: null,
          initialValue: _period,
          decoration: const InputDecoration(labelText: '언제부터였나요?'),
          items: [
            for (final item in _periods)
              DropdownMenuItem(value: item, child: Text(item)),
          ],
          onChanged: (value) => setState(() => _period = value),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _details,
          decoration: const InputDecoration(labelText: '관찰한 내용 (선택)'),
          minLines: 2,
          maxLines: 4,
          maxLength: 300,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton(
              style: healthButton(homeGreen),
              onPressed: _topic == null || _period == null
                  ? null
                  : () => _go(
                      () => widget.onCheck(
                        [
                          '걱정되는 변화: $_topic',
                          '시작 시점: $_period',
                          if (_details.text.trim().isNotEmpty)
                            '관찰 내용: ${_details.text.trim()}',
                        ].join('\n'),
                      ),
                    ),
              child: const Text('문진으로 이어가기'),
            ),
            _Action(
              label: '카메라 열기',
              icon: Icons.camera_alt_outlined,
              onTap: () => _go(widget.onCamera),
            ),
          ],
        ),
      ],
    ],
  );
}
