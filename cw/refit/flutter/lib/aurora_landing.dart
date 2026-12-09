import 'package:flutter/material.dart';

import 'aurora_style.dart';

const _art = 'assets/aurora/ribbon.webp';

class AuroraLanding extends StatelessWidget {
  const AuroraLanding({
    required this.onHome,
    required this.onboard,
    required this.open,
    required this.onLegal,
    this.onPaid,
    super.key,
  });

  final VoidCallback onHome;
  final ValueChanged<bool> onboard;
  final void Function(String, String) open;
  final VoidCallback onLegal;
  final VoidCallback? onPaid;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AuroraMesh(
      child: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1536),
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 970;
                  final edge = wide ? 52.0 : 18.0;
                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: edge),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: wide ? 82 : 66,
                          child: Row(
                            children: [
                              AuroraBrand(onHome: onHome),
                              if (wide)
                                Expanded(
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      TextButton(
                                        onPressed: () => onboard(true),
                                        child: const Text('사용기업 안내'),
                                      ),
                                      const SizedBox(width: 13),
                                      TextButton(
                                        onPressed: () => onboard(false),
                                        child: const Text('운영기업 안내'),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                const Spacer(),
                              if (onPaid != null && wide) ...[
                                const SizedBox(width: 16),
                                OutlinedButton.icon(
                                  onPressed: onPaid,
                                  icon: const Icon(
                                    Icons.bolt_outlined,
                                    size: 19,
                                  ),
                                  label: const Text('유료 기능 체험'),
                                ),
                              ],
                            ],
                          ),
                        ),
                        _AuroraHero(wide: wide, onboard: onboard),
                        const SizedBox(height: 37),
                        Wrap(
                          spacing: 18,
                          runSpacing: 10,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '한 곳에서 이어지는 BPO 업무',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -.65,
                                  ),
                            ),
                            if (!wide && onPaid != null)
                              TextButton(
                                onPressed: onPaid,
                                child: const Text('유료 기능 체험'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 17),
                        _FeatureBento(open: open),
                        const SizedBox(height: 28),
                        const Divider(),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: onLegal,
                            child: const Text('약관 · 개인정보처리방침'),
                          ),
                        ),
                        const SizedBox(height: 17),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _AuroraHero extends StatefulWidget {
  const _AuroraHero({required this.wide, required this.onboard});
  final bool wide;
  final ValueChanged<bool> onboard;

  @override
  State<_AuroraHero> createState() => _AuroraHeroState();
}

class _AuroraHeroState extends State<_AuroraHero> {
  bool hovering = false;

  @override
  Widget build(BuildContext context) {
    final wide = widget.wide;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hovering = true),
      onExit: (_) => setState(() => hovering = false),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(wide ? 34 : 23),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: wide ? 533 : 490),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedScale(
                  scale: hovering && !reduceMotion ? 1.04 : 1,
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 850),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.centerRight,
                  child: _RibbonBackdrop(wide: wide),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 56 : 22,
                  wide ? 90 : 50,
                  22,
                  90,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '기업과 기업,\nBPO로 연결되다.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: wide ? 62 : 40,
                          fontWeight: FontWeight.w700,
                          height: 1.17,
                          letterSpacing: wide ? -2.15 : -1.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      '운영 파트너 탐색부터 제안 요청, 심사와 선정까지.\n양쪽 기업의 입찰 업무를 한 곳에서 연결합니다.',
                      style: TextStyle(
                        color: Color(0xffdfdef4),
                        fontSize: 15,
                        height: 1.72,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: () => widget.onboard(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AuroraStyle.lavender,
                            foregroundColor: AuroraStyle.midnight,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 17,
                              vertical: 14,
                            ),
                          ),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(
                            Icons.arrow_outward_rounded,
                            size: 18,
                          ),
                          label: const Text('사용기업으로 시작'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => widget.onboard(false),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: const Color(0x4c333052),
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xff797899)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 17,
                              vertical: 14,
                            ),
                          ),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(
                            Icons.arrow_outward_rounded,
                            size: 18,
                          ),
                          label: const Text('운영기업으로 시작'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (wide)
                const Positioned(right: 28, bottom: 26, child: _HeroCaption()),
            ],
          ),
        ),
      ),
    );
  }
}

