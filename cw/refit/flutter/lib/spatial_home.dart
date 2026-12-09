import 'package:flutter/material.dart';

import 'aurora_style.dart';
import 'workspace.dart';

const _ink = AuroraStyle.ink;
const _surface = Color(0xf2ffffff);
const _accent = AuroraStyle.accent;
const _ice = AuroraStyle.lavender;
const _navy = AuroraStyle.midnight;
const _muted = AuroraStyle.muted;
const _rule = Color(0xffd9d9ea);

typedef _Record = Map<String, dynamic>;
typedef _Task = ({
  IconData icon,
  String title,
  String description,
  String route,
});
typedef _Job = ({
  String id,
  String title,
  String stage,
  String company,
  DateTime? date,
  String dateName,
  bool invited,
});

const _buyerTools = <_Task>[
  (
    icon: Icons.post_add_outlined,
    title: '제안 요청 작성',
    description: '업무 범위와 평가 기준을 정합니다.',
    route: 'bidNew',
  ),
  (
    icon: Icons.fact_check_outlined,
    title: '제안서 심사',
    description: '제출된 제안서를 비교합니다.',
    route: 'review',
  ),
  (
    icon: Icons.apartment_outlined,
    title: '운영기업 찾기',
    description: '검증된 분야와 운영 사례를 살펴봅니다.',
    route: 'directory',
  ),
];

const _operatorTools = <_Task>[
  (
    icon: Icons.search_rounded,
    title: '입찰공고 보기',
    description: '참여할 공고와 초대 내역을 살펴봅니다.',
    route: 'bids',
  ),
  (
    icon: Icons.folder_open_outlined,
    title: '내 제안서 보기',
    description: '제출 내역과 보완 요청을 확인합니다.',
    route: 'review',
  ),
  (
    icon: Icons.verified_outlined,
    title: '주력분야 검증',
    description: '우리 회사의 운영 분야를 등록합니다.',
    route: 'specialty',
  ),
];

Iterable<_Record> _records(Object? value) =>
    value is List ? value.whereType<_Record>() : const [];

String? _text(Object? value) {
  if (value is! String) return null;
  final result = value.trim();
  return result.isEmpty ? null : result;
}

DateTime? _date(Object? value) => DateTime.tryParse(_text(value) ?? '');
String? _stage(_Record row) =>
    _text(row['effectiveStatus']) ?? _text(row['status']);

String _jobRoute(_Job job, bool buyer) {
  final section = job.stage == 'review' || (!buyer && job.stage != 'open')
      ? 'review'
      : 'bidOpen';
  return '$section:${job.id}';
}

String _stageLabel(_Job job) => switch (job.stage) {
  'open' when job.invited => '초대받음',
  'open' => '접수 중',
  'review' => '심사 중',
  'draft' => '작성 중',
  'submitted' => '제출 완료',
  'revision_requested' => '보완 요청',
  'withdrawn' => '철회',
  _ => '상태 확인',
};

String _formattedDate(DateTime time) {
  final korea = time.toUtc().add(const Duration(hours: 9));
  return '${korea.month}월 ${korea.day}일';
}

String _dateLabel(_Job job) {
  final date = job.date;
  return date == null
      ? (job.dateName == '마감' ? '마감일 미정' : '')
      : '${_formattedDate(date)} ${job.dateName}';
}

int _compareDates(_Job a, _Job b) {
  final aTime = a.date?.millisecondsSinceEpoch ?? 8640000000000000;
  final bTime = b.date?.millisecondsSinceEpoch ?? 8640000000000000;
  final order = aTime.compareTo(bTime);
  return order == 0 ? a.title.compareTo(b.title) : order;
}

class SpatialHome extends StatelessWidget {
  const SpatialHome({
    required this.workspace,
    required this.navigate,
    super.key,
  });

  final Workspace workspace;
  final ValueChanged<String> navigate;

