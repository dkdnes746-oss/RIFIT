part of 'vendor_workspace_view.dart';

bool vendorWorkspaceWide(BuildContext context, double width) =>
    width >= 820 && MediaQuery.textScalerOf(context).scale(16) <= 21;

double vendorWorkspacePaneHeight(BuildContext context) =>
    (MediaQuery.sizeOf(context).height - 180).clamp(420, 770).toDouble();

class VendorWorkspaceHeading extends StatelessWidget {
  const VendorWorkspaceHeading(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: _navy,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 15,
            color: Color(0xFF475569),
          ),
        ),
      ],
    ),
  );
}

class VendorProgressView extends StatefulWidget {
  const VendorProgressView({super.key, required this.model});
  final WorkspaceController model;

  @override
  State<VendorProgressView> createState() => _VendorProgressViewState();
}

class _VendorProgressViewState extends State<VendorProgressView> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final active = widget.model.workspace.archives
        .map(RfpWorkspacePlan.new)
        .where((plan) => plan.inProgress)
        .toList();
    active.sort((a, b) {
      final first = a.nextDeadline;
      final second = b.nextDeadline;
      final order = first == null
          ? (second == null ? 0 : 1)
          : second == null
          ? -1
          : first.compareTo(second);
      return order != 0 ? order : a.archive.title.compareTo(b.archive.title);
    });
    final attention = [
      for (final plan in active)
        if (plan.required.any(
          (item) =>
              item.status == RfpStatus.supplement ||
              item.status == RfpStatus.recheck,
        ))
          plan,
    ];
    return PageSurface(
      children: [
        LayoutBuilder(
          builder: (context, box) {
            const heading = VendorWorkspaceHeading(
              'RFP 진행 현황',
              '제출 기한을 확인하고 서류 준비 상태를 점검하세요.',
            );
            final action = FilledButton.icon(
              onPressed: () => context.go(vendorPreparationPath),
              icon: const Icon(Icons.add),
              label: const Text('새 입찰 준비'),
            );
            if (box.maxWidth < 620) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, action, const SizedBox(height: 14)],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(child: heading),
                const SizedBox(width: 12),
                action,
              ],
            );
          },
        ),
        if (widget.model.isDemo) ...[
          const Text(
            '체험용 · 가상 공고 및 파일',
            style: TextStyle(color: _navy, fontSize: 13),
          ),
          const SizedBox(height: 12),
        ],
        _ListHeading('진행 중인 입찰', '${active.length}건'),
        const SizedBox(height: 8),
        if (active.isEmpty)
          const Panel(
            child: Text(
              '진행 중인 입찰이 없습니다. 새 입찰 준비를 시작하거나 입찰 공고에서 Workspace에 담아보세요.',
            ),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final split = vendorWorkspaceWide(context, box.maxWidth);
              final selection =
                  active
                      .where((plan) => plan.archive.id == _selectedId)
                      .firstOrNull ??
                  active.first;
              Widget card(RfpWorkspacePlan plan) => _ProgressCard(
                key: ValueKey('progress-${plan.archive.id}'),
                plan: plan,
                selected: split && selection.archive.id == plan.archive.id,
                open: () {
                  if (split) {
                    setState(() => _selectedId = plan.archive.id);
                  } else {
                    context.push<void>(
                      vendorArchivePath(plan.archive.id),
                      extra: true,
                    );
                  }
                },
              );
              if (!split) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, plan) in active.indexed) ...[
                      if (index > 0) const Divider(height: 1),
                      card(plan),
                    ],
                  ],
                );
              }
              return SizedBox(
                height: vendorWorkspacePaneHeight(context),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 34,
                      child: ListView.separated(
                        key: const PageStorageKey('vendor-progress-list'),
                        primary: false,
                        itemCount: active.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, index) => card(active[index]),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 66,
                      child: VendorArchiveWorkspace(
                        key: ValueKey(selection.archive.id),
                        model: widget.model,
                        id: selection.archive.id,
                        embedded: true,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        if (attention.isNotEmpty) ...[
          const SizedBox(height: 18),
          _ProgressAttention(plan: attention.first, count: attention.length),
        ],
        const SizedBox(height: 22),
        const WorkspaceReading(),
      ],
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    super.key,
    required this.plan,
    required this.selected,
    required this.open,
  });
  final RfpWorkspacePlan plan;
  final bool selected;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? workspaceSelection : const Color(0xFFF5FAF7),
      child: Semantics(
        selected: selected,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  plan.archive.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  plan.agency,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  '다음 마감 · ${rfpDate(plan.nextDeadline)}',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 7,
                  runSpacing: 4,
                  children: [
                    WorkspaceStatus(
                      plan.progress,
                      tone: plan.ready
                          ? WorkspaceStatusTone.complete
                          : WorkspaceStatusTone.neutral,
                    ),
                    if (!plan.confirmed && plan.progress != '요건 확인 중')
                      const WorkspaceStatus(
                        '요건 확인 중',
                        tone: WorkspaceStatusTone.attention,
                      ),
                    if (selected) const StatusLabel('선택됨'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressAttention extends StatefulWidget {
  const _ProgressAttention({required this.plan, required this.count});
  final RfpWorkspacePlan plan;
  final int count;

  @override
  State<_ProgressAttention> createState() => _ProgressAttentionState();
}

class _ProgressAttentionState extends State<_ProgressAttention> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      transform: Matrix4.translationValues(
        0,
        _hover && !MediaQuery.disableAnimationsOf(context) ? -2 : 0,
        0,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8EA),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          title: const Text('보완·재확인이 필요한 입찰'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.count}건',
                style: const TextStyle(
                  color: workspaceNavy,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text('가장 이른 마감 · ${rfpDate(widget.plan.nextDeadline)}'),
            ],
          ),
          trailing: const Icon(Icons.arrow_forward, semanticLabel: '해당 입찰 열기'),
          onTap: () => context.push<void>(
            vendorArchivePath(widget.plan.archive.id),
            extra: true,
          ),
        ),
      ),
    ),
  );
}
