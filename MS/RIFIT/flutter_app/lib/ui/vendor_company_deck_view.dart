import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart' show newRfpId;
import '../data/company_deck.dart';
import '../data/models.dart' show WorkspaceException;
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;
import 'buyer_rfp_browser.dart' show downloadRfpFile;
import 'workspace_design.dart';

const vendorCompanyDeckLabel = 'AI 회사소개서 만들기';

const _questions = [
  ('companyName', '회사명이 무엇인가요?', 65, true),
  ('services', '어떤 업무를 제공할 수 있나요?', 230, true),
  ('region', '어느 지역에서 운영할 수 있나요?', 90, false),
  ('experience', '대표나 팀은 이전에 어떤 일을 했나요?', 280, false),
  ('operations', '현장을 어떻게 관리할 계획인가요?', 280, false),
  ('contact', '상대 기업은 어디로 문의하면 되나요?', 140, false),
  ('performance', '회사 자체의 수행 실적이 있나요?', 280, false),
];
const _maxFileBytes = 4 * 1024 * 1024;
typedef _SourceItem = ({String name, CompanyDeckSource source});

Future<List<PlatformFile>> _chooseFiles() =>
    FilePicker.pickFiles(type: FileType.any);

class VendorCompanyDeckView extends StatefulWidget {
  const VendorCompanyDeckView({
    super.key,
    required this.store,
    this.initialId,
    this.subscriptionLimitsApplied = true,
    this.pickFiles = _chooseFiles,
    this.downloadFile = downloadRfpFile,
  });

  final CompanyDeckStore? store;
  final String? initialId;
  final bool subscriptionLimitsApplied;
  final Future<List<PlatformFile>> Function() pickFiles;
  final void Function(String, String, Uint8List) downloadFile;

  @override
  State<VendorCompanyDeckView> createState() => _VendorCompanyDeckViewState();
}

class _VendorCompanyDeckViewState extends State<VendorCompanyDeckView> {
  final _form = GlobalKey<FormState>();
  final _editForm = GlobalKey<FormState>();
  final _sourceSection = GlobalKey();
  final _answers = <String, String>{};
  final _sources = <_SourceItem>[];
  CompanyDeckAccess? _access;
  CompanyDeckDocument? _document;
  List<CompanyDeckEntry> _saved = [];
  List<CompanyDeckSlide> _slides = [];
  String? _cursor;
  String? _error;
  String? _notice;
  String? _task;
  ({String id, bool ai})? _attempt;
  bool _dirty = false;
  int _slide = 0;
  int _fieldRevision = 0;
  int? _openSource;

  CompanyDeckStore get _store => widget.store!;
  bool get _busy => _task != null;

  @override
  void initState() {
    super.initState();
    if (widget.store != null) _load();
  }

  Future<void> _load() => _run('이용 권한 확인 중', () async {
    final access = await _store.status();
    if (!mounted) return;
    setState(() => _setAccess(access));
    if (!access.allowed) return;
    await _loadSaved();
    if (widget.initialId case final id?) {
      final document = await _store.open(id);
      if (mounted) setState(() => _accept(document));
    }
  });

  void _setAccess(CompanyDeckAccess access) {
    _access = access;
    if (access.allowed) {
      _answers.putIfAbsent('companyName', () => access.companyName);
    } else {
      _document = null;
      _slides = [];
      _saved = [];
      _sources.clear();
      _openSource = null;
      _answers.clear();
      _attempt = null;
      _dirty = false;
      _cursor = null;
    }
  }

  Future<void> _run(String label, Future<void> Function() action) async {
    if (_busy || !mounted) return;
    setState(() {
      _task = label;
      _error = null;
      _notice = null;
    });
    try {
      await action();
    } on WorkspaceException catch (error) {
      if (mounted) setState(() => _error = error.message);
      if (_access?.allowed == true) {
        try {
          final updated = await _store.status();
          if (mounted) setState(() => _setAccess(updated));
        } catch (_) {
          // Keep the request error visible if access status is temporarily unavailable.
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = '요청을 마치지 못했습니다. 입력을 확인한 뒤 다시 시도하세요.');
      }
    } finally {
      if (mounted) setState(() => _task = null);
    }
  }

