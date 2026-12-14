import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart' show rifitContentWidth;
import 'workspace_controller.dart';

typedef _Link = ({String label, String path});

class _Menu {
  const _Menu(this.label, {this.path, this.children = const []});
  final String label;
  final String? path;
  final List<_Link> children;

  bool contains(String location) =>
      path == location ||
      children.any((link) => link.path.split('?').first == location);
}

const _menus = [
  _Menu('입찰 등록', path: '/rfp/register'),
  _Menu(
    '입찰 찾기',
    children: [
      (label: '입찰 공고 찾기', path: '/bids'),
      (label: '운영사 AI 매칭', path: '/rfp/matching'),
    ],
  ),
  _Menu('업체 찾기', path: '/compare'),
  _Menu(
    '이용 방법',
    children: [
      (label: '이용 방법', path: '/guide'),
      (label: '업체 정보 기준', path: '/guide?topic=standards'),
      (label: '이용 요금', path: '/plans'),
      (label: '문의하기', path: '/guide?topic=support'),
    ],
  ),
  _Menu(
    'RFP 기록',
    children: [
      (label: 'RFP 보관함', path: '/archive'),
      (label: '제출 이력', path: '/archive?view=history'),
    ],
  ),
  _Menu(
    '비즈니스 솔루션',
    children: [
      (label: 'BPO 도입 컨설팅', path: '/solutions/consulting'),
      (label: '입찰 대행', path: '/solutions/bid-agency'),
      (label: '민간 입찰 알림', path: '/solutions/vendor-paid'),
    ],
  ),
];

class SiteNavigation extends StatelessWidget {
  const SiteNavigation({
    super.key,
    required this.model,
    required this.path,
    required this.desktop,
    required this.onTheme,
  });

  final WorkspaceController model;
  final String path;
  final bool desktop;
  final VoidCallback onTheme;

  bool get _showAccountLinks => !model.signedIn || model.isDemo;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final navigation = Material(
      color: colors.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: rifitContentWidth),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktop ? 24 : 16,
              vertical: 7,
            ),
            child: Row(
              children: [
                Semantics(
                  label: '리핏 홈',
                  button: true,
                  excludeSemantics: true,
                  onTap: () => context.go('/'),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => context.go('/'),
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFF302465),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'R',
                              style: TextStyle(
                                fontSize: 19,
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'RIFIT',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                              letterSpacing: .25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (desktop) ...[
                  const SizedBox(width: 24),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _desktopMenu(context),
                    ),
                  ),
                ] else
                  const Spacer(),
                IconButton(
                  tooltip: '테마 전환',
                  onPressed: onTheme,
                  icon: const Icon(Icons.contrast_rounded, size: 21),
                ),
                if (desktop && _showAccountLinks) ...[
                  TextButton(
                    onPressed: () => context.go('/workspace?entry=login'),
                    child: const Text('로그인'),
                  ),
                  const SizedBox(width: 3),
                  OutlinedButton(
                    onPressed: () => context.go('/workspace?entry=signup'),
                    child: const Text('회원가입'),
                  ),
                ] else if (desktop)
                  TextButton.icon(
                    onPressed: () => context.go('/workspace'),
                    icon: const Icon(Icons.domain_outlined, size: 18),
                    label: const Text('회사 공간'),
                  )
                else
                  IconButton(
                    tooltip: '전체 메뉴',
                    onPressed: () => _openMobileMenu(context),
                    icon: const Icon(Icons.menu_rounded),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!desktop || path != '/') return navigation;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [_homeUtility(context), const Divider(height: 1), navigation],
    );
  }

  Widget _homeUtility(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = TextButton.styleFrom(
      minimumSize: const Size(44, 36),
      foregroundColor: colors.onSurfaceVariant,
      textStyle: theme.textTheme.bodySmall,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Material(
      color: Color.alphaBlend(colors.primary.withAlpha(8), colors.surface),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: rifitContentWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Text(
                  '기업용 HR BPO 플랫폼',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                TextButton(
                  style: style,
                  onPressed: () => context.go('/compare'),
                  child: const Text('도입기업'),
                ),
                TextButton(
                  style: style,
                  onPressed: () => context.go('/bids'),
                  child: const Text('운영기업'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _desktopMenu(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: '주요 메뉴',
      child: MenuBar(
        style: MenuStyle(
          elevation: const WidgetStatePropertyAll(0),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          backgroundColor: WidgetStatePropertyAll(colors.surface),
        ),
        children: [
          for (final menu in _menus) _desktopItem(context, menu, colors),
        ],
      ),
    );
  }

  Widget _desktopItem(BuildContext context, _Menu menu, ColorScheme colors) {
    final active =
        menu.contains(path) ||
        (menu.label == 'RFP 기록' && path.startsWith('/archive/')) ||
        (menu.label == '비즈니스 솔루션' && path.startsWith('/solutions/'));
    final scaler = MediaQuery.textScalerOf(context);
    final textStyle = TextStyle(
      fontFamily: 'NotoSansKR',
      height: 1.4,
      fontSize: 15,
      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
    );
    final text = TextPainter(
      text: TextSpan(text: menu.label, style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = text.width.ceilToDouble() + 20 + (menu.path == null ? 20 : 0);
    final height = text.height + 26;
    text.dispose();
    final style = ButtonStyle(
      fixedSize: WidgetStatePropertyAll(Size(width, height)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 9),
      ),
      foregroundColor: WidgetStatePropertyAll(
        active ? colors.primary : colors.onSurface,
      ),
      textStyle: WidgetStatePropertyAll(textStyle),
    );
    if (menu.path case final target?) {
      return MenuItemButton(
        style: style,
        onPressed: () => context.go(target),
        child: Text(menu.label, maxLines: 1, softWrap: false),
      );
    }
    return SubmenuButton(
      style: style,
      menuChildren: [
        for (final link in menu.children)
          MenuItemButton(
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(180, 45)),
            ),
            onPressed: () => context.go(link.path),
            child: Text(link.label),
          ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(menu.label, maxLines: 1, softWrap: false),
          const SizedBox(width: 4),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
        ],
      ),
    );
  }

  Future<void> _openMobileMenu(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) {
        void open(String location) {
          Navigator.of(sheet).pop();
          context.go(location);
        }

        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * .8,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
              children: [
                ListTile(
                  title: const Text('전체 메뉴'),
                  trailing: IconButton(
                    tooltip: '메뉴 닫기',
                    onPressed: () => Navigator.of(sheet).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
                for (final menu in _menus)
                  if (menu.path case final target?)
                    ListTile(title: Text(menu.label), onTap: () => open(target))
                  else
                    ExpansionTile(
                      title: Text(menu.label),
                      children: [
                        for (final link in menu.children)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 30,
                            ),
                            title: Text(link.label),
                            onTap: () => open(link.path),
                          ),
                      ],
                    ),
                const Divider(height: 1),
                if (_showAccountLinks) ...[
                  ListTile(
                    title: const Text('로그인'),
                    onTap: () => open('/workspace?entry=login'),
                  ),
                  ListTile(
                    title: const Text('회원가입'),
                    onTap: () => open('/workspace?entry=signup'),
                  ),
                ] else
                  ListTile(
                    title: const Text('회사 공간'),
                    onTap: () => open('/workspace'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
