import 'package:catdog/psig_palette.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../psig_store.dart';
import 'health_ui.dart';

const _product = 'psig_care_pass_14d';
const _stages = ['D7', 'D14'];
const _checkInLabels = {
  'same': '평소와 비슷해요',
  'better': '나아졌어요',
  'worse': '불편함이 늘었어요',
  'unsure': '잘 모르겠어요',
};
const _reviewLabels = {
  'summary': '관찰 요약',
  'nextSteps': '다음에 살필 점',
  'clinicQuestions': '진료 때 확인할 질문',
};
const _example =
    '매일 같은 시간에 식사량을 기록해 주세요.\n'
    '평소와 비교해 활동량이 달라졌는지 살펴봐 주세요.\n'
    '다음 진료 때 변화가 시작된 날짜를 알려 주세요.';
const _line = psigPlum;
const _surface = psigWhite;
const _maxRecords = 10;
const _gap = SizedBox(height: 12);

PsigJson _map(Object? value) => value is PsigJson ? value : const {};
List<PsigJson> _rows(Object? value) =>
    value is List ? value.whereType<PsigJson>().toList() : const [];
List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];
Set<int> _done(Object? value) =>
    value is List ? value.whereType<int>().toSet() : const {};
int _day(Object? value) => value is num ? value.toInt().clamp(1, 14) : 1;
int _reviewDay(String stage) => stage == 'D7' ? 7 : 14;

DateTime? _koreaDay(Object? value) {
  final instant = DateTime.tryParse(valueOf(value));
  if (instant == null) return null;
  final korea = instant.toUtc().add(const Duration(hours: 9));
  return DateTime.utc(korea.year, korea.month, korea.day);
}

String _date(Object? value) {
  final day = _koreaDay(value);
  return day == null ? '' : shortDate(day);
}

String _recordLabel(PsigJson item) {
  final value = item['value'];
  final kind = HealthKind.of(item);
  final unit = switch (kind) {
    HealthKind.weight => ' kg',
    HealthKind.water => ' mL',
    HealthKind.walk => '분',
    _ => '',
  };
  return [
    _date(item['at']),
    kind.title,
    if (unit.isNotEmpty && value is num) '$value$unit',
    valueOf(item['note']),
  ].where((part) => part.isNotEmpty).join(' · ');
}

class PsigCarePass extends StatefulWidget {
  const PsigCarePass({super.key, required this.store});

  final PsigStore store;

  @override
  State<PsigCarePass> createState() => _PsigCarePassState();
}

class _PsigCarePassState extends State<PsigCarePass> {
  PsigJson _data = const {};
  String? _selected;
  String? _price;
  String? _message;
  bool _loading = false;
  bool _setup = false;
  int _purchaseVersion = 0;

  PsigStore get _store => widget.store;
  bool get _enabled => _data['enabled'] == true;
  bool get _vet => _store.isVet;
  int get _credits => (_data['credits'] as num?)?.toInt() ?? 0;
  List<PsigJson> get _passes => _rows(_data['passes']);

  @override
  void initState() {
    super.initState();
    _purchaseVersion = _store.purchaseNoticeVersion;
    _store.addListener(_purchaseChanged);
    _refresh();
  }

