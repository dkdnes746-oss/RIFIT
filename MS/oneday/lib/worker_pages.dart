import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'job_details.dart';
import 'jobs.dart';
import 'oneday_demo.dart';
import 'oneday_theme.dart';
import 'weekly_schedule.dart';

void _openJob(BuildContext context, OnedayDemo demo, DemoJob job) =>
    openOnedayPage(
      context,
      JobDetailPage(job: job, demo: demo, area: demo.searchArea),
    );

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key, required this.demo, required this.onExplore});
  final OnedayDemo demo;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) => OnedayPage(
    title: '찜한 공고',
    maxWidth: 660,
    children: [
      if (demo.favorites.isEmpty)
        Surface(
          padding: const EdgeInsets.all(10),
          child: EmptyContent(
            '찜한 공고가 없어요',
            '관심 있는 공고에 하트를 누르면 여기서 다시 볼 수 있어요.',
            icon: Icons.favorite_border_rounded,
            action: TextButton(
              onPressed: onExplore,
              child: const Text('공고 탐색'),
            ),
          ),
        )
      else
        for (final job in demo.favorites)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: JobCard(
              job: job,
              demo: demo,
              area: demo.searchArea,
              onOpen: () => _openJob(context, demo, job),
            ),
          ),
    ],
  );
}

class SchedulePage extends StatefulWidget {
  const SchedulePage({
    super.key,
    required this.demo,
    required this.onExploreDay,
  });
  final OnedayDemo demo;
  final ValueChanged<DateTime> onExploreDay;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  late DateTime _selected = widget.demo.today;
  bool _showWeek = true;

  void _moveMonth(int amount) => setState(() {
    _selected = DateTime.utc(_selected.year, _selected.month + amount, 1);
  });

