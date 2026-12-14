import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'app.dart';
import 'home_guide.dart';
import 'workspace_controller.dart';

typedef _OpenBids = void Function(String query);

class HomeView extends StatelessWidget {
  const HomeView({super.key, required this.model});
  final WorkspaceController model;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 820;
    void openBids(String query) {
      model.findBids(query.trim());
      context.go('/bids');
    }

    return ListView(
      key: const PageStorageKey('rifit-home'),
      children: [
        _Hero(wide: wide, onBids: () => openBids('')),
        _EvidenceBand(wide: wide),
        _SiteBand(
          color: colors.surface,
          vertical: wide ? 52 : 28,
          child: _Categories(openBids: openBids),
        ),
        _SiteBand(
          color: Color.alphaBlend(colors.primary.withAlpha(13), colors.surface),
          vertical: wide ? 47 : 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionHeading(
                '입찰 공고 검색',
                subtitle: '공고명, 기관명 또는 업무 분야로 검색하세요.',
                centered: true,
              ),
              const SizedBox(height: 18),
              Center(child: _HomeSearch(onSearch: openBids)),
            ],
          ),
        ),
        if (!wide) const _SiteBand(vertical: 23, child: _HeroDemo()),
        _SiteBand(
          color: colors.surface,
          vertical: wide ? 54 : 29,
          child: _RecentBids(model: model, openBids: openBids),
        ),
        _SiteBand(
          vertical: wide ? 60 : 31,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionHeading(
                '리핏 이용 절차',
                subtitle: '회사 유형에 맞는 입찰 흐름을 확인하세요.',
                centered: true,
              ),
              const SizedBox(height: 21),
              const HomeWorkflow(),
            ],
          ),
        ),
        _SiteBand(
          color: colors.surface,
          vertical: wide ? 57 : 33,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionHeading('자주 묻는 질문', centered: true),
              const SizedBox(height: 26),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: const HomeQuestions(),
                ),
              ),
            ],
          ),
        ),
        _SiteBand(
          color: Color.alphaBlend(colors.primary.withAlpha(17), colors.surface),
          vertical: wide ? 52 : 28,
          child: const _ClosingAction(),
        ),
        _SiteBand(
          color: colors.surface,
          vertical: wide ? 32 : 24,
          child: const _Footer(),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.wide, required this.onBids});
  final bool wide;
  final VoidCallback onBids;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: wide ? 'BPO 운영사를 찾고,\n' : '운영사를 찾고,\n'),
                TextSpan(
                  text: wide ? '입찰을 준비하는 리핏' : '입찰을 준비하세요',
                  style: TextStyle(color: colors.primary),
                ),
              ],
            ),
            style: theme.textTheme.headlineLarge?.copyWith(
              fontSize: wide ? 48 : 33,
              height: wide ? 64 / 48 : 44 / 33,
              letterSpacing: wide ? -1.2 : -.9,
            ),
          ),
        ),
        const SizedBox(height: 23),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Text(
            wide
                ? '업무 분야별 운영사를 비교하고, 공고 탐색부터 RFP 제출까지 이어가세요.'
                : '분야별 운영사를 비교하고\n공고 탐색부터 RFP 제출까지\n한곳에서 관리하세요.',
            style:
                (wide ? theme.textTheme.bodyLarge : theme.textTheme.bodyMedium)
                    ?.copyWith(color: colors.onSurfaceVariant),
          ),
        ),
        SizedBox(height: wide ? 32 : 22),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: Size(wide ? 194 : 48, wide ? 56 : 48),
              ),
              onPressed: onBids,
              child: const Text('입찰 공고 찾기'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: Size(wide ? 154 : 48, wide ? 56 : 48),
              ),
              onPressed: () => context.go('/compare'),
              child: const Text('BPO 업체 비교'),
            ),
          ],
        ),
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.topRight,
          colors: dark
              ? [colors.surface, const Color(0xFF29233E)]
              : [colors.surface, const Color(0xFFF3F0FF)],
        ),
      ),
      child: _SiteBand(
        vertical: wide ? 72 : 31,
        child: wide
            ? Row(
                children: [
                  Expanded(flex: 11, child: heading),
                  const SizedBox(width: 34),
                  const Expanded(flex: 9, child: _HeroDemo()),
                ],
              )
            : heading,
      ),
    );
  }
}

