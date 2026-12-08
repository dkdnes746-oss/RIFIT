import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

String _mediaUrl(String file) {
  final url = Uri.parse(web.document.baseURI).resolve('guides/$file');
  final revision = Uri.base.queryParameters['r'];
  if (revision != null && RegExp(r'^[a-f0-9]{12}$').hasMatch(revision)) {
    return url.replace(queryParameters: {'r': revision}).toString();
  }
  return url.toString();
}

Widget buildGuideVideoPlayer({
  required String slug,
  required String title,
  required bool allowAutoplay,
}) => _InlineGuidePlayer(
  key: ValueKey(slug),
  slug: slug,
  title: title,
  allowAutoplay: allowAutoplay,
);

class _InlineGuidePlayer extends StatefulWidget {
  const _InlineGuidePlayer({
    required this.slug,
    required this.title,
    required this.allowAutoplay,
    super.key,
  });

  final String slug, title;
  final bool allowAutoplay;

  @override
  State<_InlineGuidePlayer> createState() => _InlineGuidePlayerState();
}

class _InlineGuidePlayerState extends State<_InlineGuidePlayer> {
  static const _visibilityThreshold = .55;
  web.HTMLVideoElement? _video;
  web.IntersectionObserver? _observer;
  late final _pageVisibilityChanged = ((web.Event _) => _updatePlayback()).toJS;
  var _inView = false;
  var _started = false;
  var _resumeOnReturn = false;

  @override
  void didUpdateWidget(_InlineGuidePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allowAutoplay && !widget.allowAutoplay) {
      _resumeOnReturn = false;
      _video?.pause();
    }
  }

  void _attach(Object element) {
    final video = element as web.HTMLVideoElement;
    final slug = widget.slug;
    _video = video;
    video.style
      ..display = 'block'
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'contain'
      ..backgroundColor = '#122323';
    video
      ..controls = true
      ..playsInline = true
      ..muted = true
      ..defaultMuted = true
      ..preload = 'none'
      ..poster = _mediaUrl('$slug.webp')
      ..src = _mediaUrl('$slug.mp4')
      ..setAttribute('aria-label', widget.title)
      ..appendChild(
        web.HTMLTrackElement()
          ..kind = 'captions'
          ..srclang = 'ko'
          ..label = '한국어'
          ..src = _mediaUrl('$slug.vtt')
          ..default_ = true,
      );
    _observer = web.IntersectionObserver(
      ((JSArray<web.IntersectionObserverEntry> entries) {
        if (!mounted) return;
        _inView = entries.toDart.last.intersectionRatio >= _visibilityThreshold;
        _updatePlayback();
      }).toJS,
      web.IntersectionObserverInit(threshold: _visibilityThreshold.toJS),
    )..observe(video);
    web.document.addEventListener('visibilitychange', _pageVisibilityChanged);
  }

  void _updatePlayback() {
    final video = _video;
    if (video == null) return;
    if (!_inView || web.document.hidden) {
      if (!video.paused) {
        _resumeOnReturn = widget.allowAutoplay && !video.ended;
        video.pause();
      }
      return;
    }
    if (!widget.allowAutoplay || (_started && !_resumeOnReturn)) return;

    _started = true;
    _resumeOnReturn = false;
    if (video.paused && !video.ended) unawaited(_tryPlay(video));
  }

  Future<void> _tryPlay(web.HTMLVideoElement video) async {
    try {
      await video.play().toDart;
    } catch (_) {
      // Native controls remain available when the browser blocks autoplay.
    }
  }

  @override
  void dispose() {
    _observer?.disconnect();
    web.document.removeEventListener(
      'visibilitychange',
      _pageVisibilityChanged,
    );
    _video?.pause();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      HtmlElementView.fromTagName(tagName: 'video', onElementCreated: _attach);
}
