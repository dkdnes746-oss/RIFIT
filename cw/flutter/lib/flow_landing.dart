import 'package:flutter/material.dart';

import 'guide_video.dart';

const _ink = Color(0xff15312b);
const _green = Color(0xff00684f);
const _muted = Color(0xff4c665f);
const _line = Color(0xffd7e4dd);
const _mint = Color(0xffd6f4e8);
const _paper = Color(0xfffafbf7);
const _steps = ['제안 접수', 'AI 예비 심사', '최종 검토'];
const _icons = [
  Icons.inbox_outlined,
  Icons.manage_search_outlined,
  Icons.fact_check_outlined,
];

// Example records mirror the two submitted proposals in preview-rfp-review.
const _proposals = [
  (
    name: '한결 인력운영',
    file: '한결 운영 제안서 (예시).pdf',
    price: '1,750만 원',
    scores: [35, 31, 22],
  ),
  (
    name: '새봄 운영파트너',
    file: '새봄 운영 제안서 (예시).pdf',
    price: '1,830만 원',
    scores: [33, 31, 21],
  ),
];
const _criteria = [('운영 인력 계획', 40), ('유사 운영 실적', 35), ('비용과 별도 조건', 25)];

class FlowLanding extends StatefulWidget {
  const FlowLanding({
    super.key,
    required this.open,
    required this.preview,
    this.paid,
  });
  final void Function(String role, String section) open;
  final bool preview;
  final VoidCallback? paid;
  @override
  State<FlowLanding> createState() => _FlowLandingState();
}