class _HeroDemo extends StatelessWidget {
  const _HeroDemo();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(colors.primary.withAlpha(11), colors.surface),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.fact_check_outlined, size: 21),
                    Text('RFP 준비 현황', style: theme.textTheme.titleMedium),
                    const StatusLabel('예시 자료', accent: true),
                  ],
                ),
                const SizedBox(height: 11),
                Text('물류센터 인력운영 위탁', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text('필수 서류 8건 중 6건 확인', style: theme.textTheme.bodySmall),
                const SizedBox(height: 11),
                const LinearProgressIndicator(
                  value: .75,
                  minHeight: 7,
                  semanticsLabel: '예시의 필수 서류 8건 중 6건 확인 완료',
                ),
                const SizedBox(height: 10),
                const _ExampleLine('현장 운영 계획서', '확인 완료', completed: true),
                const Divider(height: 1),
                const _ExampleLine('유사 사업 실적증명서', '미제출'),
              ],
            ),
          ),
          const SizedBox(height: 9),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
            child: Row(
              children: [
                Icon(Icons.bar_chart_rounded, size: 22, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '업체 비교 · 3개년 재무와 업무 전문성',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExampleLine extends StatelessWidget {
  const _ExampleLine(this.name, this.status, {this.completed = false});
  final String name;
  final String status;
  final bool completed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        const Icon(Icons.description_outlined, size: 17),
        const SizedBox(width: 8),
        Expanded(
          child: Text(name, style: Theme.of(context).textTheme.bodySmall),
        ),
        const SizedBox(width: 6),
        StatusLabel(status, accent: completed),
      ],
    ),
  );
}

class _EvidenceBand extends StatelessWidget {
  const _EvidenceBand({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const items = [
      (
        label: '공고 원문과 마감일',
        path: '/bids',
        icon: Icons.event_available_outlined,
      ),
      (
        label: '출처 있는 업체 정보',
        path: '/guide?topic=standards',
        icon: Icons.verified_outlined,
      ),
      (label: '회사 단위의 제출 기록', path: '/archive', icon: Icons.folder_outlined),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.symmetric(
          horizontal: BorderSide(color: colors.outlineVariant),
        ),
      ),
      child: _SiteBand(
        vertical: wide ? 14 : 8,
        child: Wrap(
          spacing: wide ? 42 : 10,
          runSpacing: 2,
          alignment: wide ? WrapAlignment.center : WrapAlignment.start,
          children: [
            for (final item in items)
              TextButton.icon(
                onPressed: () => context.go(item.path),
                icon: Icon(item.icon, size: 18),
                label: Text(item.label),
              ),
          ],
        ),
      ),
    );
  }
}