  Future<void> _loadSaved({bool more = false}) async {
    final page = await _store.list(cursor: more ? _cursor : null);
    if (!mounted) return;
    setState(() {
      _saved = more ? [..._saved, ...page.documents] : page.documents;
      _cursor = page.next;
    });
  }

  void _accept(CompanyDeckDocument document, {bool keepSlide = false}) {
    _document = document;
    _slides = [...document.slides];
    _fieldRevision++;
    if (!keepSlide) _slide = 0;
    _dirty = false;
    _attempt = null;
  }

  Future<void> _generate({required bool ai}) async {
    if (_form.currentState?.validate() != true) return;
    final pending = _attempt;
    final requestId = pending != null && pending.ai == ai
        ? pending.id
        : newRfpId();
    _attempt = (id: requestId, ai: ai);
    await _run(ai ? 'AI 초안 생성 중' : '회사소개서 초안 저장 중', () async {
      final document = await _store.create(requestId, _answers, ai: ai);
      if (!mounted) return;
      setState(() {
        _accept(document);
        _notice = '회사에 비공개로 초안을 저장했습니다.';
      });
      await _loadSaved();
    });
  }

  Future<void> _pick() => _run('첨부 자료 읽는 중', () async {
    final selected = await widget.pickFiles();
    for (final file in selected) {
      if (!mounted) return;
      CompanyDeckSource result;
      const extensions = {'pdf', 'docx', 'pptx'};
      if (!extensions.contains(file.extension?.toLowerCase())) {
        result = (
          text: null,
          limited: false,
          issue: 'PDF·DOCX·PPTX 형식을 선택해 주세요.',
        );
      } else {
        try {
          result = await _store.readSource(file.name, await _sourceBytes(file));
        } on WorkspaceException catch (error) {
          if (error.message.contains('활성 유료 구독')) rethrow;
          result = (text: null, limited: false, issue: error.message);
        } catch (_) {
          result = (
            text: null,
            limited: false,
            issue: '이 파일을 읽지 못했습니다. 필요한 내용을 질문에 직접 입력하세요.',
          );
        }
      }
      if (mounted) {
        setState(() => _sources.add((name: file.name, source: result)));
      }
    }
  });

