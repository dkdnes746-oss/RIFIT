import 'package:material_ui/material_ui.dart';

const buyerSidebarColor = Color(0xFF24252D);
const buyerSidebarSelection = Color(0xFF3F3651);
const buyerLavender = Color(0xFFD0BAF7);
const buyerFocusBorder = Color(0xFFE5E3EA);
const buyerNeutral = Color(0xFFF8F7F9);
const _surfaceShadow = BoxShadow(
  color: Color(0x121C1E28),
  offset: Offset(0, 6),
  blurRadius: 20,
);

Duration buyerTransition(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 180);

class BuyerFocusSurface extends StatefulWidget {
  const BuyerFocusSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color = Colors.white,
    this.borderColor = buyerFocusBorder,
    this.liftOnHover = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color, borderColor;
  final bool liftOnHover;

  @override
  State<BuyerFocusSurface> createState() => _BuyerFocusSurfaceState();
}

class _BuyerFocusSurfaceState extends State<BuyerFocusSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: widget.color,
        border: Border.all(color: widget.borderColor),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [_surfaceShadow],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
    final duration = buyerTransition(context);
    if (!widget.liftOnHover || duration == Duration.zero) return surface;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: TweenAnimationBuilder<double>(
        duration: duration,
        curve: Curves.easeOut,
        tween: Tween<double>(end: _hovered ? -2 : 0),
        builder: (_, offset, child) =>
            Transform.translate(offset: Offset(0, offset), child: child),
        child: surface,
      ),
    );
  }
}

class BuyerNavItem extends StatelessWidget {
  const BuyerNavItem({
    super.key,
    required this.label,
    required this.icon,
    required this.expanded,
    required this.onPressed,
    this.active = false,
    this.nested = false,
    this.trailing,
    this.focusNode,
  });

  final String label;
  final IconData icon;
  final bool expanded, active, nested;
  final Widget? trailing;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(8);
    final foreground = onPressed == null
        ? const Color(0xFF9895A1)
        : active
        ? Colors.white
        : const Color(0xFFF1EFF5);
    final button = Semantics(
      selected: active,
      label: expanded ? null : label,
      child: AnimatedContainer(
        duration: buyerTransition(context),
        decoration: BoxDecoration(
          color: active ? buyerSidebarSelection : Colors.transparent,
          borderRadius: radius,
          boxShadow: active
              ? const [
                  BoxShadow(
                    color: Color(0x400F1016),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            focusNode: focusNode,
            onTap: onPressed,
            borderRadius: radius,
            splashFactory: NoSplash.splashFactory,
            focusColor: const Color(0xFF575067),
            hoverColor: const Color(0x224D465B),
            child: Stack(
              children: [
                if (active)
                  const Positioned(
                    top: 7,
                    bottom: 7,
                    left: 0,
                    width: 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: buyerLavender,
                        borderRadius: BorderRadius.all(Radius.circular(2)),
                      ),
                    ),
                  ),
                Container(
                  constraints: BoxConstraints(minHeight: nested ? 40 : 44),
                  padding: expanded
                      ? EdgeInsetsDirectional.only(
                          start: nested ? 22 : 12,
                          end: 10,
                        )
                      : EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: expanded
                        ? MainAxisAlignment.start
                        : MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: nested ? 17 : 19,
                        color: active ? buyerLavender : foreground,
                      ),
                      if (expanded) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              height: 1.2,
                              color: foreground,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (trailing case final indicator?) ...[
                          const SizedBox(width: 4),
                          indicator,
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return expanded
        ? button
        : Tooltip(message: label, excludeFromSemantics: true, child: button);
  }
}

class BuyerNavGroup extends StatelessWidget {
  const BuyerNavGroup(this.label, {super.key, required this.expanded});
  final String label;
  final bool expanded;

  @override
  Widget build(BuildContext context) => expanded
      ? Padding(
          padding: const EdgeInsets.fromLTRB(12, 13, 10, 4),
          child: Semantics(
            header: true,
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFFC8BED3),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        )
      : const Divider(
          height: 12,
          indent: 8,
          endIndent: 8,
          color: Color(0xFF42414D),
        );
}
