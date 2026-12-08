import 'package:flutter/material.dart';

const _ink = Color(0xff241a3b);
const _muted = Color(0xff574a68);
const _accent = Color(0xff5b399b);
const _accentDark = Color(0xff48277f);
const _lilac = Color(0xffefe7fa);
const _warmWhite = Color(0xfffffdf9);
const _line = Color(0xffded4ee);
const _ease = Cubic(.16, 1, .30, 1);

typedef _Task = ({String title, String detail, String route, IconData icon});

const _buyerTasks = <_Task>[
  (
    title: '제안 요청 작성',
    detail: '운영 조건과 평가 기준을 정해 운영기업에 제안을 요청하세요.',
    route: 'bidNew',
    icon: Icons.edit_document,
  ),
  (
    title: '운영기업 찾기',
    detail: '분야별 운영 경험과 수행 사례를 살펴보세요.',
    route: 'directory',
    icon: Icons.search_rounded,
  ),
  (
    title: '제안서 심사',
    detail: '평가 항목별 점수와 제안서 근거를 비교하세요.',
    route: 'review',
    icon: Icons.fact_check_outlined,
  ),
];

const _operatorTasks = <_Task>[
  (
    title: '입찰공고 보기',
    detail: '새 공고와 초대받은 입찰을 확인하고 제안서를 준비하세요.',
    route: 'bids',
    icon: Icons.assignment_outlined,
  ),
  (
    title: '주력분야 검증',
    detail: '우리 회사의 주요 분야와 수행 실적을 등록하세요.',
    route: 'specialty',
    icon: Icons.verified_outlined,
  ),
  (
    title: '우리 회사 홍보',
    detail: '운영 프로필과 대표 사례를 관리하세요.',
    route: 'directory',
    icon: Icons.campaign_outlined,
  ),
];

