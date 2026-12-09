import 'package:catdog/psig_palette.dart';
import 'dart:convert';
import 'dart:math';

import 'package:catdog/psig_store.dart';
import 'package:flutter/material.dart';

import 'advice_theme.dart';

part 'advice_history.dart';

typedef _Data = Map<String, dynamic>;
const _ink = psigBlackberry, _blue = psigPlum, _tint = psigWhite;
const _gap = SizedBox(height: 12), _big = SizedBox(height: 22);
const _recordTypes = {
  'food': '식사',
  'water': '음수량',
  'walk': '산책 시간',
  'stool': '배변',
  'activity': '활동',
  'weight': '체중',
  'note': '메모',
  'reminder': '알림',
};
const _urgentSignals = {
  'breathing_difficulty': '호흡 곤란',
  'collapse': '쓰러짐·의식 저하',
  'seizure': '경련',
  'uncontrolled_bleeding': '멈추지 않는 출혈',
  'poisoning': '중독 의심',
};
String _str(Object? v) => v is String ? v.trim() : '';
List<_Data> _rows(Object? v) => v is List
    ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : [];
String _err(Object e) =>
    e.toString().replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '');
String _day(Object? value, {bool time = false}) {
  final d = DateTime.tryParse(_str(value))?.toLocal();
  if (d == null) return '';
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${d.year}.${pad(d.month)}.${pad(d.day)}${time ? ' ${pad(d.hour)}:${pad(d.minute)}' : ''}';
}

String _summary(_Data r) {
  final observations = r['observations'];
  if (observations is List) {
    final lines = observations
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toList();
    if (lines.isNotEmpty) return lines.join('\n');
  }
  for (final v in [
    r['summary'],
    r['observation'],
    r['nextAction'],
    r['text'],
    r['title'],
  ]) {
    if (_str(v).isNotEmpty) return _str(v);
  }
  return '';
}

String _reportName(_Data r) {
  final names = {'text': 'AI 문진', 'walk': '보행 분석', 'behavior': '행동 분석'};
  final title = _str(r['title']);
  final parts = [
    if (title.isNotEmpty)
      title
    else
      names[r['kind'] ?? r['type']] ?? 'AI 분석 요약',
    _day(r['at'] ?? r['createdAt']),
  ];
  return parts.where((s) => s.isNotEmpty).join(' · ');
}

String _recordName(_Data r) {
  final value = r['value'];
  final detail = _str(r['note']).isNotEmpty ? _str(r['note']) : _str(r['text']);
  return [
    _recordTypes[r['type']] ?? '건강 기록',
    _day(r['at'] ?? r['occurredAt'] ?? r['createdAt']),
    if (value != null && value.toString().isNotEmpty)
      '$value${const {'weight': ' kg', 'water': ' mL', 'walk': '분'}[r['type']] ?? ''}',
    detail,
  ].where((s) => s.isNotEmpty).join(' · ');
}

