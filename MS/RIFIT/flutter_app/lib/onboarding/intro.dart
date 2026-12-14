import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/dashboard.dart';
import '../company_summary/data.dart';

import 'components.dart';
import 'data.dart';
import 'motion.dart';

class IntroView extends StatelessWidget {
  const IntroView({super.key});

  @override
  Widget build(BuildContext context) => const OnboardingScaffold(
    slivers: [
      _Hero(),
      ColoredBox(
        color: mist,
        child: RevealSection(child: _Services()),
      ),
      RevealSection(child: _Explore()),
      ColoredBox(color: mist, child: _Workflow()),
      _Closing(),
    ],
  );
}

class _Hero extends StatefulWidget {
  const _Hero();

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with SingleTickerProviderStateMixin {
  Role _previewRole = Role.buyer;
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 330),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else if (_entrance.isDismissed && !_entrance.isAnimating) {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _HeroBackdrop(wide: MediaQuery.sizeOf(context).width >= 1004),
    child: Frame(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final wide = width >= 940;
          final preview = ArrivalMotion(
            progress: _entrance,
            curve: const Interval(.04, 1, curve: Curves.easeOutCubic),
            distance: 12,
            child: _ProductPreview(
              role: _previewRole,
              onSelect: (role) => setState(() => _previewRole = role),
            ),
          );
          final titleSize = switch (width) {
            >= 1080 => 53.0,
            >= 600 => 42.0,
            >= 330 => 36.0,
            _ => 31.0,
          };
          final copy = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ArrivalMotion(
                progress: _entrance,
                curve: const Interval(0, .88, curve: Curves.easeOutCubic),
                initialOpacity: .85,
                child: Semantics(
                  header: true,
                  child: Text(
                    '아웃소싱 업체를\n고르는 일,\n근거부터 확인하세요.',
                    semanticsLabel: '아웃소싱 업체를 고르는 일, 근거부터 확인하세요.',
                    style: heading(titleSize).copyWith(height: 1.17),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const SizedBox(
                width: 425,
                child: Text(
                  '전문 분야와 3년 재무를 비교하고, 맞는 공고를 찾아 제출서류와 마감까지 챙기세요.',
                  style: leadStyle,
                ),
              ),
              const SizedBox(height: 28),
              ArrivalMotion(
                progress: _entrance,
                curve: const Interval(.08, 1, curve: Curves.easeOutCubic),
                child: const _SampleActions(),
              ),
              const SizedBox(height: 12),
              const Text('로그인 없이 샘플을 볼 수 있습니다.', style: metaStyle),
            ],
          );
          return Padding(
            padding: EdgeInsets.symmetric(vertical: wide ? 80 : 44),
            child: wide
                ? Row(
                    children: [
                      Expanded(flex: 9, child: copy),
                      const SizedBox(width: 52),
                      Expanded(flex: 11, child: preview),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [copy, const SizedBox(height: 36), preview],
                  ),
          );
        },
      ),
    ),
  );
}

class _HeroBackdrop extends CustomPainter {
  const _HeroBackdrop({required this.wide});

  final bool wide;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final desktopSpan = math.min(size.width, 1280.0);
    final center = Offset(
      size.width / 2 + (wide ? desktopSpan * .32 : size.width * .12),
      size.height * (wide ? .40 : .73),
    );
    final radiusX = wide ? desktopSpan * .72 : size.width * .79;
    final radiusY = size.height * (wide ? .66 : .38);
    final gradient = Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        1,
        const [Color(0xFFDCEBFF), mist, paper],
        const [0, .45, .80],
      );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(radiusX, radiusY);
    canvas.drawRect(
      Rect.fromLTRB(
        -center.dx / radiusX,
        -center.dy / radiusY,
        (size.width - center.dx) / radiusX,
        (size.height - center.dy) / radiusY,
      ),
      gradient,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HeroBackdrop oldDelegate) =>
      wide != oldDelegate.wide;
}

class _SampleActions extends StatelessWidget {
  const _SampleActions({this.onNavy = false});

  final bool onNavy;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final company = FilledButton(
        onPressed: () => context.go(sampleLocation(Role.buyer)),
        style:
            FilledButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: paper,
              overlayColor: navy,
              minimumSize: const Size(0, 54),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? BorderSide(color: onNavy ? paper : navy, width: 3)
                    : onNavy
                    ? const BorderSide(color: paper)
                    : BorderSide.none,
              ),
            ),
        child: const Text('기업요약 샘플 보기'),
      );
      final bid = OutlinedButton(
        onPressed: () => context.go(sampleLocation(Role.vendor)),
        style:
            OutlinedButton.styleFrom(
              backgroundColor: onNavy ? navy : paper,
              foregroundColor: onNavy ? paper : navy,
              minimumSize: const Size(0, 54),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? BorderSide(color: onNavy ? paper : blue, width: 3)
                    : BorderSide(color: onNavy ? paper : navy),
              ),
            ),
        child: const Text('입찰 업무함 샘플 보기'),
      );
      return constraints.maxWidth < 370
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [company, const SizedBox(height: 9), bid],
            )
          : Wrap(spacing: 10, runSpacing: 8, children: [company, bid]);
    },
  );
}

