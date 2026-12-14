import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../company_summary/dashboard.dart';
import '../company_summary/data.dart';

import 'components.dart';
import 'data.dart';

class ExperienceView extends StatelessWidget {
  const ExperienceView({
    super.key,
    required this.role,
    this.sector,
    this.contract,
  });

  final Role role;
  final Sector? sector;
  final Contract? contract;

  @override
  Widget build(BuildContext context) => OnboardingScaffold(
    role: role,
    slivers: [
      ColoredBox(
        color: paper,
        child: Frame(
          vertical: 32,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: () => context.go('/'),
                icon: const Icon(Icons.arrow_back, size: 16, color: blue),
                label: const Text('서비스 소개', style: TextStyle(color: blue)),
              ),
              const SizedBox(height: 4),
              Semantics(
                header: true,
                child: Text('서비스 체험', style: heading(38)),
              ),
              const SizedBox(height: 7),
              const Text('로그인 없이 샘플 데이터로 리핏을 체험해 보세요.', style: leadStyle),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: ProductTabs(
                  role: role,
                  onSelect: (item) => context.go(
                    sampleLocation(item, sector: sector, contract: contract),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      if (role == Role.buyer)
        const _BuyerSummary()
      else
        _VendorWorkbench(sector: sector, contract: contract),
      Frame(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 38),
          child: FilledButton(
            onPressed: () => showStartPreview(context, role),
            child: Text('${role.label}으로 시작'),
          ),
        ),
      ),
    ],
  );
}

class _BuyerSummary extends StatelessWidget {
  const _BuyerSummary();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: mist,
    child: Frame(
      vertical: 20,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1144),
          child: const CompanySummaryDashboard(data: companySummarySample),
        ),
      ),
    ),
  );
}

class _VendorWorkbench extends StatefulWidget {
  const _VendorWorkbench({this.sector, this.contract});
  final Sector? sector;
  final Contract? contract;

  @override
  State<_VendorWorkbench> createState() => _VendorWorkbenchState();
}

class _VendorWorkbenchState extends State<_VendorWorkbench> {
  BidSample? _selected;

