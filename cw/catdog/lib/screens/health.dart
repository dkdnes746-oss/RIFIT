import 'package:catdog/psig_palette.dart';
import 'dart:async';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../psig_store.dart';

const _navy = psigBlackberry;
const _blue = psigPlum;
const _muted = psigBlackberry;
const _pale = psigWhite;
const _line = psigPlum;
const _red = psigPlum;
const _alert = psigWhite;

const _urgentSigns = {
  'breathing_difficulty': '숨쉬기 힘들어하거나 잇몸·혀의 색이 파랗거나 회색이에요',
  'collapse': '쓰러졌거나 불러도 반응이 없어요',
  'seizure': '경련이 계속되거나 반복돼요',
  'uncontrolled_bleeding': '피가 많이 나거나 출혈이 멈추지 않아요',
  'poisoning': '독성 물질이나 약을 먹었을 수 있어요',
};

enum _Check {
  text('문진 체크', 'text', Icons.assignment_outlined, 'textChecks'),
  walk('보행 체크', 'walk', Icons.directions_walk_rounded, 'walkCredits'),
  behavior('행동 체크', 'behavior', Icons.videocam_outlined, 'behaviorCredits');

  const _Check(this.label, this.key, this.icon, this.credits);

  final String label, key, credits;
  final IconData icon;

  static _Check fromKey(Object? key) =>
      values.where((method) => method.key == key).firstOrNull ?? text;
}

String _petName(Map<String, dynamic> pet) =>
    (pet['name'] as String?)?.trim() ?? '반려동물';

String _date(BuildContext context, Object? value) {
  final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  return date == null
      ? ''
      : MaterialLocalizations.of(context).formatMediumDate(date);
}

String _status(Object? value) => switch (value) {
  'urgent' => '긴급 진료 권장',
  'insufficient' => '정보 보완 필요',
  _ => '결과 확인',
};

int _credits(PsigStore store, _Check check) =>
    (store.entitlements[check.credits] as num?)?.toInt() ?? 0;

bool _canAnalyze(PsigStore store, _Check check) => _credits(store, check) > 0;

String _creditLabel(PsigStore store, _Check check) =>
    check == _Check.text && store.entitlements['subscription'] == true
    ? '구독 · 잔여 ${_credits(store, check)}회'
    : '이용권 ${_credits(store, check)}회';