  Future<Uint8List> _sourceBytes(PlatformFile file) async {
    const invalid = WorkspaceException('파일이 비어 있거나 4MB를 초과했습니다.');
    if ((file.lengthSync() ?? 1) > _maxFileBytes) throw invalid;
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (buffer.length + chunk.length > _maxFileBytes) throw invalid;
      buffer.add(chunk);
    }
    if (buffer.isEmpty) throw invalid;
    return buffer.takeBytes();
  }

  Future<void> _open(String id) => _run('저장된 문서 여는 중', () async {
    final document = await _store.open(id);
    if (mounted) setState(() => _accept(document));
  });

  Future<void> _save() async {
    final invalid = _slides.indexWhere(
      (slide) => _slideError(slide.body) != null || slide.title.trim().isEmpty,
    );
    if (invalid >= 0) {
      setState(() {
        _slide = invalid;
        _error = '${invalid + 1}장의 제목과 본문을 확인하세요.';
      });
      return;
    }
    if (_editForm.currentState?.validate() != true) return;
    await _run('수정 내용 저장 중', () async {
      final saved = await _store.save(_document!, _slides);
      if (!mounted) return;
      setState(() {
        _accept(saved, keepSlide: true);
        _notice = '수정 내용을 저장했습니다.';
      });
      await _loadSaved();
    });
  }

  Future<void> _download(CompanyDeckFormat format) =>
      _run('${format.label} 파일 만드는 중', () async {
        final file = await _store.download(_document!, format);
        if (mounted) widget.downloadFile(file.name, format.mime, file.bytes);
      });

  @override
  Widget build(BuildContext context) => PageSurface(
    children: [
      const PageHeading(
        vendorCompanyDeckLabel,
        '제공 업무와 운영 계획을 정리해 회사의 첫 소개서를 작성하세요.',
      ),
      if (_task case final task?) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 8),
        Semantics(liveRegion: true, child: Text(task)),
        const SizedBox(height: 16),
      ],
      if (_error case final error?) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (_notice case final notice?) ...[
        Semantics(liveRegion: true, child: Text(notice)),
        const SizedBox(height: 12),
      ],
      if (widget.store == null || _access?.allowed == false)
        if (widget.subscriptionLimitsApplied)
          _subscription(context)
        else
          const Text('이 회사 공간에서 회사소개서에 접근할 수 없습니다.')
      else if (_access?.allowed == true) ...[
        if (_document == null)
          _questionsAndSources(context)
        else
          _editor(context),
        const SizedBox(height: 24),
        _library(context),
      ] else if (!_busy)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: _load,
            child: const Text('이용 권한 다시 확인'),
          ),
        ),
    ],
  );

  Widget _subscription(BuildContext context) => Panel(
    card: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const StatusLabel('공급기업 유료 구독 기능', accent: true),
        const SizedBox(height: 12),
        Text('회사소개서 작성과 비공개 보관', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text(
          '질문에 답하거나 자료를 참고해 초안을 작성하고, PPTX와 PDF로 내려받을 수 있습니다. 활성 유료 구독이 필요합니다.',
        ),
        const SizedBox(height: 8),
        Text(
          widget.store == null
              ? '체험용 미리보기에서는 서버 연결과 구독 확인을 진행하지 않습니다.'
              : '구독을 다시 활성화하면 회사에 저장한 문서를 열 수 있습니다.',
        ),
      ],
    ),
  );

  Widget _questionsAndSources(BuildContext context) {
    final questions = Panel(
      card: true,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('질문에 답하고 시작하기', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
              '회사명과 제공 업무만으로 초안을 시작할 수 있습니다. 고객사명은 빼고 공개 가능한 내용을 적어 주세요.',
            ),
            if (MediaQuery.sizeOf(context).width < 900)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () {
                          if (_sourceSection.currentContext
                              case final section?) {
                            Scrollable.ensureVisible(section);
                          }
                        },
                  icon: const Icon(Icons.arrow_downward, size: 16),
                  label: const Text('자료 파일 올리기로 이동'),
                ),
              ),
            const SizedBox(height: 18),
            for (final (key, prompt, max, required) in _questions) ...[
              TextFormField(
                key: ValueKey('company-deck-$key'),
                initialValue: _answers[key],
                enabled: !_busy,
                maxLength: max,
                minLines: key == 'companyName' || key == 'region' ? 1 : 2,
                maxLines: key == 'companyName' || key == 'region' ? 1 : 4,
                decoration: InputDecoration(
                  labelText: required ? '$prompt (필수)' : prompt,
                  helperText: switch (key) {
                    'services' => '예: 입고 검수, 피킹, 포장',
                    'experience' => '회사 실적과 구분해 적어 주세요.',
                    'performance' => '첫 업무를 준비 중이라면 비워두세요.',
                    _ => null,
                  },
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (required && text.isEmpty) return '초안에 필요한 답변을 입력하세요.';
                  return text.split('\n').length > 9 ? '9줄 이하로 입력하세요.' : null;
                },
                onChanged: (value) {
                  _answers[key] = value;
                  _attempt = null;
                },
              ),
              const SizedBox(height: 9),
            ],
            if (_access?.ai != true) ...[
              const StatusLabel('Vertex AI 미연동'),
              const SizedBox(height: 7),
              const Text('입력한 답변을 양식에 배치해 직접 초안을 만들 수 있습니다.'),
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_access?.ai == true)
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _generate(ai: true),
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('AI 초안 만들기'),
                  ),
                if (_access?.ai == true)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _generate(ai: false),
                    child: const Text('직접 초안 만들기'),
                  )
                else
                  FilledButton(
                    onPressed: _busy ? null : () => _generate(ai: false),
                    child: const Text('직접 초안 만들기'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    final sources = Panel(
      key: _sourceSection,
      card: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('자료 파일 올리기', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('PDF·DOCX·PPTX · 파일당 4MB 이하'),
          const SizedBox(height: 8),
          const Text('읽은 텍스트에서 공개할 내용만 골라 질문 칸에 옮겨 주세요.'),
          const SizedBox(height: 13),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.attach_file),
            label: const Text('자료 선택'),
          ),
          for (final (index, file) in _sources.indexed) ...[
            const Divider(),
            if (file.source.text case final text?) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(file.name),
                subtitle: Text(
                  file.source.limited ? '일부 텍스트를 읽었습니다' : '텍스트 읽기 완료',
                ),
                trailing: Icon(
                  _openSource == index ? Icons.expand_less : Icons.expand_more,
                ),
                onTap: () => setState(
                  () => _openSource = _openSource == index ? null : index,
                ),
              ),
              if (_openSource == index)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SelectionArea(child: Text(text)),
                ),
            ] else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.info_outline),
                title: Text(file.name),
                subtitle: Text(file.source.issue ?? '텍스트를 읽지 못했습니다.'),
              ),
          ],
        ],
      ),
    );
    return _columns(questions, sources);
  }

  Widget _editor(BuildContext context) {
    final selected = _slides[_slide];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const StatusLabel('회사 내부 · 비공개', accent: true),
            StatusLabel(_document!.generated ? 'AI 구성 초안' : '직접 작성 초안'),
            if (_dirty) const StatusLabel('저장할 변경 사항 있음'),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (var i = 0; i < _slides.length; i++)
              ChoiceChip(
                label: Text('${i + 1}장'),
                selected: _slide == i,
                onSelected: _busy ? null : (_) => setState(() => _slide = i),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _columns(
          Panel(
            card: true,
            child: Form(
              key: _editForm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '슬라이드 편집',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: ValueKey((_fieldRevision, _slide, 'deck-title')),
                    initialValue: selected.title,
                    enabled: !_busy,
                    maxLength: 65,
                    decoration: const InputDecoration(labelText: '제목'),
                    onChanged: (text) => _change(title: text),
                    validator: _slideError,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: ValueKey((_fieldRevision, _slide, 'deck-body')),
                    initialValue: selected.body,
                    enabled: !_busy,
                    maxLength: 420,
                    minLines: 6,
                    maxLines: 10,
                    decoration: const InputDecoration(labelText: '본문'),
                    onChanged: (text) => _change(body: text),
                    validator: _slideError,
                  ),
                ],
              ),
            ),
          ),
          Panel(
            card: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('미리보기', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 14),
                Container(
                  color: workspaceSelection,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('회사소개서'),
                      const SizedBox(height: 8),
                      Text(
                        selected.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      SelectionArea(child: Text(selected.body)),
                      const SizedBox(height: 19),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text('${_slide + 1} / ${_slides.length}'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: !_busy && _dirty ? _save : null,
              child: const Text('수정 내용 저장'),
            ),
            for (final format in CompanyDeckFormat.values)
              OutlinedButton.icon(
                onPressed: _busy || _dirty ? null : () => _download(format),
                icon: const Icon(Icons.download_outlined),
                label: Text('${format.label} 다운로드'),
              ),
            TextButton(
              onPressed: _busy || _dirty ? null : _newDraft,
              child: const Text('새 소개서'),
            ),
          ],
        ),
        if (_dirty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('수정 내용을 저장하면 같은 저장본을 PPTX와 PDF로 내려받을 수 있습니다.'),
          ),
      ],
    );
  }

  String? _slideError(String? value) => (value ?? '').trim().isEmpty
      ? '내용을 입력하세요.'
      : value!.trim().split('\n').length > 10
      ? '10줄 이하로 입력하세요.'
      : null;

  void _change({String? title, String? body}) {
    final current = _slides[_slide];
    setState(() {
      _slides[_slide] = CompanyDeckSlide(
        title ?? current.title,
        body ?? current.body,
      );
      _dirty = true;
    });
  }

  void _newDraft() => setState(() {
    _document = null;
    _slides = [];
    _answers
      ..clear()
      ..['companyName'] = _access!.companyName;
    _sources.clear();
    _openSource = null;
    _attempt = null;
    _notice = null;
    _error = null;
  });

  Widget _library(BuildContext context) => Panel(
    card: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('회사에 저장된 소개서', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        if (_saved.isEmpty) const Text('저장된 소개서가 없습니다.'),
        for (final document in _saved) ...[
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(document.title),
            trailing: const Icon(Icons.chevron_right),
            enabled: !_busy && !_dirty,
            onTap: !_busy && !_dirty ? () => _open(document.id) : null,
          ),
        ],
        if (_cursor != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () => _run('목록 불러오는 중', () => _loadSaved(more: true)),
              child: const Text('저장된 소개서 더 보기'),
            ),
          ),
      ],
    ),
  );

  Widget _columns(Widget main, Widget aside) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 720) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [main, const SizedBox(height: 16), aside],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: main),
          const SizedBox(width: 16),
          Expanded(flex: 4, child: aside),
        ],
      );
    },
  );
}