  List<_Job> _jobs(bool buyer) {
    final tenders = {
      for (final row in _records(workspace.data['rfps']))
        if (_text(row['id']) case final id?)
          if (!buyer ||
              row['buyerId'] == null ||
              row['buyerId'] == workspace.orgId)
            id: row,
    };
    if (buyer) {
      return [
        for (final MapEntry(:key, :value) in tenders.entries)
          if (['draft', 'open', 'review'].contains(_stage(value)))
            (
              id: key,
              title: _text(value['title']) ?? '제안 요청',
              stage: _stage(value)!,
              company: _text(value['category']) ?? '',
              date: _date(value['due']),
              dateName: _stage(value) == 'review' ? '접수 마감' : '마감',
              invited: false,
            ),
      ]..sort(_compareDates);
    }
    final folder = {
      for (final row in _records(workspace.data['bidFolder']))
        if (_text(row['rfpId']) case final id?)
          if (tenders.containsKey(id)) id: row,
    };
    return [
      for (final MapEntry(:key, :value) in tenders.entries)
        if (_stage(value) == 'open' && !folder.containsKey(key))
          (
            id: key,
            title: _text(value['title']) ?? '입찰공고',
            stage: 'open',
            company: _text(value['buyerName']) ?? '',
            date: _date(value['due']),
            dateName: '마감',
            invited:
                value['invited'] is List &&
                (value['invited'] as List).contains(workspace.orgId),
          ),
      for (final MapEntry(:key, :value) in folder.entries)
        (
          id: key,
          title:
              _text(value['title']) ?? _text(tenders[key]?['title']) ?? '내 제안서',
          stage: _text(value['status']) ?? '',
          company: _text(tenders[key]?['buyerName']) ?? '',
          date: _date(value['updatedAt']) ?? _date(value['submittedAt']),
          dateName: '갱신',
          invited: false,
        ),
    ]..sort(_compareDates);
  }

  _Job? _next(List<_Job> jobs, bool buyer) {
    if (buyer) {
      return jobs.where((job) => job.stage == 'review').firstOrNull ??
          jobs.where((job) => job.stage == 'open').firstOrNull ??
          jobs.firstOrNull;
    }
    return jobs.where((job) => job.stage == 'revision_requested').firstOrNull ??
        jobs.where((job) => job.stage == 'draft').firstOrNull ??
        jobs.where((job) => job.invited).firstOrNull ??
        jobs.where((job) => job.stage == 'open').firstOrNull ??
        jobs.reversed.where((job) => job.stage == 'submitted').firstOrNull;
  }

  String _nextLabel(_Job? job, bool buyer) => switch (job?.stage) {
    'review' => '이 입찰 심사하기',
    'revision_requested' => '보완 요청 확인',
    'draft' => '초안 열기',
    'submitted' => '제안서 열기',
    'open' => buyer ? '접수 현황 보기' : '공고 확인하기',
    _ => buyer ? '제안 요청 작성' : '입찰공고 보기',
  };

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final jobs = _jobs(buyer);
    final next = _next(jobs, buyer);
    final org = _text(workspace.data['orgName']);
    final theme = Theme.of(context);
    final schedule = _Schedule(
      title: buyer ? '발주 일정' : '입찰·제출 일정',
      jobs: jobs,
      onOpen: (job) => navigate(_jobRoute(job, buyer)),
      onSeeAll: () => navigate('bids'),
      seeAll: buyer ? '전체 발주 보기' : '전체 공고 보기',
      empty: buyer ? '제안 요청을 작성하면 여기에 일정이 표시됩니다.' : '입찰공고에서 참여할 업무를 찾아보세요.',
    );
    final tools = _Tools(
      tasks: buyer ? _buyerTools : _operatorTools,
      navigate: navigate,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            '업무 공간',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: _ink,
              fontWeight: FontWeight.w700,
              letterSpacing: -.75,
              height: 1.2,
            ),
          ),
        ),
        if (org != null) ...[
          const SizedBox(height: 6),
          Text(org, style: theme.textTheme.bodyMedium?.copyWith(color: _muted)),
        ],
        const SizedBox(height: 23),
        _FocusPanel(
          job: next,
          title: next?.title ?? (buyer ? '새 제안 요청을 시작하세요' : '참여할 입찰을 찾아보세요'),
          action: _nextLabel(next, buyer),
          onOpen: () => navigate(
            next == null ? (buyer ? 'bidNew' : 'bids') : _jobRoute(next, buyer),
          ),
        ),
        const SizedBox(height: 32),
        LayoutBuilder(
          builder: (context, bounds) {
            if (bounds.maxWidth < 720) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [schedule, const SizedBox(height: 28), tools],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 7, child: schedule),
                const SizedBox(width: 23),
                Expanded(flex: 4, child: tools),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FocusPanel extends StatelessWidget {
  const _FocusPanel({
    required this.job,
    required this.title,
    required this.action,
    required this.onOpen,
  });

  final _Job? job;
  final String title;
  final String action;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = job;
    final dates = item == null ? '' : _dateLabel(item);
    final details = [
      if (item != null && item.company.isNotEmpty) item.company,
      if (dates.isNotEmpty) dates,
    ].join(' · ');
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_navy, Color(0xff282347), Color(0xff463572)],
          stops: [0, .63, 1],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x34393061),
            offset: Offset(0, 12),
            blurRadius: 24,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 600;
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '다음 작업',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: _ice,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: _surface,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.45,
                  height: 1.25,
                ),
              ),
              if (details.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  details,
                  style: theme.textTheme.bodySmall?.copyWith(color: _ice),
                ),
              ],
            ],
          );
          final control = Column(
            crossAxisAlignment: wide
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (item != null) ...[
                DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(
                      side: BorderSide(color: Color(0xff8779ba)),
                    ),
                    color: const Color(0xff4e426c),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    child: Text(
                      _stageLabel(item),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: _surface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: onOpen,
                style: FilledButton.styleFrom(
                  backgroundColor: AuroraStyle.mint,
                  foregroundColor: _navy,
                  minimumSize: const Size(48, 47),
                  shape: const StadiumBorder(),
                ),
                label: Text(action),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                iconAlignment: IconAlignment.end,
              ),
            ],
          );
          return Padding(
            padding: EdgeInsets.all(wide ? 29 : 19),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: content),
                      const SizedBox(width: 20),
                      control,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [content, const SizedBox(height: 16), control],
                  ),
          );
        },
      ),
    );
  }
}

