import 'package:material_ui/material_ui.dart';

import 'job_map.dart';
import 'jobs.dart';
import 'oneday_theme.dart';

class JobSearchPage extends StatefulWidget {
  const JobSearchPage({super.key});

  @override
  State<JobSearchPage> createState() => _JobSearchPageState();
}

class _JobSearchPageState extends State<JobSearchPage> {
  final _search = TextEditingController();
  late final _now = DateTime.now();
  late final _allJobs = demoJobs(_now);
  JobCategory? _category;
  DateTime? _date;
  int? _fromMinute;
  int? _toMinute;
  int _radius = 3;
  String? _selectedId;
  DemoJob? _detail;

  bool get _hasFilters =>
      _search.text.isNotEmpty ||
      _date != null ||
      _fromMinute != null ||
      _category != null ||
      _radius != 3;

  void _changeFilters(VoidCallback change) {
    setState(() {
      change();
      _detail = null;
    });
  }

  void _reset() {
    _changeFilters(() {
      _search.clear();
      _category = null;
      _date = null;
      _fromMinute = null;
      _toMinute = null;
      _radius = 3;
      _selectedId = null;
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = filterJobs(
      _allJobs,
      query: _search.text,
      category: _category,
      date: _date,
      fromMinute: _fromMinute,
      toMinute: _toMinute,
      radiusKm: _radius,
    );
    final selected =
        jobs.where((job) => job.id == _selectedId).firstOrNull ??
        jobs.firstOrNull;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 960;
        final short = constraints.maxHeight < 620;
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: DecoratedBox(
            decoration: const BoxDecoration(gradient: onedayBackdrop),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _TopBar(wide: wide),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _filterBar(wide: wide, short: short),
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  wide ? 36 : 14,
                                  0,
                                  wide ? 36 : 14,
                                  wide ? 24 : 10,
                                ),
                                child: wide
                                    ? _wideContent(jobs, selected)
                                    : _compactContent(jobs, selected, short),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _filterBar({required bool wide, required bool short}) {
    final input = TextField(
      key: const Key('job-search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (_) => _changeFilters(() {}),
      decoration: InputDecoration(
        hintText: '동네, 업무, 공고 검색',
        prefixIcon: const Icon(Icons.search, size: 21),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: '검색어 지우기',
                onPressed: () => _changeFilters(_search.clear),
                icon: const Icon(Icons.close, size: 18),
              ),
      ),
    );
    final fields = [
      _FilterButton(
        icon: Icons.calendar_today_outlined,
        label: _date == null ? '근무일' : dateLabel(_date!),
        active: _date != null,
        onTap: _chooseDate,
      ),
      _FilterButton(
        icon: Icons.schedule_outlined,
        label: _fromMinute == null
            ? '시간대'
            : '${timeLabel(_fromMinute!)}–${timeLabel(_toMinute!)}',
        active: _fromMinute != null,
        onTap: _chooseTime,
      ),
      _FilterButton(
        icon: Icons.adjust,
        label: '반경 $_radius km',
        active: _radius != 3,
        onTap: _chooseRadius,
      ),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? 36 : 18,
        wide ? 26 : (short ? 12 : 18),
        wide ? 36 : 18,
        wide ? 18 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!short) ...[
            const Text(
              '홍대·합정 알바',
              style: TextStyle(
                fontSize: 30,
                height: 1.2,
                fontWeight: FontWeight.w800,
                letterSpacing: -.7,
                color: onedayText,
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (wide)
            Row(
              children: [
                Expanded(child: input),
                const SizedBox(width: 12),
                for (final field in fields) ...[
                  field,
                  const SizedBox(width: 8),
                ],
                if (_hasFilters) _resetButton(),
              ],
            )
          else ...[
            input,
            const SizedBox(height: 9),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final field in fields) ...[
                    field,
                    const SizedBox(width: 6),
                  ],
                  if (_hasFilters) _resetButton(),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _categoryChip(null),
                for (final category in JobCategory.values) ...[
                  const SizedBox(width: 6),
                  _categoryChip(category),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resetButton() => TextButton.icon(
    onPressed: _reset,
    icon: const Icon(Icons.restart_alt, size: 17),
    label: const Text('초기화'),
  );

  Widget _categoryChip(JobCategory? category) {
    final selected = _category == category;
    final color = selected ? onedayAccent : onedayText;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: () =>
            _changeFilters(() => _category = selected ? null : category),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 34),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          foregroundColor: color,
          backgroundColor: selected ? onedaySelection : onedaySurface,
          side: BorderSide(
            color: selected ? const Color(0xff7586d5) : onedayLine,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (category != null) ...[
              Icon(jobIcon(category), size: 15),
              const SizedBox(width: 5),
            ],
            Text(
              category?.label ?? '전체',
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wideContent(List<DemoJob> jobs, DemoJob? selected) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 385,
          child: GlassPanel(
            radius: BorderRadius.circular(20),
            raised: true,
            child: _detail == null
                ? _resultList(jobs, selected)
                : _JobDetail(
                    job: _detail!,
                    onClose: () => setState(() => _detail = null),
                  ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(child: _map(jobs, selected, wide: true)),
      ],
    );
  }

  Widget _compactContent(List<DemoJob> jobs, DemoJob? selected, bool short) {
    final ordered = selected == null
        ? jobs
        : [selected, ...jobs.where((job) => job.id != selected.id)];
    if (short) {
      return Column(
        children: [
          Expanded(child: _map(jobs, selected, wide: false)),
          const SizedBox(height: 8),
          Expanded(child: _resultList(ordered, selected, compact: true)),
        ],
      );
    }
    return Stack(
      children: [
        Positioned.fill(bottom: 68, child: _map(jobs, selected, wide: false)),
        DraggableScrollableSheet(
          initialChildSize: .44,
          minChildSize: .26,
          maxChildSize: .88,
          snap: true,
          snapSizes: const [.44],
          builder: (_, controller) => GlassPanel(
            radius: BorderRadius.circular(18),
            raised: true,
            child: _resultList(
              ordered,
              selected,
              controller: controller,
              compact: true,
            ),
          ),
        ),
      ],
    );
  }

  Widget _map(List<DemoJob> jobs, DemoJob? selected, {required bool wide}) =>
      JobMap(
        jobs: jobs,
        selectedId: selected?.id,
        radiusKm: _radius,
        onSelect: (job) => setState(() {
          _selectedId = job.id;
          if (wide && _detail != null) _detail = job;
        }),
      );

  Widget _resultList(
    List<DemoJob> jobs,
    DemoJob? selected, {
    ScrollController? controller,
    bool compact = false,
  }) {
    return ListView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(13, compact ? 8 : 18, 13, 15),
      children: [
        if (controller != null)
          Center(
            child: Container(
              width: 35,
              height: 4,
              decoration: BoxDecoration(
                color: onedayLine,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(5, 10, 5, 12),
          child: Row(
            children: [
              Text(
                '공고 ${jobs.length}개',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: onedayText,
                ),
              ),
              const Spacer(),
              Text(
                compact ? '$_radius km 이내' : '가까운 순',
                style: const TextStyle(color: onedayMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        if (jobs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 23),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.search_off_outlined, color: onedayAccent),
                const SizedBox(height: 9),
                const Text(
                  '조건에 맞는 공고가 없어요',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                const SizedBox(height: 6),
                const Text('검색어나 근무 시간, 반경을 조정해 보세요.'),
                const SizedBox(height: 9),
                _resetButton(),
              ],
            ),
          ),
        for (final job in jobs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _JobCard(
              job: job,
              selected: selected?.id == job.id,
              onOpen: () => _openJob(job, compact: compact),
            ),
          ),
      ],
    );
  }

  void _openJob(DemoJob job, {required bool compact}) {
    setState(() {
      _selectedId = job.id;
      _detail = compact ? null : job;
    });
    if (compact) {
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SizedBox(
          height: MediaQuery.sizeOf(context).height * .57,
          child: _JobDetail(job: job, onClose: () => Navigator.pop(context)),
        ),
      );
    }
  }

  void _chooseRadius() {
    _choices('검색 반경', [
      for (final distance in [1, 3, 5])
        ListTile(
          title: Text('$distance km'),
          selected: distance == _radius,
          trailing: distance == _radius ? const Icon(Icons.check) : null,
          onTap: () {
            _changeFilters(() => _radius = distance);
            Navigator.pop(context);
          },
        ),
    ]);
  }

  void _chooseDate() {
    final today = koreaTime(_now);
    final days = [
      for (var i = 0; i < 14; i++)
        DateTime.utc(today.year, today.month, today.day + i),
    ];
    _choices('근무일', [
      ListTile(
        title: const Text('전체 날짜'),
        selected: _date == null,
        trailing: _date == null ? const Icon(Icons.check) : null,
        onTap: () => _setDate(null),
      ),
      for (final day in days)
        ListTile(
          title: Text(dateLabel(day)),
          selected: day == _date,
          trailing: day == _date ? const Icon(Icons.check) : null,
          onTap: () => _setDate(day),
        ),
    ]);
  }

  void _setDate(DateTime? date) {
    _changeFilters(() => _date = date);
    Navigator.pop(context);
  }

  void _choices(String title, List<Widget> options) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 1, 14, 10),
            child: Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          ...options,
        ],
      ),
    );
  }

  void _chooseTime() {
    var from = _fromMinute ?? 9 * 60;
    var to = _toMinute ?? 18 * 60;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '근무 가능 시간',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _hourSelect(
                      '시작',
                      from,
                      0,
                      23,
                      (value) => update(() => from = value),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _hourSelect(
                      '종료',
                      to,
                      1,
                      24,
                      (value) => update(() => to = value),
                    ),
                  ),
                ],
              ),
              if (from >= to)
                const Padding(
                  padding: EdgeInsets.only(top: 9),
                  child: Text('종료 시간은 시작 시간보다 늦어야 해요.'),
                ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () {
                      _changeFilters(() {
                        _fromMinute = null;
                        _toMinute = null;
                      });
                      Navigator.pop(context);
                    },
                    child: const Text('전체 시간'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: from >= to
                        ? null
                        : () {
                            _changeFilters(() {
                              _fromMinute = from;
                              _toMinute = to;
                            });
                            Navigator.pop(context);
                          },
                    child: const Text('시간 적용'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hourSelect(
    String label,
    int value,
    int first,
    int last,
    ValueChanged<int> onChange,
  ) => InputDecorator(
    decoration: InputDecoration(labelText: label),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: value,
        isExpanded: true,
        isDense: true,
        onChanged: (next) {
          if (next != null) onChange(next);
        },
        items: [
          for (var hour = first; hour <= last; hour++)
            DropdownMenuItem(
              value: hour * 60,
              child: Text(timeLabel(hour * 60)),
            ),
        ],
      ),
    ),
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: BorderRadius.zero,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 36 : 18,
              vertical: 11,
            ),
            child: Row(
              children: [
                Container(
                  width: 35,
                  height: 35,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [onedayPrimary, Color(0xff523789)],
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(11)),
                  ),
                  child: const Icon(
                    Icons.location_on_outlined,
                    color: onedayWhite,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 9),
                const Text(
                  '원데이 알바',
                  style: TextStyle(
                    color: onedayText,
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                    letterSpacing: -.4,
                  ),
                ),
                const Spacer(),
                const Icon(Icons.info_outline, size: 15, color: onedayMuted),
                const SizedBox(width: 5),
                const Text(
                  '가상 공고',
                  style: TextStyle(
                    color: onedayMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: active ? onedaySelection : onedaySurface,
        foregroundColor: active ? onedayAccent : onedayText,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        side: BorderSide(color: active ? onedayAccent : onedayLine),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15),
          const SizedBox(width: 5),
          Text(label),
          const SizedBox(width: 2),
          const Icon(Icons.keyboard_arrow_down, size: 16),
        ],
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.selected,
    required this.onOpen,
  });
  final DemoJob job;
  final bool selected;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final mutedColor = selected ? walletMuted : onedayMuted;
    final content = InkWell(
      onTap: onOpen,
      focusColor: selected ? walletSheen : null,
      hoverColor: selected ? const Color(0x1aa6afff) : null,
      splashColor: selected ? walletSheen : null,
      child: Padding(
        padding: EdgeInsets.all(selected ? 13 : 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _JobCategoryIcon(category: job.category, onWallet: selected),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    job.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: onedayText,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 19, color: mutedColor),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              '${job.neighborhood} · ${job.distanceLabel} · ${job.business}',
              style: TextStyle(color: mutedColor, fontSize: 12),
            ),
            if (selected)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(height: 1, color: walletSheen),
              )
            else
              const SizedBox(height: 6),
            Wrap(
              alignment: selected
                  ? WrapAlignment.spaceBetween
                  : WrapAlignment.start,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  job.shiftLabel,
                  style: TextStyle(fontSize: 12, color: mutedColor),
                ),
                Text(
                  job.payLabel,
                  style: selected
                      ? walletPayStyle
                      : const TextStyle(
                          fontSize: 13,
                          color: onedayAccent,
                          fontWeight: FontWeight.w800,
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return Semantics(
      selected: selected,
      child: selected
          ? WalletPlate(child: content)
          : Material(
              color: onedaySurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
                side: const BorderSide(color: onedayLine),
              ),
              clipBehavior: Clip.antiAlias,
              child: content,
            ),
    );
  }
}

class _JobCategoryIcon extends StatelessWidget {
  const _JobCategoryIcon({required this.category, required this.onWallet});

  final JobCategory category;
  final bool onWallet;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 33,
      height: 33,
      decoration: BoxDecoration(
        color: onWallet ? const Color(0x29a6afff) : onedaySelection,
        borderRadius: BorderRadius.circular(10),
        border: onWallet ? Border.all(color: walletSheen) : null,
      ),
      child: Icon(
        jobIcon(category),
        size: 17,
        color: onWallet ? walletAccent : onedayAccent,
      ),
    );
  }
}

class _JobDetail extends StatelessWidget {
  const _JobDetail({required this.job, required this.onClose});
  final DemoJob job;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(21, 15, 21, 25),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onClose,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('공고 목록'),
          ),
        ),
        const SizedBox(height: 12),
        WalletPlate(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _JobCategoryIcon(category: job.category, onWallet: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job.title,
                            style: const TextStyle(
                              color: onedayText,
                              fontSize: 22,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${job.business} · ${job.category.label}',
                            style: const TextStyle(color: walletMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: walletSheen),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    const Text('급여', style: TextStyle(color: walletMuted)),
                    Text(
                      job.payLabel,
                      style: walletPayStyle.copyWith(fontSize: 24),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _detailRow('근무 시간', job.shiftLabel),
        _detailRow(
          '근무 지역',
          '${job.neighborhood} · 기준 위치에서 ${job.distanceLabel}',
        ),
        const Divider(),
        const SizedBox(height: 13),
        const Text(
          '업무 내용',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 7),
        Text(
          job.description,
          style: const TextStyle(height: 1.55, color: onedayMuted),
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 77,
          child: Text(label, style: const TextStyle(color: onedayMuted)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: onedayText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}
