import 'package:material_ui/material_ui.dart';

import 'job_details.dart';
import 'job_map.dart';
import 'jobs.dart';
import 'oneday_demo.dart';
import 'oneday_theme.dart';

class JobSearchPage extends StatefulWidget {
  const JobSearchPage({super.key, required this.demo});
  final OnedayDemo demo;

  @override
  State<JobSearchPage> createState() => _JobSearchPageState();
}

class _JobSearchPageState extends State<JobSearchPage> {
  final _search = TextEditingController();
  final _desktopList = ScrollController();
  final _fullList = ScrollController();
  final _sheet = DraggableScrollableController();
  ScrollController? _sheetList;
  JobArea get _area => widget.demo.searchArea;
  JobCategory? _category;
  DateTime? _date;
  (int, int)? _hours;
  JobPayFilter _pay = JobPayFilter.any;
  int _radius = 3;
  String? _selectedId;
  bool _mapMode = true;

  bool get _filtered =>
      _search.text.isNotEmpty ||
      _category != null ||
      _date != null ||
      _hours != null ||
      _pay != JobPayFilter.any ||
      _radius != 3 ||
      _area != homeArea;

  @override
  void dispose() {
    _search.dispose();
    _desktopList.dispose();
    _fullList.dispose();
    _sheet.dispose();
    super.dispose();
  }

  void _scrollToFirst() {
    for (final controller in [_desktopList, _fullList, _sheetList]) {
      if (controller?.hasClients == true) controller!.jumpTo(0);
    }
  }

  void _filtersChanged(VoidCallback change) {
    setState(() {
      change();
      _selectedId = null;
    });
    _scrollToFirst();
  }

  void _reset() => _filtersChanged(() {
    _search.clear();
    widget.demo.moveSearchTo(homeArea);
    _category = null;
    _date = null;
    _hours = null;
    _pay = JobPayFilter.any;
    _radius = 3;
  });

  void _selectPin(DemoJob job) {
    setState(() => _selectedId = job.id);
    _scrollToFirst();
    if (_sheet.isAttached && _sheet.size < .43) {
      final duration = motionDuration(context, 230);
      if (duration == Duration.zero) {
        _sheet.jumpTo(.43);
      } else {
        _sheet.animateTo(.43, duration: duration, curve: Curves.easeOutCubic);
      }
    }
  }

  void _open(DemoJob job) => openOnedayPage(
    context,
    JobDetailPage(job: job, demo: widget.demo, area: _area),
  );

