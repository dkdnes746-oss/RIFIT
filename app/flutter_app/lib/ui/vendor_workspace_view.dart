import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/vendor_workspace.dart';
import 'app.dart' show PageSurface, Panel, StatusLabel;
import 'archive_view.dart' show textPrompt;
import 'vendor_workspace_files.dart';
import 'vendor_workspace_forms.dart';
import 'workspace_controller.dart';
import 'workspace_design.dart';
import 'workspace_reading.dart';

part 'vendor_workspace_progress.dart';

const vendorProgressPath = '/work/vendor/inbox';
const vendorHistoryPath = '/work/vendor/history';
const vendorPreparationPath = '/archive/new';
const _navy = Color(0xFF17365D);

class _ListHeading extends StatelessWidget {
  const _ListHeading(this.title, this.count);
  final String title;
  final String count;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
      ),
      StatusLabel(count),
    ],
  );
}

class _SampleNote extends StatelessWidget {
  const _SampleNote(this.title, this.copy);
  final String title;
  final String copy;
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, color: _navy, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 3),
              Text(copy),
            ],
          ),
        ),
      ],
    ),
  );
}

class VendorArchiveWorkspace extends StatefulWidget {
  const VendorArchiveWorkspace({
    super.key,
    required this.model,
    required this.id,
    this.history = false,
    this.embedded = false,
    this.fromList = false,
  });
  final WorkspaceController model;
  final String id;
  final bool history;
  final bool embedded;
  final bool fromList;

  @override
  State<VendorArchiveWorkspace> createState() => _VendorArchiveWorkspaceState();
}

