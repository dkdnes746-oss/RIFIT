import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart' show RfpFormat;
import '../data/models.dart' show ArchiveFile;
import '../data/vendor_workspace.dart';
import 'app.dart' show PageSurface;
import 'buyer_rfp_browser.dart' show downloadRfpFile;
import 'vendor_workspace_files.dart';
import 'vendor_workspace_forms.dart' show rfpSelect;
import 'vendor_workspace_view.dart' show vendorHistoryPath;
import 'workspace_controller.dart';

part 'vendor_workspace_history_record.dart';

const _historyInk = Color(0xFF202433);
const _historyMuted = Color(0xFF596173);
const _historyBorder = Color(0xFFE5E7EB);
const _historyHeader = Color(0xFFF6F7F9);
const _historyAccent = Color(0xFF6747C7);
const _historySelected = Color(0xFFF0ECFB);
const _unclassified = '미분류';
const _historyColumns = <(String, int)>[
  ('공고명', 27),
  ('발주처', 17),
  ('업무분류', 14),
  ('기록일', 12),
  ('보관 파일 수', 10),
  ('상태', 13),
  ('상세보기', 9),
];
const _historyText = TextStyle(
  color: _historyInk,
  fontSize: 14,
  fontWeight: FontWeight.w500,
  height: 1.35,
);

ThemeData _historyTheme(BuildContext context) {
  final base = Theme.of(context);
  final border = OutlineInputBorder(
    borderSide: const BorderSide(color: _historyBorder),
    borderRadius: BorderRadius.circular(7),
  );
  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(primary: _historyAccent),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _historyAccent, width: 1.5),
      ),
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    ),
  );
}

enum _HistoryStatus {
  recorded('제출 기록 있음', Color(0xFFE9F5EF), Color(0xFF24664B)),
  notSubmitted('미제출', Color(0xFFF9F1E0), Color(0xFF755121)),
  withdrawn('철회', Color(0xFFF2EFF5), Color(0xFF5C4D67));

  const _HistoryStatus(this.label, this.background, this.foreground);
  final String label;
  final Color background;
  final Color foreground;
}

class _HistoryEntry {
  const _HistoryEntry(
    this.plan, {
    required this.fields,
    this.submission,
    this.fileDate,
  });

  final RfpWorkspacePlan plan;
  final List<String> fields;
  final RfpSubmission? submission;
  final DateTime? fileDate;

  String get id => plan.archive.id;
  DateTime? get at => submission?.at ?? fileDate;
  DateTime? get seoulDate => at?.toUtc().add(const Duration(hours: 9));
  String get dateLabel => rfpDate(at, includeTime: false);
  String get fieldLabel => fields.isEmpty ? _unclassified : fields.join(' · ');
  _HistoryStatus get status => switch (plan.disposition) {
    RfpDisposition.active => _HistoryStatus.recorded,
    RfpDisposition.notSubmitted => _HistoryStatus.notSubmitted,
    RfpDisposition.withdrawn => _HistoryStatus.withdrawn,
  };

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

DateTime? _lastFileDate(RfpWorkspacePlan plan) {
  DateTime? date;
  for (final file in plan.archive.files) {
    if (date == null || file.uploadedAt.isAfter(date)) date = file.uploadedAt;
  }
  return date;
}

class VendorHistoryView extends StatefulWidget {
  const VendorHistoryView({super.key, required this.model});
  final WorkspaceController model;

