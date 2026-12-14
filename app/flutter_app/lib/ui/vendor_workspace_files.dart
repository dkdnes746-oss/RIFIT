import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart';
import '../data/models.dart';
import '../data/vendor_bids.dart';
import '../data/vendor_workspace.dart';
import 'app.dart' show PageHeading, PageSurface, Panel;
import 'buyer_rfp_browser.dart';
import 'buyer_rfp_document.dart';
import 'workspace_controller.dart';
import 'workspace_design.dart';
import 'vendor_bids_view.dart' show vendorBidsPath;

Future<List<PlatformFile>> pickVendorFiles() =>
    FilePicker.pickFiles(type: FileType.any);

String vendorArchivePath(
  String id, {
  bool history = false,
  bool submittedRecord = false,
}) => Uri(
  path: '/archive/${Uri.encodeComponent(id)}',
  queryParameters: history
      ? {'from': 'history', if (submittedRecord) 'record': '1'}
      : null,
).toString();

Future<Uint8List> _readPlatform(PlatformFile file) async =>
    await file.readAsBytes();

class VendorPendingDocument {
  VendorPendingDocument(this.file);
  final PlatformFile file;
  final issueId = newRfpId();
  String? message;
  ArchiveFile? saved;
}

Future<void> storeVendorFile(
  WorkspaceController model,
  String archiveId,
  VendorPendingDocument pending,
  FileKind kind,
) async {
  final file = pending.file;
  final format = RfpFormat.forName(file.name);
  Future<void> flag(String reason) async {
    pending.message = reason;
    if (kind == FileKind.rfp) {
      await model.updateVendorWorkflow(archiveId, 'flagSource', {
        'id': pending.issueId,
        'name': file.name,
        'reason': reason,
      });
    }
  }

  if (format == null) {
    await flag(
      ['hwp', 'hwpx'].contains(file.name.split('.').last.toLowerCase())
          ? '한글 문서 형식을 읽을 수 없습니다. PDF로 변환하거나 항목을 직접 추가하세요.'
          : '지원 형식은 PDF, DOCX, XLSX입니다.',
    );
    return;
  }
  try {
    final size = await file.length();
    if (size != null && (size <= 0 || size > maxRfpFileBytes)) {
      await flag('8MB 이하이며 비어 있지 않은 파일을 선택하세요.');
      return;
    }
    final bytes = await _readPlatform(file);
    await checkRfpFormat(bytes, format);
    String? issue;
    if (kind == FileKind.rfp && format == RfpFormat.pdf) {
      try {
        if (!await rfpPdfHasText(bytes)) {
          issue = '추출 가능한 텍스트를 확인하지 못했습니다. 스캔본 여부와 원문을 직접 확인하세요.';
        }
      } catch (_) {
        issue = 'PDF 텍스트를 읽을 수 없습니다. 암호 또는 파일 손상 여부를 확인하세요.';
      }
    }
    pending.saved = await model.uploadVendorFile(
      archiveId,
      file.name,
      kind,
      bytes,
      readingIssue: issue,
    );
    pending.message = pending.saved == null
        ? (model.error ?? '파일을 저장하지 못했습니다.')
        : issue;
  } catch (_) {
    await flag('파일을 읽을 수 없습니다. 선택한 확장자와 파일 손상 여부를 확인하세요.');
  }
}

Future<void> vendorDocumentPreview(
  BuildContext context,
  WorkspaceController model,
  ArchiveFile file,
) async {
  final format = RfpFormat.forName(file.name);
  if (format == null) return;
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(file.name),
      content: SizedBox(
        width: 650,
        height: MediaQuery.sizeOf(context).height * .60,
        child: SingleChildScrollView(
          child: BuyerRfpDocument(
            file: RfpFile(file.path, file.name, format, 0),
            read: () => model.repository.download(file),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(),
          child: const Text('닫기'),
        ),
      ],
    ),
  );
}