Future<void> showPsigUrgentGuidance(
  BuildContext context, {
  required VoidCallback onHospitals,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .72,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '지금 병원에 연락해야 하는 신호',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: _red,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              const Text('아래 증상이 하나라도 있으면 가까운 동물병원에 연락하고 진료를 받으세요.'),
              const SizedBox(height: 10),
              for (final sign in _urgentSigns.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.circle, size: 8, color: _red),
                      const SizedBox(width: 10),
                      Expanded(child: Text(sign)),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              const Text('병원에 증상이 시작된 시점과 알고 있는 상황을 전화로 먼저 알려 주세요.'),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onHospitals();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _red,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.local_hospital_outlined),
                label: const Text('동물병원 찾기'),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

class PsigHealth extends StatelessWidget {
  const PsigHealth({
    required this.store,
    required this.onShop,
    required this.onHospitals,
    required this.onAdvice,
    super.key,
  });

  final PsigStore store;
  final VoidCallback onShop, onHospitals;
  final ValueChanged<Map<String, dynamic>> onAdvice;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final selectedPet =
          store.pets.where((pet) => pet['id'] == store.petId).firstOrNull ??
          store.pets.firstOrNull;
      final petReports =
          store.reports
              .where(
                (report) =>
                    selectedPet != null && report['petId'] == selectedPet['id'],
              )
              .toList()
            ..sort(
              (a, b) => (b['at']?.toString() ?? '').compareTo(
                a['at']?.toString() ?? '',
              ),
            );
      return SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            _Heading(
              '건강 체크',
              supporting: '반려동물의 변화를 기록하고 진료에 가져갈 관찰 내용을 확인하세요.',
            ),
            const SizedBox(height: 16),
            _UrgentCallout(
              description: '호흡 곤란, 의식 저하, 멈추지 않는 출혈이 있으면 먼저 병원에 연락하세요.',
              action: '무료 응급 안내',
              onPressed: () =>
                  showPsigUrgentGuidance(context, onHospitals: onHospitals),
            ),
            const SizedBox(height: 18),
            if (store.pets.isNotEmpty) ...[
              InputDecorator(
                decoration: const InputDecoration(labelText: '체크할 반려동물'),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: selectedPet?['id'] as String?,
                    hint: const Text('반려동물을 선택하세요'),
                    items: [
                      for (final pet in store.pets)
                        if (pet['id'] case final String id)
                          DropdownMenuItem(
                            value: id,
                            child: Text(
                              _petName(pet),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                    ],
                    onChanged: (id) {
                      if (id != null) store.selectPet(id);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ] else ...[
              const Text('검사를 시작하려면 반려동물 프로필을 먼저 등록해 주세요.'),
              const SizedBox(height: 18),
            ],
            for (final method in _Check.values) ...[
              _CheckOption(
                method: method,
                credit: _creditLabel(store, method),
                onOpen: selectedPet == null
                    ? null
                    : () => _openCheck(context, selectedPet, method),
              ),
              const SizedBox(height: 9),
            ],
            const SizedBox(height: 19),
            Row(
              children: [
                const Expanded(child: _Heading('검사 기록')),
                if (petReports.length > 3)
                  TextButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (context) => _HistoryPage(
                          reports: petReports,
                          onOpen: (report) => _showReport(context, report),
                        ),
                      ),
                    ),
                    child: const Text('전체 보기'),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            if (petReports.isEmpty)
              const _Surface(child: Text('선택한 반려동물의 검사 결과가 여기에 저장됩니다.')),
            for (final report in petReports.take(3))
              _ReportRow(
                report: report,
                onOpen: () => _showReport(context, report),
              ),
            if (store.hasMore('reports'))
              TextButton(
                onPressed: store.loadingMore('reports')
                    ? null
                    : () => store.loadMore('reports'),
                child: Text(
                  store.loadingMore('reports') ? '불러오는 중' : '이전 검사 더 불러오기',
                ),
              ),
          ],
        ),
      );
    },
  );

  void openGuided(BuildContext context, String symptoms) {
    final pet = store.pets.where((pet) => pet['id'] == store.petId).firstOrNull;
    if (pet != null) _openCheck(context, pet, _Check.text, symptoms: symptoms);
  }

  void _openCheck(
    BuildContext context,
    Map<String, dynamic> pet,
    _Check check, {
    String symptoms = '',
  }) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (routeContext) => _CheckPage(
          check: check,
          symptoms: symptoms,
          pet: pet,
          store: store,
          onHospitals: () {
            Navigator.pop(routeContext);
            onHospitals();
          },
          onShop: () {
            Navigator.pop(routeContext);
            onShop();
          },
          onResult: (report) {
            Navigator.pop(routeContext);
            if (context.mounted) _showReport(context, report);
          },
        ),
      ),
    );
  }

  void _showReport(BuildContext context, Map<String, dynamic> report) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => _ReportPage(
          report: report,
          onHospitals: () {
            Navigator.of(context).popUntil((route) => route.isFirst);
            onHospitals();
          },
          onAdvice: () {
            Navigator.of(context).popUntil((route) => route.isFirst);
            onAdvice(report);
          },
        ),
      ),
    );
  }
}

class _CheckOption extends StatelessWidget {
  const _CheckOption({required this.method, required this.credit, this.onOpen});