  @override
  State<VendorHistoryView> createState() => _VendorHistoryViewState();
}

class _VendorHistoryViewState extends State<VendorHistoryView> {
  final _query = TextEditingController();
  _HistoryStatus? _status;
  String? _field;
  int? _year;
  int? _month;
  String? _expandedId;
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
    final linkedFields = {
      for (final bid in widget.model.bids) bid.id: bid.field,
    };
    for (final archive in widget.model.workspace.archives) {
      final plan = RfpWorkspacePlan(archive);
      final fields =
          {
                if (plan.data['fields'] case final List values)
                  ...values.whereType<String>(),
                if (plan.data['field'] case final String field) field,
              }
              .map((field) => field.trim())
              .where((field) => field.isNotEmpty)
              .toList();
      final linked = linkedFields[plan.bidId]?.trim();
      if (fields.isEmpty && linked != null && linked.isNotEmpty) {
        fields.add(linked);
      }
      final dated = plan.newestSubmissions.where((entry) => entry.at != null);
      if (dated.isNotEmpty) {
        rows.addAll(
          dated.map(
            (entry) => _HistoryEntry(plan, fields: fields, submission: entry),
          ),
        );
      } else if (plan.disposition != RfpDisposition.active) {
        rows.add(
          _HistoryEntry(plan, fields: fields, fileDate: _lastFileDate(plan)),
        );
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

  bool _matches(_HistoryEntry entry, String search) {
    final date = entry.seoulDate;
    return (_year == null || date?.year == _year) &&
        (_month == null || date?.month == _month) &&
        (_status == null || entry.status == _status) &&
        (_field == null ||
            (_field == _unclassified
                ? entry.fields.isEmpty
                : entry.fields.contains(_field))) &&
        (entry.plan.archive.title.toLowerCase().contains(search) ||
            entry.plan.agency.toLowerCase().contains(search));
  }

  void _filter(VoidCallback update) {
    setState(() {
      update();
      _expandedId = null;
    });
  }

  void _openRecord(_HistoryEntry entry, bool wide) {
    if (wide) {
      setState(() => _expandedId = _expandedId == entry.id ? null : entry.id);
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
    final fields = {
      for (final entry in records) ...entry.fields,
      if (records.any((entry) => entry.fields.isEmpty)) _unclassified,
    };
    final seen = <String>{};
    final search = _query.text.trim().toLowerCase();
    final results = [
      for (final entry in records)
        if (_matches(entry, search) && seen.add(entry.id)) entry,
    ];
    return Theme(
      data: _historyTheme(context),
      child: ColoredBox(
        color: Colors.white,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final inset = MediaQuery.sizeOf(context).width < 500 ? 16.0 : 24.0;
            final wide = constraints.maxWidth - inset * 2 >= 876;
            return CustomScrollView(
              key: const PageStorageKey('vendor-history-list'),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 28, inset, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: const Text(
                            'Bid History',
                            style: TextStyle(
                              color: _historyInk,
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          '입찰 이력 및 보관 서류를 한곳에서 관리하세요.',
                          style: TextStyle(
                            color: _historyMuted,
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _filters(years, fields, wide),
                        const SizedBox(height: 20),
                        if (wide && !_loading && !_failed && results.isNotEmpty)
                          const _HistoryTableHeader(),
                      ],
                    ),
                  ),
                ),
                if (_loading || _failed || results.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: inset),
                    sliver: SliverToBoxAdapter(child: _feedback()),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: inset),
                    sliver: SliverList.builder(
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final entry = results[index];
                        final expanded = wide && entry.id == _expandedId;
                        return Column(
                          key: ValueKey('history-${entry.id}'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _HistoryRow(
                              entry: entry,
                              wide: wide,
                              expanded: expanded,
                              onTap: () => _openRecord(entry, wide),
                            ),
                            if (expanded)
                              VendorHistoryRecordView(
                                key: ValueKey((entry.id, entry.submission?.id)),
                                model: widget.model,
                                id: entry.id,
                                initialVersion: entry.submission?.id,
                                embedded: true,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 40)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _feedback() => Container(
    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: _historyBorder)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _loading
              ? '입찰 이력을 불러오는 중입니다.'
              : _failed
              ? '입찰 이력을 불러오지 못했습니다.'
              : '조건에 맞는 입찰 이력이 없습니다.',
          style: _historyText,
        ),
        if (_loading) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(semanticsLabel: '입찰 이력 불러오는 중'),
        ],
        if (_failed)
          TextButton(onPressed: _load, child: const Text('전체 이력 다시 불러오기')),
      ],
    ),
  );

  Widget _filters(Set<int> years, Set<String> fields, bool wide) {
    final search = TextField(
      controller: _query,
      onChanged: (_) => _filter(() {}),
      decoration: const InputDecoration(
        labelText: '공고명 또는 발주처 검색',
        prefixIcon: Icon(Icons.search, size: 20),
      ),
    );
    final year = _historySelect<int?>(
      '연도',
      _year,
      [null, ...years, if (_year != null && !years.contains(_year)) _year],
      (value) => value == null ? '전체 연도' : '$value년',
      (value) => _filter(() => _year = value),
    );
    final month = _historySelect<int?>(
      '월',
      _month,
      [null, for (var value = 1; value <= 12; value++) value],
      (value) => value == null ? '전체 월' : '$value월',
      (value) => _filter(() => _month = value),
    );
    final field = _historySelect<String?>(
      '업무분류',
      _field,
      [null, ...fields, if (_field != null && !fields.contains(_field)) _field],
      (value) => value ?? '전체 분류',
      (value) => _filter(() => _field = value),
    );
    final status = _historySelect<_HistoryStatus?>(
      '상태',
      _status,
      [null, ..._HistoryStatus.values],
      (value) => value?.label ?? '전체 상태',
      (value) => _filter(() => _status = value),
    );
    final reset = TextButton(
      onPressed:
          _query.text.isEmpty &&
              _year == null &&
              _month == null &&
              _field == null &&
              _status == null
          ? null
          : () {
              _query.clear();
              _filter(() {
                _year = null;
                _month = null;
                _field = null;
                _status = null;
              });
            },
      child: const Text('초기화'),
    );
    const gap = SizedBox(width: 8);
    if (wide) {
      return Row(
        children: [
          Expanded(child: search),
          gap,
          SizedBox(width: 102, child: year),
          gap,
          SizedBox(width: 90, child: month),
          gap,
          SizedBox(width: 124, child: field),
          gap,
          SizedBox(width: 137, child: status),
          gap,
          reset,
        ],
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: search),
            gap,
            reset,
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: year),
            gap,
            Expanded(child: month),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: field),
            gap,
            Expanded(child: status),
          ],
        ),
      ],
    );
  }
}