  @override
  Widget build(BuildContext context) {
    final demo = widget.demo;
    final confirmed =
        demo.applications
            .where((job) => demo.status(job.id) == HireStatus.confirmed)
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final completed =
        demo.applications
            .where((job) => demo.status(job.id) == HireStatus.completed)
            .toList()
          ..sort((a, b) => b.start.compareTo(a.start));
    final weekStart = scheduleWeekStart(_selected);
    final weekEnd = weekStart.add(const Duration(days: 7));
    final monthPay = confirmed
        .where(
          (job) =>
              job.day.year == _selected.year &&
              job.day.month == _selected.month,
        )
        .fold(0, (sum, job) => sum + job.expectedPay);
    final weekPay = confirmed
        .where(
          (job) => !job.day.isBefore(weekStart) && job.day.isBefore(weekEnd),
        )
        .fold(0, (sum, job) => sum + job.expectedPay);

    final calendar = _showWeek
        ? WeeklySchedule(
            demo: demo,
            selectedDay: _selected,
            onSelectDay: (day) => setState(() => _selected = day),
            onExploreDay: widget.onExploreDay,
            onOpenJob: (job) => _openJob(context, demo, job),
          )
        : _calendar(
            confirmed.map((job) => job.day).toSet(),
            completed.map((job) => job.day).toSet(),
          );
    final agenda = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Surface(
          color: limeTint,
          borderColor: const Color(0xffd7e4b6),
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('예상 세전 수입', style: sectionTitleStyle),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _income('선택일의 주간', weekPay)),
                  const SizedBox(width: 12),
                  Expanded(child: _income('${_selected.month}월 예상', monthPay)),
                ],
              ),
              const SizedBox(height: 9),
              const Text('채용이 확정된 가상 근무 기준', style: secondaryStyle),
            ],
          ),
        ),
        const SizedBox(height: 19),
        _agendaSection('예정 근무', confirmed),
        const SizedBox(height: 16),
        _agendaSection('완료 근무', completed),
      ],
    );
    return OnedayPage(
      title: '내 일정',
      maxWidth: 960,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('주간 시간표')),
              ButtonSegment(value: false, label: Text('월간 달력')),
            ],
            selected: {_showWeek},
            showSelectedIcon: false,
            onSelectionChanged: (view) =>
                setState(() => _showWeek = view.single),
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 705
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: calendar),
                    const SizedBox(width: 17),
                    Expanded(flex: 9, child: agenda),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [calendar, const SizedBox(height: 14), agenda],
                ),
        ),
      ],
    );
  }

  Widget _income(String title, int amount) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: smallLabelStyle.copyWith(color: limeInk)),
      const SizedBox(height: 6),
      Text(won(amount), style: payStyle.copyWith(fontSize: 23)),
    ],
  );

  Widget _calendar(Set<DateTime> confirmed, Set<DateTime> completed) {
    final demo = widget.demo;
    final first = DateTime.utc(_selected.year, _selected.month);
    final days = DateTime.utc(_selected.year, _selected.month + 1, 0).day;
    final blanks = first.weekday - DateTime.monday;
    final available = demo.isAvailable(_selected);
    return Surface(
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: '이전 달',
                onPressed: () => _moveMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '${_selected.year}년 ${_selected.month}월',
                  textAlign: TextAlign.center,
                  style: sectionTitleStyle,
                ),
              ),
              IconButton(
                tooltip: '다음 달',
                onPressed: () => _moveMonth(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          Row(
            children: [
              for (final weekday in ['월', '화', '수', '목', '금', '토', '일'])
                Expanded(
                  child: Center(child: Text(weekday, style: secondaryStyle)),
                ),
            ],
          ),
          const SizedBox(height: 5),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 41,
              mainAxisSpacing: 3,
              crossAxisSpacing: 2,
            ),
            itemCount: ((days + blanks + 6) ~/ 7) * 7,
            itemBuilder: (context, index) {
              final date = index - blanks + 1;
              if (date < 1 || date > days) return const SizedBox.shrink();
              final day = DateTime.utc(first.year, first.month, date);
              final selected = _selected == day;
              final canWork = demo.isAvailable(day);
              final booked = confirmed.contains(day);
              final finished = completed.contains(day);
              return Semantics(
                selected: selected,
                button: true,
                label: [
                  dateLabel(day),
                  if (canWork) '근무 가능',
                  if (booked) '채용 확정',
                  if (finished) '근무 완료',
                ].join(', '),
                child: Material(
                  color: selected ? limeTint : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                    side: BorderSide(
                      color: selected ? limeBorder : Colors.transparent,
                    ),
                  ),
                  child: InkWell(
                    key: ValueKey('calendar-${day.toIso8601String()}'),
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => setState(() => _selected = day),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$date',
                          style: TextStyle(
                            fontWeight: day == demo.today || selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            fontSize: 13,
                            color: day == demo.today ? limeInk : inkColor,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (canWork) _dot(const Color(0xff799632)),
                            if (booked) _dot(inkColor),
                            if (finished) _dot(const Color(0xff889398)),
                            if (!canWork && !booked && !finished)
                              const SizedBox(height: 5),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 5,
            children: [
              _calendarKey(const Color(0xff799632), '근무 가능'),
              _calendarKey(inkColor, '채용 확정'),
              _calendarKey(const Color(0xff889398), '근무 완료'),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('toggle-availability'),
            onPressed: _selected.isBefore(demo.today)
                ? null
                : () => demo.toggleAvailability(_selected),
            icon: Icon(
              available
                  ? Icons.remove_circle_outline
                  : Icons.event_available_outlined,
              size: 17,
            ),
            label: Text(
              '${dateLabel(_selected)} ${available ? '근무 가능 해제' : '근무 가능일로 표시'}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(Color color) => Container(
    width: 5,
    height: 5,
    margin: const EdgeInsets.symmetric(horizontal: 1),
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _calendarKey(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _dot(color),
      const SizedBox(width: 4),
      Text(label, style: secondaryStyle.copyWith(fontSize: 11)),
    ],
  );

  Widget _agendaSection(String title, List<DemoJob> jobs) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: sectionTitleStyle),
      const SizedBox(height: 7),
      if (jobs.isEmpty)
        const Text('표시할 근무가 없어요.', style: secondaryStyle)
      else
        Surface(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Column(
            children: [
              for (final job in jobs)
                ListTile(
                  title: Text(
                    job.title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(job.shiftLabel, style: secondaryStyle),
                  trailing: Text(
                    won(job.expectedPay),
                    style: smallLabelStyle.copyWith(color: limeInk),
                  ),
                  onTap: () => _openJob(context, widget.demo, job),
                ),
            ],
          ),
        ),
    ],
  );
}

class ChatPage extends StatelessWidget {
  const ChatPage({super.key, required this.demo});
  final OnedayDemo demo;

  @override
  Widget build(BuildContext context) {
    final applications = demo.applications;
    return OnedayPage(
      title: '채팅',
      maxWidth: 660,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            '가상 공고의 지원과 채용 제안을 확인하는 테스트 채팅이에요.',
            style: secondaryStyle,
          ),
        ),
        if (applications.isEmpty)
          const Surface(
            child: EmptyContent(
              '대화가 없어요',
              '공고에 지원하면 대화가 표시돼요.',
              icon: Icons.chat_bubble_outline_rounded,
            ),
          )
        else
          Surface(
            child: Column(
              children: [
                for (final (index, job) in applications.indexed) ...[
                  if (index != 0)
                    const Divider(height: 1, indent: 13, endIndent: 13),
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: categoryColor(job.category),
                      child: Icon(
                        jobIcon(job.category),
                        color: inkColor,
                        size: 19,
                      ),
                    ),
                    title: Text(
                      job.business,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      demo.messages(job.id).lastOrNull?.text ?? job.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: hireTag(demo.status(job.id)!),
                    onTap: () => openOnedayPage(
                      context,
                      _ChatThread(demo: demo, job: job),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ChatThread extends StatefulWidget {
  const _ChatThread({required this.demo, required this.job});
  final OnedayDemo demo;
  final DemoJob job;

  @override
  State<_ChatThread> createState() => _ChatThreadState();
}

class _ChatThreadState extends State<_ChatThread> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _send() {
    final input = _message.text.trim();
    if (input.isEmpty) return;
    widget.demo.sendMessage(widget.job, input);
    _message.clear();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.demo,
    builder: (context, _) {
      final demo = widget.demo;
      final job = widget.job;
      final messages = demo.messages(job.id);
      return Scaffold(
        appBar: AppBar(
          backgroundColor: canvasColor,
          title: Text(job.business),
          actions: const [Tag('테스트 채팅'), SizedBox(width: 12)],
        ),
        body: OnedayPage(
          title: job.title,
          maxWidth: 670,
          children: [
            Surface(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  hireTag(demo.status(job.id)!),
                  const SizedBox(height: 8),
                  const Text(
                    '업무와 근무 조건은 공고 상세에서 확인할 수 있어요.',
                    style: secondaryStyle,
                  ),
                  TextButton(
                    onPressed: () => _openJob(context, demo, job),
                    child: const Text('공고 및 제안 보기'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final message in messages)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6, left: 25),
                  child: Surface(
                    color: limeTint,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Text(message.text),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              6,
              14,
              8 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _message,
                    maxLength: 300,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: '테스트 메시지',
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _send, child: const Text('보내기')),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.demo});
  final OnedayDemo demo;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _form = GlobalKey<FormState>();
  late final _nickname = TextEditingController(
    text: widget.demo.profile.nickname,
  );
  late final _gross = TextEditingController(
    text: widget.demo.profile.minimumGross == 0
        ? ''
        : '${widget.demo.profile.minimumGross}',
  );
  late final _areas = {...widget.demo.profile.areaIds};
  late final _categories = {...widget.demo.profile.categories};
  late bool _consent = widget.demo.profile.noticesAllowed;

  @override
  void dispose() {
    _nickname.dispose();
    _gross.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    widget.demo.updateProfile(
      DemoProfile(
        nickname: _nickname.text.trim(),
        areaIds: _areas,
        categories: _categories,
        minimumGross: int.tryParse(_gross.text) ?? 0,
        noticesAllowed: _consent,
      ),
    );
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('테스트 프로필을 저장했어요.')));
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: OnedayPage(
      title: 'MY',
      maxWidth: 640,
      children: [
        Surface(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('기본 프로필', style: sectionTitleStyle),
              const SizedBox(height: 10),
              TextFormField(
                controller: _nickname,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: '닉네임',
                  counterText: '',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? '닉네임을 입력해 주세요.'
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Surface(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('희망 근무 조건', style: sectionTitleStyle),
              const SizedBox(height: 13),
              const Text('희망 지역', style: smallLabelStyle),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final area in jobAreas)
                    FilterChip(
                      label: Text(area.label),
                      selected: _areas.contains(area.id),
                      onSelected: (selected) => setState(
                        () => selected
                            ? _areas.add(area.id)
                            : _areas.remove(area.id),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 11),
              const Text('희망 직종', style: smallLabelStyle),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final category in JobCategory.values)
                    FilterChip(
                      label: Text(category.label),
                      selected: _categories.contains(category),
                      onSelected: (selected) => setState(
                        () => selected
                            ? _categories.add(category)
                            : _categories.remove(category),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 9),
              TextFormField(
                controller: _gross,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(8),
                ],
                decoration: const InputDecoration(
                  labelText: '최소 예상 세전 수입',
                  suffixText: '원',
                  hintText: '제한 없음',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Surface(
          child: SwitchListTile(
            title: const Text('맞춤 알림 수신 동의'),
            subtitle: const Text(
              '희망 지역과 근무 조건이 맞는 가상 공고를 매칭해요. 실제 문자는 발송되지 않아요.',
            ),
            value: _consent,
            onChanged: (value) => setState(() => _consent = value),
          ),
        ),
        const SizedBox(height: 13),
        FilledButton(onPressed: _save, child: const Text('프로필 저장')),
      ],
    ),
  );
}