class _FlowLandingState extends State<FlowLanding>
    with SingleTickerProviderStateMixin {
  int phase = 0;
  int replay = 0;
  int selection = 0;
  bool playing = false;
  late final AnimationController clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..addStatusListener(_tick);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (playing && MediaQuery.disableAnimationsOf(context)) {
      playing = false;
      clock.stop();
    }
  }

  void _tick(AnimationStatus status) {
    if (status != AnimationStatus.completed || !playing || !mounted) return;
    if (phase == _steps.length - 1) {
      setState(() => playing = false);
    } else {
      setState(() => phase++);
      clock.forward(from: 0);
    }
  }

  void _choosePhase(int value) => _showPhase(value, repeatSelection: true);

  void _showPhase(int value, {bool repeatSelection = false}) {
    clock.stop();
    setState(() {
      playing = false;
      phase = value;
      if (repeatSelection) selection++;
    });
  }

  void _playOrStop() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _showPhase((phase + 1) % _steps.length);
    } else if (playing) {
      _showPhase(phase);
    } else {
      setState(() {
        phase = 0;
        replay++;
        playing = true;
      });
      clock.forward(from: 0);
    }
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  void _review() => widget.open(
    'buyer',
    widget.preview ? 'bidOpen:preview-rfp-review' : 'review',
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 840, compact = box.maxWidth < 430;
      final margin = compact
          ? 12.0
          : wide
          ? 40.0
          : 24.0;
      final headSize = wide
          ? 66.0
          : compact
          ? 34.0
          : 46.0;
      return DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xffc9e4f5),
              Color(0xffe2f0e8),
              Color(0xfff5efe2),
              _paper,
            ],
            stops: [0, .41, .76, 1],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            margin,
            wide ? 78 : 36,
            margin,
            wide ? 62 : 28,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'BPO 제안요청부터\n운영기업 선정까지',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _ink,
                        fontSize: headSize,
                        height: 1.12,
                        letterSpacing: -headSize * .035,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(height: wide ? 20 : 15),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Text(
                        compact
                            ? '여러 운영기업의 제안서를 받고,\n우리 회사의 기준으로 비교하세요.'
                            : '여러 운영기업의 제안서를 받고, 우리 회사의 기준으로 비교하세요.',
                        style: TextStyle(
                          color: _muted,
                          fontSize: wide ? 18 : 15,
                          height: 1.6,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  SizedBox(height: wide ? 26 : 19),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => widget.open('buyer', 'bidNew'),
                        style: FilledButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: _green,
                          minimumSize: const Size(48, 48),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 19,
                            vertical: 13,
                          ),
                        ),
                        icon: const Icon(Icons.arrow_forward, size: 17),
                        iconAlignment: IconAlignment.end,
                        label: const Text('제안 요청하기'),
                      ),
                      OutlinedButton(
                        onPressed: () => widget.open('operator', 'bids'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          backgroundColor: Colors.white.withValues(alpha: .68),
                          side: const BorderSide(color: Color(0xff9ebfb2)),
                          shape: const StadiumBorder(),
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 19,
                            vertical: 13,
                          ),
                        ),
                        child: const Text('참여할 입찰 찾기'),
                      ),
                    ],
                  ),
                  SizedBox(height: wide ? 24 : 18),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 690),
                      child: _Journey(
                        phase: phase,
                        replay: replay,
                        selection: selection,
                        select: _choosePhase,
                      ),
                    ),
                  ),
                  SizedBox(height: wide ? 29 : 22),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x172c5950),
                          blurRadius: 36,
                          offset: Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(
                        wide
                            ? 28
                            : compact
                            ? 14
                            : 22,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _BriefHeader(wide: wide),
                          const SizedBox(height: 17),
                          const Divider(height: 1, color: _line),
                          SizedBox(height: wide ? 21 : 12),
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 182,
                                  child: _Stages(
                                    phase: phase,
                                    wide: true,
                                    change: _choosePhase,
                                  ),
                                ),
                                const SizedBox(width: 30),
                                Expanded(child: _stageBody(context)),
                              ],
                            )
                          else ...[
                            _Stages(
                              phase: phase,
                              wide: false,
                              change: _choosePhase,
                            ),
                            const SizedBox(height: 17),
                            _stageBody(context),
                          ],
                          const SizedBox(height: 18),
                          _WalkthroughTrack(
                            clock: clock,
                            phase: phase,
                            playing: playing,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 2,
                            children: [
                              TextButton.icon(
                                onPressed: _playOrStop,
                                style: TextButton.styleFrom(
                                  foregroundColor: _green,
                                ),
                                icon: Icon(
                                  MediaQuery.disableAnimationsOf(context)
                                      ? Icons.skip_next_outlined
                                      : playing
                                      ? Icons.stop_circle_outlined
                                      : Icons.play_circle_outline,
                                  size: 18,
                                ),
                                label: Text(
                                  MediaQuery.disableAnimationsOf(context)
                                      ? phase == _steps.length - 1
                                            ? '처음 단계'
                                            : '다음 단계'
                                      : playing
                                      ? '흐름 정지'
                                      : '흐름 재생',
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _review,
                                style: TextButton.styleFrom(
                                  foregroundColor: _green,
                                ),
                                iconAlignment: IconAlignment.end,
                                icon: const Icon(Icons.arrow_forward, size: 17),
                                label: Text(
                                  widget.preview ? '예시 심사 열기' : '내 제안서 심사 열기',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: wide ? 54 : 32),
                  Listener(
                    onPointerDown: (_) {
                      if (playing) _showPhase(phase);
                    },
                    child: Focus(
                      canRequestFocus: false,
                      onFocusChange: (focused) {
                        if (focused && playing) _showPhase(phase);
                      },
                      child: const GuideVideo(topic: GuideTopic.flow),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _stageBody(BuildContext context) {
    final body = switch (phase) {
      0 => const _Inbox(),
      1 => _AiStage(paid: widget.paid, preview: widget.preview),
      _ => const _Review(),
    };
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 192),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (active) {
          if (active && playing) _showPhase(phase);
        },
        child: reduced
            ? body
            : ClipRect(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  reverseDuration: const Duration(milliseconds: 130),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(.025, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: AlignmentDirectional.topStart,
                    children: [
                      for (final child in previous)
                        ExcludeSemantics(
                          child: ExcludeFocus(
                            child: IgnorePointer(child: child),
                          ),
                        ),
                      ?current,
                    ],
                  ),
                  child: KeyedSubtree(
                    key: ValueKey((phase, selection)),
                    child: body,
                  ),
                ),
              ),
      ),
    );
  }
}

class _WalkthroughTrack extends StatelessWidget {
  const _WalkthroughTrack({
    required this.clock,
    required this.phase,
    required this.playing,
  });
  final Animation<double> clock;
  final int phase;
  final bool playing;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '심사 흐름',
    value: '${phase + 1}/${_steps.length} · ${_steps[phase]}',
    liveRegion: playing,
    child: ExcludeSemantics(
      child: AnimatedBuilder(
        animation: clock,
        builder: (context, _) => Row(
          children: [
            for (var i = 0; i < _steps.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: LinearProgressIndicator(
                  value: i < phase
                      ? 1
                      : i == phase
                      ? (playing ? clock.value : 1)
                      : 0,
                  minHeight: 3,
                  color: _green,
                  backgroundColor: _line,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _BriefHeader extends StatelessWidget {
  const _BriefHeader({required this.wide});
  final bool wide;
  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: wide ? 52 : 40,
          height: wide ? 52 : 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _mint,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.folder_open_outlined,
            color: _green,
            size: wide ? 29 : 23,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '예시 입찰',
                style: TextStyle(
                  color: _muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '고객센터 운영 사업자 심사',
                style: TextStyle(
                  color: _ink,
                  fontSize: wide ? 25 : 19,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (wide)
          const Text(
            '제출 2곳   ·   평가 항목 3개',
            style: TextStyle(color: _muted, fontSize: 14),
          ),
      ],
    );
  }
}

class _Stages extends StatelessWidget {
  const _Stages({
    required this.phase,
    required this.wide,
    required this.change,
  });
  final int phase;
  final bool wide;
  final ValueChanged<int> change;
  @override
  Widget build(BuildContext context) {
    Widget tab(int i) {
      final selected = phase == i;
      return Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? _mint : Colors.transparent,
          borderRadius: BorderRadius.circular(wide ? 9 : 7),
          child: InkWell(
            borderRadius: BorderRadius.circular(wide ? 9 : 7),
            onTap: () => change(i),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: wide ? 48 : 44),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: wide ? 12 : 5,
                  vertical: 6,
                ),
                child: wide
                    ? Row(
                        children: [
                          Icon(
                            _icons[i],
                            size: 19,
                            color: selected ? _green : _muted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _steps[i],
                              style: TextStyle(
                                color: selected ? _green : _muted,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Center(
                        child: Text(
                          _steps[i],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: selected ? _green : _muted,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontSize: 13,
                            height: 1.3,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
    }

    return wide
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (var i = 0; i < _steps.length; i++) tab(i)],
          )
        : Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xfff2f6f3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                for (var i = 0; i < _steps.length; i++) Expanded(child: tab(i)),
              ],
            ),
          );
  }
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: _ink,
        height: 1.4,
      ),
    ),
  );
}

class _Inbox extends StatelessWidget {
  const _Inbox();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _PanelTitle('제출된 제안서'),
      for (final (index, offer) in _proposals.indexed)
        _StageReveal(
          builder: (context, progress, child) {
            final arrived = Curves.easeOutCubic.transform(
              ((progress - index * .17) / (1 - index * .17)).clamp(0.0, 1.0),
            );
            return Transform.translate(
              offset: Offset((1 - arrived) * 14, 0),
              child: Opacity(opacity: .72 + .28 * arrived, child: child),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 4,
              spacing: 12,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      offer.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _ink,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      offer.file,
                      style: const TextStyle(color: _muted, fontSize: 13),
                    ),
                  ],
                ),
                Text(
                  offer.price,
                  style: const TextStyle(
                    color: _green,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _AiStage extends StatelessWidget {
  const _AiStage({this.paid, required this.preview});
  final VoidCallback? paid;
  final bool preview;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _PanelTitle('AI 예비 점수 · 분석 전'),
      const Text(
        '제안을 분석하면 각 평가 항목에 예비 점수와 제안서 근거가 함께 표시됩니다.',
        style: TextStyle(color: _muted, height: 1.6),
      ),
      const SizedBox(height: 10),
      _StageReveal(
        builder: (context, progress, _) => ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Row(
            children: [
              for (final (index, criterion) in _criteria.indexed)
                Expanded(
                  flex: criterion.$2,
                  child: Padding(
                    padding: EdgeInsets.only(right: index == 2 ? 0 : 2),
                    child: ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: ((progress - index * .2) / .6).clamp(0.0, 1.0),
                        minHeight: 8,
                        color: const [
                          _green,
                          Color(0xff43a483),
                          Color(0xff95cab1),
                        ][index],
                        backgroundColor: _line,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 7,
        runSpacing: 5,
        children: [
          for (final c in _criteria)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                border: Border.all(color: _line),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${c.$1} · ${c.$2}점',
                style: const TextStyle(color: _ink, fontSize: 13),
              ),
            ),
        ],
      ),
      if (paid != null) ...[
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: paid,
          style: TextButton.styleFrom(foregroundColor: _green),
          icon: const Icon(Icons.manage_search_outlined, size: 17),
          label: Text(preview ? '업무 구독 기능 체험' : '업무 구독 기능 보기'),
        ),
      ],
    ],
  );
}

class _Review extends StatelessWidget {
  const _Review();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _PanelTitle('심사위원 최종 점수'),
      for (final offer in _proposals)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      offer.name,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${offer.scores.reduce((a, b) => a + b)} / 100',
                    style: const TextStyle(
                      color: _green,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _StageReveal(
                builder: (context, progress, _) => LinearProgressIndicator(
                  value:
                      Curves.easeOutCubic.transform(progress) *
                      offer.scores.reduce((a, b) => a + b) /
                      100,
                  minHeight: 6,
                  color: _green,
                  backgroundColor: _mint,
                  borderRadius: BorderRadius.circular(4),
                  semanticsLabel: '${offer.name} 최종 점수',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  for (var i = 0; i < _criteria.length; i++)
                    '${_criteria[i].$1} ${offer.scores[i]}점',
                ].join(' · '),
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
        ),
    ],
  );
}

class _StageReveal extends StatelessWidget {
  const _StageReveal({required this.builder, this.child});
  final ValueWidgetBuilder<double> builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return builder(context, 1, child);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 540),
      builder: builder,
      child: child,
    );
  }
}

class _Journey extends StatefulWidget {
  const _Journey({
    required this.phase,
    required this.replay,
    required this.selection,
    required this.select,
  });
  final int phase, replay, selection;
  final ValueChanged<int> select;
  @override
  State<_Journey> createState() => _JourneyState();
}

class _JourneyState extends State<_Journey>
    with SingleTickerProviderStateMixin {
  late final AnimationController movement = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool started = false;
  int? replayPhase;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      movement.value = 1;
      started = true;
    } else if (!started) {
      started = true;
      movement.forward();
    }
  }

  @override
  void didUpdateWidget(_Journey oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.replay == widget.replay &&
        oldWidget.phase == widget.phase &&
        oldWidget.selection == widget.selection) {
      return;
    }
    replayPhase = oldWidget.replay != widget.replay ? null : widget.phase;
    if (MediaQuery.disableAnimationsOf(context)) {
      movement.value = 1;
      return;
    }
    movement.duration = Duration(
      milliseconds: replayPhase == null ? 2400 : 780,
    );
    movement.forward(from: 0);
  }

  @override
  void dispose() {
    movement.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 450;
      return Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: compact ? 82 : 104,
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _JourneyArt(
                    movement: movement,
                    replayPhase: replayPhase,
                  ),
                  isComplex: true,
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, label) in [
                'PDF 제안서 2건',
                'AI 평가기준 3개',
                '예시 심사 88·85점',
              ].indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: widget.phase == i,
                    label: '$label, ${_steps[i]} 단계 보기',
                    excludeSemantics: true,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => widget.select(i),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            1,
                            compact ? 78 : 100,
                            1,
                            7,
                          ),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: widget.phase == i ? _green : _ink,
                              fontSize: compact ? 12 : 14,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}

