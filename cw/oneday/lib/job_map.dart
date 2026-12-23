import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'jobs.dart';
import 'map_access.dart';
import 'oneday_theme.dart';

const _nightMapStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#19223a"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#bac5de"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#19223a"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#1e343e"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#34405c"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#445174"}]},
  {"featureType":"transit","elementType":"geometry","stylers":[{"color":"#444778"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#10182e"}]}
]
''';

class JobMap extends StatefulWidget {
  const JobMap({
    super.key,
    required this.jobs,
    required this.selectedId,
    required this.radiusKm,
    required this.onSelect,
  });

  final List<DemoJob> jobs;
  final String? selectedId;
  final int radiusKm;
  final ValueChanged<DemoJob> onSelect;

  @override
  State<JobMap> createState() => _JobMapState();
}

class _JobMapState extends State<JobMap> {
  static const _center = LatLng(searchLatitude, searchLongitude);
  final _previewController = TransformationController();
  final _icons = <String, BitmapDescriptor>{};
  GoogleMapController? _googleController;
  bool? _providerReady;
  double _previewZoom = 1;
  int _iconBuild = 0;

  @override
  void initState() {
    super.initState();
    _loadProvider();
  }

  Future<void> _loadProvider() async {
    final ready = await loadOnedayMap(() {
      if (mounted) {
        _googleController = null;
        setState(() => _providerReady = false);
      }
    });
    if (!mounted || _providerReady == false) return;
    setState(() => _providerReady = ready);
    if (ready) await _renderIcons();
  }

  @override
  void didUpdateWidget(covariant JobMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_providerReady == true &&
        (oldWidget.selectedId != widget.selectedId ||
            oldWidget.jobs.map((job) => job.id).join(',') !=
                widget.jobs.map((job) => job.id).join(','))) {
      _renderIcons();
    }
    if (oldWidget.radiusKm != widget.radiusKm) {
      _recenter();
    } else if (oldWidget.selectedId != widget.selectedId) {
      for (final job in widget.jobs) {
        if (job.id == widget.selectedId) {
          _googleController?.animateCamera(
            CameraUpdate.newLatLng(LatLng(job.latitude, job.longitude)),
          );
          break;
        }
      }
    }
  }

  Future<void> _renderIcons() async {
    final generation = ++_iconBuild;
    final missing = <String, Future<BitmapDescriptor>>{};
    for (final job in widget.jobs) {
      final selected = job.id == widget.selectedId;
      final key = _iconKey(job, selected);
      if (!_icons.containsKey(key)) {
        missing[key] = _drawMarker(job, selected);
      }
    }
    if (missing.isEmpty) return;
    final entries = await Future.wait([
      for (final entry in missing.entries)
        entry.value.then((icon) => MapEntry(entry.key, icon)),
    ]);
    if (!mounted || generation != _iconBuild) return;
    setState(() => _icons.addEntries(entries));
  }

  String _iconKey(DemoJob job, bool selected) =>
      '${job.category.name}:${job.pay}:$selected';

  Future<BitmapDescriptor> _drawMarker(DemoJob job, bool selected) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    final fill = selected ? onedayPrimary : onedaySurface;
    final foreground = selected ? onedayWhite : onedayText;
    final box = RRect.fromRectAndRadius(
      const Rect.fromLTWH(2, 2, 82, 31),
      const Radius.circular(12),
    );
    final shadow = Path()..addRRect(box);
    canvas.drawShadow(shadow, const Color(0x66060914), 2, false);
    canvas.drawRRect(box, Paint()..color = fill);
    if (!selected) {
      canvas.drawRRect(
        box,
        Paint()
          ..color = onedayLine
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    final arrow = Path()
      ..moveTo(37, 32)
      ..lineTo(43, 39)
      ..lineTo(49, 32)
      ..close();
    canvas.drawPath(arrow, Paint()..color = fill);
    final icon = jobIcon(job.category);
    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 13,
          color: selected ? onedayWhite : onedayAccent,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    iconPainter.paint(canvas, const Offset(11, 11));
    final label = TextPainter(
      text: TextSpan(
        text: won(job.pay),
        style: TextStyle(
          fontFamily: 'OnedaySans',
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 54);
    label.paint(canvas, const Offset(28, 10));
    final picture = recorder.endRecording();
    final image = await picture.toImage(172, 84);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    iconPainter.dispose();
    label.dispose();
    return BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      imagePixelRatio: 2,
    );
  }

  void _zoom(double direction) {
    if (_providerReady == true) {
      _googleController?.animateCamera(CameraUpdate.zoomBy(direction));
    } else {
      setState(
        () => _previewZoom = (_previewZoom + direction * .2).clamp(.8, 2),
      );
    }
  }

  void _recenter() {
    if (_providerReady == true) {
      _googleController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: _center, zoom: _defaultZoom(widget.radiusKm)),
        ),
      );
    } else {
      _previewController.value = Matrix4.identity();
      setState(() => _previewZoom = 1);
    }
  }

  static double _defaultZoom(int radius) => switch (radius) {
    1 => 15,
    5 => 13,
    _ => 14,
  };

  @override
  void dispose() {
    _previewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasMap = _providerReady == true;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasMap)
            GoogleMap(
              style: _nightMapStyle,
              initialCameraPosition: CameraPosition(
                target: _center,
                zoom: _defaultZoom(widget.radiusKm),
              ),
              onMapCreated: (controller) => _googleController = controller,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              mapToolbarEnabled: false,
              markers: {
                for (final job in widget.jobs)
                  Marker(
                    markerId: MarkerId(job.id),
                    position: LatLng(job.latitude, job.longitude),
                    onTap: () => widget.onSelect(job),
                    consumeTapEvents: true,
                    zIndexInt: job.id == widget.selectedId ? 1 : 0,
                    icon:
                        _icons[_iconKey(job, job.id == widget.selectedId)] ??
                        BitmapDescriptor.defaultMarker,
                    infoWindow: InfoWindow(
                      title: '${job.title} · ${job.payLabel}',
                    ),
                  ),
              },
            )
          else
            _preview(),
          if (!hasMap)
            Positioned(
              left: 14,
              top: 14,
              child: GlassPanel(
                radius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    _providerReady == null ? '지도 연결 확인 중' : '공고 위치 미리보기',
                    style: const TextStyle(
                      color: onedayText,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 14,
            right: 14,
            child: GlassPanel(
              raised: true,
              radius: BorderRadius.circular(14),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    IconButton(
                      tooltip: '지도 확대',
                      onPressed: () => _zoom(1),
                      icon: const Icon(Icons.add),
                    ),
                    IconButton(
                      tooltip: '지도 축소',
                      onPressed: () => _zoom(-1),
                      icon: const Icon(Icons.remove),
                    ),
                    IconButton(
                      tooltip: '홍대·합정 기준점',
                      onPressed: _recenter,
                      icon: const Icon(Icons.my_location_outlined),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _preview() {
    final ordered = [
      ...widget.jobs.where((job) => job.id != widget.selectedId),
      ...widget.jobs.where((job) => job.id == widget.selectedId),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final scale =
            math.min(size.width, size.height) *
            (widget.radiusKm == 5 ? .115 : .19) *
            _previewZoom;
        final center = Offset(size.width * .5, size.height * .47);
        Offset point(double lat, double lon) => Offset(
          center.dx + (lon - searchLongitude) * 88.0 * scale,
          center.dy - (lat - searchLatitude) * 111.0 * scale,
        );
        return InteractiveViewer(
          transformationController: _previewController,
          minScale: .9,
          maxScale: 2.5,
          child: SizedBox.fromSize(
            size: size,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: _DistrictBackdrop()),
                _station(point(37.5572, 126.924), '홍대입구'),
                _station(point(37.5495, 126.9137), '합정'),
                _station(point(37.5478, 126.9228), '상수'),
                Positioned(
                  left: center.dx - 5,
                  top: center.dy - 5,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: onedayAccent,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox(width: 10, height: 10),
                  ),
                ),
                for (final job in ordered)
                  _previewPin(job, point(job.latitude, job.longitude), size),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _station(Offset point, String name) => Positioned(
    left: point.dx + 6,
    top: point.dy + 4,
    child: ExcludeSemantics(
      child: Text(
        name,
        style: const TextStyle(
          color: onedayMuted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  Widget _previewPin(DemoJob job, Offset position, Size size) {
    final selected = widget.selectedId == job.id;
    final shownAt = Offset(
      (position.dx - 38).clamp(7.0, math.max(7.0, size.width - 84)),
      (position.dy - 24).clamp(7.0, math.max(7.0, size.height - 49)),
    );
    return Positioned(
      left: shownAt.dx,
      top: shownAt.dy,
      child: Semantics(
        selected: selected,
        child: Tooltip(
          message: '${job.title} · ${job.payLabel}',
          child: Material(
            color: selected ? onedayPrimary : onedaySurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: selected ? const Color(0xff8b9bff) : onedayLine,
              ),
            ),
            elevation: selected ? 4 : 1,
            shadowColor: const Color(0x66060914),
            child: InkWell(
              onTap: () => widget.onSelect(job),
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 78,
                height: 32,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      jobIcon(job.category),
                      size: 13,
                      color: selected ? onedayWhite : onedayAccent,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          won(job.pay),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: selected ? onedayWhite : onedayText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DistrictBackdrop extends CustomPainter {
  const _DistrictBackdrop();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 800;
    final sy = size.height / 600;
    canvas.save();
    canvas.scale(sx, sy);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 800, 600),
      Paint()..color = const Color(0xff182139),
    );

    final blockPaint = Paint()..color = const Color(0xff202b45);
    for (var row = -1; row < 10; row++) {
      for (var col = -1; col < 14; col++) {
        final x = col * 69.0 + (row % 3) * 22.0;
        final y = row * 66.0 + (col % 4) * 4.0;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, 49 + (col % 3) * 3, 42),
            const Radius.circular(8),
          ),
          blockPaint,
        );
      }
    }
    final park = Path()
      ..moveTo(0, 120)
      ..cubicTo(109, 164, 150, 85, 245, 48)
      ..lineTo(267, 0)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(park, Paint()..color = const Color(0xff1e343e));
    final water = Path()
      ..moveTo(0, 408)
      ..cubicTo(165, 460, 288, 463, 460, 549)
      ..quadraticBezierTo(574, 605, 800, 570)
      ..lineTo(800, 600)
      ..lineTo(0, 600)
      ..close();
    canvas.drawPath(water, Paint()..color = const Color(0xff10182e));

    final routes = [
      Path()
        ..moveTo(-15, 231)
        ..cubicTo(165, 138, 356, 285, 820, 177),
      Path()
        ..moveTo(161, -25)
        ..cubicTo(186, 138, 294, 248, 394, 630),
      Path()
        ..moveTo(-23, 333)
        ..cubicTo(181, 349, 481, 347, 814, 474),
      Path()
        ..moveTo(724, -18)
        ..cubicTo(679, 126, 546, 315, 609, 624),
      Path()
        ..moveTo(395, -39)
        ..cubicTo(331, 203, 463, 330, 499, 601),
    ];
    for (final path in routes) {
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xff25314c)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 20,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xff34405c)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 15,
      );
    }
    final rail = Path()
      ..moveTo(-20, 292)
      ..cubicTo(163, 307, 246, 355, 365, 340)
      ..cubicTo(467, 326, 555, 216, 812, 236);
    canvas.drawPath(
      rail,
      Paint()
        ..color = const Color(0xff6267ab)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DistrictBackdrop oldDelegate) => false;
}
