import 'package:catdog/psig_palette.dart';
import 'dart:async';
import 'dart:convert';

import 'package:catdog/psig_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:image_picker/image_picker.dart';

import '../psig_photo.dart';
import 'health_ui.dart'
    show homeGreen, homeInk, homePaper, homeQuiet, actionError;

const _types = <String, String>{
  'food': '식사',
  'water': '음수',
  'walk': '산책',
  'stool': '배변',
  'activity': '활동',
  'weight': '체중',
  'note': '메모',
  'reminder': '일정',
};
const _roles = <String, String>{
  'owner': '보호자',
  'family': '가족',
  'viewer': '열람 가족',
  'caregiver': '돌봄 가족',
  'manager': '호텔 관리자',
  'staff': '돌봄 직원',
};
const _states = <String, String>{
  'pending': '수락 대기',
  'active': '공유 중',
  'revoked': '권한 해제',
  'closed': '종료',
  'expired': '기간 만료',
};
const _spacing = SizedBox(height: 12);
String _s(Object? v) => v is String ? v.trim() : '';
List<PsigJson> _rows(Object? v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : [];
List<String> _keys(Object? v) =>
    v is List ? v.whereType<String>().where(_types.containsKey).toList() : [];
String _date(Object? value) {
  final d = DateTime.tryParse(_s(value))?.toLocal();
  if (d == null) return '';
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${d.year}.${pad(d.month)}.${pad(d.day)} ${pad(d.hour)}:${pad(d.minute)}';
}

String _state(PsigJson s) => _states[s['status']] ?? '상태 확인';
String _title(PsigJson s) {
  if (s['kind'] == 'hotel') {
    return _s(s['hotelName']).isEmpty ? '호텔 돌봄' : _s(s['hotelName']);
  }
  if (s['role'] == 'owner' && _s(s['memberName']).isNotEmpty) {
    return _s(s['memberName']);
  }
  return s['grantRole'] == 'caregiver' || s['role'] == 'caregiver'
      ? '가족과 함께 기록'
      : '가족에게 기록 공유';
}

class PsigSharedCare extends StatefulWidget {
  const PsigSharedCare({super.key, required this.store});
  final PsigStore store;
  @override
  State<PsigSharedCare> createState() => _PsigSharedCareState();
}

class _PsigSharedCareState extends State<PsigSharedCare> {
  PsigJson data = {};
  String tab = 'family';
  bool loading = true;
  String? error, notice;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PsigSharedCare old) {
    super.didUpdateWidget(old);
    if (old.store != widget.store) {
      data = {};
      notice = null;
      tab = 'family';
      _load();
    }
  }

  Future<void> _load({String? role}) async {
    if (widget.store.guest) {
      setState(() => loading = false);
      return;
    }
    final revision = ++generation;
    setState(() {
      loading = true;
      error = null;
      if (role != null) {
        data = {};
        notice = null;
      }
    });
    try {
      if (role != null) {
        await widget.store.action('shared.demoRole', {'role': role});
      }
      final fresh = await widget.store.action('shared.snapshot');
      if (!mounted || revision != generation) return;
      final nextRole = _s(fresh['demoRole']);
      setState(() {
        final first = data.isEmpty;
        data = fresh;
        if (role != null || first) {
          if (['manager', 'staff'].contains(nextRole) ||
              (!widget.store.preview && _s(fresh['hotelId']).isNotEmpty)) {
            tab = 'hotel';
          } else if (role != null) {
            tab = 'family';
          }
        }
      });
    } catch (e) {
      if (mounted && revision == generation) {
        setState(() {
          error = actionError(e);
          data = {};
        });
      }
    } finally {
      if (mounted && revision == generation) setState(() => loading = false);
    }
  }

  Future<void> _create(bool hotel) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _GrantForm(
          store: widget.store,
          hotel: hotel,
          hotels: _rows(data['hotels']),
        ),
      ),
    );
    if (!mounted || result != true) return;
    setState(
      () => notice = hotel
          ? '선택한 호텔에 돌봄 공유를 요청했습니다.'
          : '초대받은 분이 같은 번호로 로그인하면 초대를 확인할 수 있습니다.',
    );
    await _load();
  }

  Future<void> _open(PsigJson session) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _Session(
          store: widget.store,
          session: session,
          staff: _rows(data['staff']),
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final hotel = tab == 'hotel', role = _s(data['demoRole']);
    final hotelRole = _s(data['hotelRole']).isEmpty
        ? role
        : _s(data['hotelRole']);
    final description = hotel
        ? switch (hotelRole) {
            'manager' => '보호자의 요청과 돌봄 지침을 확인하고, 반려동물마다 담당 직원을 배정하세요.',
            'staff' => '배정받은 반려동물의 돌봄 지침을 확인하고 오늘의 기록을 남기세요.',
            'family' => '보호자가 가족에게 공유한 호텔의 돌봄 기록을 확인하세요.',
            _ => '위탁 기간과 공유할 기록을 정하고, 호텔이 남긴 돌봄 소식을 확인하세요.',
          }
        : role == 'family'
        ? '받은 초대를 확인하고, 보호자가 공유한 반려동물의 기록을 살펴보세요.'
        : '반려동물마다 볼 수 있는 기록과 작성 권한을 따로 정할 수 있어요.';
    final canStart = !widget.store.preview || role == 'owner';
    final sessions = _rows(
      data['sessions'],
    ).where((s) => s['kind'] == tab).toList();
    return _CarePage(
      title: '돌봄 공유',
      actions: [
        IconButton(
          tooltip: '목록 새로고침',
          onPressed: loading ? null : () => _load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
      children: [
        if (widget.store.guest)
          const _Info('전화번호로 로그인하면 가족 초대와 반려동물 호텔 돌봄을 이용할 수 있습니다.')
        else ...[
          if (widget.store.preview)
            DropdownButtonFormField<String>(
              key: ValueKey('persona-$role'),
              isExpanded: true,
              isDense: false,
              itemHeight: null,
              initialValue:
                  ['owner', 'family', 'manager', 'staff'].contains(role)
                  ? role
                  : null,
              decoration: const InputDecoration(
                labelText: '체험 역할',
                prefixIcon: Icon(Icons.switch_account_outlined),
              ),
              items: [
                for (final k in ['owner', 'family', 'manager', 'staff'])
                  DropdownMenuItem(value: k, child: Text(_roles[k]!)),
              ],
              onChanged: loading
                  ? null
                  : (v) {
                      if (v != null && v != role) _load(role: v);
                    },
            ),
          if (widget.store.preview) _spacing,
          Wrap(
            spacing: 8,
            children: [
              for (final item in [('family', '가족 공유'), ('hotel', '호텔 돌봄')])
                ChoiceChip(
                  label: Text(item.$2),
                  selected: tab == item.$1,
                  onSelected: (_) => setState(() {
                    tab = item.$1;
                    notice = null;
                  }),
                ),
            ],
          ),
          _spacing,
          _Hero(
            icon: hotel ? Icons.pets_outlined : Icons.people_outline,
            title: hotel ? '호텔 돌봄' : '가족과 함께 돌보기',
            body: description,
            action:
                canStart &&
                    !loading &&
                    error == null &&
                    widget.store.pets.isNotEmpty
                ? FilledButton.icon(
                    icon: Icon(
                      hotel
                          ? Icons.date_range_outlined
                          : Icons.person_add_alt_1_outlined,
                    ),
                    label: Text(hotel ? '호텔 돌봄 요청' : '가족 초대'),
                    onPressed: () => _create(hotel),
                  )
                : null,
          ),
          if (canStart &&
              !loading &&
              error == null &&
              widget.store.pets.isEmpty) ...[
            _spacing,
            const _Info('홈에서 반려동물을 등록하면 돌봄 공유를 시작할 수 있어요.'),
          ],
          if (notice != null) ...[
            _spacing,
            _Info(notice!),
            if (!hotel && widget.store.preview)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    try {
                      await Clipboard.setData(
                        const ClipboardData(
                          text:
                              'https://dkdnes746-oss.github.io/RIFIT/psig-preview/',
                        ),
                      );
                      if (mounted) {
                        setState(
                          () => notice =
                              '체험 앱 링크를 복사했습니다. 방금 만든 초대는 이 기기에서 가족 역할로 전환해 확인하세요.',
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        setState(
                          () => notice =
                              '링크를 복사할 수 없습니다. 앱에서 가족 역할로 전환해 초대를 확인하세요.',
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('체험 앱 링크 복사'),
                ),
              ),
          ],
          const SizedBox(height: 23),
          Text(hotel ? '호텔 요청과 돌봄 기록' : '가족 초대와 권한', style: _heading(context)),
          if (loading) ...[
            _spacing,
            const LinearProgressIndicator(semanticsLabel: '돌봄 공유 불러오는 중'),
          ],
          if (error != null) ...[
            _spacing,
            _Info(error!, error: true),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _load(),
                child: const Text('다시 불러오기'),
              ),
            ),
          ],
          if (!loading && error == null && sessions.isEmpty) ...[
            _spacing,
            _Info(hotel ? '표시할 호텔 돌봄 요청이 없습니다.' : '이 계정에서 확인할 가족 초대가 없습니다.'),
          ],
          for (final s in sessions) ...[
            const Divider(height: 17),
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => _open(s),
              title: Text(
                '${_s(s['petName'])} · ${_title(s)}',
                style: const TextStyle(
                  color: homeInk,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                [
                  _state(s),
                  _roles[s['role']] ?? '',
                  if (!hotel && _s(s['recipientHint']).isNotEmpty)
                    _s(s['recipientHint']),
                  if (hotel && _date(s['startsAt']).isNotEmpty)
                    '${_date(s['startsAt'])} 입실',
                ].where((v) => v.isNotEmpty).join(' · '),
              ),
              trailing: const Icon(Icons.chevron_right, color: homeGreen),
            ),
          ],
        ],
      ],
    );
  }
}

class _CarePage extends StatelessWidget {
  const _CarePage({required this.title, required this.children, this.actions});
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: homePaper,
    appBar: AppBar(
      title: Text(title),
      toolbarHeight: MediaQuery.textScalerOf(
        context,
      ).scale(kToolbarHeight).clamp(kToolbarHeight, double.infinity),
      actions: actions,
      backgroundColor: homePaper,
      foregroundColor: homeInk,
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 36),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: children,
          ),
        ),
      ),
    ),
  );
}