class _Categories extends StatelessWidget {
  const _Categories({required this.openBids});
  final _OpenBids openBids;
  static const fields = [
    (title: '물류 인력 운영', icon: Icons.inventory_2_outlined),
    (title: '고객 상담', icon: Icons.support_agent_rounded),
    (title: '현장 인력 운영', icon: Icons.groups_outlined),
    (title: '급여·인사 운영', icon: Icons.badge_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeading(
          '업무 분야별 입찰',
          subtitle: '업무 분야를 선택하면 관련 공고가 표시됩니다.',
        ),
        const SizedBox(height: 19),
        LayoutBuilder(
          builder: (context, size) {
            final columns = size.maxWidth >= 675 ? 4 : 2;
            final width = (size.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 11,
              children: [
                for (final field in fields)
                  SizedBox(
                    width: width,
                    child: Material(
                      color: colors.surface,
                      shape: RoundedRectangleBorder(
                        side: BorderSide(color: colors.outlineVariant),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => openBids(field.title),
                        child: Padding(
                          padding: EdgeInsets.all(columns == 4 ? 18 : 13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                field.icon,
                                color: colors.primary,
                                size: columns == 4 ? 28 : 23,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                field.title,
                                style: columns == 4
                                    ? theme.textTheme.titleMedium
                                    : theme.textTheme.labelLarge,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _RecentBids extends StatelessWidget {
  const _RecentBids({required this.model, required this.openBids});
  final WorkspaceController model;
  final _OpenBids openBids;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SectionHeading(
        '마감이 가까운 입찰',
        subtitle: model.isDemo
            ? '예시 공고에서 저장과 서류 준비 흐름을 체험해 보세요.'
            : '현재 열려 있는 공고를 마감일이 가까운 순서로 표시합니다.',
      ),
      const SizedBox(height: 20),
      ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          if (model.loadingBids) {
            return const LinearProgressIndicator(semanticsLabel: '공고 불러오는 중');
          }
          if (model.bids.isEmpty) {
            return Text(model.bidError ?? '현재 표시할 공고가 없습니다.');
          }
          final cards = [
            for (final bid in model.bids.take(3))
              _RecentBid(bid: bid, open: () => openBids(bid.title)),
          ];
          return LayoutBuilder(
            builder: (context, size) {
              if (size.maxWidth < 745) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < cards.length; index += 1) ...[
                      if (index > 0) const SizedBox(height: 9),
                      cards[index],
                    ],
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < cards.length; index += 1) ...[
                      if (index > 0) const SizedBox(width: 14),
                      Expanded(child: cards[index]),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () => openBids(''),
          label: const Text('전체 공고 보기'),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        ),
      ),
    ],
  );
}

class _RecentBid extends StatelessWidget {
  const _RecentBid({required this.bid, required this.open});
  final Bid bid;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 7,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusLabel(bid.kind.label),
                  Text(
                    bid.deadlineLabel,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 11),
              Text(bid.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(
                '${bid.agency} · ${bid.field}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeSearch extends StatefulWidget {
  const _HomeSearch({required this.onSearch});
  final _OpenBids onSearch;

  @override
  State<_HomeSearch> createState() => _HomeSearchState();
}

class _HomeSearchState extends State<_HomeSearch> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 748),
    child: TextField(
      controller: controller,
      maxLength: 80,
      textInputAction: TextInputAction.search,
      onSubmitted: widget.onSearch,
      decoration: InputDecoration(
        labelText: '통합 검색',
        hintText: '공고명, 기관, 업무 분야',
        prefixIcon: const Icon(Icons.search_rounded),
        counterText: '',
        suffixIcon: IconButton(
          tooltip: '공고 검색',
          onPressed: () => widget.onSearch(controller.text),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.title, {this.subtitle, this.centered = false});
  final String title;
  final String? subtitle;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mobile = MediaQuery.sizeOf(context).width < 500;
    final align = centered ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: align,
            style: mobile
                ? theme.textTheme.titleLarge
                : theme.textTheme.headlineMedium,
          ),
        ),
        if (subtitle case final description?) ...[
          const SizedBox(height: 5),
          Text(
            description,
            textAlign: align,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _SiteBand extends StatelessWidget {
  const _SiteBand({required this.child, required this.vertical, this.color});
  final Widget child;
  final double vertical;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final section = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: rifitContentWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width < 500 ? 16 : 24,
            vertical: vertical,
          ),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
    return color == null ? section : ColoredBox(color: color!, child: section);
  }
}

class _ClosingAction extends StatelessWidget {
  const _ClosingAction();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _SectionHeading(
        '회사 공간에서 입찰 업무를 시작하세요',
        subtitle: '공고를 저장하고 제출 기록을 팀과 공유할 수 있습니다.',
        centered: true,
      ),
      const SizedBox(height: 20),
      Center(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: () => context.go('/workspace'),
              child: const Text('회사 공간 열기'),
            ),
            OutlinedButton(
              onPressed: () => context.go('/plans'),
              child: const Text('이용 요금'),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 20,
    runSpacing: 7,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text('RIFIT', style: Theme.of(context).textTheme.titleLarge),
      TextButton(
        onPressed: () => context.go('/guide'),
        child: const Text('이용 방법'),
      ),
      TextButton(
        onPressed: () => context.go('/guide?topic=standards'),
        child: const Text('업체 정보 기준'),
      ),
      TextButton(
        onPressed: () => context.go('/guide?topic=support'),
        child: const Text('문의하기'),
      ),
    ],
  );
}
