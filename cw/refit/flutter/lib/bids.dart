import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'aurora_data_chart.dart';
import 'aurora_style.dart';
import 'files.dart';
import 'workspace.dart';

typedef _Record = Map<String, dynamic>;
typedef _Action = Future<dynamic> Function(String, [_Record]);

_Record _record(dynamic item) =>
    item is Map ? Map<String, dynamic>.from(item) : <String, dynamic>{};
List<_Record> _rows(dynamic value) =>
    value is List ? value.whereType<Map>().map(_record).toList() : [];
String _text(dynamic value) => value?.toString() ?? '';
int _int(dynamic value) => int.tryParse(_text(value)) ?? 0;
String _status(dynamic value) =>
    const {
      'draft': '작성 중',
      'open': '접수 중',
      'review': '심사 중',
      'closed': '종료',
      'withdrawn': '철회',
      'submitted': '제출 완료',
      'reviewed': '평가 완료',
    }[value] ??
    _text(value);
DateTime? _date(dynamic value) => DateTime.tryParse(_text(value));
String _dateLabel(dynamic value) {
  final instant = _date(value);
  if (instant == null) return '미정';
  final date = instant.toUtc().add(const Duration(hours: 9));
  return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
}

String _error(Object error) =>
    error.toString().replaceFirst(RegExp(r'^(Exception|Bad state): '), '');
const _gap = SizedBox(height: 12);
const _sectionGap = SizedBox(height: 26);
const _labelStyle = TextStyle(fontWeight: FontWeight.w700, fontSize: 18);
const _figures = [FontFeature.tabularFigures()];

String _won(dynamic price) {
  if (price == null) return '미기재';
  final digits = _text(price);
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '$grouped원';
}

String _requirementSummary(_Record requirement, _Record proposal) {
  if (requirement['kind'] == 'pdf') {
    final files = _rows(
      proposal['files'],
    ).where((f) => f['requirementId'] == requirement['id']);
    return files.isEmpty ? '첨부 없음' : 'PDF ${files.length}개 첨부';
  }
  final answer = _text(_record(proposal['answers'])[requirement['id']]);
  return answer.isEmpty ? '미기재' : answer;
}

String _score(dynamic score, String empty) =>
    score == null ? empty : '$score / 100';

class BidsPage extends StatefulWidget {
  const BidsPage({
    super.key,
    required this.workspace,
    required this.section,
    required this.navigate,
  });
  final Workspace workspace;
  final String section;
  final void Function(String) navigate;
  @override
  State<BidsPage> createState() => _BidsPageState();
}

class _BidsPageState extends State<BidsPage> {
  String? selected;
  _Record? detail;
  String? failure;
  bool busy = false;
  int sequence = 0;
  String query = '', filter = '전체';
  _Record? ai;
  String? aiKind, aiOperator;
  bool get buyer => widget.workspace.role == 'buyer';
  bool get reviewing =>
      widget.section == 'review' || widget.section.startsWith('review:');
  _Action get act => widget.workspace.act;

  @override
  void initState() {
    super.initState();
    _route();
  }