class _VendorArchiveWorkspaceState extends State<VendorArchiveWorkspace> {
  final _attempted = <VendorPendingDocument>[];
  final _detailScroll = ScrollController(keepScrollOffset: false);
  bool _reading = true;
  bool _uploading = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _open();
    });
  }

  Future<void> _open() async {
    setState(() {
      _reading = true;
      _loadFailed = false;
    });
    final model = widget.model;
    final loaded = await model.loadVendorArchive(widget.id);
    if (!mounted) return;
    final archive = model.archiveById(widget.id);
    if (loaded &&
        !model.isDemo &&
        (archive?.workflow['bidId'] != null || widget.id.startsWith('nara-'))) {
      await model.updateVendorWorkflow(widget.id, 'sync');
    }
    if (mounted) {
      setState(() {
        _reading = false;
        _loadFailed = !loaded;
      });
    }
  }

  Future<void> _upload(FileKind kind, {RfpItem? item}) async {
    if (_uploading) return;
    final model = widget.model;
    setState(() => _uploading = true);
    try {
      final selected = await pickVendorFiles();
      for (final file in item == null ? selected : selected.take(1)) {
        if (!mounted) return;
        final pending = VendorPendingDocument(file);
        await storeVendorFile(model, widget.id, pending, kind);
        if (!mounted) return;
        if (item != null && pending.saved != null) {
          await model.updateVendorWorkflow(widget.id, 'attach', {
            'id': item.id,
            'path': pending.saved!.path,
          });
        }
        if (mounted) setState(() => _attempted.add(pending));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('파일 선택을 열 수 없습니다.')));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _item(RfpWorkspacePlan plan, [RfpItem? item]) async {
    final entry = await editRfpItem(context, plan, item);
    if (entry != null && mounted) {
      await widget.model.updateVendorWorkflow(widget.id, 'item', entry);
    }
  }

  Future<void> _record(Archive archive) async {
    final entry = await enterRfpSubmission(context, archive);
    if (entry != null && mounted) {
      await widget.model.updateVendorWorkflow(widget.id, 'submit', entry);
    }
  }

  @override
  void dispose() {
    _detailScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final archive = _loadFailed ? null : model.archiveById(widget.id);
    final plan = archive == null ? null : RfpWorkspacePlan(archive);
    final work = _uploading || _reading || model.busy;
    final back = widget.history ? vendorHistoryPath : vendorProgressPath;
    final children = <Widget>[
      if (!widget.embedded)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              if (widget.fromList && context.canPop()) {
                context.pop();
              } else {
                context.go(back);
              }
            },
            icon: const Icon(Icons.arrow_back),
            label: Text(widget.history ? '입찰 이력으로' : 'RFP 진행 현황으로'),
          ),
        ),
      if (_reading)
        const Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('회사 권한과 입찰 자료를 확인하는 중입니다.'),
              SizedBox(height: 12),
              LinearProgressIndicator(semanticsLabel: '입찰 자료 불러오는 중'),
            ],
          ),
        )
      else if (archive == null || plan == null)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('열람할 수 있는 입찰을 확인하지 못했습니다.'),
              TextButton(onPressed: _open, child: const Text('다시 조회')),
            ],
          ),
        )
      else ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        archive.title,
                        style: const TextStyle(
                          fontFamily: 'Pretendard',
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: _navy,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      plan.agency,
                      style: const TextStyle(fontFamily: 'Pretendard', fontSize: 14),
                    ),
                  ],
                ),
              ),
              if (widget.embedded && !widget.history) ...[
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: work
                      ? null
                      : () => context.push<void>(vendorArchivePath(archive.id), extra: true),
                  icon: const Icon(Icons.open_in_full, size: 16),
                  label: const Text('업무함 열기'),
                ),
              ],
            ],
          ),
        ),
        _Overview(plan: plan),
        if (plan.correction case final correction?) ...[
          const SizedBox(height: 12),
          _SampleNote('공고 변경 · 재확인 필요', correction),
        ],
        const SizedBox(height: 22),
        _ListHeading('구비서류', '${plan.current.length}개'),
        if (plan.current.any((item) => item.details['method'] != null))
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            child: Text(
              plan.current.any((item) =>
                  item.details['method'] != null && item.method == RfpMethod.upload)
                  ? '파일을 올린 뒤 서류 확인에서 체크하고 저장하세요.'
                  : '서류를 준비한 뒤, 서류 확인에서 확인 내용을 저장하세요.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        const SizedBox(height: 1),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: work ? null : () => _item(plan),
              icon: const Icon(Icons.add),
              label: const Text('서류 항목 직접 추가'),
            ),
            OutlinedButton(
              onPressed: work || !plan.canFinalize || plan.confirmed
                  ? null
                  : () => model.updateVendorWorkflow(archive.id, 'finalize'),
              child: const Text('현 단계 요건 확정'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (plan.hasOpenConditions ||
            plan.drafts.isNotEmpty ||
            plan.hasUnreadSources)
          const Text('초안과 조건부 항목을 검토하고 읽지 못한 원문의 확인을 마쳐야 요건을 확정할 수 있습니다.'),
        if (plan.required.any((item) => !item.sourceKnown))
          const Text('필수 항목의 원문 페이지 또는 조항을 입력하세요.'),
        if (plan.drafts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '구비서류 초안',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const Text('원문과 대조해 검토하거나 적용 대상이 아닌 초안을 제외하세요.'),
                for (final item in plan.drafts)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.title),
                    subtitle: Text(item.sourceRef ?? '원문 위치 미확인'),
                    onTap: work ? null : () => _item(plan, item),
                    trailing: TextButton(
                      onPressed: work
                          ? null
                          : () => model.updateVendorWorkflow(
                              archive.id,
                              'dismissDraft',
                              {'id': item.id},
                            ),
                      child: const Text('초안 제외'),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (plan.items.isEmpty)
          const Panel(child: Text('구비서류가 확정되지 않았습니다. 등록한 원문을 확인해 항목을 추가하세요.')),
        for (final phase in [
          plan.phase,
          ...RfpPhase.values.where((phase) => phase != plan.phase),
        ])
          if (plan.items.any((item) => !item.draft && item.phase == phase)) ...[
            if (phase != plan.phase)
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 7),
                child: Text(
                  '${phase.label} · 다른 제출 단계',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            for (final item in _orderedChecklist(plan, phase)) ...[
              _RequirementRow(
                key: ValueKey(item.id),
                item: item,
                archive: archive,
                disabled: work,
                model: model,
                edit: () => _item(plan, item),
                upload: () => _upload(FileKind.other, item: item),
              ),
            ],
          ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: work
                  ? null
                  : () async {
                      final update = await editRfpPlan(context, plan);
                      if (update != null && mounted) {
                        await model.updateVendorWorkflow(
                          archive.id,
                          'settings',
                          update,
                        );
                      }
                    },
              child: const Text('공고 정보·단계 변경'),
            ),
            OutlinedButton(
              onPressed: work
                  ? null
                  : () async {
                      final note = await textPrompt(
                        context,
                        '정정 내용 기록',
                        '원문에서 확인한 변경 조건',
                        maxLength: 360,
                      );
                      if (note != null && mounted) {
                        await model.updateVendorWorkflow(
                          archive.id,
                          'correction',
                          {'note': note},
                        );
                      }
                    },
              child: const Text('정정 내용 기록'),
            ),
            if (!model.isDemo &&
                (plan.bidId != null || archive.id.startsWith('nara-')))
              TextButton(
                onPressed: work
                    ? null
                    : () => model.updateVendorWorkflow(archive.id, 'sync'),
                child: const Text('공고 변경 다시 확인'),
              ),
            OutlinedButton(
              onPressed: work ? null : () => _record(archive),
              child: const Text('제출 기록 남기기'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _ListHeading('원문과 업무 파일', '${archive.files.length}개'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: work ? null : () => _upload(FileKind.rfp),
              icon: const Icon(Icons.attach_file),
              label: const Text('공고문·RFP·첨부서식 등록'),
            ),
            OutlinedButton(
              onPressed: work ? null : () => _upload(FileKind.other),
              child: const Text('최종본·접수증 등 파일 등록'),
            ),
          ],
        ),
        for (final failed in _attempted.where((file) => file.saved == null))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(failed.file.name),
            subtitle: Text(failed.message ?? '등록하지 못했습니다.'),
            trailing: IconButton(
              tooltip: '안내 닫기',
              onPressed: () => setState(() => _attempted.remove(failed)),
              icon: const Icon(Icons.close),
            ),
          ),
        for (final skipped in plan.sourceExceptions)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(skipped['name'] as String),
            subtitle: Text(
              skipped['reviewed'] == true
                  ? '담당자가 원문을 수동 확인했습니다.'
                  : skipped['reason'] as String,
            ),
            trailing: skipped['reviewed'] == true
                ? null
                : TextButton(
                    onPressed: work
                        ? null
                        : () => model.updateVendorWorkflow(
                            archive.id,
                            'reviewException',
                            {'id': skipped['id']},
                          ),
                    child: const Text('수동 확인 기록'),
                  ),
          ),
        if (archive.files.isNotEmpty) ...[
          const SizedBox(height: 8),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final file in archive.files)
                  _WorkspaceFile(
                    file: file,
                    plan: plan,
                    model: model,
                    busy: work,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        _ListHeading('실제 제출 기록', '${plan.versions.length}건'),
        const SizedBox(height: 8),
        if (plan.versions.isEmpty) const Panel(child: Text('실제 제출 기록이 없습니다.')),
        for (final version in plan.versions.reversed) ...[
          VendorSubmissionVersion(model: model, version: version),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 8,
          children: [
            for (final disposition in RfpDisposition.values)
              if (disposition != plan.disposition)
                TextButton(
                  onPressed: work
                      ? null
                      : () => model.updateVendorWorkflow(
                          archive.id,
                          'disposition',
                          {'disposition': disposition.name},
                        ),
                  child: Text(
                    disposition == RfpDisposition.active
                        ? '진행 상태로 복귀'
                        : '${disposition.label}로 분류',
                  ),
                ),
          ],
        ),
      ],
    ];
    if (!widget.embedded) return PageSurface(children: children);
    return ListView(
      primary: false,
      controller: _detailScroll,
      padding: const EdgeInsets.fromLTRB(2, 2, 9, 24),
      children: children,
    );
  }
}

