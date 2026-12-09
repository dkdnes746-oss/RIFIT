import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'aurora_data_chart.dart';
import 'aurora_style.dart';
import 'files.dart';
import 'workspace.dart';

const _fields = ['고객센터 운영', '채용대행', '급여·인사관리', '현장·물류 운영', 'IT·백오피스', '기타 서비스'];

Map<String, dynamic> _record(dynamic value) =>
    value is Map<String, dynamic> ? value : {};
List<Map<String, dynamic>> _rows(dynamic value) =>
    value is List ? value.whereType<Map<String, dynamic>>().toList() : [];

String _won(Object? value) {
  final digits = (value ?? 0).toString();
  return '${digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}원';
}

class SpecialtyPage extends StatefulWidget {
  const SpecialtyPage({
    required this.workspace,
    required this.reviewer,
    super.key,
  });
  final Workspace workspace;
  final bool reviewer;

  @override
  State<SpecialtyPage> createState() => _SpecialtyPageState();
}

class _SpecialtyPageState extends State<SpecialtyPage> {
  Map<String, dynamic> record = {};
  List<Map<String, dynamic>> queue = [];
  String? cursor, error, success;
  bool loading = true;
  bool editing = false;
  bool get demo => widget.workspace.data['preview'] == true;
  bool get canSubmit => widget.workspace.data['admin'] == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<dynamic> _call(
    String action, [
    Map<String, dynamic> input = const {},
  ]) => widget.workspace.act('specialty.$action', input);

