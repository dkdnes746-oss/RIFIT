import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'app.dart';
import 'save_pdf.dart';
import 'workspace_controller.dart';

class ArchiveView extends StatelessWidget {
  const ArchiveView({
    super.key,
    required this.model,
    this.archiveId,
    this.historyOnly = false,
  });
  final WorkspaceController model;
  final String? archiveId;
  final bool historyOnly;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final archive = model.archiveById(archiveId);
      return PageSurface(
        children: [
          if (archiveId != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.go('/archive'),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('보관함 목록'),
              ),
            ),
          PageHeading(
            archive?.title ?? (historyOnly ? '제출 이력' : 'RFP 보관함'),
            archive == null
                ? (historyOnly
                      ? '제출을 기록했거나 제출본을 보관 중인 입찰을 확인하세요.'
                      : '필수 서류를 확인하고 제안서와 견적서의 제출 이력을 남기세요.')
                : '원문 근거를 확인하고 담당자가 준비 상태를 확정합니다.',
          ),
          WorkspaceGate(
            model: model,
            role: CompanyRole.vendor,
            child: archive == null
                ? _ArchiveList(
                    model: model,
                    missingArchive: archiveId != null,
                    historyOnly: historyOnly,
                  )
                : _ArchiveDetail(model: model, archive: archive),
          ),
        ],
      );
    },
  );
}

class _ArchiveList extends StatelessWidget {
  const _ArchiveList({
    required this.model,
    required this.missingArchive,
    required this.historyOnly,
  });
  final WorkspaceController model;
  final bool missingArchive;
  final bool historyOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final archives = historyOnly
        ? model.workspace.archives.where(
            (archive) =>
                archive.submittedAt != null ||
                archive.files.any(
                  (file) =>
                      file.kind == FileKind.proposal ||
                      file.kind == FileKind.quote,
                ),
          )
        : model.workspace.archives;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                historyOnly ? '우리 회사 제출 기록' : '우리 회사 보관함',
                style: theme.textTheme.titleLarge,
              ),
              if (!historyOnly)
                FilledButton.icon(
                  onPressed: model.busy
                      ? null
                      : () async {
                          final title = await textPrompt(
                            context,
                            '새 보관함',
                            '입찰명',
                            maxLength: 120,
                          );
                          if (title == null || !context.mounted) return;
                          final id = await model.newArchive(title);
                          if (id != null && context.mounted) {
                            context.go('/archive/${Uri.encodeComponent(id)}');
                          }
                        },
                  icon: const Icon(Icons.add),
                  label: const Text('새 보관함'),
                ),
            ],
          ),
          if (missingArchive)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('이 회사에서 요청한 보관함을 찾을 수 없습니다.'),
            ),
          const SizedBox(height: 12),
          if (archives.isEmpty) ...[
            Text(
              historyOnly
                  ? '아직 보관된 제출 이력이 없습니다.'
                  : '공고에서 RFP 준비를 시작하거나 새 보관함을 만드세요.',
            ),
            TextButton(
              onPressed: () => context.go(historyOnly ? '/archive' : '/bids'),
              child: Text(historyOnly ? 'RFP 보관함 열기' : '입찰 탐색으로 이동'),
            ),
          ],
          for (final archive in archives) ...[
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_outlined),
              title: Text(archive.title),
              subtitle: Text(
                historyOnly ? _submissionText(archive) : _progressText(archive),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  context.go('/archive/${Uri.encodeComponent(archive.id)}'),
            ),
          ],
        ],
      ),
    );
  }
}

String _progressText(Archive archive) =>
    '${archive.completed} / ${archive.requirements.length} 확인 완료';

String _submissionText(Archive archive) {
  if (archive.submittedAt case final date?) {
    return '제출 기록 · ${_fileDate(date, includeTime: true)}';
  }
  final files = archive.files
      .where(
        (file) => file.kind == FileKind.proposal || file.kind == FileKind.quote,
      )
      .length;
  return '제출본 보관 $files건';
}

