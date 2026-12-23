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
  bool _loading = true;
  bool _authorized = false;
  String? _version;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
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
      return Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(
            bottom: BorderSide(color: _historyBorder),
            left: BorderSide(color: _historyAccent, width: 2),
          ),
        ),
        child: content,
      );
    }
    return Theme(
      data: _historyTheme(context),
      child: ColoredBox(
        color: Colors.white,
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
            const SizedBox(height: 10),
            content,
          ],
        ),
      ),
    );
  }

  Widget _record(BuildContext context, RfpWorkspacePlan plan) {
    final versions = plan.newestSubmissions;
    final requested =
        _version ??
        widget.initialVersion ??
        GoRouterState.of(context).uri.queryParameters['version'];
    final selected = requested == null
        ? versions.firstOrNull
        : versions.where((entry) => entry.id == requested).firstOrNull;
    final archived = _otherArchivedFiles(plan).toList(growable: false);
    final recorded = versions.any((entry) => entry.at != null);
    final date = selected?.at ?? _lastFileDate(plan);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded) ...[
          Semantics(
            header: true,
            child: Text(
              plan.archive.title,
              style: _historyText.copyWith(
                fontSize: 23,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(plan.agency, style: _historyText.copyWith(color: _historyMuted)),
          const SizedBox(height: 8),
          if (date != null)
            Text(
              '${selected?.at == null ? '파일 등록일' : '기록일'} ${rfpDate(date)}',
              style: _historyText.copyWith(color: _historyMuted),
            ),
          const SizedBox(height: 12),
        ],
        if (plan.disposition != RfpDisposition.active || !recorded)
          Wrap(
            spacing: 10,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (plan.disposition != RfpDisposition.active)
                _HistoryStatusBadge(
                  plan.disposition == RfpDisposition.withdrawn
                      ? _HistoryStatus.withdrawn
                      : _HistoryStatus.notSubmitted,
                ),
              Text(
                recorded ? '제출 기록 있음' : '제출 기록 없음',
                style: _historyText.copyWith(color: _historyMuted),
              ),
            ],
          ),
        if (requested != null && selected == null) ...[
          const SizedBox(height: 7),
          const Text('선택한 제출본을 찾을 수 없습니다.', style: _historyText),
        ],
        if (selected != null) ...[
          _fileGroup(
            '첨부 서류',
            selected.files,
            detail: selected.versionLabel,
            empty: '이 제출본에 기록된 파일이 없습니다.',
          ),
          if (archived.isNotEmpty) const SizedBox(height: 14),
        ],
        if (archived.isNotEmpty || selected == null)
          _fileGroup('보관 서류', archived, empty: '보관된 서류가 없습니다.'),
        if (versions.isNotEmpty) ...[
          const SizedBox(height: 14),
          _recordExpansion(plan, versions, selected),
        ],
        const Divider(height: 16, color: _historyBorder),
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

  Widget _recordExpansion(
    RfpWorkspacePlan plan,
    List<RfpSubmission> versions,
    RfpSubmission? selected,
  ) => ExpansionTile(
    key: PageStorageKey(('history-support', widget.id, widget.initialVersion)),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 12),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    shape: const Border(top: BorderSide(color: _historyBorder)),
    collapsedShape: const Border(top: BorderSide(color: _historyBorder)),
    title: Text(
      '제출본 및 확인 자료',
      style: _historyText.copyWith(fontWeight: FontWeight.w700),
    ),
    children: [
      if (versions.length > 1 || selected == null) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 290),
            child: _historySelect<String?>(
              '제출본 버전',
              selected?.id,
              [for (final version in versions) version.id],
              (id) => id == versions.first.id
                  ? '${versions.first.versionLabel} · 최종'
                  : versions.firstWhere((entry) => entry.id == id).versionLabel,
              (id) => setState(() => _version = id),
            ),
          ),
        ),
        const SizedBox(height: 11),
      ],
      Text(
        '담당자 기록 · ${plan.submissionCoverage}',
        style: _historyText.copyWith(color: _historyMuted, fontSize: 13),
      ),
      if (selected != null) ...[
        const SizedBox(height: 9),
        Text(_submissionLabel(selected), style: _historyText),
        if (selected.evidence?.isNotEmpty == true)
          Text('제출 확인 자료 · ${selected.evidence}', style: _historyText),
        if (selected.receipts.isNotEmpty) ...[
          const SizedBox(height: 10),
          _fileGroup('접수증 및 제출 증빙', selected.receipts, receipt: true),
        ],
      ],
      ExpansionTile(
        key: const PageStorageKey('history-submission-timeline'),
        tilePadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          '제출 타임라인',
          style: _historyText.copyWith(fontWeight: FontWeight.w600),
        ),
        children: [
          for (final entry in versions) ...[
            const Divider(height: 14, color: _historyBorder),
            Text(
              _submissionLabel(entry),
              style: _historyText.copyWith(fontWeight: FontWeight.w700),
            ),
            if (entry.evidence?.isNotEmpty == true)
              Text('제출 확인 자료 · ${entry.evidence}', style: _historyText),
            if (entry.files.isNotEmpty) _fileGroup('제출 파일', entry.files),
            if (entry.receipts.isNotEmpty)
              _fileGroup('접수증 및 제출 증빙', entry.receipts, receipt: true),
          ],
        ],
      ),
    ],
  );

  String _submissionLabel(RfpSubmission version) => [
    version.versionLabel,
    version.type?.label ?? '제출 유형 미기록',
    version.channel,
    rfpDate(version.at),
  ].join(' · ');

  Widget _fileGroup(
    String title,
    List<ArchiveFile> files, {
    String? detail,
    String? empty,
    bool receipt = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 10,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: _historyText.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (detail != null)
            Text(
              detail,
              style: _historyText.copyWith(color: _historyMuted, fontSize: 13),
            ),
        ],
      ),
      const SizedBox(height: 6),
      if (files.isEmpty && empty != null)
        Text(empty, style: _historyText.copyWith(color: _historyMuted)),
      for (final file in files) ...[
        const Divider(height: 1, color: _historyBorder),
        _HistoryFileRow(
          key: ValueKey(file.path),
          model: widget.model,
          file: file,
          receipt: receipt,
        ),
      ],
    ],
  );
}