  @override
  Widget build(BuildContext context) {
    final results = filterJobs(
      widget.demo.discoverable,
      query: _search.text,
      category: _category,
      area: _area,
      date: _date,
      radiusKm: _radius,
      pay: _pay,
      fromMinute: _hours?.$1,
      toMinute: _hours?.$2,
    );
    final chosen = results.where((job) => job.id == _selectedId).firstOrNull;
    final selected = chosen ?? results.firstOrNull;
    final ordered = [?chosen, ...results.where((job) => job.id != chosen?.id)];
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 960;
        final compactHeight = constraints.maxHeight < 480;
        final gutter = wide ? 32.0 : 13.0;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            gutter,
            wide ? 20 : 13,
            gutter,
            wide ? 14 : 6,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '내 주변 알바',
                      style: pageTitleStyle.copyWith(fontSize: wide ? 35 : 27),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _ViewSwitch(
                    mapMode: _mapMode,
                    onChanged: (mode) => setState(() => _mapMode = mode),
                  ),
                ],
              ),
              SizedBox(height: wide ? 13 : 10),
              _filterBar(wide),
              SizedBox(height: wide ? 14 : 10),
              Expanded(
                child: IndexedStack(
                  index: _mapMode ? 0 : 1,
                  sizing: StackFit.expand,
                  children: [
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: (constraints.maxWidth * .292).clamp(
                              358.0,
                              425.0,
                            ),
                            child: Surface(
                              color: const Color(0xfff8f9f3),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: _results(
                                  ordered,
                                  selected,
                                  controller: _desktopList,
                                  stickyHeader: true,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 15),
                          Expanded(child: _map(results, selected)),
                        ],
                      )
                    else if (compactHeight)
                      Column(
                        children: [
                          Expanded(child: _map(results, selected)),
                          const SizedBox(height: 6),
                          Expanded(
                            child: _results(
                              ordered,
                              selected,
                              controller: _desktopList,
                            ),
                          ),
                        ],
                      )
                    else
                      LayoutBuilder(
                        builder: (context, box) => Stack(
                          fit: StackFit.expand,
                          children: [
                            _map(
                              results,
                              selected,
                              bottomInset: box.maxHeight * .40,
                            ),
                            DraggableScrollableSheet(
                              controller: _sheet,
                              initialChildSize: .43,
                              minChildSize: .15,
                              maxChildSize: .94,
                              snap: true,
                              snapSizes: const [.43],
                              builder: (context, controller) {
                                _sheetList = controller;
                                return Surface(
                                  raised: true,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(18),
                                    child: _results(
                                      ordered,
                                      selected,
                                      controller: controller,
                                      sheet: true,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 850),
                        child: _results(
                          ordered,
                          selected,
                          controller: _fullList,
                          stickyHeader: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _map(
    List<DemoJob> jobs,
    DemoJob? selected, {
    double bottomInset = 0,
  }) => JobMap(
    jobs: jobs,
    selectedId: selected?.id,
    area: _area,
    radiusKm: _radius,
    bottomInset: bottomInset,
    onSelect: _selectPin,
    onSearchHere: (area) =>
        _filtersChanged(() => widget.demo.moveSearchTo(area)),
  );

  Widget _filterBar(bool wide) {
    final search = TextField(
      key: const Key('job-search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (_) => _filtersChanged(() {}),
      decoration: InputDecoration(
        isDense: true,
        hintText: '업무, 업체명, 동네 검색',
        prefixIcon: const Icon(Icons.search_rounded, size: 21),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: '검색어 지우기',
                onPressed: () => _filtersChanged(_search.clear),
                icon: const Icon(Icons.close_rounded, size: 17),
              ),
      ),
    );
    final filters = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _filter(
            '지역 선택',
            _area.label,
            Icons.location_on_outlined,
            _chooseArea,
            active: true,
            wide: wide,
          ),
          _filter(
            '날짜 선택',
            _date == null ? '날짜' : dateLabel(_date!),
            Icons.calendar_today_outlined,
            _chooseDate,
            active: _date != null,
            wide: wide,
          ),
          _filter(
            '업종 선택',
            _category?.label ?? '업종',
            Icons.grid_view_outlined,
            _chooseCategory,
            active: _category != null,
            wide: wide,
          ),
          _filter(
            '급여 선택',
            _pay.label,
            Icons.payments_outlined,
            _choosePay,
            active: _pay != JobPayFilter.any,
            wide: wide,
          ),
          _filter(
            '거리 선택',
            '$_radius km',
            Icons.adjust_rounded,
            _chooseRadius,
            active: _radius != 3,
            wide: wide,
          ),
          _filter(
            '시간대 선택',
            _hours == null
                ? '시간대'
                : '${timeLabel(_hours!.$1)}–${timeLabel(_hours!.$2)}',
            Icons.schedule_outlined,
            _chooseTime,
            active: _hours != null,
            wide: wide,
          ),
          if (_filtered)
            TextButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.restart_alt, size: 17),
              label: const Text('초기화'),
            ),
        ],
      ),
    );
    if (wide) {
      return LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            Expanded(child: search),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .70),
              child: filters,
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [search, const SizedBox(height: 6), filters],
    );
  }

  Widget _filter(
    String tooltip,
    String label,
    IconData icon,
    VoidCallback onPressed, {
    required bool active,
    required bool wide,
  }) => Padding(
    padding: const EdgeInsets.only(right: 5),
    child: Tooltip(
      message: tooltip,
      child: OutlinedButton(
        key: ValueKey(tooltip),
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: Size(44, wide ? 43 : 34),
          padding: EdgeInsets.symmetric(horizontal: wide ? 11 : 7),
          backgroundColor: active ? limeTint : paperColor,
          foregroundColor: active ? limeInk : inkColor,
          side: BorderSide(color: active ? const Color(0xffc4d69a) : lineColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (wide || tooltip == '지역 선택') ...[
              Icon(icon, size: 15),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 1),
            const Icon(Icons.expand_more_rounded, size: 13),
          ],
        ),
      ),
    ),
  );

  Widget _results(
    List<DemoJob> jobs,
    DemoJob? selected, {
    required ScrollController controller,
    bool stickyHeader = false,
    bool sheet = false,
  }) {
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: '공고 '),
                  TextSpan(
                    text: '${jobs.length}개',
                    style: const TextStyle(color: limeInk),
                  ),
                ],
              ),
              style: sectionTitleStyle.copyWith(fontSize: 18),
            ),
          ),
          Text(
            _selectedId == null ? '$_radius km 이내 · 거리순' : '선택 공고 우선',
            style: secondaryStyle.copyWith(fontSize: 11),
          ),
        ],
      ),
    );
    final list = ListView.builder(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
      itemCount: jobs.length + (sheet ? 2 : 0) + (jobs.isEmpty ? 1 : 0),
      findChildIndexCallback: (key) {
        if (key is! ValueKey<String> || !key.value.startsWith('result-')) {
          return null;
        }
        final index = jobs.indexWhere((job) => key.value == 'result-${job.id}');
        return index < 0 ? null : index + (sheet ? 2 : 0);
      },
      itemBuilder: (context, index) {
        if (sheet && index < 2) {
          if (index == 1) return header;
          return SizedBox(
            key: const Key('sheet-grab-handle'),
            height: 15,
            child: Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xffc9cec1),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          );
        }
        if (jobs.isEmpty) {
          return EmptyContent(
            '조건에 맞는 공고가 없어요',
            '지역이나 날짜, 업종 필터를 바꿔 보세요.',
            icon: Icons.search_off_rounded,
            action: TextButton(onPressed: _reset, child: const Text('초기화')),
          );
        }
        final job = jobs[index - (sheet ? 2 : 0)];
        return Padding(
          key: ValueKey('result-${job.id}'),
          padding: const EdgeInsets.only(bottom: 8),
          child: JobCard(
            job: job,
            demo: widget.demo,
            area: _area,
            selected: selected?.id == job.id,
            onOpen: () => _open(job),
          ),
        );
      },
    );
    return stickyHeader
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(child: list),
            ],
          )
        : list;
  }

  Future<void> _chooseArea() async {
    final picked = await showModalBottomSheet<JobArea>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => AreaPicker(current: _area),
    );
    if (mounted && picked != null) {
      _filtersChanged(() => widget.demo.moveSearchTo(picked));
    }
  }

  Future<void> _chooseDate() async {
    final now = widget.demo.today;
    final choice = await _pick<int>('근무 날짜', [
      const (0, '전체 날짜'),
      for (var offset = 0; offset < 15; offset++)
        (offset + 1, dateLabel(now.add(Duration(days: offset)))),
    ], _date == null ? 0 : _date!.difference(now).inDays + 1);
    if (mounted && choice != null) {
      _filtersChanged(
        () => _date = choice == 0 ? null : now.add(Duration(days: choice - 1)),
      );
    }
  }

  Future<void> _chooseCategory() async {
    final choice = await _pick<int>('업종', [
      const (-1, '전체 업종'),
      for (final category in JobCategory.values)
        (category.index, category.label),
    ], _category?.index ?? -1);
    if (mounted && choice != null) {
      _filtersChanged(
        () => _category = choice < 0 ? null : JobCategory.values[choice],
      );
    }
  }

  Future<void> _choosePay() async {
    final choice = await _pick<JobPayFilter>('급여', [
      for (final pay in JobPayFilter.values)
        (pay, pay == JobPayFilter.any ? '전체 급여' : pay.label),
    ], _pay);
    if (mounted && choice != null) _filtersChanged(() => _pay = choice);
  }

  Future<void> _chooseRadius() async {
    final choice = await _pick<int>('검색 거리', [
      for (final radius in [1, 3, 5]) (radius, '$radius km 이내'),
    ], _radius);
    if (mounted && choice != null) _filtersChanged(() => _radius = choice);
  }

  Future<T?> _pick<T>(String title, List<(T, String)> options, T current) =>
      showModalBottomSheet<T>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(15, 0, 15, 13),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 0, 8, 9),
              child: Text(title, style: sectionTitleStyle),
            ),
            for (final (value, label) in options)
              ListTile(
                title: Text(label),
                selected: value == current,
                trailing: value == current
                    ? const Icon(Icons.check_rounded, color: limeInk)
                    : null,
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      );

  Future<void> _chooseTime() async {
    var start = _hours?.$1 ?? 9 * 60;
    var end = _hours?.$2 ?? 18 * 60;
    final selection = await showModalBottomSheet<(int, int)>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('근무 가능 시간', style: sectionTitleStyle),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _hourField(
                      '시작',
                      start,
                      0,
                      (next) => setSheet(() => start = next!),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _hourField(
                      '종료',
                      end,
                      1,
                      (next) => setSheet(() => end = next!),
                    ),
                  ),
                ],
              ),
              if (start >= end)
                const Padding(
                  padding: EdgeInsets.only(top: 7),
                  child: Text('종료 시간은 시작 시간보다 늦어야 해요.'),
                ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, (-1, -1)),
                    child: const Text('전체 시간'),
                  ),
                  FilledButton(
                    onPressed: start < end
                        ? () => Navigator.pop(context, (start, end))
                        : null,
                    child: const Text('시간 적용'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && selection != null) {
      _filtersChanged(() => _hours = selection.$1 < 0 ? null : selection);
    }
  }

  Widget _hourField(
    String label,
    int value,
    int first,
    ValueChanged<int?> change,
  ) => DropdownButtonFormField<int>(
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    isExpanded: true,
    items: [
      for (var hour = first; hour < 24 + first; hour++)
        DropdownMenuItem(value: hour * 60, child: Text(timeLabel(hour * 60))),
    ],
    onChanged: change,
  );
}

