import 'package:material_ui/material_ui.dart';

import '../data/dart_company_profile.dart';
import '../data/models.dart';
import '../data/platform_admin.dart';
import 'app.dart' show Panel;
import 'dart_review_panel.dart';

class DartCatalogPanel extends StatefulWidget {
  const DartCatalogPanel({super.key, required this.store});
  final PlatformAdminStore store;

  @override
  State<DartCatalogPanel> createState() => _DartCatalogPanelState();
}

class _DartCatalogPanelState extends State<DartCatalogPanel> {
  final _rows = <Json>[];
  String? _cursor;
  String? _id;
  String? _message;
  bool _loaded = false;
  bool _busy = false;

  Future<void> _load({bool more = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final page = await widget.store.dart('', 'catalogList', {
        if (more) 'cursor': _cursor,
      });
      if (!mounted) return;
      setState(() {
        if (!more) _rows.clear();
        _rows.addAll(dartRows(page['rows']));
        _cursor = page['next'] as String?;
        _loaded = true;
      });
    } on WorkspaceException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = '공시 프로필 목록을 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => _CatalogRegistration(store: widget.store),
    );
    if (id == null || !mounted) return;
    setState(() => _id = id);
    await _load();
  }

  @override
  Widget build(BuildContext context) => Panel(
    card: true,
    child: ExpansionTile(
      key: const PageStorageKey('rifit-dart-catalog'),
      tilePadding: EdgeInsets.zero,
      maintainState: true,
      onExpansionChanged: (opened) {
        if (opened && !_loaded) _load();
      },
      title: const Text('공시 기반 기업 등록'),
      subtitle: const Text('법인 등록번호 대조 → DART 가져오기 → 근거 검토 → 승인'),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              onPressed: _busy ? null : _register,
              child: const Text('공시 기업 등록'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : _load,
              child: const Text('목록 새로고침'),
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        if (_loaded && _rows.isEmpty) const Text('등록된 공시 프로필이 없습니다.'),
        for (final row in _rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(dartText(row['name'])),
            subtitle: Text(
              [
                'DART ${dartText(row['corpCode'])}',
                if (row['memberLinked'] == true) '기존 공급기업 연결',
              ].join(' · '),
            ),
            selected: _id == row['id'],
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => _id = row['id'] as String),
          ),
        if (_cursor != null)
          TextButton(
            onPressed: _busy ? null : () => _load(more: true),
            child: const Text('기업 더 보기'),
          ),
        if (_id case final id?)
          DartReviewPanel(
            key: ValueKey(id),
            companyId: id,
            store: widget.store,
            catalogMode: true,
          ),
      ],
    ),
  );
}

class _CatalogRegistration extends StatefulWidget {
  const _CatalogRegistration({required this.store});
  final PlatformAdminStore store;

  @override
  State<_CatalogRegistration> createState() => _CatalogRegistrationState();
}

class _CatalogRegistrationState extends State<_CatalogRegistration> {
  final _form = GlobalKey<FormState>();
  static const _labels = {
    'name': '공식 법인명',
    'aliases': '검증한 별칭 (쉼표로 구분)',
    'corpCode': 'DART 고유번호 8자리',
    'identifier': '대조한 등록번호',
    'identitySource': '법인 대조 출처 주소 (HTTPS)',
    'verifiedHomepage': '별도로 확인한 공식 홈페이지 (선택)',
  };
  final _inputs = {
    for (final key in _labels.keys) key: TextEditingController(),
  };
  String _type = 'business';
  String? _message;
  String? _member;
  List<Json> _matches = const [];
  bool _checked = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final controller in _inputs.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate() || !_checked || _busy) return;
    final data = {
      for (final entry in _inputs.entries)
        if (entry.key != 'aliases' &&
            (entry.key != 'verifiedHomepage' ||
                entry.value.text.trim().isNotEmpty))
          entry.key: entry.value.text.trim(),
      'aliases': _inputs['aliases']!.text
          .split(',')
          .map((alias) => alias.trim())
          .where((alias) => alias.isNotEmpty)
          .toList(),
      'identityType': _type,
      'confirmed': true,
      'memberId': ?_member,
    };
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.store.dart('', 'catalogRegister', data);
      if (!mounted) return;
      if (result['id'] case final String id) {
        Navigator.pop(context, id);
      } else {
        setState(() {
          _matches = dartRows(result['candidates']);
          _message = _matches.isEmpty
              ? '기존에 연결된 법인이 있습니다. 관리자 콘솔에서 기존 연결을 확인하세요.'
              : '등록번호 또는 DART 법인이 일치하는 공급기업이 있습니다. 연결할 기업을 선택하세요.';
        });
      }
    } on WorkspaceException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = '공시 프로필을 등록하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('공시 기반 기업 등록'),
    scrollable: true,
    content: SizedBox(
      width: 460,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _type,
              items: const [
                DropdownMenuItem(value: 'business', child: Text('사업자등록번호')),
                DropdownMenuItem(value: 'corporate', child: Text('법인등록번호')),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                      _type = value!;
                      _member = null;
                      _matches = const [];
                      _checked = false;
                    }),
              decoration: const InputDecoration(labelText: '대조 기준'),
            ),
            for (final entry in _labels.entries)
              TextFormField(
                controller: _inputs[entry.key],
                enabled: !_busy,
                decoration: InputDecoration(labelText: entry.value),
                validator: (value) =>
                    !['aliases', 'verifiedHomepage'].contains(entry.key) &&
                        (value ?? '').trim().isEmpty
                    ? '이 항목을 입력하세요.'
                    : null,
                onChanged: (_) {
                  if (_checked || _matches.isNotEmpty) {
                    setState(() {
                      _member = null;
                      _matches = const [];
                      _checked = false;
                    });
                  }
                },
              ),
            CheckboxListTile(
              value: _checked,
              title: const Text('등록번호와 법인명, 별칭의 출처를 확인했습니다.'),
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _checked = value == true),
              contentPadding: EdgeInsets.zero,
            ),
            if (_matches.isNotEmpty)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _member,
                decoration: const InputDecoration(labelText: '연결할 회원 기업'),
                items: [
                  for (final row in _matches)
                    DropdownMenuItem(
                      value: row['id'] as String,
                      child: Text(dartText(row['name'])),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _member = value),
              ),
            if (_message case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            if (_busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('닫기'),
      ),
      FilledButton(
        onPressed:
            _busy || !_checked || (_matches.isNotEmpty && _member == null)
            ? null
            : _submit,
        child: Text(_matches.isEmpty ? '대조 후 등록' : '기존 기업에 연결'),
      ),
    ],
  );
}
