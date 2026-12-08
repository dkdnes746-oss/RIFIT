import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'guide_video.dart';

const _ink = Color(0xff18223a),
    _panel = Color(0xff202b45),
    _muted = Color(0xff475773);
const _iris = Color(0xff4548a4),
    _ice = Color(0xffbadff8),
    _orchid = Color(0xffdacafa);
const _paper = Color(0xfffbfcff), _consoleText = Color(0xfff5f5ff);
const _quiet = Color(0xffc4cce3);
const _tabs = ['제안서', '평가 기준', '심사 결과'];
const _criteria = [('운영 인력 계획', 40), ('유사 운영 실적', 35), ('비용과 별도 조건', 25)];
const _entries = [
  (
    name: '한결 인력운영',
    price: '1,750만 원',
    pdf: '한결 운영 제안서 (예시).pdf',
    marks: [35, 31, 22],
  ),
  (
    name: '새봄 운영파트너',
    price: '1,830만 원',
    pdf: '새봄 운영 제안서 (예시).pdf',
    marks: [33, 31, 21],
  ),
];
const _figures = [FontFeature.tabularFigures()];

class StudioLanding extends StatefulWidget {
  const StudioLanding({
    super.key,
    required this.open,
    required this.preview,
    this.paid,
  });
  final void Function(String role, String section) open;
  final bool preview;
  final VoidCallback? paid;
  @override
  State<StudioLanding> createState() => _StudioLandingState();
}

class _StudioLandingState extends State<StudioLanding> {
  int company = 0, view = 0;
  void _review() => widget.open(
    'buyer',
    widget.preview ? 'bidOpen:preview-rfp-review' : 'review',
  );
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        colors: [
          Color(0xfff9fbff),
          Color(0xffe8effc),
          Color(0xffeae9f9),
          Color(0xfff8f8fa),
        ],
        stops: [0, .35, .71, 1],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1320),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 940;
            final inset = wide
                ? 42.0
                : box.maxWidth < 420
                ? 14.0
                : 26.0;
            final intro = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    '입찰 검토\n스튜디오',
                    style: TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                      fontSize: wide ? 72 : 46,
                      height: 1.06,
                      letterSpacing: wide ? -2.7 : -1.6,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: const Text(
                    '운영기업이 제출한 자료와 비용, 심사위원의 평가를 한 자리에서 읽어보세요.',
                    style: TextStyle(color: _muted, fontSize: 17, height: 1.65),
                  ),
                ),
                const SizedBox(height: 23),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => widget.open('buyer', 'bidNew'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _ink,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 17,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.arrow_outward, size: 18),
                      iconAlignment: IconAlignment.end,
                      label: const Text('제안 요청서 작성'),
                    ),
                    OutlinedButton(
                      onPressed: () => widget.open('operator', 'bids'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _ink,
                        side: const BorderSide(color: Color(0xff8b9ab1)),
                        minimumSize: const Size(48, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: const Text('운영기업 입찰 참여'),
                    ),
                  ],
                ),
                if (widget.paid != null)
                  TextButton.icon(
                    onPressed: widget.paid,
                    style: TextButton.styleFrom(foregroundColor: _iris),
                    icon: const Icon(Icons.tune, size: 17),
                    label: Text(widget.preview ? '업무 구독 기능 체험' : '업무 구독 기능 보기'),
                  ),
              ],
            );
            final console = _Console(
              company: company,
              view: view,
              onCompany: (i) => setState(() => company = i),
              onView: (i) => setState(() => view = i),
              review: _review,
              preview: widget.preview,
            );
            return Padding(
              padding: EdgeInsets.fromLTRB(
                inset,
                wide ? 70 : 32,
                inset,
                wide ? 50 : 32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 4, child: intro),
                        const SizedBox(width: 32),
                        Expanded(flex: 7, child: console),
                      ],
                    )
                  else ...[
                    intro,
                    const SizedBox(height: 25),
                    console,
                  ],
                  SizedBox(height: wide ? 62 : 36),
                  const GuideVideo(topic: GuideTopic.flow),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