  @override
  void didUpdateWidget(PsigCarePass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store == _store) return;
    oldWidget.store.removeListener(_purchaseChanged);
    _store.addListener(_purchaseChanged);
    _purchaseVersion = _store.purchaseNoticeVersion;
    _data = const {};
    _selected = null;
    _setup = false;
    _loading = false;
    _price = null;
    _refresh();
  }

  @override
  void dispose() {
    _store.removeListener(_purchaseChanged);
    super.dispose();
  }

  void _purchaseChanged() {
    if (_purchaseVersion == _store.purchaseNoticeVersion) return;
    if (_loading) return;
    _purchaseVersion = _store.purchaseNoticeVersion;
    _refresh();
  }

  Future<T?> _operation<T>(Future<T> Function(PsigStore) run) async {
    if (_loading) return null;
    final store = _store;
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      return await run(store);
    } catch (error) {
      if (mounted && store == _store) {
        final message = error is PsigException
            ? error.message
            : '처리하지 못했습니다. 잠시 후 다시 시도해 주세요.';
        setState(() => _message = message);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
      return null;
    } finally {
      if (mounted && store == _store) {
        setState(() => _loading = false);
        _purchaseChanged();
      }
    }
  }

  Future<void> _load(PsigStore store) async {
    if (store.guest) return;
    final data = await store.action('carePass.list');
    if (!mounted || store != _store) return;
    setState(() {
      _data = data;
      if (!_passes.any((row) => row['id'] == _selected)) {
        _selected = _passes.firstOrNull?['id'] as String?;
      }
      if (_credits == 0) _setup = false;
      _price = null;
    });
    if (data['enabled'] != true ||
        store.preview ||
        store.isVet ||
        _credits > 0) {
      return;
    }
    final items = await store.products();
    if (!mounted || store != _store) return;
    setState(
      () => _price = items
          .where((item) => item.id == _product)
          .firstOrNull
          ?.price,
    );
  }

  Future<void> _refresh() async => _operation(_load);

  Future<void> _buy() async {
    if (!_enabled || _vet || (!_store.preview && _price == null)) return;
    await _operation((store) async {
      await store.buy(_product);
      await _load(store);
      if (mounted && store == _store && _credits > 0) {
        setState(() => _setup = true);
      }
    });
  }

  Future<void> _switchRole(bool vet) async => _operation((store) async {
    store.setDemoRole(vet);
    setState(() {
      _setup = false;
      _selected = null;
      _data = const {};
    });
    await _load(store);
  });

  Future<List<String>?> _draft(String text) => _operation((store) async {
    final response = await store.action('carePass.draft', {'sourceText': text});
    return _strings(response['items']);
  });

  Future<List<String>?> _draftPhoto() =>
      _operation<List<String>?>((store) async {
        if (_data['photoEnabled'] != true) return null;
        final photo = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          requestFullMetadata: false,
          maxWidth: 1800,
          maxHeight: 1800,
        );
        if (photo == null || !mounted || store != _store) return null;
        if (await photo.length() > 8 * 1024 * 1024) {
          throw const PsigException('더 작은 사진을 선택하거나 병원 안내를 직접 입력해 주세요.');
        }
        final jpeg = await compute(_draftJpeg, await photo.readAsBytes());
        if (!mounted || store != _store) return null;
        if (jpeg == null) {
          throw const PsigException(
            '사진을 읽을 수 없어요. 다른 사진을 선택하거나 병원 안내를 직접 입력해 주세요.',
          );
        }
        final response = await store.action('carePass.draft', {
          'photoBase64': base64Encode(jpeg),
          'photoConsent': true,
        });
        return _strings(response['items']);
      });

  Future<void> _mutate(String action, PsigJson payload) async =>
      _operation((store) async {
        final response = await store.action(action, payload);
        if (!mounted || store != _store) return;
        final updated = _map(response['pass']);
        final id = updated['id'];
        if (id is! String) return;
        setState(() {
          _selected = id;
          if (action == 'carePass.start') _setup = false;
          _data = {
            ..._data,
            'passes': [updated, ..._passes.where((pass) => pass['id'] != id)],
          };
        });
        if (action == 'carePass.start') await _load(store);
      });

  Future<void> _share(PsigJson pass, String stage) async {
    final selected = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (context) =>
            _ShareReview(pass: pass, stage: stage, records: _store.records),
      ),
    );
    if (!mounted || selected == null) return;
    await _mutate('carePass.share', {
      'id': pass['id'],
      'stage': stage,
      'recordIds': selected,
      'consent': true,
    });
  }

  Future<void> _review(PsigJson pass, String stage) async {
    final review = await Navigator.of(context).push<PsigJson>(
      MaterialPageRoute(
        builder: (context) => _ComposeReview(pass: pass, stage: stage),
      ),
    );
    if (!mounted || review == null) return;
    await _mutate('carePass.review', {
      'id': pass['id'],
      'stage': stage,
      ...review,
    });
  }

  Future<void> _export(PsigJson pass) async => _operation((store) async {
    final reply = await store.action('carePass.report', {'id': pass['id']});
    final report = _map(reply['report']);
    if (report.isEmpty) throw const PsigException('완료된 요약을 불러오지 못했습니다.');
    final bytes = await buildCarePassPdf(report, preview: store.preview);
    if (!mounted || _store != store) return;
    await Printing.sharePdf(bytes: bytes, filename: 'psig-care-pass.pdf');
  });

  @override
  Widget build(BuildContext context) {
    final pass = _passes.where((row) => row['id'] == _selected).firstOrNull;
    final reviewing = _vet && pass?['mine'] != true;
    return _CarePage(
      key: ValueKey((pass?['id'], _setup, reviewing)),
      title: '14일 케어 패스',
      actions: [
        IconButton(
          tooltip: '케어 패스 이용 방법',
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (context) => const _CareHelp()),
          ),
          icon: const Icon(Icons.help_outline_rounded),
        ),
      ],
      onRefresh: _refresh,
      children: [
        if (_store.preview) ...[
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('체험 역할', style: TextStyle(color: homeQuiet)),
              _Choice(
                label: '보호자',
                selected: !_vet,
                onTap: _loading ? null : () => _switchRole(false),
              ),
              _Choice(
                label: '수의사',
                selected: _vet,
                onTap: _loading ? null : () => _switchRole(true),
              ),
            ],
          ),
          _gap,
        ],
        if (_loading)
          const LinearProgressIndicator(
            color: homeGreen,
            backgroundColor: homeLeaf,
          ),
        if (_message case final message?) ...[
          _gap,
          Semantics(
            liveRegion: true,
            child: Text(message, style: const TextStyle(color: psigPlum)),
          ),
        ],
        if (_loading && _data.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Text('케어 패스 정보를 불러오는 중이에요.'),
          )
        else if (_setup && _enabled && !_vet)
          _CareSetup(
            store: _store,
            vets: _rows(_data['vets']),
            busy: _loading,
            onDraft: _draft,
            onPhotoDraft: _data['photoEnabled'] == true ? _draftPhoto : null,
            onCancel: () => setState(() => _setup = false),
            onStart: (data) => _mutate('carePass.start', data),
          )
        else if (pass != null) ...[
          if (_passes.length > 1) ...[
            _Select(
              label: '케어 패스 선택',
              value: _selected,
              items: {
                for (final row in _passes)
                  row['id'] as String:
                      '${valueOf(_map(row['pet'])['name'], '반려동물')} · ${_date(row['startedAt'])}',
              },
              onChange: _loading
                  ? null
                  : (picked) => setState(() => _selected = picked),
            ),
            _gap,
          ],
          _CareCase(
            key: ValueKey((pass['id'], reviewing)),
            pass: pass,
            preview: _store.preview,
            vet: reviewing,
            busy: _loading,
            onDemoDay: (day) =>
                _mutate('carePass.demoDay', {'id': pass['id'], 'day': day}),
            onCheckIn: (day, value, done) => _mutate('carePass.checkIn', {
              'id': pass['id'],
              'day': day,
              'value': value,
              'done': done,
            }),
            onShare: (stage) => _share(pass, stage),
            onReview: (stage) => _review(pass, stage),
            onExport: () => _export(pass),
          ),
          if (!_vet && _enabled && _credits > 0) ...[
            _gap,
            OutlinedButton(
              onPressed: _loading ? null : () => setState(() => _setup = true),
              child: const Text('새 케어 패스 설정'),
            ),
          ],
        ] else if (_vet)
          const _Panel(child: _Plain('아직 배정된 케어 패스가 없습니다.'))
        else if (_enabled)
          _Offer(
            preview: _store.preview,
            price: _price,
            credits: _credits,
            busy: _loading,
            onBuy: _buy,
            onSetup: () => setState(() => _setup = true),
          )
        else
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HealthHeading('케어 패스 준비 중', color: homeInk),
                const SizedBox(height: 8),
                _Plain(
                  _store.guest
                      ? '계정으로 로그인한 뒤 케어 패스를 확인할 수 있어요.'
                      : '참여 수의사와 케어 패스 이용 가능 여부를 확인하는 중이에요.',
                ),
                TextButton(
                  onPressed: _loading || _store.guest ? null : _refresh,
                  child: const Text('다시 확인'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

Uint8List? _draftJpeg(Uint8List original) {
  final decoder = img.findDecoderForData(original);
  final info = decoder?.startDecode(original);
  if (info == null || info.width * info.height > 16 * 1024 * 1024) return null;
  final first = decoder?.decodeFrame(0);
  if (first == null) return null;
  final oriented = img.bakeOrientation(first);
  final scale = math.min(1.0, 1800 / math.max(oriented.width, oriented.height));
  final resized = scale == 1.0
      ? oriented
      : img.copyResize(
          oriented,
          width: math.max(1, (oriented.width * scale).round()),
          height: math.max(1, (oriented.height * scale).round()),
        );
  // Copy pixels to a fresh raster so EXIF and location metadata cannot be sent.
  final clean = img.Image(width: resized.width, height: resized.height);
  img.fill(clean, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(clean, resized);
  for (final quality in const [88, 78, 68, 58]) {
    final jpeg = img.encodeJpg(clean, quality: quality);
    if (jpeg.length <= 300 * 1024) return jpeg;
  }
  return null;
}

class _CarePage extends StatelessWidget {
  const _CarePage({
    super.key,
    required this.title,
    required this.children,
    this.actions,
    this.onRefresh,
  });

  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(17, 11, 17, 28),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: children,
    );
    return Scaffold(
      backgroundColor: homePaper,
      appBar: AppBar(
        title: Text(title),
        toolbarHeight: MediaQuery.textScalerOf(
          context,
        ).scale(kToolbarHeight).clamp(kToolbarHeight, double.infinity),
        actions: actions,
        backgroundColor: homePaper,
        foregroundColor: homeInk,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: onRefresh == null
                ? list
                : RefreshIndicator(onRefresh: onRefresh!, child: list),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.fill = _surface});
  final Widget child;
  final Color fill;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _line),
    ),
    padding: const EdgeInsets.all(14),
    child: child,
  );
}