TextStyle? _heading(BuildContext c) => Theme.of(
  c,
).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: homeInk);

class _Hero extends StatelessWidget {
  const _Hero({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });
  final IconData icon;
  final String title, body;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: psigLavender,
      border: Border.all(color: psigPlum),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: homeGreen, size: 26),
        const SizedBox(height: 8),
        Text(title, style: _heading(context)),
        const SizedBox(height: 5),
        Text(body, style: const TextStyle(color: homeQuiet, height: 1.45)),
        if (action != null) ...[_spacing, action!],
      ],
    ),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.text, {this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: error ? Theme.of(context).colorScheme.errorContainer : psigWhite,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: error
              ? Theme.of(context).colorScheme.onErrorContainer
              : homeInk,
        ),
      ),
    ),
  );
}

class _GrantForm extends StatefulWidget {
  const _GrantForm({
    required this.store,
    required this.hotel,
    required this.hotels,
  });
  final PsigStore store;
  final bool hotel;
  final List<PsigJson> hotels;
  @override
  State<_GrantForm> createState() => _GrantFormState();
}

class _GrantFormState extends State<_GrantForm> {
  final phone = TextEditingController(), instructions = TextEditingController();
  late String pet =
      widget.store.petId ?? _s(widget.store.pets.firstOrNull?['id']);
  String hotel = '', grant = 'viewer';
  final types = {'food', 'water', 'walk', 'stool', 'activity', 'weight'};
  late DateTime start = DateTime.now();
  late DateTime end = start.add(const Duration(days: 1));
  DateTime? familyEnd;
  bool familyView = false,
      sharePhotos = false,
      notifyUpdates = false,
      consent = false,
      busy = false;
  String? error, previous;
  String requestId = psigId();
  @override
  void dispose() {
    phone.dispose();
    instructions.dispose();
    super.dispose();
  }

