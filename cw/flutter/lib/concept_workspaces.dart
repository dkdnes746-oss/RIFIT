import 'package:flutter/material.dart';

import 'workspace.dart';

List<Map> _rows(Object? value) =>
    value is List ? value.whereType<Map>().toList() : const [];

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

String _status(Map rfp) => switch (rfp['effectiveStatus'] ?? rfp['status']) {
  'draft' => '작성 중',
  'open' => '접수 중',
  'review' => '심사 중',
  'closed' => '종료',
  'submitted' => '제출 완료',
  'revision_requested' => '보완 요청',
  'withdrawn' => '철회',
  _ => '등록됨',
};

const _categories = [
  ('고객센터', Icons.headset_mic_outlined),
  ('채용대행', Icons.person_search_outlined),
  ('급여·인사관리', Icons.description_outlined),
  ('물류센터', Icons.inventory_2_outlined),
];

class PartnerHome extends StatelessWidget {
  const PartnerHome({
    required this.workspace,
    required this.navigate,
    this.exchange = false,
    super.key,
  });

  final Workspace workspace;
  final ValueChanged<String> navigate;
  final bool exchange;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final directory = workspace.data['directory'] as Map? ?? {};
    final companies = _rows(directory['operators']);
    final records = buyer
        ? (exchange
              ? companies
              : companies.where(
                  (row) =>
                      (row['specialtyVerification'] as Map?)?['status'] ==
                      'verified',
                ))
        : _rows(workspace.data['rfps']).where((row) => _status(row) == '접수 중');
    final rows = records.take(exchange ? 6 : 4).toList();
    final heading = buyer
        ? (exchange ? '운영기업 검색' : '운영기업 찾기')
        : (exchange ? '입찰공고 탐색' : '입찰 기회 찾기');
    final actions = Wrap(
      spacing: 9,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: () => navigate(buyer ? 'bidNew' : 'bids'),
          icon: Icon(
            buyer ? Icons.add_rounded : Icons.search_rounded,
            size: 18,
          ),
          label: Text(buyer ? '제안 요청 시작' : '입찰공고 보기'),
        ),
        OutlinedButton(
          onPressed: () => navigate('directory'),
          child: Text(buyer ? '전체 운영기업' : '우리 회사 홍보'),
        ),
      ],
    );
    final discovery = LayoutBuilder(
      builder: (context, size) {
        final columns = buyer && exchange && size.maxWidth >= 690;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Title(
              buyer ? (exchange ? '공개 운영기업' : '검증된 주력분야') : '접수 중인 공고',
              small: true,
            ),
            const SizedBox(height: 8),
            if (columns && rows.isNotEmpty)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const _PartnerColumns(
                  name: Text('업체명'),
                  category: Text('운영 분야'),
                  region: Text('지역'),
                  verification: Text('주력분야 검증'),
                  header: true,
                ),
              )
            else
              Divider(color: palette.outlineVariant, height: 1),
            if (rows.isEmpty)
              _Empty(
                message: buyer
                    ? exchange
                          ? '아직 공개된 운영기업이 없습니다.'
                          : '현재 주력분야 검증을 마친 업체가 없습니다.'
                    : '현재 접수 중인 공고가 없습니다.',
                label: buyer ? '운영기업 목록 보기' : '전체 입찰공고 보기',
                onPressed: () => navigate(buyer ? 'directory' : 'bids'),
              )
            else
              for (final row in rows)
                if (buyer)
                  _PartnerRow(row: row, navigate: navigate, columns: columns)
                else
                  _TenderRow(row: row, navigate: navigate),
          ],
        );
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(heading),
        const SizedBox(height: 10),
        Text(
          buyer
              ? '필요한 운영 분야에서 수행 사례와 검증 내역을 살펴보세요.'
              : '공고의 요청 조건을 살펴보고 참여할 입찰을 선택하세요.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: palette.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 17),
        if (buyer && exchange) ...[
          _ExchangeLookup(navigate: navigate),
          const SizedBox(height: 13),
        ],
        actions,
        if (buyer && !exchange) ...[
          const SizedBox(height: 20),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final (label, icon) in _categories)
                ActionChip(
                  avatar: Icon(icon, size: 17, color: palette.primary),
                  label: Text(label),
                  onPressed: () => navigate('directory:$label'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        if (exchange) discovery else _Surface(child: discovery),
      ],
    );
  }
}

class _ExchangeLookup extends StatefulWidget {
  const _ExchangeLookup({required this.navigate});
  final ValueChanged<String> navigate;

  @override
  State<_ExchangeLookup> createState() => _ExchangeLookupState();
}

