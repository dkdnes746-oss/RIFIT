import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'data.dart';

const navy = Color(0xFF17365D);
const blue = Color(0xFF2563EB);
const paper = Colors.white;
const mist = Color(0xFFF4F7FB);
const slate = Color(0xFF334155);
const line = Color(0xFFD7E1ED);
const selectedFill = Color(0xFFEDF4FF);
const faintBlue = Color(0xFFDBE8FA);

ThemeData onboardingTheme() {
  final theme = ThemeData(
    useMaterial3: true,
    fontFamily: 'NotoSansKR',
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    colorScheme: const ColorScheme.light(
      primary: navy,
      secondary: blue,
      surface: paper,
      onSurface: slate,
      outline: slate,
    ),
    scaffoldBackgroundColor: paper,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(9));
  final focusSide = WidgetStateProperty.resolveWith<BorderSide>(
    (states) => states.contains(WidgetState.focused)
        ? const BorderSide(color: blue, width: 2)
        : const BorderSide(color: Colors.transparent, width: 2),
  );
  final buttonText = const TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 14,
    letterSpacing: -0.2,
  );
  return theme.copyWith(
    textTheme: theme.textTheme.apply(bodyColor: slate, displayColor: navy),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            foregroundColor: paper,
            backgroundColor: blue,
            overlayColor: navy,
            shape: shape,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 8),
            textStyle: buttonText,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? const BorderSide(color: navy, width: 3)
                  : BorderSide.none,
            ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            foregroundColor: navy,
            backgroundColor: paper,
            shape: shape,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
            textStyle: buttonText,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? const BorderSide(color: blue, width: 2)
                  : const BorderSide(color: line, width: 2),
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: navy,
        shape: shape,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        textStyle: buttonText,
      ).copyWith(side: focusSide),
    ),
  );
}

TextStyle heading(double size) => TextStyle(
  color: navy,
  fontSize: size,
  fontWeight: FontWeight.w800,
  height: 1.25,
  letterSpacing: -0.035 * size,
);

const leadStyle = TextStyle(color: slate, fontSize: 16, height: 1.65);
const bodyStyle = TextStyle(color: slate, fontSize: 14, height: 1.55);
const metaStyle = TextStyle(color: slate, fontSize: 12, height: 1.5);
const strongStyle = TextStyle(color: navy, fontWeight: FontWeight.w700);

class Frame extends StatelessWidget {
  const Frame({super.key, required this.child, this.vertical = 0});

  final Widget child;
  final double vertical;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final gutter = constraints.maxWidth < 600 ? 18.0 : 32.0;
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter, vertical: vertical),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      );
    },
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = 20,
    this.color = paper,
  });

  final Widget child;
  final double padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(15),
      boxShadow: MediaQuery.sizeOf(context).width >= 760
          ? const [
              BoxShadow(
                color: Color(0x0817365D),
                offset: Offset(0, 2),
                blurRadius: 8,
              ),
            ]
          : null,
    ),
    child: child,
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.description});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(header: true, child: Text(title, style: heading(28))),
      if (description case final text?) ...[
        const SizedBox(height: 8),
        Text(text, style: bodyStyle),
      ],
    ],
  );
}

class SampleLabel extends StatelessWidget {
  const SampleLabel({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: selectedFill,
      borderRadius: BorderRadius.circular(5),
    ),
    child: const Text(
      '샘플',
      style: TextStyle(color: navy, fontSize: 11, fontWeight: FontWeight.w800),
    ),
  );
}

class FeatureIcon extends StatelessWidget {
  const FeatureIcon(this.icon, {super.key, this.size = 38});
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    height: size,
    width: size,
    decoration: BoxDecoration(
      color: selectedFill,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Icon(icon, color: navy, size: size * .5),
  );
}

WidgetStateProperty<Color?> _selectionOverlay(bool selected) =>
    WidgetStateProperty.resolveWith((states) {
      final pressed = states.contains(WidgetState.pressed);
      final focused = states.contains(WidgetState.focused);
      final hovered = states.contains(WidgetState.hovered);
      if (selected) {
        if (pressed) return const Color(0xA6FFFFFF);
        if (hovered) return const Color(0x4DFFFFFF);
        return focused ? const Color(0x29FFFFFF) : null;
      }
      if (pressed || focused) return const Color(0x1A17365D);
      return hovered ? mist : null;
    });

class SelectButton extends StatelessWidget {
  const SelectButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: onPressed,
        style:
            OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              foregroundColor: selected ? blue : navy,
              backgroundColor: selected ? selectedFill : paper,
              minimumSize: const Size(0, 44),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? const BorderSide(color: navy, width: 2)
                    : BorderSide(color: selected ? blue : line, width: 2),
              ),
              overlayColor: _selectionOverlay(selected),
            ),
        child: icon == null
            ? Text(label, textAlign: TextAlign.center)
            : Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.center,
                children: [
                  Icon(icon, size: 16),
                  Text(label, textAlign: TextAlign.center),
                ],
              ),
      ),
    );
  }
}

class ProductTabs extends StatelessWidget {
  const ProductTabs({
    super.key,
    required this.role,
    required this.onSelect,
    this.preview = false,
  });

