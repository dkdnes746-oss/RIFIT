import 'package:catdog/psig_palette.dart';
import 'package:catdog/psig_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../psig_device.dart';

typedef HealthRow = Map<String, dynamic>;

const homePaper = psigWhite;
const homeGreen = psigPlum;
const homeInk = psigBlackberry;
const homeQuiet = psigBlackberry;
const homeLeaf = psigWhite;
const recordPaper = psigWhite;
const recordPlum = psigPlum;
const recordInk = psigBlackberry;
const recordQuiet = psigBlackberry;
const recordLilac = psigWhite;

String valueOf(Object? value, [String fallback = '']) {
  if (value is! String || value.trim().isEmpty) return fallback;
  return value;
}

DateTime? readTime(Object? value) =>
    DateTime.tryParse(valueOf(value))?.toLocal();
DateTime dayOf(DateTime source) =>
    DateTime(source.year, source.month, source.day);
bool sameDay(DateTime left, DateTime right) =>
    left.year == right.year &&
    left.month == right.month &&
    left.day == right.day;

String shortDate(DateTime date) => '${date.month}월 ${date.day}일';
String timeLabel(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

Future<DateTime?> showHealthDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  required String helpText,
  required String fieldLabelText,
  required String confirmText,
}) {
  final width =
      MediaQuery.sizeOf(context).width -
      MediaQuery.paddingOf(context).horizontal;
  final compact =
      width < 360 && MediaQuery.textScalerOf(context).scale(14) >= 22;
  return showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    helpText: helpText,
    fieldLabelText: fieldLabelText,
    cancelText: '취소',
    confirmText: confirmText,
    initialEntryMode: compact
        ? DatePickerEntryMode.inputOnly
        : DatePickerEntryMode.calendar,
    builder: compact
        ? (context, child) {
            final theme = Theme.of(context);
            return Theme(
              data: theme.copyWith(
                datePickerTheme: theme.datePickerTheme.copyWith(
                  headerHeadlineStyle: theme.textTheme.titleMedium,
                ),
              ),
              child: child!,
            );
          }
        : null,
  );
}

String actionError(Object problem) => problem.toString().replaceFirst(
  RegExp(r'^(Exception|StateError|PsigError):\s*'),
  '',
);

HealthRow? activePet(PsigStore store) {
  for (final item in store.pets) {
    if (item['id'] == store.petId) return item;
  }
  return store.pets.firstOrNull;
}

List<HealthRow> petRecords(PsigStore store, HealthRow? pet) {
  final id = pet?['id'];
  if (id is! String || id.isEmpty) return const [];
  final selected = store.records.where((item) => item['petId'] == id).toList();
  return selected..sort(
    (left, right) => (readTime(right['at'])?.millisecondsSinceEpoch ?? 0)
        .compareTo(readTime(left['at'])?.millisecondsSinceEpoch ?? 0),
  );
}

enum HealthKind {
  food('식사', Icons.restaurant_rounded),
  water('음수량', Icons.water_drop_outlined, 'mL'),
  stool('배변', Icons.water_drop_outlined),
  activity('활동', Icons.directions_walk_rounded),
  walk('산책 시간', Icons.pets_outlined, '분'),
  weight('체중', Icons.monitor_weight_outlined, 'kg'),
  note('건강 메모', Icons.sticky_note_2_outlined),
  reminder('일정', Icons.notifications_none_rounded);

  const HealthKind(this.title, this.icon, [this.unit]);
  final String title;
  final IconData icon;
  final String? unit;

  static HealthKind of(HealthRow row) =>
      values.where((kind) => kind.name == row['type']).firstOrNull ??
      HealthKind.note;
}

