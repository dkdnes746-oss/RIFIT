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
  const VendorProgressView({super.key, required this.model, this.initialId});
  final WorkspaceController model;
  final String? initialId;

  @override
  State<VendorProgressView> createState() => _VendorProgressViewState();
}

class _VendorProgressViewState extends State<VendorProgressView> {
  late String? _selectedId = widget.initialId;

  @override
  void didUpdateWidget(covariant VendorProgressView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialId != widget.initialId) _selectedId = widget.initialId;
  }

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
    final selection =
        active.where((plan) => plan.archive.id == _selectedId).firstOrNull ??
        active.firstOrNull;
    return ColoredBox(
      color: _activeIce,
      child: PageSurface(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'Active RFPs',
                  style: TextStyle(
                    color: _activeInk,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _activeTeal),
                onPressed: () => context.go(vendorPreparationPath),
                icon: const Icon(Icons.add),
                label: const Text('새 입찰 준비'),
              ),
            ],
          ),
          if (widget.model.isDemo) ...[
            const SizedBox(height: 8),
            const Text('체험용 · 가상 공고 및 파일', style: _activeSecondaryText),
          ],
          const SizedBox(height: 20),
          _ActiveRfpHeading('진행 중인 입찰 · ${active.length}건'),
          const SizedBox(height: 8),
          if (selection == null)
            const _ActiveRfpSurface(
              child: Text(
                '진행 중인 입찰이 없습니다. 새 입찰 준비를 시작하거나 입찰 공고에서 Workspace에 담아보세요.',
              ),
            )
          else ...[
            LayoutBuilder(
              builder: (context, box) {
                final columns = vendorWorkspaceWide(context, box.maxWidth)
                    ? 3
                    : box.maxWidth >= 575
                    ? 2
                    : 1;
                const gap = 8.0;
                final width = (box.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final plan in active)
                      SizedBox(
                        width: width,
                        child: _ProgressCard(
                          key: ValueKey('progress-${plan.archive.id}'),
                          plan: plan,
                          selected: selection.archive.id == plan.archive.id,
                          open: () =>
                              setState(() => _selectedId = plan.archive.id),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            VendorArchiveWorkspace(
              key: ValueKey(selection.archive.id),
              model: widget.model,
              id: selection.archive.id,
              activeRfp: true,
            ),
          ],
          if (attention.isNotEmpty) ...[
            const SizedBox(height: 18),
            _ProgressAttention(plan: attention.first, count: attention.length),
          ],
        ],
      ),
    );
  }
}

const _activeIce = Color(0xFFF4F7F9);
const _activeInk = Color(0xFF102A36);
const _activeCurrent = Color(0xFFE0F7F7);
const _activeTeal = Color(0xFF00676B);
const _activeLayer = Color(0xFFBDEFF0);
const _activeLine = Color(0xFFD7E2E7);
const _activeSecondaryText = TextStyle(color: Color(0xFF465E6A), fontSize: 13);

class _ActiveRfpHeading extends StatelessWidget {
  const _ActiveRfpHeading(this.title, {this.size = 17});
  final String title;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: TextStyle(
        color: _activeInk,
        fontSize: size,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _ActiveRfpSurface extends StatelessWidget {
  const _ActiveRfpSurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      side: BorderSide(color: _activeLine),
      borderRadius: BorderRadius.all(Radius.circular(12)),
    ),
    child: Padding(
      padding: padding,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: _activeInk),
        child: child,
      ),
    ),
  );
}

class _ActiveRfpSummary extends StatelessWidget {
  const _ActiveRfpSummary({required this.plan});
  final RfpWorkspacePlan plan;

  @override
  Widget build(BuildContext context) {
    final showProgress = plan.progress != '요건 확인 중';
    return _ActiveRfpSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 8,
            children: [
              _ActiveRfpHeading(plan.archive.title, size: 22),
              OutlinedButton.icon(
                onPressed: () => context.push<void>(
                  vendorArchivePath(plan.archive.id),
                  extra: true,
                ),
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: const Text('업무함 열기'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${plan.agency} · ${plan.phase.label}',
            style: _activeSecondaryText,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Text(
                plan.progress,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (plan.ready)
                const Text('서류 준비 완료')
              else if (!plan.confirmed && showProgress)
                const Text('요건 확인 중'),
              Text('다음 마감 · ${rfpDate(plan.nextDeadline)}'),
            ],
          ),
          if (showProgress) ...[
            const SizedBox(height: 9),
            LinearProgressIndicator(
              value: plan.completed / plan.required.length,
              minHeight: 5,
              borderRadius: const BorderRadius.all(Radius.circular(4)),
              color: _activeTeal,
              backgroundColor: _activeIce,
              semanticsLabel: plan.progress,
            ),
          ],
          const SizedBox(height: 9),
          Text(
            plan.versions.isEmpty
                ? '실제 제출 기록 없음'
                : '담당자 제출 기록 ${plan.versions.length}건',
            style: _activeSecondaryText,
          ),
          if (plan.hasProposal || plan.hasPrice)
            Text(plan.submissionCoverage, style: _activeSecondaryText),
        ],
      ),
    );
  }
}

