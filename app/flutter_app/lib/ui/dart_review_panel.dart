import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../data/dart_company_profile.dart';
import '../data/models.dart';
import '../data/platform_admin.dart';
import 'app.dart' show StatusLabel;
import 'dart_company_summary.dart';
import 'trade_review_panel.dart';

class DartReviewPanel extends StatefulWidget {
  const DartReviewPanel({
    super.key,
    required this.companyId,
    required this.store,
    this.catalogMode = false,
  });
  final String companyId;
  final PlatformAdminStore store;
  final bool catalogMode;

  @override
  State<DartReviewPanel> createState() => _DartReviewPanelState();
}

class _DartReviewPanelState extends State<DartReviewPanel> {
  final _code = TextEditingController();
  final _identifier = TextEditingController();
  static const _kinds = {
    'operations': '공시상 운영 근거',
    'purposes': '정관 목적 기재',
    'segments': '공시 분야 매출',
    'customers': '공시 계약 내역',
  };
  final _selected = {for (final kind in _kinds.keys) kind: <String>{}};
  final _sameBasis = <String>{};
  final _finance = <String>{};
  final _website = <Json>[];
  Json? _status;
  String _identity = 'business';
  bool _verifiedIdentity = false;
  bool _verifiedDraft = false;
  bool _segmentsNotDisclosed = false;
  bool _busy = false;
  String? _message;

  String _periodKey(DartFinancialPeriod row) => '${row.year}:${row.scope}';

  @override
  void initState() {
    super.initState();
    _run('status');
  }

  @override
  void dispose() {
    _code.dispose();
    _identifier.dispose();
    super.dispose();
  }