  Future<void> _load({bool more = false}) async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final result = await _call(widget.reviewer ? 'queue' : 'mine', {
        if (more && cursor != null) 'cursor': cursor,
      });
      if (!mounted) return;
      setState(() {
        record = widget.reviewer ? {} : _record(result);
        if (widget.reviewer) {
          final page = _record(result);
          queue = [if (more) ...queue, ..._rows(page['items'])];
          cursor = page['nextCursor'] as String?;
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _open(String operatorId) async {
    setState(() {
      loading = true;
      error = null;
      success = null;
    });
    try {
      final result = await _call('detail', {'operatorId': operatorId});
      if (mounted) setState(() => record = _record(result));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _save(String action, Map<String, dynamic> input) async {
    final result = await _call(action, input);
    if (!mounted) return;
    setState(() {
      editing = false;
      record = _record(result);
      success = action == 'submit'
          ? '검증 신청을 접수했습니다.'
          : input['status'] == 'approved'
          ? '검토한 결과를 반영했습니다.'
          : '보완 요청을 저장했습니다.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = record['status'];
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.reviewer ? '주력분야 검토' : '주력분야 검증',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              widget.reviewer
                  ? '회사별 총매출과 프로젝트 증빙을 대조한 뒤 검토 결과를 공개합니다.'
                  : '계약 과업과 정산 증빙을 제출하면 RIFIT이 분야별 매출 비중을 확인합니다.',
            ),
            if (demo)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('체험 모드입니다. 가상 자료만 사용하세요.'),
              ),
            const SizedBox(height: 22),
            if (loading)
              const LinearProgressIndicator(semanticsLabel: '검증 상태 확인 중'),
            if (error != null) ...[
              _Message(error!, isError: true),
              TextButton(
                onPressed: () => _load(),
                child: const Text('다시 불러오기'),
              ),
            ],
            if (success != null) _Message(success!),
            if (widget.reviewer && record.isEmpty && !loading) ...[
              if (queue.isEmpty)
                _Message('검토할 신청이 없습니다. 운영기업으로 전환해 예시 신청을 제출할 수 있습니다.'),
              for (final item in queue)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item['orgName']?.toString() ?? ''),
                  subtitle: Text('${item['year']}년 · ${item['claimedField']}'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _open(
                    item['operatorId']?.toString() ?? item['id'].toString(),
                  ),
                ),
              if (cursor != null)
                OutlinedButton(
                  onPressed: loading ? null : () => _load(more: true),
                  child: const Text('검토 목록 더 보기'),
                ),
            ],
            if (widget.reviewer && record.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _load(),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('검토 목록'),
                ),
              ),
              _Review(
                key: ValueKey('${record['id']}:${record['revision']}'),
                record: record,
                call: _call,
                save: _save,
              ),
            ],
            if (!widget.reviewer && !loading && error == null) ...[
              if (record.isNotEmpty)
                _Message(
                  '${record['year']}년 · ${record['claimedField']} · ${switch (status) {
                    'submitted' => '검토 대기',
                    'correction' => '보완 요청',
                    'approved' => '검토 완료',
                    _ => '신청 기록',
                  }}${record['note'] == null || record['note'] == '' ? '' : '\n${record['note']}'}',
                ),
              if (AuroraStyle.isActive(context) &&
                  record.isNotEmpty &&
                  !editing) ...[
                _VerifiedRevenue(record),
                if (_rows(record['projects']).isNotEmpty) ...[
                  _EvidenceSummary(record: record),
                  const SizedBox(height: 14),
                ],
              ],
              if (!canSubmit) const _Message('회사 관리자가 검증 자료를 제출할 수 있습니다.'),
              if (canSubmit && status != 'submitted' && !editing)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => setState(() => editing = true),
                    icon: const Icon(Icons.upload_file),
                    label: Text(
                      status == 'correction' ? '보완해서 다시 제출' : '검증 자료 제출',
                    ),
                  ),
                ),
              if (canSubmit && editing)
                _Application(
                  record: record,
                  demo: demo,
                  sample: () async => _record(await _call('exampleFile')),
                  submit: (input) => _save('submit', input),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _VerifiedRevenue extends StatelessWidget {
  const _VerifiedRevenue(this.record);
  final Map<String, dynamic> record;

  @override
  Widget build(BuildContext context) {
    final result = _record(_record(record['decision'])['publicSummary']);
    if (record['status'] != 'approved' || result.isEmpty) {
      return const SizedBox.shrink();
    }
    final rows = [
      for (final row in _rows(result['rows']))
        if (row['name'] is String && row['share'] is num)
          (label: row['name'] as String, value: row['share'] as num),
      if (result['unclassifiedShare'] is num)
        (label: '미분류', value: result['unclassifiedShare'] as num),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AuroraDataChart(
        title: '검토한 분야별 매출 비중',
        caption:
            "${result['year']}년 기업 총매출 기준 · ${result['leader'] == null ? '주력분야 미확정' : "주력분야 ${result['leader']}"}",
        rows: rows,
        unit: '%',
        cool: true,
      ),
    );
  }
}

class _EvidenceSummary extends StatelessWidget {
  const _EvidenceSummary({required this.record});
  final Map<String, dynamic> record;

  @override
  Widget build(BuildContext context) {
    final projects = _rows(record['projects']);
    final filename = record['fileName']?.toString() ?? '';
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(
          Icons.folder_copy_outlined,
          color: theme.colorScheme.primary,
        ),
        title: Text(
          '제출한 프로젝트 ${projects.length}건',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: filename.isEmpty ? null : Text(filename),
        initiallyExpanded: record['status'] != 'approved',
        children: [
          for (final row in projects)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _EvidenceRow(row),
            ),
        ],
      ),
    );
  }
}

