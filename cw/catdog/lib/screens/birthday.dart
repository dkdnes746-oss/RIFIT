import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../psig_palette.dart';
import '../psig_store.dart';
import 'health_ui.dart';
import 'hospitals.dart';

const _sage = Color(0xffEFF6EF);
const _line = Color(0xffBED5C8);
const _categories = {'cake': '생일 케이크', 'treat': '간식'};
const _species = {'dog': '강아지', 'cat': '고양이'};

class PsigBirthdays extends StatefulWidget {
  const PsigBirthdays({
    super.key,
    required this.store,
    this.onEditPet,
    this.onManageAds,
  });

  final PsigStore store;
  final VoidCallback? onEditPet, onManageAds;

  @override
  State<PsigBirthdays> createState() => _PsigBirthdaysState();
}

class _PsigBirthdaysState extends State<PsigBirthdays> {
  List<PsigJson> _shops = [];
  String? _speciesFilter, _cursor, _error;
  bool _loading = false, _canManageAds = false;
  int _shopRequest = 0;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_petChanged);
    _petChanged(refresh: true);
  }

  @override
  void didUpdateWidget(covariant PsigBirthdays oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_petChanged);
      widget.store.addListener(_petChanged);
      _canManageAds = false;
      _petChanged(refresh: true);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_petChanged);
    super.dispose();
  }

  void _petChanged({bool refresh = false}) {
    final value = activePet(widget.store)?['species'];
    final filter = _species.containsKey(value) ? value as String : null;
    if (!refresh && filter == _speciesFilter) return;
    _speciesFilter = filter;
    _load();
  }

  Future<void> _load({bool append = false}) async {
    final request = ++_shopRequest;
    final cursor = _cursor;
    setState(() {
      _error = null;
      _loading = !widget.store.guest;
      if (!append) {
        _shops = [];
        _cursor = null;
      }
    });
    if (widget.store.guest) return;
    try {
      final response = await widget.store.action('birthday.shops', {
        'species': ?_speciesFilter,
        if (append && cursor != null) 'cursor': cursor,
      });
      if (!mounted || request != _shopRequest) return;
      setState(() {
        _shops = [..._shops, ..._rows(response['shops'])];
        _cursor = _cursorOf(response);
        _canManageAds = response['canManageAds'] == true;
      });
    } catch (error) {
      if (mounted && request == _shopRequest) {
        setState(() => _error = _message(error, '광고 목록을 불러오지 못했어요.'));
      }
    } finally {
      if (mounted && request == _shopRequest) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final store = widget.store;
      final pet = activePet(store);
      return Scaffold(
        backgroundColor: _sage,
        appBar: AppBar(
          backgroundColor: _sage,
          foregroundColor: homeInk,
          title: const Text('반려동물 생일'),
          toolbarHeight: MediaQuery.textScalerOf(
            context,
          ).scale(kToolbarHeight).clamp(kToolbarHeight, double.infinity),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (store.pets.length > 1) ...[
                    PetControls(store: store, pet: pet),
                    const SizedBox(height: 12),
                  ],
                  _BirthdayCard(
                    pet: pet,
                    onEdit:
                        widget.onEditPet ??
                        () => showPetEditor(context, store, pet),
                  ),
                  const SizedBox(height: 16),
                  _Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const HealthHeading('생일 케이크·간식 찾기', color: homeInk),
                        const SizedBox(height: 5),
                        const Text('내 위치나 원하는 지역으로 가게를 찾아보세요.'),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          style: healthButton(psigPlum),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  backgroundColor: _sage,
                                  foregroundColor: homeInk,
                                ),
                                body: PsigHospitals(
                                  store: store,
                                  birthdayOnly: true,
                                ),
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.location_on_outlined),
                          label: const Text('주변 가게 찾기'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 23),
                  if (_shops.isNotEmpty || _loading || _error != null) ...[
                    const HealthHeading('생일 가게 광고', color: homeInk),
                    const SizedBox(height: 8),
                    if (store.preview)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text('체험 모드 · 예시 광고'),
                      ),
                    for (final shop in _shops)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _AdCard(shop: shop, preview: store.preview),
                      ),
                    if (_loading) const LinearProgressIndicator(),
                    if (_error case final message?)
                      _ErrorRetry(message: message, retry: () => _load()),
                    if (_cursor != null)
                      TextButton(
                        onPressed: _loading ? null : () => _load(append: true),
                        child: const Text('광고 더 보기'),
                      ),
                    const SizedBox(height: 12),
                  ],
                  _Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HealthHeading('가게 광고 신청', color: homeInk),
                        const SizedBox(height: 5),
                        const Text(
                          '반려동물 케이크와 간식 가게의 유료 광고를 신청하고 진행 상태를 확인할 수 있어요.',
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          style: _outlined(),
                          onPressed: () =>
                              showBirthdayAdApplication(context, store),
                          child: const Text('광고 신청·현황'),
                        ),
                        if (_canManageAds && widget.onManageAds != null)
                          TextButton(
                            onPressed: widget.onManageAds,
                            child: const Text('광고 관리'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _BirthdayCard extends StatelessWidget {
  const _BirthdayCard({required this.pet, required this.onEdit});
  final HealthRow? pet;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final birthday = DateTime.tryParse(valueOf(pet?['birthday']));
    final next = birthday == null ? null : _nextBirthday(birthday);
    final enabled = pet?['birthdayReminderEnabled'] == true && birthday != null;
    return _Card(
      fill: psigLavender,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.cake_outlined, size: 31, color: psigPlum),
          const SizedBox(height: 9),
          HealthHeading(
            pet == null
                ? '생일을 등록해 주세요'
                : '${valueOf(pet?['name'], '반려동물')}의 생일',
            color: homeInk,
          ),
          const SizedBox(height: 6),
          if (birthday != null && next != null) ...[
            Semantics(
              label: next.days == 0 ? '오늘 생일이에요!' : '생일까지 ${next.days}일',
              excludeSemantics: true,
              child: Text(
                next.days == 0 ? '오늘 생일이에요!' : 'D-${next.days}',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  color: psigPlum,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              next.date.day == birthday.day
                  ? shortDate(birthday)
                  : '등록한 생일 ${shortDate(birthday)} · 다음 기념일 ${shortDate(next.date)}',
            ),
            const SizedBox(height: 5),
            Text(enabled ? '생일 알림 켜짐 · 매년 생일 오전 9시 (한국 시간)' : '생일 알림 꺼짐'),
          ] else
            const Text('생일을 등록하면 남은 날짜를 확인하고 알림을 켤 수 있어요.'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: _outlined(),
            onPressed: onEdit,
            icon: Icon(
              pet == null ? Icons.add_rounded : Icons.edit_calendar_outlined,
            ),
            label: Text(pet == null ? '반려동물 추가' : '생일·알림 설정'),
          ),
        ],
      ),
    );
  }
}