  void _route() {
    final route = widget.section;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.section != route) return;
      if (route.startsWith('bidOpen:') || route.startsWith('review:')) {
        final id = route.substring(route.indexOf(':') + 1);
        if (id.isNotEmpty) _load(id);
      }
      if (buyer && (route == 'bidNew' || route.startsWith('bidNew:'))) {
        _editor(
          null,
          preselected: route.length > 7 ? route.substring(7) : null,
        );
      }
    });
  }

  @override
  void didUpdateWidget(BidsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section ||
        oldWidget.workspace != widget.workspace) {
      _reset();
      _route();
    }
  }

  void _reset() {
    sequence++;
    selected = null;
    detail = null;
    failure = null;
    busy = false;
    query = '';
    filter = '전체';
    ai = null;
    aiKind = null;
    aiOperator = null;
  }

  Future<void> _load(String id) async {
    final revision = ++sequence;
    setState(() {
      if (selected != id) {
        detail = null;
        ai = null;
        aiKind = null;
        aiOperator = null;
      }
      selected = id;
      busy = true;
      failure = null;
    });
    try {
      final result = _record(await act('bids.detail', {'rfpId': id}));
      if (mounted && sequence == revision) setState(() => detail = result);
    } catch (error) {
      if (mounted && sequence == revision) {
        setState(() => failure = _error(error));
      }
    } finally {
      if (mounted && sequence == revision) setState(() => busy = false);
    }
  }

  Future<void> _run(
    String action,
    _Record input, {
    bool refresh = true,
    String? success,
    void Function(_Record)? result,
  }) async {
    if (busy) return;
    final revision = ++sequence;
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      final response = _record(await act(action, input));
      if (!mounted || revision != sequence) return;
      if (refresh && selected != null) {
        final data = _record(await act('bids.detail', {'rfpId': selected}));
        if (!mounted || revision != sequence) return;
        detail = data;
      }
      result?.call(response);
      if (success != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(success)));
      }
    } catch (error) {
      if (mounted && revision == sequence) {
        setState(() => failure = _error(error));
      }
    } finally {
      if (mounted && revision == sequence) setState(() => busy = false);
    }
  }

  Future<void> _editor(_Record? rfp, {String? preselected}) async {
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _RfpEditor(
        workspace: widget.workspace,
        rfp: rfp,
        preselected: preselected,
      ),
    );
    if (saved != null && mounted) {
      final id = saved.isNotEmpty ? saved : selected;
      if (id != null) await _load(id);
    }
  }

  Future<void> _settings() async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _AlertSettings(workspace: widget.workspace),
    );
  }

  Widget _alertButton() => TextButton.icon(
    onPressed: _settings,
    icon: const Icon(Icons.notifications_outlined),
    label: const Text('입찰 알림 설정'),
  );

  @override
  Widget build(BuildContext context) {
    final source = _rows(widget.workspace.data['rfps']);
    final own = _rows(widget.workspace.data['bidFolder']);
    final alertRows = _rows(widget.workspace.data['bidAlerts']);
    final favorites = (widget.workspace.data['tenderFavorites'] as List? ?? [])
        .map(_text)
        .toSet();
    if (selected != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: widget.section.startsWith('review:')
                ? () => widget.navigate('review')
                : () => setState(_reset),
            icon: const Icon(Icons.arrow_back),
            label: Text(reviewing ? '심사 목록' : '입찰 목록'),
          ),
          if (busy) const LinearProgressIndicator(),
          if (failure != null)
            _Notice(failure!, onRetry: () => _load(selected!)),
          if (detail != null)
            ..._detailBody(detail!, favorites.contains(selected)),
        ],
      );
    }

    final heading = reviewing
        ? (buyer ? '제안서 심사' : '우리 회사 입찰 폴더')
        : (buyer ? '우리 회사 입찰' : '입찰공고');
    final filters = buyer
        ? ['전체', if (!reviewing) '작성 중', '접수 중', '심사 중', '종료']
        : ['전체', '초대받은 입찰', '찜한 입찰'];
    final listed = source.where((r) {
      final id = r['id'];
      if (reviewing && buyer && r['status'] == 'draft') return false;
      if (reviewing && !buyer && !own.any((x) => x['rfpId'] == id)) {
        return false;
      }
      if (!'${_text(r['title'])} ${_text(r['buyerName'])} ${_text(r['category'])}'
          .toLowerCase()
          .contains(query.toLowerCase())) {
        return false;
      }
      if (filter == '초대받은 입찰') {
        return (r['invited'] as List? ?? []).contains(widget.workspace.orgId);
      }
      if (filter == '찜한 입찰') return favorites.contains(id);
      return filter == '전체' ||
          _status(r['effectiveStatus'] ?? r['status']) == filter;
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionIntro(
          title: heading,
          description: reviewing
              ? (buyer
                    ? '입찰을 열어 업체별 제안 금액과 평가 결과를 비교하세요.'
                    : '우리 회사가 준비하거나 제출한 제안서를 확인하세요.')
              : (buyer
                    ? '입찰별 제안서 접수 현황과 마감일을 확인하세요.'
                    : '공고를 열어 제출 조건을 확인하고 제안서를 작성하세요.'),
          action: reviewing
              ? null
              : buyer
              ? FilledButton.icon(
                  onPressed: () => _editor(null),
                  icon: const Icon(Icons.add),
                  label: const Text('입찰 작성'),
                )
              : _alertButton(),
        ),
        _sectionGap,
        _BidPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: TextField(
                  key: ValueKey('${widget.section}-search'),
                  decoration: const InputDecoration(
                    labelText: '입찰 검색',
                    hintText: '공고명, 발주 기업, 업무 분야',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => query = value.trim()),
                ),
              ),
              _gap,
              Wrap(
                spacing: 7,
                runSpacing: 3,
                children: [
                  for (final name in filters)
                    ChoiceChip(
                      label: Text(name),
                      selected: filter == name,
                      onSelected: (_) => setState(() => filter = name),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (!buyer && !reviewing && alertRows.isNotEmpty) ...[
          _gap,
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications_outlined),
            title: Text('새 입찰 알림 ${alertRows.length}건'),
            children: [
              for (final alert in alertRows.take(4))
                ListTile(
                  title: Text(_text(alert['title'])),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _load(_text(alert['rfpId'] ?? alert['id'])),
                ),
            ],
          ),
        ],
        _sectionGap,
        Text('입찰 목록 ${listed.length}건', style: _labelStyle),
        _gap,
        if (listed.isEmpty)
          _Notice(
            query.isNotEmpty || filter != '전체'
                ? '검색 조건에 맞는 입찰이 없습니다.'
                : reviewing
                ? '아직 확인할 입찰 기록이 없습니다.'
                : '아직 등록된 입찰이 없습니다.',
          ),
        if (listed.isNotEmpty)
          _TenderList(
            rfps: listed,
            buyer: buyer,
            note: (r) => !buyer && reviewing
                ? _status(
                    own
                        .where((o) => o['rfpId'] == r['id'])
                        .firstOrNull?['status'],
                  )
                : '',
            open: (r) => _load(_text(r['id'])),
          ),
      ],
    );
  }

  List<Widget> _detailBody(_Record data, bool favorite) {
    final r = _record(data['rfp']);
    final status = _text(r['status']);
    final id = _text(r['id']);
    final version = _int(r['version']);
    final rubric = _rows(r['rubric']), requirements = _rows(r['requirements']);
    final proposals = _rows(data['proposals']);
    final own = proposals
        .where((p) => p['operatorId'] == widget.workspace.orgId)
        .firstOrNull;
    final isOpen =
        status == 'open' && (_date(r['due'])?.isAfter(DateTime.now()) ?? false);
    final base = {'rfpId': id, 'version': version};
    final change = _record(own?['revisionRequest']);
    final resubmit =
        status != 'closed' &&
        (_date(change['due'])?.isAfter(DateTime.now()) ?? false);

    return [
      _gap,
      _Heading(_text(r['title'])),
      Wrap(
        spacing: 14,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _StatusLabel(_status(r['effectiveStatus'] ?? status)),
          if (_text(r['buyerName']).isNotEmpty)
            _MetaInfo(Icons.business_outlined, _text(r['buyerName'])),
          _MetaInfo(Icons.event_outlined, '마감 ${_dateLabel(r['due'])}'),
          _MetaInfo(
            r['visibility'] == 'invite'
                ? Icons.lock_outline
                : Icons.public_outlined,
            r['visibility'] == 'invite' ? '초대 전용' : '공개 공고',
          ),
        ],
      ),
      if (_text(r['description']).isNotEmpty) ...[
        _gap,
        SelectableText(_text(r['description'])),
      ],
      _sectionGap,
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (buyer && status == 'draft') ...[
            FilledButton(
              onPressed: busy
                  ? null
                  : () => _run('bids.publish', base, success: '입찰 접수를 시작했습니다.'),
              child: const Text('입찰 게시'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => _editor(r),
              child: const Text('초안 수정'),
            ),
          ],
          if (buyer && (status == 'draft' || isOpen))
            OutlinedButton.icon(
              onPressed: busy ? null : () => _invite(r),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('업체 추가 초대'),
            ),
          if (buyer && (status == 'open' || status == 'review'))
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () async {
                      final next = status == 'open' ? 'review' : 'closed';
                      final confirmed = await _confirm(
                        context,
                        next == 'review'
                            ? '접수를 마치고 심사를 시작할까요?'
                            : '이 입찰의 심사를 종료할까요?',
                        next == 'review' ? '심사 시작' : '심사 종료',
                      );
                      if (confirmed && mounted) {
                        await _run('bids.stage', {...base, 'status': next});
                      }
                    },
              child: Text(status == 'open' ? '심사 시작' : '심사 종료'),
            ),
          if (!buyer)
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => _run('bids.favorite', {
                      'rfpId': id,
                      'enabled': !favorite,
                    }),
              icon: Icon(favorite ? Icons.bookmark : Icons.bookmark_outline),
              label: Text(favorite ? '찜 해제' : '공고 찜하기'),
            ),
          if (buyer && (isOpen || r['effectiveStatus'] == 'review'))
            OutlinedButton.icon(
              onPressed: busy ? null : () => _ai('match', id),
              icon: const Icon(Icons.hub_outlined),
              label: const Text('AI 업체 매칭'),
            ),
          if (!buyer && (isOpen || r['effectiveStatus'] == 'review'))
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => widget.workspace.workPro
                        ? _ai('guidance', id)
                        : widget.navigate('billing'),
              icon: const Icon(Icons.tips_and_updates_outlined),
              label: Text(
                widget.workspace.workPro ? '입찰 준비 분석' : '입찰 준비 분석 · 업무 구독',
              ),
            ),
        ],
      ),
      if (_rows(r['files']).isNotEmpty) ...[
        _gap,
        const Text('발주 첨부자료', style: _labelStyle),
        ..._fileButtons(r, r),
      ],
      if (aiKind == 'match' || aiKind == 'guidance') _aiResult(),
      if (!buyer && (isOpen || own != null)) ...[
        _sectionGap,
        const Text('우리 회사 제안서', style: _labelStyle),
        _gap,
        if (own != null) ...[
          Text('${_status(own['status'])}  ·  버전 ${_int(own['version'])}'),
          if (own['price'] != null)
            Text(
              '제안 금액 ${_won(own['price'])}',
              style: const TextStyle(fontFeatures: _figures),
            ),
          if (_text(own['notes']).isNotEmpty) Text(_text(own['notes'])),
          ..._fileButtons(r, own),
          if (own['selected'] == true)
            Text(
              '우선 협의 업체로 선정되었습니다.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          if (change.isNotEmpty)
            Text('보완 요청 · ${change['text']} · 기한 ${_dateLabel(change['due'])}'),
          ..._historyControl(r, own),
          if ((isOpen || resubmit) && own['status'] == 'submitted')
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      final accepted = await _confirm(
                        context,
                        '현재 제출본을 철회할까요?',
                        '제출 철회',
                      );
                      if (accepted && mounted) {
                        await _run('bids.withdraw', {
                          'rfpId': id,
                          'version': own['version'],
                        });
                      }
                    },
              child: const Text('제출 철회'),
            ),
        ],
        if (isOpen || resubmit)
          FilledButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (_) =>
                          _ProposalEditor(act: act, rfp: r, existing: own),
                    );
                    if (ok == true && mounted) await _load(id);
                  },
            icon: const Icon(Icons.upload_file),
            label: Text(
              resubmit
                  ? '보완 제안서 제출'
                  : own == null
                  ? '제안서 작성'
                  : '제안서 수정',
            ),
          ),
      ],
      if (buyer && status != 'draft') ..._comparison(r, proposals),
      _sectionGap,
      _BidPanel(
        child: ExpansionTile(
          key: ValueKey('criteria-${r['id']}'),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          shape: const Border(),
          collapsedShape: const Border(),
          initiallyExpanded: status == 'draft' || (!buyer && own == null),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: const Text('평가기준과 배점', style: _labelStyle),
          subtitle: Text(
            '평가 기준 ${rubric.length}개 · 제출 항목 ${requirements.length}개',
          ),
          children: [
            for (final item in rubric)
              _Metric(
                label: _text(item['label']),
                score: _int(item['weight']),
                maximum: 100,
              ),
            if (requirements.isNotEmpty) ...[
              _gap,
              const Text('제출 항목', style: _labelStyle),
              _gap,
              for (final item in requirements)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    "${item['required'] == true ? '필수' : '선택'}  ·  ${_text(item['label'])}",
                  ),
                ),
            ],
          ],
        ),
      ),
      _sectionGap,
      ..._discussion(r, data),
    ];
  }

  Future<void> _ai(String type, String id, [String? operatorId]) async {
    if (type == 'evaluate') {
      final confirmed = await _confirm(
        context,
        widget.workspace.data['preview'] == true
            ? '예시 제출본과 배점으로 평가 결과를 볼까요?'
            : '제안서 PDF와 평가기준을 Google Cloud Vertex AI에 보내 분석할까요?',
        '분석 실행',
      );
      if (!confirmed || !mounted) return;
    }
    await _run(
      'ai.$type',
      {'rfpId': id, 'operatorId': ?operatorId},
      refresh: type == 'evaluate',
      result: (response) {
        ai = response;
        aiKind = type;
        aiOperator = operatorId;
      },
    );
  }

  Widget _aiResult([_Record? saved]) {
    final answer = saved ?? ai;
    if (answer == null) return const SizedBox.shrink();
    final kind = saved == null ? aiKind : 'evaluate';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          Theme.of(context).colorScheme.primary.withValues(alpha: .08),
          Theme.of(context).colorScheme.surface,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kind == 'match'
                ? 'AI 추천 업체'
                : kind == 'evaluate'
                ? 'AI 예비 평가'
                : '입찰 준비 분석',
            style: _labelStyle,
          ),
          _gap,
          if (_text(answer['summary']).isNotEmpty)
            SelectableText(_text(answer['summary'])),
          if (kind == 'match' && _rows(answer['matches']).isEmpty)
            const Text('현재 추천할 업체가 없습니다.'),
          if (kind == 'match' && answer['candidateCount'] != null)
            Text('공개 프로필 ${answer['candidateCount']}곳 분석'),
          for (final item in _rows(answer['matches']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${item['name']} · 적합도 ${item['score']}점'),
              subtitle: Text(_text(item['reason'])),
            ),
          for (final item in _rows(answer['tips']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_text(item['label'])),
              subtitle: Text(_text(item['advice'])),
            ),
          if (kind == 'evaluate') ...[
            Text(
              '예비 점수 ${answer['total']} / 100',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            for (final item in _rows(answer['criteria'])) ...[
              _gap,
              _Metric(
                label: _text(item['label']),
                score: _int(item['score']),
                maximum: _int(item['weight']),
              ),
              Text(
                '${item['page'] == null ? '근거 페이지 확인 필요' : '${item['fileName'] ?? '제안서'} ${item['page']}쪽'} · ${_text(item['reason'])}',
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _invite(_Record r) async {
    final ids = await showDialog<List<String>>(
      context: context,
      builder: (_) => _InvitePicker(
        workspace: widget.workspace,
        initial: (_record(r)['invited'] as List? ?? []).map(_text).toSet(),
        existingOnly: true,
      ),
    );
    if (ids != null && ids.isNotEmpty && mounted) {
      await _run('bids.invite', {
        'rfpId': r['id'],
        'version': r['version'],
        'operatorIds': ids,
      }, success: '선택한 업체를 초대했습니다.');
    }
  }

  List<Widget> _fileButtons(_Record r, _Record p, {int? revision}) => [
    for (final file in _rows(p['files']))
      TextButton.icon(
        onPressed: busy
            ? null
            : () => _run(
                'bids.download',
                {
                  'rfpId': r['id'],
                  if (p['operatorId'] != null) 'operatorId': p['operatorId'],
                  'revision': ?revision,
                  'fileId': file['id'],
                },
                refresh: false,
                result: (m) => savePdf(_text(m['name']), _text(m['base64'])),
              ),
        icon: const Icon(Icons.picture_as_pdf_outlined),
        label: Text(_text(file['name'])),
      ),
  ];

  List<Widget> _comparison(_Record r, List<_Record> proposals) {
    final submitted = proposals.where((p) => p['status'] != 'draft').toList();
    return [
      _sectionGap,
      _SectionIntro(
        title: '제안서 비교',
        compact: true,
        description: submitted.isEmpty
            ? '제출된 제안서가 여기에 표시됩니다.'
            : '제출 업체 ${submitted.length}곳 · 점수는 100점 만점입니다.',
        action: submitted.isEmpty
            ? null
            : OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => widget.workspace.workPro
                          ? _run(
                              'bids.export',
                              {'rfpId': r['id']},
                              refresh: false,
                              result: (m) => saveText(
                                _text(m['filename']),
                                _text(m['csv']),
                              ),
                            )
                          : widget.navigate('billing'),
                icon: const Icon(Icons.download),
                label: Text(
                  widget.workspace.workPro ? '심사 보고서 내보내기' : '보고서 내보내기 · 업무 구독',
                ),
              ),
      ),
      if (submitted.isNotEmpty) ...[
        if (AuroraStyle.isActive(context)) ...[
          _gap,
          _ProposalScoreChart(
            key: ValueKey(r['id']),
            proposals: submitted,
            showAi: widget.workspace.workPro,
          ),
        ],
        _gap,
        _ScoreComparison(
          key: const ValueKey('bid-score-comparison'),
          proposals: submitted,
          showAi: widget.workspace.workPro,
        ),
        _sectionGap,
        const Text('업체별 제안서', style: _labelStyle),
        const SizedBox(height: 5),
      ],
      for (final p in submitted)
        ExpansionTile(
          key: ValueKey('proposal-${r['id']}-${p['operatorId']}'),
          tilePadding: const EdgeInsets.symmetric(horizontal: 4),
          childrenPadding: const EdgeInsets.only(left: 4, right: 4, bottom: 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text(
            _text(p['operatorName']),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '제출 ${_dateLabel(p['submittedAt'])} · 버전 ${p['version']}',
          ),
          children: [
            if (_text(p['notes']).isNotEmpty) SelectableText(_text(p['notes'])),
            for (final req in _rows(r['requirements']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_text(req['label'])),
                subtitle: Text(_requirementSummary(req, p)),
              ),
            ..._fileButtons(r, p),
            ..._historyControl(r, p),
            if (r['selectedOperatorId'] == p['operatorId'])
              const Text('우선 협의 업체', style: _labelStyle),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if ((r['effectiveStatus'] ?? r['status']) == 'review') ...[
                  OutlinedButton(
                    onPressed: busy ? null : () => _revision(r, p),
                    child: const Text('보완 요청'),
                  ),
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final ok = await _confirm(
                              context,
                              '${p['operatorName']}을 우선 협의 업체로 선정하고 심사를 종료할까요?',
                              '선정 확정',
                            );
                            if (ok && mounted) {
                              await _run('bids.select', {
                                'rfpId': r['id'],
                                'operatorId': p['operatorId'],
                                'version': r['version'],
                              });
                            }
                          },
                    child: const Text('우선 협의 업체 선정'),
                  ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) =>
                                  _ReviewEditor(act: act, rfp: r, proposal: p),
                            );
                            if (ok == true && mounted) {
                              await _load(_text(r['id']));
                            }
                          },
                    child: const Text('심사 점수 입력'),
                  ),
                ],
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => widget.workspace.workPro
                            ? _ai(
                                'evaluate',
                                _text(r['id']),
                                _text(p['operatorId']),
                              )
                            : widget.navigate('billing'),
                  child: Text(
                    widget.workspace.workPro ? 'AI 예비 평가' : 'AI 예비 평가 · 업무 구독',
                  ),
                ),
              ],
            ),
            if (_record(p['assessment']).isNotEmpty) ...[
              _gap,
              const Text('심사위원 최종 점수', style: _labelStyle),
              for (final item in _rows(r['rubric']))
                _Metric(
                  label: _text(item['label']),
                  score: _int(
                    _record(_record(p['assessment'])['scores'])[item['id']],
                  ),
                  maximum: _int(item['weight']),
                ),
              if (_text(_record(p['assessment'])['notes']).isNotEmpty)
                Text(_text(_record(p['assessment'])['notes'])),
            ],
            if (widget.workspace.workPro &&
                aiKind == 'evaluate' &&
                aiOperator == _text(p['operatorId']))
              _aiResult()
            else if (widget.workspace.workPro &&
                _record(p['aiEvaluation']).isNotEmpty)
              _aiResult(_record(p['aiEvaluation'])),
          ],
        ),
    ];
  }

  List<Widget> _historyControl(_Record r, _Record p) => [
    if (_int(p['revision']) > 0)
      TextButton.icon(
        icon: const Icon(Icons.history),
        label: const Text('제출본 기록'),
        onPressed: busy
            ? null
            : () async {
                final response = await showDialog<_Record>(
                  context: context,
                  builder: (_) =>
                      _RevisionArchive(act: act, rfp: r, proposal: p),
                );
                if (!mounted || response == null) return;
                await _run(
                  'bids.download',
                  response,
                  refresh: false,
                  result: (m) => savePdf(_text(m['name']), _text(m['base64'])),
                );
              },
      ),
  ];

  Future<void> _revision(_Record r, _Record p) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const _MessageEditor(label: '보완 요청'),
    );
    if (!mounted || text == null) return;
    final today = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(today.year + 3),
      initialDate: today.add(const Duration(days: 3)),
      helpText: '보완 마감일 (한국 시간)',
      confirmText: '기한 설정',
      cancelText: '취소',
    );
    if (!mounted || date == null) return;
    await _run('bids.requestRevision', {
      'rfpId': r['id'],
      'operatorId': p['operatorId'],
      'version': p['version'],
      'text': text,
      'due': DateTime.utc(
        date.year,
        date.month,
        date.day,
        14,
        59,
        59,
      ).toIso8601String(),
    });
  }

  List<Widget> _discussion(_Record r, _Record data) => [
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('입찰 질의응답', style: _labelStyle),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_rows(data['questions']).isEmpty) const Text('등록된 질문이 없습니다.'),
        for (final q in _rows(data['questions']))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${q['visibility'] == 'private' ? '비공개 · ' : ''}${_text(q['text'])}',
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_text(q['answer']).isNotEmpty) Text('답변 · ${q['answer']}'),
                if (buyer &&
                    _text(q['answer']).isEmpty &&
                    r['status'] != 'closed')
                  TextButton(
                    onPressed: busy ? null : () => _ask(r, q['id']),
                    child: const Text('답변 작성'),
                  ),
              ],
            ),
          ),
        if (!buyer && (r['effectiveStatus'] ?? r['status']) == 'open')
          TextButton.icon(
            onPressed: busy ? null : () => _ask(r, null),
            icon: const Icon(Icons.add_comment_outlined),
            label: const Text('질문 등록'),
          ),
      ],
    ),
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('변경 이력', style: _labelStyle),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_rows(data['history']).isEmpty) const Text('기록된 변경 사항이 없습니다.'),
        for (final h in _rows(data['history']))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_text(h['summary'])),
            subtitle: Text(_dateLabel(h['at'] ?? h['createdAt'])),
          ),
      ],
    ),
  ];

  Future<void> _ask(_Record r, dynamic questionId) async {
    final answer = questionId != null;
    var visibility = 'private';
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _MessageEditor(
        label: answer ? '답변' : '질문',
        onVisibility: answer ? null : (v) => visibility = v,
      ),
    );
    if (text != null && mounted) {
      await _run(answer ? 'bids.answer' : 'bids.question', {
        'rfpId': r['id'],
        if (answer) 'questionId': questionId else 'visibility': visibility,
        'text': text,
      });
    }
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: Theme.of(
        context,
      ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.onRetry});
  final String text;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: const Text('다시 불러오기')),
      ],
    ),
  );
}

