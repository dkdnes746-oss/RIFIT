import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

class ArrivalMotion extends StatelessWidget {
  const ArrivalMotion({
    super.key,
    required this.progress,
    required this.child,
    this.curve = Curves.easeOutCubic,
    this.distance = 10,
    this.initialOpacity = .98,
  });

  final Animation<double> progress;
  final Curve curve;
  final double distance;
  final double initialOpacity;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    child: child,
    builder: (context, child) {
      final value = curve.transform(progress.value);
      return Transform.translate(
        offset: Offset(0, distance * (1 - value)),
        child: Opacity(
          opacity: initialOpacity + (1 - initialOpacity) * value,
          alwaysIncludeSemantics: true,
          child: child,
        ),
      );
    },
  );
}

class RevealSection extends StatefulWidget {
  const RevealSection({super.key, required this.child});

  final Widget child;

  @override
  State<RevealSection> createState() => _RevealSectionState();
}

class _RevealSectionState extends State<RevealSection>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 290),
  );
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _stopWatching();
      _entrance.value = 1;
      return;
    }
    if (!_entrance.isDismissed || _entrance.isAnimating) return;
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null) {
      _entrance.value = 1;
      return;
    }
    if (_position != position) {
      _stopWatching();
      _position = position;
      position.addListener(_checkVisibility);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkVisibility();
    });
  }

  void _stopWatching() {
    _position?.removeListener(_checkVisibility);
    _position = null;
  }

  void _checkVisibility() {
    final position = _position;
    final section = context.findRenderObject();
    if (position == null ||
        !position.hasViewportDimension ||
        section is! RenderBox ||
        !section.hasSize) {
      return;
    }
    final viewport = RenderAbstractViewport.maybeOf(section);
    if (viewport == null) return;
    final leadingEdge = viewport.getOffsetToReveal(section, 0).offset;
    final trailingEdge = leadingEdge + section.size.height;
    final revealAt = position.pixels + position.viewportDimension - 48;
    if (leadingEdge <= revealAt && trailingEdge > position.pixels) {
      _stopWatching();
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _stopWatching();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ArrivalMotion(progress: _entrance, distance: 8, child: widget.child);
}