  void change(VoidCallback fn) => setState(() {
    fn();
    consent = false;
    error = null;
  });
  Future<void> pick(String field) async {
    final now = DateTime.now(),
        first = DateTime.now().subtract(const Duration(days: 1));
    final old = switch (field) {
      'start' => start,
      'end' => end,
      _ => familyEnd ?? end,
    };
    final date = await showDatePicker(
      context: context,
      initialDate: old.isBefore(first) ? now : old,
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: DateTime(now.year + 3, 12, 31),
      helpText: field == 'start' ? '입실 날짜' : '공유 종료 날짜',
      confirmText: '다음',
      cancelText: '닫기',
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(old),
      helpText: field == 'start' ? '입실 시각' : '공유 종료 시각',
      confirmText: '선택',
      cancelText: '닫기',
    );
    if (!mounted || time == null) return;
    final next = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    change(() {
      if (field == 'start') {
        start = next;
        if (!end.isAfter(next)) end = next.add(const Duration(days: 1));
      } else if (field == 'end') {
        end = next;
      } else {
        familyEnd = next;
      }
    });
  }

  Future<void> submit() async {
    if (busy) return;
    final raw = phone.text.replaceAll(RegExp(r'[\s()-]'), '');
    final canonical = RegExp(r'^01[016789]\d{7,8}$').hasMatch(raw)
        ? '+82${raw.substring(1)}'
        : raw;
    final now = DateTime.now();
    final issue = pet.isEmpty
        ? '공유할 반려동물을 선택하세요.'
        : !widget.hotel && !RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(canonical)
        ? '휴대전화 번호를 010-1234-5678 또는 국가번호를 포함한 형식으로 입력하세요.'
        : widget.hotel && hotel.isEmpty
        ? '등록된 호텔을 선택하세요.'
        : widget.hotel && (!end.isAfter(start) || !end.isAfter(now))
        ? '퇴실 시각을 입실 이후의 미래로 설정하세요.'
        : widget.hotel &&
              (start.isBefore(now.subtract(const Duration(days: 1))) ||
                  start.isAfter(now.add(const Duration(days: 365))) ||
                  end.difference(start) > const Duration(days: 90))
        ? '입실일은 어제부터 1년 안에서, 위탁 기간은 90일 이하로 선택하세요.'
        : !widget.hotel && familyEnd != null && !familyEnd!.isAfter(now)
        ? '종료 시각은 현재보다 뒤여야 합니다.'
        : types.isEmpty
        ? '한 가지 이상의 기록 항목을 선택하세요.'
        : !consent
        ? '공유 범위와 권한을 확인하고 동의해 주세요.'
        : null;
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    final payload = <String, dynamic>{
      'petId': pet,
      'types': types.toList()..sort(),
      'consent': true,
      'sharePhotos': sharePhotos,
      if (widget.hotel) ...{
        'hotelId': hotel,
        'startsAt': start.toUtc().toIso8601String(),
        'endsAt': end.toUtc().toIso8601String(),
        'instructions': instructions.text.trim(),
        'familyView': familyView,
        'notifyUpdates': notifyUpdates,
      } else ...{
        'phone': canonical,
        'role': grant,
        if (familyEnd != null) 'endsAt': familyEnd!.toUtc().toIso8601String(),
      },
    };
    final fingerprint = jsonEncode(payload);
    if (fingerprint != previous) {
      requestId = psigId();
      previous = fingerprint;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.store.action(
        widget.hotel ? 'shared.requestStay' : 'shared.invite',
        {...payload, 'requestId': requestId},
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = actionError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isHotel = widget.hotel;
    Widget dateButton(String label, String field, DateTime value) =>
        OutlinedButton.icon(
          icon: const Icon(Icons.event_outlined),
          onPressed: busy ? null : () => pick(field),
          label: Text('$label · ${_date(value.toIso8601String())}'),
        );
    return _CarePage(
      title: isHotel ? '호텔 돌봄 요청' : '가족 초대',
      children: [
        DropdownButtonFormField<String>(
          initialValue: pet.isEmpty ? null : pet,
          isExpanded: true,
          isDense: false,
          itemHeight: null,
          decoration: const InputDecoration(labelText: '공유할 반려동물'),
          items: [
            for (final p in widget.store.pets)
              DropdownMenuItem(value: _s(p['id']), child: Text(_s(p['name']))),
          ],
          onChanged: busy ? null : (v) => change(() => pet = v ?? ''),
        ),
        _spacing,
        if (isHotel) ...[
          if (widget.hotels.isEmpty)
            const _Info('현재 요청할 수 있는 검증된 호텔이 없습니다.')
          else
            DropdownButtonFormField<String>(
              isExpanded: true,
              isDense: false,
              itemHeight: null,
              decoration: const InputDecoration(labelText: '검증된 호텔'),
              items: [
                for (final h in widget.hotels)
                  DropdownMenuItem(
                    value: _s(h['id']),
                    child: Text(
                      [
                        _s(h['name']),
                        _s(h['region']),
                      ].where((v) => v.isNotEmpty).join(' · '),
                    ),
                  ),
              ],
              onChanged: busy ? null : (v) => change(() => hotel = v ?? ''),
            ),
          if (hotel.isNotEmpty &&
              _s(
                widget.hotels
                    .where((h) => h['id'] == hotel)
                    .firstOrNull?['address'],
              ).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                _s(
                  widget.hotels
                      .where((h) => h['id'] == hotel)
                      .firstOrNull?['address'],
                ),
              ),
            ),
          const SizedBox(height: 18),
          Text('위탁 기간', style: _heading(context)),
          const SizedBox(height: 7),
          dateButton('입실', 'start', start),
          const SizedBox(height: 5),
          dateButton('퇴실', 'end', end),
          _spacing,
          const ExcludeSemantics(child: Text('호텔에 전달할 돌봄 지침 (선택)')),
          Semantics(
            label: '호텔에 전달할 돌봄 지침 (선택)',
            child: TextField(
              controller: instructions,
              onChanged: (_) => change(() {}),
              enabled: !busy,
              minLines: 2,
              maxLines: 4,
              maxLength: 1200,
              decoration: const InputDecoration(
                hintText: '식사 시간이나 산책 시 유의사항 등',
                hintMaxLines: 3,
              ),
            ),
          ),
        ] else ...[
          TextField(
            controller: phone,
            enabled: !busy,
            keyboardType: TextInputType.phone,
            onChanged: (_) => change(() {}),
            decoration: const InputDecoration(
              labelText: '가족 휴대전화 번호',
              hintText: '010-1234-5678',
            ),
          ),
          const SizedBox(height: 7),
          Text(
            widget.store.preview
                ? '체험 번호로 초대한 뒤 가족 역할로 전환해 수락할 수 있어요.'
                : '상대방이 이 전화번호로 인증한 뒤 초대를 수락하면 공유가 시작됩니다.',
          ),
          const SizedBox(height: 18),
          Text('가족 권한', style: _heading(context)),
          Wrap(
            spacing: 7,
            children: [
              for (final opt in [('viewer', '보기만'), ('caregiver', '보기와 작성')])
                ChoiceChip(
                  label: Text(opt.$2),
                  selected: grant == opt.$1,
                  onSelected: busy ? null : (_) => change(() => grant = opt.$1),
                ),
            ],
          ),
          if (familyEnd == null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy ? null : () => pick('family'),
                icon: const Icon(Icons.event_outlined),
                label: const Text('공유 종료일 설정 (선택)'),
              ),
            )
          else
            Row(
              children: [
                Expanded(child: dateButton('종료', 'family', familyEnd!)),
                IconButton(
                  tooltip: '종료일 해제',
                  onPressed: busy ? null : () => change(() => familyEnd = null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
        ],
        _spacing,
        Text('공유할 기록', style: _heading(context)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 3,
          children: [
            for (final item in _types.entries)
              FilterChip(
                label: Text(item.value),
                selected: types.contains(item.key),
                onSelected: busy
                    ? null
                    : (on) => change(() {
                        if (on) {
                          types.add(item.key);
                        } else {
                          types.remove(item.key);
                        }
                      }),
              ),
          ],
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('돌봄 사진 공유 허용'),
          value: sharePhotos,
          onChanged: busy ? null : (v) => change(() => sharePhotos = v == true),
        ),
        if (isHotel)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('호텔 돌봄 알림 받기'),
            subtitle: const Text('중요 메모나 사진이 등록되면 알림으로 알려드려요.'),
            value: notifyUpdates,
            onChanged: busy
                ? null
                : (v) => change(() => notifyUpdates = v == true),
          ),
        if (isHotel)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('가족도 호텔 돌봄 소식 보기'),
            subtitle: const Text('공유 중인 가족이 허용된 항목을 볼 수 있어요.'),
            value: familyView,
            onChanged: busy
                ? null
                : (v) => change(() => familyView = v == true),
          ),
        _spacing,
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: consent,
          onChanged: busy ? null : (v) => setState(() => consent = v == true),
          title: Text(
            isHotel
                ? '선택한 호텔·기간·항목의 공유에 동의합니다.'
                : '선택한 가족·권한·기록 항목의 공유에 동의합니다.',
          ),
        ),
        if (error != null) _Info(error!, error: true),
        _spacing,
        FilledButton(
          onPressed: busy || (isHotel && widget.hotels.isEmpty) ? null : submit,
          child: Text(
            busy
                ? '전송 중…'
                : isHotel
                ? '돌봄 요청 보내기'
                : '초대 보내기',
          ),
        ),
      ],
    );
  }
}

class _Session extends StatefulWidget {
  const _Session({
    required this.store,
    required this.session,
    required this.staff,
  });
  final PsigStore store;
  final PsigJson session;
  final List<PsigJson> staff;
  @override
  State<_Session> createState() => _SessionState();
}

class _SessionState extends State<_Session> with WidgetsBindingObserver {
  late PsigJson session = widget.session;
  late List<PsigJson> staff = widget.staff;
  List<PsigJson> entries = [];
  late final String id = _s(widget.session['id']);
  StreamSubscription<void>? subscription;
  Timer? expiry, debounce;
  String? message, error, entryError, photoId;
  final taskRequests = <String, String>{};
  Uint8List? photo;
  int epoch = 0;
  bool working = false, loading = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload(initial: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  void _clearProtected() {
    entries = [];
    photo = null;
    photoId = null;
    session = {
      ...session,
      'instructions': '',
      'canWrite': false,
      'canRead': false,
    };
  }

  void _listen() {
    if (session['canRead'] != true) {
      subscription?.cancel();
      subscription = null;
      return;
    }
    subscription ??= widget.store
        .watchShared(id)
        .listen(
          (_) {
            debounce?.cancel();
            debounce = Timer(const Duration(milliseconds: 130), () {
              if (mounted) _reload();
            });
          },
          onError: (Object e) {
            if (mounted) {
              ++epoch;
              expiry?.cancel();
              setState(() {
                _clearProtected();
                loading = false;
                error = '공유 권한을 다시 확인해 주세요.';
              });
              subscription?.cancel();
              subscription = null;
            }
          },
        );
  }

  void _armClock() {
    expiry?.cancel();
    final now = DateTime.now();
    final dates = [
      for (final field in [
        'startsAt',
        'endsAt',
        'accessEndsAt',
        if (session['status'] == 'pending') 'expiresAt',
      ])
        if (DateTime.tryParse(_s(session[field])) case final d?)
          if (d.isAfter(now)) d,
    ]..sort();
    if (dates.isNotEmpty) {
      final wait = dates.first.difference(now);
      expiry = Timer(wait, () {
        if (mounted) _reload(protect: true);
      });
    }
  }

  Future<void> _reload({bool initial = false, bool protect = false}) async {
    final tick = ++epoch;
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
        entryError = null;
        if (protect) _clearProtected();
      });
    }
    try {
      PsigJson next = session;
      if (!initial) {
        final snap = await widget.store.action('shared.snapshot');
        if (!mounted || tick != epoch) return;
        final accessible = _rows(
          snap['sessions'],
        ).where((s) => s['id'] == id).firstOrNull;
        if (accessible == null) {
          throw const PsigException('돌봄 공유가 종료되었거나 접근 권한이 변경되었습니다.');
        }
        next = accessible;
        staff = _rows(snap['staff']);
      }
      final feed = next['canRead'] == true
          ? await widget.store.action('shared.entries', {'id': id})
          : <String, dynamic>{};
      if (!mounted || tick != epoch) return;
      setState(() {
        final fresh = feed['session'];
        session = fresh is Map
            ? {...next, ...Map<String, dynamic>.from(fresh)}
            : next;
        entries = session['canRead'] == true ? _rows(feed['entries']) : [];
        if (session['canRead'] != true ||
            session['sharePhotos'] != true ||
            !entries.any((r) => r['photoId'] == photoId)) {
          photoId = null;
          photo = null;
        }
      });
      _listen();
      _armClock();
    } catch (e) {
      if (mounted && tick == epoch) {
        setState(() {
          _clearProtected();
          error = actionError(e);
        });
        _listen();
      }
    } finally {
      if (mounted && tick == epoch) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    subscription?.cancel();
    expiry?.cancel();
    debounce?.cancel();
    super.dispose();
  }