class _ActiveRfpNext extends StatelessWidget {
  const _ActiveRfpNext({required this.plan, required this.currentItem});
  final RfpWorkspacePlan plan;
  final RfpItem? currentItem;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(
        left: 5,
        top: 5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _activeLayer,
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(right: 5, bottom: 5),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            boxShadow: [
              BoxShadow(
                color: Color(0x12102A36),
                offset: Offset(0, 3),
                blurRadius: 10,
              ),
            ],
          ),
          child: _ActiveRfpSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _ActiveRfpHeading('다음 할 일'),
                const SizedBox(height: 10),
                Text(
                  plan.nextAction,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (currentItem?.deadline case final deadline?) ...[
                  const SizedBox(height: 5),
                  Text(
                    '제출 기한 · ${rfpDate(deadline)}',
                    style: _activeSecondaryText,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

bool _activeChecklistWide(BuildContext context, double width) =>
    width >= 515 && MediaQuery.textScalerOf(context).scale(16) <= 20;

class _ActiveChecklistColumns extends StatelessWidget {
  const _ActiveChecklistColumns({
    required this.name,
    required this.status,
    required this.file,
    this.actions,
  });
  final Widget name;
  final Widget status;
  final Widget file;
  final Widget? actions;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 32, child: name),
      const SizedBox(width: 10),
      Expanded(flex: 21, child: status),
      const SizedBox(width: 10),
      Expanded(flex: 24, child: file),
      if (actions case final actions?) ...[
        const SizedBox(width: 10),
        Expanded(flex: 23, child: actions),
      ],
    ],
  );
}

class _ActiveChecklistHeader extends StatelessWidget {
  const _ActiveChecklistHeader();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => _activeChecklistWide(context, box.maxWidth - 28)
        ? Container(
            color: _activeIce,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: DefaultTextStyle.merge(
              style: _activeSecondaryText.copyWith(fontWeight: FontWeight.w700),
              child: _ActiveChecklistColumns(
                name: const Text('서류명'),
                status: const Text('상태'),
                file: const Text('파일'),
                actions: const Text('작업'),
              ),
            ),
          )
        : const SizedBox.shrink(),
  );
}

class _ActiveChecklistRow extends StatelessWidget {
  const _ActiveChecklistRow({
    required this.item,
    required this.highlighted,
    required this.reference,
    required this.fileName,
    required this.openFile,
    required this.actions,
    required this.details,
    required this.detailKey,
  });
  final RfpItem item;
  final bool highlighted;
  final String reference;
  final String fileName;
  final VoidCallback? openFile;
  final Widget actions;
  final Widget details;
  final Key detailKey;

  @override
  Widget build(BuildContext context) {
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(item.obligation.label, style: _activeSecondaryText),
        if (item.obligation == RfpObligation.conditional)
          Text(item.application.label, style: _activeSecondaryText),
        if (highlighted)
          const Text(
            '다음 할 일',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
      ],
    );
    final (icon, tone, label) = switch (item.status) {
      RfpStatus.complete => (
        Icons.check_circle_outline,
        const Color(0xFF35604B),
        item.status.label,
      ),
      RfpStatus.registered => (Icons.edit_document, _activeInk, '등록됨 · 확인 대기'),
      RfpStatus.missing => (
        Icons.radio_button_unchecked,
        const Color(0xFF465E6A),
        item.method == RfpMethod.upload ? '미등록' : item.status.label,
      ),
      RfpStatus.supplement || RfpStatus.recheck => (
        Icons.error_outline,
        const Color(0xFF795318),
        item.status.label,
      ),
    };
    final status = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: tone, size: 17),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: tone,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
    final file = openFile == null
        ? Text(fileName, style: _activeSecondaryText)
        : TextButton(
            onPressed: openFile,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              alignment: Alignment.centerLeft,
              foregroundColor: _activeInk,
            ),
            child: Text(fileName),
          );
    final actionButtons = OutlinedButtonTheme(
      data: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: _activeInk,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          minimumSize: const Size(0, 34),
          visualDensity: VisualDensity.compact,
        ),
      ),
      child: actions,
    );
    return Container(
      decoration: BoxDecoration(
        color: highlighted ? _activeCurrent : Colors.white,
        border: const Border(top: BorderSide(color: _activeLine)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_activeChecklistWide(context, box.maxWidth))
              _ActiveChecklistColumns(
                name: name,
                status: status,
                file: file,
                actions: actionButtons,
              )
            else ...[
              name,
              const SizedBox(height: 5),
              status,
              const SizedBox(height: 5),
              actionButtons,
              const SizedBox(height: 5),
              file,
            ],
            ExpansionTile(
              key: detailKey,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 6),
              shape: const Border(),
              collapsedShape: const Border(),
              title: const Text('상세', style: _activeSecondaryText),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(reference, style: _activeSecondaryText),
                details,
              ],
            ),
          ],
        ),
      ),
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
  Widget build(BuildContext context) => Material(
    color: selected ? const Color(0xFFECF2F5) : Colors.white,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: selected ? const Color(0xFF819DAA) : _activeLine),
      borderRadius: BorderRadius.circular(9),
    ),
    clipBehavior: Clip.antiAlias,
    child: Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: open,
        focusColor: const Color(0xFFDCE7ED),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      plan.archive.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _activeInk,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.check, size: 17, color: _activeInk),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                plan.agency,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _activeSecondaryText,
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 8,
                runSpacing: 2,
                children: [
                  Text(rfpDate(plan.nextDeadline), style: _activeSecondaryText),
                  Text(plan.progress, style: _activeSecondaryText),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