class _SectionIntro extends StatelessWidget {
  const _SectionIntro({
    required this.title,
    required this.description,
    this.action,
    this.compact = false,
  });
  final String title, description;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact) Text(title, style: _labelStyle) else _Heading(title),
        if (compact) const SizedBox(height: 4),
        Text(
          description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (action == null) return copy;
        if (box.maxWidth >= 630) {
          return Row(
            children: [
              Expanded(child: copy),
              const SizedBox(width: 18),
              action!,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [copy, _gap, action!],
        );
      },
    );
  }
}

ShapeBorder _panelShape(BuildContext context) {
  final theme = Theme.of(context);
  return theme.cardTheme.shape ??
      RoundedRectangleBorder(
        side: BorderSide(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      );
}

class _BidPanel extends StatelessWidget {
  const _BidPanel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: _panelShape(context),
      ),
      child: child,
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = text == '심사 중' || text == '접수 중';
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: active
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          text,
          style: theme.textTheme.labelMedium?.copyWith(
            color: active ? colors.onPrimaryContainer : colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _MetaInfo extends StatelessWidget {
  const _MetaInfo(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: _figures,
            ),
          ),
        ),
      ],
    );
  }
}

class _TenderList extends StatelessWidget {
  const _TenderList({
    required this.rfps,
    required this.buyer,
    required this.note,
    required this.open,
  });
  final List<_Record> rfps;
  final bool buyer;
  final String Function(_Record) note;
  final void Function(_Record) open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textSize = MediaQuery.textScalerOf(context).scale(14) / 14;
    final dates = theme.textTheme.bodyMedium?.copyWith(fontFeatures: _figures);
    final label = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final title = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 650 * textSize;
        Widget columns(
          Widget name,
          Widget state,
          Widget deadline,
          Widget activity,
          Widget end,
        ) => Row(
          children: [
            Expanded(flex: 5, child: name),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: Align(alignment: Alignment.centerLeft, child: state),
            ),
            Expanded(flex: 2, child: deadline),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: activity),
            SizedBox(width: 22, child: end),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              ColoredBox(
                color: theme.colorScheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: columns(
                    Text('공고명', style: label),
                    Text('상태', style: label),
                    Text('마감일', style: label),
                    Text(buyer ? '제안 접수' : '발주 기업', style: label),
                    const SizedBox.shrink(),
                  ),
                ),
              ),
            for (final r in rfps) ...[
              const Divider(height: 1),
              Builder(
                builder: (context) {
                  final status = _StatusLabel(
                    _status(r['effectiveStatus'] ?? r['status']),
                  );
                  final name = Text(_text(r['title']), style: title);
                  final opportunity = _text(r['category']);
                  final activity = buyer
                      ? (r['submittedCount'] == null
                            ? '미집계'
                            : "${r['submittedCount']}건")
                      : _text(r['buyerName']);
                  final ownStatus = note(r);
                  final secondary = [
                    opportunity,
                    if (ownStatus.isNotEmpty) '내 제안 · $ownStatus',
                  ].where((t) => t.isNotEmpty).join('  ·  ');
                  final arrow = Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  );
                  final deadline = _dateLabel(r['due']);
                  return InkWell(
                    onTap: () => open(r),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: wide ? 14 : 4,
                        vertical: 15,
                      ),
                      child: wide
                          ? columns(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  name,
                                  if (secondary.isNotEmpty)
                                    Text(secondary, style: label),
                                ],
                              ),
                              status,
                              Text(deadline, style: dates),
                              Text(activity, style: dates),
                              arrow,
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    status,
                                    const SizedBox(width: 8),
                                    if (secondary.isNotEmpty)
                                      Expanded(
                                        child: Text(secondary, style: label),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(child: name),
                                    const SizedBox(width: 6),
                                    arrow,
                                  ],
                                ),
                                const SizedBox(height: 7),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    _MetaInfo(
                                      Icons.event_outlined,
                                      '마감 $deadline',
                                    ),
                                    if (activity.isNotEmpty)
                                      _MetaInfo(
                                        buyer
                                            ? Icons.description_outlined
                                            : Icons.business_outlined,
                                        buyer ? '제안 $activity' : activity,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                    ),
                  );
                },
              ),
            ],
            const Divider(height: 1),
          ],
        );
      },
    );
  }
}

