import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

const _ink = Color(0xff152635);
const _paper = Color(0xffeef5f7);
const _surface = Color(0xfffbfeff);
const _teal = Color(0xff175972);
const _ice = Color(0xffd7ebf1);
const _navy = Color(0xff102333);
const _muted = Color(0xff405967);
const _ease = Cubic(.16, 1, .30, 1);

typedef _Action = ({
  String title,
  String description,
  String route,
  IconData icon,
});

const _buyerActions = <_Action>[
  (
    title: '제안 요청 작성',
    description: '운영 범위와 심사 기준을 정해 제안을 요청하세요.',
    route: 'bidNew',
    icon: Icons.edit_document,
  ),
  (
    title: '운영기업 찾기',
    description: '주력 분야와 운영 경험을 비교하세요.',
    route: 'directory',
    icon: Icons.storefront_outlined,
  ),
  (
    title: '제안서 심사',
    description: '평가 점수와 제안서의 근거를 검토하세요.',
    route: 'review',
    icon: Icons.fact_check_outlined,
  ),
];

const _operatorActions = <_Action>[
  (
    title: '입찰공고 보기',
    description: '공개 공고와 초대받은 입찰을 살펴보세요.',
    route: 'bids',
    icon: Icons.assignment_outlined,
  ),
  (
    title: '주력분야 검증',
    description: '주요 운영 분야와 수행 사례를 등록하세요.',
    route: 'specialty',
    icon: Icons.verified_outlined,
  ),
  (
    title: '우리 회사 홍보',
    description: '공개 프로필과 대표 사례를 관리하세요.',
    route: 'directory',
    icon: Icons.campaign_outlined,
  ),
];

class SpatialLanding extends StatefulWidget {
  const SpatialLanding({
    super.key,
    required this.open,
    required this.preview,
    required this.onboard,
    this.paid,
  });

  final void Function(String role, String section) open;
  final bool preview;
  final ValueChanged<bool> onboard;
  final VoidCallback? paid;

  @override
  State<SpatialLanding> createState() => _SpatialLandingState();
}

class _SpatialLandingState extends State<SpatialLanding> {
  bool _buyer = true;

  String get _role => _buyer ? 'buyer' : 'operator';
  String get _roleLabel => _buyer ? '사용기업' : '운영기업';

