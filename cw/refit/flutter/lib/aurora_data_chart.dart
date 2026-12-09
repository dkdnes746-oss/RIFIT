import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'aurora_style.dart';

typedef AuroraChartRow = ({String label, num? value});

/// The front faces share a zero baseline and a fixed 0–100 scale. The
/// projected top and end faces add depth without changing the encoded length.
class AuroraDataChart extends StatefulWidget {
  const AuroraDataChart({
    super.key,
    required this.title,
    required this.rows,
    required this.unit,
    this.controls,
    this.caption,
    this.missing = '미확인',
    this.cool = false,
  });

  final String title, unit, missing;
  final String? caption;
  final List<AuroraChartRow> rows;
  final Widget? controls;
  final bool cool;

  @override
  State<AuroraDataChart> createState() => _AuroraDataChartState();
}

class _AuroraDataChartState extends State<AuroraDataChart> {
  static const pageSize = 5;
  int _page = 0;

  @override
  void didUpdateWidget(AuroraDataChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    _page = math.min(_page, math.max(0, (widget.rows.length - 1) ~/ pageSize));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const ink = AuroraStyle.ink;
    const detail = AuroraStyle.muted;
    final pages = (widget.rows.length / pageSize).ceil();
    final visible = widget.rows.skip(_page * pageSize).take(pageSize);
    final valueStyle = theme.textTheme.labelLarge?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
      color: ink,
      fontWeight: FontWeight.w700,
    );
    final captionStyle = theme.textTheme.bodySmall?.copyWith(color: detail);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfff7f7ff), Color(0xffeff3ff), Color(0xffeef7fa)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xffcfd3ea)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          if (widget.caption case final caption?) ...[
            const SizedBox(height: 4),
            Text(caption, style: captionStyle),
          ],
          if (widget.controls case final controls?) ...[
            const SizedBox(height: 8),
            controls,
          ],
          const SizedBox(height: 12),
          for (final item in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Builder(
                builder: (context) {
                  final amount = item.value;
                  final valid =
                      amount != null &&
                      amount.isFinite &&
                      amount >= 0 &&
                      amount <= 100;
                  final number = valid
                      ? '${amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toString()}${widget.unit}'
                      : widget.missing;
                  return Semantics(
                    label: '${item.label}, $number',
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                number,
                                style: valid ? valueStyle : captionStyle,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            height: 20,
                            child: CustomPaint(
                              painter: _PrismBar(
                                value: valid ? amount.toDouble() : null,
                                cool: widget.cool,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final mark in ['0', '50', '100'])
                  Text(
                    '$mark${widget.unit}',
                    style: captionStyle?.copyWith(
                      fontSize: 11,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
          if (pages > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: '이전 항목',
                  onPressed: _page == 0 ? null : () => setState(() => _page--),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${_page + 1} / $pages', style: valueStyle),
                IconButton(
                  tooltip: '다음 항목',
                  onPressed: _page + 1 >= pages
                      ? null
                      : () => setState(() => _page++),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PrismBar extends CustomPainter {
  const _PrismBar({required this.value, required this.cool});
  final double? value;
  final bool cool;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 6) return;
    const depth = Offset(6, -4);
    final width = size.width - depth.dx;
    const top = 8.0, bottom = 18.0;
    final grid = Paint()
      ..color = const Color(0xffc6cbdf)
      ..strokeWidth = 1;
    for (final mark in [0.0, .25, .5, .75, 1.0]) {
      final x = width * mark;
      canvas.drawLine(Offset(x, 5), Offset(x, bottom + 1), grid);
    }
    canvas.drawLine(const Offset(0, bottom), Offset(width, bottom), grid);
    if (value == null || value! <= 0) return;
    final end = width * value! / 100;
    final a = const Offset(0, top),
        b = Offset(end, top),
        c = Offset(end, bottom),
        d = const Offset(0, bottom);
    final front = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..lineTo(d.dx, d.dy)
      ..close();
    final frontShade = LinearGradient(
      colors: cool
          ? const [Color(0xff236e81), Color(0xff4195a7)]
          : const [Color(0xff4936aa), Color(0xff8073d0)],
    );
    canvas.drawPath(
      front,
      Paint()
        ..shader = frontShade.createShader(Rect.fromLTRB(0, top, end, bottom)),
    );
    void face(List<Offset> points, Color color) {
      final path = Path()..addPolygon(points, true);
      canvas.drawPath(path, Paint()..color = color);
    }

    face([
      a,
      a + depth,
      b + depth,
      b,
    ], cool ? const Color(0xff88ced6) : const Color(0xffb6a9f3));
    face([
      b,
      b + depth,
      c + depth,
      c,
    ], cool ? const Color(0xff235769) : const Color(0xff443883));
  }

  @override
  bool shouldRepaint(_PrismBar oldDelegate) =>
      oldDelegate.value != value || oldDelegate.cool != cool;
}
