import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'job_details.dart';
import 'jobs.dart';
import 'oneday_demo.dart';
import 'oneday_theme.dart';

enum _OwnerFilter {
  all('전체'),
  applicants('지원자 있음'),
  confirmed('채용 확정');

  const _OwnerFilter(this.label);
  final String label;
}

class EmployerPage extends StatefulWidget {
  const EmployerPage({super.key, required this.demo});
  final OnedayDemo demo;

  @override
  State<EmployerPage> createState() => _EmployerPageState();
}

class _EmployerPageState extends State<EmployerPage> {
  _OwnerFilter _filter = _OwnerFilter.all;

  @override
  Widget build(BuildContext context) {
    final demo = widget.demo;
    final posts = demo.ownedPosts;
    final visible = posts
        .where(
          (job) => switch (_filter) {
            _OwnerFilter.all => true,
            _OwnerFilter.applicants =>
              demo.status(job.id) == HireStatus.applied ||
                  demo.status(job.id) == HireStatus.offered,
            _OwnerFilter.confirmed =>
              demo.status(job.id) == HireStatus.confirmed,
          },
        )
        .toList();
    final applicants = posts
        .where(
          (job) =>
              demo.status(job.id) == HireStatus.applied ||
              demo.status(job.id) == HireStatus.offered,
        )
        .length;
    final confirmed = posts
        .where((job) => demo.status(job.id) == HireStatus.confirmed)
        .length;
    return OnedayPage(
      title: '공고 관리',
      maxWidth: 1000,
      children: [
        Surface(
          color: brandTint,
          borderColor: lineColor,
          padding: const EdgeInsets.all(15),
          child: LayoutBuilder(
            builder: (context, box) {
              final stats = Row(
                children: [
                  _stat('가상 공고', posts.length),
                  _stat('지원 · 제안', applicants),
                  _stat('채용 확정', confirmed),
                ],
              );
              final create = FilledButton.icon(
                key: const Key('new-post'),
                onPressed: () async {
                  final created = await openOnedayPage<bool>(
                    context,
                    _PostForm(demo: demo),
                  );
                  if (created == true && mounted) {
                    setState(() => _filter = _OwnerFilter.all);
                  }
                },
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text('가상 공고 등록'),
              );
              return box.maxWidth >= 510
                  ? Row(
                      children: [
                        Expanded(child: stats),
                        const SizedBox(width: 15),
                        create,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [stats, const SizedBox(height: 13), create],
                    );
            },
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 5,
          children: [
            for (final value in _OwnerFilter.values)
              ChoiceChip(
                label: Text(value.label),
                selected: _filter == value,
                onSelected: (_) => setState(() => _filter = value),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Surface(
          child: Column(
            children: [
              if (visible.isEmpty)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: EmptyContent(
                    '해당하는 가상 공고가 없어요',
                    '다른 상태를 선택해 주세요.',
                    icon: Icons.inbox_outlined,
                  ),
                ),
              for (final (index, job) in visible.indexed) ...[
                if (index > 0)
                  const Divider(height: 1, indent: 13, endIndent: 13),
                ListTile(
                  key: ValueKey('owner-job-${job.id}'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  leading: DecoratedBox(
                    decoration: BoxDecoration(
                      color: quietColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SizedBox(
                      width: 35,
                      height: 35,
                      child: Icon(jobIcon(job.category), size: 18),
                    ),
                  ),
                  title: Text(
                    job.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    '${job.shiftLabel}\n${job.neighborhood} · 확정 ${demo.filled(job)}/${job.positions}명',
                    style: secondaryStyle,
                    maxLines: 3,
                  ),
                  trailing: switch (demo.status(job.id)) {
                    final HireStatus status => hireTag(status),
                    null => const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: mutedColor,
                    ),
                  },
                  onTap: () => openOnedayPage(
                    context,
                    _ApplicantPage(demo: demo, job: job),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Expanded _stat(String label, int count) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: smallLabelStyle.copyWith(color: brandInk)),
        const SizedBox(height: 5),
        Text('$count', style: payStyle.copyWith(fontSize: 27)),
      ],
    ),
  );
}

class _ApplicantPage extends StatelessWidget {
  const _ApplicantPage({required this.demo, required this.job});
  final OnedayDemo demo;
  final DemoJob job;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: demo,
    builder: (context, _) {
      final status = demo.status(job.id);
      final notices = demo.noticePreview(job);
      return Scaffold(
        appBar: AppBar(
          backgroundColor: canvasColor,
          title: const Text('가상 공고 관리'),
        ),
        body: OnedayPage(
          title: job.title,
          children: [
            Surface(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${job.business} · ${job.neighborhood}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${job.shiftLabel} · ${job.payLabel}',
                    style: secondaryStyle,
                  ),
                  const SizedBox(height: 8),
                  Tag(
                    '확정 ${demo.filled(job)} / 모집 ${job.positions}명',
                    color: brandTint,
                    foreground: brandInk,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 17),
            const Text('지원자 및 확정 인원', style: sectionTitleStyle),
            const SizedBox(height: 7),
            Surface(
              padding: const EdgeInsets.all(13),
              child: status == null
                  ? const Text('가상 지원자가 아직 없어요.', style: secondaryStyle)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: brandTint,
                              child: Icon(
                                Icons.person_outline,
                                color: brandInk,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                demo.profile.nickname,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            hireTag(status),
                          ],
                        ),
                        if (demo.canOffer(job)) ...[
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            key: const Key('employer-offer'),
                            onPressed: () => demo.offer(job),
                            icon: const Icon(Icons.send_outlined, size: 17),
                            label: const Text('채용 제안 보내기'),
                          ),
                        ] else if (status == HireStatus.offered) ...[
                          const SizedBox(height: 8),
                          const Text(
                            '구직자의 제안 수락을 기다리고 있어요.',
                            style: secondaryStyle,
                          ),
                        ] else if (demo.canComplete(job)) ...[
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: () => demo.complete(job),
                            child: const Text('근무 완료 처리'),
                          ),
                        ] else if (status == HireStatus.confirmed) ...[
                          const SizedBox(height: 8),
                          const Text(
                            '구직자가 제안을 수락했고 근무가 확정됐어요.',
                            style: secondaryStyle,
                          ),
                        ],
                      ],
                    ),
            ),
            const SizedBox(height: 16),
            _NoticePreview(matches: notices),
          ],
        ),
      );
    },
  );
}

class _NoticePreview extends StatelessWidget {
  const _NoticePreview({required this.matches});
  final List<String> matches;

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.all(13),
    color: quietColor,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '알림 매칭 테스트 · ${matches.length}명',
          style: sectionTitleStyle.copyWith(fontSize: 15),
        ),
        const SizedBox(height: 5),
        const Text(
          '수신 동의와 희망 지역·업종·급여·근무 가능일이 일치한 경우만 표시해요. 실제 문자는 발송하지 않아요.',
          style: secondaryStyle,
        ),
        if (matches.isNotEmpty) ...[
          const SizedBox(height: 7),
          Wrap(
            spacing: 5,
            runSpacing: 4,
            children: [
              for (final candidate in matches)
                Tag(candidate, color: paperColor, foreground: inkColor),
            ],
          ),
        ],
      ],
    ),
  );
}