  final _Check method;
  final String credit;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => _Surface(
    padding: EdgeInsets.zero,
    child: ListTile(
      enabled: onOpen != null,
      minTileHeight: 80,
      visualDensity: VisualDensity.standard,
      leading: _MethodIcon(method.icon),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
      title: Text(
        method.label,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(switch (method) {
        _Check.text => '관찰한 증상을 문답으로 정리 · $credit',
        _Check.walk => '걷는 모습 관찰 · $credit',
        _Check.behavior => '평소와 다른 행동 관찰 · $credit',
      }),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onOpen,
    ),
  );
}

class _CheckPage extends StatefulWidget {
  const _CheckPage({
    required this.check,
    this.symptoms = '',
    required this.pet,
    required this.store,
    required this.onHospitals,
    required this.onShop,
    required this.onResult,
  });

  final _Check check;
  final String symptoms;
  final Map<String, dynamic> pet;
  final PsigStore store;
  final VoidCallback onHospitals, onShop;
  final ValueChanged<Map<String, dynamic>> onResult;

  @override
  State<_CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<_CheckPage> {
  static const _maxVideoBytes = 25 * 1024 * 1024;
  static const _maxDuration = Duration(seconds: 15);
  final _form = GlobalKey<FormState>();
  late final _symptoms = TextEditingController(text: widget.symptoms);
  final _picker = ImagePicker();
  final _flags = <String>{};
  String? _onset, _activity, _error, _uploadedPath, _requestId;
  XFile? _video;
  VideoPlayerController? _player;
  bool _example = false, _picking = false, _running = false;

  bool get _isText => widget.check == _Check.text;
  bool get _urgent => _flags.isNotEmpty;

  @override
  void dispose() {
    _symptoms.dispose();
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _chooseVideo(ImageSource source) async {
    if (_picking || _running) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    VideoPlayerController? candidate;
    try {
      final video = await _picker.pickVideo(
        source: source,
        maxDuration: source == ImageSource.camera ? _maxDuration : null,
      );
      if (video == null || !mounted) return;
      final extension = video.name.split('.').last.toLowerCase();
      if (!const {'mp4', 'mov', 'm4v'}.contains(extension)) {
        setState(() => _error = 'MP4 또는 MOV 형식의 영상을 선택해 주세요.');
        return;
      }
      final length = await video.length();
      if (!mounted) return;
      if (length <= 0 || length > _maxVideoBytes) {
        setState(() => _error = '25MB 이하의 영상을 선택해 주세요.');
        return;
      }
      candidate = kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(video.path))
          : VideoPlayerController.file(File(video.path));
      await candidate.initialize().timeout(const Duration(seconds: 12));
      if (!mounted) return;
      final duration = candidate.value.duration;
      if (duration <= Duration.zero || duration > _maxDuration) {
        setState(() => _error = '재생할 수 있는 15초 이하의 영상을 선택해 주세요.');
        return;
      }
      await candidate.setVolume(0);
      if (!mounted) return;
      final oldPlayer = _player;
      setState(() {
        _player = candidate;
        _video = video;
        _uploadedPath = null;
        _requestId = null;
        _example = false;
      });
      candidate = null;
      unawaited(oldPlayer?.dispose());
    } catch (_) {
      if (mounted) {
        setState(() => _error = '영상을 열 수 없어요. 권한을 확인하거나 다른 영상을 선택해 주세요.');
      }
    } finally {
      unawaited(candidate?.dispose());
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _check() async {
    if (_running || _picking) return;
    if (_urgent) return;
    if (_isText && _symptoms.text.trim().isEmpty) {
      setState(() => _error = '관찰한 증상을 입력해 주세요.');
      _form.currentState?.validate();
      return;
    }
    if (!(_form.currentState?.validate() ?? false)) return;
    if (!_isText && !_example && _video == null) {
      setState(() => _error = '먼저 영상을 선택해 주세요.');
      return;
    }
    if (!_canAnalyze(widget.store, widget.check)) {
      widget.onShop();
      return;
    }
    FocusScope.of(context).unfocus();
    final symptoms = [
      if (_symptoms.text.trim().isNotEmpty) _symptoms.text.trim(),
      if (_onset != null) '시작 시점 · $_onset',
      if (_activity != null) '식욕과 활동량 · $_activity',
    ].join('\n');
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      var path = _uploadedPath;
      if (_example) {
        path = 'preview/${widget.check.key}-example.mp4';
      } else if (_video case final video? when path == null) {
        path = await widget.store.uploadVideo(video.path);
        _uploadedPath = path;
      }
      if (!mounted) return;
      final report = await widget.store.action('analysis.create', {
        'requestId': _requestId ??= psigId(),
        'petId': widget.pet['id'],
        'kind': widget.check.key,
        'symptoms': symptoms,
        'urgentFlags': _flags.toList(),
        'videoPath': ?path,
      });
      if (mounted) widget.onResult(report);
    } catch (_) {
      if (mounted) {
        setState(() => _error = '검사를 완료하지 못했어요. 연결과 이용권을 확인한 뒤 다시 시도해 주세요.');
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Widget _urgentQuestion() => _Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('응급 신호 확인'),
        const SizedBox(height: 5),
        const Text('현재 나타나는 증상에 체크해 주세요.'),
        for (final entry in _urgentSigns.entries)
          CheckboxListTile(
            activeColor: _blue,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            value: _flags.contains(entry.key),
            title: Text(entry.value),
            onChanged: _running
                ? null
                : (checked) => setState(() {
                    if (checked == true) {
                      _flags.add(entry.key);
                    } else {
                      _flags.remove(entry.key);
                    }
                    _error = null;
                    _requestId = null;
                  }),
          ),
      ],
    ),
  );

  Widget _videoArea() {
    final currentPlayer = _player;
    final isDog = const {'dog', '강아지'}.contains(widget.pet['species']);
    final animal = isDog ? '강아지' : '고양이';
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(
            widget.check == _Check.walk ? '$animal 보행 영상' : '$animal 행동 영상',
          ),
          const SizedBox(height: 8),
          Text(
            widget.check == _Check.walk
                ? '평평한 바닥에서 평소대로 걷는 모습의 옆면과 발이 보이게 찍어 주세요.'
                : '관찰하려는 행동이 자연스럽게 나타날 때 몸 전체와 주변 상황이 보이게 찍어 주세요.',
          ),
          const SizedBox(height: 6),
          const Text('15초 · 최대 25MB', style: TextStyle(color: _muted)),
          const SizedBox(height: 12),
          if (currentPlayer != null) ...[
            _VideoPreview(player: currentPlayer),
            const SizedBox(height: 6),
            Text(_video!.name, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
          ],
          if (_example)
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle_outline, color: _blue),
              title: Text('예시 영상 선택됨'),
            ),
          if (widget.store.preview)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: _blue),
              onPressed: _running
                  ? null
                  : () => setState(() {
                      _example = true;
                      _requestId = null;
                      _error = null;
                    }),
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: const Text('예시 영상 사용'),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: _blue),
                  onPressed: _picking || _running
                      ? null
                      : () => _chooseVideo(ImageSource.camera),
                  icon: const Icon(Icons.videocam_outlined),
                  label: const Text('촬영'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: _blue),
                  onPressed: _picking || _running
                      ? null
                      : () => _chooseVideo(ImageSource.gallery),
                  icon: const Icon(Icons.video_library_outlined),
                  label: const Text('앨범에서 선택'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '검사를 요청하면 선택한 영상이 분석용으로 업로드됩니다.',
              style: TextStyle(color: _muted),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final available = _canAnalyze(widget.store, widget.check);
      return Scaffold(
        appBar: AppBar(title: Text(widget.check.label)),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                _Heading(
                  _petName(widget.pet),
                  supporting: _creditLabel(widget.store, widget.check),
                ),
                const SizedBox(height: 18),
                _urgentQuestion(),
                const SizedBox(height: 14),
                if (_urgent)
                  _UrgentCallout(
                    description: '검사 결과를 기다리기보다 가까운 동물병원에 바로 연락하세요.',
                    action: '병원에 연락',
                    onPressed: widget.onHospitals,
                  )
                else ...[
                  if (!_isText) ...[_videoArea(), const SizedBox(height: 14)],
                  TextFormField(
                    controller: _symptoms,
                    enabled: !_running,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 800,
                    decoration: InputDecoration(
                      labelText: _isText ? '어떤 변화가 있었나요?' : '관찰한 변화 (선택)',
                      hintText: '예시 · 산책 후 평소보다 오른쪽 앞발을 덜 디뎌요.',
                      alignLabelWithHint: true,
                    ),
                    validator: (value) =>
                        _isText && (value?.trim().isEmpty ?? true)
                        ? '관찰한 증상을 입력해 주세요.'
                        : null,
                    onChanged: (_) {
                      _requestId = null;
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  if (_isText) ...[
                    const SizedBox(height: 9),
                    _ChoiceQuestion(
                      label: '언제부터 달라졌나요?',
                      value: _onset,
                      options: const ['오늘', '2~3일 전', '일주일 이상', '잘 모르겠어요'],
                      enabled: !_running,
                      onChanged: (value) => setState(() {
                        _onset = value;
                        _requestId = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    _ChoiceQuestion(
                      label: '식욕이나 활동량에 변화가 있나요?',
                      value: _activity,
                      options: const ['평소와 비슷해요', '줄었어요', '늘었어요', '잘 모르겠어요'],
                      enabled: !_running,
                      onChanged: (value) => setState(() {
                        _activity = value;
                        _requestId = null;
                      }),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_picking || _running) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 7),
                    Text(_picking ? '영상을 확인하는 중이에요.' : '관찰 내용을 분석하고 있어요.'),
                    const SizedBox(height: 7),
                  ],
                  if (_error != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(_error!, style: const TextStyle(color: _red)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _blue,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _running || _picking
                        ? null
                        : available
                        ? _check
                        : widget.onShop,
                    icon: Icon(
                      available
                          ? Icons.monitor_heart_outlined
                          : Icons.confirmation_number_outlined,
                    ),
                    label: Text(
                      _running
                          ? '검사 중'
                          : available
                          ? 'AI 건강 체크 시작'
                          : '이용권 확인',
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'AI 결과는 관찰 요약으로 제공됩니다. 진단과 치료는 수의사에게 문의해 주세요.',
                    style: TextStyle(color: _muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _VideoPreview extends StatelessWidget {
  const _VideoPreview({required this.player});
  final VideoPlayerController player;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: player,
    builder: (context, value, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: value.aspectRatio.clamp(1, 2).toDouble(),
            child: ColoredBox(
              color: _navy,
              child: Center(
                child: AspectRatio(
                  aspectRatio: value.aspectRatio,
                  child: VideoPlayer(player),
                ),
              ),
            ),
          ),
        ),
        TextButton.icon(
          onPressed: () async {
            if (value.isPlaying) {
              await player.pause();
            } else {
              if (value.position >= value.duration) {
                await player.seekTo(Duration.zero);
              }
              await player.play();
            }
          },
          icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
          label: Text(value.isPlaying ? '일시 정지' : '영상 미리보기'),
        ),
      ],
    ),
  );
}

class _ChoiceQuestion extends StatelessWidget {
  const _ChoiceQuestion({
    required this.label,
    required this.value,
    required this.options,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> options;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        children: [
          for (final option in options)
            ChoiceChip(
              label: Text(option),
              selected: value == option,
              selectedColor: _pale,
              onSelected: enabled
                  ? (selected) => onChanged(selected ? option : null)
                  : null,
            ),
        ],
      ),
    ],
  );
}

class _HistoryPage extends StatelessWidget {
  const _HistoryPage({required this.reports, required this.onOpen});
  final List<Map<String, dynamic>> reports;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('검사 기록')),
    body: SafeArea(
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: reports.length,
        itemBuilder: (context, index) {
          final report = reports[index];
          return _ReportRow(report: report, onOpen: () => onOpen(report));
        },
      ),
    ),
  );
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({required this.report, required this.onOpen});
  final Map<String, dynamic> report;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final check = _Check.fromKey(report['kind']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: _Surface(
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: _MethodIcon(check.icon),
          title: Text(check.label),
          subtitle: Text(
            [
              _status(report['status']),
              if (_date(context, report['at']).isNotEmpty)
                _date(context, report['at']),
            ].join(' · '),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onOpen,
        ),
      ),
    );
  }
}

class _ReportPage extends StatelessWidget {
  const _ReportPage({
    required this.report,
    required this.onHospitals,
    required this.onAdvice,
  });

  final Map<String, dynamic> report;
  final VoidCallback onHospitals, onAdvice;

  @override
  Widget build(BuildContext context) {
    final urgent = report['status'] == 'urgent';
    final insufficient = report['status'] == 'insufficient';
    final title = _Check.fromKey(report['kind']).label;
    final next = report['nextAction']?.toString().trim() ?? '';
    return Scaffold(
      appBar: AppBar(title: Text('$title 결과')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _Heading(
              _status(report['status']),
              supporting: _date(context, report['at']),
            ),
            const SizedBox(height: 14),
            if (urgent) ...[
              _UrgentCallout(
                description: '가까운 동물병원에 바로 연락하고 진료를 받으세요.',
                action: '동물병원 찾기',
                onPressed: onHospitals,
              ),
              const SizedBox(height: 14),
            ],
            if (insufficient) ...[
              const _Surface(
                child: Text(
                  '현재 내용으로는 충분히 관찰하기 어려워요. 증상이 시작된 시점과 변화 또는 더 선명한 영상을 추가해 주세요.',
                ),
              ),
              const SizedBox(height: 14),
            ],
            _ReportSection(title: 'AI가 관찰한 내용', values: report['observations']),
            _ReportSection(title: '다음에 확인할 점', values: report['followUp']),
            if (next.isNotEmpty) _ReportSection(title: '다음 행동', values: [next]),
            const SizedBox(height: 8),
            const Text(
              '이 결과는 AI 관찰 요약입니다. 증상이 지속되거나 악화되면 수의사 진료를 받아 주세요.',
              style: TextStyle(color: _muted),
            ),
            const SizedBox(height: 14),
            if (!urgent) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                ),
                onPressed: onAdvice,
                icon: const Icon(Icons.chat_outlined),
                label: const Text('수의사 상담에 결과 첨부'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: _blue),
                onPressed: onHospitals,
                icon: const Icon(Icons.local_hospital_outlined),
                label: const Text('동물병원 찾기'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({required this.title, required this.values});
  final String title;
  final Object? values;

  @override
  Widget build(BuildContext context) {
    final texts = values is List
        ? (values as List)
              .whereType<String>()
              .where((text) => text.trim().isNotEmpty)
              .toList()
        : const <String>[];
    if (texts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Heading(title),
            const SizedBox(height: 8),
            for (final text in texts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(text),
              ),
          ],
        ),
      ),
    );
  }
}

class _UrgentCallout extends StatelessWidget {
  const _UrgentCallout({
    required this.description,
    required this.action,
    required this.onPressed,
  });

  final String description, action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _Surface(
    fill: _alert,
    borderColor: psigPlum,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.emergency_outlined, color: _red, size: 21),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                '응급 증상이 있나요?',
                style: TextStyle(color: _red, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(description, style: const TextStyle(color: _red)),
        const SizedBox(height: 5),
        TextButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          iconAlignment: IconAlignment.end,
          style: TextButton.styleFrom(foregroundColor: _red),
          label: Text(action),
        ),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.supporting});
  final String title;
  final String? supporting;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: _navy,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      if (supporting?.isNotEmpty == true) ...[
        const SizedBox(height: 5),
        Text(supporting!, style: const TextStyle(color: _muted)),
      ],
    ],
  );
}

class _Surface extends StatelessWidget {
  const _Surface({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.fill = Colors.white,
    this.borderColor = _line,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color fill, borderColor;

  @override
  Widget build(BuildContext context) => Material(
    color: fill,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
      side: BorderSide(color: borderColor),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class _MethodIcon extends StatelessWidget {
  const _MethodIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: _pale,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: _blue, size: 22),
  );
}