// The two documents stay on the board. Their travelling copy links evidence,
// rubric and review while the underlying labels remain available throughout.
class _JourneyArt extends CustomPainter {
  _JourneyArt({required this.movement, required this.replayPhase})
    : super(repaint: movement);
  final Animation<double> movement;
  final int? replayPhase;

  double _section(int phase, double from, double to) {
    if (replayPhase != null && replayPhase != phase) return 1;
    final x = replayPhase == null
        ? ((movement.value - from) / (to - from))
        : movement.value;
    return x.clamp(0.0, 1.0);
  }

  Paint _paint(Color c) => Paint()..color = c;
  void _round(Canvas c, Rect rect, double radius, Color color) => c.drawRRect(
    RRect.fromRectAndRadius(rect, Radius.circular(radius)),
    _paint(color),
  );
  void _stroke(Canvas c, Offset from, Offset to, Color color, double weight) {
    c.drawLine(
      from,
      to,
      Paint()
        ..color = color
        ..strokeWidth = weight
        ..strokeCap = StrokeCap.round,
    );
  }

  void _card(Canvas c, Rect rect, Color fill, double radius) {
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    c.drawShadow(Path()..addRRect(shape), const Color(0x30335e4c), 3, false);
    c.drawRRect(shape, _paint(fill));
    c.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color(0xff98b6ac),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final xs = [for (var i = 0; i < 3; i++) size.width * (1 + 2 * i) / 6];
    final scale = (size.width / 400).clamp(.66, 1.12).toDouble();
    final center = size.height * .53;
    final from = _section(0, 0, .34),
        scan = _section(1, .32, .70),
        grade = _section(2, .65, 1);
    final firstLink = _section(1, .18, .48), secondLink = _section(2, .52, .82);
    for (var i = 0; i < 2; i++) {
      final p = i == 0 ? firstLink : secondLink;
      final a = Offset(xs[i] + 34 * scale, center),
          b = Offset(xs[i + 1] - 36 * scale, center);
      _stroke(canvas, a, b, const Color(0xffb0c8bf), 1.8);
      final tip = Offset.lerp(a, b, Curves.easeInOutCubic.transform(p))!;
      _stroke(canvas, a, tip, _green, 2.2);
      if (p > 0 && p < 1) {
        canvas.save();
        canvas.translate(tip.dx, tip.dy);
        canvas.rotate(-.15);
        _round(
          canvas,
          Rect.fromCenter(
            center: Offset.zero,
            width: 11 * scale,
            height: 14 * scale,
          ),
          2,
          _green,
        );
        _stroke(
          canvas,
          Offset(-2 * scale, -2 * scale),
          Offset(2 * scale, -2 * scale),
          Colors.white,
          1,
        );
        canvas.restore();
      }
    }
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(xs[i], center);
      canvas.scale(scale);
      switch (i) {
        case 0:
          _dossiers(canvas, from);
        case 1:
          _rubric(canvas, scan);
        case 2:
          _scorecard(canvas, grade);
      }
      canvas.restore();
    }
  }

  void _dossiers(Canvas c, double progress) {
    final t = Curves.easeOutCubic.transform(progress);
    c.save();
    c.translate(-7 - (1 - t) * 18, -3 - (1 - t) * 4);
    c.rotate(-.18 - (1 - t) * .09);
    _card(c, const Rect.fromLTWH(-19, -27, 41, 53), const Color(0xffa4dfcc), 4);
    c.restore();
    c.save();
    c.translate(5 - (1 - t) * 26, 3 - (1 - t) * 12);
    c.rotate((1 - t) * .18 + .04);
    _card(c, const Rect.fromLTWH(-22, -28, 44, 56), Colors.white, 5);
    final fold = Path()
      ..moveTo(11, -27)
      ..lineTo(21, -17)
      ..lineTo(11, -17)
      ..close();
    c.drawPath(fold, _paint(const Color(0xffd7efe4)));
    _round(c, const Rect.fromLTWH(-14, -16, 14, 6), 2, _green);
    for (var i = 0; i < 3; i++) {
      _stroke(
        c,
        Offset(-14, -2 + 7.0 * i),
        Offset(i == 2 ? 3 : 13, -2 + 7.0 * i),
        const Color(0xff8aa89d),
        2,
      );
    }
    c.restore();
  }

  void _rubric(Canvas c, double t) {
    _card(c, const Rect.fromLTWH(-29, -23, 58, 49), const Color(0xff183c32), 7);
    for (var i = 0; i < 3; i++) {
      final cy = -12 + i * 12.0;
      final reached = t > (i + .35) / 3;
      c.drawCircle(
        Offset(-18, cy),
        2.7,
        _paint(reached ? const Color(0xff83efd0) : const Color(0xff7b958a)),
      );
      _stroke(
        c,
        Offset(-9, cy),
        Offset(17 - i * 3, cy),
        reached ? const Color(0xffd7f0e5) : const Color(0xff9bada5),
        2.6,
      );
    }
    if (t > 0 && t < 1) {
      final cy = -19 + t * 40;
      _round(c, Rect.fromLTWH(-26, cy - 4, 52, 7), 2, const Color(0x4865efc5));
      _stroke(c, Offset(-25, cy), Offset(25, cy), const Color(0xff75f7c4), 1.6);
    }
  }

  void _scorecard(Canvas c, double progress) {
    _card(c, const Rect.fromLTWH(-34, -23, 68, 49), Colors.white, 6);
    _round(c, const Rect.fromLTWH(-25, -14, 19, 4), 2, const Color(0xff90b2a2));
    for (var i = 0; i < _proposals.length; i++) {
      final y = -2 + i * 11.0;
      final t = Curves.easeOutCubic.transform(
        ((progress - i * .15) / (1 - i * .15)).clamp(0.0, 1.0),
      );
      final total = _proposals[i].scores.reduce((a, b) => a + b);
      _round(c, Rect.fromLTWH(-25, y, 49, 5), 2, const Color(0xffdcebe2));
      if (t > 0) {
        _round(
          c,
          Rect.fromLTWH(-25, y, 49 * total / 100 * t, 5),
          2,
          i == 0 ? _green : const Color(0xff55af91),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_JourneyArt old) =>
      old.replayPhase != replayPhase || old.movement != movement;
}