class _ExchangeLookupState extends State<_ExchangeLookup> {
  String _field = '';

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return _Surface(
      filled: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final selector = DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _field,
            decoration: const InputDecoration(
              labelText: '운영 분야',
              prefixIcon: Icon(Icons.search_rounded),
              isDense: true,
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('전체 분야')),
              for (final (name, _) in _categories)
                DropdownMenuItem(
                  value: name,
                  child: Text(name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) => setState(() => _field = value ?? ''),
          );
          final search = FilledButton(
            onPressed: () => widget.navigate(
              _field.isEmpty ? 'directory' : 'directory:$_field',
            ),
            style: FilledButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
            ),
            child: const Text('분야 검색'),
          );
          if (box.maxWidth < 420) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [selector, const SizedBox(height: 8), search],
            );
          }
          return Row(
            children: [
              Expanded(child: selector),
              const SizedBox(width: 9),
              search,
            ],
          );
        },
      ),
    );
  }
}

class FlowHome extends StatelessWidget {
  const FlowHome({
    required this.workspace,
    required this.navigate,
    this.studio = false,
    super.key,
  });

  final Workspace workspace;
  final ValueChanged<String> navigate;
  final bool studio;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final rfps = _rows(workspace.data['rfps']);
    final review = buyer
        ? rfps.where((row) => _status(row) == '심사 중').toList()
        : _rows(workspace.data['bidFolder']);
    final open = rfps.where((row) => _status(row) == '접수 중').toList();
    final next = (buyer ? review.firstOrNull : null) ?? open.firstOrNull;
    final nextId = _text(next?['id']);
    final nextRoute = nextId == null
        ? (buyer ? 'bidNew' : 'bids')
        : 'bidOpen:$nextId';
    final nextLabel = nextId == null
        ? (buyer ? '제안 요청 시작' : '입찰공고 보기')
        : buyer && _status(next!) == '심사 중'
        ? '심사 화면 열기'
        : (buyer ? '발주 상세 보기' : '공고 확인하기');
    final criteria = studio && buyer ? _rows(next?['rubric']) : const <Map>[];
    final submitted = studio && buyer ? (next?['submittedCount']) : null;
    final links = buyer
        ? [
            ('제안 접수', '진행 중인 발주와 요청 내역', 'bids', Icons.inbox_outlined),
            ('AI·최종 심사', '평가 점수와 제안서 근거', 'review', Icons.fact_check_outlined),
          ]
        : [
            ('입찰공고', '참여할 공고와 제출 조건', 'bids', Icons.assignment_outlined),
            ('입찰 폴더', '제출 내역과 보완 상태', 'review', Icons.folder_open_outlined),
          ];
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(studio ? (buyer ? '검토 도구' : '입찰 도구') : '업무 단계', small: true),
        const SizedBox(height: 7),
        for (final (title, description, route, icon) in links)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 3),
            leading: Icon(icon, color: palette.primary),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(description),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => navigate(route),
          ),
      ],
    );
    final queue = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(buyer ? '심사 대기 목록' : '제출 기록', small: true),
        const SizedBox(height: 9),
        Divider(color: palette.outlineVariant, height: 1),
        if (review.isEmpty)
          _Empty(
            message: buyer ? '현재 심사 중인 발주가 없습니다.' : '현재 제출 기록이 없습니다.',
            label: buyer ? '입찰 관리 열기' : '입찰공고 보기',
            onPressed: () => navigate('bids'),
          )
        else
          for (final row in review.take(5))
            _TenderRow(row: row, navigate: navigate, proposal: !buyer),
      ],
    );
    final feature = _Surface(
      filled: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (next != null) ...[
            Text(
              _status(next),
              style: theme.textTheme.labelLarge?.copyWith(
                color: palette.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            _text(next?['title']) ??
                (buyer ? '첫 발주를 만들어 보세요' : '참여할 입찰을 찾아보세요'),
            style: theme.textTheme.titleLarge?.copyWith(
              color: palette.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (submitted is num || criteria.isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(
              [
                if (submitted is num) '접수 제안서 ${submitted.toInt()}건',
                if (criteria.isNotEmpty) '평가 기준 ${criteria.length}개',
              ].join(' · '),
              style: theme.textTheme.labelLarge?.copyWith(
                color: palette.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final criterion in criteria.take(3))
              if (_text(criterion['label']) case final label?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(color: palette.onPrimaryContainer),
                        ),
                      ),
                      if (criterion['weight'] case final num weight)
                        Text(
                          '${weight.toInt()}점',
                          style: TextStyle(color: palette.onPrimaryContainer),
                        ),
                    ],
                  ),
                ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => navigate(nextRoute),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            iconAlignment: IconAlignment.end,
            label: Text(nextLabel),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(
          studio
              ? (buyer ? '심사 스튜디오' : '제안 작업실')
              : (buyer ? '제안서 검토' : '제안 준비'),
        ),
        const SizedBox(height: 17),
        if (studio)
          LayoutBuilder(
            builder: (context, box) {
              final controls = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  feature,
                  const SizedBox(height: 15),
                  _Surface(child: actions),
                ],
              );
              if (box.maxWidth < 750) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [queue, const SizedBox(height: 19), controls],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 11, child: queue),
                  const SizedBox(width: 20),
                  Expanded(flex: 8, child: controls),
                ],
              );
            },
          )
        else ...[
          feature,
          const SizedBox(height: 19),
          actions,
          const SizedBox(height: 18),
          queue,
        ],
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {this.small = false});
  final String text;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Semantics(
      header: true,
      child: Text(
        text,
        style: (small ? theme.titleLarge : theme.headlineMedium)?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Surface extends StatelessWidget {
  const _Surface({required this.child, this.filled = false});
  final Widget child;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: filled ? palette.primaryContainer : palette.surface,
        border: filled ? null : Border.all(color: palette.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(padding: const EdgeInsets.all(15), child: child),
    );
  }
}

class _PartnerRow extends StatelessWidget {
  const _PartnerRow({
    required this.row,
    required this.navigate,
    this.columns = false,
  });
  final Map row;
  final ValueChanged<String> navigate;
  final bool columns;
  @override
  Widget build(BuildContext context) {
    final verification = row['specialtyVerification'] as Map? ?? {};
    final field = _text(verification['leader']);
    final verified = verification['status'] == 'verified' && field != null;
    final share = _rows(
      verification['rows'],
    ).where((v) => v['name'] == field).firstOrNull?['share'];
    final category = _text(row['category']);
    final details = [
      ?category,
      ?_text(row['region']),
      if (verified) '$field 검증${share is num ? ' · $share%' : ''}',
    ];
    final name = _text(row['name']) ?? '운영기업';
    void open() =>
        navigate(category == null ? 'directory' : 'directory:$category');
    return Column(
      children: [
        if (columns)
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: open,
              child: _PartnerColumns(
                name: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                category: Text(category ?? '미공개'),
                region: Text(_text(row['region']) ?? '미공개'),
                verification: Text(
                  verified
                      ? '$field${share is num ? ' · $share%' : ''}'
                      : '미확인',
                ),
              ),
            ),
          )
        else
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 3),
            leading: Icon(
              verified ? Icons.verified_outlined : Icons.business_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: details.isEmpty ? null : Text(details.join(' · ')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: open,
          ),
        Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
      ],
    );
  }
}

