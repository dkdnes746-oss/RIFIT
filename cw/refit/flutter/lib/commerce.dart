import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'workspace.dart';

class CommercePage extends StatefulWidget {
  const CommercePage({
    super.key,
    required this.workspace,
    required this.promotion,
  });
  final Workspace workspace;
  final bool promotion;

  @override
  State<CommercePage> createState() => _CommercePageState();
}

typedef _Data = Map<String, dynamic>;

List<_Data> _rows(dynamic values) => [
  if (values is List)
    for (final value in values)
      if (value is Map) Map<String, dynamic>.from(value),
];

String _date(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

String _kst(dynamic source) {
  final time = DateTime.tryParse(
    source?.toString() ?? '',
  )?.toUtc().add(const Duration(hours: 9));
  if (time == null) return '—';
  return '${_date(time)} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

String _won(dynamic value) {
  final amount = value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
  return '$amount원';
}

const _statuses = {
  'requested': '견적 요청됨',
  'quoted': '견적 도착',
  'accepted': '정산 확인 대기',
  'settled': '결제 확인',
  'completed': '제공 완료',
  'cancelled': '신청 취소',
  'cancellationPending': '취소 정산 검토',
  'ended': '이용 종료',
};

String _error(Object error) =>
    error.toString().replaceFirst(RegExp(r'^Exception: '), '');

class _CommercePageState extends State<CommercePage> {
  final List<_Data> _orders = [];
  bool _management = false;
  bool _loading = true;
  String? _loadError;
  String? _next;
  int _generation = 0;

  Workspace get _ws => widget.workspace;
  _Data get _info =>
      Map<String, dynamic>.from((_ws.data['commerce'] as Map?) ?? {});
  bool get _preview => _ws.data['preview'] == true;
  bool get _promo => widget.promotion && _ws.role == 'operator';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void didUpdateWidget(CommercePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.promotion != oldWidget.promotion || oldWidget.workspace != _ws) {
      _management = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  Future<void> _load({bool more = false}) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _loadError = null;
      if (!more) {
        _orders.clear();
        _next = null;
      }
    });
    try {
      final response = await _ws.act('commerce.list', {
        'management': _management,
        if (more) 'after': _next,
      });
      if (!mounted || generation != _generation) return;
      setState(() {
        _orders.addAll(_rows(response['orders']));
        _next = response['next'] as String?;
        _loading = false;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _loadError = _error(error);
          _loading = false;
        });
      }
    }
  }

  Future<void> _form({
    required String title,
    required String action,
    required List<_Field> fields,
    required String button,
    required _Data payload,
    String? note,
  }) async {
    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _OrderDialog(
        title: title,
        fields: fields,
        button: button,
        note: note,
        submit: (values) =>
            _ws.act('commerce.$action', {...payload, ...values}),
      ),
    );
    if (submitted == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('신청 내역에 반영했습니다.')));
      await _load();
    }
  }

  void _request(_Data service) {
    final random = Random.secure();
    final requestId = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    _form(
      title: '${service['title']} 견적 요청',
      action: 'request',
      payload: {'sku': service['id'], 'requestId': requestId},
      fields: const [
        _Field('purpose', '희망 업무 범위', hint: '필요한 지원과 결과물을 적어 주세요.', lines: 3),
        _Field('desiredDate', '희망 시작일', date: true),
      ],
      button: '견적 요청',
      note: _preview
          ? '희망 범위를 입력하면 예시 견적이 도착합니다. 승인한 기능은 이 시안에서 무료로 체험할 수 있습니다.'
          : '견적을 받으면 기업 관리자가 금액과 제공 조건을 검토해 구매를 확정합니다.',
    );
  }

  Widget _section(String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
  );

  Widget _benefits(List<dynamic> features, {required bool paid}) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final feature in features)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: paid ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(feature.toString())),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final meta = _info;
    if (widget.promotion && _ws.role != 'operator') {
      return const Text('운영기업 홍보관의 열람, 찜, 제안 요청은 무료입니다.');
    }
    final active = _promo ? _ws.promoPro : _ws.workPro;
    final sku = _promo ? 'promotion' : 'work';
    final services = _rows(meta['services']);
    final selected = services.where((s) => s['id'] == sku).firstOrNull;
    final term = (meta['terms'] as Map?)?[sku];
    final title = _promo ? '홍보 구독' : '업무 구독 · 건별 서비스';
    final features =
        meta[_promo ? 'promoFeatures' : 'workFeatures'] as List? ?? [];
    final records = _orders.where(
      (o) =>
          _management ||
          (_promo ? o['sku'] == 'promotion' : o['sku'] != 'promotion'),
    );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subscription = DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          colors.primary.withValues(alpha: .07),
          colors.surface,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _section(_promo ? '홍보관 상단 노출' : '업무 구독'),
            if (active) ...[
              const SizedBox(height: 8),
              Text(
                _ws.data['instantAccess'] == true
                    ? '유료 기능 체험 중 · 0원'
                    : '이용 중 · 한국 시간 ${_kst(term)}까지',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 9),
            _benefits(features, paid: true),
            if (!active && selected != null) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => _request(selected),
                child: Text(_promo ? '홍보 구독 견적 요청' : '업무 구독 견적 요청'),
              ),
            ],
          ],
        ),
      ),
    );
    final free = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section('무료 기능'),
        const SizedBox(height: 9),
        _benefits(meta['freeFeatures'] as List? ?? [], paid: false),
      ],
    );
    final cases = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section('건별 서비스'),
        const SizedBox(height: 6),
        Text(
          '필요한 서비스의 견적을 개별 요청할 수 있습니다.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Divider(height: 1, color: colors.outlineVariant),
        for (final service in services.where((s) => s['type'] == 'case')) ...[
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            title: Text(
              service['title'].toString(),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            trailing: Text(
              '견적 요청',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
              ),
            ),
            onTap: () => _request(service),
          ),
          Divider(height: 1, color: colors.outlineVariant),
        ],
      ],
    );
    final history = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section(_management ? '전체 기업 신청 관리' : '우리 회사 신청 내역'),
        const SizedBox(height: 10),
        if (meta['canManage'] == true)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                setState(() => _management = !_management);
                _load();
              },
              icon: Icon(
                _management
                    ? Icons.business_outlined
                    : Icons.manage_accounts_outlined,
              ),
              label: Text(_management ? '우리 회사 내역으로' : 'RIFIT 운영자 관리'),
            ),
          ),
        if (_loadError != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(_loadError!, style: TextStyle(color: colors.error)),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _load(more: _orders.isNotEmpty),
              child: const Text('다시 불러오기'),
            ),
          ),
        ],
        if (!_loading && _loadError == null && records.isEmpty)
          Text(
            '견적 요청이 들어오면 이곳에서 내역을 확인할 수 있습니다.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        if (records.isNotEmpty)
          Divider(height: 1, color: colors.outlineVariant),
        for (final order in records) ...[
          _order(order),
          Divider(height: 1, color: colors.outlineVariant),
        ],
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: '신청 내역 불러오는 중'),
        if (_next != null && !_loading)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () => _load(more: true),
              child: const Text('이전 신청 더 보기'),
            ),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (_promo) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: SizedBox(width: double.infinity, child: subscription),
                ),
              ),
              const SizedBox(height: 28),
              history,
            ] else if (wide) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: subscription),
                  const SizedBox(width: 32),
                  Expanded(flex: 5, child: free),
                ],
              ),
              const SizedBox(height: 30),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: cases),
                  const SizedBox(width: 32),
                  Expanded(flex: 5, child: history),
                ],
              ),
            ] else ...[
              subscription,
              const SizedBox(height: 24),
              free,
              const SizedBox(height: 28),
              cases,
              const SizedBox(height: 28),
              history,
            ],
          ],
        );
      },
    );
  }

  Widget _order(_Data order) {
    final status = order['status'] as String? ?? '';
    final term = order['type'] == 'subscription';
    final expired =
        status == 'settled' &&
        term &&
        (DateTime.tryParse(order['termEnd'] ?? '')?.isBefore(DateTime.now()) ??
            false);
    final quote = order['quote'] as Map?;
    final id = {'orderId': order['id']};
    final canApprove = _info['canPurchase'] == true;
    final actions = <Widget>[];
    void add(
      String label,
      String action, {
      List<_Field> fields = const [],
      String? note,
    }) {
      actions.add(
        OutlinedButton(
          onPressed: () => _form(
            title: label,
            action: action,
            fields: fields,
            button: label,
            payload: id,
            note: note,
          ),
          child: Text(label),
        ),
      );
    }

    if (_management) {
      if (status == 'requested') {
        add(
          '견적 보내기',
          'quote',
          fields: [
            const _Field('totalKrw', '결제 총액 (원, 부가세 포함)', number: true),
            const _Field('scope', '제공 범위', lines: 2),
            const _Field(
              'schedule',
              '제공 일정',
              hint: '착수일과 완료 예정일을 포함해 주세요.',
              limit: 200,
            ),
            const _Field('deliverables', '제공 결과물', lines: 2),
            if (term) const _Field('termDays', '입금 확인일부터 이용 일수', number: true),
            const _Field(
              'paymentInstructions',
              '청구서 수령 및 정산 방법',
              lines: 2,
              limit: 500,
            ),
          ],
        );
      } else if (status == 'accepted' || status == 'cancellationPending') {
        if (status == 'cancellationPending') {
          add(
            '취소 정산 완료',
            'void',
            fields: const [_Field('resolution', '미입금 또는 환불 대조 기록', lines: 2)],
            note: '입금 여부와 환불 처리 상태를 확인한 뒤 신청을 종료합니다.',
          );
        }
        add(
          '입금 확인 기록',
          'settle',
          fields: const [
            _Field('totalKrw', '실제 확인한 원화 입금액', number: true),
            _Field('reference', '고유 정산 확인 번호', limit: 100),
          ],
          note:
              '청구서와 입금 기록을 대조한 뒤 등록하세요. 확정 견적 총액은 ${_won(quote?['totalKrw'])}입니다.',
        );
      } else if (status == 'settled' && !term) {
        add(
          '제공 완료 기록',
          'complete',
          fields: const [_Field('delivery', '결과물 및 전달 기록', lines: 3)],
        );
      }
    } else if (canApprove) {
      if (status == 'quoted') {
        add(
          '견적 승인',
          'accept',
          note: _preview
              ? '예시 견적을 승인하면 이 시안에서 해당 기능을 체험할 수 있습니다. 체험 금액은 0원입니다.'
              : '총 ${_won(quote?['totalKrw'])}의 제공 범위, 일정, 결과물을 확인했습니다. 승인 후 안내된 방법으로 정산해 주세요.',
        );
      }
      if (['requested', 'quoted', 'accepted'].contains(status)) {
        add(
          '신청 취소',
          'cancel',
          note: _preview
              ? '예시 견적 신청을 취소합니다.'
              : '견적 승인 전에는 즉시 취소됩니다. 승인한 신청은 RIFIT이 입금 여부를 대조한 뒤 취소를 확정합니다.',
        );
      }
      if (status == 'settled' && term && !expired) {
        add(
          '이용 조기 종료',
          'end',
          note: _preview
              ? '이 시안에서 사용 중인 구독 체험을 종료합니다.'
              : '확정하면 이 구독의 기능이 즉시 종료됩니다. 잔여 기간 정산은 기업의 계약 조건에 따릅니다.',
        );
      }
    }
    String label(String key) => order[key]?.toString() ?? '—';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final stateLabel = expired
        ? '기간 만료'
        : (_preview && status == 'settled'
              ? '체험 중'
              : _statuses[status] ?? status);
    final isActionable = status == 'quoted' || status == 'accepted';
    return ExpansionTile(
      key: PageStorageKey('commerce-${order['id']}-$_management'),
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
      title: Text(
        label('title'),
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Wrap(
          spacing: 9,
          runSpacing: 3,
          children: [
            Text(
              stateLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isActionable ? colors.primary : colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (quote?['totalKrw'] is num)
              Text(_won(quote!['totalKrw']), style: theme.textTheme.bodySmall),
            if (_management)
              Text(label('orgName'), style: theme.textTheme.bodySmall),
            Text(
              _kst(order['createdAt']),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      expandedAlignment: Alignment.centerLeft,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _line('희망 시작일', label('desiredDate')),
        _line('희망 범위', label('purpose')),
        if (quote != null) ...[
          _line('확정 견적', _won(quote['totalKrw'])),
          _line('제공 범위', quote['scope']),
          _line('일정', quote['schedule']),
          _line('결과물', quote['deliverables']),
          if (term) _line('이용 기간', '입금 확인일부터 ${quote['termDays']}일'),
          _line('정산 안내', quote['paymentInstructions']),
        ],
        if (order['termEnd'] != null)
          _line('약정 종료 (한국 시간)', _kst(order['termEnd'])),
        if (order['endedAt'] != null)
          _line('조기 종료 (한국 시간)', _kst(order['endedAt'])),
        if (order['resolution'] != null) _line('취소 처리', order['resolution']),
        if (order['delivery'] != null) _line('제공 기록', order['delivery']),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(spacing: 8, runSpacing: 6, children: actions),
          ),
        if (!canApprove && !_management && status == 'quoted')
          const Text('견적 승인은 회사 관리자에게 요청해 주세요.'),
      ],
    );
  }

  Widget _line(String label, dynamic value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          TextSpan(text: value?.toString() ?? '—'),
        ],
      ),
    ),
  );
}