class _ProposalScoreChart extends StatefulWidget {
  const _ProposalScoreChart({
    required this.proposals,
    required this.showAi,
    super.key,
  });
  final List<_Record> proposals;
  final bool showAi;
  @override
  State<_ProposalScoreChart> createState() => _ProposalScoreChartState();
}

class _ProposalScoreChartState extends State<_ProposalScoreChart> {
  bool _ai = false;

  @override
  Widget build(BuildContext context) {
    final ai = widget.showAi && _ai;
    return AuroraDataChart(
      title: '업체별 평가 점수',
      unit: '점',
      missing: ai ? '미분석' : '미평가',
      caption: ai
          ? '제안서와 평가 기준으로 산출한 AI 예비 점수입니다.'
          : '심사위원이 배점 기준에 따라 기록한 최종 점수입니다.',
      cool: ai,
      controls: widget.showAi
          ? Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final option in [false, true])
                  ChoiceChip(
                    label: Text(option ? 'AI 예비 평가' : '심사위원 평가'),
                    selected: ai == option,
                    onSelected: (_) => setState(() => _ai = option),
                  ),
              ],
            )
          : null,
      rows: [
        for (final p in widget.proposals)
          (
            label: _text(p['operatorName']),
            value: num.tryParse(
              _text(_record(p[ai ? 'aiEvaluation' : 'assessment'])['total']),
            ),
          ),
      ],
    );
  }
}

