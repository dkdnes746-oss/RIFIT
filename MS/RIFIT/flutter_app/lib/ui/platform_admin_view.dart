import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/platform_admin.dart';
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;
import 'dart_catalog_panel.dart';
import 'dart_review_panel.dart';
import 'hr_news_review_panel.dart';

class PlatformAdminView extends StatefulWidget {
  const PlatformAdminView({
    super.key,
    required this.store,
    required this.onInspection,
  });

  final PlatformAdminStore store;
  final void Function(String id, CompanyRole role) onInspection;

  @override
  State<PlatformAdminView> createState() => _PlatformAdminViewState();
}

class _PlatformAdminViewState extends State<PlatformAdminView> {
  CompanyRole _role = CompanyRole.buyer;
  Json? _overview;
  Json? _detail;
  final _companies = <Json>[];
  String? _next;
  String? _error;
  String? _pending;
  bool _paid = false;

  bool get _busy => _pending != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _run(String label, Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _pending = label;
      _error = null;
    });
    try {
      await action();
    } on WorkspaceException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        if (error.message.contains('플랫폼 관리자 권한')) {
          _overview = null;
          _detail = null;
          _companies.clear();
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = '관리자 데이터를 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  Future<void> _load({CompanyRole? role, bool more = false}) =>
      _run('운영 현황을 불러오는 중', () async {
        final chosen = role ?? _role;
        final page = await widget.store.overview(
          chosen,
          cursor: more ? _next : null,
        );
        if (!mounted) return;
        setState(() {
          _role = chosen;
          _overview = page;
          if (!more) {
            _companies.clear();
            _detail = null;
          }
          _companies.addAll(_rows(page['companies']));
          _next = page['next'] as String?;
        });
      });

  @override
  Widget build(BuildContext context) => PageSurface(
    children: [
      const PageHeading('관리자 콘솔', '고객 기업의 운영 상태를 확인하고 전용 기업에서 기능을 점검하세요.'),
      if (_error case final error?) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (_pending case final label?) ...[
        LinearProgressIndicator(semanticsLabel: label),
        const SizedBox(height: 12),
      ],
      if (_overview case final data?) ...[
        _inspectionPanel(context),
        const SizedBox(height: 22),
        _operations(context, data),
        const SizedBox(height: 22),
        DartCatalogPanel(store: widget.store),
        const SizedBox(height: 22),
        HrNewsReviewPanel(store: widget.store),
        const SizedBox(height: 22),
        _companyList(context),
        if (_detail case final detail?) ...[
          const SizedBox(height: 22),
          _companyDetail(context, detail),
        ],
      ] else if (!_busy)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () => _load(),
            child: const Text('권한과 운영 현황 다시 확인'),
          ),
        ),
    ],
  );

  Widget _inspectionPanel(BuildContext context) => Panel(
    card: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('관리자 기능 점검', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 7),
        const Text('선택한 플랜의 본인 전용 점검 기업이 열립니다. 고객 지표와 분리되며 공개·외부 발송은 차단됩니다.'),
        const SizedBox(height: 15),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('일반'),
              selected: !_paid,
              onSelected: _busy ? null : (_) => setState(() => _paid = false),
            ),
            ChoiceChip(
              label: const Text('유료'),
              selected: _paid,
              onSelected: _busy ? null : (_) => setState(() => _paid = true),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final role in CompanyRole.values)
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run('전용 점검 기업을 여는 중', () async {
                        final id = await widget.store.start(role, paid: _paid);
                        if (mounted) widget.onInspection(id, role);
                      }),
                child: Text(
                  role == CompanyRole.buyer ? '사용기업 화면 확인' : '공급기업 화면 확인',
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _operations(BuildContext context, Json data) => Panel(
    card: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('운영 현황', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        Wrap(
          spacing: 22,
          runSpacing: 12,
          children: [
            _metric('사용기업', data['buyerCount']),
            _metric('공급기업', data['vendorCount']),
            _metric('저장된 공공 공고', data['publicBids']),
            _metric('저장된 공개 승인 민간 공고', data['privateApproved']),
          ],
        ),
        const SizedBox(height: 11),
        Text('공공 공고 최근 동기화 · ${_date(data['publicFeedLastSuccessAt'])}'),
      ],
    ),
  );

  Widget _companyList(BuildContext context) => Panel(
    card: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('고객 기업', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final role in CompanyRole.values)
              ChoiceChip(
                label: Text(role == CompanyRole.buyer ? '사용기업' : '공급기업'),
                selected: _role == role,
                onSelected: _busy ? null : (_) => _load(role: role),
              ),
            TextButton(
              onPressed: _busy ? null : () => _load(),
              child: const Text('새로고침'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_companies.isEmpty) const Text('저장된 기업이 없습니다.'),
        for (final row in _companies) ...[
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(row['name'] as String? ?? '기업명 미기록'),
            subtitle: Text(
              '등록 ${_date(row['registeredAt'])} · ${_subscription(row)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy
                ? null
                : () => _run('선택한 기업을 불러오는 중', () async {
                    final result = await widget.store.company(
                      row['id'] as String,
                    );
                    if (mounted) setState(() => _detail = result);
                  }),
          ),
        ],
        if (_next != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy ? null : () => _load(more: true),
              child: const Text('기업 더 보기'),
            ),
          ),
      ],
    ),
  );

  Widget _companyDetail(BuildContext context, Json detail) {
    final company = Map<String, dynamic>.from(detail['company'] as Map);
    final vendor = company['role'] == 'vendor';
    final events = _rows(detail['deckEvents']);
    return Panel(
      card: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            company['name'] as String? ?? '기업명 미기록',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            '등록 ${_date(company['registeredAt'])} · ${_subscription(company)}',
          ),
          if (company['subscriptionExpiresAt'] != null)
            Text('구독 만료 · ${_date(company['subscriptionExpiresAt'])}'),
          const SizedBox(height: 13),
          Wrap(
            spacing: 22,
            runSpacing: 10,
            children: [
              _metric('저장된 구성원', detail['members']),
              _metric('가입 승인 대기', detail['pending']),
              _metric(vendor ? 'Workspace 보관함' : '저장된 RFP', detail['records']),
              if (vendor) ...[
                _metric('저장된 회사소개서', detail['savedDecks']),
                _metric('AI 생성 성공', detail['successfulGenerations']),
              ],
            ],
          ),
          if (vendor) ...[
            const SizedBox(height: 18),
            DartReviewPanel(
              key: ValueKey(company['id']),
              companyId: company['id'] as String,
              store: widget.store,
            ),
            const SizedBox(height: 18),
            Text(
              'AI 회사소개서 처리 기록',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 5),
            if (events.isEmpty) const Text('저장된 생성·내보내기 기록이 없습니다.'),
            for (final row in events)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  row['kind'] == 'generation'
                      ? 'AI 생성'
                      : '${(row['format'] as String? ?? '').toUpperCase()} 내보내기',
                ),
                subtitle: Text(
                  '${_date(row['at'])}${row['reason'] == null ? '' : ' · ${row['reason']}'}',
                ),
                trailing: StatusLabel(_status(row['status'])),
              ),
          ],
        ],
      ),
    );
  }

  Widget _metric(String name, Object? value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(name),
      Text(
        value is num ? '${value.toInt()}건' : '미기록',
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
    ],
  );
}

List<Json> _rows(Object? value) => [
  for (final row in value as List? ?? const [])
    Map<String, dynamic>.from(row as Map),
];

String _date(Object? value) {
  final parsed = value is String ? DateTime.tryParse(value)?.toLocal() : null;
  if (parsed == null) return '미기록';
  String two(int number) => number.toString().padLeft(2, '0');
  return '${parsed.year}.${two(parsed.month)}.${two(parsed.day)} ${two(parsed.hour)}:${two(parsed.minute)}';
}

String _subscription(Json company) {
  final status = company['subscriptionStatus'];
  final plan = switch (company['plan']) {
    'free' => '일반',
    'paid' => '유료',
    _ => '플랜 미기록',
  };
  if (company['subscriptionActive'] == true) return '$plan · 구독 활성';
  if (company['subscriptionActive'] == false && company['plan'] == 'paid') {
    return '$plan · 구독 비활성';
  }
  return status == null ? plan : '$plan · $status';
}

String _status(Object? value) => switch (value) {
  'done' => '완료',
  'failed' => '실패',
  'pending' => '처리 중',
  'stale' => '처리 대기 만료',
  _ => '미기록',
};
