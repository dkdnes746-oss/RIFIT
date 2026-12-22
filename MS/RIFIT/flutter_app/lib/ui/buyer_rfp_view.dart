import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart';
import '../data/models.dart' show WorkspaceException;
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;
import 'buyer_rfp_browser.dart';
import 'buyer_rfp_document.dart';
import 'buyer_workspace_style.dart';

const buyerRfpListPath = '/work/buyer/rfp';
const buyerRfpRegisterPath = '/rfp/register';
const buyerRfpDetailPath = '/rfp/records/:rfpId';
const buyerRfpDraftPath = '/rfp/records/:rfpId/edit';
const _templateName = '리핏 표준 RFP 양식.docx';
const _navy = Color(0xFF17365D);
const _editorInk = Color(0xFF24252D);
const _editorMuted = Color(0xFF565D6D);
const _editorRule = Color(0xFFDEE1E8);
const _previewCanvas = Color(0xFFEFF1F4);
const _previewToolbar = Color(0xFF343640);
const _paperDecoration = BoxDecoration(
  color: Colors.white,
  border: Border.fromBorderSide(BorderSide(color: _editorRule)),
  borderRadius: BorderRadius.all(Radius.circular(6)),
  boxShadow: [
    BoxShadow(color: Color(0x1424252D), blurRadius: 14, offset: Offset(0, 5)),
  ],
);

String _detailPath(String id) => '/rfp/records/$id';
String _draftPath(String id) => '${_detailPath(id)}/edit';

class BuyerRfpView extends StatefulWidget {
  const BuyerRfpView({
    super.key,
    required this.store,
    required this.editing,
    required this.demo,
    this.recordId,
    this.justSaved = false,
    this.highlightedRecordId,
  });
  final BuyerRfpStore? store;
  final bool editing;
  final bool demo;
  final String? recordId;
  final bool justSaved;
  final String? highlightedRecordId;

  @override
  State<BuyerRfpView> createState() => _BuyerRfpViewState();
}

class _Attachment {
  const _Attachment({
    required this.name,
    this.file,
    this.read,
    this.saved = false,
    this.error,
  });
  final String name;
  final RfpFile? file;
  final Future<Uint8List> Function()? read;
  final bool saved;
  final String? error;
}

