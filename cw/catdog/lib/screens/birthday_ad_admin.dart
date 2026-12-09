import 'package:catdog/psig_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'health_ui.dart';

const _statuses = {
  'submitted': '견적 대기',
  'awaiting_payment': '입금 대기',
  'approved': '승인',
  'paused': '일시 중지',
  'declined': '반려',
};
const _kst = Duration(hours: 9);
String _text(Object? value) => value is String ? value.trim() : '';
String _two(int v) => v.toString().padLeft(2, '0');
String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
DateTime? _timestamp(Object? value) => DateTime.tryParse(_text(value))?.toUtc();
String _localTime(Object? value) {
  final t = _timestamp(value)?.add(_kst);
  return t == null ? '' : '${_date(t)} ${_two(t.hour)}:${_two(t.minute)}';
}

String _amount(Object? won) {
  if (won is! int) return '';
  final grouped = won.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '$grouped원';
}

String _period(PsigJson row) {
  final start = _timestamp(row['startsAt'])?.add(_kst);
  final end = _timestamp(row['endsAt'])?.add(_kst);
  if (start == null || end == null) return '';
  bool midnight(DateTime d) =>
      d.hour == 0 &&
      d.minute == 0 &&
      d.second == 0 &&
      d.millisecond == 0 &&
      d.microsecond == 0;
  if (midnight(start) && midnight(end)) {
    return '${_date(start)} ~ ${_date(end.subtract(const Duration(days: 1)))} (한국 날짜)';
  }
  return '${_localTime(row['startsAt'])}부터 ${_localTime(row['endsAt'])} 직전까지 (한국 시각)';
}

DateTime? _koreanMidnight(String input) {
  final value = input.trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return null;
  final parsed = DateTime.tryParse('${value}T00:00:00Z');
  if (parsed == null || _date(parsed) != value || parsed.year < 1) return null;
  return parsed.subtract(_kst);
}

class PsigBirthdayAdAdmin extends StatefulWidget {
  const PsigBirthdayAdAdmin({required this.store, super.key});
  final PsigStore store;

  @override
  State<PsigBirthdayAdAdmin> createState() => _PsigBirthdayAdAdminState();
}

class _PsigBirthdayAdAdminState extends State<PsigBirthdayAdAdmin> {
  String filter = '', error = '', notice = '';
  String? cursor;
  bool loading = true, canManage = false;
  int sequence = 0;
  List<PsigJson> rows = [];

  @override
  void initState() {
    super.initState();
    _list();
  }