class _ProductPreview extends StatelessWidget {
  const _ProductPreview({required this.role, required this.onSelect});

  final Role role;
  final ValueChanged<Role> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 400;
      final depth = compact ? 5.0 : 15.0;
      final radius = BorderRadius.circular(compact ? 17 : 24);
      final window = DecoratedBox(
        decoration: BoxDecoration(
          color: mist,
          border: Border.all(color: line),
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: compact
                  ? const Color(0x1017365D)
                  : const Color(0x2317365D),
              blurRadius: compact ? 9 : 27,
              offset: Offset(0, compact ? 3 : 11),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Wrap(
                spacing: 9,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(Icons.space_dashboard_outlined, color: blue, size: 19),
                  Text('리핏 제품 미리보기', style: strongStyle),
                  SampleLabel(),
                ],
              ),
              const SizedBox(height: 13),
              ProductTabs(role: role, preview: true, onSelect: onSelect),
              const SizedBox(height: 12),
              Panel(
                padding: compact ? 11 : 18,
                child: _PreviewContent(role: role),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(
                    Icons.arrow_outward_rounded,
                    size: 16,
                    color: blue,
                  ),
                  onPressed: () => context.go(sampleLocation(role)),
                  label: Text(
                    role == Role.buyer ? '기업요약 열기' : '입찰 업무함 열기',
                    style: const TextStyle(color: blue),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      return Stack(
        children: [
          Positioned(
            top: depth,
            left: depth,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(color: faintBlue, borderRadius: radius),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(right: depth, bottom: depth),
            child: window,
          ),
        ],
      );
    },
  );
}

class _PreviewContent extends StatelessWidget {
  const _PreviewContent({required this.role});

  final Role role;

  @override
  Widget build(BuildContext context) {
    const company = CompanySummaryDashboard(
      data: companySummarySample,
      compact: true,
    );
    const bids = _BidSnapshot();
    if (MediaQuery.disableAnimationsOf(context)) {
      return IndexedStack(
        index: role.index,
        sizing: StackFit.passthrough,
        children: const [company, bids],
      );
    }
    return AnimatedCrossFade(
      firstChild: company,
      secondChild: bids,
      crossFadeState: role == Role.buyer
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      duration: const Duration(milliseconds: 200),
      // Both panes contribute their size, even while one is invisible.
      layoutBuilder: (top, topKey, bottom, bottomKey) => Stack(
        fit: StackFit.passthrough,
        children: [
          KeyedSubtree(key: bottomKey, child: bottom),
          KeyedSubtree(key: topKey, child: top),
        ],
      ),
    );
  }
}

class _BidSnapshot extends StatelessWidget {
  const _BidSnapshot();

  @override
  Widget build(BuildContext context) {
    final bid = bids.first;
    final documents = bid.documents;
    final ready = documents
        .where((document) => document.status == DocumentStatus.ready)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(bid.title, style: heading(22)),
            const SampleLabel(),
          ],
        ),
        const SizedBox(height: 8),
        Text('${bid.sector.label} · ${bid.contract.label}', style: metaStyle),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: mist,
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(Icons.schedule, size: 18, color: navy),
              const Text('제출 마감', style: strongStyle),
              Text('${bid.deadline} (KST)', style: metaStyle),
            ],
          ),
        ),
        const SizedBox(height: 17),
        const Text('RFP 제출서류', style: strongStyle),
        Text('준비 완료 $ready개 / 전체 ${documents.length}개', style: metaStyle),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: ready / documents.length,
          minHeight: 6,
          borderRadius: BorderRadius.circular(4),
          color: blue,
          backgroundColor: line,
          semanticsLabel: '서류 준비 진행률',
        ),
        const SizedBox(height: 8),
        for (final document in documents)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: line)),
            ),
            child: Row(
              children: [
                Expanded(child: Text(document.title, style: bodyStyle)),
                const SizedBox(width: 6),
                Text(document.status.label, style: metaStyle),
              ],
            ),
          ),
      ],
    );
  }
}

class _Services extends StatelessWidget {
  const _Services();

  @override
  Widget build(BuildContext context) => Frame(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        const buyer = _Service(
          role: Role.buyer,
          headingText: '업체를 비교하세요.',
          description: '전문 분야와 유사 실적, 최근 3년 매출·영업이익을 같은 기준으로 비교합니다.',
          icon: Icons.analytics_outlined,
          action: '기업요약 체험',
        );
        const vendor = _Service(
          role: Role.vendor,
          headingText: '입찰을 준비하세요.',
          description:
              '분야별 공고를 찾고 마감과 제출서류 상태를 확인합니다. 보관한 서류는 다음 입찰에 활용할 수 있습니다.',
          icon: Icons.fact_check_outlined,
          action: '입찰 업무함 체험',
        );
        return Padding(
          padding: EdgeInsets.only(top: wide ? 44 : 20, bottom: wide ? 80 : 54),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('리핏이 돕는 두 가지 업무', style: heading(wide ? 38 : 29)),
              ),
              const SizedBox(height: 23),
              if (wide)
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: buyer),
                    SizedBox(width: 42),
                    Expanded(child: vendor),
                  ],
                )
              else
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [buyer, SizedBox(height: 20), vendor],
                ),
            ],
          ),
        );
      },
    ),
  );
}