class PsigPressFeedback extends StatefulWidget {
  const PsigPressFeedback({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<PsigPressFeedback> createState() => _PsigPressFeedbackState();
}

class _PsigPressFeedbackState extends State<PsigPressFeedback> {
  int? _pointer;

  void _release(PointerEvent event) {
    if (_pointer == event.pointer) setState(() => _pointer = null);
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    final pressed = widget.enabled && _pointer != null;
    return Listener(
      onPointerDown: widget.enabled
          ? (event) {
              if (_pointer == null) setState(() => _pointer = event.pointer);
            }
          : null,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: AnimatedScale(
        scale: pressed ? .97 : 1,
        duration: Duration(milliseconds: pressed ? 95 : 180),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class HealthHeading extends StatelessWidget {
  const HealthHeading(
    this.text, {
    required this.color,
    this.large = false,
    super.key,
  });

  final String text;
  final Color color;
  final bool large;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style:
          (large
                  ? Theme.of(context).textTheme.headlineMedium
                  : Theme.of(context).textTheme.titleLarge)
              ?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                height: 1.23,
              ),
    ),
  );
}

ButtonStyle healthButton(Color fill, {Color text = Colors.white}) =>
    FilledButton.styleFrom(
      backgroundColor: fill,
      foregroundColor: text,
      minimumSize: const Size(48, 49),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );

class PetControls extends StatelessWidget {
  const PetControls({
    required this.store,
    required this.pet,
    this.plum = false,
    super.key,
  });

  final PsigStore store;
  final HealthRow? pet;
  final bool plum;

  @override
  Widget build(BuildContext context) {
    final ink = plum ? recordPlum : homeGreen;
    return Wrap(
      spacing: 7,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final item in store.pets)
          if (item['id'] case final String id)
            Semantics(
              selected: id == pet?['id'],
              child: OutlinedButton(
                onPressed: () => store.selectPet(id),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  foregroundColor: id == pet?['id'] ? psigWhite : ink,
                  backgroundColor: id == pet?['id'] ? ink : psigWhite,
                  side: BorderSide(color: ink),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  valueOf(item['name'], '반려동물'),
                  style: TextStyle(
                    fontWeight: id == pet?['id']
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
        TextButton.icon(
          onPressed: () => showPetEditor(context, store),
          icon: const Icon(Icons.add_rounded, size: 19),
          label: const Text('반려동물 추가'),
          style: TextButton.styleFrom(
            foregroundColor: ink,
            minimumSize: const Size(48, 48),
          ),
        ),
      ],
    );
  }
}

Future<void> showPetEditor(
  BuildContext context,
  PsigStore store, [
  HealthRow? pet,
]) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  backgroundColor: Colors.white,
  showDragHandle: true,
  builder: (context) => _PetEditor(store: store, pet: pet),
);

class _PetEditor extends StatefulWidget {
  const _PetEditor({required this.store, required this.pet});
  final PsigStore store;
  final HealthRow? pet;

  @override
  State<_PetEditor> createState() => _PetEditorState();
}

class _PetEditorState extends State<_PetEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: valueOf(widget.pet?['name']));
  late final _breed = TextEditingController(
    text: valueOf(widget.pet?['breed']),
  );
  late String _species = widget.pet?['species'] == 'cat' ? 'cat' : 'dog';
  late DateTime? _birthday = readTime(widget.pet?['birthday']);
  late bool _birthdayReminder = widget.pet?['birthdayReminderEnabled'] == true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _breed.dispose();
    super.dispose();
  }

  Future<void> _chooseDay() async {
    final now = dayOf(DateTime.now());
    final old = _birthday;
    final selected = await showHealthDatePicker(
      context: context,
      initialDate: old != null && !old.isAfter(now) && old.year >= 1990
          ? old
          : DateTime(now.year - 1, now.month, now.day),
      firstDate: DateTime(1990),
      lastDate: now,
      fieldLabelText: '생일',
      helpText: '생일 선택',
      confirmText: '선택',
    );
    if (mounted && selected != null) setState(() => _birthday = selected);
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      var reminderEnabled = _birthday != null && _birthdayReminder;
      var permissionDenied = false;
      if (reminderEnabled &&
          !widget.store.preview &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        permissionDenied = !await PsigReminders().requestBirthdayPermission();
        if (!mounted) return;
        reminderEnabled = !permissionDenied;
      }
      final response = await widget.store.action('pet.save', {
        if (widget.pet?['id'] case final String id) 'id': id,
        'name': _name.text.trim(),
        'species': _species,
        'breed': _breed.text.trim(),
        'birthday': switch (_birthday) {
          final day? =>
            '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
          null => null,
        },
        'birthdayReminderEnabled': reminderEnabled,
      });
      if (!mounted) return;
      final saved = response['pet'];
      final selected = valueOf(
        response['id'] ??
            (saved is Map ? saved['id'] : null) ??
            widget.pet?['id'],
      );
      if (selected.isNotEmpty) widget.store.selectPet(selected);
      if (permissionDenied) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('생일은 저장했어요. 알림을 받으려면 기기 설정에서 PSIG의 알림을 허용해 주세요.'),
          ),
        );
      }
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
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
        constraints: const BoxConstraints(maxWidth: 490),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HealthHeading(
                widget.pet == null ? '반려동물 등록' : '반려동물 정보 수정',
                color: homeInk,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                maxLength: 50,
                decoration: const InputDecoration(labelText: '이름'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? '이름을 입력해 주세요.'
                    : null,
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                children: [
                  for (final (id, label) in [('dog', '강아지'), ('cat', '고양이')])
                    ChoiceChip(
                      label: Text(label),
                      selected: _species == id,
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _species = id),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _breed,
                textInputAction: TextInputAction.done,
                maxLength: 80,
                decoration: const InputDecoration(labelText: '품종 (선택)'),
              ),
              OutlinedButton.icon(
                onPressed: _saving ? null : _chooseDay,
                icon: const Icon(Icons.cake_outlined),
                label: Text(
                  _birthday == null
                      ? '생일 선택 (선택)'
                      : '${_birthday!.year}년 ${shortDate(_birthday!)}',
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
              ),
              if (_birthday != null) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('생일 알림 받기'),
                  subtitle: Text(
                    widget.store.preview || kIsWeb
                        ? '매년 생일 오전 9시에 모바일 앱에서 알려드려요.'
                        : '매년 생일 오전 9시 (한국 시간)',
                  ),
                  value: _birthdayReminder,
                  onChanged: _saving
                      ? null
                      : (enabled) =>
                            setState(() => _birthdayReminder = enabled),
                ),
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                          _birthday = null;
                          _birthdayReminder = false;
                        }),
                  child: const Text('생일 입력 지우기'),
                ),
              ],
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
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: healthButton(homeGreen),
                child: Text(_saving ? '저장하는 중' : '반려동물 저장'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
