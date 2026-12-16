part of 'dashboard.dart';

typedef _ChartPoint = ({int year, double? value});

enum _TrendKind {
  revenue([Color(0xFFABBFDE), Color(0xFF5278BC), Color(0xFF2860D1)]),
  operatingProfit([Color(0xFFA1C0C3), Color(0xFF468884), Color(0xFF14766B)]);

  const _TrendKind(this.palette);
  final List<Color> palette;
}

const _declineBar = Color(0xFFB96550);
const _riseAccent = Color(0xFF1358B6);
const _declineAccent = Color(0xFF933D32);

class _CompanyTrendChart extends StatefulWidget {
  const _CompanyTrendChart({
    required this.title,
    required this.data,
    required this.kind,
    this.compact = false,
    this.immediate = false,
    this.wholeNumbers = false,
  });

  final String title;
  final List<_ChartPoint> data;
  final _TrendKind kind;
  final bool compact;
  final bool immediate;
  final bool wholeNumbers;

  @override
  State<_CompanyTrendChart> createState() => _CompanyTrendChartState();
}

class _CompanyTrendChartState extends State<_CompanyTrendChart>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 640),
  );
  ScrollPosition? _position;
  int? _selectedYear;
  bool _canAnimate = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _canAnimate = TickerMode.valuesOf(context).enabled;
    if (widget.immediate || MediaQuery.disableAnimationsOf(context)) {
      _stopWatching();
      _entrance.value = 1;
      return;
    }
    if (!_entrance.isDismissed || _entrance.isAnimating) return;
    final position = Scrollable.maybeOf(context)?.position;
    if (_position != position) {
      _stopWatching();
      _position = position;
      position?.addListener(_showIfVisible);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showIfVisible();
    });
  }

  void _showIfVisible() {
    if (!_canAnimate || !_entrance.isDismissed || _entrance.isAnimating) return;
    final position = _position;
    if (position != null) {
      final chart = context.findRenderObject();
      if (chart is! RenderBox ||
          !chart.hasSize ||
          !position.hasViewportDimension) {
        return;
      }
      final viewport = RenderAbstractViewport.maybeOf(chart);
      if (viewport == null) return;
      final top = viewport.getOffsetToReveal(chart, 0).offset;
      final visibleEnd = position.pixels + position.viewportDimension;
      if (top + math.min(118, chart.size.height / 2) > visibleEnd ||
          top + chart.size.height <= position.pixels) {
        return;
      }
    }
    _stopWatching();
    _entrance.forward();
  }

  void _stopWatching() {
    _position?.removeListener(_showIfVisible);
    _position = null;
  }

  @override
  void dispose() {
    _stopWatching();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final compact = widget.compact;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final limits = _ChartLimits(data);
    final plotHeight = compact ? 88.0 : 152.0;
    const plotTop = 24.0;
    final yearLabelTop = plotTop + plotHeight + (limits.low < 0 ? 26 : 9);
    double project(double value) =>
        plotTop +
        (limits.high - value) / (limits.high - limits.low) * plotHeight;
    final requested = data.indexWhere((point) => point.year == _selectedYear);
    final active = requested < 0 ? data.length - 1 : requested;
    final activePoint = data[active];
    final change = _yearOverYear(data, active);
    final accent = (change ?? 0) < 0 ? _declineAccent : _riseAccent;
    final hasGroupedTicks =
        widget.wholeNumbers &&
        limits.ticks.any((tick) => tick.abs().round() >= 1000);
    final tickWidth = hasGroupedTicks ? 56.0 : 30.0;
    final chartInset = tickWidth + 6;

    return Container(
      decoration: widget.immediate ? null : summaryCard(),
      padding: EdgeInsets.all(compact ? 9 : 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            spacing: 6,
            children: [
              Text(
                widget.title,
                style: TextStyle(
                  color: summaryText,
                  fontSize: compact ? 14 : 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
              Tooltip(
                message: change == null ? '선택한 연도' : '전년 대비',
                child: _Badge(
                  _changeLabel(activePoint.year, change),
                  foreground: accent,
                  background: Color.alphaBlend(
                    accent.withValues(alpha: .08),
                    paper,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            '단위: 억 원',
            style: TextStyle(color: summarySecondary, fontSize: 11),
          ),
          SizedBox(
            height: yearLabelTop + 20,
            child: Stack(
              children: [
                for (final tick in limits.ticks) ...[
                  Positioned(
                    top: project(tick),
                    left: chartInset,
                    right: 0,
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: tick == 0
                          ? const Color(0xFFC4D1E1)
                          : summaryBorder,
                    ),
                  ),
                  Positioned(
                    top: project(tick) - 7,
                    left: 0,
                    width: tickWidth,
                    child: Text(
                      widget.wholeNumbers
                          ? summaryWholeNumber(tick)
                          : summaryNumber(tick),
                      style: const TextStyle(
                        color: summarySecondary,
                        fontSize: 10,
                      ),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                    ),
                  ),
                ],
                Positioned.fill(
                  left: chartInset,
                  child: Row(
                    children: [
                      for (final (index, point) in data.indexed)
                        Expanded(
                          child: _ChartColumn(
                            point: point,
                            zeroY: project(0),
                            barY: project(point.value ?? 0),
                            labelY: yearLabelTop,
                            front:
                                widget.kind == _TrendKind.operatingProfit &&
                                    index == data.length - 1 &&
                                    (_yearOverYear(data, index) ?? 0) < 0
                                ? _declineBar
                                : widget.kind.palette[3 - data.length + index],
                            accent: accent,
                            selected: index == active,
                            compact: compact,
                            wholeNumbers: widget.wholeNumbers,
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 175),
                            progress: _entrance,
                            delay: index * .105,
                            onSelect: () =>
                                setState(() => _selectedYear = point.year),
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

  static double? _yearOverYear(List<_ChartPoint> data, int index) {
    if (index == 0) return null;
    final current = data[index];
    final previous = data[index - 1];
    final value = current.value;
    final baseline = previous.value;
    if (current.year != previous.year + 1 ||
        value == null ||
        baseline == null ||
        baseline == 0) {
      return null;
    }
    return (value - baseline) / baseline.abs() * 100;
  }

  String _changeLabel(int year, double? change) {
    if (change == null) return '$year년';
    final sign = change > 0
        ? '+'
        : change < 0
        ? '−'
        : '';
    final amount = change.abs();
    return '$year년 · $sign${widget.wholeNumbers ? summaryWholeNumber(amount) : amount.toStringAsFixed(2)}%';
  }
}

class _ChartLimits {
  _ChartLimits(List<_ChartPoint> data)
    : positive = data.fold<double>(
        0,
        (peak, point) => math.max(peak, point.value ?? 0),
      ),
      negative = data.fold<double>(
        0,
        (depth, point) => math.min(depth, point.value ?? 0),
      );

  final double positive;
  final double negative;

  double get high => positive > 0
      ? _niceCeiling(positive)
      : negative < 0
      ? 0
      : 1;
  double get low => negative < 0 ? -_niceCeiling(negative.abs()) : 0;

  List<double> get ticks => [
    high,
    low < 0 && high > 0 ? 0 : (high + low) / 2,
    low,
  ];

  static double _niceCeiling(double value) {
    final place = math
        .pow(10, (math.log(value) / math.ln10).floor())
        .toDouble();
    const steps = [1, 2, 4, 5, 8, 10];
    final normalized = value / place;
    return steps.firstWhere((step) => normalized <= step) * place;
  }
}

class _ChartColumn extends StatelessWidget {
  const _ChartColumn({
    required this.point,
    required this.zeroY,
    required this.barY,
    required this.labelY,
    required this.front,
    required this.accent,
    required this.selected,
    required this.compact,
    required this.wholeNumbers,
    required this.duration,
    required this.progress,
    required this.delay,
    required this.onSelect,
  });

  final _ChartPoint point;
  final double zeroY;
  final double barY;
  final double labelY;
  final Color front;
  final Color accent;
  final bool selected;
  final bool compact;
  final bool wholeNumbers;
  final Duration duration;
  final Animation<double> progress;
  final double delay;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final value = point.value;
    final label = value == null
        ? '미확인'
        : wholeNumbers
        ? summaryWholeNumber(value)
        : summaryNumber(value);
    final radius = BorderRadius.circular(8);

    return Semantics(
      button: true,
      selected: selected,
      label: '${point.year}년 ${value == null ? label : '$label억 원'}',
      onTap: onSelect,
      excludeSemantics: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            bottom: 0,
            left: 3,
            right: 3,
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: selected
                    ? accent.withValues(alpha: .045)
                    : Colors.transparent,
                borderRadius: radius,
                border: Border.all(
                  color: selected
                      ? accent.withValues(alpha: .23)
                      : Colors.transparent,
                ),
              ),
            ),
          ),
          if (value != null && zeroY != barY)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: progress,
                builder: (context, _) {
                  final phase = Interval(
                    delay,
                    .82 + delay * .85,
                    curve: Curves.easeOutCubic,
                  );
                  final shownY =
                      zeroY + (barY - zeroY) * phase.transform(progress.value);
                  return CustomPaint(
                    painter: _BarFaces(
                      zeroY: zeroY,
                      tipY: shownY,
                      front: front,
                      compact: compact,
                    ),
                  );
                },
              ),
            ),
          Positioned(
            top: value != null && value < 0
                ? barY + 3
                : barY - (compact ? 22 : 24),
            left: 0,
            right: 0,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: TextStyle(
                color: selected ? accent : summaryText,
                fontSize: compact ? 12 : 14,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
              ),
            ),
          ),
          Positioned(
            top: labelY,
            left: 0,
            right: 0,
            child: Text(
              '${point.year}',
              textAlign: TextAlign.center,
              maxLines: 1,
              style: TextStyle(
                color: selected ? accent : summarySecondary,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onSelect,
                excludeFromSemantics: true,
                borderRadius: radius,
                focusColor: const Color(0x192563EB),
                hoverColor: const Color(0x0A2563EB),
                highlightColor: const Color(0x142563EB),
                splashFactory: NoSplash.splashFactory,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarFaces extends CustomPainter {
  const _BarFaces({
    required this.zeroY,
    required this.tipY,
    required this.front,
    required this.compact,
  });

  final double zeroY;
  final double tipY;
  final Color front;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final height = (zeroY - tipY).abs();
    if (height < .5 || size.width < 12) return;

    final width = math.min(compact ? 80.0 : 86.0, size.width * .59);
    final depth = math.min(compact ? 8.0 : 10.0, width * .17);
    final lift = math.min(depth * .6, height * .5);
    final left = (size.width - width - depth) / 2;
    final right = left + width;
    final top = math.min(zeroY, tipY);
    final bottom = math.max(zeroY, tipY);
    final shade = Color.lerp(front, navy, .44)!;
    final light = Color.lerp(front, paper, .31)!;

    canvas.drawOval(
      Rect.fromLTWH(left + 2, bottom - 2, width + depth, 6),
      Paint()
        ..color = shade.withValues(alpha: .17)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(
      Path()
        ..moveTo(right, top)
        ..lineTo(right + depth, top - lift)
        ..lineTo(right + depth, bottom - lift)
        ..lineTo(right, bottom)
        ..close(),
      Paint()..color = shade,
    );
    canvas.drawRect(
      Rect.fromLTRB(left, top, right, bottom),
      Paint()..color = front,
    );
    canvas.drawPath(
      Path()
        ..moveTo(left, top)
        ..lineTo(left + depth, top - lift)
        ..lineTo(right + depth, top - lift)
        ..lineTo(right, top)
        ..close(),
      Paint()..color = light,
    );
  }

  @override
  bool shouldRepaint(covariant _BarFaces previous) =>
      zeroY != previous.zeroY ||
      tipY != previous.tipY ||
      front != previous.front ||
      compact != previous.compact;
}
