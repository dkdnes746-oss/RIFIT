import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Gives the focused vertical region Page Up/Down. At an inner region's
/// boundary, the key can continue to its enclosing page.
class WorkspaceScrollRegion extends StatefulWidget {
  const WorkspaceScrollRegion({
    super.key,
    required this.controller,
    required this.child,
    this.autofocus = false,
    this.focusOnPointer = true,
    this.trapFocus = false,
  });

  final ScrollController controller;
  final Widget child;
  final bool autofocus;
  final bool focusOnPointer;
  final bool trapFocus;

  @override
  State<WorkspaceScrollRegion> createState() => _WorkspaceScrollRegionState();
}

class _WorkspaceScrollRegionState extends State<WorkspaceScrollRegion> {
  final _focus = FocusNode(debugLabel: 'Workspace scroll region');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _scroll(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        !widget.controller.hasClients) {
      return KeyEventResult.ignored;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.pageDown => 1,
      LogicalKeyboardKey.pageUp => -1,
      _ => 0,
    };
    final position = widget.controller.position;
    if (direction == 0 || !position.hasContentDimensions) {
      return KeyEventResult.ignored;
    }
    final target =
        (position.pixels + direction * position.viewportDimension * .8)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
    if (target == position.pixels) return KeyEventResult.ignored;
    position.moveTo(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 100),
      curve: Curves.easeOut,
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    autofocus: widget.autofocus,
    skipTraversal: true,
    onKeyEvent: _scroll,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: widget.focusOnPointer
          ? () {
              if (!_focus.hasFocus) _focus.requestFocus();
            }
          : null,
      child: widget.trapFocus ? FocusScope(child: widget.child) : widget.child,
    ),
  );
}

/// Scroll only if a newly selected split-pane detail starts above the viewport.
void revealWorkspaceDetails(GlobalKey heading) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = heading.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    }
  });
}
