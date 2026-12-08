import 'package:flutter/material.dart';

const _ink = Color(0xff14204d);
const _blue = Color(0xff2946d9);
const _blueDeep = Color(0xff2038b7);
const _glacier = Color(0xffdfeeff);
const _paper = Color(0xfff5f9ff);
const _silver = Color(0xffc9d6ee);
const _lime = Color(0xffdff98f);
const _muted = Color(0xff41537e);
const _ease = Cubic(.16, 1, .30, 1);

typedef _Shortcut = ({String label, String hint, String route, IconData icon});

const _buyer = <_Shortcut>[
  (
    label: '제안 요청 작성',
    hint: '운영 범위와 심사 기준을 정해 제안을 받으세요.',
    route: 'bidNew',
    icon: Icons.edit_document,
  ),
  (
    label: '운영기업 찾기',
    hint: '주력 분야와 운영 경험을 비교하세요.',
    route: 'directory',
    icon: Icons.storefront_outlined,
  ),
  (
    label: '제안서 심사',
    hint: '항목별 점수와 근거를 검토하세요.',
    route: 'review',
    icon: Icons.fact_check_outlined,
  ),
];

const _operator = <_Shortcut>[
  (
    label: '입찰공고 보기',
    hint: '공개 공고와 초대받은 입찰을 확인하세요.',
    route: 'bids',
    icon: Icons.assignment_outlined,
  ),
  (
    label: '주력분야 검증',
    hint: '수행 경험과 주요 운영 분야를 등록하세요.',
    route: 'specialty',
    icon: Icons.verified_outlined,
  ),
  (
    label: '우리 회사 홍보',
    hint: '공개 프로필과 대표 사례를 관리하세요.',
    route: 'directory',
    icon: Icons.campaign_outlined,
  ),
];

