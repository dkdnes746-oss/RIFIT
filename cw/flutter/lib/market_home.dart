import 'package:flutter/material.dart';

import 'workspace.dart';

const _status = {
  'draft': '작성 중',
  'open': '접수 중',
  'review': '심사 중',
  'closed': '종료',
  'submitted': '제출 완료',
  'revision_requested': '보완 요청',
  'withdrawn': '철회',
};

List<Map<String, dynamic>> _rows(Object? value) =>
    value is List ? value.whereType<Map<String, dynamic>>().toList() : const [];

String? _field(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! String || value.trim().isEmpty) return null;
  return value;
}

String? _rfpStatus(Map<String, dynamic> row) =>
    _field(row, 'effectiveStatus') ?? _field(row, 'status');

String? _deadline(Map<String, dynamic> row) {
  final due = DateTime.tryParse(_field(row, 'due') ?? '');
  if (due == null) return null;
  final kst = due.toUtc().add(const Duration(hours: 9));
  return '${kst.month}월 ${kst.day}일 마감';
}

class MarketHome extends StatelessWidget {
  const MarketHome({
    super.key,
    required this.workspace,
    required this.navigate,
  });

  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final rfps = _rows(workspace.data['rfps']);
    final submissions = {
      for (final item in _rows(workspace.data['bidFolder']))
        ?_field(item, 'rfpId'): item,
    };
    final openCount = rfps.where((rfp) => _rfpStatus(rfp) == 'open').length;
    final reviewCount = rfps.where((rfp) => _rfpStatus(rfp) == 'review').length;
    final withProposal = submissions.values
        .where((item) => _field(item, 'status') == 'submitted')
        .length;
    final reviewPending = buyer && reviewCount > 0;
    final visible = rfps
        .where(
          (entry) =>
              buyer ||
              _rfpStatus(entry) == 'open' ||
              submissions.containsKey(entry['id']),
        )
        .take(5);
    final action = reviewPending
        ? (
            title: '제안서를 검토하세요',
            description: '배점 기준에 따라 제안서를 비교하세요.',
            label: '제안서 심사 열기',
            destination: 'review',
          )
        : buyer
        ? (
            title: '제안 요청을 준비하세요',
            description: '입찰 기준을 정하고 운영기업의 제안서를 받으세요.',
            label: '발주 관리 열기',
            destination: 'bids',
          )
        : (
            title: '참여할 입찰을 찾으세요',
            description: '공개 공고와 초대받은 입찰을 확인하세요.',
            label: '입찰공고 보기',
            destination: 'bids',
          );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final panel = dark ? colors.surfaceContainerHigh : colors.onSurface;
    final panelText = dark ? colors.onSurface : colors.surface;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 850;
        final nextAction = DecoratedBox(
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: EdgeInsets.all(wide ? 30 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    action.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: panelText,
                      fontWeight: FontWeight.w700,
                      height: 1.28,
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  action.description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: panelText.withValues(alpha: .9),
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 21),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: () => navigate(action.destination),
                      label: Text(action.label),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      iconAlignment: IconAlignment.end,
                    ),
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: panelText),
                      onPressed: () => navigate(buyer ? 'directory' : 'review'),
                      child: Text(buyer ? '운영기업 찾기' : '입찰 폴더'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Divider(height: 1, color: panelText.withValues(alpha: .28)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 20,
                  runSpacing: 8,
                  children: [
                    _WorkCount(
                      label: buyer ? '접수 중 발주' : '접수 중 공고',
                      count: openCount,
                      color: panelText,
                    ),
                    _WorkCount(
                      label: buyer ? '심사 중 발주' : '제출한 제안',
                      count: buyer ? reviewCount : withProposal,
                      color: panelText,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        final recent = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      buyer ? '최근 발주' : '확인할 입찰',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => navigate('bids'),
                  child: Text(buyer ? '전체 발주' : '전체 공고'),
                ),
              ],
            ),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 12),
                child: Text(
                  buyer
                      ? '아직 발주가 없습니다. 발주 관리에서 제안요청서를 작성할 수 있습니다.'
                      : '현재 열람할 입찰이 없습니다. 제출한 제안서는 입찰 폴더에서 확인할 수 있습니다.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.6,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              Divider(height: 1, color: colors.outlineVariant),
              for (final item in visible)
                _TenderLine(
                  tender: item,
                  submission: buyer ? null : submissions[item['id']],
                  buyer: buyer,
                  open: () {
                    final id = _field(item, 'id');
                    navigate(id == null ? 'bids' : 'bidOpen:$id');
                  },
                ),
            ],
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                '업무 홈',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: nextAction),
                  const SizedBox(width: 32),
                  Expanded(flex: 11, child: recent),
                ],
              )
            else ...[
              nextAction,
              const SizedBox(height: 26),
              recent,
            ],
          ],
        );
      },
    );
  }
}

class _WorkCount extends StatelessWidget {
  const _WorkCount({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Text.rich(
      TextSpan(
        text: '$label ',
        children: [
          TextSpan(
            text: '$count건',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
      style: style?.copyWith(color: color),
    );
  }
}

class _TenderLine extends StatelessWidget {
  const _TenderLine({
    required this.tender,
    required this.submission,
    required this.buyer,
    required this.open,
  });

  final Map<String, dynamic> tender;
  final Map<String, dynamic>? submission;
  final bool buyer;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final effective = _rfpStatus(tender);
    final proposal = _status[submission?['status']];
    final status = _status[effective];
    final submitted = tender['submittedCount'];
    final meta = [
      if (!buyer) ?_field(tender, 'buyerName'),
      if (effective == 'open') ?_deadline(tender),
      if (buyer && submitted is num) '제안 ${submitted.toInt()}건',
      if (!buyer && proposal != null) '내 제안서 $proposal',
    ];
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _field(tender, 'title') ?? '제안 요청',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.4,
                          ),
                        ),
                        if (status != null || meta.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              if (status != null)
                                Text(
                                  status,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color:
                                        effective == 'open' ||
                                            effective == 'review'
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              for (final detail in meta)
                                Text(
                                  detail,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
      ],
    );
  }
}
