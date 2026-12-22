import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart' show RfpFormat;
import '../data/models.dart' show ArchiveFile;
import '../data/vendor_workspace.dart';
import 'app.dart' show PageSurface;
import 'vendor_workspace_files.dart';
import 'vendor_workspace_forms.dart' show rfpSelect;
import 'vendor_workspace_view.dart'
    show
        VendorWorkspaceHeading,
        vendorHistoryPath,
        vendorWorkspacePaneHeight,
        vendorWorkspaceWide;
import 'workspace_controller.dart';
import 'workspace_design.dart';

part 'vendor_workspace_history_record.dart';

const _historyBackground = Color(0xFFF3F5F7);
const _historyBorder = Color(0xFFD6DFE6);
const _historySelected = Color(0xFFE0F7F7);
const _historySelectedBorder = Color(0xFF669C9E);

enum _HistoryKind {
  submitted('제출 기록'),
  notSubmitted('미제출'),
  withdrawn('철회');

  const _HistoryKind(this.label);
  final String label;

  bool includes(RfpWorkspacePlan plan) => switch (this) {
    submitted => plan.disposition == RfpDisposition.active,
    notSubmitted => plan.disposition == RfpDisposition.notSubmitted,
    withdrawn => plan.disposition == RfpDisposition.withdrawn,
  };
}

class _HistoryEntry {
  const _HistoryEntry(this.plan, {this.submission, this.fileDate});
  final RfpWorkspacePlan plan;
  final RfpSubmission? submission;
  final DateTime? fileDate;

  String get id => plan.archive.id;
  DateTime? get at => submission?.at ?? fileDate;
  DateTime? get seoulDate => at?.toUtc().add(const Duration(hours: 9));
  String get dateLabel => submission != null
      ? '기록일 ${rfpDate(at, includeTime: false)}'
      : fileDate != null
      ? '파일 등록일 ${rfpDate(fileDate, includeTime: false)}'
      : '기록일 미확인';
  String get status => plan.disposition != RfpDisposition.active
      ? plan.disposition.label
      : '제출 기록 있음';

  int get fileCount => {
    ..._otherArchivedFiles(plan).map((file) => file.path),
    ...?submission?.files.map((file) => file.path),
    ...?submission?.receipts.map((file) => file.path),
  }.length;
}

