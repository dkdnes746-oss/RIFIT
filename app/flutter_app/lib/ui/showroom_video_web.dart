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
}) => _Player(
  url: url,
  captionsUrl: captionsUrl,
  bytes: bytes,
  captions: captions,
);

class _Player extends StatefulWidget {
  const _Player({this.url, this.captionsUrl, this.bytes, this.captions});

  final String? url;
  final String? captionsUrl;
  final Uint8List? bytes;
  final String? captions;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  final _objectUrls = <String>[];
  web.HTMLVideoElement? _video;
  bool _failed = false;

  String _blob(Uint8List bytes, String mime) {
    final url = web.URL.createObjectURL(
      web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)),
    );
    _objectUrls.add(url);
    return url;
  }

  @override
  void dispose() {
    _video?.pause();
    _video?.removeAttribute('src');
    _video?.load();
    for (final url in _objectUrls) {
      web.URL.revokeObjectURL(url);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _failed
      ? const Center(child: Text('영상을 재생할 수 없습니다. 창을 닫고 다시 열어 주세요.'))
      : HtmlElementView.fromTagName(
          tagName: 'video',
          onElementCreated: (element) {
            final video = _video = element as web.HTMLVideoElement;
            video
              ..setAttribute('aria-label', '기업 소개 영상')
              ..controls = true
              ..playsInline = true
              ..preload = 'metadata'
              ..style.width = '100%'
              ..style.height = '100%'
              ..style.backgroundColor = '#1c141b';
            video.addEventListener(
              'error',
              ((web.Event _) {
                if (mounted) setState(() => _failed = true);
              }).toJS,
            );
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
                ..src = captionSource;
              track.setAttribute('default', '');
              video.append(track);
              track.track.mode = 'showing';
            }
            video.src = widget.url ?? _blob(widget.bytes!, 'video/mp4');
          },
        );
}