class _PartnerColumns extends StatelessWidget {
  const _PartnerColumns({
    required this.name,
    required this.category,
    required this.region,
    required this.verification,
    this.header = false,
  });

  final Widget name, category, region, verification;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: header ? 8 : 13),
      child: DefaultTextStyle(
        style: header
            ? theme.textTheme.labelMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              )
            : theme.textTheme.bodyMedium!,
        child: Row(
          children: [
            Expanded(flex: 7, child: name),
            const SizedBox(width: 9),
            Expanded(flex: 4, child: category),
            const SizedBox(width: 9),
            Expanded(flex: 3, child: region),
            const SizedBox(width: 9),
            Expanded(flex: 6, child: verification),
            if (header)
              const SizedBox(width: 19)
            else
              const Icon(Icons.chevron_right_rounded, size: 19),
          ],
        ),
      ),
    );
  }
}

class _TenderRow extends StatelessWidget {
  const _TenderRow({
    required this.row,
    required this.navigate,
    this.proposal = false,
  });
  final Map row;
  final ValueChanged<String> navigate;
  final bool proposal;

  @override
  Widget build(BuildContext context) {
    final id = _text(row[proposal ? 'rfpId' : 'id']);
    final submissions = row['submittedCount'];
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 3),
          leading: Icon(
            Icons.description_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            _text(row['title']) ?? '제안 요청',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            [
              _status(row),
              if (!proposal && submissions is num)
                '제안서 ${submissions.toInt()}건',
            ].join(' · '),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => navigate(
            id == null ? (proposal ? 'review' : 'bids') : 'bidOpen:$id',
          ),
        ),
        Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.message,
    required this.label,
    required this.onPressed,
  });
  final String message, label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        TextButton(onPressed: onPressed, child: Text(label)),
      ],
    ),
  );
}
