import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../psig_palette.dart';
import '../psig_store.dart';
import 'health_ui.dart';

class PsigMealPhotoSheet extends StatefulWidget {
  const PsigMealPhotoSheet({
    super.key,
    required this.store,
    required this.petId,
    required this.petName,
  });

  final PsigStore store;
  final String petId;
  final String petName;

  @override
  State<PsigMealPhotoSheet> createState() => _PsigMealPhotoSheetState();
}

class _PsigMealPhotoSheetState extends State<PsigMealPhotoSheet> {
  final _picker = ImagePicker();
  final _grams = TextEditingController();
  final _scroll = ScrollController();
  final _recordId = psigId();
  final _recordedAt = DateTime.now().toUtc().toIso8601String();

  bool _photoMode = false;
  bool _busy = false;
  String? _progress;
  String? _error;
  Uint8List? _photo;
  PsigJson? _result;

  bool get _cameraAvailable =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void dispose() {
    _grams.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _run(
    Future<void> Function() action, {
    required String fallback,
    String? progress,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _progress = progress;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error is PsigException ? error.message : fallback,
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _choose(ImageSource source) => _run(() async {
    final choice = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 90,
      requestFullMetadata: false,
    );
    if (choice == null || !mounted) return;
    final size = await choice.length();
    if (size <= 0 || size > 12 * 1024 * 1024) {
      throw const PsigException('사진은 12MB 이하로 선택해 주세요.');
    }
    final bytes = await choice.readAsBytes();
    if (!mounted) return;
    setState(() => _photo = bytes);
  }, fallback: '사진을 열 수 없어요. 권한을 확인하거나 사진을 선택해 주세요.');

  Future<void> _analyze() async {
    final bytes = _photo;
    if (bytes == null && !widget.store.preview) return;
    final text = _grams.text.trim().replaceAll(',', '.');
    final grams = num.tryParse(text);
    if (text.isNotEmpty &&
        (grams == null || !grams.isFinite || grams <= 0 || grams > 2000)) {
      setState(() => _error = '급여량은 0g 초과, 2,000g 이하로 입력해 주세요.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await _run(
      () async {
        final result = await widget.store.analyzeMealPhoto(
          petId: widget.petId,
          imageBytes: bytes ?? Uint8List(0),
          measuredGrams: grams,
        );
        if (!mounted) return;
        _toTop();
        setState(() => _result = result);
      },
      fallback: '식사 사진을 분석하지 못했어요. 다시 시도해 주세요.',
      progress: '식사 사진을 확인하는 중이에요.',
    );
  }

  Future<void> _save(String note) => _run(
    () async {
      final record = await widget.store.action('record.save', {
        'id': _recordId,
        'requestId': _recordId,
        'petId': widget.petId,
        'type': HealthKind.food.name,
        'note': note,
        'at': _recordedAt,
      });
      if (mounted) Navigator.of(context).pop(record);
    },
    fallback: '식사 기록을 저장하지 못했어요. 다시 시도해 주세요.',
    progress: '식사 기록을 저장하는 중이에요.',
  );

  void _editPhoto() {
    _toTop();
    setState(() {
      _result = null;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: SingleChildScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HealthHeading(
                  result == null
                      ? (_photoMode ? '식사 사진 분석' : '식사 기록')
                      : '식사 사진 분석 결과',
                  color: homeInk,
                ),
                const SizedBox(height: 3),
                Text(widget.petName, style: const TextStyle(color: homeQuiet)),
                const SizedBox(height: 15),
                if (result != null)
                  ..._review(result)
                else if (_photoMode)
                  ..._photoControls()
                else
                  ..._chooseMode(),
                if (_progress case final status?) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Semantics(liveRegion: true, child: Text(status)),
                ],
                if (_error case final message?) ...[
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: const TextStyle(color: psigPlum),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _chooseMode() => [
    FilledButton.icon(
      style: healthButton(psigPlum),
      onPressed: _busy
          ? null
          : () => setState(() {
              _photoMode = true;
              _error = null;
            }),
      icon: const Icon(Icons.camera_alt_outlined),
      label: const Text('사진으로 분석'),
    ),
    const SizedBox(height: 8),
    OutlinedButton(
      style: _outlineButton(),
      onPressed: _busy ? null : () => _save('식사했어요.'),
      child: const Text('직접 기록'),
    ),
  ];

  List<Widget> _photoControls() {
    final photo = _photo;
    final preview = widget.store.preview;
    return [
      const Text(
        '음식과 영양성분표가 선명하게 보이도록 찍어 주세요. 영양성분표가 읽히고 급여량을 입력하면 열량과 영양소가 표시돼요.',
      ),
      if (photo != null) ...[
        const SizedBox(height: 12),
        Container(
          height: 132,
          decoration: BoxDecoration(
            color: psigLavender,
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.memory(
            photo,
            fit: BoxFit.contain,
            semanticLabel: '선택한 식사 사진',
            errorBuilder: (context, error, stack) =>
                const Center(child: Text('사진 미리보기를 표시할 수 없어요.')),
          ),
        ),
      ],
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 5,
        children: [
          if (_cameraAvailable)
            OutlinedButton.icon(
              style: _outlineButton(),
              onPressed: _busy ? null : () => _choose(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('사진 촬영'),
            ),
          OutlinedButton.icon(
            style: _outlineButton(),
            onPressed: _busy ? null : () => _choose(ImageSource.gallery),
            icon: const Icon(Icons.image_outlined),
            label: Text(photo == null ? '사진 선택' : '다른 사진 선택'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _grams,
        enabled: !_busy,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        maxLength: 10,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: const InputDecoration(
          labelText: '급여량 (선택)',
          suffixText: 'g',
          border: OutlineInputBorder(),
          counterText: '',
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        style: healthButton(psigPlum),
        onPressed: _busy || (photo == null && !preview) ? null : _analyze,
        child: Text(preview ? '예시 분석 보기' : '사진 분석하기'),
      ),
      const SizedBox(height: 6),
      if (preview) const Text('예시 영양 정보로 체험하며 사진은 기기 밖으로 보내지 않아요.'),
      if (!preview) const Text('사진은 분석에 사용하며 식사 기록에는 분석 결과만 저장돼요.'),
      TextButton(
        onPressed: _busy ? null : () => _save('식사했어요.'),
        child: const Text('직접 기록'),
      ),
    ];
  }

  List<Widget> _review(PsigJson result) {
    final items = _mealItems(result);
    final ready = result['status'] == 'ready' && items.isNotEmpty;
    final grams = _amount(result['portionGrams']);
    return [
      if (widget.store.preview || result['demo'] == true)
        const Text(
          '체험용 예시 결과',
          style: TextStyle(color: psigPlum, fontWeight: FontWeight.w700),
        ),
      if (ready) ...[
        if (grams != null) Text('급여량 $grams g'),
        for (final item in items) ...[
          const SizedBox(height: 9),
          _MealItem(item: item),
        ],
      ] else
        const Text('이 사진으로는 음식을 확인하기 어려워요. 사진을 바꾸거나 식사만 기록할 수 있어요.'),
      if (result['notes'] case final List<dynamic> notes)
        for (final note in notes.whereType<String>().take(3))
          if (note.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(note, style: const TextStyle(color: homeQuiet)),
            ),
      const SizedBox(height: 14),
      FilledButton(
        style: healthButton(psigPlum),
        onPressed: _busy
            ? null
            : () => _save(
                ready
                    ? _mealNote(result, items, widget.store.preview)
                    : '식사했어요.',
              ),
        child: Text(ready ? '식사 기록 저장' : '식사만 기록'),
      ),
      TextButton(
        onPressed: _busy ? null : _editPhoto,
        child: const Text('사진·급여량 수정'),
      ),
    ];
  }
}

List<PsigJson> _mealItems(PsigJson result) {
  final items = result['items'];
  return items is List
      ? items
            .whereType<PsigJson>()
            .where((item) => _foodName(item).isNotEmpty)
            .take(8)
            .toList()
      : const [];
}

String _foodName(PsigJson item) => item['name'] is String
    ? String.fromCharCodes((item['name'] as String).trim().runes.take(90))
    : '';

String? _amount(Object? value) {
  if (value is! num || !value.isFinite || value < 0) return null;
  final rounded = value.toStringAsFixed(1);
  return rounded.endsWith('.0')
      ? rounded.substring(0, rounded.length - 2)
      : rounded;
}

List<String> _nutrients(PsigJson item) => [
  for (final entry in const [
    ('calories', '열량', 'kcal'),
    ('protein', '단백질', 'g'),
    ('fat', '지방', 'g'),
    ('carbs', '탄수화물', 'g'),
  ])
    if (_amount(item[entry.$1]) case final value?)
      '${entry.$2} $value ${entry.$3}',
];

String _mealNote(PsigJson result, List<PsigJson> items, bool preview) {
  final grams = _amount(result['portionGrams']);
  return [
    if (preview || result['demo'] == true) '체험용 예시 식사 분석',
    if (grams != null) '급여량 $grams g',
    for (final item in items) ...[
      [_foodName(item), ..._nutrients(item)].join(' · '),
      if (item['basis'] case final String basis when basis.trim().isNotEmpty)
        String.fromCharCodes(basis.trim().runes.take(150)),
    ],
  ].join('\n');
}

ButtonStyle _outlineButton() => OutlinedButton.styleFrom(
  foregroundColor: psigPlum,
  minimumSize: const Size(48, 48),
  side: const BorderSide(color: psigPlum),
);

class _MealItem extends StatelessWidget {
  const _MealItem({required this.item});

  final PsigJson item;

  @override
  Widget build(BuildContext context) {
    final nutrients = _nutrients(item);
    final basis = item['basis'];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: psigLavender,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _foodName(item),
              style: const TextStyle(
                color: homeInk,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            if (nutrients.isEmpty)
              const Text('영양 수치 확인 불가')
            else
              Wrap(
                spacing: 12,
                runSpacing: 5,
                children: [for (final nutrient in nutrients) Text(nutrient)],
              ),
            if (basis is String && basis.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(basis, style: const TextStyle(color: homeQuiet)),
            ],
          ],
        ),
      ),
    );
  }
}