class BoardLanding extends StatefulWidget {
  const BoardLanding({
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
  State<BoardLanding> createState() => _BoardLandingState();
}

class _BoardLandingState extends State<BoardLanding>
    with SingleTickerProviderStateMixin {
  late final _arrival = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );
  bool _started = false;
  bool _buyer = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _arrival.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      _arrival.forward();
    }
  }

  @override
  void dispose() {
    _arrival.dispose();
    super.dispose();
  }

  String get _role => _buyer ? 'buyer' : 'operator';
  String get _roleName => _buyer ? '사용기업' : '운영기업';

  void _openTask(_Task task) {
    final target = widget.preview && _buyer && task.route == 'review'
        ? 'bidOpen:preview-rfp-review'
        : task.route;
    widget.open(_role, target);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfff8f1fa), Color(0xffece3f9)],
        ),
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: LayoutBuilder(
            builder: (context, frame) {
              final wide = frame.maxWidth >= 870;
              final intro = _intro(wide, reduced);
              final board = _offset(
                begin: const Offset(0, 15),
                interval: const Interval(0, .83, curve: _ease),
                child: _board(reduced),
              );
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 35 : 17,
                  wide ? 76 : 30,
                  wide ? 35 : 17,
                  wide ? 84 : 35,
                ),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(flex: 8, child: intro),
                          const SizedBox(width: 40),
                          Expanded(flex: 11, child: board),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [intro, const SizedBox(height: 25), board],
                      ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _intro(bool wide, bool reduced) {
    final textTheme = Theme.of(context).textTheme;
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 150);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = wide ? (box.maxWidth / 5.6).clamp(43.0, 65.0) : 39.0;
              return Text(
                '입찰 업무를\n한 보드에서',
                style: textTheme.displaySmall?.copyWith(
                  color: _ink,
                  fontSize: size,
                  height: 1.12,
                  letterSpacing: -size * .03,
                  fontWeight: FontWeight.w700,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          '제안을 요청하거나 입찰에 참여할 때, 우리 회사에 필요한 업무부터 시작하세요.',
          style: TextStyle(color: _muted, fontSize: 16, height: 1.6),
        ),
        SizedBox(height: wide ? 23 : 17),
        Semantics(
          label: '기업 역할',
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('사용기업')),
              ButtonSegment(value: false, label: Text('운영기업')),
            ],
            selected: {_buyer},
            onSelectionChanged: (selected) {
              setState(() => _buyer = selected.single);
            },
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(Size(90, 48)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? _accent
                    : _warmWhite,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.selected) ? Colors.white : _ink,
              ),
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (!states.contains(WidgetState.focused) &&
                    !states.contains(WidgetState.hovered)) {
                  return null;
                }
                return states.contains(WidgetState.selected)
                    ? Colors.white.withValues(alpha: .22)
                    : const Color(0xffe6d9fb);
              }),
              side: const WidgetStatePropertyAll(BorderSide(color: _line)),
              shape: const WidgetStatePropertyAll(StadiumBorder()),
              animationDuration: duration,
            ),
          ),
        ),
        const SizedBox(height: 15),
        Wrap(
          spacing: 10,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () => widget.onboard(_buyer),
              style: FilledButton.styleFrom(
                backgroundColor: _ink,
                foregroundColor: Colors.white,
                minimumSize: const Size(44, 49),
                animationDuration: duration,
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              label: Text('$_roleName 시작 가이드'),
            ),
            TextButton(
              onPressed: widget.paid ?? () => widget.open(_role, 'billing'),
              style: TextButton.styleFrom(
                foregroundColor: _accentDark,
                minimumSize: const Size(44, 48),
                animationDuration: duration,
              ),
              child: Text(widget.preview ? '유료 기능 체험' : '유료 서비스 보기'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _board(bool reduced) {
    final tasks = _buyer ? _buyerTasks : _operatorTasks;
    final body = _taskTiles(tasks, reduced);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _warmWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x273f295f),
            offset: Offset(0, 17),
            blurRadius: 38,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(3, 3, 3, 12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      '업무 바로가기',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    _roleName,
                    style: const TextStyle(
                      color: _accentDark,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Semantics(
              liveRegion: true,
              child: reduced
                  ? body
                  : ClipRect(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        switchInCurve: _ease,
                        layoutBuilder: (current, _) =>
                            current ?? const SizedBox.shrink(),
                        transitionBuilder: (child, animation) =>
                            SlideTransition(
                              position: Tween(
                                begin: Offset(
                                  child.key == const ValueKey(true)
                                      ? -.045
                                      : .045,
                                  0,
                                ),
                                end: Offset.zero,
                              ).animate(animation),
                              child: FadeTransition(
                                opacity: Tween(
                                  begin: .76,
                                  end: 1.0,
                                ).animate(animation),
                                child: child,
                              ),
                            ),
                        child: body,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _taskTiles(List<_Task> tasks, bool reduced) {
    final featured = _offset(
      begin: const Offset(0, 12),
      interval: const Interval(.08, .74, curve: _ease),
      child: _BoardTile(
        key: ValueKey(tasks[0].route),
        task: tasks[0],
        featured: true,
        reduced: reduced,
        open: () => _openTask(tasks[0]),
      ),
    );
    final supporting = [
      for (var i = 1; i < tasks.length; i++)
        _offset(
          begin: Offset(i.isOdd ? -9 : 9, 13),
          interval: Interval(.22 + i * .08, 1, curve: _ease),
          child: _BoardTile(
            key: ValueKey(tasks[i].route),
            task: tasks[i],
            featured: false,
            reduced: reduced,
            open: () => _openTask(tasks[i]),
          ),
        ),
    ];
    return Column(
      key: ValueKey(_buyer),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        featured,
        const SizedBox(height: 9),
        LayoutBuilder(
          builder: (context, box) {
            final sideBySide =
                box.maxWidth >= 340 &&
                MediaQuery.textScalerOf(context).scale(16) <= 20;
            if (!sideBySide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  supporting[0],
                  const SizedBox(height: 8),
                  supporting[1],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: supporting[0]),
                const SizedBox(width: 9),
                Expanded(child: supporting[1]),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _offset({
    required Offset begin,
    required Curve interval,
    required Widget child,
  }) => AnimatedBuilder(
    animation: _arrival,
    child: child,
    builder: (context, child) => Transform.translate(
      offset: begin * (1 - interval.transform(_arrival.value)),
      child: child,
    ),
  );
}

class _BoardTile extends StatefulWidget {
  const _BoardTile({
    super.key,
    required this.task,
    required this.featured,
    required this.reduced,
    required this.open,
  });

  final _Task task;
  final bool featured, reduced;
  final VoidCallback open;

  @override
  State<_BoardTile> createState() => _BoardTileState();
}

class _BoardTileState extends State<_BoardTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final highlighted = _hovered || _focused;
    final transition = widget.reduced
        ? Duration.zero
        : const Duration(milliseconds: 130);
    final title = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: _ink,
      fontWeight: FontWeight.w700,
      fontSize: widget.featured ? 19 : 16,
      height: 1.35,
    );
    return AnimatedContainer(
      duration: transition,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: highlighted
            ? const Color(0xffe8dbfb)
            : widget.featured
            ? _lilac
            : const Color(0xfffaf7ff),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _focused ? _accent : _line.withValues(alpha: .74),
          width: 2,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.open,
          onHover: (value) => setState(() => _hovered = value),
          onFocusChange: (value) => setState(() => _focused = value),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: EdgeInsets.all(widget.featured ? 16 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(task.icon, size: 22, color: _accent),
                    const Spacer(),
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: 0,
                        end: !widget.reduced && highlighted ? 4 : 0,
                      ),
                      duration: transition,
                      curve: Curves.easeOutCubic,
                      builder: (context, shift, child) => Transform.translate(
                        offset: Offset(shift, 0),
                        child: child,
                      ),
                      child: const Icon(
                        Icons.arrow_outward_rounded,
                        size: 18,
                        color: _accentDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(task.title, style: title),
                const SizedBox(height: 4),
                Text(
                  task.detail,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 13,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