  Future<void> _mutate(
    String action, {
    String? staffId,
    String? confirm,
    PsigJson? task,
  }) async {
    if (working) return;
    setState(() {
      working = true;
      message = null;
      entryError = null;
    });
    try {
      if (confirm != null) {
        final accept = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(confirm),
            content: const Text('완료하면 이 돌봄에서 새로운 기록을 공유할 수 없습니다.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('돌아가기'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('확인'),
              ),
            ],
          ),
        );
        if (!mounted || accept != true) return;
      }
      await widget.store.action('shared.$action', {
        'id': id,
        'staffId': ?staffId,
        if (task != null) ...{
          'recordId': task['id'],
          'dueAt': task['dueAt'],
          'requestId': taskRequests.putIfAbsent(
            "${task['id']}:${task['dueAt']}",
            psigId,
          ),
        },
      });
      if (!mounted) return;
      if (action == 'revoke' || action == 'close') {
        Navigator.pop(context);
        return;
      }
      setState(
        () => message = switch (action) {
          'assign' => '담당 직원을 배정했습니다.',
          'completeTask' => '가족 돌봄 일정을 완료했습니다.',
          _ => '돌봄 공유를 수락했습니다.',
        },
      );
      await _reload();
    } catch (e) {
      if (mounted) setState(() => entryError = actionError(e));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> _assign() async {
    if (working) return;
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('담당 직원 배정'),
        children: [
          if (staff.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('배정할 수 있는 검증된 직원이 없습니다.'),
            ),
          for (final member in staff)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, _s(member['id'])),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(_s(member['name'])),
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) await _mutate('assign', staffId: chosen);
  }

  Future<void> _record() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _EntryEditor(store: widget.store, session: session),
      ),
    );
    if (mounted && saved == true) await _reload();
  }

  Future<void> _photo(String photoKey) async {
    if (working) return;
    if (photoId == photoKey) {
      setState(() {
        photoId = null;
        photo = null;
      });
      return;
    }
    final tick = epoch;
    setState(() {
      working = true;
      entryError = null;
    });
    try {
      final response = await widget.store.action('shared.photo', {
        'id': id,
        'photoId': photoKey,
      });
      if (!mounted || tick != epoch || session['canRead'] != true) return;
      final bytes = base64Decode(_s(response['base64']));
      if (bytes.isEmpty || bytes.length > 300 * 1024) {
        throw const PsigException('사진을 표시할 수 없습니다.');
      }
      setState(() {
        photo = bytes;
        photoId = photoKey;
      });
    } catch (e) {
      if (mounted && tick == epoch) setState(() => entryError = actionError(e));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hotel = session['kind'] == 'hotel',
        role = _s(session['role']),
        status = _s(session['status']);
    final pending = status == 'pending',
        current = pending || status == 'active';
    final canRead = session['canRead'] == true,
        canWrite = session['canWrite'] == true;
    final since = _date(session['startsAt']),
        until = _date(session['endsAt']),
        expires = _date(session['expiresAt']);
    final names = _keys(session['types']).map((k) => _types[k]!).join(', ');
    final controls = error == null && !working && !loading;
    return _CarePage(
      title: hotel ? '호텔 돌봄 상세' : '가족 공유 상세',
      actions: [
        IconButton(
          tooltip: '돌봄 새로고침',
          onPressed: working || loading ? null : () => _reload(),
          icon: const Icon(Icons.refresh),
        ),
      ],
      children: [
        _Hero(
          icon: hotel ? Icons.house_outlined : Icons.group_outlined,
          title: '${_s(session['petName'])} · ${_title(session)}',
          body: [
            _state(session),
            _roles[role] ?? '',
            [
              if (_s(session['species']) == 'dog')
                '강아지'
              else if (_s(session['species']) == 'cat')
                '고양이',
              _s(session['breed']),
            ].where((v) => v.isNotEmpty).join(' · '),
          ].where((v) => v.isNotEmpty).join('  ·  '),
        ),
        if (loading) ...[
          _spacing,
          const LinearProgressIndicator(semanticsLabel: '돌봄 내역 확인 중'),
        ],
        if (error != null) ...[
          _spacing,
          _Info(error!, error: true),
        ] else ...[
          const SizedBox(height: 18),
          if (hotel && since.isNotEmpty) Text('입실  $since'),
          if (until.isNotEmpty) Text('${hotel ? '퇴실' : '공유 종료'}  $until'),
          if (role == 'family' &&
              _date(session['accessEndsAt']).isNotEmpty &&
              _date(session['accessEndsAt']) != until)
            Text('가족 열람 종료  ${_date(session['accessEndsAt'])}'),
          if (!hotel && _s(session['recipientHint']).isNotEmpty)
            Text('초대 번호  ${session['recipientHint']}'),
          if (!hotel)
            Text(
              '가족 권한  ${session['grantRole'] == 'caregiver' || role == 'caregiver' ? '보기와 작성' : '보기만'}',
            ),
          if (pending && expires.isNotEmpty) Text('수락 기한  $expires'),
          if (hotel)
            Text(
              '담당 직원  ${_s(session['staffName']).isEmpty ? '배정 대기' : session['staffName']}',
            ),
          const SizedBox(height: 6),
          Text('공유 항목  ${names.isEmpty ? '없음' : names}'),
          Text('사진 공유  ${session['sharePhotos'] == true ? '허용' : '꺼짐'}'),
          if (hotel)
            Text(
              '가족의 호텔 기록 열람  ${session['familyView'] == true ? '허용' : '꺼짐'}',
            ),
          if (hotel && role == 'owner')
            Text('돌봄 알림  ${session['notifyUpdates'] == true ? '켜짐' : '꺼짐'}'),
          if (_s(session['instructions']).isNotEmpty) ...[
            _spacing,
            _Info('돌봄 지침\n${session['instructions']}'),
          ],
          if (message != null) ...[_spacing, _Info(message!)],
          if (entryError != null) ...[
            _spacing,
            _Info(entryError!, error: true),
          ],
          _spacing,
          Wrap(
            spacing: 7,
            runSpacing: 5,
            children: [
              if (pending &&
                  ((hotel && role == 'manager') ||
                      (!hotel && ['viewer', 'caregiver'].contains(role))))
                FilledButton(
                  onPressed: controls ? () => _mutate('accept') : null,
                  child: Text(hotel ? '호텔 요청 수락' : '가족 초대 수락'),
                ),
              if (hotel && role == 'manager' && current)
                OutlinedButton.icon(
                  onPressed: controls ? _assign : null,
                  icon: const Icon(Icons.person_outline),
                  label: Text(
                    session['staffId'] == null ? '직원 배정' : '담당 직원 변경',
                  ),
                ),
              if (hotel && ['owner', 'manager'].contains(role) && current)
                TextButton(
                  onPressed: controls
                      ? () => _mutate(
                          'close',
                          confirm: pending ? '호텔 요청을 종료할까요?' : '호텔 돌봄을 종료할까요?',
                        )
                      : null,
                  child: Text(pending ? '요청 종료' : '돌봄 종료'),
                ),
              if (!hotel &&
                  ['owner', 'viewer', 'caregiver'].contains(role) &&
                  current)
                TextButton(
                  onPressed: controls
                      ? () => _mutate('revoke', confirm: '이 가족의 공유 권한을 해제할까요?')
                      : null,
                  child: Text(
                    role == 'owner'
                        ? '공유 권한 해제'
                        : pending
                        ? '초대 거절'
                        : '공유에서 나가기',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          Text('돌봄 기록', style: _heading(context)),
          if (canWrite) ...[
            _spacing,
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: controls ? _record : null,
                icon: const Icon(Icons.edit_note),
                label: const Text('돌봄 기록 남기기'),
              ),
            ),
          ],
          if (!canRead) ...[
            _spacing,
            _Info(
              pending
                  ? '수락과 공유 기간이 확인되면 기록을 볼 수 있어요.'
                  : status == 'active'
                  ? '공유 기간에 기록을 확인할 수 있어요.'
                  : '공유가 종료되었습니다.',
            ),
          ],
          if (canRead && entries.isEmpty && !loading) ...[
            _spacing,
            const _Info('공유한 돌봄 기록이 아직 없습니다.'),
          ],
          if (canRead)
            for (final row in entries) ...[
              const Divider(height: 22),
              Text(
                [
                  _types[row['type']] ?? '돌봄 기록',
                  if (row['value'] is num)
                    '${row['value']}${_unit(_s(row['type']))}',
                ].join(' · '),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: homeInk,
                ),
              ),
              if (_s(row['note']).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(_s(row['note'])),
                ),
              Text(
                [
                  _s(row['authorName']),
                  _roles[row['authorRole']] ?? '',
                  _date(row['at']),
                ].where((v) => v.isNotEmpty).join(' · '),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: homeQuiet),
              ),
              if (row['type'] == 'reminder' &&
                  _date(row['dueAt']).isNotEmpty) ...[
                Text(
                  '예정  ${_date(row['dueAt'])}',
                  style: const TextStyle(color: homeQuiet),
                ),
                if (row['lastOccurrence'] case final Map previous)
                  Text(
                    "${previous['status'] == 'done' ? '최근 완료' : '최근 처리'} · ${_s(previous['actorName'])} ${_date(previous['resolvedAt'])}",
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (!hotel &&
                    canWrite &&
                    ['owner', 'caregiver'].contains(role) &&
                    (row['taskStatus'] == null || row['taskStatus'] == ''))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: ValueKey('complete-task-${row['id']}'),
                      onPressed: controls
                          ? () => _mutate('completeTask', task: row)
                          : null,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('이번 일정 완료'),
                    ),
                  ),
              ],
              if (session['sharePhotos'] == true &&
                  _s(row['photoId']).isNotEmpty) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: working
                        ? null
                        : () => _photo(_s(row['photoId'])),
                    icon: const Icon(Icons.photo_outlined),
                    label: Text(
                      photoId == row['photoId'] ? '사진 닫기' : '공유 사진 보기',
                    ),
                  ),
                ),
                if (photoId == row['photoId'] && photo != null)
                  Image.memory(
                    photo!,
                    height: 210,
                    fit: BoxFit.contain,
                    semanticLabel: '공유된 반려동물 돌봄 사진',
                    errorBuilder: (_, _, _) => const _Info('사진을 표시할 수 없습니다.'),
                  ),
              ],
            ],
        ],
      ],
    );
  }
}