({DateTime date, int days}) _nextBirthday(DateTime birthday) {
  final now = DateTime.now().toUtc().add(const Duration(hours: 9));
  final today = DateTime.utc(now.year, now.month, now.day);
  DateTime occurrence(int year) {
    final month = birthday.month;
    final last = DateTime.utc(year, month + 1, 0).day;
    return DateTime.utc(year, month, birthday.day.clamp(1, last));
  }

  final current = occurrence(today.year);
  final next = current.isBefore(today) ? occurrence(today.year + 1) : current;
  return (date: next, days: next.difference(today).inDays);
}

class _AdCard extends StatelessWidget {
  const _AdCard({required this.shop, required this.preview});
  final PsigJson shop;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final link = preview ? null : _site(valueOf(shop['url']));
    final details = [
      valueOf(shop['shopName']),
      valueOf(shop['region']),
      _labels(shop['categories'], _categories),
    ].where((detail) => detail.isNotEmpty).join(' · ');
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _AdBadge(),
          const SizedBox(height: 7),
          HealthHeading(
            valueOf(shop['title'], valueOf(shop['shopName'])),
            color: homeInk,
          ),
          if (details.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(details),
            ),
          if (valueOf(shop['description']).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(valueOf(shop['description'])),
            ),
          if (link != null)
            TextButton.icon(
              onPressed: () => _openSite(context, link),
              icon: const Icon(Icons.open_in_new_outlined),
              label: const Text('가게 웹사이트'),
            ),
        ],
      ),
    );
  }
}

Future<void> showBirthdayAdApplication(BuildContext context, PsigStore store) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: psigWhite,
      showDragHandle: true,
      builder: (_) => _AdApplications(store: store),
    );

class _AdApplications extends StatefulWidget {
  const _AdApplications({required this.store});
  final PsigStore store;

  @override
  State<_AdApplications> createState() => _AdApplicationsState();
}

enum _AdField {
  shopName('가게 이름', 80),
  title('광고 제목', 100),
  description('광고 소개', 600),
  region('가게 지역', 80),
  url('가게 웹사이트 주소 (https)', 1500, keyboard: TextInputType.url),
  contactEmail('담당자 이메일', 254, keyboard: TextInputType.emailAddress);

  const _AdField(this.label, this.limit, {this.keyboard});
  final String label;
  final int limit;
  final TextInputType? keyboard;
}