Widget _historySelect<T>(
  String label,
  T value,
  List<T> values,
  String Function(T) display,
  ValueChanged<T?> onChanged,
) => KeyedSubtree(
  key: ValueKey((label, value)),
  child: rfpSelect<T>(label, value, values, display, onChanged),
);

class _HistoryTableHeader extends StatelessWidget {
  const _HistoryTableHeader();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: _historyHeader,
      border: Border(bottom: BorderSide(color: _historyBorder)),
    ),
    child: SizedBox(
      height: 45,
      child: Row(
        children: [
          for (final (label, width) in _historyColumns)
            Expanded(
              flex: width,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Semantics(
                  header: true,
                  child: Text(
                    label,
                    style: _historyText.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.entry,
    required this.wide,
    required this.expanded,
    required this.onTap,
  });
  final _HistoryEntry entry;
  final bool wide;
  final bool expanded;
  final VoidCallback onTap;

  Widget _cell(String text, {bool title = false}) => Tooltip(
    message: text,
    child: Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: _historyText.copyWith(
        fontWeight: title ? FontWeight.w700 : FontWeight.w500,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final title = entry.plan.archive.title;
    final status = _HistoryStatusBadge(entry.status);
    final action = expanded ? '접기' : '상세보기';
    final icon = wide
        ? (expanded ? Icons.expand_less : Icons.expand_more)
        : Icons.chevron_right;

    final cells = [
      _cell(title, title: true),
      _cell(entry.plan.agency),
      _cell(entry.fieldLabel),
      _cell(entry.dateLabel),
      _cell('${entry.fileCount}개'),
      status,
      Align(
        alignment: Alignment.centerLeft,
        child: IconButton(
          onPressed: onTap,
          tooltip: '$title $action',
          color: _historyAccent,
          icon: Icon(icon, size: 20),
        ),
      ),
    ];
    return Material(
      color: expanded ? _historySelected : Colors.white,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _historyBorder)),
        ),
        child: Semantics(
          selected: wide ? expanded : null,
          expanded: wide ? expanded : null,
          child: InkWell(
            onTap: onTap,
            hoverColor: _historySelected,
            focusColor: _historySelected,
            child: wide
                ? SizedBox(
                    height: 64,
                    child: Row(
                      children: [
                        for (final (index, cell) in cells.indexed)
                          Expanded(
                            flex: _historyColumns[index].$2,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: cell,
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: _historyText.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${entry.plan.agency} · ${entry.fieldLabel}',
                                style: _historyText.copyWith(
                                  color: _historyMuted,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Wrap(
                                spacing: 9,
                                runSpacing: 5,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    entry.dateLabel,
                                    style: _historyText.copyWith(
                                      color: _historyMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    '파일 ${entry.fileCount}개',
                                    style: _historyText.copyWith(
                                      color: _historyMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                  status,
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(icon, color: _historyAccent),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _HistoryStatusBadge extends StatelessWidget {
  const _HistoryStatusBadge(this.status);
  final _HistoryStatus status;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: status.background,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Text(
        status.label,
        style: TextStyle(
          color: status.foreground,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