String _uuid() {
  final rand = Random.secure();
  final bytes = List.generate(16, (_) => rand.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final raw = bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return [
    raw.substring(0, 8),
    raw.substring(8, 12),
    raw.substring(12, 16),
    raw.substring(16, 20),
    raw.substring(20),
  ].join('-');
}

class PsigAdvice extends StatefulWidget {
  const PsigAdvice({
    required this.store,
    this.report,
    required this.onShop,
    required this.onHospitals,
    super.key,
  });
  final PsigStore store;
  final Map<String, dynamic>? report;
  final VoidCallback onShop, onHospitals;
  @override
  State<PsigAdvice> createState() => _PsigAdviceState();
}

class _PsigAdviceState extends State<PsigAdvice> {
  bool history = false;
  String? notice, error;
  bool refreshing = false;
  @override
  void didUpdateWidget(PsigAdvice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store ||
        oldWidget.report?['id'] != widget.report?['id']) {
      history = false;
      notice = null;
      error = null;
    }
  }

  Future<void> _refresh() async {
    if (refreshing) return;
    setState(() {
      refreshing = true;
      error = null;
    });
    try {
      await widget.store.refresh();
    } catch (e) {
      if (mounted) setState(() => error = _err(e));
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final store = widget.store, vet = store.isVet;
      final pets = _rows(store.pets);
      final supplied = widget.report;
      final reportPet = supplied == null ? null : supplied['petId'];
      final id =
          _str(reportPet).isNotEmpty && pets.any((p) => p['id'] == reportPet)
          ? _str(reportPet)
          : _str(store.petId);
      final name = _str(pets.where((p) => p['id'] == id).firstOrNull?['name']);
      final h = Theme.of(context).textTheme;
      return AdviceTheme(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                key: PageStorageKey('advice-${vet ? 'vet' : id}-$history'),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Text(
                    vet
                        ? '담당 상담함'
                        : history
                        ? '서면 상담 내역'
                        : '서면으로 질문하기',
                    style: h.headlineMedium?.copyWith(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    vet
                        ? '보호자가 공유에 동의한 자료를 확인하고 서면으로 답하세요.'
                        : '관찰한 변화와 질문을 남기면 선택한 수의사가 서면으로 답합니다.',
                  ),
                  if (store.preview) ...[
                    const SizedBox(height: 8),
                    Text(
                      '체험 공간 · 가상 보호자와 수의사 자료로 연습합니다.',
                      style: h.bodySmall?.copyWith(color: _blue),
                    ),
                  ],
                  _gap,
                  if (!vet)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('상담 신청'),
                          selected: !history,
                          onSelected: (_) => setState(() {
                            history = false;
                            notice = null;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('내 상담'),
                          selected: history,
                          onSelected: (_) => setState(() => history = true),
                        ),
                      ],
                    ),
                  if (notice != null) ...[_gap, _Feedback(notice!)],
                  if (error != null) ...[_gap, _Feedback(error!, error: true)],
                  _big,
                  if (vet || history) ...[
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          vet
                              ? '배정된 상담'
                              : name.isEmpty
                              ? '상담 내역'
                              : '$name 상담 내역',
                          style: h.titleLarge?.copyWith(
                            color: _ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          tooltip: '상담 내역 새로고침',
                          onPressed: refreshing ? null : _refresh,
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    if (refreshing) const LinearProgressIndicator(),
                    _AdviceHistory(
                      store: store,
                      petId: id,
                      onHospitals: widget.onHospitals,
                    ),
                  ] else if (id.isEmpty) ...[
                    const _Feedback('상담을 신청하려면 홈에서 반려동물을 먼저 등록하거나 선택해 주세요.'),
                    TextButton.icon(
                      onPressed: widget.onHospitals,
                      icon: const Icon(Icons.local_hospital_outlined),
                      label: const Text('동물병원 찾기'),
                    ),
                  ] else
                    _Composer(
                      key: ValueKey((store, id, supplied?['id'])),
                      store: store,
                      petId: id,
                      petName: name,
                      report: supplied?['petId'] == id ? supplied : null,
                      onHospitals: widget.onHospitals,
                      onShop: widget.onShop,
                      sent: () => setState(() {
                        history = true;
                        notice = '질문을 접수했습니다. 답변은 내 상담에서 확인하세요.';
                      }),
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

class _Composer extends StatefulWidget {
  const _Composer({
    required this.store,
    required this.petId,
    required this.petName,
    required this.report,
    required this.onHospitals,
    required this.onShop,
    required this.sent,
    super.key,
  });
  final PsigStore store;
  final String petId, petName;
  final _Data? report;
  final VoidCallback onHospitals, onShop, sent;
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  late String reportId = _str(widget.report?['id']);
  String vetId = '';
  final question = TextEditingController();
  final selected = <String>{}, flags = <String>{};
  bool consent = false, busy = false;
  String? error, requestId, requestContent;
  @override
  void dispose() {
    question.dispose();
    super.dispose();
  }

  List<_Data> get records => _rows(widget.store.records)
      .where(
        (r) =>
            r['petId'] == widget.petId &&
            r['pending'] != true &&
            _str(r['id']).isNotEmpty,
      )
      .toList();
  List<_Data> get reports => {
    for (final r in [
      if (widget.report != null) widget.report!,
      ..._rows(widget.store.reports),
    ])
      if (r['petId'] == widget.petId && _str(r['id']).isNotEmpty)
        _str(r['id']): r,
  }.values.toList();
  List<_Data> get vets => _rows(widget.store.vets)
      .where(
        (v) =>
            v['available'] == true &&
            v['verified'] != false &&
            _str(v['id']).isNotEmpty,
      )
      .toList();
  _Data? get chosenReport =>
      reports.where((r) => r['id'] == reportId).firstOrNull;
  bool get urgent =>
      flags.isNotEmpty ||
      widget.report?['status'] == 'urgent' ||
      chosenReport?['status'] == 'urgent';
  int get credits =>
      int.tryParse('${widget.store.entitlements['vetCredits']}') ?? 0;
  void change(VoidCallback fn) => setState(() {
    fn();
    consent = false;
    error = null;
  });

  Future<void> send() async {
    if (busy) return;
    if (urgent) {
      widget.onHospitals();
      return;
    }
    final text = question.text.trim();
    final filtered =
        records
            .map((r) => _str(r['id']))
            .where(selected.contains)
            .toSet()
            .toList()
          ..sort();
    final report = chosenReport;
    final issue = vets.every((v) => v['id'] != vetId)
        ? '상담을 받을 수의사를 선택해 주세요.'
        : text.isEmpty || text.length > 1500
        ? '질문을 1~1,500자로 입력해 주세요.'
        : filtered.length != selected.length
        ? '선택한 기록이 변경되었습니다. 다시 선택해 주세요.'
        : filtered.length > 10
        ? '기록은 최대 10건까지 선택할 수 있습니다.'
        : reportId.isNotEmpty && report == null
        ? '공유할 AI 요약을 다시 선택해 주세요.'
        : !consent
        ? '공유 자료와 수의사를 확인하고 동의해 주세요.'
        : null;
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    if (credits < 1) {
      widget.onShop();
      return;
    }
    final input = <String, dynamic>{
      'petId': widget.petId,
      'vetId': vetId,
      'recordIds': filtered,
      if (report != null) 'reportId': report['id'],
      'question': text,
      'consent': true,
      'urgentFlags': <String>[],
    };
    final signature = jsonEncode(input);
    if (signature != requestContent) {
      requestContent = signature;
      requestId = _uuid();
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.store.action('advice.create', {
        ...input,
        'requestId': requestId,
      });
      if (mounted) widget.sent();
    } catch (e) {
      if (mounted) setState(() => error = _err(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = Theme.of(context).textTheme;
    final validVets = vets,
        availableReports = reports,
        availableRecords = records;
    final vet = validVets.where((v) => v['id'] == vetId).firstOrNull;
    final report = chosenReport;
    Text heading(String t) => Text(
      t,
      style: h.titleMedium?.copyWith(color: _ink, fontWeight: FontWeight.w700),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: _ink,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 5,
              children: [
                Text(
                  widget.petName.isEmpty ? '상담 신청' : '${widget.petName} 상담 신청',
                  style: h.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '상담권 $credits회',
                  style: const TextStyle(
                    color: psigWhite,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        _gap,
        ExpansionTile(
          key: PageStorageKey('psig-emergency-${widget.petId}'),
          tilePadding: EdgeInsets.zero,
          title: const Text('응급 신호 확인'),
          subtitle: const Text('해당하면 서면 답변을 기다리지 말고 동물병원에 연락하세요.'),
          children: [
            for (final signal in _urgentSignals.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(signal.value),
                value: flags.contains(signal.key),
                onChanged: busy
                    ? null
                    : (on) => change(() {
                        if (on == true) {
                          flags.add(signal.key);
                        } else {
                          flags.remove(signal.key);
                        }
                      }),
              ),
          ],
        ),
        if (urgent) ...[
          _gap,
          const _Feedback(
            '응급 신호가 있습니다. 지금 가까운 동물병원에 연락해 바로 진료를 받으세요.',
            error: true,
          ),
          _gap,
          FilledButton.icon(
            onPressed: widget.onHospitals,
            icon: const Icon(Icons.local_hospital_outlined),
            label: const Text('지금 동물병원 찾기'),
          ),
        ] else if (!widget.store.adviceEnabled) ...[
          _gap,
          const _Feedback('수의사 상담 접수를 준비하고 있습니다. 기존 상담은 내 상담에서 확인할 수 있습니다.'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.onHospitals,
              icon: const Icon(Icons.local_hospital_outlined),
              label: const Text('동물병원 찾기'),
            ),
          ),
        ] else ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.onHospitals,
              icon: const Icon(Icons.local_hospital_outlined, size: 18),
              label: const Text('동물병원 찾기'),
            ),
          ),
          _big,
          heading('담당 수의사'),
          const SizedBox(height: 7),
          if (validVets.isEmpty)
            const _Feedback('현재 상담을 접수하는 수의사가 없습니다. 잠시 후 다시 확인해 주세요.')
          else
            DropdownButtonFormField<String>(
              key: ValueKey(('vet', vetId, vet != null)),
              initialValue: vet == null ? null : vetId,
              isExpanded: true,
              isDense: false,
              itemHeight: null,
              hint: const Text('수의사 선택'),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: '상담 가능한 수의사',
              ),
              items: [
                for (final v in validVets)
                  DropdownMenuItem(
                    value: _str(v['id']),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_str(v['name'])),
                          if (_str(v['clinic']).isNotEmpty)
                            Text(_str(v['clinic']), style: h.bodyMedium),
                        ],
                      ),
                    ),
                  ),
              ],
              onChanged: busy ? null : (s) => change(() => vetId = s ?? ''),
            ),
          if (vet != null) ...[
            const SizedBox(height: 6),
            Text(
              vet['expectedHours'] == null
                  ? '응답 예상 시간은 접수 내역에서 확인하세요.'
                  : '예상 답변 시간 · 접수 후 약 ${vet['expectedHours']}시간',
              style: h.bodySmall,
            ),
          ],
          _big,
          heading('공유할 자료'),
          const SizedBox(height: 5),
          const Text('이 상담에 필요한 기록과 AI 요약만 선택하세요.'),
          _gap,
          DropdownButtonFormField<String>(
            key: ValueKey(('report', reportId, report != null)),
            initialValue: report == null ? '' : reportId,
            isExpanded: true,
            isDense: false,
            itemHeight: null,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'AI 분석 요약',
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('요약 공유 안 함')),
              for (final r in availableReports)
                DropdownMenuItem(
                  value: _str(r['id']),
                  child: Text(_reportName(r)),
                ),
            ],
            onChanged: busy ? null : (v) => change(() => reportId = v ?? ''),
          ),
          if (report != null && _summary(report).isNotEmpty) ...[
            const SizedBox(height: 6),
            _Feedback('AI가 작성한 요약\n${_summary(report)}'),
          ],
          ExpansionTile(
            key: PageStorageKey('psig-sharing-${widget.petId}'),
            tilePadding: EdgeInsets.zero,
            title: Text('건강 기록 선택 · ${selected.length}/10'),
            children: [
              if (availableRecords.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('선택할 건강 기록이 없습니다.'),
                ),
              for (final r in availableRecords)
                CheckboxListTile(
                  value: selected.contains(r['id']),
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(_recordName(r)),
                  onChanged:
                      busy ||
                          (!selected.contains(r['id']) && selected.length >= 10)
                      ? null
                      : (on) => change(() {
                          if (on == true) {
                            selected.add(_str(r['id']));
                          } else {
                            selected.remove(r['id']);
                          }
                        }),
                ),
            ],
          ),
          _big,
          heading('수의사에게 묻기'),
          const SizedBox(height: 7),
          TextField(
            controller: question,
            enabled: !busy,
            minLines: 3,
            maxLines: 6,
            maxLength: 1500,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: '질문',
              hintText: '언제부터 어떤 변화가 있었나요?',
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: consent,
            onChanged: busy
                ? null
                : (on) => setState(() => consent = on == true),
            title: const Text('선택한 수의사에게 자료를 전달하는 데 동의합니다.'),
            subtitle: Text(
              '질문과 반려동물 정보 · 건강 기록 ${selected.length}건 · AI 요약 ${report == null ? 0 : 1}건',
            ),
          ),
          if (error != null) ...[_gap, _Feedback(error!, error: true)],
          _gap,
          if (credits < 1)
            FilledButton.icon(
              onPressed: validVets.isEmpty ? null : widget.onShop,
              icon: const Icon(Icons.confirmation_number_outlined),
              label: const Text('서면 상담 이용권 보기'),
            )
          else
            FilledButton.icon(
              onPressed: busy || validVets.isEmpty ? null : send,
              icon: const Icon(Icons.send_outlined),
              label: Text(busy ? '상담 접수 중…' : '상담권 1회로 질문 보내기'),
            ),
        ],
      ],
    );
  }
}

class _Feedback extends StatelessWidget {
  const _Feedback(this.text, {this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: error ? Theme.of(context).colorScheme.errorContainer : _tint,
      ),
      child: Text(
        text,
        style: TextStyle(
          color: error ? Theme.of(context).colorScheme.onErrorContainer : _ink,
        ),
      ),
    ),
  );
}