class _HistoryFileRow extends StatefulWidget {
  const _HistoryFileRow({
    super.key,
    required this.model,
    required this.file,
    required this.receipt,
  });
  final WorkspaceController model;
  final ArchiveFile file;
  final bool receipt;

  @override
  State<_HistoryFileRow> createState() => _HistoryFileRowState();
}

class _HistoryFileRowState extends State<_HistoryFileRow> {
  bool _downloading = false;

  Future<void> _download() async {
    final file = widget.file;
    setState(() => _downloading = true);
    try {
      final bytes = await widget.model.repository.download(file);
      if (mounted) {
        downloadRfpFile(
          file.name,
          RfpFormat.forName(file.name)?.mime ?? 'application/octet-stream',
          bytes,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('저장된 원본 파일을 가져오지 못했습니다.')));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final name = widget.receipt ? '접수 자료 · ${file.name}' : file.name;
    final supported = RfpFormat.forName(file.name) != null;
    final extension = file.name.split('.').last;
    final format = extension == file.name ? '형식 미확인' : extension.toUpperCase();
    final filename = Text(name, softWrap: true, style: _historyText);
    final metadata = Wrap(
      spacing: 12,
      runSpacing: 3,
      children: [
        Text(format, style: _historyText.copyWith(color: _historyMuted)),
        Text(
          '등록일 ${rfpDate(file.uploadedAt, includeTime: false)}',
          style: _historyText.copyWith(color: _historyMuted),
        ),
      ],
    );
    final actions = Wrap(
      spacing: 5,
      children: [
        if (supported)
          TextButton.icon(
            onPressed: () => vendorDocumentPreview(context, widget.model, file),
            icon: const Icon(Icons.visibility_outlined, size: 17),
            label: const Text('미리보기'),
          )
        else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '미리보기 미지원',
              style: TextStyle(color: _historyMuted, fontSize: 13),
            ),
          ),
        TextButton.icon(
          onPressed: _downloading ? null : _download,
          icon: const Icon(Icons.download_outlined, size: 17),
          label: Text(_downloading ? '다운로드 중' : '다운로드'),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: box.maxWidth < 680
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  filename,
                  const SizedBox(height: 4),
                  metadata,
                  actions,
                ],
              )
            : Row(
                children: [
                  Expanded(flex: 5, child: filename),
                  const SizedBox(width: 10),
                  Expanded(flex: 3, child: metadata),
                  actions,
                ],
              ),
      ),
    );
  }
}