class _ArchiveDetail extends StatelessWidget {
  const _ArchiveDetail({required this.model, required this.archive});
  final WorkspaceController model;
  final Archive archive;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context);
    final ordered = [...archive.requirements]
      ..sort((a, b) {
        final status = a.status.index.compareTo(b.status.index);
        return status == 0 ? a.title.compareTo(b.title) : status;
      });
    final latestRfp = archive.files
        .where((file) => file.kind == FileKind.rfp)
        .firstOrNull;
    final progress = archive.requirements.isEmpty
        ? 0.0
        : archive.completed / archive.requirements.length;
    return SplitPane(
      main: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 18,
              runSpacing: 5,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('필수 서류 준비', style: palette.textTheme.titleLarge),
                StatusLabel(_progressText(archive), accent: true),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              borderRadius: BorderRadius.circular(5),
              semanticsLabel: _progressText(archive),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                OutlinedButton.icon(
                  onPressed: model.busy
                      ? null
                      : () async {
                          final title = await textPrompt(
                            context,
                            '요구사항 추가',
                            '필수 제출 서류',
                            maxLength: 120,
                          );
                          if (title == null || !context.mounted) return;
                          await model.setRequirement(
                            archive,
                            Requirement(
                              id: 'manual-${DateTime.now().microsecondsSinceEpoch}',
                              title: title,
                              status: RequirementStatus.missing,
                            ),
                          );
                        },
                  icon: const Icon(Icons.add),
                  label: const Text('요구사항 추가'),
                ),
                if (latestRfp != null)
                  FilledButton.icon(
                    onPressed: model.busy
                        ? null
                        : () => model.analyze(archive, latestRfp),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                    label: Text(model.isDemo ? '예시 AI 분석' : 'Gemini 분석'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (ordered.isEmpty)
              const Text('요구사항을 추가하거나 RFP 원문을 등록한 다음 분석하세요.'),
            for (final item in ordered) ...[
              const Divider(height: 1),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(item.title, style: palette.textTheme.titleMedium),
                subtitle: Text(
                  item.status.label +
                      (item.page == null ? '' : ' · RFP ${item.page}쪽'),
                ),
                initiallyExpanded:
                    item.status != RequirementStatus.complete &&
                    item.quote != null,
                childrenPadding: const EdgeInsets.only(bottom: 10),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.quote != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SelectableText(item.quote!),
                    ),
                  DropdownButton<RequirementStatus>(
                    value: item.status,
                    isExpanded: true,
                    itemHeight: 48,
                    onChanged: model.busy
                        ? null
                        : (value) {
                            if (value != null) {
                              model.setRequirement(
                                archive,
                                item.withStatus(value),
                              );
                            }
                          },
                    items: [
                      for (final status in RequirementStatus.values)
                        DropdownMenuItem(
                          value: status,
                          child: Text(status.label),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      side: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('제출 이력', style: palette.textTheme.titleLarge),
            if (archive.submittedAt case final submitted?)
              Text('제출 기록 · ${_fileDate(submitted, includeTime: true)}')
            else
              TextButton(
                onPressed: model.busy
                    ? null
                    : () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('제출 일시 기록'),
                            content: const Text(
                              '실제 제출을 마친 경우 현재 시각을 회사 기록에 남기세요.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('취소'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('현재 시각 기록'),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true && context.mounted) {
                          await model.recordSubmission(archive);
                        }
                      },
                child: const Text('제출 일시 기록'),
              ),
            const SizedBox(height: 9),
            Text('담당자 · ${archive.assignee ?? '미지정'}'),
            if (model.organization?.isAdmin == true)
              TextButton(
                onPressed: model.busy
                    ? null
                    : () async {
                        final members = await model.listTeam();
                        if (members == null || !context.mounted) return;
                        final selected = await chooseTeamMember(
                          context,
                          '입찰 담당자 지정',
                          members,
                        );
                        if (selected != null && context.mounted) {
                          await model.assign(archive, selected);
                        }
                      },
                child: const Text('담당자 지정'),
              ),
            if (archive.assignments.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('담당자 변경 이력'),
                children: [
                  for (final item in archive.assignments)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        [
                          if (item.previous != null) item.previous!,
                          item.name,
                        ].join(' → '),
                      ),
                      subtitle: Text(_fileDate(item.date)),
                    ),
                ],
              ),
            const SizedBox(height: 7),
            Text(
              'RFP 원문과 제출본을 회사 공간에 보관합니다.',
              style: TextStyle(color: palette.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: model.busy ? null : () => _upload(context),
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('PDF 업로드'),
            ),
            const SizedBox(height: 10),
            if (archive.files.isEmpty) const Text('등록된 파일이 없습니다.'),
            for (final file in archive.files) ...[
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(file.name, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${file.kind.label} · ${_fileDate(file.uploadedAt)}',
                ),
                trailing: IconButton(
                  tooltip: '${file.name} 다운로드',
                  onPressed: model.busy
                      ? null
                      : () async {
                          final bytes = await model.download(file);
                          if (bytes != null) await savePdf(file.name, bytes);
                        },
                  icon: const Icon(Icons.file_download_outlined),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _upload(BuildContext context) async {
    final kind = await showDialog<FileKind>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('업로드할 문서 종류'),
        children: [
          for (final item in FileKind.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, item),
              child: Text(item.label),
            ),
        ],
      ),
    );
    if (kind == null || !context.mounted) return;
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (file == null || !context.mounted) return;
      final length = await file.length();
      if (!context.mounted) return;
      if (length == null || length > 8 * 1024 * 1024) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('8MB 이하의 PDF를 선택하세요.')));
        return;
      }
      final bytes = await file.readAsBytes();
      if (!context.mounted) return;
      await model.upload(archive, file.name, kind, bytes);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('파일을 열 수 없습니다.')));
      }
    }
  }
}

String _fileDate(DateTime date, {bool includeTime = false}) {
  final korea = date.toUtc().add(const Duration(hours: 9));
  final day = [
    korea.year,
    korea.month,
    korea.day,
  ].map((item) => item.toString().padLeft(2, '0')).join('.');
  if (!includeTime) return day;
  final time = [
    korea.hour,
    korea.minute,
  ].map((part) => part.toString().padLeft(2, '0')).join(':');
  return '$day $time KST';
}

Future<String?> textPrompt(
  BuildContext context,
  String title,
  String label, {
  int maxLength = 80,
}) async {
  var input = '';
  return showDialog<String>(
    context: context,
    builder: (context) {
      final key = GlobalKey<FormState>();
      void submit() {
        if (key.currentState?.validate() == true) {
          Navigator.pop(context, input.trim());
        }
      }

      return AlertDialog(
        title: Text(title),
        content: Form(
          key: key,
          child: TextFormField(
            autofocus: true,
            maxLength: maxLength,
            decoration: InputDecoration(labelText: label),
            onChanged: (value) => input = value,
            onFieldSubmitted: (_) => submit(),
            validator: (value) =>
                (value?.trim().length ?? 0) < 2 ? '두 글자 이상 입력하세요.' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(onPressed: submit, child: const Text('저장')),
        ],
      );
    },
  );
}