class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.mapMode, required this.onChanged});
  final bool mapMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Surface(
    radius: 12,
    padding: const EdgeInsets.all(3),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _option(context, true, Icons.map_outlined, '지도'),
        _option(context, false, Icons.view_list_outlined, '목록'),
      ],
    ),
  );

  Widget _option(BuildContext context, bool mode, IconData icon, String label) {
    final selected = mapMode == mode;
    return Semantics(
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('view-$label'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => onChanged(mode),
          child: AnimatedContainer(
            duration: motionDuration(context),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: selected ? limeTint : Colors.transparent,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: selected ? limeInk : mutedColor),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: smallLabelStyle.copyWith(
                    color: selected ? limeInk : mutedColor,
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

class AreaPicker extends StatefulWidget {
  const AreaPicker({super.key, required this.current});
  final JobArea current;

  @override
  State<AreaPicker> createState() => _AreaPickerState();
}

class _AreaPickerState extends State<AreaPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final items = jobAreas.where(
      (area) => '${area.label} ${area.neighborhood}'.contains(_query.trim()),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 10,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .51,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('지역 또는 지하철역', style: sectionTitleStyle),
              const SizedBox(height: 10),
              TextField(
                key: const Key('region-search'),
                onChanged: (query) => setState(() => _query = query),
                decoration: const InputDecoration(
                  hintText: '동네, 지하철역 검색',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 5),
              Expanded(
                child: ListView(
                  children: [
                    if (items.isEmpty)
                      const EmptyContent(
                        '검색한 지역이 없어요',
                        '역 이름이나 동네 이름을 바꿔 보세요.',
                        icon: Icons.location_off_outlined,
                      ),
                    for (final area in items)
                      ListTile(
                        key: ValueKey('area-${area.id}'),
                        leading: Icon(
                          area == homeArea
                              ? Icons.location_on_outlined
                              : Icons.train_outlined,
                          color: limeInk,
                        ),
                        title: Text(area.label),
                        subtitle: Text(area.neighborhood),
                        selected: widget.current.id == area.id,
                        trailing: widget.current.id == area.id
                            ? const Icon(Icons.check_rounded)
                            : null,
                        onTap: () => Navigator.pop(context, area),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