class VendorNewPreparation extends StatefulWidget {
  const VendorNewPreparation({
    super.key,
    required this.model,
    required this.back,
  });
  final WorkspaceController model;
  final String back;

  @override
  State<VendorNewPreparation> createState() => _VendorNewPreparationState();
}

class _VendorNewPreparationState extends State<VendorNewPreparation> {
  final _title = TextEditingController();
  final _agency = TextEditingController();
  final _pending = <VendorPendingDocument>[];
  VendorBidNotice? _linkedBid;
  DateTime? _deadline;
  String? _id;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _agency.dispose();
    super.dispose();
  }

  Future<void> _chooseFavorite() async {
    final bids = widget.model.favoriteVendorNotices;
    final result = await showDialog<VendorBidNotice>(
      context: context,
      builder: (dialog) => SimpleDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('찜한 공고 선택', style: TextStyle(color: workspaceNavy)),
        children: [
          if (bids.isEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text('입찰 공고에서 찜한 공고를 불러올 수 있습니다.'),
            ),
            SimpleDialogOption(
              onPressed: () {
                Navigator.of(dialog).pop();
                context.go(vendorBidsPath);
              },
              child: const Text('입찰 공고로 이동'),
            ),
          ],
          for (final bid in bids)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(bid.title),
              subtitle: Text('${bid.agency} · ${bid.status.label}'),
              enabled: bid.status.active,
              onTap: bid.status.active ? () => Navigator.of(dialog).pop(bid) : null,
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
    if (mounted && result != null) {
      setState(() {
        _linkedBid = result;
        _error = null;
      });
    }
  }

  Future<void> _saveLinkedBid(VendorBidNotice bid) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await widget.model.prepareVendorBid(
        (bid.kind, bid.id),
        fromFavorites: true,
      );
      if (!mounted) return;
      if (id == null) {
        setState(() => _error = widget.model.error ?? '입찰 준비를 만들지 못했습니다.');
        return;
      }
      context.go(vendorArchivePath(id));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _choose() async {
    try {
      final added = await pickVendorFiles();
      final available = (40 - _pending.length).clamp(0, 40);
      if (mounted) {
        setState(() {
          _pending.addAll(added.take(available).map(VendorPendingDocument.new));
          _error = added.length > available
              ? '첨부는 한 입찰에서 최대 40개까지 등록할 수 있습니다.'
              : null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '파일 선택을 열 수 없습니다.');
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (_saving || title.length < 2) {
      setState(() => _error = '공고명을 두 글자 이상 입력하세요.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final model = widget.model;
      final id = _id ?? await model.newArchive(title);
      if (!mounted) return;
      if (id == null) {
        setState(() => _error = model.error);
        return;
      }
      _id = id;
      final ok = await model.updateVendorWorkflow(id, 'settings', {
        'agency': _agency.text.trim(),
        'deadline': _deadline?.toUtc().toIso8601String(),
        'phase': 'initial',
      });
      if (!mounted) return;
      if (!ok) {
        setState(() => _error = model.error);
        return;
      }
      for (final pending in _pending.where((file) => file.saved == null)) {
        await storeVendorFile(model, id, pending, FileKind.rfp);
        if (!mounted) return;
        setState(() {});
      }
      // Keep the upload results visible so unsupported files can be identified.
      if (_pending.every(
        (file) => file.saved != null && file.message == null,
      )) {
        context.go(vendorArchivePath(id));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageSurface(
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _saving ? null : () => context.go(widget.back),
          icon: const Icon(Icons.arrow_back),
          label: const Text('RFP 진행 현황으로'),
        ),
      ),
      const PageHeading(
        '새 입찰 준비',
        '찜한 공고를 불러오거나 직접 입력한 뒤, 입찰 준비를 만들면 RFP 진행 현황에 등록됩니다.',
      ),
      if (widget.model.isDemo && _id == null)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: workspaceSelection,
              foregroundColor: workspaceNavy,
              side: const BorderSide(color: workspaceLine),
            ),
            icon: const Icon(Icons.bookmark_border),
            onPressed: _saving ? null : _chooseFavorite,
            label: Text(_linkedBid == null ? '찜한 공고 불러오기' : '다른 찜한 공고 선택'),
          ),
        ),
      if (widget.model.isDemo && _id == null) const SizedBox(height: 12),
      if (_linkedBid case final bid?)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(bid.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('발주처  ${bid.agency}'),
              Text('제출 마감  ${rfpDate(bid.deadline)}'),
              const SizedBox(height: 16),
              Text('불러온 구비서류', style: Theme.of(context).textTheme.titleMedium),
              if (bid.requiredDocuments.isEmpty)
                const Text('공고에 등록된 제출서류 목록이 없습니다. 준비를 만든 뒤 원문을 확인하고 구비서류를 직접 추가할 수 있습니다.'),
              for (final title in bid.requiredDocuments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(title),
                ),
              if (_error case final message?)
                Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: _saving ? null : () => _saveLinkedBid(bid),
                    child: Text(_saving ? '저장 중' : '입찰 준비 만들기'),
                  ),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            _linkedBid = null;
                            _error = null;
                          }),
                    child: const Text('직접 입력으로 돌아가기'),
                  ),
                ],
              ),
            ],
          ),
        )
      else
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _title,
              maxLength: 120,
              enabled: !_saving && _id == null,
              decoration: const InputDecoration(labelText: '공고명'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _agency,
              maxLength: 130,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: '발주처'),
            ),
            const SizedBox(height: 8),
            RfpDateField(
              label: '다음 제출 기한',
              value: _deadline,
              enabled: !_saving,
              onChanged: (value) => setState(() => _deadline = value),
            ),
            const SizedBox(height: 18),
            Text('공고 원문 및 서식', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 5),
            const Text('PDF·DOCX·XLSX · 파일당 최대 8MB'),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _saving ? null : _choose,
                icon: const Icon(Icons.attach_file),
                label: const Text('파일 여러 개 선택'),
              ),
            ),
            for (final file in _pending)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(file.file.name),
                subtitle: Text(
                  file.message ?? (file.saved == null ? '첨부 대기' : '등록됨'),
                ),
                trailing: file.saved != null
                    ? null
                    : IconButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() => _pending.remove(file)),
                        tooltip: '선택에서 제거',
                        icon: const Icon(Icons.close),
                      ),
              ),
            if (_error case final message?)
              Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(
                    _saving
                        ? '저장 중'
                        : _id == null
                        ? '입찰 준비 만들기'
                        : '다시 저장',
                  ),
                ),
                if (_id case final id?)
                  OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => context.go(vendorArchivePath(id)),
                    child: const Text('업무함 열기'),
                  ),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}

class RfpDateField extends StatelessWidget {
  const RfpDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.submission = false,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final bool enabled;
  final bool submission;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: OutlinedButton.icon(
      icon: const Icon(Icons.calendar_today_outlined, size: 17),
      onPressed: !enabled
          ? null
          : () async {
              final now = DateTime.now().toUtc().add(const Duration(hours: 9));
              final current =
                  value?.toUtc().add(const Duration(hours: 9)) ?? now;
              final last = submission
                  ? DateTime(now.year, now.month, now.day)
                  : DateTime(2120);
              final date = await showDatePicker(
                context: context,
                initialDate: DateTime(current.year, current.month, current.day),
                firstDate: DateTime(2000),
                lastDate: last,
              );
              if (date == null || !context.mounted) return;
              final time = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(
                  hour: current.hour,
                  minute: current.minute,
                ),
                helpText: '한국시간 (KST)',
              );
              if (time != null) {
                onChanged(
                  DateTime.utc(
                    date.year,
                    date.month,
                    date.day,
                    time.hour,
                    time.minute,
                  ).subtract(const Duration(hours: 9)),
                );
              }
            },
      label: Text(
        value == null ? '$label 선택 (KST)' : '$label  ${rfpDate(value)}',
      ),
    ),
  );
}