class _BuyerRfpViewState extends State<BuyerRfpView> {
  final _title = TextEditingController();
  final _registerFocus = FocusNode(debugLabel: 'RFP 등록 확인');
  final _attachments = <_Attachment>[];
  late final String _id = widget.recordId ?? newRfpId();
  List<BuyerRfpRecord> _records = [];
  BuyerRfpRecord? _record;
  _Attachment? _selected;
  DateTime? _registrationAttempt;
  bool _loading = true;
  bool _busy = false;
  String? _loadError;
  String? _error;
  String? _status;
  BuyerRfpStore get _store => widget.store!;
  bool get _editingRegistered =>
      widget.demo &&
      _record?.registeredAt != null &&
      widget.store is EditableBuyerRfpPreviewStore;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.store == null) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      if (widget.recordId case final id?) {
        final record = await _store.read(id);
        if (!mounted) return;
        if (record == null) {
          _loadError = '이 브라우저에 저장된 RFP를 찾을 수 없습니다.';
          return;
        }
        _record = record;
        _title.text = record.title;
        _attachments
          ..clear()
          ..addAll([
            for (final file in record.files)
              _Attachment(
                name: file.name,
                file: file,
                read: () => _store.readFile(id, file),
                saved: true,
              ),
          ]);
        _selected = _attachments.firstOrNull;
      } else if (!widget.editing) {
        final records = await _store.list();
        if (!mounted) return;
        _records = [
          ...records.where((row) => row.id == widget.highlightedRecordId),
          ...records.where((row) => row.id != widget.highlightedRecordId),
        ];
      }
    } catch (_) {
      if (mounted) _loadError = '저장된 RFP를 불러오지 못했습니다. 다시 시도하세요.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _registerFocus.dispose();
    _title.dispose();
    super.dispose();
  }

  void _fail(String message) => setState(() {
    _error = message;
    _status = null;
  });

  void _notice(String message) => setState(() {
    _error = null;
    _status = message;
  });

  Future<void> _pick({_Attachment? replace}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final files = replace == null
          ? await FilePicker.pickFiles(type: FileType.any)
          : [?await FilePicker.pickFile(type: FileType.any)];
      if (!mounted || files.isEmpty) return;
      final pending = <PendingRfpFile>[];
      for (final file in files) {
        pending.add((file.name, await file.length(), file.readAsBytes));
        if (!mounted) return;
      }
      await _accept(pending, replace: replace);
    } catch (_) {
      if (mounted) _fail('파일을 선택하지 못했습니다. 파일을 다시 선택하세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _drop(List<PendingRfpFile> files) async {
    if (_busy || files.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _accept(files);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<_Attachment> _inspect(PendingRfpFile pending) async {
    final (name, length, read) = pending;
    final format = RfpFormat.forName(name);
    if (format == null) {
      return _Attachment(
        name: name,
        error: 'PDF, Word(.docx), Excel(.xlsx)만 첨부할 수 있습니다.',
      );
    }
    if (length != null && length > maxRfpFileBytes) {
      return _Attachment(name: name, error: '파일당 8MB 한도를 초과했습니다.');
    }
    final Uint8List bytes;
    try {
      bytes = await read();
    } catch (_) {
      return _Attachment(name: name, error: '파일을 읽을 수 없습니다.');
    }
    if (bytes.isEmpty || bytes.length > maxRfpFileBytes) {
      return _Attachment(
        name: name,
        error: bytes.isEmpty ? '빈 파일입니다.' : '파일당 8MB 한도를 초과했습니다.',
      );
    }
    try {
      await checkRfpFormat(bytes, format);
    } catch (_) {
      return _Attachment(name: name, error: '파일 내용이 확장자와 맞지 않거나 손상되었습니다.');
    }
    return _Attachment(
      name: name,
      file: RfpFile(newRfpId(), name, format, bytes.length),
      read: () async => bytes,
    );
  }

  Future<void> _accept(
    List<PendingRfpFile> files, {
    _Attachment? replace,
  }) async {
    final inspected = <_Attachment>[];
    for (final pending in files) {
      inspected.add(await _inspect(pending));
      if (!mounted) return;
    }
    if (replace != null &&
        replace.error == null &&
        inspected.single.error != null) {
      _fail('교체하지 못했습니다. ${inspected.single.error}');
      return;
    }
    setState(() {
      _error = null;
      _status = null;
      if (replace == null) {
        _attachments.addAll(inspected);
        _selected ??= inspected.where((item) => item.file != null).firstOrNull;
      } else {
        final replacement = inspected.single;
        final index = _attachments.indexOf(replace);
        if (index >= 0) _attachments[index] = replacement;
        if (replace == _selected || _selected == null) {
          _selected = _attachments
              .where((item) => item.file != null)
              .firstOrNull;
          if (replacement.file != null) _selected = replacement;
        }
      }
    });
  }

  void _remove(_Attachment item) {
    setState(() {
      _attachments.remove(item);
      _error = null;
      _status = null;
      if (item == _selected) {
        _selected = _attachments.where((item) => item.file != null).firstOrNull;
      }
    });
  }

  Future<Uint8List> _asset(String name) async {
    final data = await rootBundle.load('assets/rfp/$name');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  Future<void> _template() async {
    try {
      final bytes = await _asset('refit-standard-rfp.docx');
      if (mounted) downloadRfpFile(_templateName, RfpFormat.docx.mime, bytes);
    } catch (_) {
      if (mounted) _fail('Word 양식을 다운로드하지 못했습니다. 다시 시도하세요.');
    }
  }

  Future<void> _examples() async {
    if (_busy) return;
    await _drop([
      ('물류 운영 제안요청서 (예시).pdf', null, () => _asset('review-example.pdf')),
      ('물류센터 운영 지원 제안요청서 (예시).docx', null, () => _asset('review-example.docx')),
      ('가격 산출내역 (예시).xlsx', null, () => _asset('review-example.xlsx')),
    ]);
    if (mounted && _title.text.trim().isEmpty) _title.text = '물류센터 운영 지원 (예시)';
  }

  Future<void> _save({required bool register}) async {
    if (_busy) return;
    final title = _title.text.trim();
    final valid = _attachments.where((item) => item.file != null).toList();
    if (register && title.isEmpty) {
      _fail('RFP 제목을 입력하세요.');
      return;
    }
    if (register && valid.isEmpty) {
      _fail('정상적으로 읽은 첨부를 최소 1개 추가하세요.');
      return;
    }
    if (register && valid.length != _attachments.length) {
      _fail('첨부에 실패한 파일을 교체하거나 삭제한 뒤 등록하세요.');
      return;
    }
    if (valid.length > maxRfpFiles) {
      _fail('RFP 한 건에 파일을 최대 40개까지 첨부할 수 있습니다.');
      return;
    }
    if (title.isEmpty && valid.isEmpty) {
      _fail('제목을 입력하거나 첨부를 추가한 뒤 임시저장하세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    String? reading;
    var cancelled = false;
    try {
      if (register && !_editingRegistered) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: Text(
              widget.demo ? '체험용 RFP를 비공개로 등록할까요?' : 'RFP를 비공개로 등록할까요?',
            ),
            content: Text(
              widget.demo
                  ? '$title\n첨부 ${valid.length}개를 이 브라우저에 저장합니다.'
                  : '$title\n첨부 ${valid.length}개를 내 회사 공간에 저장합니다.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('계속 편집'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('비공개로 등록'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (confirmed != true) {
          cancelled = true;
          return;
        }
        _registrationAttempt ??= DateTime.now();
      }
      final bytes = <Uint8List?>[];
      for (final item in valid) {
        reading = item.name;
        bytes.add(item.saved ? null : await item.read!());
        if (!mounted) return;
      }
      reading = null;
      final record = BuyerRfpRecord(
        id: _id,
        title: title,
        updatedAt: DateTime.now(),
        registeredAt:
            _record?.registeredAt ?? (register ? _registrationAttempt : null),
        version: _record?.version,
        files: [for (final item in valid) item.file!],
      );
      final editingRegistered = _editingRegistered;
      final savedRecord = editingRegistered
          ? await (_store as EditableBuyerRfpPreviewStore).saveRegistered(
              record,
              bytes,
              _record!.updatedAt,
            )
          : await _store.save(record, bytes);
      if (!mounted) return;
      if (register) {
        context.go(
          editingRegistered
              ? '${_detailPath(_id)}?saved=1'
              : Uri(
                  path: buyerRfpListPath,
                  queryParameters: {'registered': _id},
                ).toString(),
        );
      } else {
        setState(() {
          _record = savedRecord;
          for (final (index, item) in _attachments.indexed) {
            if (item.file == null) continue;
            final saved = _Attachment(
              name: item.name,
              file: item.file,
              read: item.read,
              saved: true,
            );
            if (_selected == item) _selected = saved;
            _attachments[index] = saved;
          }
        });
        _notice(
          valid.length == _attachments.length
              ? '임시저장했습니다. 내 RFP 목록에서 이어서 작성할 수 있습니다.'
              : '정상 파일만 임시저장했습니다. 실패한 파일은 교체하거나 삭제하세요.',
        );
      }
    } on WorkspaceException catch (error) {
      if (mounted) _fail('${error.message} 제목과 첨부는 유지했습니다.');
    } catch (_) {
      if (mounted) {
        _fail(
          reading == null
              ? '저장하지 못했습니다. 제목과 첨부를 유지했습니다. 잠시 후 다시 시도하세요.'
              : '「$reading」 파일을 가져오지 못해 저장하지 않았습니다. 파일을 교체하거나 다시 시도하세요.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (cancelled) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && ModalRoute.of(context)?.isCurrent == true) {
              _registerFocus.requestFocus();
            }
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: 'Pretendard',
          fontFamilyFallback: const ['NotoSansKR'],
        ),
      ),
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    final isList = !widget.editing && widget.recordId == null;
    final editing =
        widget.editing && (_record?.registeredAt == null || _editingRegistered);
    final record = _record;
    final title = isList
        ? '내 RFP·발주 관리'
        : editing
        ? (_editingRegistered ? 'RFP 수정' : 'RFP 등록')
        : '등록본 다시 열기';
    return PageSurface(
      scrollId: isList && _loading ? 'buyer-rfp-list-loading' : null,
      children: [
        if (!isList)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : () => context.go(buyerRfpListPath),
              icon: const Icon(Icons.arrow_back, size: 17),
              label: const Text('내 RFP·발주 관리'),
            ),
          ),
        if (editing) ...[
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                color: _editorInk,
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '제안요청서를 첨부하고 내용을 확인하세요.',
            style: TextStyle(color: _editorMuted, fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 14),
        ] else
          PageHeading(
            title,
            isList ? '비공개 RFP와 작성 중인 문서를 확인하세요.' : '저장된 RFP와 첨부 원본을 확인하세요.',
          ),
        if (widget.store == null)
          const Panel(child: Text('체험용 미리보기에서 RFP 등록을 이용할 수 있습니다.'))
        else ...[
          if (widget.demo) ...[
            Text(
              '체험용 · 이 브라우저에만 저장됩니다.',
              style: TextStyle(
                color: editing ? _editorMuted : _navy,
                fontSize: editing ? 12 : null,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_loading)
            const Center(
              child: CircularProgressIndicator(semanticsLabel: 'RFP 불러오는 중'),
            )
          else if (_loadError case final error?)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(error),
                  TextButton(onPressed: _load, child: const Text('다시 불러오기')),
                ],
              ),
            )
          else if (isList)
            _list(context)
          else if (editing) ...[
            _editor(context),
          ] else if (record != null) ...[
            _receipt(context, record),
            const SizedBox(height: 16),
            _columns(_filePanel(context, editing: false), _preview()),
          ],
        ],
      ],
    );
  }

  Widget _list(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            _heading(context, '내 RFP 목록'),
            FilledButton.icon(
              onPressed: () => context.go(buyerRfpRegisterPath),
              icon: const Icon(Icons.add),
              label: const Text('RFP 등록'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_records.isEmpty)
          const Text('저장한 RFP가 없습니다. RFP 등록에서 문서를 첨부해 보세요.'),
        for (final record in _records) ...[
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            selected: record.id == widget.highlightedRecordId,
            leading: record.id == widget.highlightedRecordId
                ? const Icon(Icons.check_circle_outline)
                : null,
            title: Text(record.title.isEmpty ? '제목 없는 임시저장' : record.title),
            subtitle: Text(
              '${record.registeredAt == null ? '임시저장' : '비공개 등록본'} · 첨부 ${record.files.length}개\n'
              '${_rfpDate(record.registeredAt ?? record.updatedAt)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(
              record.registeredAt == null
                  ? _draftPath(record.id)
                  : _detailPath(record.id),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _editor(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LayoutBuilder(
        builder: (context, size) {
          final split = size.maxWidth >= 770;
          final attachments = DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFF8F8FB),
              border: Border.all(color: _editorRule),
              borderRadius: const BorderRadius.all(Radius.circular(12)),
            ),
            child: _filePanel(context, editing: true),
          );
          final preview = _registrationPreview();
          return split
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 2, child: attachments),
                    const SizedBox(width: 20),
                    Expanded(flex: 3, child: preview),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [attachments, const SizedBox(height: 16), preview],
                );
        },
      ),
      const SizedBox(height: 18),
      const Divider(height: 1, color: _editorRule),
      const SizedBox(height: 12),
      if (_error ?? _status case final message?) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: TextStyle(
              color: _error != null
                  ? Theme.of(context).colorScheme.error
                  : _navy,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 20,
        runSpacing: 10,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '저장 확인',
                style: TextStyle(
                  color: _editorInk,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 3),
              Text(
                '비공개 등록 · 제출하거나 알림을 보내지 않습니다.',
                style: TextStyle(
                  color: _editorMuted,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!_editingRegistered)
                OutlinedButton(
                  onPressed: _busy ? null : () => _save(register: false),
                  child: const Text('임시저장'),
                ),
              FilledButton.icon(
                focusNode: _registerFocus,
                onPressed: _busy ? null : () => _save(register: true),
                icon: const Icon(Icons.lock_outline, size: 18),
                label: Text(
                  _busy
                      ? '처리 중'
                      : _editingRegistered
                      ? '수정 저장'
                      : '확인 후 등록',
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  Widget _registrationPreview() {
    final format = _selected?.file?.format;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _previewCanvas,
        border: Border.all(color: _editorRule),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: _previewToolbar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                children: [
                  const Icon(
                    Icons.description_outlined,
                    color: Colors.white70,
                    size: 18,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: const Text(
                        '문서 미리보기',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (format != null)
                    Text(
                      format.label,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ),
          _preview(registration: true),
        ],
      ),
    );
  }

  Widget _filePanel(BuildContext context, {required bool editing}) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (editing) ...[
          TextField(
            controller: _title,
            maxLength: 120,
            enabled: !_busy,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
              labelText: 'RFP 제목',
              hintText: '제안요청서 제목을 입력하세요',
              border: OutlineInputBorder(),
              counterText: '',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 15),
          _registrationHeading('파일 첨부'),
        ] else
          _heading(context, '저장된 첨부'),
        const SizedBox(height: 8),
        if (editing) ...[
          const Text(
            'PDF, .docx, .xlsx · 파일당 최대 8MB',
            style: TextStyle(color: _editorMuted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          CustomPaint(
            foregroundPainter: const _UploadOutline(),
            child: Stack(
              children: [
                const SizedBox(
                  height: 76,
                  width: double.infinity,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cloud_upload_outlined, color: _navy),
                      SizedBox(height: 4),
                      Text('파일을 여기에 놓으세요', style: TextStyle(fontSize: 14)),
                    ],
                  ),
                ),
                Positioned.fill(child: rfpDropTarget(_drop)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _pick,
                icon: const Icon(Icons.attach_file, size: 18),
                label: const Text('파일 선택'),
              ),
              if (_attachments.isEmpty && widget.demo)
                TextButton(
                  onPressed: _busy ? null : _examples,
                  child: const Text('예시 파일 첨부'),
                ),
            ],
          ),
        ],
        for (final attachment in _attachments)
          _fileTile(context, attachment, editing: editing),
        if (editing && _attachments.isEmpty) ...[
          const SizedBox(height: 8),
          const Text('첨부한 파일이 여기에 표시됩니다.'),
        ],
        if (editing) ...[
          const Divider(height: 24, color: _editorRule),
          _registrationHeading('RFP가 없다면'),
          const SizedBox(height: 4),
          const Text('Word에서 양식을 작성한 뒤 첨부하세요.'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : _template,
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('리핏 표준 RFP 양식 받기 (.docx)'),
            ),
          ),
        ],
      ],
    );
    return editing
        ? Padding(padding: const EdgeInsets.all(16), child: content)
        : Panel(child: content);
  }

  Widget _registrationHeading(String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: const TextStyle(
        color: _editorInk,
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _fileTile(
    BuildContext context,
    _Attachment item, {
    required bool editing,
  }) {
    final format = item.file?.format ?? RfpFormat.forName(item.name);
    final selected = _selected == item;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: editing
            ? selected
                  ? const Color(0xFFEEEBF7)
                  : Colors.white
            : selected
            ? const Color(0xFFEAF1FF)
            : const Color(0xFFF5F7FA),
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              selected: selected,
              dense: editing,
              enabled: item.file != null && !_busy,
              leading: const Icon(Icons.description_outlined, size: 19),
              title: Text(item.name, softWrap: true),
              subtitle: Text(
                '${format?.label ?? '지원하지 않는 형식'} · '
                '${item.error == null ? (item.saved ? '저장됨' : '첨부 준비') : '첨부 실패'}'
                '${item.error == null ? '' : '\n${item.error}'}',
              ),
              onTap: () => setState(() => _selected = item),
            ),
            if (editing)
              Padding(
                padding: const EdgeInsets.only(left: 10, right: 10),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => _pick(replace: item),
                      child: const Text('교체'),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _remove(item),
                      child: const Text('삭제'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _preview({bool registration = false}) {
    final attachment = _selected;
    if (attachment?.file case final file?) {
      return BuyerRfpDocument(
        key: ValueKey(file.id),
        file: file,
        read: attachment!.read!,
        embedded: true,
        registrationPaper: registration ? _paperDecoration : null,
      );
    }
    if (registration) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: DecoratedBox(
          decoration: _paperDecoration,
          child: const SizedBox(
            height: 245,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 30,
                    color: _editorMuted,
                  ),
                  SizedBox(height: 10),
                  Text(
                    '파일을 첨부하면 문서 내용을 확인할 수 있습니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _editorMuted,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: const Text(
              '문서 미리보기',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _navy,
              ),
            ),
          ),
          const SizedBox(height: 14),
          const SizedBox(
            height: 190,
            child: Center(
              child: Text(
                '파일을 첨부하면 문서 내용을 확인할 수 있습니다.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _receipt(BuildContext context, BuyerRfpRecord record) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StatusLabel(widget.demo ? '비공개 · 체험용' : '비공개', accent: true),
        const SizedBox(height: 8),
        if (widget.justSaved && record.registeredAt != null) ...[
          Text(widget.demo ? '체험용 등록본을 저장했습니다.' : '등록 완료'),
          const SizedBox(height: 5),
        ],
        _heading(context, record.title),
        const SizedBox(height: 8),
        Text('등록번호 ${record.number}'),
        if (record.registeredAt case final date?)
          Text('등록 시각 ${_rfpDate(date)}'),
        Text('첨부 ${record.files.length}개'),
        if (_editingRegistered)
          TextButton.icon(
            onPressed: () => context.go(_draftPath(record.id)),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('RFP 수정'),
          ),
      ],
    ),
  );

  Widget _columns(Widget left, Widget right) => LayoutBuilder(
    builder: (context, size) => size.maxWidth >= 720
        ? Stack(
            children: [
              // The document surface matches the split row without constraining
              // the preview's asynchronously loaded height.
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(child: SizedBox.shrink()),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: BuyerFocusSurface(
                        padding: EdgeInsets.zero,
                        child: SizedBox.expand(),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: 16),
                  Expanded(child: right),
                ],
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: 16),
              BuyerFocusSurface(padding: EdgeInsets.zero, child: right),
            ],
          ),
  );

  Widget _heading(BuildContext context, String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(color: _navy, fontWeight: FontWeight.w700),
    ),
  );
}

class _UploadOutline extends CustomPainter {
  const _UploadOutline();

  @override
  void paint(Canvas canvas, Size size) {
    const dash = 5.0;
    const gap = 4.0;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          const Radius.circular(8),
        ),
      );
    final paint = Paint()
      ..color = const Color(0xFF8F96A7)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (final edge in path.computeMetrics()) {
      for (var start = 0.0; start < edge.length; start += dash + gap) {
        canvas.drawPath(
          edge.extractPath(start, math.min(start + dash, edge.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_UploadOutline oldDelegate) => false;
}

String _rfpDate(DateTime time) {
  final korea = time.toUtc().add(const Duration(hours: 9));
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${korea.year}.${pad(korea.month)}.${pad(korea.day)} '
      '${pad(korea.hour)}:${pad(korea.minute)} KST';
}