  Future<void> _run(String action, [Json args = const {}]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.store.dart(widget.companyId, action, args);
      final status = action == 'status'
          ? result
          : await widget.store.dart(widget.companyId, 'status');
      if (!mounted) return;
      setState(() {
        if (status['revision'] != _status?['revision']) {
          final prior = dartMap(status['approved']);
          final incoming = dartMap(status['pending']);
          _segmentsNotDisclosed = prior['segmentStatus'] == 'not_disclosed';
          final priorFinances = DartCompanyProfile(prior).years
              .map(_periodKey)
              .toSet();
          _finance
            ..clear()
            ..addAll(
              DartCompanyProfile(incoming).years
                  .where(
                    (row) => prior.isNotEmpty
                        ? priorFinances.contains(_periodKey(row))
                        : row.hasAmounts,
                  )
                  .map(_periodKey),
            );
          _website
            ..clear()
            ..addAll(
              dartRows(prior['operations'])
                  .where((row) => row['sourceType'] == 'company-website')
                  .map((row) => {...row, 'confirmed': true}),
            );
          for (final kind in _kinds.keys) {
            final approvedIds = dartRows(prior[kind])
                .map((row) => row['id'])
                .toSet();
            _selected[kind]!
              ..clear()
              ..addAll(
                dartRows(incoming[kind])
                    .where((row) => approvedIds.contains(row['id']))
                    .map((row) => row['id'] as String),
              );
          }
          final previousRatios = dartRows(prior['segments'])
              .where((row) => row['share'] != null)
              .map((row) => row['id'])
              .toSet();
          _sameBasis
            ..clear()
            ..addAll(
              dartRows(incoming['segments'])
                  .where(
                    (row) =>
                        row['shareEligible'] == true &&
                        previousRatios.contains(row['id']),
                  )
                  .map((row) => row['id'] as String),
            );
          _verifiedDraft = false;
        }
        _status = status;
        if (action == 'link') _identifier.clear();
        _message = switch (result['state']) {
          'busy' => '다른 수집 요청이 진행 중입니다. 잠시 후 상태를 확인하세요.',
          'published' when action == 'publish' => '검토한 공시를 공개했습니다.',
          'hidden' when action == 'hide' => '이 프로필을 기업정보에서 비공개로 전환했습니다.',
          _ => null,
        };
      });
    } on WorkspaceException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'DART 처리 상태를 확인하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final code = status?['corpCode'];
    final pending = dartMap(status?['pending']);
    final approved = dartMap(status?['approved']);
    final sourceReady = status?['configured'] == true;
    final initial = status == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 28),
        Text(
          'OpenDART 연결과 공개 검토',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!initial)
              StatusLabel(switch (status['state']) {
                _ when !sourceReady => 'OpenDART 연동 미설정',
                'failed' => 'DART 조회 실패 · 기존 승인본 유지',
                'pending' => '검토 대기',
                'not_disclosed' => 'DART 자료 미확인',
                'published' => '공개됨',
                'hidden' => '비공개',
                'linked' => '법인 연결됨',
                _ => '연결 전',
              }),
            if (code != null) Text('고유번호 $code'),
            if (status?['checkedAt'] case final String time)
              Text(
                '최근 조회 ${DateTime.tryParse(time)?.add(const Duration(hours: 9)).toIso8601String().substring(0, 16).replaceFirst('T', ' ') ?? time} KST',
              ),
            TextButton(
              onPressed: _busy ? null : () => _run('status'),
              child: const Text('상태 새로고침'),
            ),
          ],
        ),
        if (status?['state'] == 'failed')
          Text(switch (status?['issue']) {
            '010' || '011' || '012' => 'OpenDART 인증키 상태 또는 호출 권한을 확인하세요.',
            '020' => 'OpenDART 요청 한도에 도달했습니다.',
            'identity-changed' => '연결 당시 확인한 등록번호와 현재 공시 법인 정보가 일치하지 않습니다.',
            'document-format' || 'archive-format' => '지원 형식으로 원문을 읽지 못했습니다.',
            _ => 'OpenDART 응답을 확인하지 못했습니다. 수집을 다시 시도할 수 있습니다.',
          }),
        if (sourceReady && code == null) ...[
          TextField(
            controller: _code,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            maxLength: 8,
            decoration: const InputDecoration(labelText: 'DART 고유번호 8자리'),
          ),
          DropdownButtonFormField<String>(
            initialValue: _identity,
            decoration: const InputDecoration(labelText: '등록번호 종류'),
            items: const [
              DropdownMenuItem(value: 'business', child: Text('사업자등록번호')),
              DropdownMenuItem(value: 'corporate', child: Text('법인등록번호')),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _identity = value!;
                    _identifier.clear();
                    _verifiedIdentity = false;
                  }),
          ),
          TextField(
            controller: _identifier,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '확인한 등록번호'),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _verifiedIdentity,
            onChanged: _busy
                ? null
                : (value) => setState(() => _verifiedIdentity = value ?? false),
            title: const Text('리핏에 등록된 기업의 등록증 또는 등기 근거를 확인했습니다.'),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _busy || !_verifiedIdentity
                  ? null
                  : () => _run('link', {
                      'corpCode': _code.text.trim(),
                      'identityType': _identity,
                      'identifier': _identifier.text.trim(),
                      'confirmed': true,
                    }),
              child: const Text('등록번호 대조 후 법인 연결'),
            ),
          ),
        ],
        if (sourceReady && code != null)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonal(
              onPressed: _busy ? null : () => _run('retrieve'),
              child: const Text('DART 가져오기'),
            ),
          ),
        if (widget.catalogMode && approved.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              if (pending.isEmpty)
                OutlinedButton(
                  onPressed: _busy ? null : () => _run('reopen'),
                  child: const Text('공개 항목 수정'),
                ),
              if (status?['published'] == true)
                OutlinedButton(
                  onPressed: _busy ? null : () => _run('hide'),
                  child: const Text('프로필 비공개'),
                ),
            ],
          ),
        if (pending.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            '수집 결과 미리보기',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          _preview(approved, pending),
          if (widget.catalogMode) ...[
            if (dartRows(pending['segments']).isEmpty)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('원문을 검토해 해당 분야 매출이 미공시임을 확인했습니다.'),
                value: _segmentsNotDisclosed,
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _segmentsNotDisclosed = value == true;
                        _verifiedDraft = false;
                      }),
              ),
            const Divider(),
            const Text(
              '공개할 결산기간',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final row in DartCompanyProfile(pending).years)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${row.basis} · ${row.hasAmounts ? '원문 또는 API 수치 확인' : '수치 확인 필요'}',
                ),
                value: _finance.contains(_periodKey(row)),
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        value == true
                            ? _finance.add(_periodKey(row))
                            : _finance.remove(_periodKey(row));
                        _verifiedDraft = false;
                      }),
              ),
            const Divider(),
            const Text(
              '공식 홈페이지 운영 근거',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final (index, row) in _website.indexed)
              ListTile(
                title: Text(
                  '${dartFieldLabel(row['field'])} · ${dartText(row['label'])}',
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dartText(row['excerpt'])),
                    DartExternalLink(url: row['url'], label: '출처 열기'),
                  ],
                ),
                trailing: IconButton(
                  tooltip: '공개 목록에서 제외',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _website.removeAt(index);
                          _verifiedDraft = false;
                        }),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: _busy || _website.length >= 12
                    ? null
                    : () async {
                        final evidence = await showDialog<Json>(
                          context: context,
                          builder: (_) => const _WebsiteEvidenceDialog(),
                        );
                        if (mounted && evidence != null) {
                          setState(() {
                            _website.add(evidence);
                            _verifiedDraft = false;
                          });
                        }
                      },
                child: const Text('확인한 홈페이지 업무 추가'),
              ),
            ),
          ],
          for (final kind in _kinds.entries)
            if (dartRows(pending[kind.key]).isNotEmpty) ...[
              const Divider(),
              Text(
                kind.value,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final previous in dartRows(approved[kind.key]))
                if (previous['sourceType'] != 'company-website' &&
                    !dartRows(pending[kind.key])
                        .any((row) => row['id'] == previous['id']))
                  Text('기존 승인 항목 · ${dartText(previous['label'])}'),
              for (final row in dartRows(pending[kind.key]))
                _reviewRow(kind.key, row),
            ],
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('원문, 결산 기준과 선택 자료의 공개 범위를 검토했습니다.'),
            onChanged: _busy
                ? null
                : (value) => setState(() => _verifiedDraft = value ?? false),
            value: _verifiedDraft,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _busy || !_verifiedDraft
                  ? null
                  : () => _run('publish', {
                      'revision': status?['revision'],
                      'confirmed': true,
                      for (final entry in _selected.entries)
                        entry.key: entry.value.toList(),
                      'sameBasisSegments': _sameBasis.toList(),
                      if (widget.catalogMode)
                        'financialRows': _finance.toList(),
                      if (widget.catalogMode) 'websiteEvidence': _website,
                      if (widget.catalogMode)
                        'segmentsNotDisclosed': _segmentsNotDisclosed,
                    }),
              child: const Text('검토한 DART 자료 공개'),
            ),
          ),
        ],
        if (status?['published'] == true) ...[
          const SizedBox(height: 18),
          TradeReviewPanel(
            key: ValueKey(('trade', widget.companyId)),
            companyId: widget.companyId,
            store: widget.store,
          ),
        ],
      ],
    );
  }

  Widget _preview(Json approved, Json pending) {
    final before = DartCompanyProfile(approved);
    final after = DartCompanyProfile(pending);
    String financial(DartFinancialPeriod? row) => row == null
        ? '자료 없음'
        : '매출 ${dartAmountLabel(row.sales, row.currency)} / 영업이익 ${dartAmountLabel(row.profit, row.currency)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (key, label) in [
          ('name', '법인명'),
          ('representative', '대표자'),
          ('established', '설립일'),
          ('address', '본점'),
          ('homepage', '홈페이지'),
          ('industry', 'DART 업종'),
        ])
          Text(
            '$label · ${dartText(before.overview[key], '승인 자료 없음')} → ${dartText(after.overview[key])}',
          ),
        for (final row in after.years) ...[
          const Divider(),
          Text(
            '${row.basis} · ${dartText(row.period['start'])} ~ ${dartText(row.period['end'])}',
          ),
          Text(
            '기존 ${financial(before.years.where((old) => old.year == row.year && old.scope == row.scope).firstOrNull)}',
          ),
          Text('수집 ${financial(row)}'),
          DartFilingLink(filing: row.filing),
        ],
        for (final filing in after.filings)
          if (!after.years.any(
            (row) => row.filing['receipt'] == filing['receipt'],
          ))
            DartFilingLink(filing: filing),
        if (after.filings.isEmpty)
          const Text('조회 범위에서 연간 사업보고서나 감사보고서를 찾지 못했습니다.'),
      ],
    );
  }

  Widget _reviewRow(String kind, Json row) {
    final id = row['id'] as String;
    final selected = _selected[kind]!.contains(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '${dartText(row['label'])} · ${dartFieldLabel(row['field'])}',
          ),
          subtitle: Text(
            kind == 'segments'
                ? '${dartText(row['reportedValue'])} ${dartText(row['unit'], '')} · ${row['year']} · ${row['scope'] ?? '범위 미확인'}'
                : dartText(row['excerpt']),
          ),
          value: selected,
          onChanged: _busy
              ? null
              : (value) => setState(() {
                  if (value == true) {
                    _selected[kind]!.add(id);
                  } else {
                    _selected[kind]!.remove(id);
                    _sameBasis.remove(id);
                  }
                  _verifiedDraft = false;
                }),
        ),
        DartFilingLink(filing: dartMap(row['filing'])),
        if (kind == 'segments' && selected && row['shareEligible'] == true)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('리핏 분야 범위와 전체 매출의 동일 기준 확인 · 비중 공개'),
            value: _sameBasis.contains(id),
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    if (value == true) {
                      _sameBasis.add(id);
                    } else {
                      _sameBasis.remove(id);
                    }
                    _verifiedDraft = false;
                  }),
          ),
      ],
    );
  }
}

