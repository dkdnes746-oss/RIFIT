import 'package:material_ui/material_ui.dart';

import 'jobs.dart';
import 'oneday_demo.dart';
import 'oneday_theme.dart';

Tag hireTag(HireStatus status) => switch (status) {
  HireStatus.applied => Tag(status.label, icon: Icons.check_rounded),
  HireStatus.offered => Tag(
    status.label,
    color: const Color(0xfffbf0da),
    foreground: const Color(0xff725017),
    icon: Icons.mail_outline_rounded,
  ),
  HireStatus.confirmed => Tag(
    status.label,
    color: limeTint,
    foreground: limeInk,
    icon: Icons.event_available_outlined,
  ),
  HireStatus.completed => Tag(
    status.label,
    color: const Color(0xffe9f0ec),
    foreground: const Color(0xff365647),
    icon: Icons.task_alt_outlined,
  ),
};

Tag jobStatus(OnedayDemo demo, DemoJob job) {
  final status = demo.status(job.id);
  if (status != null) return hireTag(status);
  return demo.isOpen(job)
      ? const Tag('모집 중', color: limeTint, foreground: limeInk)
      : const Tag('모집 마감');
}

String jobAction(OnedayDemo demo, DemoJob job) => switch (demo.status(job.id)) {
  HireStatus.offered => '제안 보기',
  HireStatus.applied || HireStatus.confirmed || HireStatus.completed => '상세 보기',
  null => demo.isOpen(job) ? '지원하기' : '상세 보기',
};

class JobCard extends StatelessWidget {
  const JobCard({
    super.key,
    required this.job,
    required this.demo,
    required this.area,
    required this.onOpen,
    this.selected = false,
    this.recommended = false,
  });

  final DemoJob job;
  final OnedayDemo demo;
  final JobArea area;
  final VoidCallback onOpen;
  final bool selected;
  final bool recommended;

  @override
  Widget build(BuildContext context) {
    final jobKey = job.id;
    final saved = demo.isFavorite(jobKey);
    final radius = BorderRadius.circular(16);
    final action = jobAction(demo, job);
    return Semantics(
      selected: selected,
      child: AnimatedContainer(
        duration: motionDuration(context),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? const Color(0xfff8faec) : paperColor,
          borderRadius: radius,
          border: Border.all(color: selected ? limeBorder : lineColor),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          child: InkWell(
            key: ValueKey('job-card-$jobKey'),
            borderRadius: radius,
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _CategorySquare(job.category),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '${job.category.label} · ${job.business}',
                          style: secondaryStyle.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      jobStatus(demo, job),
                      IconButton(
                        key: ValueKey('favorite-$jobKey'),
                        tooltip: saved ? '찜 해제' : '찜하기',
                        isSelected: saved,
                        onPressed: () => demo.toggleFavorite(jobKey),
                        icon: const Icon(
                          Icons.favorite_border_rounded,
                          color: mutedColor,
                          size: 19,
                        ),
                        selectedIcon: const Icon(
                          Icons.favorite_rounded,
                          color: limeInk,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    job.title,
                    style: sectionTitleStyle.copyWith(fontSize: 18),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 7,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        dateLabel(job.day),
                        style: smallLabelStyle.copyWith(color: mutedColor),
                      ),
                      Text(
                        '${timeLabel(job.startMinute)}–${job.shiftEndLabel}',
                        style: payStyle.copyWith(
                          fontSize: 16,
                          letterSpacing: -.25,
                        ),
                      ),
                      _Meta(
                        Icons.place_outlined,
                        '${job.neighborhood} · 약 ${job.distanceFromLabel(area)}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '유급 ${durationLabel(job.paidMinutes)} · 휴게 ${durationLabel(job.breakMinutes)} · ${job.positions}명 모집',
                    style: secondaryStyle.copyWith(fontSize: 12),
                  ),
                  if (recommended) ...[
                    const SizedBox(height: 6),
                    const Wrap(
                      spacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          Icons.event_available_outlined,
                          size: 14,
                          color: limeInk,
                        ),
                        Text(
                          '가능한 시간 안에 끝나요',
                          style: TextStyle(
                            color: limeInk,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 7),
                  const Divider(height: 1),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              job.payByTask
                                  ? job.payType
                                  : '예상 세전 · ${job.payLabel}',
                              style: secondaryStyle.copyWith(fontSize: 12),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              won(job.expectedPay),
                              style: payStyle.copyWith(fontSize: 26),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                      if (selected &&
                          (demo.canApply(job) || demo.canAccept(job)))
                        FilledButton(
                          key: ValueKey('open-application-$jobKey'),
                          onPressed: onOpen,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: Text(action),
                        )
                      else
                        OutlinedButton(
                          key: ValueKey('open-application-$jobKey'),
                          onPressed: onOpen,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: Text(action),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(icon, size: 13, color: mutedColor),
          ),
        ),
        TextSpan(text: label),
      ],
    ),
    style: secondaryStyle.copyWith(fontWeight: FontWeight.w600),
  );
}

class _CategorySquare extends StatelessWidget {
  const _CategorySquare(this.category, {this.size = 29});
  final JobCategory category;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: categoryColor(category),
      borderRadius: BorderRadius.circular(size > 32 ? 13 : 9),
    ),
    child: Icon(
      jobIcon(category),
      color: categoryInk(category),
      size: size > 32 ? 23 : 15,
    ),
  );
}

class JobDetailPage extends StatelessWidget {
  const JobDetailPage({
    super.key,
    required this.job,
    required this.demo,
    required this.area,
  });

