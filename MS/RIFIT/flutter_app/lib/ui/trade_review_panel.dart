import 'package:material_ui/material_ui.dart';

import '../data/dart_company_profile.dart';
import '../data/models.dart';
import '../data/platform_admin.dart';
import '../data/trade_relations.dart';
import 'app.dart' show StatusLabel;

const _stateLabels = {
  'pending': '검토 대기',
  'approved': '승인 · 공개',
  'held': '보류',
  'rejected': '반려',
  'hidden': '비공개',
};

class TradeReviewPanel extends StatefulWidget {
  const TradeReviewPanel({
    super.key,
    required this.companyId,
    required this.store,
  });

  final String companyId;
  final PlatformAdminStore store;

  @override
  State<TradeReviewPanel> createState() => _TradeReviewPanelState();
}

class _TradeReviewPanelState extends State<TradeReviewPanel> {
  final _rows = <Json>[];
  String? _cursor;
  String? _error;
  bool _busy = false;
  bool _loaded = false;

  Future<void> _read({bool more = false}) async {
    final response = await widget.store.trade(widget.companyId, 'list', {
      'cursor': more ? _cursor : null,
    });
    if (!mounted) return;
    setState(() {
      if (!more) _rows.clear();
      _rows.addAll(dartRows(response['rows']));
      _cursor = response['next'] as String?;
      _loaded = true;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on WorkspaceException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        if (error.message.contains('플랫폼 관리자 권한')) {
          _rows.clear();
          _cursor = null;
          _loaded = false;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = '거래업체 검토 자료를 처리하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([Json? old]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _TradeEditor(
        record: old,
        onSave: (record) async {
          await widget.store.trade(widget.companyId, 'save', {
            'id': old?['id'],
            'revision': old?['revision'] ?? 0,
            'record': record,
          });
        },
      ),
    );
    if (saved == true && mounted) await _run(_read);
  }

  Future<void> _approve(Json row) async {
    var confirmed = false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final relation = TradeRelation.fromReview(row);
          final contract =
              row['contractVerified'] == true &&
              dartText(row['contractRef'], '').isNotEmpty;
          return AlertDialog(
            title: const Text('거래업체 공개 미리보기'),
            content: SizedBox(
              width: 510,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      relation.customerName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(tradeFieldLabel(relation.field)),
                    Text(relation.work),
                    Text(contract ? '계약 확인' : '채용공고 명시'),
                    if (relation.sources.any(
                      (item) => item['staffing'] == true,
                    ))
                      const Text('근로자파견 공고 명시'),
                    const SizedBox(height: 10),
                    for (final item in relation.sources) ...[
                      Text(_sourceText(item)),
                      if (item['url'] case final String url) Text(url),
                      Text('확인일 ${dartText(item['checkedOn'])}'),
                    ],
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('출처와 공개 범위를 검토했습니다.'),
                      value: confirmed,
                      onChanged: (value) =>
                          setDialogState(() => confirmed = value ?? false),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: confirmed
                    ? () => Navigator.pop(context, true)
                    : null,
                child: const Text('승인·공개'),
              ),
            ],
          );
        },
      ),
    );
    if (accepted == true && mounted) {
      await _run(() async {
        await widget.store.trade(widget.companyId, 'approve', {
          'id': row['id'],
          'revision': row['revision'],
          'confirmed': true,
        });
        await _read();
      });
    }
  }

  Future<void> _decide(Json row, String action, String label) async {
    String reason = '';
    final value = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${TradeRelation.fromReview(row).customerName} · $label'),
          content: SizedBox(
            width: 510,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (row['hasPublished'] == true)
                  const Text('현재 공개 중인 자료를 기업정보에서 내립니다.'),
                TextField(
                  autofocus: true,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: '관리자 검토 사유'),
                  onChanged: (value) =>
                      setDialogState(() => reason = value.trim()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: reason.isEmpty
                  ? null
                  : () => Navigator.pop(context, reason),
              child: Text(label),
            ),
          ],
        ),
      ),
    );
    if (value == null || !mounted) return;
    await _run(() async {
      await widget.store.trade(widget.companyId, action, {
        'id': row['id'],
        'revision': row['revision'],
        'reason': value,
      });
      await _read();
    });
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 8),
    title: const Text('거래업체 검토'),
    onExpansionChanged: (open) {
      if (open && !_loaded) _run(_read);
    },
    children: [
      const Align(
        alignment: Alignment.centerLeft,
        child: Text('같은 고객사와 업무의 공고는 기존 행에 출처를 추가하세요. 동명 법인은 식별 코드를 구분합니다.'),
      ),
      const SizedBox(height: 12),
      if (_error case final message?)
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (_busy) const LinearProgressIndicator(semanticsLabel: '거래업체 검토 처리 중'),
      Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: _busy ? null : () => _edit(),
              child: const Text('새 거래업체 검토'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _run(_read),
              child: const Text('목록 새로고침'),
            ),
          ],
        ),
      ),
      if (_loaded && _rows.isEmpty)
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('등록된 검토 자료 없음'),
        ),
      for (final row in _rows) ...[const Divider(), _reviewRow(context, row)],
      if (_cursor != null)
        TextButton(
          onPressed: _busy ? null : () => _run(() => _read(more: true)),
          child: const Text('검토 자료 더 보기'),
        ),
    ],
  );

  Widget _reviewRow(BuildContext context, Json row) {
    final relation = TradeRelation.fromReview(row);
    final state = row['state'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${relation.customerName} · ${tradeFieldLabel(relation.field)}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          '고객사 식별 코드 ${dartText(row['customerKey'])} · 출처 ${relation.sources.length}건',
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            StatusLabel(_stateLabels[state] ?? '상태 확인 필요'),
            if (state == 'pending' && row['hasPublished'] == true)
              const StatusLabel('이전 승인본 공개 중'),
          ],
        ),
        if (dartText(row['reviewReason'], '').isNotEmpty)
          Text(dartText(row['reviewReason'])),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton(
              onPressed: _busy ? null : () => _edit(row),
              child: const Text('수정·출처 추가'),
            ),
            if (state != 'approved')
              TextButton(
                onPressed: _busy ? null : () => _approve(row),
                child: const Text('미리보기·승인'),
              ),
            if (state != 'held')
              TextButton(
                onPressed: _busy ? null : () => _decide(row, 'hold', '보류'),
                child: const Text('보류'),
              ),
            if (state != 'rejected')
              TextButton(
                onPressed: _busy ? null : () => _decide(row, 'reject', '반려'),
                child: const Text('반려'),
              ),
            if (row['hasPublished'] == true)
              TextButton(
                onPressed: _busy ? null : () => _decide(row, 'hide', '비공개'),
                child: const Text('비공개'),
              ),
          ],
        ),
      ],
    );
  }
}

