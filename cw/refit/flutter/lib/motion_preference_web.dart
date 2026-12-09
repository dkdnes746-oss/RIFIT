import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

Widget withBrowserMotionPreference(BuildContext context, Widget? child) =>
    _BrowserMotionPreference(child: child ?? const SizedBox.shrink());

class _BrowserMotionPreference extends StatefulWidget {
  const _BrowserMotionPreference({required this.child});

  final Widget child;

  @override
  State<_BrowserMotionPreference> createState() =>
      _BrowserMotionPreferenceState();
}

class _BrowserMotionPreferenceState extends State<_BrowserMotionPreference> {
  final _query = web.window.matchMedia('(prefers-reduced-motion: reduce)');
  late final _update = ((web.Event _) => setState(() {})).toJS;

  @override
  void initState() {
    super.initState();
    _query.addEventListener('change', _update);
  }

  @override
  void dispose() {
    _query.removeEventListener('change', _update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        disableAnimations: media.disableAnimations || _query.matches,
      ),
      child: widget.child,
    );
  }
}
