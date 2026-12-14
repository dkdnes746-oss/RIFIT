import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import 'app.dart';
import 'workspace_controller.dart';

class BidsView extends StatefulWidget {
  const BidsView({super.key, required this.model});
  final WorkspaceController model;

  @override
  State<BidsView> createState() => _BidsViewState();
}

class _BidsViewState extends State<BidsView> {
  WorkspaceController get model => widget.model;
  late final TextEditingController search = TextEditingController(
    text: model.filter,
  );

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void _clearFilters() {
    search.clear();
    model.findBids();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final theme = Theme.of(context);
      final results = model.visibleBids;
      final alerts = model.bids
          .where(
            (bid) =>
                model.workspace.alertKinds.contains(bid.kind) &&
                (bid.kind == BidKind.public ||
                    model.organization?.hasPremiumAlerts == true) &&
                (bid.daysRemaining <= 7 || bid.changeNotice != null),
          )
          .take(3);
      return PageSurface(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final heading = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      model.savedOnly ? '저장한 공고' : '입찰 공고',
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '공공·민간 공고를 찾고 제출 준비를 시작하세요.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              );
              final field = TextField(
                controller: search,
                onChanged: model.search,
                maxLength: 80,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  labelText: '통합 검색',
                  hintText: '공고명, 기관, 업무 분야',
                  prefixIcon: Icon(Icons.search_rounded),
                  counterText: '',
                ),
              );
              if (constraints.maxWidth < 710) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [heading, const SizedBox(height: 16), field],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 20),
                  SizedBox(width: 320, child: field),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final entry in [null, ...BidKind.values])
                ChoiceChip(
                  label: Text(entry?.label ?? '전체'),
                  selected: model.kind == entry,
                  onSelected: (_) => model.setKind(entry),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
              FilterChip(
                label: const Text('저장 공고만'),
                selected: model.savedOnly,
                onSelected: (_) => model.toggleSavedFilter(),
              ),
              if (model.savedOnly ||
                  model.kind != null ||
                  model.filter.isNotEmpty)
                TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('필터 초기화'),
                ),
            ],
          ),
          const SizedBox(height: 9),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              '표시 ${results.length}건 · 마감순',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 11),
          SplitPane(
            main: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (model.loadingBids)
                  const LinearProgressIndicator(semanticsLabel: '입찰 목록 불러오는 중')
                else if (model.bidError != null) ...[
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(model.bidError!),
                        TextButton(
                          onPressed: model.refreshBids,
                          child: const Text('다시 불러오기'),
                        ),
                      ],
                    ),
                  ),
                ] else if (results.isEmpty)
                  Panel(
                    child: Text(
                      model.savedOnly
                          ? '현재 조건과 일치하는 저장 공고가 없습니다.'
                          : '현재 조건과 일치하는 입찰 공고가 없습니다.',
                    ),
                  )
                else
                  for (final bid in results.take(25)) ...[
                    _BidRow(model: model, bid: bid),
                    const SizedBox(height: 10),
                  ],
                if (results.length > 25)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text('앞의 25건을 표시합니다. 검색이나 공고 유형으로 범위를 줄이세요.'),
                  ),
              ],
            ),
            side: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('내 입찰 업무', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 9),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.bookmark_outline),
                        title: const Text('저장한 공고'),
                        trailing: Text(model.workspace.saved.length.toString()),
                        selected: model.savedOnly,
                        onTap: model.toggleSavedFilter,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.folder_outlined),
                        title: const Text('RFP 보관함'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.go('/archive'),
                      ),
                      if (model.organization?.role == CompanyRole.buyer)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(Icons.domain_outlined),
                          title: const Text('업체 비교·RFP 등록'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.go('/compare'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 13),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('공고 알림', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 5),
                      for (final kind in BidKind.values)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            kind == BidKind.public ? '공공기관 공고' : '민간 공개입찰',
                          ),
                          subtitle: Text(kind == BidKind.public ? '무료' : '유료'),
                          value:
                              model.workspace.alertKinds.contains(kind) &&
                              (kind == BidKind.public ||
                                  model.organization?.hasPremiumAlerts == true),
                          onChanged:
                              model.busy ||
                                  model.organization?.role !=
                                      CompanyRole.vendor ||
                                  (kind == BidKind.private &&
                                      model.organization?.hasPremiumAlerts !=
                                          true)
                              ? null
                              : (value) => model.setAlert(kind, value),
                        ),
                      for (final bid in alerts) ...[
                        const Divider(height: 1),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(
                            Icons.notifications_none_outlined,
                            size: 19,
                          ),
                          title: Text(bid.title),
                          subtitle: Text(bid.changeNotice ?? bid.deadlineLabel),
                        ),
                      ],
                      TextButton(
                        onPressed: () => context.go('/plans'),
                        child: const Text('이용 범위 보기'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _BidRow extends StatelessWidget {
  const _BidRow({required this.model, required this.bid});
  final WorkspaceController model;
  final Bid bid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final saved = model.workspace.saved.contains(bid.id);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 9,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusLabel(bid.kind.label, accent: bid.kind == BidKind.private),
            if (bid.changeNotice != null)
              StatusLabel(bid.changeNotice!, accent: true),
          ],
        ),
        const SizedBox(height: 9),
        Text(bid.title, style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          [bid.agency, bid.field].join(' · '),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    final url = bid.sourceUrl;
    final actions = Wrap(
      spacing: 4,
      runSpacing: 3,
      children: [
        if (url != null && url.scheme == 'https' && url.host.isNotEmpty)
          TextButton(
            onPressed: () async {
              if (!await launchUrl(url, webOnlyWindowName: '_blank') &&
                  context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('공고 원문을 열 수 없습니다.')),
                );
              }
            },
            child: const Text('원문'),
          ),
        OutlinedButton.icon(
          onPressed: model.busy
              ? null
              : () {
                  if (model.organization == null) {
                    context.go('/workspace');
                  } else {
                    model.save(bid);
                  }
                },
          icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border, size: 18),
          label: Text(saved ? '저장됨' : '저장'),
        ),
        if (model.organization?.role == CompanyRole.vendor ||
            model.organization == null)
          TextButton(
            onPressed: model.busy
                ? null
                : () async {
                    if (model.organization == null) {
                      context.go('/workspace');
                      return;
                    }
                    if (await model.openArchive(bid) && context.mounted) {
                      context.go('/archive/${Uri.encodeComponent(bid.id)}');
                    }
                  },
            child: const Text('RFP 준비'),
          ),
      ],
    );
    final korea = bid.deadline.toUtc().add(const Duration(hours: 9));
    final date = [
      korea.year,
      korea.month,
      korea.day,
    ].map((part) => part.toString().padLeft(2, '0')).join('.');
    final dateLabel = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.schedule_rounded,
          size: 17,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            [bid.deadlineLabel, date].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ],
    );
    return Panel(
      child: LayoutBuilder(
        builder: (context, size) {
          final side = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [dateLabel, const SizedBox(height: 7), actions],
          );
          if (size.maxWidth < 550) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                details,
                const SizedBox(height: 11),
                const Divider(height: 1),
                const SizedBox(height: 10),
                side,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: details),
              const SizedBox(width: 18),
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                ),
                child: SizedBox(
                  width: 248,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 17),
                    child: side,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