class _WebsiteEvidenceDialog extends StatefulWidget {
  const _WebsiteEvidenceDialog();

  @override
  State<_WebsiteEvidenceDialog> createState() => _WebsiteEvidenceDialogState();
}

class _WebsiteEvidenceDialogState extends State<_WebsiteEvidenceDialog> {
  final _form = GlobalKey<FormState>();
  final _values = {
    'label': ('공식 페이지의 서비스명', TextEditingController(), 100),
    'excerpt': ('실제로 맡는 업무 요약', TextEditingController(), 210),
    'url': ('공식 홈페이지 근거 주소 (HTTPS)', TextEditingController(), 400),
  };
  RevenueField _field = RevenueField.logistics;
  bool _verified = false;

  @override
  void dispose() {
    for (final (_, controller, _) in _values.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('공식 홈페이지 운영 근거'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<RevenueField>(
            isExpanded: true,
            initialValue: _field,
            decoration: const InputDecoration(labelText: '리핏 업무 분야'),
            items: [
              for (final field in RevenueField.values)
                if (field != RevenueField.staffing)
                  DropdownMenuItem(value: field, child: Text(field.label)),
            ],
            onChanged: (value) => setState(() {
              _field = value!;
              _verified = false;
            }),
          ),
          for (final (label, controller, limit) in _values.values)
            TextFormField(
              decoration: InputDecoration(labelText: label),
              controller: controller,
              maxLength: limit,
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? '이 항목을 입력하세요.' : null,
              onChanged: (_) {
                if (_verified) setState(() => _verified = false);
              },
            ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('해당 회사가 공개한 실제 운영 업무를 확인했습니다.'),
            value: _verified,
            onChanged: (value) => setState(() => _verified = value == true),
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
        onPressed: !_verified
            ? null
            : () {
                if (!_form.currentState!.validate()) return;
                Navigator.pop(context, {
                  for (final entry in _values.entries)
                    entry.key: entry.value.$2.text.trim(),
                  'field': _field.name,
                  'confirmed': true,
                });
              },
        child: const Text('검토 목록에 넣기'),
      ),
    ],
  );
}
