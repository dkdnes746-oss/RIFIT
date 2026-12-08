import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

String guideMediaUrl(String file) {
  final url = Uri.parse(web.document.baseURI).resolve('guides/$file');
  final revision = Uri.base.queryParameters['r'];
  if (revision != null && RegExp(r'^[a-f0-9]{12}$').hasMatch(revision)) {
    return url.replace(queryParameters: {'r': revision}).toString();
  }
  return url.toString();
}

Widget buildGuideVideoPlayer({required String slug, required String title}) {
  return HtmlElementView.fromTagName(
    tagName: 'video',
    onElementCreated: (element) {
      final video = element as web.HTMLVideoElement;
      video.style
        ..display = 'block'
        ..width = '100%'
        ..height = '100%'
        ..objectFit = 'contain'
        ..backgroundColor = '#122323';
      video
        ..controls = true
        ..playsInline = true
        ..preload = 'none'
        ..poster = guideMediaUrl('$slug.webp')
        ..setAttribute('aria-label', title)
        ..appendChild(
          web.HTMLSourceElement()
            ..src = guideMediaUrl('$slug.mp4')
            ..type = 'video/mp4',
        )
        ..appendChild(
          web.HTMLTrackElement()
            ..kind = 'captions'
            ..srclang = 'ko'
            ..label = '한국어'
            ..src = guideMediaUrl('$slug.vtt')
            ..default_ = true,
        );
    },
  );
}