  @override
  void didUpdateWidget(_VendorWorkbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sector != widget.sector ||
        oldWidget.contract != widget.contract) {
      _selected = null;
    }
  }

  void _showSector(Sector? sector) => context.go(
    sampleLocation(Role.vendor, sector: sector, contract: widget.contract),
  );

  void _showContract(Contract? contract) => context.go(
    sampleLocation(Role.vendor, sector: widget.sector, contract: contract),
  );

  @override
  Widget build(BuildContext context) {
    final matching = bids.where((bid) {
      return (widget.sector == null || bid.sector == widget.sector) &&
          (widget.contract == null || bid.contract == widget.contract);
    }).toList();
    return Frame(
      vertical: 32,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeading(
            '입찰 업무함',
            description: '샘플 공고를 열어 마감일, 제출서류, RFP 준비 상태를 확인하세요.',
          ),
          const SizedBox(height: 15),
          Panel(
            child: Filters(
              sector: widget.sector,
              contract: widget.contract,
              onSector: _showSector,
              onContract: _showContract,
              showIcons: false,
            ),
          ),
          const SizedBox(height: 20),
          if (matching.isEmpty)
            Panel(
              color: mist,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('선택한 조건에 해당하는 샘플 공고가 없습니다.', style: strongStyle),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () => context.go(sampleLocation(Role.vendor)),
                    child: const Text('필터 초기화', style: TextStyle(color: blue)),
                  ),
                ],
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 815;
                final list = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        '샘플 공고 ${matching.length}건',
                        style: strongStyle,
                      ),
                    ),
                    const SizedBox(height: 9),
                    for (final bid in matching) ...[
                      _BidCard(
                        bid: bid,
                        selected: bid == _selected,
                        onPressed: () => setState(() => _selected = bid),
                      ),
                      const SizedBox(height: 8),
                      if (!wide && bid == _selected) ...[
                        _BidDetails(key: ValueKey(bid.title), bid: bid),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ],
                );
                if (!wide) return list;
                final selected = _selected;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: list),
                    const SizedBox(width: 18),
                    Expanded(
                      flex: 7,
                      child: selected == null
                          ? const Panel(
                              color: mist,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FeatureIcon(Icons.description_outlined),
                                  SizedBox(height: 10),
                                  Text(
                                    '공고를 선택해 상세 내용을 확인하세요.',
                                    style: strongStyle,
                                  ),
                                ],
                              ),
                            )
                          : _BidDetails(
                              key: ValueKey(selected.title),
                              bid: selected,
                            ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _BidCard extends StatefulWidget {
  const _BidCard({
    required this.bid,
    required this.selected,
    required this.onPressed,
  });
  final BidSample bid;
  final bool selected;
  final VoidCallback onPressed;

  @override
  State<_BidCard> createState() => _BidCardState();
}

class _BidCardState extends State<_BidCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final lift =
        !MediaQuery.disableAnimationsOf(context) &&
        MediaQuery.sizeOf(context).width >= 760;
    final bid = widget.bid;
    final selected = widget.selected;
    final button = OutlinedButton(
      onPressed: widget.onPressed,
      style:
          OutlinedButton.styleFrom(
            backgroundColor: selected ? selectedFill : paper,
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? const BorderSide(color: navy, width: 2)
                  : BorderSide(
                      color: selected
                          ? blue
                          : states.contains(WidgetState.hovered)
                          ? const Color(0xFF809AB9)
                          : line,
                      width: 2,
                    ),
            ),
            overlayColor: WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.pressed) ||
                      states.contains(WidgetState.focused)
                  ? faintBlue
                  : states.contains(WidgetState.hovered)
                  ? mist
                  : null,
            ),
          ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [Text(bid.title), const SampleLabel()],
                ),
                const SizedBox(height: 5),
                Text(
                  '${bid.sector.label} · ${bid.contract.label}',
                  style: metaStyle,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 20),
        ],
      ),
    );
    return Semantics(
      selected: selected,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: lift && _hovered ? -2.5 : 0),
          duration: lift ? const Duration(milliseconds: 135) : Duration.zero,
          curve: Curves.easeOutCubic,
          child: button,
          builder: (context, offset, child) => Transform.translate(
            offset: Offset(0, offset),
            transformHitTests: false,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _BidDetails extends StatelessWidget {
  const _BidDetails({super.key, required this.bid});

  final BidSample bid;

  @override
  Widget build(BuildContext context) {
    final documents = bid.documents;
    final done = documents.where((item) => item.status == DocumentStatus.ready);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(bid.title, style: heading(22)),
              ),
              const SampleLabel(),
            ],
          ),
          const SizedBox(height: 5),
          Text(bid.scope, style: bodyStyle),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(Icons.schedule, color: navy, size: 17),
              const Text('제출 마감', style: strongStyle),
              Text('${bid.deadline} (KST)', style: bodyStyle),
            ],
          ),
          const SizedBox(height: 17),
          Text('RFP 제출서류', style: heading(18)),
          const SizedBox(height: 6),
          Text(
            '준비 완료 ${done.length}개 / 전체 ${documents.length}개',
            style: metaStyle,
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: done.length / documents.length,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: blue,
            backgroundColor: faintBlue,
            semanticsLabel: '서류 준비 진행률',
          ),
          const SizedBox(height: 7),
          for (final item in documents)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: line)),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(item.title, style: strongStyle)),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      item.status.label,
                      textAlign: TextAlign.end,
                      style: metaStyle.copyWith(
                        color: item.status == DocumentStatus.ready
                            ? blue
                            : slate,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          const _ReuseExample(),
        ],
      ),
    );
  }
}

class _ReuseExample extends StatefulWidget {
  const _ReuseExample();

  @override
  State<_ReuseExample> createState() => _ReuseExampleState();
}

class _ReuseExampleState extends State<_ReuseExample> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        expanded: _expanded,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            alignment: AlignmentDirectional.centerStart,
          ),
          onPressed: () => setState(() => _expanded = !_expanded),
          icon: Icon(
            _expanded ? Icons.expand_less : Icons.expand_more,
            color: blue,
          ),
          label: const Text('기존 서류 재사용 예시', style: TextStyle(color: blue)),
        ),
      ),
      if (_expanded)
        const Panel(
          color: mist,
          padding: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('보관 파일 · 사업자등록증_샘플.pdf', style: strongStyle),
              SizedBox(height: 4),
              Text(
                '이전 입찰에서 보관한 서류입니다. 발급일과 변경사항을 확인한 뒤 현재 입찰의 제출서류로 재사용할 수 있습니다.',
                style: bodyStyle,
              ),
            ],
          ),
        ),
    ],
  );
}