class _RibbonBackdrop extends StatelessWidget {
  const _RibbonBackdrop({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(.77, -.15),
            radius: .8,
            colors: [Color(0xff433773), AuroraStyle.midnight],
          ),
        ),
      ),
      Positioned.fill(
        left: wide ? 200 : 0,
        child: Image.asset(
          _art,
          fit: BoxFit.cover,
          alignment: Alignment.centerRight,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: wide
                ? const [
                    Color(0xff13162f),
                    Color(0xef13162f),
                    Color(0x5c13162f),
                    Color(0x0013162f),
                  ]
                : const [Color(0xf013162f), Color(0xa813162f)],
            stops: wide ? const [0, .24, .51, .77] : null,
          ),
        ),
      ),
    ],
  );
}

class _HeroCaption extends StatelessWidget {
  const _HeroCaption();

  @override
  Widget build(BuildContext context) => AuroraGlass(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(17, 10, 19, 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AuroraIcon(Icons.alt_route_rounded, onDark: true, size: 34),
          const SizedBox(width: 12),
          Text(
            '제안 요청   →   제안 접수   →   심사',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: const Color(0xfff3f0ff),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

class _FeatureBento extends StatelessWidget {
  const _FeatureBento({required this.open});
  final void Function(String, String) open;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 970;
      final cards = [
        _Feature(
          icon: Icons.manage_search_rounded,
          title: '운영기업 홍보관',
          body: '주력분야와 검증 상태를 살펴보고 관심 있는 업체를 저장하세요.',
          color: const Color(0xffebe7fd),
          open: () => open('buyer', 'directory'),
        ),
        _Feature(
          icon: Icons.fact_check_outlined,
          title: '제안서 심사',
          body: '업체별 배점과 제안 근거를 비교하세요.',
          color: const Color(0xffe5f5f2),
          open: () => open('buyer', 'review'),
        ),
        _Feature(
          icon: Icons.folder_open_rounded,
          title: '입찰·제출',
          body: '입찰공고부터 제출 상태까지 확인하세요.',
          color: const Color(0xfff9ecee),
          open: () => open('operator', 'bids'),
        ),
      ];
      return Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: wide
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.stretch,
        children: [
          for (final (i, card) in cards.indexed) ...[
            if (i > 0) SizedBox(width: wide ? 14 : 0, height: wide ? 0 : 12),
            if (wide) Expanded(flex: i == 0 ? 5 : 4, child: card) else card,
          ],
        ],
      );
    },
  );
}

class _Feature extends StatelessWidget {
  const _Feature({
    required this.icon,
    required this.title,
    required this.body,
    required this.color,
    required this.open,
  });
  final IconData icon;
  final String title, body;
  final Color color;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(19),
    child: InkWell(
      borderRadius: BorderRadius.circular(19),
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AuroraIcon(icon, tint: color),
                const Icon(
                  Icons.arrow_outward_rounded,
                  size: 20,
                  color: AuroraStyle.accent,
                ),
              ],
            ),
            const SizedBox(height: 15),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            Text(
              body,
              style: const TextStyle(color: AuroraStyle.muted, height: 1.55),
            ),
          ],
        ),
      ),
    ),
  );
}

class AuroraOnboarding extends StatelessWidget {
  const AuroraOnboarding({
    required this.buyer,
    required this.preview,
    required this.onHome,
    required this.onSwitch,
    required this.onStart,
    this.spatialLayout = false,
    this.onPaid,
    super.key,
  });

  final bool buyer, preview, spatialLayout;
  final VoidCallback onHome, onSwitch, onStart;
  final VoidCallback? onPaid;

