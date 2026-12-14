import 'package:material_ui/material_ui.dart';

import '../data/dart_company_profile.dart';
import '../data/models.dart';
import '../data/platform_admin.dart';
import 'app.dart' show StatusLabel;
import 'dart_company_summary.dart';

class DartReviewPanel extends StatefulWidget {
  const DartReviewPanel({
    super.key,
    required this.companyId,
    required this.store,
  });
  final String companyId;
  final PlatformAdminStore store;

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
  Json? _status;
  String _identity = 'business';
  bool _verifiedIdentity = false;
  bool _verifiedDraft = false;
  bool _busy = false;
  String? _message;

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
        if (pending.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            '수집 결과 미리보기',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          _preview(approved, pending),
          for (final kind in _kinds.entries)
            if (dartRows(pending[kind.key]).isNotEmpty) ...[
              const Divider(),
              Text(
                kind.value,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final previous in dartRows(approved[kind.key]))
                if (!dartRows(pending[kind.key])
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
                    }),
              child: const Text('검토한 DART 자료 공개'),
            ),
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
