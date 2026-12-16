import 'package:material_ui/material_ui.dart';

import '../data/dart_company_profile.dart' show dartMap, dartRows, dartText;
import '../data/models.dart';
import '../data/platform_admin.dart';
import 'app.dart' show Panel, StatusLabel;
import 'dart_company_summary.dart' show DartExternalLink;

const _newsTopics = {
  'wage': '임금·근로시간',
  'minimum-wage': '최저임금',
  'dispatch': '파견·도급',
  'illegal-dispatch': '불법파견',
  'safety': '산업안전',
  'relations': '노사관계',
  'employment': '고용지원',
  'bpo': 'BPO 업계',
};
const _newsKind = {
  'article': '업계 뉴스',
  'policy': '고용노동 정책·행정예고',
  'proposal': '입법예고',
  'law': '공포 법령',
};
const _reviewStates = {
  'pending': '검토 대기',
  'approved': '공개 승인',
  'held': '보류',
  'hidden': '비공개',
  'all': '전체',
};
const _sourceKeys = {
  'law': '국가법령정보센터',
  'policy': '고용노동부 정책자료',
  'notices': '고용노동부 입법·행정예고',
};

class HrNewsReviewPanel extends StatefulWidget {
  const HrNewsReviewPanel({super.key, required this.store});
  final PlatformAdminStore store;

  @override
  State<HrNewsReviewPanel> createState() => _HrNewsReviewPanelState();
}