class _Plain extends StatelessWidget {
  const _Plain(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(color: homeQuiet, height: 1.48));
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        foregroundColor: selected ? psigWhite : psigPlum,
        backgroundColor: selected ? psigPlum : psigWhite,
        side: BorderSide(color: selected ? homeGreen : _line),
      ),
      child: Text(label),
    ),
  );
}

class _Select extends StatelessWidget {
  const _Select({
    required this.label,
    required this.value,
    required this.items,
    required this.onChange,
  });
  final String label;
  final String? value;
  final Map<String, String> items;
  final ValueChanged<String?>? onChange;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey((label, value)),
    initialValue: items.containsKey(value) ? value : null,
    isExpanded: true,
    isDense: false,
    itemHeight: null,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    items: [
      for (final item in items.entries)
        DropdownMenuItem(value: item.key, child: Text(item.value)),
    ],
    onChanged: onChange,
  );
}

class _Offer extends StatelessWidget {
  const _Offer({
    required this.preview,
    required this.price,
    required this.credits,
    required this.busy,
    required this.onBuy,
    required this.onSetup,
  });
  final bool preview, busy;
  final String? price;
  final int credits;
  final VoidCallback onBuy, onSetup;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Panel(
        fill: psigLavender,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.event_note_outlined, size: 30, color: homeGreen),
            const SizedBox(height: 10),
            const HealthHeading(
              '병원 안내를 바탕으로\n14일 동안 함께 살펴요',
              color: homeInk,
              large: true,
            ),
            const SizedBox(height: 8),
            const _Plain('집에서 달라진 점을 기록하고 7일차와 14일차에 수의사에게 공유해요.'),
            if (preview || price != null) ...[
              const SizedBox(height: 15),
              Text(
                preview ? '79,000원' : price!,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: homeGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (preview) const _Plain('파일럿 예시 가격 · 체험은 결제되지 않아요.'),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      const _Schedule(),
      const SizedBox(height: 18),
      if (credits > 0)
        FilledButton(
          style: healthButton(homeGreen),
          onPressed: busy ? null : onSetup,
          child: const Text('돌봄 계획 설정'),
        )
      else if (preview || price != null)
        FilledButton(
          style: healthButton(homeGreen),
          onPressed: busy ? null : onBuy,
          child: Text(preview ? '케어 패스 체험하기' : '케어 패스 구매'),
        )
      else
        const _Plain('현재 스토어의 케어 패스 상품을 확인할 수 없어요.'),
    ],
  );
}