Iterable<RfpItem> _orderedChecklist(
  RfpWorkspacePlan plan,
  RfpPhase phase,
) sync* {
  final items = plan.items
      .where((item) => !item.draft && item.phase == phase)
      .toList();
  int priority(RfpItem item) => switch (item.status) {
    RfpStatus.supplement || RfpStatus.recheck => 0,
    RfpStatus.complete => 2,
    _ => 1,
  };
  for (final rank in [0, 1, 2]) {
    yield* items.where((item) => priority(item) == rank);
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.plan});
  final RfpWorkspacePlan plan;
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final showProgress =
        plan.required.isNotEmpty &&
        (plan.confirmed || plan.completed < plan.required.length);
    final progress = showProgress ? plan.completed / plan.required.length : 0.0;
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              WorkspaceStatus(
                plan.phase.label,
                tone: WorkspaceStatusTone.selected,
              ),
              WorkspaceStatus(
                plan.progress,
                tone: plan.ready
                    ? WorkspaceStatusTone.complete
                    : WorkspaceStatusTone.neutral,
              ),
              Text(
                '다음 제출 기한 · ${rfpDate(plan.nextDeadline)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (!plan.confirmed && plan.completed < plan.required.length)
                const WorkspaceStatus(
                  '요건 확인 중',
                  tone: WorkspaceStatusTone.attention,
                ),
              if (plan.ready)
                const WorkspaceStatus(
                  '서류 준비 완료',
                  tone: WorkspaceStatusTone.complete,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (showProgress) ...[
            TweenAnimationBuilder<double>(
              tween: Tween(begin: progress, end: progress),
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                color: plan.ready ? const Color(0xFF268057) : workspaceBlue,
                backgroundColor: const Color(0xFFE0EAE6),
                semanticsLabel: plan.progress,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusLabel(
                plan.versions.isEmpty
                    ? '실제 제출 기록 없음'
                    : '담당자 제출 기록 ${plan.versions.length}건',
              ),
              if (plan.hasProposal || plan.hasPrice)
                Text(plan.submissionCoverage),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            color: plan.ready
                ? const Color(0xFFECF7F0)
                : const Color(0xFFFFF3DB),
            child: Text(
              '다음 할 일 · ${plan.nextAction}',
              style: const TextStyle(
                color: workspaceText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RequirementRow extends StatefulWidget {
  const _RequirementRow({
    super.key,
    required this.item,
    required this.archive,
    required this.disabled,
    required this.model,
    required this.edit,
    required this.upload,
  });
  final RfpItem item;
  final Archive archive;
  final bool disabled;
  final WorkspaceController model;
  final VoidCallback edit;
  final VoidCallback upload;

  @override
  State<_RequirementRow> createState() => _RequirementRowState();
}

class _RequirementRowState extends State<_RequirementRow> {
  var _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final _RequirementRow(:item, :archive, :disabled, :model, :edit, :upload) = widget;
    final source = archive.files
        .where((file) => file.path == item.sourcePath)
        .firstOrNull;
    final file = archive.files
        .where((file) => file.path == item.attachment)
        .firstOrNull;
    final generic = item.details['method'] == null;
    final origin = source?.name ?? '직접 확인';
    final reference =
        item.sourceRef ??
        (item.requirement.page == null
            ? '위치 미확인'
            : '${item.requirement.page}쪽');
    final assignee = item.assignee?.isNotEmpty == true
        ? item.assignee!
        : archive.assignee ?? '미지정';
    final candidate = archive.files
        .where(
          (file) => file.kind != FileKind.rfp && file.path != item.attachment,
        )
        .toList();
    final uploadAvailable = !generic && item.method == RfpMethod.upload;
    final actions = <Widget>[
        if (uploadAvailable)
          OutlinedButton.icon(
            onPressed: disabled ? null : upload,
            icon: const Icon(Icons.upload_file_outlined, size: 18),
            label: Text(file == null ? '파일 올리기' : '파일 교체'),
          ),
        TextButton.icon(
          onPressed: disabled || generic
              ? null
              : () async {
                  final review = await reviewRfpItem(context, item);
                  if (review != null && context.mounted) {
                    await model.updateVendorWorkflow(archive.id, 'review', review);
                  }
                },
          icon: const Icon(Icons.fact_check_outlined, size: 18),
          label: const Text('서류 확인'),
        ),
    ];

    final completed = item.status == RfpStatus.complete;
    final needsAttention =
        item.status == RfpStatus.supplement || item.status == RfpStatus.recheck;
    final text = Theme.of(context).textTheme;
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              completed
                  ? Icons.check_circle_outline
                  : needsAttention
                  ? Icons.error_outline
                  : Icons.radio_button_unchecked,
              size: 19,
              color: completed
                  ? const Color(0xFF268057)
                  : needsAttention
                  ? const Color(0xFF8A4C13)
                  : workspaceMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  item.title,
                  style: text.titleMedium?.copyWith(color: _navy),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            WorkspaceStatus(
              item.status.label,
              tone: completed
                  ? WorkspaceStatusTone.complete
                  : needsAttention
                  ? WorkspaceStatusTone.attention
                  : WorkspaceStatusTone.neutral,
            ),
            StatusLabel(item.obligation.label),
            StatusLabel(item.method.label),
            if (item.obligation == RfpObligation.conditional)
              StatusLabel(item.application.label),
          ],
        ),
      ],
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('제출 단계 · ${item.phase.label}', style: text.bodyMedium),
        const SizedBox(height: 4),
        Text('제출 기한 · ${rfpDate(item.deadline)}', style: text.bodySmall),
        Text('담당자 · $assignee', style: text.bodySmall),
        Text('원문 · $origin · $reference', style: text.bodySmall),
        if (item.method == RfpMethod.upload)
          Text('연결 파일 · ${file?.name ?? '등록 전'}', style: text.bodySmall),
        if (item.evidence case final evidence? when evidence.isNotEmpty)
          Text('확인 근거 · $evidence', style: text.bodySmall),
        if (item.note case final note? when note.isNotEmpty)
          Text(note, style: text.bodySmall),
      ],
    );
    final documentTools = Wrap(
      spacing: 4,
      runSpacing: 2,
      children: [
        TextButton(
          onPressed: disabled ? null : edit,
          child: const Text('서류 정보 수정'),
        ),
        if (source != null)
          TextButton(
            onPressed: disabled
                ? null
                : () => vendorDocumentPreview(context, model, source),
            child: const Text('원문 파일 보기'),
          ),
        if (uploadAvailable && candidate.isNotEmpty)
          TextButton(
            onPressed: disabled
                ? null
                : () async {
                    final selected = await showDialog<ArchiveFile>(
                      context: context,
                      builder: (dialog) => SimpleDialog(
                        title: const Text('업무함 파일 선택'),
                        children: [
                          for (final option in candidate)
                            SimpleDialogOption(
                              onPressed: () => Navigator.pop(dialog, option),
                              child: Text(option.name),
                            ),
                        ],
                      ),
                    );
                    if (selected != null && context.mounted) {
                      await model.updateVendorWorkflow(
                        archive.id,
                        'attach',
                        {'id': item.id, 'path': selected.path},
                      );
                    }
                  },
            child: const Text('기존 파일 연결'),
          ),
        if (file != null)
          TextButton(
            onPressed: disabled
                ? null
                : () => vendorDocumentPreview(context, model, file),
            child: const Text('연결 파일 보기'),
          ),
      ],
    );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: item.title,
      child: Material(
        color: Colors.white,
        shape: const Border(bottom: BorderSide(color: workspaceLine)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 620 &&
                  MediaQuery.textScalerOf(context).scale(16) <= 20;
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: summary),
                        const SizedBox(width: 16),
                        SizedBox(
                          width: 244,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(spacing: 8, runSpacing: 6, children: actions),
                              documentTools,
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(child: details),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        summary,
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ...actions,
                            Semantics(
                              expanded: _showDetails,
                              child: TextButton(
                                onPressed: () => setState(() => _showDetails = !_showDetails),
                                child: Text(_showDetails ? '상세 접기' : '상세'),
                              ),
                            ),
                          ],
                        ),
                        if (_showDetails) ...[
                          const SizedBox(height: 8),
                          details,
                          documentTools,
                        ],
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}

class _WorkspaceFile extends StatelessWidget {
  const _WorkspaceFile({
    required this.file,
    required this.plan,
    required this.model,
    required this.busy,
  });
  final ArchiveFile file;
  final RfpWorkspacePlan plan;
  final WorkspaceController model;
  final bool busy;
  @override
  Widget build(BuildContext context) {
    final source = file.kind == FileKind.rfp;
    final unread = plan.unreviewedSources.any((item) => item.path == file.path);
    final pdf = file.name.toLowerCase().endsWith('.pdf');
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(file.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (file.readingIssue != null)
            Text(unread ? file.readingIssue! : '담당자가 원문을 수동 확인했습니다.')
          else if (source && !pdf)
            const Text('Word·Excel 원문은 미리보기로 직접 확인하고 항목을 추가하세요.'),
          Wrap(
            spacing: 7,
            children: [
              TextButton(
                onPressed: busy
                    ? null
                    : () => vendorDocumentPreview(context, model, file),
                child: const Text('문서 보기·다운로드'),
              ),
              if (source && pdf && file.readingIssue == null && !model.isDemo)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => model.extractVendorDrafts(plan.archive, file),
                  child: const Text('Gemini 구비서류 초안 추출'),
                ),
              if (unread)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => model.updateVendorWorkflow(
                          plan.archive.id,
                          'ackSource',
                          {'path': file.path},
                        ),
                  child: const Text('원문 수동 확인 기록'),
                ),
            ],
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

class VendorSubmissionVersion extends StatelessWidget {
  const VendorSubmissionVersion({
    super.key,
    required this.model,
    required this.version,
    this.asTimeline = false,
  });
  final WorkspaceController model;
  final RfpSubmission version;
  final bool asTimeline;
  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (asTimeline) ...[
          Text(
            rfpDate(version.at),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 3),
          Text(
            version.type?.label ?? '제출 유형 미기록',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            '${version.versionLabel} · ${version.channel} · 담당자 기록',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ] else ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: [
                  StatusLabel(version.versionLabel, accent: true),
                  StatusLabel(version.type?.label ?? '제출 유형 미기록'),
                  const StatusLabel('담당자 기록'),
                ],
              ),
              const SizedBox(height: 7),
              Text('${rfpDate(version.at)} · ${version.channel}'),
            ],
          ),
        ],
        if (version.evidence?.isNotEmpty == true)
          Text('제출 확인 자료 · ${version.evidence}'),
        if (version.files.isEmpty)
          const Text('기존 기록에 최종 제출 파일 정보가 없습니다.')
        else ...[
          const SizedBox(height: 9),
          const Text('실제 제출 파일', style: TextStyle(fontWeight: FontWeight.w700)),
        ],
        for (final file in version.files)
          TextButton(
            onPressed: () => vendorDocumentPreview(context, model, file),
            child: Text(file.name),
          ),
        if (version.receipts.isNotEmpty)
          const Text(
            '접수증 및 제출 증빙',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        for (final file in version.receipts)
          TextButton(
            onPressed: () => vendorDocumentPreview(context, model, file),
            child: Text('접수 자료 · ${file.name}'),
          ),
      ],
    );
    if (asTimeline) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 5, 14, 15),
        child: content,
      );
    }
    return Panel(padding: const EdgeInsets.all(14), child: content);
  }
}