class _Service extends StatelessWidget {
  const _Service({
    required this.role,
    required this.headingText,
    required this.description,
    required this.icon,
    required this.action,
  });

  final Role role;
  final String headingText;
  final String description;
  final IconData icon;
  final String action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Divider(height: 1, thickness: 1, color: line),
      const SizedBox(height: 20),
      Row(
        children: [
          Icon(icon, color: blue, size: 22),
          const SizedBox(width: 9),
          Expanded(child: Text(role.label, style: strongStyle)),
        ],
      ),
      const SizedBox(height: 12),
      Text(headingText, style: heading(28)),
      const SizedBox(height: 8),
      Text(description, style: leadStyle),
      const SizedBox(height: 12),
      TextButton.icon(
        onPressed: () => context.go(sampleLocation(role)),
        iconAlignment: IconAlignment.end,
        icon: const Icon(Icons.arrow_forward, color: blue, size: 16),
        label: Text(action, style: const TextStyle(color: blue)),
      ),
    ],
  );
}

class _Explore extends StatefulWidget {
  const _Explore();

  @override
  State<_Explore> createState() => _ExploreState();
}

class _ExploreState extends State<_Explore> {
  Sector? _sector;
  Contract? _contract;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: paper,
    child: Frame(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 800;
          const description = SectionHeading(
            '분야별 탐색',
            description: '업무 분야와 계약 방식을 골라 입찰공고 샘플을 확인하세요.',
          );
          final filters = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Filters(
                sector: _sector,
                contract: _contract,
                onSector: (value) => setState(() => _sector = value),
                onContract: (value) => setState(() => _contract = value),
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                iconAlignment: IconAlignment.end,
                onPressed: () => context.go(
                  sampleLocation(
                    Role.vendor,
                    sector: _sector,
                    contract: _contract,
                  ),
                ),
                icon: const Icon(Icons.arrow_forward, color: blue, size: 16),
                label: const Text(
                  '선택한 조건으로 공고 보기',
                  style: TextStyle(color: blue),
                ),
              ),
            ],
          );
          return Padding(
            padding: EdgeInsets.symmetric(vertical: wide ? 66 : 44),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(flex: 2, child: description),
                      const SizedBox(width: 38),
                      Expanded(flex: 5, child: filters),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      description,
                      const SizedBox(height: 24),
                      filters,
                    ],
                  ),
          );
        },
      ),
    ),
  );
}

class _Workflow extends StatelessWidget {
  const _Workflow();

  @override
  Widget build(BuildContext context) => Frame(
    vertical: 62,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading('이용 흐름'),
        const SizedBox(height: 23),
        LayoutBuilder(
          builder: (context, constraints) {
            const steps = [
              _Step(
                Icons.group_outlined,
                '역할 선택',
                '업체를 비교할지, 입찰 업무를 시작할지 선택합니다.',
              ),
              _Step(
                Icons.manage_search,
                '자료 확인',
                '기업정보를 비교하거나 원하는 분야의 공고를 확인합니다.',
              ),
              _Step(
                Icons.folder_copy_outlined,
                '검토·준비',
                '비교 결과를 검토하거나 제출서류를 준비합니다.',
              ),
            ];
            return constraints.maxWidth < 650
                ? const Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: steps,
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final step in steps) Expanded(child: step)],
                  );
          },
        ),
      ],
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step(this.icon, this.title, this.description);
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 14, top: 9, bottom: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FeatureIcon(icon),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: strongStyle),
              const SizedBox(height: 4),
              Text(description, style: bodyStyle),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Closing extends StatelessWidget {
  const _Closing();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [navy, Color(0xFF234C7C)],
      ),
    ),
    child: Frame(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 820;
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  '내 업무에 맞는 샘플을 열어보세요.',
                  style: heading(wide ? 37 : 28).copyWith(color: paper),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '기업 비교와 입찰 준비를 로그인 없이 체험해 보세요.',
                style: bodyStyle.copyWith(color: paper),
              ),
            ],
          );
          return Padding(
            padding: EdgeInsets.symmetric(vertical: wide ? 74 : 45),
            child: wide
                ? Row(
                    children: [
                      Expanded(child: copy),
                      const SizedBox(width: 28),
                      const _SampleActions(onNavy: true),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      copy,
                      const SizedBox(height: 22),
                      const _SampleActions(onNavy: true),
                    ],
                  ),
          );
        },
      ),
    ),
  );
}