String _sourceText(Json row) => [
  tradePlatforms[row['platform']] ?? '출처 확인 필요',
  if (row['postingId'] != null) dartText(row['postingId']),
  '${dartText(row['postedOn'])} 게시',
].join(' · ');

class _TradeEditor extends StatefulWidget {
  const _TradeEditor({required this.record, required this.onSave});

  final Json? record;
  final Future<void> Function(Json record) onSave;

  @override
  State<_TradeEditor> createState() => _TradeEditorState();
}

class _TradeEditorState extends State<_TradeEditor> {
  final _form = GlobalKey<FormState>();
  late final _clientKey = _value('customerKey');
  late final _workKey = _value('workKey');
  late final _customer = _value('customerName');
  late final _work = _value('work');
  late final _contract = _value('contractRef');
  late final _sources = dartRows(widget.record?['sources']).toList();
  late var _field =
      TradeRelation.fromReview(widget.record ?? const {}).field?.name ??
      'logistics';
  late var _contractVerified = widget.record?['contractVerified'] == true;
  bool _busy = false;
  String? _error;

  TextEditingController _value(String key) =>
      TextEditingController(text: dartText(widget.record?[key], ''));

  @override
  void dispose() {
    _clientKey.dispose();
    _workKey.dispose();
    _customer.dispose();
    _work.dispose();
    _contract.dispose();
    super.dispose();
  }

