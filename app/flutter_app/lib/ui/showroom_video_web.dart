import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

Widget showroomVideo({
  String? url,
  String? captionsUrl,
  Uint8List? bytes,
  String? captions,
  String? posterUrl,
  ({Duration position, int revision})? seekRequest,
  bool inlinePreview = false,
}) => _Player(
  url: url,
  captionsUrl: captionsUrl,
  bytes: bytes,
  captions: captions,
  posterUrl: posterUrl,
  seekRequest: seekRequest,
  inlinePreview: inlinePreview,
);

class _Player extends StatefulWidget {
  const _Player({
    this.url,
    this.captionsUrl,
    this.bytes,
    this.captions,
    this.posterUrl,
    this.seekRequest,
    required this.inlinePreview,
  });

  final String? url;
  final String? captionsUrl;
  final Uint8List? bytes;
  final String? captions;
  final String? posterUrl;
  final ({Duration position, int revision})? seekRequest;
  final bool inlinePreview;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  final _objectUrls = <String>[];
  final _listeners = <({String event, JSFunction callback})>[];
  web.HTMLVideoElement? _video;
  web.AbortController? _request;
  bool _failed = false;
  bool _loading = true;
  int _attempt = 0;

  String _blob(Uint8List bytes, String mime) {
    final url = web.URL.createObjectURL(
      web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)),
    );
    _objectUrls.add(url);
    return url;
  }

  void _listen(web.HTMLVideoElement video, String name, VoidCallback handler) {
    final callback = ((web.Event _) => handler()).toJS;
    _listeners.add((event: name, callback: callback));
    video.addEventListener(name, callback);
  }

  void _seek() {
    final request = widget.seekRequest;
    final video = _video;
    if (request == null || video == null || video.readyState < 1) return;
    video.currentTime = request.position.inMilliseconds / 1000;
  }

  @override
  void didUpdateWidget(covariant _Player oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seekRequest != widget.seekRequest) _seek();
  }

  void _releaseVideo() {
    final video = _video;
    _video = null;
    _request?.abort();
    _request = null;
    if (video != null) {
      for (final listener in _listeners) {
        video.removeEventListener(listener.event, listener.callback);
      }
      video.pause();
      video.removeAttribute('src');
      video.textContent = '';
      video.load();
    }
    _listeners.clear();
    for (final url in _objectUrls) {
      web.URL.revokeObjectURL(url);
    }
    _objectUrls.clear();
  }

  @override
  void dispose() {
    _releaseVideo();
    super.dispose();
  }

  void _setLoading(bool loading) {
    if (mounted && !_failed && _loading != loading) {
      setState(() => _loading = loading);
    }
  }

  void _retry() {
    _releaseVideo();
    setState(() {
      _attempt++;
      _failed = false;
      _loading = true;
    });
  }

  void _attachVideo(Object element) {
    final video = _video = element as web.HTMLVideoElement;
    video
      ..setAttribute('aria-label', '기업 소개 영상')
      ..controls = true
      ..playsInline = true
      ..preload = 'metadata'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'contain'
      ..style.backgroundColor = '#1c141b';
    if (widget.posterUrl case final poster?) video.poster = poster;
    _listen(video, 'error', () {
      if (mounted) setState(() => _failed = true);
    });
    if (widget.seekRequest != null || widget.inlinePreview) {
      _listen(video, 'loadedmetadata', () {
        _seek();
        _setLoading(false);
      });
    }
    if (widget.inlinePreview) {
      _listen(video, 'waiting', () => _setLoading(!video.paused));
      _listen(video, 'canplay', () => _setLoading(false));
      _listen(video, 'pause', () => _setLoading(false));
    }
    final captionSource =
        widget.captionsUrl ??
        (widget.captions == null
            ? null
            : _blob(
                Uint8List.fromList(utf8.encode(widget.captions!)),
                'text/vtt',
              ));
    if (captionSource != null) {
      final track = web.HTMLTrackElement()
        ..kind = 'captions'
        ..srclang = 'ko'
        ..label = '한국어'
        ..src = captionSource
        ..default_ = !widget.inlinePreview;
      video.append(track);
      if (!widget.inlinePreview) track.track.mode = 'showing';
    }
    if (widget.inlinePreview && widget.url != null) {
      unawaited(_loadInlineSource(video, widget.url!));
    } else {
      video.src = widget.url ?? _blob(widget.bytes!, 'video/mp4');
    }
  }

  Future<void> _loadInlineSource(web.HTMLVideoElement video, String url) async {
    // The bundled clip is small. Loading it into a blob keeps chapter seeking
    // available on local static servers that do not serve HTTP byte ranges.
    final request = _request = web.AbortController();
    try {
      final response = await web.window
          .fetch(url.toJS, web.RequestInit(signal: request.signal))
          .toDart;
      if (!response.ok) throw StateError('Video request failed');
      final buffer = await response.arrayBuffer().toDart;
      if (mounted && _request == request) {
        video.src = _blob(buffer.toDart.asUint8List(), 'video/mp4');
      }
    } catch (_) {
      if (mounted && _request == request) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      if (!widget.inlinePreview) {
        return const Center(child: Text('영상을 재생할 수 없습니다. 창을 닫고 다시 열어 주세요.'));
      }
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              child: const Text(
                '영상을 불러오지 못했습니다.',
                style: TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh),
              label: const Text('다시 시도'),
            ),
          ],
        ),
      );
    }
    final player = HtmlElementView.fromTagName(
      key: ValueKey(_attempt),
      tagName: 'video',
      onElementCreated: _attachVideo,
    );
    if (!widget.inlinePreview) return player;
    return Stack(
      fit: StackFit.expand,
      children: [
        player,
        if (_loading)
          Align(
            alignment: Alignment.topLeft,
            child: IgnorePointer(
              child: Container(
                margin: const EdgeInsets.all(8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                color: const Color(0xDD202931),
                child: Semantics(
                  liveRegion: true,
                  child: const Text(
                    '영상 불러오는 중',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