  final DemoJob job;
  final OnedayDemo demo;
  final JobArea area;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: demo,
    builder: (context, _) {
      final status = demo.status(job.id);
      final saved = demo.isFavorite(job.id);
      final apply = demo.canApply(job);
      final accept = demo.canAccept(job);
      final conflict = status == HireStatus.offered
          ? demo.conflictingShift(job)
          : null;
      final action = switch (status) {
        HireStatus.offered =>
          accept
              ? '채용 제안 수락하기'
              : conflict != null
              ? '확정 일정과 겹쳐요'
              : '제안 기간 종료',
        HireStatus.applied => '지원 완료',
        HireStatus.confirmed => '채용 확정',
        HireStatus.completed => '근무 완료',
        null => apply ? '지원하기' : '모집 마감',
      };
      return Scaffold(
        appBar: AppBar(
          surfaceTintColor: Colors.transparent,
          backgroundColor: canvasColor,
          title: const Text(
            '공고 상세',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          actions: [
            const Tag('가상 공고'),
            const SizedBox(width: 6),
            IconButton(
              tooltip: saved ? '찜 해제' : '찜하기',
              icon: Icon(
                saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: limeInk,
              ),
              onPressed: () => demo.toggleFavorite(job.id),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Surface(
                      padding: const EdgeInsets.all(17),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _CategorySquare(job.category, size: 41),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${job.business} · ${job.category.label}',
                                  style: secondaryStyle,
                                ),
                              ),
                              jobStatus(demo, job),
                            ],
                          ),
                          const SizedBox(height: 13),
                          Text(
                            job.title,
                            style: pageTitleStyle.copyWith(fontSize: 27),
                          ),
                          const SizedBox(height: 15),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${job.payType} ',
                                  style: smallLabelStyle.copyWith(
                                    color: limeInk,
                                  ),
                                ),
                                TextSpan(text: won(job.pay)),
                              ],
                            ),
                            style: payStyle.copyWith(fontSize: 35),
                          ),
                          const SizedBox(height: 5),
                          if (!job.payByTask)
                            Text(
                              '예상 세전 수입 ${won(job.expectedPay)}',
                              style: secondaryStyle,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text('업무 소개', style: sectionTitleStyle),
                    const SizedBox(height: 8),
                    Text(
                      job.description,
                      style: const TextStyle(fontSize: 15, height: 1.6),
                    ),
                    const SizedBox(height: 22),
                    const Text('근무 조건', style: sectionTitleStyle),
                    const SizedBox(height: 9),
                    Surface(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Column(
                        children: [
                          _detailRow('근무일 · 시간', job.shiftLabel),
                          _detailRow('유급 근무시간', durationLabel(job.paidMinutes)),
                          _detailRow('휴게시간', durationLabel(job.breakMinutes)),
                          _detailRow('모집 인원', '${job.positions}명'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text('근무지', style: sectionTitleStyle),
                    const SizedBox(height: 8),
                    Surface(
                      color: const Color(0xfff0f3e9),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.place_outlined, color: limeInk),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${job.neighborhood} · 약 ${job.distanceFromLabel(area)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                const Text(
                                  '가상 근무지의 동네 단위 위치입니다.',
                                  style: secondaryStyle,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (status != null) ...[
                      const SizedBox(height: 22),
                      const Text('지원 상태', style: sectionTitleStyle),
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final value in HireStatus.values)
                            if (value == status)
                              hireTag(value)
                            else
                              Tag(value.label),
                        ],
                      ),
                      if (status == HireStatus.offered)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            conflict == null
                                ? '제안을 수락하면 채용이 확정돼요.'
                                : '확정된 ${conflict.title} 근무와 시간이 겹쳐요. 내 일정에서 확인해 주세요.',
                            style: secondaryStyle,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: paperColor,
            border: Border(top: BorderSide(color: lineColor)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 9, 18, 10),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('detail-apply'),
                      onPressed: apply || accept
                          ? () {
                              final completed = apply
                                  ? demo.apply(job)
                                  : demo.accept(job);
                              if (completed) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      apply
                                          ? '테스트 지원이 완료됐어요.'
                                          : '제안을 수락했어요. 내 일정에서 확인하세요.',
                                    ),
                                  ),
                                );
                              }
                            }
                          : null,
                      child: Text(action),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: secondaryStyle)),
        const SizedBox(width: 10),
        Flexible(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