class _Schedule extends StatelessWidget {
  const _Schedule({this.start});
  final DateTime? start;

  @override
  Widget build(BuildContext context) {
    final begins = start;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HealthHeading('돌봄 일정', color: homeInk),
        const SizedBox(height: 7),
        for (final entry in const [
          (1, '계획 시작과 매일 체크인'),
          (7, '첫 수의사 검토 요청'),
          (14, '마지막 검토 요청과 요약'),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.event_outlined, size: 20, color: homeGreen),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '${entry.$1}일차${begins == null ? '' : ' · ${shortDate(begins.add(Duration(days: entry.$1 - 1)))}'}  ${entry.$2}',
                    style: const TextStyle(color: homeInk, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CareSetup extends StatefulWidget {
  const _CareSetup({
    required this.store,
    required this.vets,
    required this.busy,
    required this.onDraft,
    required this.onPhotoDraft,
    required this.onStart,
    required this.onCancel,
  });

  final PsigStore store;
  final List<PsigJson> vets;
  final bool busy;
  final Future<List<String>?> Function(String) onDraft;
  final Future<List<String>?> Function()? onPhotoDraft;
  final Future<void> Function(PsigJson) onStart;
  final VoidCallback onCancel;

  @override
  State<_CareSetup> createState() => _CareSetupState();
}

class _CareSetupState extends State<_CareSetup> {
  final _form = GlobalKey<FormState>();
  final _source = TextEditingController();
  final _plan = TextEditingController();
  String _requestId = psigId();
  String? _pet;
  String? _vet;
  bool _editingPlan = false;
  bool _examplePhoto = false;
  bool _consent = false;
  bool _photoConsent = false;

  @override
  void initState() {
    super.initState();
    _pet = activePet(widget.store)?['id'] as String?;
    _vet = widget.vets.firstOrNull?['id'] as String?;
  }

  @override
  void dispose() {
    _source.dispose();
    _plan.dispose();
    super.dispose();
  }

  List<String> get _instructions => _plan.text
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  Future<void> _addPet() async {
    await showPetEditor(context, widget.store);
    if (mounted) {
      setState(() => _pet = activePet(widget.store)?['id'] as String?);
    }
  }

  void _chooseExample() {
    setState(() {
      _source.text = _example;
      _examplePhoto = true;
      _editingPlan = false;
      _consent = false;
    });
  }

  Future<void> _generate() async {
    final instructions = await widget.onDraft(_source.text.trim());
    _fillPlan(instructions);
  }

  Future<void> _generateFromPhoto() async {
    if (!_photoConsent || widget.onPhotoDraft == null) return;
    setState(() => _photoConsent = false);
    final instructions = await widget.onPhotoDraft!();
    _fillPlan(instructions);
  }

  void _fillPlan(List<String>? instructions) {
    if (!mounted || instructions == null) return;
    setState(() {
      _plan.text = instructions.join('\n');
      _editingPlan = true;
      _consent = false;
    });
  }

  Future<void> _start() async {
    if (!_form.currentState!.validate() ||
        !_consent ||
        _pet == null ||
        _vet == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    await widget.onStart({
      'petId': _pet,
      'vetId': _vet,
      'requestId': _requestId,
      'instructions': _instructions,
      'consent': true,
    });
  }

  @override
  Widget build(BuildContext context) {
    final pets = {
      for (final pet in widget.store.pets)
        if (pet['id'] case final String id) id: valueOf(pet['name'], '반려동물'),
    };
    final vets = {
      for (final vet in widget.vets)
        if (vet['id'] case final String id) id: valueOf(vet['name'], '수의사'),
    };
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HealthHeading('돌봄 계획 설정', color: homeInk, large: true),
          _gap,
          if (pets.isEmpty)
            TextButton(
              onPressed: widget.busy ? null : _addPet,
              child: const Text('반려동물 추가'),
            )
          else
            _Select(
              label: '반려동물',
              value: _pet,
              items: pets,
              onChange: widget.busy
                  ? null
                  : (pet) => setState(() {
                      _pet = pet;
                      _requestId = psigId();
                      _consent = false;
                      _photoConsent = false;
                      _editingPlan = false;
                      _examplePhoto = false;
                      _source.clear();
                      _plan.clear();
                    }),
            ),
          _gap,
          _Select(
            label: '검토할 수의사',
            value: _vet,
            items: vets,
            onChange: widget.busy
                ? null
                : (vet) => setState(() {
                    _vet = vet;
                    _consent = false;
                    _requestId = psigId();
                  }),
          ),
          const SizedBox(height: 19),
          const HealthHeading('병원에서 들은 안내', color: homeInk),
          const SizedBox(height: 6),
          const _Plain('병원에서 받은 안내를 입력하면 체크할 일을 초안으로 정리해요.'),
          if (widget.store.preview) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.busy ? null : _chooseExample,
                icon: const Icon(Icons.image_outlined),
                label: const Text('예시 사진과 안내 불러오기'),
              ),
            ),
            if (_examplePhoto)
              _Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AspectRatio(
                        aspectRatio: 2.6,
                        child: Image.asset(
                          'assets/images/mocha-camera.webp',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    const _Plain('반려동물 관찰 사진 예시 · 이 화면에서만 표시됩니다.'),
                  ],
                ),
              ),
          ],
          if (!widget.store.preview && widget.onPhotoDraft != null) ...[
            _gap,
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '안내문 사진으로 초안 만들기',
                    style: TextStyle(
                      color: homeGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const _Plain(
                    '동의한 경우에만 사진을 Google Vertex AI에 한 번 전송해 문구를 읽어요. PSIG는 원본 사진을 저장하지 않아요. 하루 3회까지 사용할 수 있어요.',
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _photoConsent,
                    activeColor: homeGreen,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('사진을 한 번 전송하는 데 동의해요.'),
                    onChanged: widget.busy
                        ? null
                        : (value) =>
                              setState(() => _photoConsent = value ?? false),
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.busy || !_photoConsent
                        ? null
                        : _generateFromPhoto,
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('안내문 사진 선택'),
                  ),
                  const _Plain('초안은 원본 병원 안내와 대조한 뒤 확인해 주세요.'),
                ],
              ),
            ),
          ],
          _gap,
          TextFormField(
            controller: _source,
            enabled: !widget.busy,
            minLines: 3,
            maxLines: 6,
            maxLength: 4000,
            decoration: const InputDecoration(
              labelText: '병원 안내 텍스트',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton(
                onPressed: widget.busy || _source.text.trim().isEmpty
                    ? null
                    : _generate,
                child: const Text('계획 초안 만들기'),
              ),
              TextButton(
                onPressed: widget.busy || _editingPlan
                    ? null
                    : () => setState(() => _editingPlan = true),
                child: const Text('직접 작성'),
              ),
            ],
          ),
          if (_editingPlan) ...[
            const SizedBox(height: 20),
            const HealthHeading('실행할 일 확인', color: homeInk),
            const SizedBox(height: 6),
            const _Plain('한 줄에 한 가지씩 적고 병원에서 받은 안내와 일치하는지 확인해 주세요.'),
            _gap,
            TextFormField(
              controller: _plan,
              enabled: !widget.busy,
              minLines: 3,
              maxLines: 9,
              maxLength: 4000,
              decoration: const InputDecoration(
                labelText: '돌봄 계획',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_consent) setState(() => _consent = false);
              },
              validator: (_) {
                final lines = _instructions;
                if (lines.isEmpty) return '실행할 일을 한 가지 이상 적어 주세요.';
                if (lines.length > 16 ||
                    lines.any((line) => line.length > 500)) {
                  return '최대 16가지, 한 줄에 500자까지 입력할 수 있어요.';
                }
                return null;
              },
            ),
            _gap,
            _Schedule(start: _koreaDay(DateTime.now().toIso8601String())),
            _gap,
            CheckboxListTile(
              value: _consent,
              activeColor: homeGreen,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                '${vets[_vet] ?? '선택한 수의사'}에게 반려동물 정보와 확인한 돌봄 계획을 공유하는 데 동의해요.',
              ),
              onChanged: widget.busy
                  ? null
                  : (value) => setState(() => _consent = value ?? false),
            ),
            _gap,
            FilledButton(
              style: healthButton(homeGreen),
              onPressed:
                  widget.busy ||
                      !_consent ||
                      !pets.containsKey(_pet) ||
                      !vets.containsKey(_vet)
                  ? null
                  : _start,
              child: const Text('일정 확인하고 시작'),
            ),
          ],
          TextButton(
            onPressed: widget.busy ? null : widget.onCancel,
            child: const Text('이전으로'),
          ),
        ],
      ),
    );
  }
}