Iterable<ArchiveFile> _otherArchivedFiles(RfpWorkspacePlan plan) {
  final versionPaths = {
    for (final entry in plan.versions) ...[
      ...entry.files.map((file) => file.path),
      ...entry.receipts.map((file) => file.path),
    ],
  };
  return plan.archive.files.where((file) => !versionPaths.contains(file.path));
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
  String? _selectedId;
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

  List<_HistoryEntry> _records() {
    final rows = <_HistoryEntry>[];
    for (final archive in widget.model.workspace.archives) {
      final plan = RfpWorkspacePlan(archive);
      if (!_kind.includes(plan)) continue;
      final dated = plan.newestSubmissions.where((entry) => entry.at != null);
      if (dated.isNotEmpty) {
        rows.addAll(
          dated.map((entry) => _HistoryEntry(plan, submission: entry)),
        );
      } else if (_kind != _HistoryKind.submitted) {
        DateTime? latestFile;
        for (final file in archive.files) {
          if (latestFile == null || file.uploadedAt.isAfter(latestFile)) {
            latestFile = file.uploadedAt;
          }
        }
        rows.add(_HistoryEntry(plan, fileDate: latestFile));
      }
    }
    return rows..sort((a, b) {
      final left = a.at;
      final right = b.at;
      if (left == null && right == null) {
        return a.plan.archive.title.compareTo(b.plan.archive.title);
      }
      if (left == null) return 1;
      if (right == null) return -1;
      final order = right.compareTo(left);
      return order != 0
          ? order
          : (b.submission?.version ?? 0).compareTo(a.submission?.version ?? 0);
    });
  }

  bool _matches(_HistoryEntry entry) {
    final date = entry.seoulDate;
    return (_year == null || date?.year == _year) &&
        (_month == null || date?.month == _month) &&
        '${entry.plan.archive.title} ${entry.plan.agency}'
            .toLowerCase()
            .contains(_search);
  }

  void _filter(VoidCallback update) {
    setState(() {
      update();
      if (_selectedId != null &&
          !_records().any(
            (entry) => entry.id == _selectedId && _matches(entry),
          )) {
        _selectedId = null;
      }
    });
  }

  void _openRecord(_HistoryEntry entry, bool wide) {
    if (wide) {
      setState(() => _selectedId = entry.id);
      return;
    }
    FocusScope.of(context).unfocus();
    final route = Uri.parse(
      vendorArchivePath(entry.id, history: true, submittedRecord: true),
    );
    context.push<void>(
      route
          .replace(
            queryParameters: {
              ...route.queryParameters,
              if (entry.submission != null) 'version': entry.submission!.id,
            },
          )
          .toString(),
      extra: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final records = _records();
    final years = {for (final entry in records) ?entry.seoulDate?.year};
    final ids = <String>{};
    final results = [
      for (final entry in records)
        if (_matches(entry) && ids.add(entry.id)) entry,
    ];
    final selected =
        results.where((entry) => entry.id == _selectedId).firstOrNull ??
        results.firstOrNull;
    final period = [
      if (_year != null) '$_year년',
      if (_month != null) '$_month월',
    ].join(' ');

    return ColoredBox(
      color: _historyBackground,
      child: PageSurface(
        children: [
          const VendorWorkspaceHeading('Bid History', '지난 입찰과 보관 서류를 찾아보세요.'),
          _filters(years),
          const SizedBox(height: 16),
          if (_loading)
            const _HistorySurface(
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
            _HistorySurface(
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
          else if (results.isEmpty)
            _HistorySurface(
              child: Text(
                _kind == _HistoryKind.submitted
                    ? '선택한 조건에 해당하는 제출본이 없습니다.'
                    : '조건에 해당하는 입찰이 없습니다.',
              ),
            )
          else
            LayoutBuilder(
              builder: (context, box) {
                final wide = vendorWorkspaceWide(context, box.maxWidth);
                final cards = [
                  for (final entry in results)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _HistoryCard(
                        key: ValueKey('history-${entry.id}'),
                        entry: entry,
                        selected: wide && entry.id == selected?.id,
                        onTap: () => _openRecord(entry, wide),
                      ),
                    ),
                ];
                final listHeading = Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        '입찰 기록',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${results.length}건',
                        style: const TextStyle(color: workspaceMuted),
                      ),
                      if (period.isNotEmpty)
                        Text(
                          _kind == _HistoryKind.submitted
                              ? '$period 제출본'
                              : period,
                        ),
                    ],
                  ),
                );
                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [listHeading, ...cards],
                  );
                }
                return SizedBox(
                  height: vendorWorkspacePaneHeight(context) - 96,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 35,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            listHeading,
                            Expanded(
                              child: ListView(
                                key: const PageStorageKey(
                                  'vendor-history-list',
                                ),
                                primary: false,
                                padding: EdgeInsets.zero,
                                children: cards,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 65,
                        child: VendorHistoryRecordView(
                          key: ValueKey((
                            selected!.id,
                            selected.submission?.id,
                          )),
                          model: widget.model,
                          id: selected.id,
                          initialVersion: selected.submission?.id,
                          embedded: true,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _filters(Set<int> years) => _HistorySurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final search = TextField(
              controller: _query,
              onChanged: (value) =>
                  _filter(() => _search = value.trim().toLowerCase()),
              decoration: const InputDecoration(
                labelText: '입찰명·발주처 검색',
                prefixIcon: Icon(Icons.search),
              ),
            );
            final dates = Row(
              children: [
                Expanded(
                  child: rfpSelect<int?>(
                    '연도',
                    _year,
                    [
                      null,
                      ...years,
                      if (_year != null && !years.contains(_year)) _year,
                    ],
                    (year) => year == null ? '전체 연도' : '$year년',
                    (value) => _filter(() => _year = value),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: rfpSelect<int?>(
                    '월',
                    _month,
                    [null, for (var month = 1; month <= 12; month++) month],
                    (month) => month == null ? '전체 월' : '$month월',
                    (value) => _filter(() => _month = value),
                  ),
                ),
              ],
            );
            final reset = TextButton(
              onPressed: _query.text.isEmpty && _year == null && _month == null
                  ? null
                  : () {
                      _query.clear();
                      _filter(() {
                        _search = '';
                        _year = null;
                        _month = null;
                      });
                    },
              child: const Text('초기화'),
            );
            if (box.maxWidth < 610) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: search),
                      reset,
                    ],
                  ),
                  const SizedBox(height: 8),
                  dates,
                ],
              );
            }
            return Row(
              children: [
                Expanded(flex: 5, child: search),
                const SizedBox(width: 16),
                Expanded(flex: 4, child: dates),
                const SizedBox(width: 8),
                reset,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 5,
          children: [
            for (final kind in _HistoryKind.values)
              ChoiceChip(
                label: Text(kind.label),
                selected: _kind == kind,
                elevation: 0,
                pressElevation: 0,
                onSelected: (_) => _filter(() => _kind = kind),
              ),
          ],
        ),
      ],
    ),
  );
}

class _HistorySurface extends StatelessWidget {
  const _HistorySurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: const RoundedRectangleBorder(
      side: BorderSide(color: _historyBorder),
      borderRadius: BorderRadius.all(Radius.circular(10)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    super.key,
    required this.entry,
    required this.selected,
    required this.onTap,
  });
  final _HistoryEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? _historySelected : Colors.white,
    shape: RoundedRectangleBorder(
      side: BorderSide(
        color: selected ? _historySelectedBorder : _historyBorder,
      ),
      borderRadius: BorderRadius.circular(8),
    ),
    clipBehavior: Clip.antiAlias,
    child: Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 12, 11, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.plan.archive.title,
                      style: const TextStyle(
                        color: workspaceNavy,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.plan.agency,
                      style: const TextStyle(
                        color: workspaceMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 9,
                      runSpacing: 4,
                      children: [
                        Text(entry.dateLabel),
                        Text('서류 ${entry.fileCount}개'),
                        Text(
                          entry.status,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Icon(
                selected ? Icons.check : Icons.chevron_right,
                size: 18,
                color: workspaceMuted,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