class _ScoreComparison extends StatelessWidget {
  const _ScoreComparison({
    super.key,
    required this.proposals,
    required this.showAi,
  });
  final List<_Record> proposals;
  final bool showAi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = theme.textTheme.labelMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final value = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
      fontFeatures: _figures,
    );
    final title = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return Material(
      color: colors.surface,
      shape: _panelShape(context),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final wide =
              bounds.maxWidth >=
              640 * MediaQuery.textScalerOf(context).scale(14) / 14;
          Widget score(_Record p, bool isFinal) {
            if (!isFinal && !showAi) return Text('구독 시 확인', style: label);
            final points = _record(
              p[isFinal ? 'assessment' : 'aiEvaluation'],
            )['total'];
            return Text(
              _score(points, isFinal ? '미평가' : '미분석'),
              style: points == null
                  ? label
                  : value?.copyWith(
                      color: isFinal ? colors.primary : colors.onSurface,
                      fontWeight: isFinal ? FontWeight.w700 : FontWeight.w600,
                    ),
            );
          }

          if (wide) {
            return SizedBox(
              width: double.infinity,
              child: DataTable(
                horizontalMargin: 18,
                columnSpacing: 16,
                headingRowHeight: 44,
                dataRowMinHeight: 54,
                dataRowMaxHeight: double.infinity,
                headingRowColor: WidgetStatePropertyAll(
                  colors.surfaceContainerLow,
                ),
                headingTextStyle: label,
                dividerThickness: 1,
                columns: const [
                  DataColumn(
                    label: Text('운영기업'),
                    columnWidth: FlexColumnWidth(3),
                  ),
                  DataColumn(
                    label: Text('제안 금액'),
                    columnWidth: FlexColumnWidth(2),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text('AI 예비 점수'),
                    columnWidth: FlexColumnWidth(1.7),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text('최종 점수'),
                    columnWidth: FlexColumnWidth(1.5),
                    numeric: true,
                  ),
                ],
                rows: [
                  for (final p in proposals)
                    DataRow(
                      cells: [
                        DataCell(
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(_text(p['operatorName']), style: title),
                          ),
                        ),
                        DataCell(Text(_won(p['price']), style: value)),
                        DataCell(score(p, false)),
                        DataCell(score(p, true)),
                      ],
                    ),
                ],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, p) in proposals.indexed) ...[
                if (index > 0) Divider(height: 1, color: colors.outlineVariant),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_text(p['operatorName']), style: title),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('제안 금액', style: label),
                          Text(_won(p['price']), style: value),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final isFinal in [false, true])
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isFinal ? '최종 점수' : 'AI 예비 점수',
                                    style: label,
                                  ),
                                  const SizedBox(height: 3),
                                  score(p, isFinal),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.score,
    required this.maximum,
  });
  final String label;
  final int score, maximum;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 8),
            Text(
              '$score / $maximum',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: maximum > 0 ? (score / maximum).clamp(0, 1).toDouble() : 0,
          color: Theme.of(context).colorScheme.primary,
          backgroundColor: Theme.of(
            context,
          ).colorScheme.primary.withValues(alpha: .14),
          minHeight: 3,
          semanticsLabel: label,
        ),
      ],
    ),
  );
}

class _DialogBody extends StatelessWidget {
  const _DialogBody({
    required this.title,
    required this.body,
    required this.actions,
    this.busy = false,
    this.error,
  });
  final String title;
  final Widget body;
  final List<Widget> actions;
  final bool busy;
  final String? error;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(title, style: _labelStyle)),
                  IconButton(
                    tooltip: '닫기',
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (busy) const LinearProgressIndicator(),
              _gap,
              Flexible(child: SingleChildScrollView(child: body)),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              _gap,
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 6,
                runSpacing: 4,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<bool> _confirm(BuildContext context, String title, String action) =>
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ).then((v) => v == true);

class _MessageEditor extends StatefulWidget {
  const _MessageEditor({required this.label, this.onVisibility});
  final String label;
  final ValueChanged<String>? onVisibility;
  @override
  State<_MessageEditor> createState() => _MessageEditorState();
}

class _MessageEditorState extends State<_MessageEditor> {
  String value = '';
  bool disclose = false;
  @override
  Widget build(BuildContext context) => _DialogBody(
    title: '${widget.label} 작성',
    body: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          autofocus: true,
          maxLines: 4,
          maxLength: 1500,
          decoration: InputDecoration(labelText: widget.label),
          onChanged: (s) => setState(() => value = s.trim()),
        ),
        if (widget.onVisibility != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('답변 후 참여사에 공개'),
            subtitle: Text(
              disclose
                  ? '질문과 답변을 이 입찰의 다른 참여사도 볼 수 있습니다.'
                  : '발주 기업과 우리 회사만 볼 수 있습니다.',
            ),
            value: disclose,
            onChanged: (v) {
              setState(() => disclose = v);
              widget.onVisibility!(v ? 'public' : 'private');
            },
          ),
      ],
    ),
    actions: [
      FilledButton(
        onPressed: value.isEmpty ? null : () => Navigator.pop(context, value),
        child: const Text('등록'),
      ),
    ],
  );
}

class _CriterionField {
  _CriterionField(this.id, String title, String points)
    : label = TextEditingController(text: title),
      weight = TextEditingController(text: points);
  final String id;
  final TextEditingController label, weight;
  void dispose() {
    label.dispose();
    weight.dispose();
  }
}

class _RequirementField {
  _RequirementField(this.id, String title, this.required, [this.kind = 'text'])
    : label = TextEditingController(text: title);
  final String id;
  final TextEditingController label;
  bool required;
  String kind;
}

class _RfpEditor extends StatefulWidget {
  const _RfpEditor({required this.workspace, this.rfp, this.preselected});
  final Workspace workspace;
  final _Record? rfp;
  final String? preselected;
  @override
  State<_RfpEditor> createState() => _RfpEditorState();
}