class _HrNewsReviewPanelState extends State<HrNewsReviewPanel> {
  final _items = <Json>[];
  List<Json> _sources = const [];
  String _state = 'pending';
  String? _next;
  String? _message;
  bool _busy = false;
  bool _loaded = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on WorkspaceException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = '뉴스 검토 자료를 확인하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _page({bool more = false}) async {
    final response = await widget.store.hrNews('list', {
      'state': _state,
      if (more) 'cursor': _next,
    });
    if (!mounted) return;
    setState(() {
      if (!more) _items.clear();
      _items.addAll(dartRows(response['rows']));
      _sources = dartRows(response['sources']);
      _next = response['next'] as String?;
      _loaded = true;
    });
  }

  Future<void> _edit([Json? row]) async {
    final item = await showDialog<Json>(
      context: context,
      builder: (_) => _NewsEditor(item: dartMap(row?['item'])),
    );
    if (item == null || !mounted) return;
    await _run(() async {
      final result = await widget.store.hrNews(
        row == null ? 'create' : 'edit',
        {
          if (row != null) ...{'id': row['id'], 'revision': row['revision']},
          'item': item,
        },
      );
      if (!mounted) return;
      setState(
        () => _state = result['state'] == 'existing' ? 'all' : 'pending',
      );
      await _page();
      if (mounted) {
        setState(
          () => _message = result['state'] == 'existing'
              ? '같은 원문으로 등록된 뉴스가 있습니다.'
              : '검토 대기 목록에 저장했습니다.',
        );
      }
    });
  }

  Future<void> _change(Json row, String action) async {
    if (action == 'publish') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('공개 승인'),
          content: Text(
            '${dartText(dartMap(row['item'])['title'])}\n'
            '원문 링크와 게시일, 공개할 내용 및 법령 상태를 확인했나요?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('계속 검토'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('검토 완료 · 공개'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _run(() async {
      await widget.store.hrNews(action, {
        'id': row['id'],
        'revision': row['revision'],
        if (action == 'publish') 'confirmed': true,
      });
      if (!mounted) return;
      setState(
        () => _message = switch (action) {
          'publish' => '검토한 소식을 공개했습니다.',
          'hold' => '소식을 보류했습니다.',
          _ => '소식을 비공개로 전환했습니다.',
        },
      );
      await _page();
    });
  }

  @override
  Widget build(BuildContext context) => Panel(
    card: true,
    child: ExpansionTile(
      key: const PageStorageKey('rifit-hr-news-admin'),
      tilePadding: EdgeInsets.zero,
      maintainState: true,
      title: const Text('인사·노무 뉴스 검토'),
      onExpansionChanged: (open) {
        if (open && !_loaded) _run(() => _page());
      },
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton(
              onPressed: _busy ? null : () => _edit(),
              child: const Text('원문 링크 등록'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _run(() => _page()),
              child: const Text('뉴스 새로고침'),
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        for (final source in _sources)
          Text(
            '${_sourceKeys[source['id']] ?? '공식 출처'} · ${switch (source['state']) {
              'new' => '검토 대기 ${source['added']}건 추가',
              'no-new' => '신규 소식 없음',
              'failed' => '수집 실패 · 기존 공개본 유지',
              'disabled' => '자동 수집 미설정 · 공식 링크 등록 가능',
              _ => '갱신 기록 없음',
            }}',
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final entry in _reviewStates.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: _state == entry.key,
                onSelected: _busy
                    ? null
                    : (_) {
                        setState(() {
                          _state = entry.key;
                          _items.clear();
                          _next = null;
                        });
                        _run(() => _page());
                      },
              ),
          ],
        ),
        if (_loaded && !_busy && _items.isEmpty) const Text('해당 상태의 소식이 없습니다.'),
        for (final row in _items) _item(context, row),
        if (_next != null)
          TextButton(
            onPressed: _busy ? null : () => _run(() => _page(more: true)),
            child: const Text('검토 항목 더 보기'),
          ),
      ],
    ),
  );

  Widget _item(BuildContext context, Json row) {
    final item = dartMap(row['item']);
    final law = dartMap(item['law']);
    final isPublic = row['published'] == true;
    final state = row['state'];
    final pending = state == 'pending';
    final topics = (item['topics'] as List? ?? [])
        .map((topic) => _newsTopics[topic])
        .whereType<String>();
    final highlights = dartMap(item['important']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ExpansionTile(
        key: PageStorageKey(('hr-news', row['id'])),
        tilePadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(dartText(item['title'])),
        subtitle: Text(
          '${dartText(item['sourceName'])} · ${dartText(item['postedOn'])} · '
          '${_reviewStates[state] ?? '확인 필요'}',
        ),
        children: [
          if (pending && isPublic) const StatusLabel('수정안 검토 대기 · 기존 공개본 유지'),
          Text(
            '${_newsKind[item['kind']] ?? '분류 확인 필요'} · ${topics.isEmpty ? '주제 확인 필요' : topics.join(' · ')}',
          ),
          DartExternalLink(url: item['url'], label: '원문과 출처 확인'),
          if (item['termsUrl'] != null)
            DartExternalLink(url: item['termsUrl'], label: '고용노동부 저작권정책'),
          if (law.isNotEmpty) ...[
            Text(
              '공포일 ${dartText(law['promulgatedOn'])} · '
              '시행일 ${law['clauseReview'] == true ? '조문별 확인 필요' : dartText(law['effectiveOn'])}',
            ),
            Text(
              '공포번호 ${dartText(law['number'])} · ${dartText(law['revisionName'])}',
            ),
            for (final clause in dartRows(law['clauses']))
              Text(
                '${dartText(clause['label'])} · 시행 ${dartText(clause['effectiveOn'])}',
              ),
          ],
          if (highlights.isNotEmpty)
            for (final (key, label) in [
              ('when', '언제부터'),
              ('who', '적용 대상'),
              ('practice', '실무 확인사항'),
            ])
              Text('$label · ${dartText(highlights[key], '확인 필요')}'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              OutlinedButton(
                onPressed: _busy ? null : () => _edit(row),
                child: const Text('검토 내용 수정'),
              ),
              if (pending)
                FilledButton(
                  onPressed: _busy ? null : () => _change(row, 'publish'),
                  child: const Text('공개 승인'),
                ),
              if (pending || isPublic)
                TextButton(
                  onPressed: _busy ? null : () => _change(row, 'hold'),
                  child: const Text('보류'),
                ),
              if (isPublic)
                TextButton(
                  onPressed: _busy ? null : () => _change(row, 'hide'),
                  child: const Text('비공개'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NewsEditor extends StatefulWidget {
  const _NewsEditor({required this.item});
  final Json item;
  @override
  State<_NewsEditor> createState() => _NewsEditorState();
}

class _NewsEditorState extends State<_NewsEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: dartText(widget.item['title'], ''),
  );
  late final _media = TextEditingController(
    text: dartText(widget.item['sourceName'], ''),
  );
  late final _url = TextEditingController(
    text: dartText(widget.item['url'], ''),
  );
  late final _date = TextEditingController(
    text: dartText(widget.item['postedOn'], ''),
  );
  late final _notes = {
    for (final (key, label) in [
      ('when', '언제부터'),
      ('who', '적용 대상'),
      ('practice', '실무 확인사항'),
    ])
      key: (
        label,
        TextEditingController(
          text: dartText(dartMap(widget.item['important'])[key], ''),
        ),
      ),
  };
  late final _topics = (widget.item['topics'] as List? ?? [])
      .whereType<String>()
      .toSet();
  late var _kind = dartText(widget.item['kind'], 'article');
  late var _important = widget.item['important'] != null;
  late final _reason = TextEditingController(
    text: dartText(dartMap(widget.item['important'])['verifiedReason'], ''),
  );
  late var _reasonChecked = _reason.text.isNotEmpty;
  bool _topicMissing = false;
  bool get _manual => widget.item.isEmpty || widget.item['source'] == 'manual';

  @override
  void dispose() {
    for (final controller in [
      _title,
      _media,
      _url,
      _date,
      _reason,
      ..._notes.values.map((row) => row.$2),
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    TextInputType? type,
  }) => TextFormField(
    controller: controller,
    keyboardType: type,
    decoration: InputDecoration(labelText: label),
    validator: (value) =>
        value == null || value.trim().isEmpty ? '이 항목을 입력하세요.' : null,
  );

  void _submit() {
    final valid = _form.currentState!.validate();
    setState(() => _topicMissing = _topics.isEmpty);
    if (!valid || _topicMissing) return;
    Navigator.pop(context, <String, dynamic>{
      'title': _title.text,
      'kind': _kind,
      'sourceName': _media.text,
      'url': _url.text,
      'postedOn': _date.text,
      'topics': _topics.toList(),
      'important': _important
          ? {
              for (final entry in _notes.entries)
                entry.key: entry.value.$2.text,
              if (_reasonChecked && _kind != 'law') ...{
                'verifiedReason': _reason.text,
                'sourceChecked': true,
              },
            }
          : null,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.item.isEmpty ? '뉴스 원문 링크 등록' : '뉴스 검토 내용 수정'),
    scrollable: true,
    content: SizedBox(
      width: 460,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_manual)
              DropdownButtonFormField<String>(
                initialValue: _kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '분류'),
                items: [
                  for (final kind in ['article', 'policy', 'proposal'])
                    DropdownMenuItem(
                      value: kind,
                      child: Text(_newsKind[kind]!),
                    ),
                ],
                onChanged: (value) => setState(() => _kind = value!),
              ),
            _field('제목', _title),
            if (_manual) ...[
              if (_kind == 'article') _field('매체명', _media),
              _field('출처 원문 링크 (HTTPS)', _url, type: TextInputType.url),
              _field('게시일 (YYYY-MM-DD)', _date, type: TextInputType.datetime),
            ] else
              DartExternalLink(url: widget.item['url'], label: '수집 원문 보기'),
            const SizedBox(height: 10),
            const Text('업무 주제'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in _newsTopics.entries)
                  FilterChip(
                    label: Text(entry.value),
                    selected: _topics.contains(entry.key),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _topics.add(entry.key);
                      } else {
                        _topics.remove(entry.key);
                      }
                      _topicMissing = _topics.isEmpty;
                    }),
                  ),
              ],
            ),
            if (_topicMissing)
              Text(
                '업무 주제를 한 가지 이상 선택하세요.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('중요 소식에 확인사항 추가'),
              value: _important,
              onChanged: (value) => setState(() => _important = value == true),
            ),
            if (_important)
              for (final (label, controller) in _notes.values)
                TextField(
                  controller: controller,
                  maxLength: 320,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: label,
                    hintText: '원문에서 확인한 사항만 입력',
                  ),
                ),
            if (_important && _kind != 'law') ...[
              TextField(
                controller: _reason,
                maxLength: 160,
                decoration: const InputDecoration(labelText: '실무상 중요한 이유 한 줄'),
                onChanged: (_) => setState(() => _reasonChecked = false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('위 문장이 원문에서 확인됨'),
                value: _reasonChecked,
                onChanged: (value) =>
                    setState(() => _reasonChecked = value == true),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(onPressed: _submit, child: const Text('검토 대기로 저장')),
    ],
  );
}