  final Role role;
  final ValueChanged<Role> onSelect;
  final bool preview;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final item in Role.values)
        Expanded(
          child: Semantics(
            selected: role == item,
            child: TextButton(
              onPressed: () => onSelect(item),
              style: TextButton.styleFrom(
                foregroundColor: role == item ? blue : slate,
                backgroundColor: role == item
                    ? selectedFill
                    : Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                animationDuration: Duration.zero,
              ).copyWith(overlayColor: _selectionOverlay(role == item)),
              child: Text(
                preview ? item.previewLabel : item.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  decoration: role == item ? TextDecoration.underline : null,
                  decorationThickness: 2,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class Filters extends StatelessWidget {
  const Filters({
    super.key,
    required this.sector,
    required this.contract,
    required this.onSector,
    required this.onContract,
    this.showIcons = true,
  });

  final Sector? sector;
  final Contract? contract;
  final ValueChanged<Sector?> onSector;
  final ValueChanged<Contract?> onContract;
  final bool showIcons;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('업무 분야', style: strongStyle),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          SelectButton(
            label: '전체 분야',
            selected: sector == null,
            onPressed: () => onSector(null),
          ),
          for (final item in Sector.values)
            SelectButton(
              label: item.label,
              icon: showIcons ? item.icon : null,
              selected: sector == item,
              onPressed: () => onSector(item),
            ),
        ],
      ),
      const SizedBox(height: 16),
      const Text('계약 방식', style: strongStyle),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          SelectButton(
            label: '전체 방식',
            selected: contract == null,
            onPressed: () => onContract(null),
          ),
          for (final item in Contract.values)
            SelectButton(
              label: item.label,
              selected: contract == item,
              onPressed: () => onContract(item),
            ),
        ],
      ),
    ],
  );
}

class OnboardingScaffold extends StatelessWidget {
  const OnboardingScaffold({super.key, this.role, required this.slivers});

  final Role? role;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          _Header(role: role),
          Expanded(
            child: CustomScrollView(
              key: ValueKey(role),
              slivers: [
                for (final section in slivers)
                  SliverToBoxAdapter(child: section),
                const SliverToBoxAdapter(child: _Footer()),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({this.role});

  final Role? role;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: paper,
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Frame(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final logo = TextButton(
            onPressed: () => context.go('/'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            child: const _RifitLogo(label: '리핏 홈'),
          );
          final actions = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () => showStartPreview(context, role, login: true),
                child: const Text('로그인'),
              ),
              const SizedBox(width: 5),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                ),
                onPressed: () => showStartPreview(context, role),
                child: const Text('회원가입'),
              ),
            ],
          );
          final compact = constraints.maxWidth < 680;
          final navigation = [
            _NavLink('서비스 소개', '/', role == null),
            _NavLink(
              'BPO 기업정보',
              sampleLocation(Role.buyer),
              role == Role.buyer,
            ),
            _NavLink('입찰공고', sampleLocation(Role.vendor), role == Role.vendor),
          ];
          if (compact) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: logo),
                      actions,
                    ],
                  ),
                ),
                Row(
                  children: [
                    for (final link in navigation) Expanded(child: link),
                  ],
                ),
              ],
            );
          }
          return SizedBox(
            height: 68,
            child: Row(
              children: [
                logo,
                const SizedBox(width: 26),
                for (final link in navigation) ...[
                  link,
                  const SizedBox(width: 11),
                ],
                const Spacer(),
                actions,
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _NavLink extends StatelessWidget {
  const _NavLink(this.label, this.location, this.selected);
  final String label;
  final String location;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TextButton(
      style: TextButton.styleFrom(
        foregroundColor: selected ? blue : slate,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      ),
      onPressed: () => context.go(location),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          decoration: selected ? TextDecoration.underline : null,
          decorationColor: blue,
          decorationThickness: 2,
        ),
      ),
    ),
  );
}

class _RifitLogo extends StatelessWidget {
  const _RifitLogo({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/rifit-lockup.png',
    width: 109,
    height: 33,
    fit: BoxFit.contain,
    semanticLabel: label,
  );
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: mist,
    child: Frame(
      vertical: 24,
      child: Wrap(
        spacing: 12,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _RifitLogo(label: '리핏'),
          Text('기업 비교와 입찰 업무를 위한 BPO 플랫폼', style: metaStyle),
        ],
      ),
    ),
  );
}

Future<void> showStartPreview(
  BuildContext context,
  Role? role, {
  bool login = false,
}) => showDialog<void>(
  context: context,
  builder: (_) => _StartPreview(role: role, login: login),
);

class _StartPreview extends StatefulWidget {
  const _StartPreview({required this.role, required this.login});

  final Role? role;
  final bool login;

  @override
  State<_StartPreview> createState() => _StartPreviewState();
}

class _StartPreviewState extends State<_StartPreview> {
  late Role? _role = widget.role;
  late bool _showStep = widget.role != null || widget.login;

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    backgroundColor: paper,
    scrollable: true,
    title: Text(
      widget.login
          ? '로그인 미리보기'
          : _showStep
          ? '가입 단계 미리보기'
          : '어떤 역할로 시작하시나요?',
      style: heading(23),
    ),
    content: SizedBox(
      width: 390,
      child: _showStep
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_role case final role?) ...[
                  const Text('선택한 역할', style: metaStyle),
                  Text(role.label, style: heading(19)),
                  const SizedBox(height: 12),
                ],
                Text(
                  widget.login
                      ? '실제 로그인은 연결되어 있지 않습니다.'
                      : '선택한 역할이 다음 단계에 전달됩니다. 이 시안에서는 계정을 만들지 않습니다.',
                  style: bodyStyle,
                ),
              ],
            )
          : Wrap(
              runSpacing: 8,
              spacing: 8,
              children: [
                for (final role in Role.values)
                  SelectButton(
                    label: role.label,
                    selected: _role == role,
                    onPressed: () => setState(() => _role = role),
                  ),
              ],
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('닫기'),
      ),
      if (!_showStep)
        FilledButton(
          onPressed: _role == null
              ? null
              : () => setState(() => _showStep = true),
          child: const Text('다음'),
        ),
    ],
  );
}