class _RfpEditorState extends State<_RfpEditor> {
  final title = TextEditingController(),
      description = TextEditingController(),
      category = TextEditingController();
  late final List<_CriterionField> rubric;
  late final List<_RequirementField> requirements;
  final Set<String> invites = {};
  ({String name, String base64})? brief;
  DateTime? due;
  String sector = 'private', visibility = 'public';
  String? error;
  bool busy = false;
  int serial = 0;
  String _id(String type) =>
      '${type}_${DateTime.now().microsecondsSinceEpoch}_${serial++}';
  @override
  void initState() {
    super.initState();
    final r = widget.rfp;
    title.text = _text(r?['title']);
    description.text = _text(r?['description']);
    category.text = _text(r?['category'] ?? 'HR BPO');
    if (r != null) {
      final instant = _date(r['due'])?.toUtc().add(const Duration(hours: 9));
      if (instant != null) {
        due = DateTime(instant.year, instant.month, instant.day);
      }
      sector = _text(r['sector']);
      visibility = _text(r['visibility']);
      invites.addAll((r['invited'] as List? ?? []).map(_text));
    }
    if (widget.preselected?.isNotEmpty == true) {
      invites.add(widget.preselected!);
      visibility = 'invite';
    }
    rubric = r == null
        ? [
            _CriterionField('staff', '운영 인력 계획', '40'),
            _CriterionField('experience', '유사 운영 실적', '35'),
            _CriterionField('cost', '비용과 별도 조건', '25'),
          ]
        : _rows(r['rubric'])
              .map(
                (e) => _CriterionField(
                  _text(e['id']),
                  _text(e['label']),
                  _text(e['weight']),
                ),
              )
              .toList();
    requirements = _rows(r?['requirements'])
        .map(
          (e) => _RequirementField(
            _text(e['id']),
            _text(e['label']),
            e['required'] == true,
            _text(e['kind'] ?? 'text'),
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    category.dispose();
    for (final e in rubric) {
      e.dispose();
    }
    for (final e in requirements) {
      e.label.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final weights = rubric.map((e) => int.tryParse(e.weight.text.trim()) ?? 0);
    if (title.text.trim().isEmpty ||
        description.text.trim().isEmpty ||
        category.text.trim().isEmpty ||
        due == null) {
      setState(() => error = '공고명, 업무 범위, 분야와 마감일을 입력해 주세요.');
      return;
    }
    if (rubric.any((e) => e.label.text.trim().isEmpty) ||
        weights.any((n) => n <= 0) ||
        weights.fold<int>(0, (a, b) => a + b) != 100) {
      setState(() => error = '평가 항목마다 이름과 배점을 입력하고 합계를 100점으로 맞춰 주세요.');
      return;
    }
    if (requirements.any((e) => e.label.text.trim().isEmpty)) {
      setState(() => error = '제출 항목 이름을 입력해 주세요.');
      return;
    }
    if (visibility == 'invite' && invites.isEmpty) {
      setState(() => error = '초대 전용 입찰에 참여할 업체를 선택해 주세요.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = widget.rfp;
      final result = _record(
        await widget.workspace.act(r == null ? 'bids.create' : 'bids.update', {
          if (r != null) 'rfpId': r['id'],
          if (r != null) 'version': r['version'],
          'title': title.text.trim(),
          'description': description.text.trim(),
          'category': category.text.trim(),
          'sector': sector,
          'visibility': visibility,
          'due': DateTime.utc(
            due!.year,
            due!.month,
            due!.day,
            14,
            59,
            59,
          ).toIso8601String(),
          'invited': invites.toList(),
          if (brief != null)
            'files': [
              {'name': brief!.name, 'base64': brief!.base64},
            ],
          'rubric': [
            for (final e in rubric)
              {
                'id': e.id,
                'label': e.label.text.trim(),
                'weight': int.parse(e.weight.text.trim()),
              },
          ],
          'requirements': [
            for (final e in requirements)
              {
                'id': e.id,
                'label': e.label.text.trim(),
                'required': e.required,
                'kind': e.kind,
              },
          ],
        }),
      );
      if (mounted) {
        Navigator.pop(
          context,
          _text(result['rfpId'] ?? result['id'] ?? r?['id']),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _error(e);
          busy = false;
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final today = DateTime.now(), old = due;
    final first = DateTime(today.year, today.month, today.day);
    final value = await showDatePicker(
      context: context,
      initialDate: old != null && !old.isBefore(first)
          ? old
          : first.add(const Duration(days: 7)),
      firstDate: first,
      lastDate: DateTime(today.year + 5),
      helpText: '접수 마감일',
      confirmText: '선택',
      cancelText: '취소',
    );
    if (value != null && mounted) setState(() => due = value);
  }

  @override
  Widget build(BuildContext context) {
    final dir = _record(widget.workspace.data['directory']);
    final known = {
      for (final e in [..._rows(dir['operators']), ..._rows(dir['favorites'])])
        _text(e['id']): _text(e['name']),
    };
    return _DialogBody(
      title: widget.rfp == null ? '입찰 작성' : '입찰 초안 수정',
      busy: busy,
      error: error,
      actions: [
        FilledButton.icon(
          onPressed: busy ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: const Text('초안 저장'),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: title,
            decoration: const InputDecoration(labelText: '공고명'),
            maxLength: 120,
          ),
          _gap,
          TextField(
            controller: description,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(labelText: '업무 범위 및 운영 조건'),
          ),
          _gap,
          TextField(
            controller: category,
            decoration: const InputDecoration(labelText: '업무 분야'),
          ),
          _gap,
          OutlinedButton.icon(
            onPressed: busy ? null : _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(
              due == null
                  ? '마감일 선택 (한국 시간)'
                  : '마감 ${due!.year}.${due!.month}.${due!.day} 23:59 (한국 시간)',
            ),
          ),
          _gap,
          Wrap(
            spacing: 8,
            children: [
              for (final entry in {
                'private': '민간 입찰',
                'public': '공공 입찰',
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: sector == entry.key,
                  onSelected: (_) => setState(() => sector = entry.key),
                ),
            ],
          ),
          _gap,
          Wrap(
            spacing: 8,
            children: [
              for (final entry in {
                'public': '공개 공고',
                'invite': '초대 전용',
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: visibility == entry.key,
                  onSelected: (_) => setState(() => visibility = entry.key),
                ),
            ],
          ),
          _sectionGap,
          const Text('평가기준과 배점', style: _labelStyle),
          _gap,
          for (final field in rubric)
            Padding(
              key: ObjectKey(field),
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: field.label,
                      readOnly: {
                        'staff',
                        'experience',
                        'cost',
                      }.contains(field.id),
                      decoration: const InputDecoration(labelText: '평가 항목'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 65,
                    child: TextField(
                      controller: field.weight,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: '배점'),
                    ),
                  ),
                  if (!{'staff', 'experience', 'cost'}.contains(field.id))
                    IconButton(
                      tooltip: '평가 항목 삭제',
                      onPressed: () => setState(() {
                        rubric.remove(field);
                        field.dispose();
                      }),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  '합계 ${rubric.fold<int>(0, (s, e) => s + _int(e.weight.text))} / 100점',
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(
                  () => rubric.add(_CriterionField(_id('criterion'), '', '0')),
                ),
                icon: const Icon(Icons.add),
                label: const Text('항목 추가'),
              ),
            ],
          ),
          _sectionGap,
          const Text('발주 첨부자료', style: _labelStyle),
          if (brief != null)
            Text(brief!.name)
          else
            for (final f in _rows(widget.rfp?['files'])) Text(_text(f['name'])),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () async {
                    try {
                      final chosen = await pickPdf();
                      if (chosen != null && mounted) {
                        setState(() => brief = chosen);
                      }
                    } catch (e) {
                      if (mounted) setState(() => error = _error(e));
                    }
                  },
            icon: const Icon(Icons.attach_file),
            label: const Text('발주 PDF 선택'),
          ),
          _sectionGap,
          const Text('초대할 운영기업', style: _labelStyle),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final id in invites)
                InputChip(
                  label: Text(known[id] ?? id),
                  onDeleted: () => setState(() => invites.remove(id)),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(
                  () => invites.addAll(
                    (dir['favoriteIds'] as List? ?? []).map(_text),
                  ),
                ),
                icon: const Icon(Icons.bookmarks_outlined),
                label: const Text('찜 업체 가져오기'),
              ),
              TextButton.icon(
                onPressed: () async {
                  final ids = await showDialog<List<String>>(
                    context: context,
                    builder: (_) => _InvitePicker(
                      workspace: widget.workspace,
                      initial: invites,
                      existingOnly: false,
                    ),
                  );
                  if (ids != null && mounted) {
                    setState(
                      () => invites
                        ..clear()
                        ..addAll(ids),
                    );
                  }
                },
                icon: const Icon(Icons.add),
                label: const Text('업체 선택'),
              ),
            ],
          ),
          _sectionGap,
          const Text('제출 항목', style: _labelStyle),
          _gap,
          for (final item in requirements)
            Padding(
              key: ObjectKey(item),
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: item.label,
                          decoration: const InputDecoration(
                            labelText: '제출 항목 이름',
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '제출 항목 삭제',
                        onPressed: () => setState(() {
                          requirements.remove(item);
                          item.label.dispose();
                        }),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('PDF 증빙'),
                        selected: item.kind == 'pdf',
                        onSelected: (yes) =>
                            setState(() => item.kind = yes ? 'pdf' : 'text'),
                      ),
                      FilterChip(
                        label: const Text('필수 제출'),
                        selected: item.required,
                        onSelected: (v) => setState(() => item.required = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          TextButton.icon(
            onPressed: () => setState(
              () => requirements.add(
                _RequirementField(_id('requirement'), '', true),
              ),
            ),
            icon: const Icon(Icons.add),
            label: const Text('제출 항목 추가'),
          ),
        ],
      ),
    );
  }
}

class _InvitePicker extends StatefulWidget {
  const _InvitePicker({
    required this.workspace,
    required this.initial,
    required this.existingOnly,
  });
  final Workspace workspace;
  final Set<String> initial;
  final bool existingOnly;
  @override
  State<_InvitePicker> createState() => _InvitePickerState();
}

class _InvitePickerState extends State<_InvitePicker> {
  String query = '';
  late final chosen = widget.existingOnly
      ? <String>{}
      : Set<String>.of(widget.initial);
  List<_Record> found = [];
  late String? after =
      _record(widget.workspace.data['directory'])['nextCursor'] as String?;
  String? error;
  bool searching = false;
  Future<void> _lookup() async {
    if (query.trim().isEmpty || searching) return;
    setState(() {
      searching = true;
      error = null;
    });
    try {
      final result = _record(
        await widget.workspace.act('bids.lookupOperator', {
          'operatorId': query.trim(),
        }),
      );
      if (mounted) {
        setState(
          () => found.add({'id': result['operatorId'], 'name': result['name']}),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Future<void> _search() async {
    setState(() {
      searching = true;
      error = null;
    });
    try {
      final result = _record(
        await widget.workspace.act('directory.search', {
          if (after != null) 'after': after,
        }),
      );
      if (mounted) {
        setState(() {
          found.addAll(_rows(result['operators']));
          after = result['nextCursor'] as String?;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dir = _record(widget.workspace.data['directory']);
    final all = {
      for (final e in [
        ..._rows(dir['operators']),
        ..._rows(dir['favorites']),
        ...found,
      ])
        _text(e['id']): e,
    };
    final choices = all.values
        .where(
          (e) => '${e['name']} ${e['id']}'.toLowerCase().contains(
            query.trim().toLowerCase(),
          ),
        )
        .toList();
    return _DialogBody(
      title: '초대할 운영기업 선택',
      error: error,
      busy: searching,
      actions: [
        FilledButton(
          onPressed: searching || (widget.existingOnly && chosen.isEmpty)
              ? null
              : () => Navigator.pop(context, chosen.toList()),
          child: Text('${chosen.length}곳 선택'),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            decoration: InputDecoration(
              labelText: '업체명 또는 기업 ID',
              suffixIcon: IconButton(
                tooltip: '기업 ID로 직접 찾기',
                onPressed: searching || query.trim().isEmpty ? null : _lookup,
                icon: const Icon(Icons.search),
              ),
            ),
            onChanged: (s) => setState(() => query = s),
            onSubmitted: (_) => _lookup(),
          ),
          TextButton.icon(
            onPressed: () => setState(
              () => chosen.addAll(
                (dir['favoriteIds'] as List? ?? [])
                    .map(_text)
                    .where(
                      (id) =>
                          !widget.existingOnly || !widget.initial.contains(id),
                    ),
              ),
            ),
            icon: const Icon(Icons.bookmarks_outlined),
            label: const Text('찜 업체 가져오기'),
          ),
          if (after != null)
            TextButton(
              onPressed: searching ? null : _search,
              child: const Text('업체 목록 더 보기'),
            ),
          if (choices.isEmpty)
            const Text('일치하는 업체가 없습니다. 직접 초대는 운영기업의 기업 ID를 입력해 찾을 수 있습니다.'),
          for (final company in choices)
            Builder(
              builder: (_) {
                final id = _text(company['id']);
                final exists =
                    widget.existingOnly && widget.initial.contains(id);
                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_text(company['name'])),
                  subtitle: exists ? const Text('이미 초대됨') : null,
                  value: exists || chosen.contains(id),
                  onChanged: exists
                      ? null
                      : (v) => setState(() {
                          if (v == true) {
                            chosen.add(id);
                          } else {
                            chosen.remove(id);
                          }
                        }),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ProposalEditor extends StatefulWidget {
  const _ProposalEditor({
    required this.act,
    required this.rfp,
    required this.existing,
  });
  final _Action act;
  final _Record rfp;
  final _Record? existing;
  @override
  State<_ProposalEditor> createState() => _ProposalEditorState();
}

class _ProposalEditorState extends State<_ProposalEditor> {
  final notes = TextEditingController(), price = TextEditingController();
  final answers = <String, TextEditingController>{};
  final files = <({String name, String base64})>[];
  final linked = <String, String>{};
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final current = widget.existing ?? {}, draft = _record(current['draft']);
    final p = draft.isNotEmpty ? draft : current;
    notes.text = _text(p['notes']);
    price.text = _text(p['price']);
    for (final req in _rows(widget.rfp['requirements'])) {
      final id = _text(req['id']);
      answers[id] = TextEditingController(
        text: _text(_record(p['answers'])[id]),
      );
    }
  }

  @override
  void dispose() {
    notes.dispose();
    price.dispose();
    for (final c in answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _attach([String? requirementId]) async {
    try {
      final file = await pickPdf();
      if (file == null || !mounted) return;
      if (file.base64.isEmpty || file.base64.length > 5592408) {
        setState(() => error = '4MB 이하의 PDF를 선택하세요.');
        return;
      }
      setState(() {
        error = null;
        files.removeWhere((f) => f.name == file.name);
        files.add(file);
        linked.remove(file.name);
        if (requirementId != null) linked[file.name] = requirementId;
      });
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    }
  }

  Future<void> _save(bool submit) async {
    final reqs = _rows(widget.rfp['requirements']);
    if (submit &&
        reqs.any(
          (r) =>
              r['required'] == true &&
              (r['kind'] == 'pdf'
                  ? !(files.isNotEmpty
                        ? files.any((f) => linked[f.name] == r['id'])
                        : _rows(
                            widget.existing?['files'],
                          ).any((f) => f['requirementId'] == r['id']))
                  : (answers[_text(r['id'])]?.text.trim() ?? '').isEmpty),
        )) {
      setState(() => error = '필수 항목의 답변 또는 지정된 PDF 증빙을 첨부해 주세요.');
      return;
    }
    if (!submit && files.isNotEmpty) {
      setState(
        () => error = 'PDF는 제출할 때 저장됩니다. 첨부를 해제하면 작성한 내용을 초안으로 저장할 수 있습니다.',
      );
      return;
    }
    if (files.length > 4) {
      setState(() => error = 'PDF는 최대 4개까지 제출할 수 있습니다.');
      return;
    }
    if (submit &&
        files.isEmpty &&
        _rows(widget.existing?['files']).isEmpty &&
        notes.text.trim().isEmpty &&
        answers.values.every((f) => f.text.trim().isEmpty)) {
      setState(() => error = '제안 내용을 작성하거나 PDF를 첨부해 주세요.');
      return;
    }
    final amount = int.tryParse(price.text.trim());
    if (price.text.isNotEmpty && amount == null) {
      setState(() => error = '금액을 원 단위 숫자로 입력해 주세요.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.act(submit ? 'bids.submit' : 'bids.draft', {
        'rfpId': widget.rfp['id'],
        'version': _int(widget.existing?['version']),
        'notes': notes.text.trim(),
        'price': ?amount,
        'answers': {
          for (final e in answers.entries) e.key: e.value.text.trim(),
        },
        if (submit)
          'files': [
            for (final f in files)
              {
                'name': f.name,
                'base64': f.base64,
                if (linked[f.name] != null) 'requirementId': linked[f.name],
              },
          ],
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = _error(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => _DialogBody(
    title: '제안서 작성',
    busy: busy,
    error: error,
    actions: [
      TextButton(
        onPressed: busy ? null : () => _save(false),
        child: const Text('초안 저장'),
      ),
      FilledButton.icon(
        onPressed: busy ? null : () => _save(true),
        icon: const Icon(Icons.send_outlined),
        label: const Text('제안서 제출'),
      ),
    ],
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_text(widget.rfp['title']), style: _labelStyle),
        _gap,
        for (final r in _rows(widget.rfp['requirements']))
          if (r['kind'] == 'pdf')
            OutlinedButton.icon(
              onPressed: busy ? null : () => _attach(_text(r['id'])),
              icon: const Icon(Icons.attachment),
              label: Text(
                '${r['label']} PDF${r['required'] == true ? ' (필수)' : ''}',
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: answers[_text(r['id'])],
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText:
                      '${r['label']}${r['required'] == true ? ' (필수)' : ''}',
                ),
              ),
            ),
        TextField(
          controller: notes,
          minLines: 2,
          maxLines: 6,
          decoration: const InputDecoration(labelText: '운영 계획 및 제안 요약'),
        ),
        _gap,
        TextField(
          controller: price,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: '제안 금액 (선택)',
            suffixText: '원',
          ),
        ),
        _sectionGap,
        const Text('제안서 PDF', style: _labelStyle),
        _gap,
        if (_rows(widget.existing?['files']).isNotEmpty)
          Text(
            '기존 제출 파일 · ${_rows(widget.existing?['files']).map((f) => f['name']).join(', ')}\n새 PDF를 첨부하면 기존 첨부 파일을 교체합니다.',
          ),
        for (final file in files)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(file.name),
            trailing: IconButton(
              tooltip: '첨부 해제',
              onPressed: () => setState(() => files.remove(file)),
              icon: const Icon(Icons.close),
            ),
          ),
        OutlinedButton.icon(
          onPressed: busy ? null : () => _attach(),
          icon: const Icon(Icons.attach_file),
          label: const Text('PDF 첨부 · 최대 4MB'),
        ),
        const Text('파일은 제안서를 제출할 때 저장됩니다.'),
      ],
    ),
  );
}

class _ReviewEditor extends StatefulWidget {
  const _ReviewEditor({
    required this.act,
    required this.rfp,
    required this.proposal,
  });
  final _Action act;
  final _Record rfp, proposal;
  @override
  State<_ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<_ReviewEditor> {
  final fields = <String, TextEditingController>{};
  final notes = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final assessment = _record(widget.proposal['assessment']);
    notes.text = _text(assessment['notes']);
    for (final item in _rows(widget.rfp['rubric'])) {
      final id = _text(item['id']);
      fields[id] = TextEditingController(
        text: _text(_record(assessment['scores'])[id]),
      );
    }
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final scores = <String, int>{};
    for (final r in _rows(widget.rfp['rubric'])) {
      final id = _text(r['id']), value = int.tryParse(fields[id]?.text ?? '');
      if (value == null || value < 0 || value > _int(r['weight'])) {
        setState(
          () => error = '${r['label']} 점수를 0부터 ${r['weight']} 사이로 입력해 주세요.',
        );
        return;
      }
      scores[id] = value;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.act('bids.review', {
        'rfpId': widget.rfp['id'],
        'operatorId': widget.proposal['operatorId'],
        'version': widget.proposal['version'],
        'scores': scores,
        'notes': notes.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _error(e);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => _DialogBody(
    title: '심사위원 최종 점수',
    busy: busy,
    error: error,
    actions: [
      FilledButton(onPressed: busy ? null : _save, child: const Text('평가 저장')),
    ],
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_text(widget.proposal['operatorName']), style: _labelStyle),
        _gap,
        for (final r in _rows(widget.rfp['rubric']))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: fields[_text(r['id'])],
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: _text(r['label']),
                suffixText: '/ ${r['weight']}점',
              ),
            ),
          ),
        TextField(
          controller: notes,
          decoration: const InputDecoration(labelText: '심사 의견'),
          minLines: 2,
          maxLines: 5,
        ),
      ],
    ),
  );
}

class _RevisionArchive extends StatefulWidget {
  const _RevisionArchive({
    required this.act,
    required this.rfp,
    required this.proposal,
  });
  final _Action act;
  final _Record rfp, proposal;
  @override
  State<_RevisionArchive> createState() => _RevisionArchiveState();
}

class _RevisionArchiveState extends State<_RevisionArchive> {
  late final Future<dynamic> response = widget.act('bids.revisions', {
    'rfpId': widget.rfp['id'],
    'operatorId': widget.proposal['operatorId'],
  });
  @override
  Widget build(BuildContext context) => _DialogBody(
    title: '제출본 기록',
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('닫기'),
      ),
    ],
    body: FutureBuilder<dynamic>(
      future: response,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Text(_error(snapshot.error!));
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final history = _rows(_record(snapshot.data)['revisions']);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (history.isEmpty) const Text('보관된 제출본이 없습니다.'),
            for (final entry in history) ...[
              Text(
                '제출본 ${entry['revision']} · ${_dateLabel(entry['submittedAt'])}',
                style: _labelStyle,
              ),
              if (_text(entry['notes']).isNotEmpty) Text(_text(entry['notes'])),
              for (final file in _rows(entry['files']))
                TextButton.icon(
                  icon: const Icon(Icons.download),
                  label: Text(_text(file['name'])),
                  onPressed: () => Navigator.pop(context, <String, dynamic>{
                    'rfpId': widget.rfp['id'],
                    'operatorId': widget.proposal['operatorId'],
                    'fileId': file['id'],
                    'revision': entry['revision'],
                  }),
                ),
              const Divider(),
            ],
          ],
        );
      },
    ),
  );
}

class _AlertSettings extends StatefulWidget {
  const _AlertSettings({required this.workspace});
  final Workspace workspace;
  @override
  State<_AlertSettings> createState() => _AlertSettingsState();
}

class _AlertSettingsState extends State<_AlertSettings> {
  late bool publicEnabled, privateEnabled;
  late String category;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final settings = _record(widget.workspace.data['bidAlertSettings']);
    publicEnabled = settings['publicEnabled'] != false;
    privateEnabled =
        widget.workspace.workPro && settings['privateEnabled'] == true;
    category = _text(settings['category']);
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.workspace.act('bids.saveAlerts', {
        'publicEnabled': publicEnabled,
        'privateEnabled': privateEnabled,
        'category': category.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _error(e);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => _DialogBody(
    title: '입찰 알림 설정',
    busy: busy,
    error: error,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('공공 입찰 알림'),
          value: publicEnabled,
          onChanged: (v) => setState(() => publicEnabled = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('민간 입찰 알림'),
          subtitle: widget.workspace.workPro ? null : const Text('업무 구독 기능'),
          value: privateEnabled,
          onChanged: widget.workspace.workPro
              ? (v) => setState(() => privateEnabled = v)
              : null,
        ),
        TextFormField(
          initialValue: category,
          onChanged: (v) => category = v,
          decoration: const InputDecoration(labelText: '알림을 받을 분야 (선택)'),
        ),
      ],
    ),
    actions: [
      FilledButton(onPressed: busy ? null : _save, child: const Text('설정 저장')),
    ],
  );
}
