import 'package:material_ui/material_ui.dart';

import 'availability_picker.dart';
import 'job_details.dart';
import 'job_map.dart';
import 'jobs.dart';
import 'oneday_demo.dart';
import 'oneday_theme.dart';

class JobSearchPage extends StatefulWidget {
  const JobSearchPage({
    super.key,
    required this.demo,
    this.scheduledSearch,
    this.openTimePicker = false,
  });
  final OnedayDemo demo;
  final ({DateTime day, int revision})? scheduledSearch;
  final bool openTimePicker;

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
  late AvailabilityWindow? _availability = AvailabilityWindow(
    widget.scheduledSearch?.day ?? _suggestedDay,
  );
  bool _searchVisible = false;

  DateTime get _suggestedDay =>
      widget.demo.discoverable
          .where((job) => job.distanceFrom(_area) <= 3)
          .map((job) => job.day)
          .fold<DateTime?>(
            null,
            (first, day) => first == null || day.isBefore(first) ? day : first,
          ) ??
      widget.demo.today;

  JobPayFilter _pay = JobPayFilter.any;
  int _radius = 3;
  String? _selectedId;
  bool _mapMode = true;
  static const _sheetRest = .495;

  bool get _filtered =>
      _search.text.isNotEmpty ||
      _category != null ||
      _pay != JobPayFilter.any ||
      _radius != 3 ||
      _area != homeArea;