class _PostForm extends StatefulWidget {
  const _PostForm({required this.demo});
  final OnedayDemo demo;

  @override
  State<_PostForm> createState() => _PostFormState();
}

class _PostFormState extends State<_PostForm> {
  final _form = GlobalKey<FormState>();
  final _business = TextEditingController();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _pay = TextEditingController();
  final _rest = TextEditingController(text: '30');
  final _positions = TextEditingController(text: '1');
  JobArea _area = homeArea;
  JobCategory _category = JobCategory.cafe;
  late DateTime _day = koreaDay(widget.demo.now.add(const Duration(days: 4)));
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 15, minute: 0);
  JobPayUnit _payUnit = JobPayUnit.hourly;
  String? _error;
  bool _reviewing = false;

  @override
  void dispose() {
    for (final field in [
      _business,
      _title,
      _description,
      _pay,
      _rest,
      _positions,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;
  int get _shiftMinutes => (_minutes(_end) - _minutes(_start) + 1440) % 1440;

  void _change(VoidCallback update) => setState(() {
    update();
    _error = null;
  });

  DemoJob _draft() {
    final start = koreaShiftStart(_day, _minutes(_start));
    return DemoJob(
      id: 'post-${widget.demo.now.microsecondsSinceEpoch}-${widget.demo.ownedPosts.length}',
      title: _title.text.trim(),
      business: _business.text.trim(),
      neighborhood: _area.neighborhood,
      category: _category,
      latitude: _area.latitude,
      longitude: _area.longitude,
      start: start,
      end: start.add(Duration(minutes: _shiftMinutes)),
      pay: int.tryParse(_pay.text) ?? 0,
      hourly: _payUnit == JobPayUnit.hourly,
      payByTask: _payUnit == JobPayUnit.perTask,
      description: _description.text.trim(),
      breakMinutes: int.tryParse(_rest.text) ?? 0,
      positions: int.tryParse(_positions.text) ?? 0,
      areaId: _area.id,
    );
  }

  Future<void> _pickDate() async {
    final earliest = koreaDay(widget.demo.now.add(const Duration(hours: 72)));
    final picked = await showDatePicker(
      context: context,
      firstDate: earliest,
      lastDate: earliest.add(const Duration(days: 365)),
      initialDate: _day.isBefore(earliest) ? earliest : _day,
      helpText: '근무일 선택',
    );
    if (mounted && picked != null) {
      _change(() => _day = DateTime.utc(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _pickTime({required bool start}) async {
    final result = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
      helpText: start ? '근무 시작 시간' : '근무 종료 시간',
    );
    if (mounted && result != null) {
      _change(() {
        if (start) {
          _start = result;
        } else {
          _end = result;
        }
      });
    }
  }

  Future<void> _review() async {
    if (_reviewing || !_form.currentState!.validate()) return;
    final job = _draft();
    final error = postingError(job, widget.demo.now);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    FocusScope.of(context).unfocus();
    _reviewing = true;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(17, 0, 17, 17),
        children: [
          const Text('등록 전 확인', style: sectionTitleStyle),
          const SizedBox(height: 8),
          Text(job.title, style: pageTitleStyle.copyWith(fontSize: 24)),
          const SizedBox(height: 5),
          Text(
            '${job.business} · ${job.category.label} · ${_area.label}',
            style: secondaryStyle,
          ),
          const SizedBox(height: 8),
          Text(job.description, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 9),
          Text(job.shiftLabel),
          Text(
            '유급 ${durationLabel(job.paidMinutes)} · 휴게 ${durationLabel(job.breakMinutes)} · ${job.positions}명 모집',
          ),
          Text(
            job.payByTask
                ? job.payLabel
                : '${job.payLabel} · 예상 세전 ${won(job.expectedPay)}',
          ),
          const SizedBox(height: 10),
          _NoticePreview(matches: widget.demo.noticePreview(job)),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('post-publish'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('가상 공고 등록하기'),
          ),
        ],
      ),
    );
    _reviewing = false;
    if (!mounted || ok != true) return;
    final validation = widget.demo.publish(job);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final rest = int.tryParse(_rest.text) ?? 0;
    final paid = (_shiftMinutes - rest).clamp(0, 1440);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: canvasColor,
        title: const Text('가상 공고 등록'),
      ),
      body: Form(
        key: _form,
        child: OnedayPage(
          title: '공고 등록',
          maxWidth: 650,
          children: [
            const Text('근무 시작 최소 72시간 전까지 등록할 수 있어요.', style: secondaryStyle),
            const SizedBox(height: 11),
            Surface(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('업무와 근무지', style: sectionTitleStyle),
                  const SizedBox(height: 10),
                  _text(_business, '가상 업체명', 'post-business', 28),
                  const SizedBox(height: 8),
                  _text(_title, '공고 제목', 'post-title', 45),
                  const SizedBox(height: 8),
                  _text(
                    _description,
                    '업무 내용',
                    'post-description',
                    350,
                    lines: 3,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<JobCategory>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '업종'),
                    items: [
                      for (final category in JobCategory.values)
                        DropdownMenuItem(
                          value: category,
                          child: Text(category.label),
                        ),
                    ],
                    onChanged: (category) =>
                        _change(() => _category = category!),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<JobArea>(
                    initialValue: _area,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '공개 근무 지역'),
                    items: [
                      for (final area in jobAreas)
                        DropdownMenuItem(value: area, child: Text(area.label)),
                    ],
                    onChanged: (area) => _change(() => _area = area!),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    '테스트 지도에는 동네 또는 역 주변만 표시돼요.',
                    style: secondaryStyle,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 11),
            Surface(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('근무 조건', style: sectionTitleStyle),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 17),
                    label: Text('근무일 ${dateLabel(_day)}'),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _pickTime(start: true),
                          child: Text('시작 ${timeLabel(_minutes(_start))}'),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _pickTime(start: false),
                          child: Text('종료 ${timeLabel(_minutes(_end))}'),
                        ),
                      ),
                    ],
                  ),
                  if (_minutes(_end) < _minutes(_start))
                    const Padding(
                      padding: EdgeInsets.only(top: 5),
                      child: Text('종료 시간은 다음 날이에요.', style: secondaryStyle),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _number(
                          _rest,
                          '휴게시간',
                          '분',
                          'post-break',
                          minimum: 0,
                          onChanged: (_) => _change(() {}),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: _number(
                          _positions,
                          '모집 인원',
                          '명',
                          'post-positions',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '유급 근무시간 ${durationLabel(paid)}',
                    style: smallLabelStyle.copyWith(color: brandInk),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<JobPayUnit>(
                          initialValue: _payUnit,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: '급여 형태'),
                          items: [
                            for (final unit in JobPayUnit.values)
                              DropdownMenuItem(
                                value: unit,
                                child: Text(unit.label),
                              ),
                          ],
                          onChanged: (value) =>
                              _change(() => _payUnit = value!),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: _number(
                          _pay,
                          '급여',
                          '원',
                          'post-payout',
                          digits: 8,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 11),
            FilledButton(
              key: const Key('post-review'),
              onPressed: _review,
              child: const Text('등록 내용 확인'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _text(
    TextEditingController controller,
    String label,
    String key,
    int max, {
    int lines = 1,
  }) => TextFormField(
    key: Key(key),
    controller: controller,
    maxLength: max,
    maxLines: lines,
    decoration: InputDecoration(labelText: label, counterText: ''),
    validator: (value) =>
        value == null || value.trim().isEmpty ? '이 항목을 입력해 주세요.' : null,
  );

  Widget _number(
    TextEditingController controller,
    String label,
    String unit,
    String key, {
    int minimum = 1,
    int digits = 3,
    ValueChanged<String>? onChanged,
  }) => TextFormField(
    key: Key(key),
    controller: controller,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(digits),
    ],
    decoration: InputDecoration(labelText: label, suffixText: unit),
    validator: (value) =>
        (int.tryParse(value ?? '') ?? -1) < minimum ? '숫자를 확인해 주세요.' : null,
    onChanged: onChanged,
  );
}
