part of 'vendor_workspace_history.dart';

class VendorHistoryRecordView extends StatefulWidget {
  const VendorHistoryRecordView({
    super.key,
    required this.model,
    required this.id,
    this.embedded = false,
    this.fromList = false,
  });

  final WorkspaceController model;
  final String id;
  final bool embedded;
  final bool fromList;

  @override
  State<VendorHistoryRecordView> createState() =>
      _VendorHistoryRecordViewState();
}

class _VendorHistoryRecordViewState extends State<VendorHistoryRecordView> {
  final _scroll = ScrollController(keepScrollOffset: false);
  bool _loading = true;
  bool _authorized = false;
  bool _timeline = false;
  String? _version;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _authorized = false;
    });
    final allowed = await widget.model.loadVendorArchive(widget.id);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _authorized = allowed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final archive = _authorized ? widget.model.archiveById(widget.id) : null;
    final rs = [
      if (!widget.embedded) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              if (widget.fromList && context.canPop()) {
                context.pop();
              } else {
                context.go(vendorHistoryPath);
              }
            },
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('입찰 이력으로'),
          ),
        ),
        const SizedBox(height: 8),
      ],
      if (_loading)
        const Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('제출 기록을 불러오는 중입니다.'),
              SizedBox(height: 12),
              LinearProgressIndicator(semanticsLabel: '제출 기록 불러오는 중'),
            ],
          ),
        )
      else if (archive == null)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('이 제출 기록을 열람할 수 없거나 불러오지 못했습니다.'),
              TextButton(onPressed: _load, child: const Text('다시 조회')),
            ],
          ),
        )
      else
        _record(RfpWorkspacePlan(archive)),
    ];
    if (!widget.embedded) return PageSurface(children: rs);
    return ListView(
      primary: false,
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(2, 2, 8, 20),
      children: rs,
    );
  }

  Widget _record(RfpWorkspacePlan plan) {
    final versions = plan.newestSubmissions;
    final selected =
        versions.where((entry) => entry.id == _version).firstOrNull ??
        versions.firstOrNull;
    final labels = {for (final entry in versions) entry.id: entry.versionLabel};
    return Material(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    plan.archive.title,
                    style: const TextStyle(
                      fontFamily: 'Pretendard',
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF17365D),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  plan.agency,
                  style: const TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    if (versions.isNotEmpty) const StatusLabel('담당자 기록'),
                    StatusLabel(plan.submissionCoverage),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('최종 제출본'),
                      selected: !_timeline,
                      onSelected: (_) => setState(() => _timeline = false),
                    ),
                    ChoiceChip(
                      label: const Text('제출 타임라인'),
                      selected: _timeline,
                      onSelected: (_) => setState(() => _timeline = true),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (selected == null)
            const Panel(child: Text('보관된 제출 기록이 없습니다.'))
          else if (_timeline)
            for (final (index, entry) in versions.indexed)
              _TimelineEntry(
                first: index == 0,
                last: index == versions.length - 1,
                child: VendorSubmissionVersion(
                  model: widget.model,
                  version: entry,
                  asTimeline: true,
                ),
              )
          else ...[
            if (versions.length > 1) ...[
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: rfpSelect<String>(
                  '제출본 버전',
                  selected.id,
                  labels.keys.toList(),
                  (id) => id == versions.first.id
                      ? '${labels[id]} · 최종'
                      : labels[id]!,
                  (id) => setState(() => _version = id),
                ),
              ),
              const SizedBox(height: 10),
            ],
            VendorSubmissionVersion(model: widget.model, version: selected),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.push<void>(
                vendorArchivePath(plan.archive.id, history: true),
                extra: true,
              ),
              icon: const Icon(Icons.assignment_outlined, size: 18),
              label: const Text('입찰 업무 열기'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    required this.first,
    required this.last,
    required this.child,
  });
  final bool first;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 30, bottom: 4, top: 8),
        child: child,
      ),
      if (!first || !last)
        Positioned(
          left: 17,
          top: first ? 25 : 0,
          bottom: last ? null : 0,
          height: last ? 25 : null,
          width: 2,
          child: const ColoredBox(color: Color(0xFFBECFE6)),
        ),
      Positioned(
        left: 13,
        top: 21,
        width: 10,
        height: 10,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    ],
  );
}