  Future<void> _source([int? index]) async {
    final item = await showDialog<Json>(
      context: context,
      builder: (context) =>
          _TradeSourceEditor(source: index == null ? null : _sources[index]),
    );
    if (item == null || !mounted) return;
    setState(() {
      if (index == null) {
        _sources.add(item);
      } else {
        _sources[index] = item;
      }
      _error = null;
    });
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_sources.isEmpty) {
      setState(() => _error = '공고 출처를 한 건 이상 추가하세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave({
        'customerKey': _clientKey.text.trim(),
        'workKey': _workKey.text.trim(),
        'customerName': _customer.text.trim(),
        'work': _work.text.trim(),
        'field': _field,
        'contractRef': _contract.text.trim(),
        'contractVerified': _contractVerified,
        'sources': _sources,
      });
      if (mounted) Navigator.pop(context, true);
    } on WorkspaceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '검토 자료를 저장하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(widget.record == null ? '거래업체 검토 등록' : '거래업체 검토 수정'),
      content: SizedBox(
        width: 550,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _clientKey,
                  enabled: !_busy && widget.record == null,
                  maxLength: 64,
                  decoration: const InputDecoration(
                    labelText: '고객사 식별 코드',
                    hintText: '예시 abc-client',
                  ),
                  validator: (value) =>
                      RegExp(r'^[a-zA-Z][a-zA-Z0-9_-]{2,63}$')
                          .hasMatch(value?.trim() ?? '')
                      ? null
                      : '영문으로 시작하는 내부 코드 3~64자를 입력하세요.',
                ),
                const Text('같은 법인의 다른 분야에는 같은 코드를 쓰세요. 동명 법인은 코드를 구분하세요.'),
                TextFormField(
                  controller: _customer,
                  enabled: !_busy,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: '공고에 명시된 고객사 실명',
                  ),
                ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _field,
                  decoration: const InputDecoration(labelText: '제공 업무 분야'),
                  items: [
                    for (final field in tradeFields)
                      DropdownMenuItem(
                        value: field.name,
                        child: Text(tradeFieldLabel(field)),
                      ),
                  ],
                  onChanged: _busy || widget.record != null
                      ? null
                      : (value) => setState(() => _field = value ?? _field),
                ),
                TextFormField(
                  controller: _workKey,
                  enabled: !_busy && widget.record == null,
                  maxLength: 64,
                  decoration: const InputDecoration(
                    labelText: '업무 식별 코드',
                    hintText: '예시 inbound-inspection',
                  ),
                  validator: (value) =>
                      RegExp(r'^[a-zA-Z][a-zA-Z0-9_-]{2,63}$')
                          .hasMatch(value?.trim() ?? '')
                      ? null
                      : '영문으로 시작하는 내부 코드 3~64자를 입력하세요.',
                ),
                TextFormField(
                  controller: _work,
                  enabled: !_busy,
                  maxLength: 160,
                  decoration: const InputDecoration(
                    labelText: '고객사에 제공한 주요 업무',
                    hintText: '예시 입출고·재고관리 운영대행',
                  ),
                ),
                const Divider(),
                Text('공고 출처', style: Theme.of(context).textTheme.titleMedium),
                for (final (index, source) in _sources.indexed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_sourceText(source)),
                    subtitle: Text(
                      tradeChecks.keys.every(
                            (check) => dartMap(source['checks'])[check] == true,
                          )
                          ? '검토 조건 확인'
                          : '미확인 조건 있음',
                    ),
                    onTap: _busy ? null : () => _source(index),
                    trailing: IconButton(
                      tooltip: '이 출처 제거',
                      onPressed: _busy
                          ? null
                          : () => setState(() => _sources.removeAt(index)),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton(
                    onPressed: _busy || _sources.length >= 20
                        ? null
                        : () => _source(),
                    child: const Text('공고 출처 추가'),
                  ),
                ),
                const Divider(),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('별도의 실제 계약 근거를 확인했습니다.'),
                  value: _contractVerified,
                  onChanged: _busy
                      ? null
                      : (value) =>
                            setState(() => _contractVerified = value ?? false),
                ),
                if (_contractVerified)
                  TextFormField(
                    controller: _contract,
                    enabled: !_busy,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: '계약 증빙 내부 식별자 · 관리자용',
                    ),
                    validator: (value) => value?.trim().isNotEmpty == true
                        ? null
                        : '계약 증빙 식별자를 입력하세요.',
                  ),
                if (_error case final message?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? '저장 중' : '검토 대기로 저장'),
        ),
      ],
    ),
  );
}