String _unit(String type) => switch (type) {
  'water' => 'mL',
  'weight' => 'kg',
  'walk' => '분',
  _ => '',
};

class _EntryEditor extends StatefulWidget {
  const _EntryEditor({required this.store, required this.session});
  final PsigStore store;
  final PsigJson session;
  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor> {
  late final allowed = _keys(widget.session['types']).toList();
  late String type = allowed.firstOrNull ?? '';
  final note = TextEditingController(), value = TextEditingController();
  Uint8List? photo;
  String? error, fingerprint;
  String requestId = psigId();
  bool busy = false;
  @override
  void dispose() {
    note.dispose();
    value.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1050,
        maxHeight: 1050,
        imageQuality: 82,
        requestFullMetadata: false,
      );
      if (picked == null || !mounted) return;
      if (await picked.length() > 5 * 1024 * 1024) {
        throw const FormatException('조금 더 작은 사진을 선택해 주세요.');
      }
      final bytes = await compute(preparePsigPhoto, await picked.readAsBytes());
      if (mounted) setState(() => photo = bytes);
    } catch (e) {
      if (mounted) setState(() => error = actionError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    if (busy) return;
    final measurement = double.tryParse(value.text.trim());
    final issue = type.isEmpty
        ? '작성 가능한 항목이 없습니다.'
        : value.text.trim().isNotEmpty &&
              (measurement == null ||
                  !measurement.isFinite ||
                  measurement < 0 ||
                  measurement > (type == 'walk' ? 1440 : 1000000))
        ? '수치 입력 범위를 확인해 주세요.'
        : note.text.trim().isEmpty && measurement == null && photo == null
        ? '돌봄 내용이나 측정값을 입력하세요.'
        : null;
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    final input = <String, dynamic>{
      'id': widget.session['id'],
      'type': type,
      'note': note.text.trim(),
      'value': ?measurement,
      if (photo != null) 'photoBase64': base64Encode(photo!),
    };
    final signature = jsonEncode(input);
    if (signature != fingerprint) {
      requestId = psigId();
      fingerprint = signature;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.store.action('shared.addEntry', {
        ...input,
        'requestId': requestId,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = actionError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _CarePage(
    title: '돌봄 기록 남기기',
    children: [
      Text(
        '${_s(widget.session['petName'])} · ${_title(widget.session)}',
        style: _heading(context),
      ),
      _spacing,
      DropdownButtonFormField<String>(
        initialValue: type.isEmpty ? null : type,
        isExpanded: true,
        isDense: false,
        itemHeight: null,
        decoration: const InputDecoration(labelText: '기록 항목'),
        items: [
          for (final k in allowed)
            DropdownMenuItem(value: k, child: Text(_types[k]!)),
        ],
        onChanged: busy
            ? null
            : (v) => setState(() {
                type = v ?? '';
                value.clear();
              }),
      ),
      if (_unit(type).isNotEmpty) ...[
        _spacing,
        TextField(
          controller: value,
          enabled: !busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '측정값 (${_unit(type)})'),
        ),
      ],
      _spacing,
      TextField(
        controller: note,
        enabled: !busy,
        minLines: 3,
        maxLines: 5,
        maxLength: 1200,
        decoration: const InputDecoration(
          labelText: '돌봄 내용',
          hintText: '관찰한 변화와 돌봄 내용을 기록하세요.',
        ),
      ),
      if (widget.session['sharePhotos'] == true) ...[
        _spacing,
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              onPressed: busy ? null : () => _pick(ImageSource.gallery),
              icon: const Icon(Icons.photo_outlined),
              label: const Text('사진 선택'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _pick(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('사진 촬영'),
            ),
          ],
        ),
        if (photo != null) ...[
          _spacing,
          Image.memory(
            photo!,
            height: 150,
            fit: BoxFit.contain,
            semanticLabel: '첨부할 사진',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy ? null : () => setState(() => photo = null),
              child: const Text('사진 제거'),
            ),
          ),
        ],
      ],
      if (error != null) ...[_spacing, _Info(error!, error: true)],
      _spacing,
      FilledButton(
        onPressed: busy || type.isEmpty ? null : _save,
        child: Text(busy ? '처리 중…' : '기록 공유하기'),
      ),
    ],
  );
}
