import 'package:flutter/material.dart';

import 'board_style.dart';
import 'workspace.dart';

typedef _Record = Map<String, dynamic>;

List<_Record> _rows(Object? value) =>
    value is List ? value.whereType<_Record>().toList() : const [];

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

DateTime? _due(_Record row) => DateTime.tryParse(_text(row['due']) ?? '');

DateTime _kstDay(DateTime date) {
  final local = date.toUtc().add(const Duration(hours: 9));
  return DateTime.utc(local.year, local.month, local.day);
}

String _date(DateTime date) => '${date.month}월 ${date.day}일';

String _deadline(_Record row) {
  final due = _due(row);
  if (due == null) return '마감일 미정';
  final delta = _kstDay(due).difference(_kstDay(DateTime.now())).inDays;
  return delta < 0
      ? '접수 마감'
      : delta == 0
      ? '오늘 마감'
      : '${_date(_kstDay(due))} 마감';
}

String? _stage(_Record row) =>
    _text(row['effectiveStatus']) ?? _text(row['status']);

const _status = {
  'draft': '작성 중',
  'open': '접수 중',
  'expired': '접수 마감',
  'review': '심사 중',
  'closed': '선정 종료',
  'submitted': '제출 완료',
  'revision_requested': '보완 요청',
  'withdrawn': '철회',
};

class WorkHome extends StatelessWidget {
  const WorkHome({
    required this.workspace,
    required this.navigate,
    this.board = false,
    super.key,
  });

