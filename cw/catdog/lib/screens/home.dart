import 'package:catdog/psig_daily_care.dart';
import 'package:catdog/psig_palette.dart';
import 'package:catdog/psig_store.dart';
import 'package:flutter/material.dart';

import 'daily_care.dart';
import 'health_ui.dart';
import 'record_editor.dart';

const _tileWater = psigWhite;
const _tileStool = psigWhite;
const _tileWalk = psigWhite;
const _tileAdd = psigPlum;
const _mochaPortrait = 'assets/images/mocha-camera.webp';
const _homeIvory = Color(0xffFAF7F0);

class PsigHome extends StatelessWidget {
  const PsigHome({
    super.key,
    required this.store,
    required this.onCamera,
    required this.onTrends,
    required this.onCheck,
    required this.onAdvice,
    required this.onHospitals,
    required this.onRecords,
    this.care,
    this.onGuidedCheck,
    this.onSharedCare,
    this.onCarePass,
    this.onBirthday,
  });

  final PsigStore store;
  final PsigDailyCare? care;
  final VoidCallback onCamera,
      onTrends,
      onCheck,
      onAdvice,
      onHospitals,
      onRecords;
  final ValueChanged<String>? onGuidedCheck;
  final VoidCallback? onSharedCare, onCarePass, onBirthday;

  void _withPet(BuildContext context, HealthRow? pet, VoidCallback next) {
    final id = pet?['id'];
    if (id is! String || id.isEmpty) {
      showPetEditor(context, store);
      return;
    }
    if (store.petId != id) store.selectPet(id);
    next();
  }

