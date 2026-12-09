import 'package:flutter/material.dart';

import 'aurora_style.dart';
import 'aurora_workspace.dart' show AuroraDestination;
import 'spatial_landing.dart';
import 'workspace.dart';

class SpatialEntry extends StatelessWidget {
  const SpatialEntry({
    required this.onHome,
    required this.onboard,
    required this.open,
    required this.onLegal,
    required this.preview,
    this.onPaid,
    super.key,
  });

  final VoidCallback onHome, onLegal;
  final ValueChanged<bool> onboard;
  final void Function(String, String) open;
  final bool preview;
  final VoidCallback? onPaid;

  @override
  Widget build(BuildContext context) {
    final guides = [
      TextButton(onPressed: () => onboard(true), child: const Text('사용기업 가이드')),
      TextButton(
        onPressed: () => onboard(false),
        child: const Text('운영기업 가이드'),
      ),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 610;
    return Scaffold(
      body: AuroraMesh(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                onHome: onHome,
                trailing: [
                  if (wide)
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: guides,
                      ),
                    )
                  else
                    const Spacer(),
                  TextButton(onPressed: onLegal, child: const Text('약관')),
                  IconButton(
                    onPressed: () => open('buyer', 'home'),
                    tooltip: preview ? '기업 업무 화면 체험' : '기업 업무 화면',
                    icon: const Icon(Icons.login_rounded),
                  ),
                ],
              ),
              if (!wide)
                ColoredBox(
                  color: const Color(0xcdffffff),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: guides,
                  ),
                ),
              Expanded(
                child: SingleChildScrollView(
                  child: SpatialLanding(
                    preview: preview,
                    open: open,
                    onboard: onboard,
                    paid: onPaid,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SpatialWorkspace extends StatelessWidget {
  const SpatialWorkspace({
    required this.workspace,
    required this.current,
    required this.onHome,
    required this.navigate,
    required this.scroll,
    required this.screen,
    required this.primary,
    required this.operations,
    required this.account,
    required this.companyMenu,
    this.togglePaid,
    super.key,
  });

  final Workspace workspace;
  final String current;
  final VoidCallback onHome;
  final ValueChanged<String> navigate;
  final ScrollController scroll;
  final Widget screen, companyMenu;
  final List<AuroraDestination> primary, operations, account;
  final VoidCallback? togglePaid;

  bool get _paid => workspace.data['instantAccess'] == true;

  void _showMore(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AuroraStyle.paper,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: .72,
          builder: (context, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 9),
                child: Text(
                  '더보기',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final group in [operations, account])
                if (group.isNotEmpty) ...[
                  const Divider(),
                  for (final item in group)
                    ListTile(
                      leading: AuroraIcon(item.icon, size: 32),
                      title: Text(item.name),
                      selected: item.id == current,
                      onTap: () {
                        Navigator.pop(sheetContext);
                        navigate(item.id);
                      },
                    ),
                ],
              if (togglePaid != null) ...[
                const Divider(),
                ListTile(
                  leading: const AuroraIcon(
                    Icons.bolt_rounded,
                    size: 32,
                    tint: AuroraStyle.mint,
                  ),
                  title: Text(_paid ? '기본 체험으로 전환' : '유료 기능 체험'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    togglePaid?.call();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final buyer = workspace.role == 'buyer';
    final role = buyer ? '사용기업' : '운영기업';
    final company = workspace.data['orgName']?.toString() ?? '';
    final wide = width >= 730;
    return Scaffold(
      body: AuroraMesh(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                onHome: onHome,
                trailing: [
                  const SizedBox(width: 10),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Tooltip(
                        message: company.isEmpty ? role : '$company · $role',
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xffede8fb),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Text(
                              wide && company.isNotEmpty
                                  ? '$company · $role'
                                  : role,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (wide)
                    IconButton(
                      onPressed: workspace.loading ? null : workspace.refresh,
                      tooltip: '업무 데이터 새로고침',
                      icon: const Icon(Icons.refresh_rounded, size: 21),
                    ),
                  if (width >= 390)
                    IconButton(
                      onPressed: () => navigate('notifications'),
                      tooltip: '알림',
                      icon: const Icon(Icons.notifications_none_rounded),
                    ),
                  companyMenu,
                ],
              ),
              if (workspace.error case final error?)
                Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    title: Text(error.message),
                    trailing: TextButton(
                      onPressed: workspace.refresh,
                      child: const Text('다시 시도'),
                    ),
                  ),
                ),
              if (_paid)
                ColoredBox(
                  color: const Color(0xb9c6f3e9),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '유료 기능 체험 중 · 0원',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => navigate('paid'),
                          child: const Text('체험 안내'),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: Scrollbar(
                  controller: scroll,
                  child: SingleChildScrollView(
                    controller: scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1180),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? 34 : 14,
                            wide ? 25 : 16,
                            wide ? 34 : 14,
                            28,
                          ),
                          child: current == 'home'
                              ? screen
                              : AuroraPanel(
                                  padding: EdgeInsets.all(wide ? 24 : 12),
                                  child: screen,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                _Dock(
                  primary: primary,
                  current: current,
                  buyer: buyer,
                  navigate: navigate,
                  showMore: () => _showMore(context),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onHome, required this.trailing});

  final VoidCallback onHome;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xcaffffff),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Row(
            children: [
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1,
                child: AuroraBrand(onHome: onHome),
              ),
              ...trailing,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Dock extends StatelessWidget {
  const _Dock({
    required this.primary,
    required this.current,
    required this.buyer,
    required this.navigate,
    required this.showMore,
  });

  final List<AuroraDestination> primary;
  final String current;
  final bool buyer;
  final ValueChanged<String> navigate;
  final VoidCallback showMore;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 3, 10, 8),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 510),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2d393061),
                offset: Offset(0, 4),
                blurRadius: 16,
              ),
            ],
          ),
          child: AuroraPanel(
            radius: 22,
            color: const Color(0xf5ffffff),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
            child: Row(
              children: [
                for (final item in primary)
                  _DockButton(
                    item: item,
                    label: switch (item.id) {
                      'directory' => buyer ? '홍보관' : '회사 홍보',
                      'review' => buyer ? '심사' : '입찰 폴더',
                      _ => item.name,
                    },
                    active: item.id == current,
                    onTap: () => navigate(item.id),
                  ),
                _DockButton(
                  item: (
                    id: 'more',
                    name: '더보기',
                    icon: Icons.grid_view_rounded,
                  ),
                  label: '더보기',
                  active: !primary.any((item) => item.id == current),
                  onTap: showMore,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.item,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final AuroraDestination item;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      selected: active,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: active ? AuroraStyle.accent : AuroraStyle.muted,
          minimumSize: const Size(0, 55),
          padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 3),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (active)
              AuroraIcon(item.icon, size: 29)
            else
              SizedBox(height: 29, child: Icon(item.icon, size: 19)),
            const SizedBox(height: 4),
            Text(
              label,
              semanticsLabel: item.name,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