  void _open(_Action action) => widget.open(
    _role,
    widget.preview && _buyer && action.route == 'review'
        ? 'bidOpen:preview-rfp-review'
        : action.route,
  );

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxWidth >= 830;
        final inset = wide ? 36.0 : 16.0;
        final overlap = wide ? 62.0 : 30.0;
        return ColoredBox(
          color: _paper,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Positioned.fill(child: _StagePhoto(reduced: reduced)),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          inset,
                          wide ? 78 : 49,
                          inset,
                          overlap + (wide ? 48 : 26),
                        ),
                        child: _intro(wide),
                      ),
                    ),
                  ),
                ],
              ),
              Transform.translate(
                offset: Offset(0, -overlap),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1110),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      child: _panes(wide, reduced),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _intro(bool wide) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            _buyer ? '운영기업을 찾고\n제안을 받으세요' : '입찰공고를 찾고\n제안을 보내세요',
            textAlign: TextAlign.center,
            style: theme.textTheme.displayMedium?.copyWith(
              fontSize: wide ? 65 : 39,
              height: 1.12,
              letterSpacing: wide ? -2 : -1,
              fontWeight: FontWeight.w700,
              color: _surface,
            ),
          ),
        ),
        const SizedBox(height: 15),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Text(
            _buyer
                ? '운영 분야에 맞는 파트너를 찾아 제안을 받고, 같은 기준으로 비교하세요.'
                : '참여할 입찰을 찾고 수행 경험을 보여주세요. 제출한 제안서는 한곳에서 관리할 수 있습니다.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              height: 1.55,
              color: _ice,
            ),
          ),
        ),
        const SizedBox(height: 25),
        DecoratedBox(
          decoration: BoxDecoration(
            color: _navy.withValues(alpha: .86),
            borderRadius: BorderRadius.circular(30),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Semantics(
              label: '기업 역할',
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('사용기업')),
                  ButtonSegment(value: false, label: Text('운영기업')),
                ],
                selected: {_buyer},
                onSelectionChanged: (value) =>
                    setState(() => _buyer = value.single),
                style: ButtonStyle(
                  minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  ),
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? _ice
                        : Colors.transparent,
                  ),
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? _navy
                        : _surface,
                  ),
                  overlayColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.focused)
                        ? _teal.withValues(alpha: .34)
                        : _ice.withValues(alpha: .16),
                  ),
                  side: const WidgetStatePropertyAll(BorderSide.none),
                  shape: const WidgetStatePropertyAll(StadiumBorder()),
                  animationDuration: Duration.zero,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _panes(bool wide, bool reduced) {
    final content = _Pane(
      tint: _surface.withValues(alpha: .91),
      blur: wide,
      child: AnimatedSwitcher(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 190),
        switchInCurve: Curves.easeOut,
        layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
        child: _workPane(),
      ),
    );
    final guide = _Pane(
      tint: _ice.withValues(alpha: .94),
      blur: wide,
      child: _guidePane(),
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [content, const SizedBox(height: 14), guide],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 8, child: content),
        const SizedBox(width: 19),
        Expanded(
          flex: 4,
          child: Padding(padding: const EdgeInsets.only(top: 26), child: guide),
        ),
      ],
    );
  }

  Widget _workPane() {
    final theme = Theme.of(context);
    final actions = _buyer ? _buyerActions : _operatorActions;
    return Column(
      key: ValueKey(_buyer),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _buyer ? '제안 요청과 심사' : '입찰 참여와 제출',
          style: theme.textTheme.titleLarge?.copyWith(
            color: _ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => _open(actions.first),
          style: FilledButton.styleFrom(
            foregroundColor: _surface,
            backgroundColor: _teal,
            minimumSize: const Size(48, 56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          ),
          child: _ActionLabel(action: actions.first, highlight: true),
        ),
        const SizedBox(height: 6),
        for (final action in actions.skip(1))
          TextButton(
            onPressed: () => _open(action),
            style: TextButton.styleFrom(
              foregroundColor: _ink,
              minimumSize: const Size(48, 52),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _ActionLabel(action: action),
          ),
      ],
    );
  }

  Widget _guidePane() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.map_outlined, color: _teal, size: 25),
        const SizedBox(height: 10),
        Text(
          '시작 가이드',
          style: theme.textTheme.titleLarge?.copyWith(
            color: _ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          _buyer ? '업체 탐색부터 제안 요청과 심사까지 살펴보세요.' : '공고 확인부터 제안 준비와 제출까지 살펴보세요.',
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.57,
            color: _muted,
          ),
        ),
        const SizedBox(height: 15),
        OutlinedButton(
          onPressed: () => widget.onboard(_buyer),
          style: OutlinedButton.styleFrom(
            foregroundColor: _teal,
            backgroundColor: _surface,
            side: const BorderSide(color: _teal),
            minimumSize: const Size(48, 43),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          ),
          child: Text('$_roleLabel 시작 가이드'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: widget.paid ?? () => widget.open(_role, 'billing'),
          style: TextButton.styleFrom(foregroundColor: _teal),
          child: Text(widget.preview ? '유료 기능 체험' : '유료 서비스 보기'),
        ),
      ],
    );
  }
}

class _StagePhoto extends StatelessWidget {
  const _StagePhoto({required this.reduced});
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: _navy),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: reduced ? 1 : 1.036, end: 1),
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 690),
            curve: _ease,
            child: Image.asset(
              'assets/images/spatial.webp',
              fit: BoxFit.cover,
              alignment: const Alignment(.21, .12),
              excludeFromSemantics: true,
              errorBuilder: (context, error, stackTrace) =>
                  const ColoredBox(color: _navy),
            ),
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xa5102333),
                  Color(0x85102333),
                  Color(0x38102333),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pane extends StatelessWidget {
  const _Pane({required this.tint, required this.blur, required this.child});

  final Color tint;
  final bool blur;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    final panel = ColoredBox(
      color: tint,
      child: Padding(padding: const EdgeInsets.all(17), child: child),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x28102333),
            offset: Offset(0, 11),
            blurRadius: 24,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: blur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: panel,
              )
            : panel,
      ),
    );
  }
}

class _ActionLabel extends StatelessWidget {
  const _ActionLabel({required this.action, this.highlight = false});

  final _Action action;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(action.icon, size: 21, color: highlight ? _ice : _teal),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                action.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: highlight ? _surface : _ink,
                ),
              ),
              Text(
                action.description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: highlight ? _ice : _muted,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Icon(
          Icons.arrow_forward_rounded,
          size: 17,
          color: highlight ? _surface : _teal,
        ),
      ],
    );
  }
}