  @override
  void didUpdateWidget(PsigBirthdayAdAdmin oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      filter = '';
      notice = '';
      _list();
    }
  }

  void _forgetApplications(PsigException failure) {
    canManage = false;
    rows = [];
    cursor = null;
    notice = '';
    error = failure.message;
  }

  Future<void> _list({bool more = false}) async {
    final current = ++sequence;
    final after = more ? cursor : null;
    setState(() {
      loading = true;
      error = '';
      if (!more) {
        rows = [];
        cursor = null;
        canManage = false;
      }
    });
    try {
      if (widget.store.guest) throw const PsigException('운영자 계정으로 로그인해 주세요.');
      final result = await widget.store.action('birthday.adAdminList', {
        if (filter.isNotEmpty) 'status': filter,
        'cursor': ?after,
      });
      if (!mounted || current != sequence) return;
      if (result['canManageAds'] != true) {
        throw const PsigException(
          '광고 운영 권한이 필요합니다.',
          code: 'permission-denied',
        );
      }
      final items =
          (result['applications'] as List?)?.whereType<Map>().map(
            (r) => Map<String, dynamic>.from(r),
          ) ??
          const <PsigJson>[];
      setState(() {
        canManage = true;
        rows = {
          for (final row in [...rows, ...items])
            if (_text(row['id']).isNotEmpty) row['id']: row,
        }.values.toList();
        cursor = _text(result['nextCursor']).isEmpty
            ? null
            : _text(result['nextCursor']);
      });
    } catch (e) {
      if (mounted && current == sequence) {
        setState(() {
          error = actionError(e);
          if (e is PsigException &&
              ['permission-denied', 'unauthenticated'].contains(e.code)) {
            _forgetApplications(e);
          }
        });
      }
    } finally {
      if (mounted && current == sequence) setState(() => loading = false);
    }
  }

  Future<void> _review(PsigJson row, _Decision action) async {
    if (!canManage || loading) return;
    final store = widget.store;
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => _AdDecision(
          row: row,
          decision: action,
          preview: store.preview,
          submit: (values) async {
            if (!mounted || store != widget.store || !canManage) {
              throw const PsigException('현재 계정의 광고 운영 권한을 다시 확인해 주세요.');
            }
            try {
              await store.action('birthday.adAdmin${action.suffix}', {
                'id': row['id'],
                ...values,
              });
            } on PsigException catch (failure) {
              if (mounted &&
                  store == widget.store &&
                  const {
                    'permission-denied',
                    'unauthenticated',
                  }.contains(failure.code)) {
                setState(() => _forgetApplications(failure));
                if (context.mounted) Navigator.pop(context, false);
              }
              rethrow;
            }
          },
        ),
      ),
    );
    if (!mounted || store != widget.store || result != true) return;
    setState(() => notice = '${row['shopName']} · ${action.done}');
    await _list();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('생일 광고 운영'),
      actions: [
        IconButton(
          tooltip: '신청 목록 새로고침',
          onPressed: loading ? null : _list,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 36),
            children: [
              Text(
                '광고 신청 관리',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.store.preview
                    ? '체험용 신청과 가상 결제 내역을 사용합니다. 실제 청구나 입금은 발생하지 않습니다.'
                    : '신청을 검토하고 청구서와 입금 내역을 대조해 광고를 승인하세요.',
              ),
              if (canManage || filter.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final e in {'': '전체', ..._statuses}.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: filter == e.key,
                        onSelected: loading
                            ? null
                            : (_) {
                                if (filter != e.key) {
                                  filter = e.key;
                                  notice = '';
                                  _list();
                                }
                              },
                      ),
                  ],
                ),
              ],
              if (notice.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(liveRegion: true, child: Text(notice)),
                ),
              if (error.isNotEmpty) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: loading
                        ? null
                        : () => _list(more: canManage && cursor != null),
                    child: const Text('다시 조회'),
                  ),
                ),
              ],
              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: LinearProgressIndicator(semanticsLabel: '광고 신청 조회 중'),
                ),
              if (canManage && !loading && error.isEmpty && rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('이 상태의 광고 신청이 없습니다.'),
                ),
              for (final row in rows)
                _ApplicationRow(
                  key: ValueKey(row['id']),
                  row: row,
                  onDecision: loading ? null : (action) => _review(row, action),
                ),
              if (canManage && cursor != null)
                OutlinedButton(
                  onPressed: loading ? null : () => _list(more: true),
                  child: const Text('신청 더 보기'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum _Decision {
  quote('Quote', '견적 작성', '견적 등록', '견적을 등록했습니다.'),
  approve('Approve', '입금 확인', '입금 확인 후 승인', '광고를 승인했습니다.'),
  pause('Pause', '노출 중지', '노출 중지', '노출을 중지했습니다.'),
  resume('Resume', '노출 재개', '노출 재개', '노출을 재개했습니다.'),
  decline('Decline', '신청 반려', '반려 확정', '신청을 반려했습니다.');

  const _Decision(this.suffix, this.label, this.submit, this.done);
  final String suffix, label, submit, done;
}

class _ApplicationRow extends StatelessWidget {
  const _ApplicationRow({
    super.key,
    required this.row,
    required this.onDecision,
  });
  final PsigJson row;
  final ValueChanged<_Decision>? onDecision;

  @override
  Widget build(BuildContext context) {
    final state = _text(row['status']);
    final now = DateTime.now().toUtc();
    final end = _timestamp(row['endsAt']), start = _timestamp(row['startsAt']);
    final activeWindow = end != null && end.isAfter(now);
    final stage = state == 'approved' && start != null && end != null
        ? !activeWindow
              ? '승인 · 기간 종료'
              : start.isAfter(now)
              ? '승인 · 노출 예정'
              : '승인 · 노출 기간'
        : _statuses[state] ?? '상태 확인 필요';
    final actions = switch (state) {
      'submitted' => [_Decision.quote, _Decision.decline],
      'awaiting_payment' => [
        if (activeWindow) _Decision.approve,
        _Decision.decline,
      ],
      'approved' => [if (activeWindow) _Decision.pause],
      'paused' => [if (activeWindow) _Decision.resume],
      _ => <_Decision>[],
    };
    final detail = [
      ('신청 시각', _localTime(row['submittedAt'])),
      ('연락 이메일', _text(row['contactEmail'])),
      ('광고 문구', _text(row['description'])),
      ('연결 주소', _text(row['url'])),
      ('지역', _text(row['region'])),
      (
        '업종',
        (row['categories'] as List?)
                ?.whereType<String>()
                .map((s) => const {'cake': '케이크', 'treat': '간식'}[s] ?? s)
                .join(', ') ??
            '',
      ),
      (
        '대상',
        (row['species'] as List?)
                ?.whereType<String>()
                .map((s) => const {'dog': '강아지', 'cat': '고양이'}[s] ?? s)
                .join(', ') ??
            '',
      ),
      ('광고 기간', _period(row)),
      ('청구 금액', _amount(row['amountKrw'])),
      ('청구서 번호', _text(row['invoiceRef'])),
      ('납부 안내', _text(row['paymentInstructions'])),
      ('입금 확인 번호', _text(row['paymentRef'])),
      ('입금 확인 시각', _localTime(row['receivedAt'])),
      ('반려 사유', _text(row['reason'])),
    ];
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(
        _text(row['shopName']),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [stage, _text(row['title'])].where((s) => s.isNotEmpty).join(' · '),
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, value) in detail)
          if (value.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.labelMedium),
                  SelectableText(value),
                ],
              ),
            ),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final action in actions)
                  OutlinedButton(
                    onPressed: onDecision == null
                        ? null
                        : () => onDecision!(action),
                    child: Text(action.label),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AdDecision extends StatefulWidget {
  const _AdDecision({
    required this.row,
    required this.decision,
    required this.submit,
    required this.preview,
  });
  final PsigJson row;
  final _Decision decision;
  final Future<void> Function(PsigJson) submit;
  final bool preview;

  @override
  State<_AdDecision> createState() => _AdDecisionState();
}

class _AdDecisionState extends State<_AdDecision> {
  final form = GlobalKey<FormState>();
  final amount = TextEditingController(),
      start = TextEditingController(),
      end = TextEditingController();
  final reference = TextEditingController(), note = TextEditingController();
  bool working = false, confirmed = false;
  String error = '';

  @override
  void dispose() {
    for (final c in [amount, start, end, reference, note]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _needed(String? raw) => _text(raw).isEmpty ? '입력해 주세요.' : null;

  Future<void> _send() async {
    if (working) return;
    setState(() => error = '');
    final invalid = form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      await Scrollable.ensureVisible(invalid.first.context, alignment: .15);
      return;
    }
    final PsigJson values = {};
    switch (widget.decision) {
      case _Decision.quote:
        final from = _koreanMidnight(start.text)!;
        final until = _koreanMidnight(end.text)!.add(const Duration(days: 1));
        if (!until.isAfter(from) || !until.isAfter(DateTime.now().toUtc())) {
          setState(
            () => error = '마지막 날은 시작일과 같거나 이후여야 하며, 이미 끝난 기간으로 청구할 수 없습니다.',
          );
          return;
        }
        values.addAll({
          'amountKrw': int.parse(amount.text),
          'currency': 'KRW',
          'startsAt': from.toIso8601String(),
          'endsAt': until.toIso8601String(),
          'invoiceRef': reference.text.trim(),
          'paymentInstructions': note.text.trim(),
        });
      case _Decision.approve:
        if (!confirmed) {
          setState(() => error = '입금 내역을 대조한 뒤 확인 항목을 선택해 주세요.');
          return;
        }
        values.addAll({'received': true, 'paymentRef': reference.text.trim()});
      case _Decision.decline:
        values['reason'] = note.text.trim();
      case _Decision.pause:
      case _Decision.resume:
        break;
    }
    setState(() => working = true);
    try {
      await widget.submit(values);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = actionError(e));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> _pick(TextEditingController target, String label) async {
    final now = DateTime.now().toUtc().add(_kst);
    final original = (_koreanMidnight(target.text)?.add(_kst)) ?? now;
    final initial = DateTime(original.year, original.month, original.day);
    final result = await showHealthDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: label,
      fieldLabelText: '날짜',
      confirmText: '선택',
    );
    if (mounted && result != null) setState(() => target.text = _date(result));
  }

  Widget _dateField(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        enabled: !working,
        keyboardType: TextInputType.datetime,
        decoration: InputDecoration(
          labelText: label,
          hintText: 'YYYY-MM-DD',
          errorMaxLines: 3,
          suffixIcon: IconButton(
            tooltip: '$label 달력',
            onPressed: working ? null : () => _pick(controller, label),
            icon: const Icon(Icons.calendar_today_outlined),
          ),
        ),
        validator: (raw) => _koreanMidnight(raw ?? '') == null
            ? '날짜를 YYYY-MM-DD 형식으로 입력해 주세요.'
            : null,
      );

  @override
  Widget build(BuildContext context) {
    final action = widget.decision, row = widget.row;
    return PopScope(
      canPop: !working,
      child: Scaffold(
        appBar: AppBar(title: Text(action.label)),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                key: form,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _text(row['shopName']),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(_text(row['title'])),
                      if (widget.preview)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text('예시 광고 · 실제 청구나 입금은 발생하지 않습니다.'),
                        ),
                      const SizedBox(height: 18),
                      if (action == _Decision.quote) ...[
                        TextFormField(
                          controller: amount,
                          enabled: !working,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(16),
                          ],
                          decoration: const InputDecoration(
                            labelText: '청구 금액',
                            suffixText: '원',
                            errorMaxLines: 2,
                          ),
                          validator: (raw) {
                            final value = int.tryParse(raw ?? '');
                            return value == null ||
                                    value <= 0 ||
                                    value > 9000000000000000
                                ? '원 단위의 양수를 입력해 주세요.'
                                : null;
                          },
                        ),
                        const SizedBox(height: 16),
                        const Text('한국 날짜 기준으로 시작일과 마지막 날을 모두 포함합니다.'),
                        const SizedBox(height: 8),
                        _dateField(start, '광고 시작일'),
                        const SizedBox(height: 12),
                        _dateField(end, '광고 마지막 날'),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: reference,
                          enabled: !working,
                          maxLength: 100,
                          validator: _needed,
                          decoration: const InputDecoration(
                            labelText: '청구서 번호',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: note,
                          enabled: !working,
                          minLines: 3,
                          maxLines: 6,
                          maxLength: 800,
                          validator: _needed,
                          decoration: const InputDecoration(
                            labelText: '납부 안내',
                            alignLabelWithHint: true,
                            hintText: '광고주가 청구 금액을 납부할 방법과 확인 절차',
                          ),
                        ),
                      ] else if (action == _Decision.approve) ...[
                        Text(
                          '${_amount(row['amountKrw'])} · 청구서 ${_text(row['invoiceRef'])}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(_period(row)),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: reference,
                          enabled: !working,
                          maxLength: 100,
                          validator: _needed,
                          decoration: const InputDecoration(
                            labelText: '입금 확인 번호',
                            hintText: '대조할 수 있는 거래 또는 정산 번호',
                          ),
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(
                            widget.preview
                                ? '예시 거래에서 청구 금액의 입금을 확인했습니다.'
                                : '외부 입금 내역에서 청구 금액의 입금을 확인했습니다.',
                          ),
                          subtitle: const Text('승인하면 계약 기간에 광고를 노출할 수 있습니다.'),
                          value: confirmed,
                          onChanged: working
                              ? null
                              : (v) => setState(() => confirmed = v == true),
                        ),
                      ] else if (action == _Decision.decline) ...[
                        TextFormField(
                          controller: note,
                          enabled: !working,
                          minLines: 2,
                          maxLines: 5,
                          maxLength: 400,
                          validator: _needed,
                          decoration: const InputDecoration(
                            labelText: '광고주에게 전달할 반려 사유',
                            alignLabelWithHint: true,
                          ),
                        ),
                      ] else ...[
                        Text(
                          action == _Decision.pause
                              ? '이 광고의 노출을 중지합니다. 계약 기간이 남아 있으면 다시 노출할 수 있습니다.'
                              : '남은 계약 기간 동안 이 광고의 노출을 재개합니다.',
                        ),
                        const SizedBox(height: 8),
                        Text(_period(row)),
                      ],
                      if (error.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              error,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: working ? null : _send,
                        child: Text(working ? '처리 중…' : action.submit),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