class _TradeSourceEditor extends StatefulWidget {
  const _TradeSourceEditor({required this.source});
  final Json? source;

  @override
  State<_TradeSourceEditor> createState() => _TradeSourceEditorState();
}

class _TradeSourceEditorState extends State<_TradeSourceEditor> {
  final _form = GlobalKey<FormState>();
  late final _id = _value('postingId');
  late final _url = _value('url');
  late final _posted = _value('postedOn');
  late final _checked = _value(
    'checkedOn',
    DateTime.now()
        .toUtc()
        .add(const Duration(hours: 9))
        .toIso8601String()
        .substring(0, 10),
  );
  late final _memo = _value('memo');
  late final _checks = {
    for (final key in tradeChecks.keys)
      key: dartMap(widget.source?['checks'])[key] == true,
  };
  late var _platform = dartText(widget.source?['platform'], 'supplier');
  late var _staffing = widget.source?['staffing'] == true;

  TextEditingController _value(String field, [String fallback = '']) =>
      TextEditingController(text: dartText(widget.source?[field], fallback));

  @override
  void dispose() {
    for (final controller in [_id, _url, _posted, _checked, _memo]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.pop(context, {
      'platform': _platform,
      'postingId': _id.text.trim(),
      'url': _url.text.trim(),
      'postedOn': _posted.text.trim().isEmpty ? null : _posted.text.trim(),
      'checkedOn': _checked.text.trim(),
      'memo': _memo.text.trim(),
      'checks': _checks,
      'staffing': _staffing,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('채용공고 출처 확인'),
    content: SizedBox(
      width: 510,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _platform,
                decoration: const InputDecoration(labelText: '출처 플랫폼'),
                items: [
                  for (final source in tradePlatforms.entries)
                    DropdownMenuItem(
                      value: source.key,
                      child: Text(source.value),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _platform = value ?? _platform),
              ),
              TextFormField(
                controller: _id,
                maxLength: 120,
                decoration: const InputDecoration(labelText: '공고 식별자'),
                validator: (value) =>
                    (value?.trim().isEmpty ?? true) && _url.text.trim().isEmpty
                    ? '공고 식별자 또는 허용 원문 링크가 필요합니다.'
                    : null,
              ),
              TextFormField(
                controller: _url,
                maxLength: 360,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: '허용 원문 링크 · HTTPS',
                ),
              ),
              _dateField(_posted, '공고 게시일 (선택)', optional: true),
              _dateField(_checked, '관리자 확인일'),
              TextFormField(
                controller: _memo,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: '관리자 확인 메모',
                  hintText: '이용 범위와 관계 근거만 기록',
                ),
              ),
              for (final item in tradeChecks.entries)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.value),
                  value: _checks[item.key] == true,
                  onChanged: (value) =>
                      setState(() => _checks[item.key] = value ?? false),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('공고 원문에 근로자파견이 명시돼 있습니다.'),
                value: _staffing,
                onChanged: (value) =>
                    setState(() => _staffing = value ?? false),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(
        onPressed: _checks['usageAllowed'] == true ? _save : null,
        child: const Text('출처 기록'),
      ),
    ],
  );

  Widget _dateField(
    TextEditingController controller,
    String label, {
    bool optional = false,
  }) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.datetime,
    decoration: InputDecoration(labelText: label, hintText: 'YYYY-MM-DD'),
    validator: (value) =>
        (optional && (value?.trim().isEmpty ?? true)) ||
            RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value?.trim() ?? '')
        ? null
        : '연-월-일 형식으로 입력하세요.',
  );
}
