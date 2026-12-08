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

  void _showPhase(int value) {
    clock.stop();
    setState(() {
      playing = false;
      phase = value;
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
                  SizedBox(height: wide ? 58 : 32),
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
                                    change: _showPhase,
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
                              change: _showPhase,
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
                  child: KeyedSubtree(key: ValueKey(phase), child: body),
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
      for (final offer in _proposals)
        Padding(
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
              LinearProgressIndicator(
                value: offer.scores.reduce((a, b) => a + b) / 100,
                minHeight: 6,
                color: _green,
                backgroundColor: _mint,
                borderRadius: BorderRadius.circular(4),
                semanticsLabel: '${offer.name} 최종 점수',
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