class _AdApplicationsState extends State<_AdApplications> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _fields = {
    for (final field in _AdField.values) field: TextEditingController(),
  };
  final _chosenCategories = <String>{};
  final _chosenSpecies = <String>{};
  List<PsigJson> _applications = [];
  String? _cursor, _error, _fingerprint, _requestId, _notice;
  bool _editing = false, _loading = false, _saving = false;

  @override
  void initState() {
    super.initState();
    if (!widget.store.guest) _load();
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.store.action('birthday.adMine', {
        if (append && _cursor != null) 'cursor': _cursor,
      });
      if (!mounted) return;
      setState(() {
        final rows = _rows(response['applications']);
        _applications = append ? [..._applications, ...rows] : rows;
        _cursor = _cursorOf(response);
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = _message(error, '신청 현황을 불러오지 못했어요.'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _validate(_AdField field, String? text) {
    final value = text?.trim() ?? '';
    if (value.isEmpty) return '입력해 주세요.';
    if (field == _AdField.url && _site(value) == null) {
      return 'https 주소를 입력해 주세요.';
    }
    if (field == _AdField.contactEmail &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) {
      return '이메일 주소를 확인해 주세요.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    if (_chosenCategories.isEmpty || _chosenSpecies.isEmpty) {
      setState(() => _error = '판매 품목과 대상 반려동물을 선택해 주세요.');
      return;
    }
    final values = {
      for (final entry in _fields.entries)
        entry.key.name: entry.value.text.trim(),
      'categories': _chosenCategories.toList()..sort(),
      'species': _chosenSpecies.toList()..sort(),
    };
    final fingerprint = jsonEncode(values);
    if (fingerprint != _fingerprint) {
      _fingerprint = fingerprint;
      _requestId = psigId();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final response = await widget.store.action('birthday.adApply', {
        ...values,
        'requestId': _requestId,
      });
      if (!mounted) return;
      final submitted = response['application'];
      if (submitted is! PsigJson) {
        throw const PsigException('신청 접수를 확인하지 못했어요. 다시 시도해 주세요.');
      }
      for (final field in _fields.values) {
        field.clear();
      }
      _chosenCategories.clear();
      _chosenSpecies.clear();
      _fingerprint = null;
      _requestId = null;
      _scroll.jumpTo(0);
      setState(() {
        _editing = false;
        _applications = [
          submitted,
          ..._applications.where((item) => item['id'] != submitted['id']),
        ];
        _notice = widget.store.preview ? '체험용 신청을 저장했어요.' : '광고 신청을 접수했어요.';
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = _message(error, '광고 신청을 접수하지 못했어요.'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _setEditing(bool editing) {
    _scroll.jumpTo(0);
    setState(() {
      _editing = editing;
      _error = null;
      _notice = null;
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        18,
        0,
        18,
        MediaQuery.viewInsetsOf(context).bottom + 22,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 530),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HealthHeading(
                _editing ? '가게 광고 신청서' : '광고 신청·현황',
                color: homeInk,
              ),
              if (widget.store.preview)
                const Text('체험 모드 · 실제 신청과 결제가 진행되지 않아요.'),
              const SizedBox(height: 12),
              if (widget.store.guest)
                const Text('전화번호로 로그인하면 광고를 신청할 수 있어요.')
              else if (_editing)
                _applicationForm()
              else
                ..._applicationStatus(),
              if (_error case final message?) ...[
                const SizedBox(height: 8),
                Semantics(liveRegion: true, child: Text(message)),
                if (!_editing)
                  TextButton(
                    onPressed: _loading ? null : () => _load(),
                    child: const Text('다시 시도'),
                  ),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _applicationStatus() => [
    if (_notice case final notice?)
      Semantics(liveRegion: true, child: Text(notice)),
    FilledButton(
      style: healthButton(psigPlum),
      onPressed: _loading ? null : () => _setEditing(true),
      child: const Text('새 광고 신청'),
    ),
    const SizedBox(height: 9),
    if (_applications.isNotEmpty)
      TextButton.icon(
        onPressed: _loading ? null : () => _load(),
        icon: const Icon(Icons.refresh_outlined),
        label: const Text('현황 새로고침'),
      ),
    if (_loading) const LinearProgressIndicator(),
    if (!_loading && _error == null && _applications.isEmpty)
      const Text('아직 신청한 광고가 없어요.'),
    for (final item in _applications)
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: _ApplicationCard(application: item),
      ),
    if (_cursor != null)
      TextButton(
        onPressed: _loading ? null : () => _load(append: true),
        child: const Text('신청 더 보기'),
      ),
  ];

  Widget _applicationForm() => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('신청 내용을 검토한 뒤 광고 기간과 결제 안내를 이 화면에서 알려드려요.'),
        for (final field in _AdField.values) ...[
          const SizedBox(height: 10),
          ExcludeSemantics(child: Text(field.label)),
          Semantics(
            label: field.label,
            child: TextFormField(
              controller: _fields[field],
              enabled: !_saving,
              keyboardType: field.keyboard,
              maxLines: field == _AdField.description ? 3 : 1,
              maxLength: field.limit,
              validator: (value) => _validate(field, value),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
          ),
        ],
        const SizedBox(height: 13),
        const Text('판매 품목'),
        _chips(_categories, _chosenCategories),
        const SizedBox(height: 8),
        const Text('대상 반려동물'),
        _chips(_species, _chosenSpecies),
        const SizedBox(height: 12),
        FilledButton(
          style: healthButton(psigPlum),
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? '신청을 접수하는 중이에요' : '광고 신청 보내기'),
        ),
        TextButton(
          onPressed: _saving ? null : () => _setEditing(false),
          child: const Text('신청 현황으로'),
        ),
      ],
    ),
  );

  Widget _chips(Map<String, String> options, Set<String> selected) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final entry in options.entries)
        FilterChip(
          label: Text(entry.value),
          selected: selected.contains(entry.key),
          onSelected: _saving
              ? null
              : (on) => setState(() {
                  if (on) {
                    selected.add(entry.key);
                  } else {
                    selected.remove(entry.key);
                  }
                }),
        ),
    ],
  );
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({required this.application});
  final PsigJson application;

  @override
  Widget build(BuildContext context) {
    final status = switch (application['status']) {
      'awaiting_payment' => '결제 확인 대기',
      'approved' => '승인',
      'paused' => '일시 중지',
      'declined' => '반려',
      'submitted' => '검토 대기',
      _ => '상태 확인 중',
    };
    final starts = _dateText(application['startsAt']);
    final ends = _dateText(application['endsAt']);
    final amount = application['amountKrw'];
    return _Card(
      fill: _sage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            status,
            style: const TextStyle(
              color: psigPlum,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          HealthHeading(valueOf(application['shopName']), color: homeInk),
          if (valueOf(application['title']).isNotEmpty)
            Text(valueOf(application['title'])),
          if (starts != null && ends != null) Text('광고 기간 $starts ~ $ends'),
          if (amount is int && amount > 0) Text('광고비 ${_won(amount)}원'),
          if (valueOf(application['invoiceRef']).isNotEmpty)
            Text('청구 번호 ${valueOf(application['invoiceRef'])}'),
          if (valueOf(application['paymentInstructions']).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(valueOf(application['paymentInstructions'])),
            ),
          if (valueOf(application['reason']).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(valueOf(application['reason'])),
            ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.fill = psigWhite});
  final Widget child;
  final Color fill;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: _line),
    ),
    child: child,
  );
}

class _AdBadge extends StatelessWidget {
  const _AdBadge();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: psigLavender,
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: _line),
    ),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(
        '유료 광고',
        style: TextStyle(color: psigPlum, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(message),
      TextButton(onPressed: retry, child: const Text('다시 시도')),
    ],
  );
}

List<PsigJson> _rows(Object? value) =>
    value is List ? value.whereType<PsigJson>().toList() : const [];

String? _cursorOf(PsigJson response) =>
    response['nextCursor'] is String ? response['nextCursor'] as String : null;

String _labels(Object? value, Map<String, String> names) => value is List
    ? value.map((key) => names[key]).whereType<String>().join(' · ')
    : '';

ButtonStyle _outlined() => OutlinedButton.styleFrom(
  foregroundColor: psigPlum,
  backgroundColor: psigWhite,
  minimumSize: const Size(48, 48),
  side: const BorderSide(color: psigPlum),
);

String _message(Object error, String fallback) =>
    error is PsigException ? error.message : fallback;

Uri? _site(String input) {
  final link = Uri.tryParse(input.trim());
  if (link == null ||
      link.scheme != 'https' ||
      link.host.isEmpty ||
      link.userInfo.isNotEmpty) {
    return null;
  }
  return link;
}

Future<void> _openSite(BuildContext context, Uri site) async {
  try {
    if (await launchUrl(site, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // A browser may be unavailable or block a launch request.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('가게 웹사이트를 열지 못했어요.')));
  }
}

String? _dateText(Object? input) {
  final date = DateTime.tryParse(valueOf(input));
  if (date == null) return null;
  final korea = date.toUtc().add(const Duration(hours: 9));
  return '${korea.year}년 ${shortDate(korea)}';
}

String _won(int amount) => amount.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);