class _EvidenceRow extends StatelessWidget {
  const _EvidenceRow(this.row);
  final Map<String, dynamic> row;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          row['name']?.toString() ?? '',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          "${row['field']} · ${_won(row['won'])}",
          style: theme.textTheme.bodyMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 10,
          runSpacing: 3,
          children: [
            for (final (label, key) in [
              ('계약서', 'contractPage'),
              ('정산서', 'settlementPage'),
            ])
              if (row[key] != null)
                Text(
                  '$label ${row[key]}쪽',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
          ],
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.isError = false});
  final String text;
  final bool isError;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          color: isError ? colors.errorContainer : colors.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(14),
        child: Semantics(
          liveRegion: true,
          child: Text(
            text,
            style: TextStyle(
              color: isError ? colors.onErrorContainer : colors.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _Project {
  _Project([Map<String, dynamic> value = const {}])
    : field = _fields.contains(value['field'])
          ? value['field'] as String
          : _fields.first,
      name = TextEditingController(text: value['name']?.toString()),
      won = TextEditingController(text: value['won']?.toString()),
      contract = TextEditingController(text: value['contractPage']?.toString()),
      settlement = TextEditingController(
        text: value['settlementPage']?.toString(),
      );
  String field;
  final TextEditingController name, won, contract, settlement;
  Map<String, dynamic> get payload => {
    'field': field,
    'name': name.text.trim(),
    'won': int.parse(won.text),
    'contractPage': int.parse(contract.text),
    'settlementPage': int.parse(settlement.text),
  };
  void dispose() {
    for (final c in [name, won, contract, settlement]) {
      c.dispose();
    }
  }
}

Widget _field(
  String label,
  TextEditingController controller, {
  bool number = false,
  bool required = true,
  int limit = 120,
  String? helper,
  int lines = 1,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextFormField(
    controller: controller,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 3,
    ),
    maxLength: limit,
    maxLines: lines,
    keyboardType: number ? TextInputType.number : null,
    inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
    validator: (value) {
      if (required && (value ?? '').trim().isEmpty) return '입력해 주세요.';
      if (number && required && ((int.tryParse(value ?? '') ?? 0) <= 0)) {
        return '0보다 큰 수를 입력해 주세요.';
      }
      return null;
    },
  ),
);

class _Application extends StatefulWidget {
  const _Application({
    required this.record,
    required this.demo,
    required this.sample,
    required this.submit,
  });
  final Map<String, dynamic> record;
  final bool demo;
  final Future<Map<String, dynamic>> Function() sample;
  final Future<void> Function(Map<String, dynamic>) submit;
  @override
  State<_Application> createState() => _ApplicationState();
}

class _ApplicationState extends State<_Application> {
  final _form = GlobalKey<FormState>();
  late final year = TextEditingController(
    text: (widget.record['year'] ?? DateTime.now().year - 1).toString(),
  );
  late final corp = TextEditingController(
    text: widget.record['corpCode']?.toString(),
  );
  late final List<_Project> projects = [
    if (_rows(widget.record['projects']).isEmpty) _Project(),
    ..._rows(widget.record['projects']).map(_Project.new),
  ];
  late String claim =
      _fields
          .where((field) => field == widget.record['claimedField'])
          .firstOrNull ??
      _fields.first;
  bool busy = false;
  String? error;
  ({String name, String base64})? file;
  final requestId = _requestId();

  static String _requestId() {
    final random = Random.secure();
    return List.generate(
      20,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  Future<void> _choose({bool example = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final selected = example ? await widget.sample() : null;
      final next = selected == null
          ? await pickPdf()
          : (
              name: selected['name'] as String,
              base64: selected['base64'] as String,
            );
      if (!mounted || next == null) return;
      setState(() {
        file = next;
        if (example) {
          corp.text = '00000001';
          claim = _fields.first;
          final previous = List.of(projects);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            for (final p in previous) {
              p.dispose();
            }
          });
          projects
            ..clear()
            ..addAll([
              _Project({
                'field': _fields[0],
                'name': '가상 고객센터 운영',
                'won': 5400000000,
                'contractPage': 1,
                'settlementPage': 2,
              }),
              _Project({
                'field': _fields[1],
                'name': '가상 채용 운영',
                'won': 1800000000,
                'contractPage': 1,
                'settlementPage': 2,
              }),
              _Project({
                'field': _fields[2],
                'name': '가상 급여관리',
                'won': 1600000000,
                'contractPage': 1,
                'settlementPage': 2,
              }),
            ]);
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _submit() async {
    if (busy || !_form.currentState!.validate()) return;
    if (projects.any(
      (p) =>
          p.name.text.trim().isEmpty ||
          [
            p.won,
            p.contract,
            p.settlement,
          ].any((c) => (int.tryParse(c.text) ?? 0) < 1),
    )) {
      setState(() => error = '각 프로젝트의 이름·금액·증빙 쪽수를 확인해 주세요.');
      return;
    }
    final pdf = file;
    if (pdf == null) {
      setState(() => error = '과업과 정산 내역을 확인할 수 있는 PDF를 첨부해 주세요.');
      return;
    }
    if (corp.text.isNotEmpty && corp.text.length != 8) {
      setState(() => error = 'DART 고유번호는 숫자 8자리여야 합니다.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.submit({
        'requestId': requestId,
        'year': int.parse(year.text),
        'corpCode': corp.text,
        'claimedField': claim,
        'projects': projects.map((p) => p.payload).toList(),
        'file': {'name': pdf.name, 'base64': pdf.base64},
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    year.dispose();
    corp.dispose();
    for (final p in projects) {
      p.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        _field('회계연도', year, number: true, limit: 4),
        _field('DART 고유번호 (선택)', corp, number: true, required: false, limit: 8),
        DropdownButtonFormField<String>(
          initialValue: claim,
          decoration: const InputDecoration(labelText: '신청할 주력분야'),
          items: [
            for (final f in _fields) DropdownMenuItem(value: f, child: Text(f)),
          ],
          onChanged: busy ? null : (value) => setState(() => claim = value!),
        ),
        const SizedBox(height: 24),
        Text(
          '프로젝트별 매출',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 5),
        const Text('프로젝트명에는 고객 식별코드를 사용하고, 해당 연도에 매출로 인식한 금액을 원 단위로 적으세요.'),
        const SizedBox(height: 10),
        for (final (index, p) in projects.indexed)
          Padding(
            key: ObjectKey(p),
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: ExpansionTile(
                key: ObjectKey(p),
                initiallyExpanded: index == 0,
                maintainState: true,
                title: Text(
                  '프로젝트 ${index + 1}${p.name.text.isEmpty ? '' : ' · ${p.name.text}'}',
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: p.field,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '업무 분야'),
                    items: [
                      for (final f in _fields)
                        DropdownMenuItem(value: f, child: Text(f)),
                    ],
                    onChanged: busy ? null : (next) => p.field = next!,
                  ),
                  const SizedBox(height: 12),
                  _field('프로젝트명 또는 고객 식별코드', p.name, limit: 100),
                  _field('해당 연도 매출 (원)', p.won, number: true, limit: 15),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _field(
                          '계약서 쪽',
                          p.contract,
                          number: true,
                          limit: 3,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _field(
                          '정산서 쪽',
                          p.settlement,
                          number: true,
                          limit: 3,
                        ),
                      ),
                    ],
                  ),
                  if (projects.length > 1)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () {
                              setState(() => projects.remove(p));
                              WidgetsBinding.instance.addPostFrameCallback(
                                (_) => p.dispose(),
                              );
                            },
                      child: const Text('이 프로젝트 삭제'),
                    ),
                ],
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: busy || projects.length >= 25
                ? null
                : () => setState(() => projects.add(_Project())),
            icon: const Icon(Icons.add),
            label: const Text('프로젝트 추가'),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          '매출 집계표와 계약·정산 근거는 PDF 1개(4MB 이하)로 묶어 주세요. 고객사명·계좌·개인정보는 가려 주세요.',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!widget.demo)
              OutlinedButton.icon(
                onPressed: busy ? null : () => _choose(),
                icon: const Icon(Icons.attach_file),
                label: const Text('증빙 PDF 선택'),
              ),
            if (widget.demo)
              OutlinedButton.icon(
                onPressed: busy ? null : () => _choose(example: true),
                icon: const Icon(Icons.description_outlined),
                label: const Text('예시 프로젝트와 PDF 채우기'),
              ),
          ],
        ),
        if (file != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(file!.name),
          ),
        const SizedBox(height: 14),
        if (error != null) _Message(error!, isError: true),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: busy ? null : _submit,
            child: Text(busy ? '처리 중' : '검증 신청'),
          ),
        ),
      ],
    ),
  );
}

class _Review extends StatefulWidget {
  const _Review({
    required this.record,
    required this.call,
    required this.save,
    super.key,
  });
  final Map<String, dynamic> record;
  final Future<dynamic> Function(String, Map<String, dynamic>) call;
  final Future<void> Function(String, Map<String, dynamic>) save;
  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  final total = TextEditingController(),
      reference = TextEditingController(),
      note = TextEditingController(),
      hiring = TextEditingController();
  final reviewed = <int>{};
  String source = 'documents';
  String? error;
  bool busy = false;
  Map<String, dynamic> get scope => {
    'operatorId': widget.record['operatorId'] ?? widget.record['id'],
    'revision': widget.record['revision'],
  };

  Future<void> _work(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    for (final c in [total, reference, note, hiring]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = _rows(widget.record['projects']);
    final reviewable = widget.record['status'] == 'submitted';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.record['orgName']} · ${widget.record['year']}년',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        Text('신청 주력분야 · ${widget.record['claimedField']}'),
        const SizedBox(height: 12),
        if (AuroraStyle.isActive(context)) _VerifiedRevenue(widget.record),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => _work(() async {
                      final result = _record(
                        await widget.call('download', scope),
                      );
                      savePdf(
                        result['name'] as String,
                        result['base64'] as String,
                      );
                    }),
              icon: const Icon(Icons.download_outlined),
              label: const Text('증빙 PDF 내려받기'),
            ),
            if (reviewable &&
                (widget.record['corpCode']?.toString().isNotEmpty ?? false))
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => _work(() async {
                        final result = _record(
                          await widget.call('dartRevenue', scope),
                        );
                        if (!mounted) return;
                        setState(() {
                          source = 'dart';
                          total.text = result['totalWon'].toString();
                          reference.text = result['reference'].toString();
                        });
                      }),
                child: const Text('OpenDART 총매출 조회'),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (reviewable) ...[
          const Text('검토한 거래를 선택하세요. 과업과 정산 금액이 맞는 거래만 공개 비중에 포함합니다.'),
          for (final (index, row) in list.indexed)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: reviewed.contains(index),
              onChanged: busy
                  ? null
                  : (selected) => setState(
                      () => selected == true
                          ? reviewed.add(index)
                          : reviewed.remove(index),
                    ),
              title: AuroraStyle.isActive(context)
                  ? _EvidenceRow(row)
                  : Text('${row['field']} · ${_won(row['won'])}'),
              subtitle: AuroraStyle.isActive(context)
                  ? null
                  : Text(
                      '${row['name']} · 계약서 ${row['contractPage']}쪽 · 정산서 ${row['settlementPage']}쪽',
                    ),
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey(source),
            initialValue: source,
            decoration: const InputDecoration(labelText: '총매출 확인 출처'),
            items: const [
              DropdownMenuItem(value: 'documents', child: Text('재무제표증명·확인서')),
              DropdownMenuItem(value: 'dart', child: Text('OpenDART 별도재무제표')),
            ],
            onChanged: busy
                ? null
                : (next) => setState(() {
                    if (source != next) {
                      total.clear();
                      reference.clear();
                    }
                    source = next!;
                  }),
          ),
          const SizedBox(height: 12),
          if (source == 'dart')
            _Message(
              total.text.isEmpty
                  ? '회사 고유번호를 확인하고 OpenDART 총매출을 조회하세요.'
                  : 'OpenDART 별도 매출 · ${_won(total.text)}',
            )
          else ...[
            _field('확인한 총매출 (원)', total, number: true, limit: 15),
            _field('재무 자료명 또는 증빙 참조번호', reference, limit: 180),
          ],
          _field(
            '채용공고 교차 확인 (선택)',
            hiring,
            required: false,
            limit: 600,
            lines: 2,
            helper: '사이트·기간·채용 분야를 적으세요. 매출 계산에는 사용되지 않습니다.',
          ),
          _field('업체에 전달할 검토 메모', note, required: false, limit: 600, lines: 2),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: busy
                    ? null
                    : () => _work(() async {
                        if (reviewed.isEmpty ||
                            (int.tryParse(total.text) ?? 0) <= 0 ||
                            reference.text.trim().isEmpty) {
                          throw const FormatException(
                            '확인한 거래, 총매출과 출처를 입력해 주세요.',
                          );
                        }
                        await widget.save('review', {
                          ...scope,
                          'status': 'approved',
                          'totalWon': int.parse(total.text),
                          'source': source,
                          'reference': reference.text.trim(),
                          'rowIndices': reviewed.toList(),
                          'note': note.text.trim(),
                          'hiringNote': hiring.text.trim(),
                        });
                      }),
                child: const Text('검토 결과 공개'),
              ),
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => _work(() async {
                        if (note.text.trim().isEmpty) {
                          throw const FormatException('보완할 내용을 메모에 적어 주세요.');
                        }
                        await widget.save('review', {
                          ...scope,
                          'status': 'correction',
                          'note': note.text.trim(),
                          'hiringNote': hiring.text.trim(),
                        });
                      }),
                child: const Text('보완 요청'),
              ),
            ],
          ),
        ] else
          _Message('이 신청의 검토가 완료되었습니다. ${widget.record['note'] ?? ''}'),
        if (busy)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _Message(error!, isError: true),
          ),
      ],
    );
  }
}
