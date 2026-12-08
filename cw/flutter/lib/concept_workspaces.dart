import 'package:flutter/material.dart';

import 'workspace.dart';

List<Map> _rows(Object? value) =>
    value is List ? value.whereType<Map>().toList() : const [];

String _status(Map rfp) => switch (rfp['effectiveStatus'] ?? rfp['status']) {
  'draft' => '작성 중',
  'open' => '접수 중',
  'review' => '심사 중',
  'closed' => '종료',
  _ => '등록됨',
};

class PartnerHome extends StatelessWidget {
  const PartnerHome({
    required this.workspace,
    required this.navigate,
    super.key,
  });

  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final directory = workspace.data['directory'] as Map? ?? {};
    final companies = _rows(directory['operators']);
    final verified = companies
        .where(
          (row) =>
              (row['specialtyVerification'] as Map?)?['status'] == 'verified',
        )
        .take(3);
    final rfps = _rows(
      workspace.data['rfps'],
    ).where((row) => _status(row) == '접수 중').take(3);
    final links = buyer
        ? [
            ('고객센터', Icons.headset_mic_outlined),
            ('채용대행', Icons.person_search_outlined),
            ('급여·인사관리', Icons.description_outlined),
            ('물류센터', Icons.inventory_2_outlined),
          ]
        : const <(String, IconData)>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(buyer ? '운영기업 찾기' : '입찰 기회 찾기'),
        const SizedBox(height: 10),
        Text(
          buyer
              ? '필요한 업무 분야에서 운영기업을 찾고 검증 내역을 비교하세요.'
              : '공고를 확인하고, 관심 있는 발주에 참여해 보세요.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: palette.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () => navigate(buyer ? 'bidNew' : 'bids'),
              icon: Icon(buyer ? Icons.add_rounded : Icons.search_rounded),
              label: Text(buyer ? '제안 요청 시작' : '입찰공고 보기'),
            ),
            OutlinedButton(
              onPressed: () => navigate('directory'),
              child: Text(buyer ? '전체 운영기업' : '우리 회사 홍보'),
            ),
          ],
        ),
        if (buyer) ...[
          const SizedBox(height: 27),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              for (final (label, icon) in links)
                ActionChip(
                  avatar: Icon(icon, size: 17, color: palette.primary),
                  label: Text(label),
                  onPressed: () => navigate('directory:$label'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 30),
        Text(
          buyer ? '검증된 주력분야' : '접수 중인 공고',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        const Divider(),
        if (buyer && verified.isEmpty)
          _Empty(
            message: '업체별 검증 상태와 운영 사례를 확인할 수 있습니다.',
            label: '운영기업 목록 보기',
            onPressed: () => navigate('directory'),
          ),
        if (!buyer && rfps.isEmpty)
          _Empty(
            message: '현재 접수 중인 공고가 없습니다.',
            label: '입찰공고 보기',
            onPressed: () => navigate('bids'),
          ),
        if (buyer)
          for (final row in verified) _PartnerRow(row: row, navigate: navigate),
        if (!buyer)
          for (final row in rfps) _TenderRow(row: row, navigate: navigate),
      ],
    );
  }
}

class FlowHome extends StatelessWidget {
  const FlowHome({required this.workspace, required this.navigate, super.key});

  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final rfps = _rows(workspace.data['rfps']);
    final review = buyer
        ? rfps.where((row) => _status(row) == '심사 중').toList()
        : const <Map>[];
    final open = rfps.where((row) => _status(row) == '접수 중').toList();
    final next = review.firstOrNull ?? open.firstOrNull;
    final action = next == null
        ? (buyer ? 'bidNew' : 'bids')
        : 'bidOpen:${next['id']}';
    final label = next == null
        ? (buyer ? '제안 요청 시작' : '입찰공고 보기')
        : (buyer ? '발주 상세 보기' : '공고 확인하기');
    final actions = buyer
        ? [
            ('제안 접수', '진행 중인 발주와 요청 내역을 확인하세요.', 'bids', Icons.inbox_outlined),
            (
              'AI·최종 심사',
              '평가 점수와 제안서 근거를 확인하세요.',
              'review',
              Icons.fact_check_outlined,
            ),
          ]
        : [
            (
              '입찰공고',
              '참여할 공고와 제출 조건을 확인하세요.',
              'bids',
              Icons.assignment_outlined,
            ),
            (
              '입찰 폴더',
              '우리 회사의 제출 내역과 보완 상태를 확인하세요.',
              'review',
              Icons.folder_open_outlined,
            ),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(buyer ? '제안서 검토' : '제안 준비'),
        const SizedBox(height: 18),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [Color(0xffe2f4ed), Color(0xfff0f5f8)],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (next != null) ...[
                  Text(
                    _status(next),
                    style: TextStyle(
                      color: palette.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  next?['title']?.toString() ??
                      (buyer ? '첫 발주를 만들어 보세요' : '참여할 입찰을 찾아보세요'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 17),
                FilledButton.icon(
                  onPressed: () => navigate(action),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  iconAlignment: IconAlignment.end,
                  label: Text(label),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        for (final (title, description, route, icon) in actions) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(icon, color: palette.primary),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              description,
              style: TextStyle(color: palette.onSurfaceVariant),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => navigate(route),
          ),
          const Divider(),
        ],
        if (review.length > 1) ...[
          const SizedBox(height: 26),
          Text(
            '진행 중인 심사',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          for (final row in review.skip(1).take(4))
            _TenderRow(row: row, navigate: navigate),
        ],
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class _PartnerRow extends StatelessWidget {
  const _PartnerRow({required this.row, required this.navigate});
  final Map row;
  final ValueChanged<String> navigate;
  @override
  Widget build(BuildContext context) {
    final verification = row['specialtyVerification'] as Map? ?? {};
    final field = verification['leader'];
    final share = _rows(
      verification['rows'],
    ).where((v) => v['name'] == field).firstOrNull?['share'];
    final category = row['category']?.toString() ?? '';
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.verified_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(row['name']?.toString() ?? ''),
          subtitle: Text(
            '$field · ${verification['year']}년 검증${share == null ? '' : ' · $share%'}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () =>
              navigate(category.isEmpty ? 'directory' : 'directory:$category'),
        ),
        const Divider(),
      ],
    );
  }
}

class _TenderRow extends StatelessWidget {
  const _TenderRow({required this.row, required this.navigate});
  final Map row;
  final ValueChanged<String> navigate;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          Icons.description_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text(row['title']?.toString() ?? ''),
        subtitle: Text(_status(row)),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => navigate('bidOpen:${row['id']}'),
      ),
      const Divider(),
    ],
  );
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