class _CareCase extends StatefulWidget {
  const _CareCase({
    super.key,
    required this.pass,
    required this.preview,
    required this.vet,
    required this.busy,
    required this.onDemoDay,
    required this.onCheckIn,
    required this.onShare,
    required this.onReview,
    required this.onExport,
  });

  final PsigJson pass;
  final bool preview, vet, busy;
  final ValueChanged<int> onDemoDay;
  final void Function(int, String, List<int>) onCheckIn;
  final ValueChanged<String> onShare, onReview;
  final VoidCallback onExport;

  @override
  State<_CareCase> createState() => _CareCaseState();
}

class _CareCaseState extends State<_CareCase> {
  int? _selectedDay;
  String? _checkIn;
  Set<int>? _checkedTasks;

  @override
  void didUpdateWidget(_CareCase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pass['currentDay'] != widget.pass['currentDay'] ||
        oldWidget.pass['demoDay'] != widget.pass['demoDay']) {
      _checkIn = null;
      _selectedDay = null;
      _checkedTasks = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pass = widget.pass;
    final name = valueOf(_map(pass['pet'])['name'], '반려동물');
    final start = _koreaDay(pass['startedAt']);
    final today = _koreaDay(DateTime.now().toIso8601String())!;
    final fallback = start == null || widget.preview
        ? 1
        : today.difference(start).inDays + 1;
    final day = _day(pass['currentDay'] ?? pass['demoDay'] ?? fallback);
    final selectedDay = (_selectedDay ?? day).clamp(1, day);
    final status = pass['status'];
    final completed = status == 'completed';
    final cancelled = status == 'cancelled';
    final active = status == 'active';
    final checkpoints = _map(pass['checkpoints']);
    final checkIns = _map(pass['checkIns']);
    final stage = selectedDay <= 7 ? 'D7' : 'D14';
    final savedRow = _map(checkIns['$selectedDay']);
    final saved = valueOf(savedRow['value']);
    final selectedValue = _checkIn ?? saved;
    final instructions = _strings(pass['instructions']);
    final savedTasks = _done(savedRow['done']);
    final checked = _checkedTasks ?? savedTasks;
    final tasksChanged =
        checked.length != savedTasks.length || !checked.containsAll(savedTasks);
    final canEdit =
        active &&
        (widget.preview || fallback <= 14) &&
        _map(checkpoints[stage])['status'] == 'scheduled';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Panel(
          fill: psigLavender,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HealthHeading('$name의 14일 돌봄', color: homeInk, large: true),
              const SizedBox(height: 7),
              _Plain(
                cancelled
                    ? '케어 패스가 취소되었습니다.'
                    : '${completed ? '완료' : '$day일차 · 진행 중'}${start == null ? '' : ' · ${shortDate(start)} ~ ${shortDate(start.add(const Duration(days: 13)))}'}',
              ),
              if (valueOf(pass['vetName']).isNotEmpty)
                _Plain('담당 수의사 · ${valueOf(pass['vetName'])}'),
              if (!cancelled) ...[
                _gap,
                Semantics(
                  label: '14일 중 $day일차',
                  child: Row(
                    children: [
                      for (var i = 1; i <= 14; i++)
                        Expanded(
                          child: Container(
                            height: 5,
                            margin: const EdgeInsets.only(right: 2),
                            decoration: BoxDecoration(
                              color: i <= day ? homeGreen : psigWhite,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: psigPlum),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (widget.preview && !widget.vet && active) ...[
          _gap,
          Wrap(
            spacing: 7,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const _Plain('체험 날짜 이동'),
              for (final target in const [1, 7, 14])
                _Choice(
                  label: '$target일차',
                  selected: day == target,
                  onTap: widget.busy || day >= target
                      ? null
                      : () => widget.onDemoDay(target),
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        if (widget.vet && instructions.isNotEmpty) ...[
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HealthHeading('확인한 돌봄 계획', color: homeInk),
                const SizedBox(height: 7),
                for (final item in instructions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _Plain('• $item'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (!widget.vet && !cancelled) ...[
          const HealthHeading('매일 체크인', color: homeInk),
          const SizedBox(height: 7),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Select(
                  label: '체크인 날짜',
                  value: '$selectedDay',
                  items: {
                    for (var i = 1; i <= day; i++)
                      '$i':
                          '$i일차${start == null ? '' : ' · ${shortDate(start.add(Duration(days: i - 1)))}'}${checkIns.containsKey('$i') ? ' · 기록됨' : ''}',
                  },
                  onChange: widget.busy
                      ? null
                      : (next) => setState(() {
                          _selectedDay = int.tryParse(next ?? '');
                          _checkIn = null;
                          _checkedTasks = null;
                        }),
                ),
                if (instructions.isNotEmpty) ...[
                  _gap,
                  const Text(
                    '확인한 돌봄 계획',
                    style: TextStyle(
                      color: homeInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final (index, instruction) in instructions.indexed)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: checked.contains(index),
                      activeColor: homeGreen,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(instruction),
                      onChanged: !canEdit || widget.busy
                          ? null
                          : (value) => setState(() {
                              _checkedTasks = {...checked};
                              if (value == true) {
                                _checkedTasks!.add(index);
                              } else {
                                _checkedTasks!.remove(index);
                              }
                            }),
                    ),
                ],
                _gap,
                if (canEdit) ...[
                  const _Plain('이날 반려동물의 모습이 평소와 어떻게 달랐나요?'),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    children: [
                      for (final option in _checkInLabels.entries)
                        _Choice(
                          label: option.value,
                          selected: option.key == selectedValue,
                          onTap: widget.busy
                              ? null
                              : () => setState(() => _checkIn = option.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: healthButton(homeGreen),
                    onPressed:
                        widget.busy ||
                            selectedValue.isEmpty ||
                            (selectedValue == saved && !tasksChanged)
                        ? null
                        : () => widget.onCheckIn(
                            selectedDay,
                            selectedValue,
                            checked.toList()..sort(),
                          ),
                    child: Text(saved.isEmpty ? '체크인 저장' : '체크인 수정'),
                  ),
                ] else
                  _Plain(_checkInLabels[saved] ?? '이 날짜에 작성한 체크인이 없습니다.'),
                if (saved.isNotEmpty) const _Plain('체크인 기록을 저장했어요.'),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (!cancelled) ...[
          const HealthHeading('수의사 검토', color: homeInk),
          const SizedBox(height: 7),
          for (final stage in _stages) ...[
            _ReviewStage(
              stage: stage,
              data: _map(checkpoints[stage]),
              vet: widget.vet,
              currentDay: day,
              previousStatus: stage == 'D14'
                  ? _map(checkpoints['D7'])['status']
                  : null,
              busy: widget.busy,
              onShare: () => widget.onShare(stage),
              onReview: () => widget.onReview(stage),
            ),
            _gap,
          ],
        ],
        if (completed && !widget.vet)
          FilledButton.icon(
            style: healthButton(homeGreen),
            onPressed: widget.busy ? null : widget.onExport,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('14일 요약 PDF 공유'),
          ),
      ],
    );
  }
}

class _ReviewStage extends StatelessWidget {
  const _ReviewStage({
    required this.stage,
    required this.data,
    required this.vet,
    required this.currentDay,
    required this.previousStatus,
    required this.busy,
    required this.onShare,
    required this.onReview,
  });

  final String stage;
  final PsigJson data;
  final bool vet, busy;
  final int currentDay;
  final Object? previousStatus;
  final VoidCallback onShare, onReview;

  @override
  Widget build(BuildContext context) {
    final day = _reviewDay(stage);
    final date = _date(data['dueAt']);
    final state = data['status'];
    final submitted = state == 'submitted';
    final reviewed = state == 'reviewed';
    final ready =
        currentDay >= day &&
        (stage == 'D7' ||
            previousStatus == 'submitted' ||
            previousStatus == 'reviewed');
    final label = reviewed
        ? '검토 완료'
        : submitted
        ? '검토 대기'
        : ready
        ? '공유 가능'
        : '예정';
    final review = _map(data['review']);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$day일차 검토${date.isEmpty ? '' : ' · $date'}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: homeInk,
              fontWeight: FontWeight.w700,
            ),
          ),
          _Plain(label),
          if (vet && (submitted || reviewed)) ...[
            _gap,
            _SharedInfo(
              checkIns: _rows(data['sharedCheckIns']),
              records: _rows(data['sharedRecords']),
            ),
          ],
          if (reviewed) ...[
            _gap,
            for (final entry in _reviewLabels.entries)
              if (valueOf(review[entry.key]) case final String text
                  when text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.value,
                        style: const TextStyle(
                          color: homeGreen,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      _Plain(text),
                    ],
                  ),
                ),
          ],
          if (!vet && ready && !submitted && !reviewed) ...[
            _gap,
            OutlinedButton.icon(
              onPressed: busy ? null : onShare,
              icon: const Icon(Icons.lock_outline_rounded),
              label: Text('$day일차 공유 항목 선택'),
            ),
          ],
          if (vet && submitted) ...[
            _gap,
            FilledButton(
              style: healthButton(homeGreen),
              onPressed:
                  busy || (stage == 'D14' && previousStatus != 'reviewed')
                  ? null
                  : onReview,
              child: Text('$day일차 검토 작성'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShareReview extends StatefulWidget {
  const _ShareReview({
    required this.pass,
    required this.stage,
    required this.records,
  });
  final PsigJson pass;
  final String stage;
  final List<PsigJson> records;

  @override
  State<_ShareReview> createState() => _ShareReviewState();
}

class _ShareReviewState extends State<_ShareReview> {
  final _selected = <String>{};
  bool _consent = false;

  @override
  Widget build(BuildContext context) {
    final stage = widget.stage;
    final day = _reviewDay(stage);
    final checks =
        _map(widget.pass['checkIns']).values
            .whereType<PsigJson>()
            .where(
              (row) => day == 7 ? _day(row['day']) <= 7 : _day(row['day']) >= 8,
            )
            .toList()
          ..sort((a, b) => _day(a['day']).compareTo(_day(b['day'])));
    final records = widget.records.where(
      (row) =>
          row['petId'] == widget.pass['petId'] &&
          row['id'] is String &&
          row['pending'] != true &&
          row['syncStatus'] != 'pending',
    );
    return _CarePage(
      title: '$day일차 공유 항목',
      children: [
        HealthHeading(
          '${valueOf(widget.pass['vetName'], '담당 수의사')}에게 보낼 내용',
          color: homeInk,
        ),
        const SizedBox(height: 7),
        _Plain('확인한 돌봄 계획과 ${day == 7 ? '1~7' : '8~14'}일차 체크인을 함께 보냅니다.'),
        _gap,
        _Panel(
          child: _SharedInfo(
            checkIns: checks,
            records: const [],
            instructions: _strings(widget.pass['instructions']),
          ),
        ),
        const SizedBox(height: 18),
        const HealthHeading('함께 보낼 건강 기록', color: homeInk),
        const SizedBox(height: 5),
        const _Plain('원하는 기록만 최대 10개까지 선택할 수 있어요.'),
        if (records.isEmpty) const _Plain('선택할 수 있는 저장된 기록이 없습니다.'),
        for (final row in records)
          CheckboxListTile(
            value: _selected.contains(row['id']),
            contentPadding: EdgeInsets.zero,
            activeColor: homeGreen,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(_recordLabel(row)),
            onChanged:
                _selected.length >= _maxRecords &&
                    !_selected.contains(row['id'])
                ? null
                : (checked) => setState(() {
                    final id = row['id'] as String;
                    if (checked == true) {
                      _selected.add(id);
                    } else {
                      _selected.remove(id);
                    }
                    _consent = false;
                  }),
          ),
        _gap,
        _Plain('건강 기록 ${_selected.length}개 선택'),
        CheckboxListTile(
          value: _consent,
          contentPadding: EdgeInsets.zero,
          activeColor: homeGreen,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('위에 표시된 내용을 수의사에게 공유하는 데 동의합니다.'),
          subtitle: const Text('검토를 요청하면 이 단계의 공유 항목이 확정됩니다.'),
          onChanged: (checked) => setState(() => _consent = checked ?? false),
        ),
        _gap,
        FilledButton(
          style: healthButton(homeGreen),
          onPressed: !_consent
              ? null
              : () => Navigator.of(context).pop(_selected.toList()),
          child: const Text('동의하고 검토 요청'),
        ),
      ],
    );
  }
}

class _ComposeReview extends StatefulWidget {
  const _ComposeReview({required this.pass, required this.stage});
  final PsigJson pass;
  final String stage;

  @override
  State<_ComposeReview> createState() => _ComposeReviewState();
}

class _ComposeReviewState extends State<_ComposeReview> {
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final key in _reviewLabels.keys) key: TextEditingController(),
  };

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _map(_map(widget.pass['checkpoints'])[widget.stage]);
    final name = valueOf(_map(widget.pass['pet'])['name'], '반려동물');
    return _CarePage(
      title: '${_reviewDay(widget.stage)}일차 검토 작성',
      children: [
        HealthHeading('$name의 공유 자료', color: homeInk),
        _gap,
        _Panel(
          child: _SharedInfo(
            checkIns: _rows(data['sharedCheckIns']),
            records: _rows(data['sharedRecords']),
            instructions: _strings(widget.pass['instructions']),
          ),
        ),
        const SizedBox(height: 18),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final field in _reviewLabels.entries) ...[
                TextFormField(
                  controller: _fields[field.key],
                  minLines: 2,
                  maxLines: 6,
                  maxLength: field.key == 'summary' ? 1500 : 1000,
                  decoration: InputDecoration(
                    labelText: field.value,
                    alignLabelWithHint: true,
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      field.key == 'summary' && valueOf(value).isEmpty
                      ? '관찰 요약을 작성해 주세요.'
                      : null,
                ),
                const SizedBox(height: 8),
              ],
              FilledButton(
                style: healthButton(homeGreen),
                onPressed: () {
                  if (_form.currentState!.validate()) {
                    Navigator.of(context).pop({
                      for (final field in _fields.entries)
                        field.key: field.value.text.trim(),
                    });
                  }
                },
                child: const Text('검토 결과 보내기'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CareHelp extends StatelessWidget {
  const _CareHelp();

  @override
  Widget build(BuildContext context) => const _CarePage(
    title: '케어 패스 이용 방법',
    children: [
      _Schedule(),
      SizedBox(height: 17),
      HealthHeading('보호자', color: homeInk),
      _Plain(
        '병원 안내를 돌봄 계획으로 확인하고 매일 집에서 본 변화를 남겨요. 7일차와 14일차에 체크인과 함께 보낼 기록을 확인한 뒤 검토를 요청하세요.',
      ),
      SizedBox(height: 17),
      HealthHeading('수의사', color: homeInk),
      _Plain('보호자가 공유한 자료를 바탕으로 관찰 요약, 다음에 살필 점, 진료 때 확인할 질문을 작성해요.'),
      SizedBox(height: 17),
      HealthHeading('마지막 요약', color: homeInk),
      _Plain('두 번의 검토를 마치면 진료 때 함께 볼 한 장짜리 PDF를 보호자가 직접 공유할 수 있어요.'),
    ],
  );
}

String _excerpt(String source, int limit) {
  final line = source.replaceAll(RegExp(r'\s+'), ' ').trim();
  final chars = line.runes.toList();
  return chars.length <= limit
      ? line
      : '${String.fromCharCodes(chars.take(limit - 1))}…';
}

/// Formats the completed, consented report as one A4 page.
Future<Uint8List> buildCarePassPdf(
  PsigJson report, {
  required bool preview,
}) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansKR-Regular.ttf'),
  );
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  final stages = _map(report['checkpoints']);
  final plan = _strings(report['instructions']);
  final checks = _rows(report['checkIns']);
  final pet = _map(report['pet']);
  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 13, bottom: 4),
    child: pw.Text(
      text,
      style: const pw.TextStyle(
        fontSize: 13,
        color: PdfColor.fromInt(0xff18594F),
      ),
    ),
  );
  pw.Widget line(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 2),
    child: pw.Text(text, style: const pw.TextStyle(fontSize: 10)),
  );
  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(37),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('PSIG 14일 케어 패스 요약', style: const pw.TextStyle(fontSize: 23)),
          pw.SizedBox(height: 5),
          if (preview) line('체험용 예시 보고서'),
          line(
            '${valueOf(pet['name'], '반려동물')} · ${valueOf(report['vetName'], '담당 수의사')}',
          ),
          line(
            '${_date(report['startedAt'])} 시작 · ${_date(report['completedAt'])} 완료',
          ),
          heading('확인한 돌봄 계획'),
          for (final item in plan.take(5)) line('• ${_excerpt(item, 88)}'),
          if (plan.length > 5)
            line('나머지 ${plan.length - 5}개 항목은 앱에서 확인할 수 있어요.'),
          heading('공유한 체크인 ${checks.length}건'),
          if (checks.isEmpty) line('공유한 체크인이 없습니다.'),
          if (checks.isNotEmpty)
            line(
              [
                for (final entry in _checkInLabels.entries)
                  if (checks.any((row) => row['value'] == entry.key))
                    '${entry.value} ${checks.where((row) => row['value'] == entry.key).length}건',
              ].join(' · '),
            ),
          for (final stage in _stages) ...[
            heading('${_reviewDay(stage)}일차 수의사 검토'),
            for (final entry in _reviewLabels.entries)
              if (valueOf(_map(_map(stages[stage])['review'])[entry.key])
                  case final String note when note.isNotEmpty)
                line('${entry.value}  ${_excerpt(note, 165)}'),
          ],
          pw.SizedBox(height: 12),
          line('전체 돌봄 계획과 검토 내용은 앱의 케어 패스에서 확인할 수 있어요.'),
        ],
      ),
    ),
  );
  return document.save();
}

class _SharedInfo extends StatelessWidget {
  const _SharedInfo({
    required this.checkIns,
    required this.records,
    this.instructions = const [],
  });
  final List<PsigJson> checkIns, records;
  final List<String> instructions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        '공유된 체크인',
        style: TextStyle(color: homeGreen, fontWeight: FontWeight.w700),
      ),
      if (checkIns.isEmpty) const _Plain('작성된 체크인이 없습니다.'),
      for (final row in checkIns)
        if (_checkInLabels[row['value']] case final label?) ...[
          _Plain('${row['day']}일차 · $label'),
          for (final index in _done(row['done']))
            if (index >= 0 && index < instructions.length)
              _Plain('완료 표시 · ${instructions[index]}'),
        ],
      if (records.isNotEmpty) ...[
        const SizedBox(height: 8),
        const Text(
          '보호자가 선택한 기록',
          style: TextStyle(color: homeGreen, fontWeight: FontWeight.w700),
        ),
        for (final row in records) _Plain(_recordLabel(row)),
      ],
    ],
  );
}