class _Schedule extends StatelessWidget {
  const _Schedule({
    required this.title,
    required this.jobs,
    required this.onOpen,
    required this.onSeeAll,
    required this.seeAll,
    required this.empty,
  });

  final String title;
  final List<_Job> jobs;
  final ValueChanged<_Job> onOpen;
  final VoidCallback onSeeAll;
  final String seeAll;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = jobs.take(4).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              color: _ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 9),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Text(
              empty,
              style: theme.textTheme.bodyMedium?.copyWith(color: _muted),
            ),
          )
        else
          DecoratedBox(
            decoration: const BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.all(Radius.circular(15)),
              border: Border.fromBorderSide(BorderSide(color: _rule)),
            ),
            child: Column(
              children: [
                for (final (index, job) in visible.indexed)
                  _TimelineRow(
                    job: job,
                    first: index == 0,
                    last: index == visible.length - 1,
                    onOpen: () => onOpen(job),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            label: Text(seeAll),
            icon: const Icon(Icons.arrow_forward_rounded, size: 17),
            iconAlignment: IconAlignment.end,
            onPressed: onSeeAll,
          ),
        ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.job,
    required this.first,
    required this.last,
    required this.onOpen,
  });

  final _Job job;
  final bool first;
  final bool last;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = _dateLabel(job);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        child: Stack(
          children: [
            Positioned(
              left: 20,
              width: 1,
              top: first ? 24 : 0,
              bottom: last ? null : 0,
              height: last ? (first ? 0 : 24) : null,
              child: const ColoredBox(color: _rule),
            ),
            Positioned(
              left: 15.5,
              top: 19,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: first ? _accent : _surface,
                  border: Border.all(color: _accent, width: 1.4),
                ),
                child: const SizedBox.square(dimension: 10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(34, 12, 10, 11),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          job.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: _ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            _stageLabel(job),
                            if (date.isNotEmpty) date,
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: _accent,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tools extends StatelessWidget {
  const _Tools({required this.tasks, required this.navigate});

  final List<_Task> tasks;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.all(Radius.circular(16)),
        boxShadow: [
          BoxShadow(
            color: Color(0x22393061),
            offset: Offset(0, 7),
            blurRadius: 17,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 15, 13, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(5, 0, 5, 7),
                child: Semantics(
                  header: true,
                  child: Text(
                    '업무 도구',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              for (final task in tasks)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 5),
                  minLeadingWidth: 19,
                  horizontalTitleGap: 10,
                  leading: AuroraIcon(task.icon, size: 32),
                  title: Text(task.title, style: const TextStyle(color: _ink)),
                  subtitle: Text(
                    task.description,
                    style: theme.textTheme.bodySmall?.copyWith(color: _muted),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: _accent,
                  ),
                  onTap: () => navigate(task.route),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