  @override
  Widget build(BuildContext context) {
    final role = buyer ? '사용기업' : '운영기업';
    final heading = spatialLayout
        ? '$role 이용 안내'
        : buyer
        ? '운영 파트너를\n찾고 있어요.'
        : '우리 회사의 역량을\n제안하고 싶어요.';
    final start = !preview
        ? '회사 이메일로 시작'
        : spatialLayout
        ? '$role으로 체험 시작'
        : '업무 화면 체험';
    final steps = buyer
        ? [
            (Icons.manage_search_rounded, '운영기업 찾기', '주력분야와 검증 상태를 확인합니다.'),
            (Icons.send_outlined, '제안 요청', '평가기준과 배점을 설정하고 업체를 초대합니다.'),
            (Icons.rule_rounded, '제안서 심사', '제안 근거와 평가 점수를 비교합니다.'),
          ]
        : [
            (Icons.assignment_outlined, '입찰공고 확인', '공개 공고와 초대받은 공고를 확인합니다.'),
            (Icons.upload_file_outlined, '제안서 제출', '제안서를 등록하고 제출 상태를 관리합니다.'),
            (
              Icons.verified_outlined,
              '회사·주력분야 등록',
              '사업 증빙을 제출하고 홍보관에 회사를 소개합니다.',
            ),
          ];
    return Scaffold(
      body: AuroraMesh(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1250),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = !spatialLayout && box.maxWidth >= 920;
                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                        wide ? 40 : 20,
                        13,
                        wide ? 40 : 20,
                        45,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              AuroraBrand(onHome: onHome),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: onSwitch,
                                    icon: const Icon(Icons.swap_horiz_rounded),
                                    label: Text(buyer ? '운영기업 안내' : '사용기업 안내'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(
                            height: wide
                                ? 93
                                : spatialLayout
                                ? 26
                                : 43,
                          ),
                          Flex(
                            direction: wide ? Axis.horizontal : Axis.vertical,
                            crossAxisAlignment: wide
                                ? CrossAxisAlignment.center
                                : CrossAxisAlignment.stretch,
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: wide ? 515 : double.infinity,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        heading,
                                        style: TextStyle(
                                          fontSize: wide
                                              ? 54
                                              : spatialLayout
                                              ? 34
                                              : 38,
                                          height: 1.18,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -1.4,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 21),
                                    Text(
                                      buyer
                                          ? '여러 운영기업에 제안서를 요청하고, 우리 회사 기준으로 비교해 파트너를 선정하세요.'
                                          : '우리 분야에 맞는 공고를 찾고 제안을 제출하세요. 검증받은 주력분야로 새 고객에게 회사를 알릴 수 있습니다.',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        height: 1.68,
                                        color: AuroraStyle.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 27),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 8,
                                      children: [
                                        FilledButton.icon(
                                          onPressed: onStart,
                                          iconAlignment: IconAlignment.end,
                                          icon: const Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 18,
                                          ),
                                          label: Text(start),
                                        ),
                                        if (onPaid != null)
                                          OutlinedButton(
                                            onPressed: onPaid,
                                            child: const Text('유료 기능 체험'),
                                          ),
                                      ],
                                    ),
                                    if (preview) ...[
                                      const SizedBox(height: 14),
                                      const Text(
                                        '예시 데이터로 체험합니다.',
                                        style: TextStyle(
                                          color: AuroraStyle.muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              SizedBox(
                                height: wide ? 0 : 34,
                                width: wide ? 58 : 0,
                              ),
                              if (wide)
                                Expanded(
                                  child: _OnboardingSteps(
                                    buyer: buyer,
                                    steps: steps,
                                  ),
                                )
                              else
                                _OnboardingSteps(buyer: buyer, steps: steps),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingSteps extends StatelessWidget {
  const _OnboardingSteps({required this.buyer, required this.steps});
  final bool buyer;
  final List<(IconData, String, String)> steps;

  @override
  Widget build(BuildContext context) => AuroraPanel(
    padding: const EdgeInsets.fromLTRB(25, 23, 25, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Container(
            height: 103,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: buyer
                    ? const [
                        Color(0xffdcd4ff),
                        Color(0xfff0edff),
                        Color(0xffd6f2f0),
                      ]
                    : const [
                        Color(0xffd8f6ec),
                        Color(0xffe1e7fb),
                        Color(0xffebe2fa),
                      ],
              ),
            ),
            child: Text(
              buyer ? '사용기업의 이용 순서' : '운영기업의 이용 순서',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final (i, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                AuroraIcon(
                  step.$1,
                  size: 36,
                  tint: buyer ? AuroraStyle.lavender : AuroraStyle.mint,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}. ${step.$2}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        step.$3,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AuroraStyle.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