  @override
  void initState() {
    super.initState();
    if (widget.openTimePicker) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _chooseTime();
      });
    }
  }

  @override
  void didUpdateWidget(covariant JobSearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final requested = widget.scheduledSearch;
    if (requested != null && requested != oldWidget.scheduledSearch) {
      _availability = AvailabilityWindow(requested.day);
      _selectedId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToFirst();
      });
    }
  }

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
    _pay = JobPayFilter.any;
    _radius = 3;
  });

  void _selectPin(DemoJob job) {
    setState(() => _selectedId = job.id);
    _scrollToFirst();
    if (_sheet.isAttached && _sheet.size < _sheetRest) {
      final duration = motionDuration(context, 230);
      if (duration == Duration.zero) {
        _sheet.jumpTo(_sheetRest);
      } else {
        _sheet.animateTo(
          _sheetRest,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  void _toggleSheet() {
    if (!_sheet.isAttached) return;
    final target = _sheet.size > _sheetRest + .05 ? _sheetRest : .88;
    final duration = motionDuration(context, 240);
    if (duration == Duration.zero) {
      _sheet.jumpTo(target);
    } else {
      _sheet.animateTo(target, duration: duration, curve: Curves.easeOutCubic);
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
      availability: _availability,
      radiusKm: _radius,
      pay: _pay,
    );
    final chosen = results.where((job) => job.id == _selectedId).firstOrNull;
    final selected = chosen ?? results.firstOrNull;
    final ordered = [?chosen, ...results.where((job) => job.id != chosen?.id)];
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 960;
        final compactHeight = constraints.maxHeight < 540;
        final shortHeader = constraints.maxHeight < 480;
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
              _heading(wide, shortHeader),
              SizedBox(height: wide ? 18 : 9),
              _filterBar(wide),
              SizedBox(height: wide ? 14 : 8),
              Expanded(
                child: IndexedStack(
                  index: _mapMode ? 0 : 1,
                  sizing: StackFit.expand,
                  children: [
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _map(results, selected)),
                          const SizedBox(width: 18),
                          SizedBox(
                            width: (constraints.maxWidth * .32).clamp(
                              368.0,
                              446.0,
                            ),
                            child: Surface(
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
                              bottomInset: box.maxHeight * _sheetRest,
                            ),
                            DraggableScrollableSheet(
                              controller: _sheet,
                              initialChildSize: _sheetRest,
                              minChildSize: .15,
                              maxChildSize: .94,
                              snap: true,
                              snapSizes: const [_sheetRest],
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

  Widget _heading(bool wide, bool short) {
    final title = Semantics(
      header: true,
      child: Text(
        '틈알바',
        style: pageTitleStyle.copyWith(
          fontSize: wide ? 48 : 29,
          letterSpacing: wide ? -1.65 : -.90,
        ),
      ),
    );
    final region = OutlinedButton(
      key: const ValueKey('지역 선택'),
      onPressed: _chooseArea,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_on_outlined, size: 18, color: brandInk),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              _area.label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const Icon(Icons.expand_more_rounded, size: 16),
        ],
      ),
    );
    final availability = _availability;
    final schedule = Material(
      color: inkColor,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        key: const ValueKey('시간대 선택'),
        borderRadius: BorderRadius.circular(15),
        onTap: _chooseTime,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: short ? 6 : 10,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: brandColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(
                    Icons.schedule_rounded,
                    size: 18,
                    color: paperColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '일할 시간',
                      style: smallLabelStyle.copyWith(
                        color: const Color(0xffd9d9d9),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      availability == null
                          ? '전체 공고 보는 중'
                          : '${dateLabel(availability.day)}  ·  ${availability.timeRange}',
                      style: payStyle.copyWith(
                        color: paperColor,
                        letterSpacing: -.3,
                        fontSize: wide ? 18 : 16,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.tune_rounded, color: brandColor, size: 19),
            ],
          ),
        ),
      ),
    );

    if (wide) {
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                const SizedBox(height: 6),
                Text(
                  '내 시간 안에 끝나는 알바',
                  style: secondaryStyle.copyWith(fontSize: 15),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 166),
            child: region,
          ),
          const SizedBox(width: 10),
          SizedBox(width: 320, child: schedule),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  const Text('내 시간 안에 끝나는 알바', style: secondaryStyle),
                ],
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: region,
            ),
          ],
        ),
        const SizedBox(height: 8),
        schedule,
      ],
    );
  }

  Widget _filterBar(bool wide) {
    final search = TextField(
      key: const Key('job-search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (_) => _filtersChanged(() {}),
      decoration: InputDecoration(
        isDense: true,
        hintText: '업무, 업체명, 동네 검색',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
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
          if (!wide)
            IconButton(
              tooltip: '공고 검색',
              isSelected: _searchVisible,
              onPressed: () => setState(() => _searchVisible = !_searchVisible),
              icon: const Icon(Icons.search_rounded, size: 21),
              selectedIcon: const Icon(Icons.close_rounded, size: 21),
              style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
            ),
          _filter(
            '날짜 선택',
            '날짜',
            Icons.calendar_today_outlined,
            _chooseDate,
            active: _availability != null,
            wide: wide,
          ),
          _filter(
            '업종 선택',
            _category?.label ?? '업무',
            Icons.grid_view_outlined,
            _chooseCategory,
            active: _category != null,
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
            '급여 선택',
            _pay.label,
            Icons.payments_outlined,
            _choosePay,
            active: _pay != JobPayFilter.any,
            wide: wide,
          ),
          if (_filtered)
            TextButton(onPressed: _reset, child: const Text('초기화')),
        ],
      ),
    );
    final view = _ViewSwitch(
      mapMode: _mapMode,
      onChanged: (mode) => setState(() => _mapMode = mode),
    );
    if (wide) {
      return Row(
        children: [
          SizedBox(width: 232, child: search),
          const SizedBox(width: 9),
          Expanded(child: filters),
          const SizedBox(width: 8),
          view,
        ],
      );
    }
    return Column(
      children: [
        if (_searchVisible) ...[search, const SizedBox(height: 5)],
        Row(
          children: [
            Expanded(child: filters),
            const SizedBox(width: 4),
            view,
          ],
        ),
      ],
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
    padding: EdgeInsets.only(right: wide ? 5 : 4),
    child: Tooltip(
      message: tooltip,
      child: OutlinedButton(
        key: ValueKey(tooltip),
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: EdgeInsets.symmetric(horizontal: wide ? 10 : 7),
          backgroundColor: active ? brandTint : paperColor,
          foregroundColor: active ? brandInk : inkColor,
          side: BorderSide(color: active ? brandBorder : lineColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (wide) ...[Icon(icon, size: 15), const SizedBox(width: 5)],
            Text(label, style: smallLabelStyle),
            if (wide) const Icon(Icons.expand_more_rounded, size: 15),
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
      padding: EdgeInsets.fromLTRB(sheet ? 14 : 16, sheet ? 0 : 14, 10, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _availability == null ? '전체 공고' : '내 시간에 맞는 공고',
              style: sectionTitleStyle.copyWith(fontSize: sheet ? 17 : 22),
            ),
          ),
          Semantics(
            liveRegion: true,
            child: Tag(
              '공고 ${jobs.length}개',
              color: brandTint,
              foreground: brandInk,
            ),
          ),
          if (sheet)
            IconButton(
              tooltip: '공고 패널 펼치기 또는 접기',
              visualDensity: VisualDensity.compact,
              onPressed: _toggleSheet,
              icon: const Icon(Icons.unfold_more_rounded, size: 18),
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
                  color: const Color(0xffcccccc),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          );
        }
        if (jobs.isEmpty) {
          return EmptyContent(
            '조건에 맞는 공고가 없어요',
            '일할 시간이나 검색 거리를 변경해 보세요.',
            icon: Icons.search_off_rounded,
            action: Wrap(
              alignment: WrapAlignment.center,
              spacing: 5,
              children: [
                TextButton(
                  onPressed: _chooseTime,
                  child: const Text('일할 시간 변경'),
                ),
                TextButton(
                  onPressed: _chooseRadius,
                  child: const Text('거리 변경'),
                ),
              ],
            ),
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
            recommended: _availability != null,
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
    final current = _availability;
    final choice = await _pick<DateTime>('근무 날짜', [
      for (var offset = 0; offset < 15; offset++)
        (
          now.add(Duration(days: offset)),
          dateLabel(now.add(Duration(days: offset))),
        ),
    ], current?.day);
    if (mounted && choice != null) {
      _filtersChanged(
        () => _availability = AvailabilityWindow(
          choice,
          startMinute: current?.startMinute ?? 0,
          endMinute: current?.endMinute ?? 1440,
        ),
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

  Future<T?> _pick<T>(String title, List<(T, String)> options, T? current) =>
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
                    ? const Icon(Icons.check_rounded, color: brandInk)
                    : null,
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      );

  Future<void> _chooseTime() async {
    final choice = await showModalBottomSheet<({AvailabilityWindow? window})>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => AvailabilityPicker(
        today: widget.demo.today,
        current: _availability ?? AvailabilityWindow(_suggestedDay),
      ),
    );
    if (mounted && choice != null) {
      _filtersChanged(() => _availability = choice.window);
    }
  }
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
            constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: selected ? brandTint : Colors.transparent,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (MediaQuery.sizeOf(context).width >= 600) ...[
                  Icon(icon, size: 15, color: selected ? brandInk : mutedColor),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: smallLabelStyle.copyWith(
                    color: selected ? brandInk : mutedColor,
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
                          color: brandInk,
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