  void _addRecord(
    BuildContext context,
    HealthRow? pet, {
    HealthKind kind = HealthKind.note,
    bool medication = false,
  }) {
    final id = pet?['id'];
    if (id is! String || id.isEmpty) {
      showPetEditor(context, store);
      return;
    }
    if (store.petId != id) store.selectPet(id);
    showRecordEditor(
      context,
      store,
      id,
      initialKind: kind,
      medication: medication,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final pet = activePet(store);
      final name = valueOf(pet?['name']);
      final now = DateTime.now();
      final records = petRecords(store, pet);
      final today = records.where((row) {
        if (row['type'] == HealthKind.reminder.name) return false;
        final occurred = readTime(row['at']);
        return occurred != null && sameDay(now, occurred);
      }).toList();
      final reminders =
          records
              .where(
                (row) =>
                    row['type'] == HealthKind.reminder.name &&
                    readTime(row['dueAt']) != null,
              )
              .toList()
            ..sort(
              (a, b) => readTime(a['dueAt'])!.compareTo(readTime(b['dueAt'])!),
            );
      final upcoming = reminders
          .where((row) => !readTime(row['dueAt'])!.isBefore(now))
          .firstOrNull;
      final due = upcoming ?? reminders.lastOrNull;
      final water = _total(today, 'water');
      final walk = _total(today, 'walk');
      final stool = today
          .where(
            (row) => row['type'] == 'stool' && valueOf(row['note']).isNotEmpty,
          )
          .firstOrNull;
      final demoScore = store.preview && pet?['id'] == 'mocha';

      return DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_homeIvory, psigWhite],
            stops: [.34, 1],
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PetBar(
                      store: store,
                      pet: pet,
                      heading: name.isEmpty ? '반려동물의 오늘' : '$name의 오늘',
                    ),
                    if (onBirthday case final openBirthday?)
                      _HomeAction(
                        icon: Icons.cake_outlined,
                        label: '생일 챙기기',
                        secondary: switch (readTime(pet?['birthday'])) {
                          final day? => shortDate(day),
                          null => null,
                        },
                        onPressed: () => _withPet(context, pet, openBirthday),
                      ),
                    const SizedBox(height: 15),
                    PsigDailyCarePanel(
                      store: store,
                      care: care,
                      onRegister: () => showPetEditor(context, store),
                      onGuidedCheck: (summary) {
                        final guided = onGuidedCheck;
                        if (guided == null) {
                          onCheck();
                        } else {
                          guided(summary);
                        }
                      },
                      onCamera: () => _withPet(context, pet, onCamera),
                      onHospitals: onHospitals,
                      onRecords: onRecords,
                      onSchedule: () =>
                          _addRecord(context, pet, kind: HealthKind.reminder),
                      onSharedCare: onSharedCare,
                      onCarePass: onCarePass,
                    ),
                    const SizedBox(height: 21),
                    _ScoreCard(
                      photo: store.preview
                          ? switch (pet?['id']) {
                              'mocha' => _mochaPortrait,
                              'gureum' => 'assets/images/gureum.jpg',
                              _ => null,
                            }
                          : null,
                      petName: name,
                      demoScore: demoScore,
                      noPet: pet == null,
                      onTrends: () => _withPet(context, pet, onTrends),
                    ),
                    const SizedBox(height: 12),
                    _DailyGrid(
                      cards: [
                        _DailyTile(
                          title: '음수량',
                          value: water == null
                              ? '기록 없음'
                              : '${_number(water)} mL',
                          icon: Icons.water_drop_outlined,
                          color: _tileWater,
                          onTap: () =>
                              _addRecord(context, pet, kind: HealthKind.water),
                        ),
                        _DailyTile(
                          title: '배변 상태',
                          value: valueOf(stool?['note'], '기록 없음'),
                          icon: Icons.eco_outlined,
                          color: _tileStool,
                          onTap: () =>
                              _addRecord(context, pet, kind: HealthKind.stool),
                        ),
                        _DailyTile(
                          title: '산책 시간',
                          value: walk == null ? '기록 없음' : '${_number(walk)}분',
                          icon: Icons.directions_walk_rounded,
                          color: _tileWalk,
                          onTap: () =>
                              _addRecord(context, pet, kind: HealthKind.walk),
                        ),
                        _DailyTile(
                          title: '기록 추가',
                          icon: Icons.add_rounded,
                          color: _tileAdd,
                          emphasized: true,
                          onTap: () => _addRecord(context, pet),
                        ),
                      ],
                    ),
                    const SizedBox(height: 13),
                    FilledButton.icon(
                      onPressed: () => _withPet(context, pet, onCamera),
                      style: healthButton(homeGreen),
                      icon: const Icon(Icons.camera_alt_outlined, size: 22),
                      label: Text(pet == null ? '반려동물 등록' : 'AI 카메라 열기'),
                    ),
                    const SizedBox(height: 24),
                    const HealthHeading('돌봄 바로가기', color: homeInk),
                    const SizedBox(height: 5),
                    _HomeAction(
                      icon: Icons.fact_check_outlined,
                      label: '건강 체크 시작',
                      onPressed: () => _withPet(context, pet, onCheck),
                      secondary: _remainingChecks(store),
                    ),
                    _HomeAction(
                      icon: Icons.medical_services_outlined,
                      label: '수의사 자문',
                      onPressed: () => _withPet(context, pet, onAdvice),
                    ),
                    _HomeAction(
                      icon: Icons.local_hospital_outlined,
                      label: '동물병원 찾기',
                      onPressed: onHospitals,
                    ),
                    _HomeAction(
                      icon: Icons.menu_book_outlined,
                      label: '건강 기록',
                      onPressed: onRecords,
                    ),
                    _HomeAction(
                      icon: Icons.medication_outlined,
                      label: '복약 일정 추가',
                      onPressed: () =>
                          _addRecord(context, pet, medication: true),
                    ),
                    const SizedBox(height: 17),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Expanded(
                          child: HealthHeading('오늘의 기록', color: homeInk),
                        ),
                        TextButton(
                          onPressed: onRecords,
                          style: TextButton.styleFrom(
                            foregroundColor: homeGreen,
                            minimumSize: const Size(48, 48),
                          ),
                          child: const Text('기록 열기'),
                        ),
                      ],
                    ),
                    if (today.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5, bottom: 8),
                        child: Text(
                          pet == null
                              ? '반려동물을 등록한 뒤 건강 기록을 시작하세요.'
                              : '오늘 저장한 기록이 없습니다.',
                          style: const TextStyle(color: homeQuiet, height: 1.5),
                        ),
                      )
                    else
                      for (final row in today.take(3))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            valueOf(row['note'], HealthKind.of(row).title),
                            style: const TextStyle(
                              color: homeInk,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(HealthKind.of(row).title),
                          leading: Icon(
                            HealthKind.of(row).icon,
                            color: homeGreen,
                          ),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            color: homeGreen,
                          ),
                          onTap: onRecords,
                        ),
                    if (due != null) ...[
                      const SizedBox(height: 10),
                      _DueNotice(
                        due: due,
                        overdue: upcoming == null,
                        onTap: onRecords,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

String? _remainingChecks(PsigStore store) {
  final count = store.entitlements['textChecks'];
  if (store.entitlements['subscription'] == true ||
      count is! num ||
      count < 0) {
    return null;
  }
  return '텍스트 체크 ${count.toInt()}회 남음';
}

num? _total(List<HealthRow> records, String type) {
  final measures = records
      .where((row) => row['type'] == type)
      .map((row) => row['value'])
      .whereType<num>()
      .where((value) => value.isFinite && value > 0);
  if (measures.isEmpty) return null;
  return measures.fold<num>(0, (sum, value) => sum + value);
}

String _number(num value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(1);

class _PetBar extends StatelessWidget {
  const _PetBar({
    required this.store,
    required this.pet,
    required this.heading,
  });

  final PsigStore store;
  final HealthRow? pet;
  final String heading;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Icon(Icons.pets_rounded, color: homeGreen, size: 23),
          const SizedBox(width: 8),
          Expanded(child: HealthHeading(heading, color: homeInk, large: true)),
          if (pet != null)
            IconButton(
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              onPressed: () => showPetEditor(context, store, pet),
              tooltip: '반려동물 정보 수정',
              icon: const Icon(Icons.edit_outlined, color: homeGreen, size: 21),
            ),
        ],
      ),
      const SizedBox(height: 1),
      PetControls(store: store, pet: pet),
    ],
  );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.photo,
    required this.petName,
    required this.demoScore,
    required this.noPet,
    required this.onTrends,
  });

  final String? photo;
  final String petName;
  final bool demoScore, noPet;
  final VoidCallback onTrends;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final hasPhoto = photo != null;
    final ink = hasPhoto ? psigWhite : homeInk;
    final accent = hasPhoto ? psigWhite : homeGreen;
    final score = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            '오늘의 AI 건강 스코어',
            style: type.titleMedium?.copyWith(
              color: ink,
              fontWeight: FontWeight.w700,
              height: 1.32,
            ),
          ),
        ),
        const SizedBox(height: 9),
        if (demoScore) ...[
          Semantics(
            label: '예시 AI 스코어 100점 만점에 82점',
            excludeSemantics: true,
            child: Text.rich(
              TextSpan(
                text: '82',
                style: const TextStyle(
                  fontSize: 49,
                  height: 1.04,
                  fontWeight: FontWeight.w700,
                ),
                children: [
                  TextSpan(
                    text: ' / 100',
                    style: type.bodyLarge?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              style: TextStyle(color: accent),
            ),
          ),
          Text('체험 예시 점수', style: TextStyle(color: ink, fontSize: 12)),
        ] else
          Text(
            noPet ? '반려동물을 등록해 보세요' : '점수 없음',
            style: type.titleLarge?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
              height: 1.24,
            ),
          ),
      ],
    );
    final details = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          score,
          const SizedBox(height: 3),
          TextButton.icon(
            onPressed: onTrends,
            style: TextButton.styleFrom(
              foregroundColor: accent,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            ),
            icon: const Icon(Icons.trending_up_rounded, size: 18),
            label: const Text('건강 추세 보기'),
          ),
        ],
      ),
    );
    const corners = BorderRadius.all(Radius.circular(23));
    return ClipRRect(
      borderRadius: corners,
      child: Container(
        color: hasPhoto ? psigBlackberry : psigLavender,
        foregroundDecoration: hasPhoto
            ? null
            : BoxDecoration(
                border: Border.all(color: psigPlum),
                borderRadius: corners,
              ),
        child: LayoutBuilder(
          builder: (context, box) {
            if (!hasPhoto) return details;
            final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
            final textWidthRatio = largeText ? .75 : .60;
            return Stack(
              children: [
                Positioned.fill(
                  child: _PetPortrait(photo: photo, petName: petName),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            psigBlackberry.withValues(alpha: .92),
                            psigBlackberry.withValues(alpha: .78),
                            psigBlackberry.withValues(alpha: .24),
                            psigBlackberry.withValues(alpha: .05),
                          ],
                          stops: [0, textWidthRatio - .06, .9, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 220),
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    heightFactor: 1,
                    child: SizedBox(
                      width: box.maxWidth * textWidthRatio,
                      child: details,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PetPortrait extends StatelessWidget {
  const _PetPortrait({required this.photo, required this.petName});

  final String? photo;
  final String petName;

  @override
  Widget build(BuildContext context) {
    const fallback = Center(
      child: Icon(Icons.pets_rounded, color: psigWhite, size: 42),
    );
    return ClipRect(
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        child: SizedBox.expand(
          key: ValueKey((petName, photo)),
          child: photo == null
              ? fallback
              : Image.asset(
                  photo!,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -.22),
                  semanticLabel: '$petName 사진',
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}

class _DailyGrid extends StatelessWidget {
  const _DailyGrid({required this.cards});
  final List<_DailyTile> cards;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final twoColumns =
          box.maxWidth >= 280 &&
          MediaQuery.textScalerOf(context).scale(16) <= 21;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (twoColumns)
            for (var i = 0; i < cards.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: cards[i]),
                    const SizedBox(width: 8),
                    Expanded(child: cards[i + 1]),
                  ],
                ),
              ),
            ]
          else
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(height: 7),
              cards[i],
            ],
        ],
      );
    },
  );
}

class _DailyTile extends StatelessWidget {
  const _DailyTile({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
    this.value,
    this.emphasized = false,
  });

  final String title;
  final String? value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final foreground = emphasized ? Colors.white : homeInk;
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
        side: const BorderSide(color: psigPlum),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 86),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: foreground, size: 21),
                const SizedBox(height: 5),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: emphasized ? 16 : 13,
                    height: 1.2,
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (value case final metric?) ...[
                  const SizedBox(height: 4),
                  Text(
                    metric,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: homeInk,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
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
}

class _HomeAction extends StatelessWidget {
  const _HomeAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.secondary,
  });

  final IconData icon;
  final String label;
  final String? secondary;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            children: [
              Icon(icon, color: homeGreen, size: 21),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: homeInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (secondary case final message?)
                      Text(
                        message,
                        style: const TextStyle(color: homeQuiet, fontSize: 12),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: homeGreen,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DueNotice extends StatelessWidget {
  const _DueNotice({
    required this.due,
    required this.overdue,
    required this.onTap,
  });

  final HealthRow due;
  final bool overdue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final day = readTime(due['dueAt'])!;
    return Material(
      color: psigWhite,
      borderRadius: BorderRadius.circular(13),
      child: ListTile(
        minTileHeight: 58,
        leading: const Icon(Icons.event_available_outlined, color: homeGreen),
        title: Text(valueOf(due['note'], '등록된 일정')),
        subtitle: Text(
          '${overdue ? '지난 일정' : '다가오는 일정'} · ${shortDate(day)} ${timeLabel(day)}',
        ),
        trailing: const Icon(Icons.chevron_right_rounded, color: homeGreen),
        onTap: onTap,
      ),
    );
  }
}