class RetroLanding extends StatefulWidget {
  const RetroLanding({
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
  State<RetroLanding> createState() => _RetroLandingState();
}

class _RetroLandingState extends State<RetroLanding> {
  bool _buying = true;

  String get _role => _buying ? 'buyer' : 'operator';
  String get _roleLabel => _buying ? '사용기업' : '운영기업';

  void _open(_Shortcut shortcut) => widget.open(
    _role,
    widget.preview && _buying && shortcut.route == 'review'
        ? 'bidOpen:preview-rfp-review'
        : shortcut.route,
  );

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_paper, _glacier],
        ),
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1210),
          child: LayoutBuilder(
            builder: (context, viewport) {
              final wide = viewport.maxWidth >= 850;
              final intro = _intro(wide, reduced);
              final portal = TweenAnimationBuilder<double>(
                tween: Tween(begin: reduced ? 1 : 0, end: 1),
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 620),
                curve: _ease,
                builder: (context, settled, child) => Transform.translate(
                  offset: Offset(0, reduced ? 0 : (1 - settled) * 18),
                  child: Transform.scale(
                    alignment: Alignment.topCenter,
                    scale: reduced ? 1 : .974 + .026 * settled,
                    child: child,
                  ),
                ),
                child: _portal(wide, reduced),
              );
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 34 : 16,
                  wide ? 55 : 26,
                  wide ? 34 : 16,
                  wide ? 71 : 33,
                ),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(flex: 8, child: intro),
                          const SizedBox(width: 36),
                          Expanded(flex: 12, child: portal),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [intro, const SizedBox(height: 23), portal],
                      ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _intro(bool wide, bool reduced) {
    final type = Theme.of(context).textTheme;
    final feedback = reduced
        ? Duration.zero
        : const Duration(milliseconds: 140);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = (box.maxWidth / 7.7).clamp(30.0, wide ? 61.0 : 45.0);
              return Text.rich(
                TextSpan(
                  text: _buying ? '입찰을 열고\n' : '입찰을 찾고\n',
                  children: [
                    TextSpan(
                      text: _buying ? '제안을 받으세요' : '제안을 보내세요',
                      style: const TextStyle(color: _blue),
                    ),
                  ],
                ),
                style: type.displaySmall?.copyWith(
                  color: _ink,
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                  height: 1.12,
                  letterSpacing: -size * .032,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 13),
        Text(
          _buying
              ? '필요한 운영기업을 찾고, 받은 제안서를 같은 기준으로 비교하세요.'
              : '참여할 공고를 찾고, 우리 회사의 운영 경험을 제안서로 전달하세요.',
          style: const TextStyle(color: _muted, height: 1.6, fontSize: 16),
        ),
        const SizedBox(height: 21),
        Semantics(
          label: '기업 역할',
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('사용기업')),
              ButtonSegment(value: false, label: Text('운영기업')),
            ],
            selected: {_buying},
            onSelectionChanged: (selection) =>
                setState(() => _buying = selection.single),
            style: ButtonStyle(
              shape: const WidgetStatePropertyAll(StadiumBorder()),
              side: const WidgetStatePropertyAll(BorderSide(color: _blue)),
              textStyle: WidgetStatePropertyAll(
                type.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? _lime
                    : Colors.white,
              ),
              foregroundColor: const WidgetStatePropertyAll(_ink),
              overlayColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? _blue.withValues(alpha: .18)
                    : states.contains(WidgetState.hovered)
                    ? _blue.withValues(alpha: .10)
                    : null,
              ),
              minimumSize: const WidgetStatePropertyAll(Size(90, 49)),
              animationDuration: feedback,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 7,
          children: [
            FilledButton.icon(
              onPressed: () => widget.onboard(_buying),
              style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                foregroundColor: Colors.white,
                backgroundColor: _blue,
                minimumSize: const Size(44, 48),
                animationDuration: feedback,
              ),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text('$_roleLabel 시작 가이드'),
            ),
            OutlinedButton(
              onPressed: widget.paid ?? () => widget.open(_role, 'billing'),
              style: OutlinedButton.styleFrom(
                shape: const StadiumBorder(),
                side: const BorderSide(color: _blue),
                foregroundColor: _blueDeep,
                backgroundColor: Colors.white,
                minimumSize: const Size(44, 48),
                animationDuration: feedback,
              ),
              child: Text(widget.preview ? '유료 기능 체험' : '유료 서비스 보기'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _portal(bool wide, bool reduced) {
    final shortcuts = _buying ? _buyer : _operator;
    final artwork = AspectRatio(
      aspectRatio: wide ? 1.83 : 1.68,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset(
          'assets/images/retro.webp',
          fit: BoxFit.cover,
          alignment: const Alignment(0, -.05),
          semanticLabel: '은빛 레트로 컴퓨터와 주변기기',
          errorBuilder: (_, _, _) => const ColoredBox(
            color: _glacier,
            child: Center(
              child: Icon(Icons.computer_rounded, color: _blue, size: 48),
            ),
          ),
        ),
      ),
    );
    final featured = _PortalLink(
      key: ValueKey(('featured', _buying)),
      shortcut: shortcuts.first,
      featured: true,
      onPressed: () => _open(shortcuts.first),
    );
    final links = LayoutBuilder(
      key: ValueKey(('related', _buying)),
      builder: (context, box) {
        final first = _PortalLink(
          shortcut: shortcuts[1],
          onPressed: () => _open(shortcuts[1]),
        );
        final second = _PortalLink(
          shortcut: shortcuts[2],
          onPressed: () => _open(shortcuts[2]),
        );
        if (box.maxWidth < 380 ||
            MediaQuery.textScalerOf(context).scale(16) > 19.5) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 7), second],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 8),
            Expanded(child: second),
          ],
        );
      },
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2d203ab2),
            offset: Offset(0, 12),
            blurRadius: 28,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [_blueDeep, Color(0xff405cf5)],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 8, 13, 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.dashboard_customize_outlined,
                      color: Colors.white,
                      size: 21,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '업무 포털',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: _lime,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        child: Text(
                          _roleLabel,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, _silver, _paper],
                  stops: [0, .07, 1],
                ),
              ),
              child: Padding(
                padding: EdgeInsets.all(wide ? 12 : 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (wide) ...[artwork, const SizedBox(height: 9)],
                    _slideRole(reduced, featured),
                    if (!wide) ...[const SizedBox(height: 9), artwork],
                    const SizedBox(height: 9),
                    _slideRole(reduced, links),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slideRole(bool reduced, Widget child) {
    if (reduced) return child;
    final direction = _buying ? -.035 : .035;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 225),
        switchInCurve: _ease,
        layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
        transitionBuilder: (child, animation) => SlideTransition(
          position: Tween(
            begin: Offset(direction, 0),
            end: Offset.zero,
          ).animate(animation),
          child: FadeTransition(
            opacity: Tween(begin: .82, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        child: child,
      ),
    );
  }
}

class _PortalLink extends StatelessWidget {
  const _PortalLink({
    super.key,
    required this.shortcut,
    required this.onPressed,
    this.featured = false,
  });

  final _Shortcut shortcut;
  final VoidCallback onPressed;
  final bool featured;

  @override
  Widget build(BuildContext context) => Material(
    color: featured ? _lime : Colors.white,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: onPressed,
      hoverColor: _blue.withValues(alpha: .10),
      focusColor: _blue.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: featured ? 12 : 9,
          horizontal: 10,
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: featured ? Colors.white : _glacier,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Icon(shortcut.icon, color: _blue, size: 20),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortcut.label,
                    style: TextStyle(
                      color: _ink,
                      fontSize: featured ? 18 : 15,
                      fontWeight: FontWeight.w700,
                      height: 1.28,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    shortcut.hint,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.arrow_outward_rounded, color: _blueDeep, size: 18),
          ],
        ),
      ),
    ),
  );
}