// Tabs and arrow keys move among views without changing the company's proposal.
class _Console extends StatelessWidget {
  const _Console({
    required this.company,
    required this.view,
    required this.onCompany,
    required this.onView,
    required this.review,
    required this.preview,
  });
  final int company, view;
  final ValueChanged<int> onCompany, onView;
  final VoidCallback review;
  final bool preview;
  @override
  Widget build(BuildContext context) => Material(
    color: _panel,
    borderRadius: BorderRadius.circular(15),
    clipBehavior: Clip.antiAlias,
    child: LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 430;
        final edge = compact ? 13.0 : 23.0;
        final entry = _entries[company];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(edge, edge, edge, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.folder_open_outlined, size: 18, color: _ice),
                      SizedBox(width: 7),
                      Text(
                        '심사 중인 입찰 · 예시',
                        style: TextStyle(
                          color: _ice,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '고객센터 운영 사업자 심사',
                    style: TextStyle(
                      color: _consoleText,
                      fontSize: compact ? 22 : 26,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 13),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final (i, p) in _entries.indexed)
                        ChoiceChip(
                          selected: i == company,
                          onSelected: (_) => onCompany(i),
                          selectedColor: _ice,
                          backgroundColor: _panel,
                          showCheckmark: false,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                            side: const BorderSide(color: Color(0xff697795)),
                          ),
                          label: Text(
                            p.name,
                            style: TextStyle(
                              fontWeight: i == company
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == company ? _ink : _consoleText,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: edge),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                      onView((view + 1) % _tabs.length),
                  const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                      onView((view + _tabs.length - 1) % _tabs.length),
                },
                child: Row(
                  children: [
                    for (final (i, tab) in _tabs.indexed)
                      Expanded(
                        child: Semantics(
                          selected: i == view,
                          button: true,
                          child: InkWell(
                            onTap: () => onView(i),
                            child: Container(
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: i == view
                                        ? _orchid
                                        : const Color(0xff61718d),
                                    width: i == view ? 3 : 1,
                                  ),
                                ),
                              ),
                              child: Text(
                                tab,
                                style: TextStyle(
                                  color: i == view ? _consoleText : _quiet,
                                  fontWeight: i == view
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(edge, 14, edge, 14),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: compact ? 238 : 203),
                child: switch (view) {
                  0 => _ProposalPaper(
                    key: ValueKey(('paper', company)),
                    company: company,
                  ),
                  1 => _Rubric(
                    key: ValueKey(('rubric', company)),
                    company: company,
                  ),
                  _ => _ScoreView(company: company),
                },
              ),
            ),
            Container(
              color: _ink,
              padding: EdgeInsets.symmetric(horizontal: edge, vertical: 5),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 5,
                children: [
                  Text(
                    '검토 중 · ${entry.name}',
                    style: const TextStyle(color: _quiet, fontSize: 13),
                  ),
                  TextButton.icon(
                    onPressed: review,
                    style: TextButton.styleFrom(foregroundColor: _ice),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    label: Text(preview ? '예시 입찰 열기' : '내 입찰 심사 열기'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _ProposalPaper extends StatelessWidget {
  const _ProposalPaper({super.key, required this.company});
  final int company;
  @override
  Widget build(BuildContext context) {
    final entry = _entries[company];
    return _Reveal(
      duration: const Duration(milliseconds: 1000),
      builder: (context, t) {
        final arrival = Curves.easeOutCubic.transform(
          (t / .53).clamp(0.0, 1.0),
        );
        final scan = ((t - .30) / .68).clamp(0.0, 1.0);
        return Padding(
          padding: const EdgeInsets.only(right: 5, bottom: 5),
          child: Stack(
            children: [
              Positioned.fill(
                child: Transform.translate(
                  offset: const Offset(4, 4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xffa4b5d4),
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset((1 - arrival) * 12, -(1 - arrival) * 5),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _paper,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(
                            entry.name,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 20,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            entry.price,
                            style: const TextStyle(
                              color: _iris,
                              fontSize: 19,
                              fontFeatures: _figures,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: Color(0xffd0d7e5)),
                      ),
                      const Text(
                        '인력 운영 계획과 일정',
                        style: TextStyle(
                          color: _muted,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Stack(
                        children: [
                          Positioned.fill(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FractionallySizedBox(
                                widthFactor: scan,
                                heightFactor: 1,
                                child: const ColoredBox(
                                  color: Color(0xffe8e8ff),
                                ),
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 3),
                            child: Text(
                              '주간 운영 인력 12명과 교육 계획을 제출했습니다.',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 17,
                                height: 1.49,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 5,
                        children: [
                          const Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 15,
                            color: _muted,
                          ),
                          Text(
                            entry.pdf,
                            style: const TextStyle(color: _muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Rubric extends StatelessWidget {
  const _Rubric({super.key, required this.company});
  final int company;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        '사용기업이 정한 항목별 배점',
        style: TextStyle(
          color: _consoleText,
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
      ),
      const SizedBox(height: 9),
      _Reveal(
        duration: const Duration(milliseconds: 650),
        builder: (context, t) => ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Row(
            children: [
              for (final (i, r) in _criteria.indexed)
                Expanded(
                  flex: r.$2,
                  child: Padding(
                    padding: EdgeInsets.only(right: i < 2 ? 3 : 0),
                    child: LinearProgressIndicator(
                      value: ((t - i * .15) / .7).clamp(0.0, 1.0),
                      minHeight: 12,
                      color: const [_ice, _orchid, Color(0xff93b7dc)][i],
                      backgroundColor: const Color(0xff3b4863),
                      semanticsLabel: r.$1,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      for (final item in _criteria)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(
                child: Text(item.$1, style: const TextStyle(color: _quiet)),
              ),
              Text(
                '${item.$2}점',
                style: const TextStyle(
                  color: _consoleText,
                  fontFeatures: _figures,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 10),
      Text(
        '${_entries[company].name} · AI 예비 평가 전',
        style: const TextStyle(color: _ice, fontSize: 13),
      ),
    ],
  );
}

class _ScoreView extends StatelessWidget {
  const _ScoreView({required this.company});
  final int company;
  @override
  Widget build(BuildContext context) {
    final entry = _entries[company],
        total = _entries[company].marks.reduce((a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 4,
          spacing: 14,
          children: [
            const Text(
              '심사위원 최종 점수',
              style: TextStyle(
                color: _consoleText,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '$total / 100',
              style: const TextStyle(
                color: _orchid,
                fontSize: 30,
                height: 1.1,
                fontWeight: FontWeight.w700,
                fontFeatures: _figures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        for (final (i, r) in _criteria.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.$1,
                        style: const TextStyle(color: _quiet, fontSize: 13),
                      ),
                    ),
                    Text(
                      '${entry.marks[i]} / ${r.$2}',
                      style: const TextStyle(
                        color: _consoleText,
                        fontSize: 13,
                        fontFeatures: _figures,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: entry.marks[i] / r.$2),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 440),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 5,
                    color: [_ice, _orchid, const Color(0xff93b7dc)][i],
                    backgroundColor: const Color(0xff3b4863),
                    semanticsLabel: r.$1,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({required this.builder, required this.duration});
  final Duration duration;
  final Widget Function(BuildContext, double) builder;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return builder(context, 1);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      builder: (context, t, _) => builder(context, t),
    );
  }
}