  final Workspace workspace;
  final ValueChanged<String> navigate;
  final bool board;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final rfps = _rows(workspace.data['rfps']);
    final folder = _rows(workspace.data['bidFolder']);
    final open = rfps.where((row) => _stage(row) == 'open').toList()
      ..sort(
        (a, b) => (_due(a)?.millisecondsSinceEpoch ?? 8640000000000000)
            .compareTo(_due(b)?.millisecondsSinceEpoch ?? 8640000000000000),
      );
    final review = rfps.where((row) => _stage(row) == 'review').toList();
    final next =
        (buyer ? review.firstOrNull : null) ??
        open.firstOrNull ??
        (buyer
            ? rfps.where((row) => _stage(row) == 'draft').firstOrNull
            : null);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final newLabel = buyer ? '제안 요청 작성' : '입찰공고 보기';
    final directoryLabel = buyer ? '운영기업 홍보관' : '우리 회사 홍보 관리';
    final newRoute = buyer ? 'bidNew' : 'bids';
    final actions = Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: () => navigate(newRoute),
          label: Text(newLabel),
          icon: Icon(
            buyer ? Icons.add_rounded : Icons.search_rounded,
            size: 19,
          ),
        ),
        OutlinedButton(
          onPressed: () => navigate('directory'),
          child: Text(directoryLabel),
        ),
      ],
    );
    final summary = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              board
                  ? '나의 업무 보드'
                  : buyer
                  ? '발주 업무 홈'
                  : '입찰 업무 홈',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: board ? 32 : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _date(_kstDay(DateTime.now())),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
    if (board) {
      final directory = workspace.data['directory'] as Map? ?? {};
      final savedOrAlerts = buyer
          ? _rows(
              directory['favorites'],
            ).where((row) => _text(row['name']) != null).toList()
          : _rows(workspace.data['bidAlerts']);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoardStyle.panel(BoardStyle.lavender),
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [summary, const SizedBox(height: 15), actions],
              ),
            ),
          ),
          const SizedBox(height: 25),
          LayoutBuilder(
            builder: (context, box) {
              final inbound = _lane(
                context,
                title: buyer ? '접수 중인 발주' : '참여할 입찰',
                entries: open,
                headingColor: BoardStyle.yellow,
                destination: 'bids',
                empty: buyer ? '현재 제안을 받고 있는 발주가 없습니다.' : '현재 접수 중인 공고가 없습니다.',
              );
              final followup = _lane(
                context,
                title: buyer ? '심사 중인 발주' : '우리 회사 제출본',
                entries: buyer ? review : folder,
                headingColor: BoardStyle.lavender,
                destination: 'review',
                empty: buyer ? '현재 심사 중인 발주가 없습니다.' : '아직 제출 내역이 없습니다.',
                proposals: !buyer,
              );
              final shortcuts = _lane(
                context,
                title: buyer ? '저장한 운영기업' : '입찰 알림',
                entries: savedOrAlerts,
                headingColor: BoardStyle.mint,
                destination: buyer ? 'directory' : 'bids',
                destinationLabel: buyer ? '홍보관 열기' : '입찰공고 열기',
                empty: buyer
                    ? '홍보관에서 관심 있는 운영기업을 저장해 보세요.'
                    : '현재 수신한 입찰 알림이 없습니다.',
                rowBuilder: (row) => _savedOrAlert(context, row, buyer),
                more: buyer && _text(directory['favoriteNextCursor']) != null,
              );
              if (box.maxWidth < 840) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    inbound,
                    const SizedBox(height: 16),
                    followup,
                    const SizedBox(height: 16),
                    shortcuts,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: inbound),
                  const SizedBox(width: 17),
                  Expanded(child: followup),
                  const SizedBox(width: 17),
                  Expanded(child: shortcuts),
                ],
              );
            },
          ),
        ],
      );
    }
    final latest = (buyer ? rfps : open).take(4).toList();
    final nextRoute = next == null ? newRoute : _path(next);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        summary,
        const SizedBox(height: 19),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(19),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (next != null) ...[
                  Text(
                    _status[_stage(next)] ?? '진행 중',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  _text(next?['title']) ??
                      (buyer ? '첫 제안 요청을 준비하세요' : '참여할 입찰을 찾아보세요'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 11),
                FilledButton.icon(
                  onPressed: () => navigate(nextRoute),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  iconAlignment: IconAlignment.end,
                  label: Text(
                    next == null
                        ? newLabel
                        : buyer && _stage(next) == 'review'
                        ? '제안서 심사 열기'
                        : buyer
                        ? '발주 상세 보기'
                        : '공고 상세 보기',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 17),
        Wrap(
          spacing: 8,
          runSpacing: 5,
          children: [
            ActionChip(
              label: Text('접수 중 ${open.length}건'),
              onPressed: () => navigate('bids'),
            ),
            ActionChip(
              label: Text(
                buyer ? '심사 중 ${review.length}건' : '제출 기록 ${folder.length}건',
              ),
              onPressed: () => navigate('review'),
            ),
            ActionChip(
              label: Text(buyer ? '저장한 운영기업' : '입찰 알림'),
              onPressed: () => navigate(buyer ? 'directory' : 'notifications'),
            ),
          ],
        ),
        const SizedBox(height: 25),
        Semantics(
          header: true,
          child: Text(
            buyer ? '최근 발주' : '입찰 마감 일정',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 9),
        if (latest.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              buyer ? '작성한 발주가 없습니다.' : '현재 접수 중인 공고가 없습니다.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final row in latest) _entry(context, row),
        const SizedBox(height: 14),
        actions,
      ],
    );
  }

  String _path(_Record row, {bool proposals = false}) {
    final id = _text(row[proposals ? 'rfpId' : 'id']);
    return id == null ? (proposals ? 'review' : 'bids') : 'bidOpen:$id';
  }

  Widget _entry(BuildContext context, _Record row, {bool proposals = false}) {
    final colors = Theme.of(context).colorScheme;
    final stage = _stage(row);
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text(
            _text(row['title']) ?? '제안 요청',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            [
              _status[stage] ?? '진행 중',
              if (stage == 'open') _deadline(row),
            ].join(' · '),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: colors.primary),
          onTap: () => navigate(_path(row, proposals: proposals)),
        ),
        Divider(height: 1, color: colors.outlineVariant),
      ],
    );
  }

  Widget _savedOrAlert(BuildContext context, _Record row, bool buyer) {
    final colors = Theme.of(context).colorScheme;
    final id = _text(row[buyer ? 'id' : 'rfpId']);
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text(
            _text(row[buyer ? 'name' : 'title']) ?? '입찰공고',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(buyer ? '제안 요청에 추가' : _deadline(row)),
          trailing: Icon(
            buyer ? Icons.person_add_alt_outlined : Icons.chevron_right_rounded,
            color: colors.primary,
            size: 21,
          ),
          onTap: () => navigate(
            buyer
                ? (id == null ? 'directory' : 'bidNew:$id')
                : (id == null ? 'bids' : 'bidOpen:$id'),
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
      ],
    );
  }

  Widget _lane(
    BuildContext context, {
    required String title,
    required List<_Record> entries,
    required String destination,
    required String empty,
    required Color headingColor,
    bool proposals = false,
    bool more = false,
    String destinationLabel = '목록 열기',
    Widget Function(_Record)? rowBuilder,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoardStyle.panel(colors.surface),
      child: Padding(
        padding: const EdgeInsets.all(BoardStyle.lineWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: headingColor,
                border: const Border(bottom: BoardStyle.line),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${entries.length}${more ? '+' : ''}건',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Text(
                        empty,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    )
                  else
                    for (final row in entries.take(3))
                      rowBuilder?.call(row) ??
                          _entry(context, row, proposals: proposals),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => navigate(destination),
                      label: Text(destinationLabel),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                      iconAlignment: IconAlignment.end,
                    ),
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