class _Field {
  const _Field(
    this.key,
    this.label, {
    this.hint,
    this.lines = 1,
    this.limit = 700,
    this.number = false,
    this.date = false,
  });
  final String key, label;
  final String? hint;
  final int lines, limit;
  final bool number, date;
}

class _OrderDialog extends StatefulWidget {
  const _OrderDialog({
    required this.title,
    required this.fields,
    required this.button,
    required this.submit,
    this.note,
  });
  final String title, button;
  final String? note;
  final List<_Field> fields;
  final Future<dynamic> Function(_Data) submit;

  @override
  State<_OrderDialog> createState() => _OrderDialogState();
}

class _OrderDialogState extends State<_OrderDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _inputs = {
    for (final field in widget.fields) field.key: TextEditingController(),
  };
  bool _busy = false;
  String? _failure;
  @override
  void dispose() {
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final data = <String, dynamic>{};
      for (final field in widget.fields) {
        final value = _inputs[field.key]!.text.trim();
        data[field.key] = field.number ? int.parse(value) : value;
      }
      await widget.submit(data);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = _error(error);
        });
      }
    }
  }

  Future<void> _chooseDate(TextEditingController field) async {
    final kst = DateTime.now().toUtc().add(const Duration(hours: 9));
    final today = DateTime(kst.year, kst.month, kst.day);
    final result = await showDatePicker(
      context: context,
      helpText: '희망 시작일',
      cancelText: '취소',
      confirmText: '선택',
      initialDate: DateTime.tryParse(field.text) ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 3, 12, 31),
    );
    if (result != null && mounted) field.text = _date(result);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.note != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(widget.note!),
                ),
              for (final field in widget.fields)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: TextFormField(
                    controller: _inputs[field.key],
                    maxLines: field.lines,
                    readOnly: field.date,
                    enabled: !_busy,
                    keyboardType: field.number ? TextInputType.number : null,
                    inputFormatters: field.number
                        ? [FilteringTextInputFormatter.digitsOnly]
                        : null,
                    decoration: InputDecoration(
                      labelText: field.label,
                      hintText: field.hint,
                      border: const OutlineInputBorder(),
                      suffixIcon: field.date
                          ? const Icon(Icons.calendar_month_outlined)
                          : null,
                    ),
                    onTap: field.date
                        ? () => _chooseDate(_inputs[field.key]!)
                        : null,
                    validator: (v) {
                      final value = v?.trim() ?? '';
                      if (value.isEmpty) return '입력해 주세요.';
                      if (value.length > field.limit) {
                        return '${field.limit}자 이내로 입력해 주세요.';
                      }
                      if (field.number && (int.tryParse(value) ?? 0) < 1) {
                        return '1 이상의 수를 입력해 주세요.';
                      }
                      return null;
                    },
                  ),
                ),
              if (_failure != null)
                Text(
                  _failure!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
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
          onPressed: _busy ? null : _submit,
          child: Text(widget.button),
        ),
      ],
    ),
  );
}
