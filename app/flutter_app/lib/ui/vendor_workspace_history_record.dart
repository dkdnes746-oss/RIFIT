part of 'vendor_workspace_history.dart';

class VendorHistoryRecordView extends StatefulWidget {
  const VendorHistoryRecordView({
    super.key,
    required this.model,
    required this.id,
    this.initialVersion,
    this.embedded = false,
    this.fromList = false,
  });

  final WorkspaceController model;
  final String id;
  final String? initialVersion;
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
    final content = _loading
        ? const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('입찰 기록을 불러오는 중입니다.'),
              SizedBox(height: 12),
              LinearProgressIndicator(semanticsLabel: '입찰 기록 불러오는 중'),
            ],
          )
        : archive == null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('이 입찰 기록을 열람할 수 없거나 불러오지 못했습니다.'),
              TextButton(onPressed: _load, child: const Text('다시 조회')),
            ],
          )
        : _record(context, RfpWorkspacePlan(archive));
    if (widget.embedded) {
      return _HistorySurface(
        padding: EdgeInsets.zero,
        child: ListView(
          primary: false,
          controller: _scroll,
          padding: const EdgeInsets.all(20),
          children: [content],
        ),
      );
    }
    return ColoredBox(
      color: _historyBackground,
      child: PageSurface(
        children: [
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
          _HistorySurface(child: content),
        ],
      ),
    );
  }

  Widget _record(BuildContext context, RfpWorkspacePlan plan) {
    final versions = plan.newestSubmissions;
    final initial =
        widget.initialVersion ??
        GoRouterState.of(context).uri.queryParameters['version'];
    final selected =
        versions
            .where((entry) => entry.id == (_version ?? initial))
            .firstOrNull ??
        versions.firstOrNull;
    final files = _otherArchivedFiles(plan).toList(growable: false);
    final recorded = versions.any((entry) => entry.at != null);
    DateTime? latestFile;
    for (final file in plan.archive.files) {
      if (latestFile == null || file.uploadedAt.isAfter(latestFile)) {
        latestFile = file.uploadedAt;
      }
    }
    final (dateLabel, date) = selected?.at != null
        ? ('기록 일시', selected!.at)
        : latestFile != null
        ? ('파일 등록일', latestFile)
        : ('기록 일시', null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            plan.archive.title,
            style: const TextStyle(
              color: workspaceNavy,
              fontSize: 23,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(plan.agency, style: const TextStyle(color: workspaceMuted)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            Text('$dateLabel ${rfpDate(date)}'),
            if (plan.disposition != RfpDisposition.active)
              Text(plan.disposition.label),
            Text(
              recorded ? '제출 기록 있음' : '제출 기록 없음',
              style: const TextStyle(
                color: workspaceNavy,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        if (recorded) ...[
          const SizedBox(height: 6),
          Text(
            '담당자 기록 · ${plan.submissionCoverage}',
            style: const TextStyle(color: workspaceMuted, fontSize: 13),
          ),
        ],
        if (selected != null) ...[
          const SizedBox(height: 13),
          Wrap(
            spacing: 8,
            runSpacing: 5,
            children: [
              ChoiceChip(
                label: const Text('최종 제출본'),
                selected: !_timeline,
                elevation: 0,
                pressElevation: 0,
                onSelected: (_) => setState(() => _timeline = false),
              ),
              ChoiceChip(
                label: const Text('제출 타임라인'),
                selected: _timeline,
                elevation: 0,
                pressElevation: 0,
                onSelected: (_) => setState(() => _timeline = true),
              ),
            ],
          ),
        ],
        const Divider(height: 28, color: _historyBorder),
        if (selected != null && _timeline)
          for (final (index, entry) in versions.indexed)
            _TimelineEntry(
              first: index == 0,
              last: index == versions.length - 1,
              child: _submission(entry, timeline: true),
            )
        else if (selected != null) ...[
          if (versions.length > 1) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: rfpSelect<String>(
                  '제출본 버전',
                  selected.id,
                  [for (final entry in versions) entry.id],
                  (id) => id == versions.first.id
                      ? '${versions.first.versionLabel} · 최종'
                      : versions
                            .firstWhere((entry) => entry.id == id)
                            .versionLabel,
                  (id) => setState(() => _version = id),
                ),
              ),
            ),
            const SizedBox(height: 13),
          ],
          _submission(selected),
        ],
        if (files.isNotEmpty || selected == null) ...[
          if (selected != null) const SizedBox(height: 15),
          _fileGroup('보관 서류', files, empty: '보관된 서류가 없습니다.'),
        ],
        const SizedBox(height: 10),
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
    );
  }

  Widget _submission(RfpSubmission version, {bool timeline = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        [
          version.versionLabel,
          version.type?.label ?? '제출 유형 미기록',
          version.channel,
        ].join(' · '),
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      if (timeline)
        Text(
          rfpDate(version.at),
          style: const TextStyle(color: workspaceMuted),
        ),
      if (version.evidence?.isNotEmpty == true)
        Text('제출 확인 자료 · ${version.evidence}'),
      const SizedBox(height: 9),
      _fileGroup('실제 제출 파일', version.files, empty: '기존 기록에 최종 제출 파일 정보가 없습니다.'),
      if (version.receipts.isNotEmpty) ...[
        const SizedBox(height: 12),
        _fileGroup('접수증 및 제출 증빙', version.receipts, receipt: true),
      ],
    ],
  );

  Widget _fileGroup(
    String title,
    List<ArchiveFile> files, {
    String? empty,
    bool receipt = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(height: 5),
      if (files.isEmpty && empty != null)
        Text(empty, style: const TextStyle(color: workspaceMuted)),
      for (final file in files) ...[
        const Divider(height: 1, color: _historyBorder),
        _HistoryFileRow(model: widget.model, file: file, receipt: receipt),
      ],
    ],
  );
}

class _HistoryFileRow extends StatelessWidget {
  const _HistoryFileRow({
    required this.model,
    required this.file,
    required this.receipt,
  });
  final WorkspaceController model;
  final ArchiveFile file;
  final bool receipt;

  @override
  Widget build(BuildContext context) {
    final name = receipt ? '접수 자료 · ${file.name}' : file.name;
    final supported = RfpFormat.forName(file.name) != null;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
      child: Row(
        children: [
          const Icon(
            Icons.description_outlined,
            size: 19,
            color: workspaceMuted,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, softWrap: true),
                if (!supported)
                  const Text(
                    '미리보기 미지원',
                    style: TextStyle(color: workspaceMuted, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (supported) ...[
            const SizedBox(width: 8),
            const Icon(Icons.open_in_new, size: 16, color: workspaceMuted),
          ],
        ],
      ),
    );
    if (!supported) return row;
    return Semantics(
      button: true,
      hint: '문서 보기 및 다운로드',
      child: InkWell(
        onTap: () => vendorDocumentPreview(context, model, file),
        child: row,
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
        padding: const EdgeInsets.only(left: 25, bottom: 12, top: 7),
        child: child,
      ),
      if (!first || !last)
        Positioned(
          left: 8,
          top: first ? 15 : 0,
          bottom: last ? null : 0,
          height: last ? 15 : null,
          width: 1,
          child: const ColoredBox(color: _historyBorder),
        ),
      Positioned(
        left: 5,
        top: 11,
        width: 7,
        height: 7,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: workspaceMuted,
          ),
        ),
      ),
    ],
  );
}
