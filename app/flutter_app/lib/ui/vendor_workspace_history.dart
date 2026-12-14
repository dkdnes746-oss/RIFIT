import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/vendor_workspace.dart';
import 'app.dart' show PageSurface, Panel, StatusLabel;
import 'vendor_workspace_files.dart';
import 'vendor_workspace_forms.dart' show rfpSelect;
import 'vendor_workspace_view.dart'
    show
        VendorSubmissionVersion,
        VendorWorkspaceHeading,
        vendorHistoryPath,
        vendorWorkspacePaneHeight,
        vendorWorkspaceWide;
import 'workspace_controller.dart';
import 'workspace_design.dart';

part 'vendor_workspace_history_record.dart';

enum _HistoryKind {
  submitted('제출 기록'),
  notSubmitted('미제출'),
  withdrawn('철회');

  const _HistoryKind(this.label);
  final String label;
}

class VendorHistoryView extends StatefulWidget {
  const VendorHistoryView({super.key, required this.model});
  final WorkspaceController model;

  @override
  State<VendorHistoryView> createState() => _VendorHistoryViewState();
}

class _VendorHistoryViewState extends State<VendorHistoryView> {
  final _query = TextEditingController();
  _HistoryKind _kind = _HistoryKind.submitted;
  String _search = '';
  int? _year;
  int? _month;
  (String, int, int)? _selected;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final ok = await widget.model.loadAllVendorHistory();
    if (mounted) {
      setState(() {
        _loading = false;
        _failed = !ok;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final plans = widget.model.workspace.archives.map(RfpWorkspacePlan.new);
    bool matchesSearch(RfpWorkspacePlan plan) =>
        '${plan.archive.title} ${plan.agency}'.toLowerCase().contains(_search);
    final rows = [
      for (final plan in plans)
        if (plan.disposition == RfpDisposition.active)
          for (final version in plan.versions)
            if (version.at case final at?)
              (plan, version, at.toUtc().add(const Duration(hours: 9))),
    ]..sort((first, second) => second.$3.compareTo(first.$3));
    final years = <int>{};
    final visibleBids = <String>{};
    final folders = <int, Map<int, Map<String, RfpWorkspacePlan>>>{};
    for (final (plan, _, time) in rows) {
      years.add(time.year);
      if ((_year == null || _year == time.year) &&
          (_month == null || _month == time.month) &&
          matchesSearch(plan) &&
          visibleBids.add(plan.archive.id)) {
        folders
            .putIfAbsent(time.year, () => {})
            .putIfAbsent(time.month, () => {})
            .putIfAbsent(plan.archive.id, () => plan);
      }
    }
    final showDates = _kind == _HistoryKind.submitted;
    final noFilters =
        _query.text.isEmpty &&
        (!showDates || (_year == null && _month == null));
    final periodLabel = [
      if (_year != null) '$_year년',
      if (_month != null) '$_month월',
    ].join(' ');

    final filters = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, size) {
              final search = TextField(
                controller: _query,
                onChanged: (value) =>
                    setState(() => _search = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  labelText: '공고명·발주처 검색',
                  prefixIcon: Icon(Icons.search),
                ),
              );
              final reset = TextButton(
                onPressed: noFilters
                    ? null
                    : () {
                        _query.clear();
                        setState(() {
                          _search = '';
                          if (showDates) {
                            _year = null;
                            _month = null;
                          }
                        });
                      },
                child: const Text('초기화'),
              );
              final dates = Row(
                children: [
                  Expanded(
                    child: rfpSelect<int?>(
                      '제출 연도',
                      _year,
                      [
                        null,
                        ...years,
                        if (_year != null && !years.contains(_year)) _year,
                      ],
                      (year) => year == null ? '전체 연도' : '$year년',
                      (value) => setState(() => _year = value),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: rfpSelect<int?>(
                      '제출 월',
                      _month,
                      [null, for (var month = 1; month <= 12; month++) month],
                      (month) => month == null ? '전체 월' : '$month월',
                      (value) => setState(() => _month = value),
                    ),
                  ),
                ],
              );
              final inline = showDates && size.maxWidth >= 660;
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(flex: 5, child: search),
                      const SizedBox(width: 12),
                      if (inline) ...[
                        Expanded(flex: 4, child: dates),
                        const SizedBox(width: 12),
                      ],
                      reset,
                    ],
                  ),
                  if (showDates && !inline) ...[
                    const SizedBox(height: 10),
                    dates,
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final kind in _HistoryKind.values)
                ChoiceChip(
                  label: Text(kind.label),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
        ],
      ),
    );
    return PageSurface(
      children: [
        const VendorWorkspaceHeading(
          '입찰 이력',
          '실제 제출일을 기준으로 최종 제출본과 접수 자료를 찾으세요.',
        ),
        if (!showDates || _loading || _failed) ...[
          filters,
          const SizedBox(height: 16),
        ],
        if (_loading)
          const Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('입찰 이력을 불러오는 중입니다.'),
                SizedBox(height: 12),
                LinearProgressIndicator(semanticsLabel: '입찰 이력 불러오는 중'),
              ],
            ),
          )
        else if (_failed)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('입찰 이력을 불러오지 못했습니다.'),
                TextButton(
                  onPressed: _load,
                  child: const Text('전체 이력 다시 불러오기'),
                ),
              ],
            ),
          )
        else if (showDates)
          _submitted(folders, periodLabel, filters)
        else
          ..._closed(plans.where(matchesSearch)),
      ],
    );
  }

  Widget _submitted(
    Map<int, Map<int, Map<String, RfpWorkspacePlan>>> folders,
    String period,
    Widget filters,
  ) => LayoutBuilder(
    builder: (context, box) {
      final wide = vendorWorkspaceWide(context, box.maxWidth);
      final newestYear = folders.entries.firstOrNull;
      final newestMonth = newestYear?.value.entries.firstOrNull;
      final fallback = newestYear == null || newestMonth == null
          ? null
          : (newestMonth.value.keys.first, newestYear.key, newestMonth.key);
      final previous = _selected;
      final selected =
          previous != null &&
              folders[previous.$2]?[previous.$3]?.containsKey(previous.$1) ==
                  true
          ? previous
          : fallback;
      const empty = Panel(child: Text('선택한 조건에 해당하는 제출본이 없습니다.'));
      final tree = <Widget>[
        Text(
          '제출 연월',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontFamily: 'Pretendard', fontWeight: FontWeight.w700),
        ),
        if (period.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '$period 제출본',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 8),
        for (final year in folders.entries)
          ExpansionTile(
            key: PageStorageKey((
              'history-folder-year',
              year.key,
              _year != null,
              _month != null,
            )),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(left: 12),
            initiallyExpanded: true,
            shape: const Border(),
            collapsedShape: const Border(),
            leading: const Icon(Icons.folder_outlined, size: 20),
            title: Text(
              '${year.key}년',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            children: [
              for (final month in year.value.entries)
                ExpansionTile(
                  key: PageStorageKey((
                    'history-folder-month',
                    year.key,
                    month.key,
                    _year != null,
                    _month != null,
                  )),
                  tilePadding: EdgeInsets.zero,
                  initiallyExpanded: true,
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: const Icon(Icons.folder_open_outlined, size: 18),
                  title: Text('${month.key}월'),
                  children: [
                    for (final entry in month.value.entries)
                      ListTile(
                        key: ValueKey((year.key, month.key, entry.key)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        selectedTileColor: const Color(0xFFEAF2FF),
                        selected:
                            wide &&
                            selected == (entry.key, year.key, month.key),
                        title: Text(
                          entry.value.archive.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Pretendard',
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          entry.value.agency,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right, size: 18),
                        onTap: () {
                          if (wide) {
                            setState(
                              () =>
                                  _selected = (entry.key, year.key, month.key),
                            );
                          } else {
                            context.push<void>(
                              vendorArchivePath(
                                entry.key,
                                history: true,
                                submittedRecord: true,
                              ),
                              extra: true,
                            );
                          }
                        },
                      ),
                  ],
                ),
            ],
          ),
      ];
      if (!wide) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            filters,
            const SizedBox(height: 12),
            if (folders.isEmpty)
              empty
            else
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: tree,
                ),
              ),
          ],
        );
      }
      return SizedBox(
        height: vendorWorkspacePaneHeight(context),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 34,
              child: Material(
                color: workspaceSlate,
                child: ListView(
                  key: const PageStorageKey('vendor-history-tree-scroll'),
                  primary: false,
                  padding: const EdgeInsets.all(16),
                  children: [filters, const SizedBox(height: 18), ...tree],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 66,
              child: selected == null
                  ? Align(alignment: Alignment.topCenter, child: empty)
                  : VendorHistoryRecordView(
                      key: ValueKey(selected.$1),
                      model: widget.model,
                      id: selected.$1,
                      embedded: true,
                    ),
            ),
          ],
        ),
      );
    },
  );

  List<Widget> _closed(Iterable<RfpWorkspacePlan> plans) {
    final rows = plans.where(
      (plan) =>
          plan.disposition ==
          (_kind == _HistoryKind.withdrawn
              ? RfpDisposition.withdrawn
              : RfpDisposition.notSubmitted),
    );
    return [
      if (rows.isEmpty) const Panel(child: Text('조건에 해당하는 입찰이 없습니다.')),
      for (final plan in rows) ...[
        Panel(
          child: Builder(
            builder: (context) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(plan.archive.title),
              subtitle: Text(plan.agency),
              trailing: StatusLabel(plan.disposition.label),
              onTap: () => context.push<void>(
                vendorArchivePath(plan.archive.id, history: true),
                extra: true,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    ];
  }
}
