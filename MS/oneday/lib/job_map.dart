import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'jobs.dart';
import 'map_access.dart';
import 'oneday_theme.dart';

const _mapStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#ebece3"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#494e43"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#f7f7f2"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#dce8cc"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#f4e7c8"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#cde1e2"}]}
]
''';

Offset _world(double latitude, double longitude) => Offset(
  (longitude - searchLongitude) * 88,
  (searchLatitude - latitude) * 111,
);

LatLng _coordinates(Offset point) =>
    LatLng(searchLatitude - point.dy / 111, searchLongitude + point.dx / 88);

class JobMap extends StatefulWidget {
  const JobMap({
    super.key,
    required this.jobs,
    required this.selectedId,
    required this.area,
    required this.radiusKm,
    required this.onSelect,
    required this.onSearchHere,
    this.bottomInset = 0,
  });

  final List<DemoJob> jobs;
  final String? selectedId;
  final JobArea area;
  final int radiusKm;
  final ValueChanged<DemoJob> onSelect;
  final ValueChanged<JobArea> onSearchHere;
  final double bottomInset;

  @override
  State<JobMap> createState() => _JobMapState();
}

class _JobMapState extends State<JobMap> {
  final _icons = <String, BitmapDescriptor>{};
  GoogleMapController? _google;
  bool _providerReady = false;
  LatLng? _googleCenter;
  late Offset _center;
  Offset? _gestureAnchor;
  double _zoom = 1;
  double _startZoom = 1;
  int _iconBuild = 0;

  Offset get _areaCenter => _world(widget.area.latitude, widget.area.longitude);
  LatLng get _target => LatLng(widget.area.latitude, widget.area.longitude);
  Offset get _currentCenter {
    final live = _googleCenter;
    return _providerReady && live != null
        ? _world(live.latitude, live.longitude)
        : _center;
  }

  @override
  void initState() {
    super.initState();
    _center = _areaCenter;
    _loadMap();
  }

  Future<void> _loadMap() async {
    var authFailed = false;
    final ready = await loadOnedayMap(() {
      authFailed = true;
      if (mounted) {
        setState(() {
          _providerReady = false;
          _google = null;
        });
      }
    });
    if (!mounted || !ready || authFailed) return;
    setState(() => _providerReady = true);
    await _renderIcons();
  }

  @override
  void didUpdateWidget(covariant JobMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.area != oldWidget.area ||
        widget.radiusKm != oldWidget.radiusKm) {
      _center = _areaCenter;
      _zoom = 1;
      _googleCenter = null;
      _setGoogleCamera();
    }
    if (_providerReady &&
        (widget.selectedId != oldWidget.selectedId ||
            !listEqualsById(oldWidget.jobs, widget.jobs))) {
      _renderIcons();
    }
  }

  bool listEqualsById(List<DemoJob> first, List<DemoJob> second) =>
      first.length == second.length &&
      first.indexed.every((entry) => entry.$2.id == second[entry.$1].id);

  double get _googleZoom => switch (widget.radiusKm) {
    1 => 15.0,
    5 => 13.0,
    _ => 14.0,
  };

  void _setGoogleCamera() {
    _google?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: _target, zoom: _googleZoom),
      ),
    );
  }

  void _recenter() {
    setState(() {
      _center = _areaCenter;
      _googleCenter = null;
      _zoom = 1;
    });
    _setGoogleCamera();
  }

  void _changeZoom(double amount) {
    if (_providerReady) {
      _google?.animateCamera(CameraUpdate.zoomBy(amount));
    } else {
      setState(
        () =>
            _zoom = (_zoom * math.pow(1.28, amount)).clamp(.65, 3.0).toDouble(),
      );
    }
  }

  String _payLabel(DemoJob job) => won(job.expectedPay);

  String _accessiblePay(DemoJob job) =>
      '${job.category.label} · 예상 총급여 ${_payLabel(job)}';

  String _iconKey(DemoJob job) =>
      '${job.category.name}:${job.expectedPay}:${job.id == widget.selectedId}';

  Future<void> _renderIcons() async {
    final generation = ++_iconBuild;
    final missing = <String, Future<BitmapDescriptor>>{};
    for (final job in widget.jobs) {
      final key = _iconKey(job);
      if (!_icons.containsKey(key)) {
        missing[key] = _drawMarker(job, selected: job.id == widget.selectedId);
      }
    }
    if (missing.isEmpty) return;
    final entries = await Future.wait([
      for (final entry in missing.entries)
        entry.value.then((icon) => MapEntry(entry.key, icon)),
    ]);
    if (mounted && generation == _iconBuild) {
      setState(() => _icons.addEntries(entries));
    }
  }

  Future<BitmapDescriptor> _drawMarker(
    DemoJob job, {
    required bool selected,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    final fill = selected ? limeColor : paperColor;
    final box = RRect.fromRectAndRadius(
      const Rect.fromLTWH(2, 2, 101, 31),
      const Radius.circular(13),
    );
    canvas.drawShadow(Path()..addRRect(box), const Color(0x40202413), 2, false);
    canvas.drawRRect(box, Paint()..color = fill);
    canvas.drawRRect(
      box,
      Paint()
        ..color = selected ? limeBorder : lineColor
        ..style = PaintingStyle.stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(45, 31)
        ..lineTo(52, 40)
        ..lineTo(59, 31)
        ..close(),
      Paint()..color = fill,
    );
    canvas.drawCircle(
      const Offset(17, 17),
      11,
      Paint()..color = categoryColor(job.category),
    );
    final glyph = jobIcon(job.category);
    final icon = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(glyph.codePoint),
        style: TextStyle(
          fontFamily: glyph.fontFamily,
          package: glyph.fontPackage,
          fontSize: 15,
          color: categoryInk(job.category),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    icon.paint(canvas, const Offset(9.5, 9.5));
    final label = TextPainter(
      text: TextSpan(
        text: _payLabel(job),
        style: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: inkColor,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 76);
    label.paint(canvas, const Offset(33, 10));
    final picture = recorder.endRecording();
    final image = await picture.toImage(210, 82);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    icon.dispose();
    label.dispose();
    return bytes == null
        ? BitmapDescriptor.defaultMarker
        : BitmapDescriptor.bytes(
            bytes.buffer.asUint8List(),
            imagePixelRatio: 2,
          );
  }

  void _searchHere() {
    final coordinates = _coordinates(_currentCenter);
    widget.onSearchHere(
      JobArea(
        'map-search',
        '지도 선택 지역',
        '지도 중심',
        coordinates.latitude,
        coordinates.longitude,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final searchMoved = (_currentCenter - _areaCenter).distance > .10;
    final wide = MediaQuery.sizeOf(context).width >= 960;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_providerReady)
            GoogleMap(
              style: _mapStyle,
              padding: EdgeInsets.only(bottom: widget.bottomInset),
              initialCameraPosition: CameraPosition(
                target: _target,
                zoom: _googleZoom,
              ),
              onMapCreated: (controller) => _google = controller,
              onCameraMove: (position) => _googleCenter = position.target,
              onCameraIdle: () => setState(() {}),
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              mapToolbarEnabled: false,
              markers: {
                for (final job in widget.jobs)
                  Marker(
                    markerId: MarkerId(job.id),
                    position: LatLng(job.publicLatitude, job.publicLongitude),
                    onTap: () => widget.onSelect(job),
                    consumeTapEvents: true,
                    zIndexInt: job.id == widget.selectedId ? 1 : 0,
                    icon:
                        _icons[_iconKey(job)] ?? BitmapDescriptor.defaultMarker,
                    infoWindow: InfoWindow(title: _accessiblePay(job)),
                  ),
              },
            )
          else
            _preview(),
          Positioned(
            top: 13,
            left: 13,
            child: Surface(
              radius: 9,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              child: Row(
                children: [
                  Icon(
                    _providerReady ? Icons.map_outlined : Icons.layers_outlined,
                    size: 14,
                    color: limeInk,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _providerReady ? '가상 공고 위치' : '테스트 지도',
                    style: smallLabelStyle.copyWith(color: inkColor),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 13,
            right: 13,
            child: Surface(
              radius: 11,
              child: Column(
                children: [
                  _mapButton('지도 확대', Icons.add_rounded, () => _changeZoom(1)),
                  _mapButton(
                    '지도 축소',
                    Icons.remove_rounded,
                    () => _changeZoom(-1),
                  ),
                  _mapButton(
                    '선택 지역으로 돌아가기',
                    Icons.my_location_rounded,
                    _recenter,
                  ),
                ],
              ),
            ),
          ),
          if (wide && !_providerReady)
            Positioned(
              bottom: 14,
              left: 14,
              child: Surface(
                radius: 12,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    for (final category in JobCategory.values)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _categoryGlyph(category),
                          const SizedBox(width: 4),
                          Text(category.label, style: smallLabelStyle),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          if (searchMoved)
            Positioned(
              left: 10,
              right: 59,
              top: 61,
              child: Center(
                child: FilledButton.icon(
                  key: const Key('search-this-area'),
                  onPressed: _searchHere,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('이 지역에서 다시 검색'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _mapButton(String title, IconData icon, VoidCallback onPressed) =>
      IconButton(
        tooltip: title,
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
        constraints: const BoxConstraints.tightFor(width: 45, height: 45),
      );

  Widget _preview() => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final availableHeight = math.max(100.0, size.height - widget.bottomInset);
      final focus = Offset(size.width * .5, availableHeight * .49);
      final fit =
          math.min(size.width / 4.05, availableHeight / 3.3) *
          (widget.radiusKm == 5
              ? .76
              : widget.radiusKm == 1
              ? 1.28
              : 1);
      final scale = fit * _zoom;
      Offset project(Offset point) => focus + (point - _center) * scale;
      final view = Rect.fromLTWH(0, 0, size.width, availableHeight);
      final pins = _placePins(view, project);
      return GestureDetector(
        key: const Key('test-map-canvas'),
        behavior: HitTestBehavior.opaque,
        onScaleStart: (details) {
          _startZoom = _zoom;
          _gestureAnchor = _center + (details.localFocalPoint - focus) / scale;
        },
        onScaleUpdate: (details) {
          final anchor = _gestureAnchor;
          if (anchor == null) return;
          final zoom = (_startZoom * details.scale).clamp(.65, 3.0);
          final next =
              anchor - (details.localFocalPoint - focus) / (fit * zoom);
          setState(() {
            _zoom = zoom.toDouble();
            _center = Offset(
              next.dx.clamp(-7.0, 7.0),
              next.dy.clamp(-5.0, 7.0),
            );
          });
        },
        onScaleEnd: (_) => _gestureAnchor = null,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _TestMapBackdrop(
                focus: focus,
                center: _center,
                scale: scale,
              ),
            ),
            for (final area in jobAreas.skip(1))
              if (view.contains(project(_world(area.latitude, area.longitude))))
                _station(
                  project(_world(area.latitude, area.longitude)),
                  area.label,
                ),
            for (final (label, point) in const [
              ('연남동', Offset(.13, -1.35)),
              ('망원동', Offset(-1.77, -.55)),
              ('서교동', Offset(-.83, -.45)),
              ('상수동', Offset(.42, .99)),
              ('창천동', Offset(1.79, -.65)),
              ('한강', Offset(-.72, 1.78)),
            ])
              if (view.contains(project(point)))
                _districtLabel(project(point), label),
            for (final pin in pins.reversed)
              AnimatedPositioned.fromRect(
                key: ValueKey('map-position-${pin.job.id}'),
                rect: pin.rect,
                duration: _gestureAnchor != null
                    ? Duration.zero
                    : motionDuration(context, 160),
                curve: Curves.easeOutCubic,
                child: _pin(pin.job),
              ),
          ],
        ),
      );
    },
  );

  List<({DemoJob job, Rect rect})> _placePins(
    Rect view,
    Offset Function(Offset) project,
  ) {
    final layout = <({DemoJob job, Rect rect})>[];
    final controls = Rect.fromLTWH(view.width - 64, 8, 60, 151);
    final ordered = [
      ...widget.jobs.where((job) => job.id == widget.selectedId),
      ...widget.jobs.where((job) => job.id != widget.selectedId),
    ];
    for (final job in ordered) {
      final point = project(_world(job.publicLatitude, job.publicLongitude));
      if (!view.inflate(13).contains(point)) continue;
      final ideal = point - const Offset(0, 16);
      final options = <Rect>[
        for (final nudge in const [
          Offset.zero,
          Offset(0, -37),
          Offset(0, 37),
          Offset(51, -14),
          Offset(-51, -14),
          Offset(52, 24),
          Offset(-52, 24),
          Offset(0, -73),
        ])
          Rect.fromCenter(
            center: Offset(
              (ideal.dx + nudge.dx).clamp(
                53.0,
                math.max(53.0, view.width - 53),
              ),
              (ideal.dy + nudge.dy).clamp(
                63.0,
                math.max(63.0, view.height - 23),
              ),
            ),
            width: 100,
            height: 33,
          ),
      ];
      final position = options.firstWhere(
        (candidate) =>
            !controls.overlaps(candidate) &&
            layout.every((pin) => !pin.rect.inflate(2).overlaps(candidate)),
        orElse: () => options.first,
      );
      layout.add((job: job, rect: position));
    }
    return layout;
  }

  Widget _pin(DemoJob job) {
    final selected = job.id == widget.selectedId;
    return Semantics(
      selected: selected,
      button: true,
      label: _accessiblePay(job),
      child: Tooltip(
        excludeFromSemantics: true,
        message: _accessiblePay(job),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            key: ValueKey('map-pin-${job.id}'),
            borderRadius: BorderRadius.circular(11),
            onTap: () => widget.onSelect(job),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: .75, end: 1),
              duration: motionDuration(context, 170),
              curve: Curves.easeOutCubic,
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: AnimatedContainer(
                duration: motionDuration(context, 180),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: selected ? limeColor : paperColor,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: selected ? limeInk : const Color(0xffd7dcce),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x21242b14),
                      blurRadius: 5,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _categoryGlyph(job.category),
                      const SizedBox(width: 4),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _payLabel(job),
                            style: payStyle.copyWith(
                              fontSize: 13,
                              letterSpacing: -.3,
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
      ),
    );
  }

  Widget _categoryGlyph(JobCategory category) => DecoratedBox(
    decoration: BoxDecoration(
      color: categoryColor(category),
      shape: BoxShape.circle,
    ),
    child: SizedBox.square(
      dimension: 22,
      child: Icon(jobIcon(category), size: 14, color: categoryInk(category)),
    ),
  );

  Widget _station(Offset point, String label) => Positioned(
    left: point.dx + 3,
    top: point.dy + 3,
    child: ExcludeSemantics(
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: paperColor,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xff658243), width: 1.4),
            ),
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xff4d6234),
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _districtLabel(Offset point, String label) => Positioned(
    left: point.dx,
    top: point.dy,
    child: ExcludeSemantics(
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xff666e5f),
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class _TestMapBackdrop extends CustomPainter {
  const _TestMapBackdrop({
    required this.focus,
    required this.center,
    required this.scale,
  });
  final Offset focus;
  final Offset center;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xffeeefe5), BlendMode.src);
    canvas.save();
    canvas.translate(focus.dx, focus.dy);
    canvas.scale(scale);
    canvas.translate(-center.dx, -center.dy);

    final blocks = Paint()..color = const Color(0xffe2e7d9);
    final blockTint = Paint()..color = const Color(0xffe8eade);
    for (var row = -19; row <= 21; row++) {
      for (var column = -23; column <= 23; column++) {
        final x = column * .34 + .10 * math.sin(row * .7);
        final y = row * .27 + .08 * math.sin(column * .8) - x * .10;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              x,
              y,
              .20 + .05 * ((row + column) % 3),
              .15 + .035 * (column % 2),
            ),
            const Radius.circular(.025),
          ),
          (row + column) % 3 == 0 ? blockTint : blocks,
        );
      }
    }

    final parks = [
      Path()
        ..moveTo(-2.1, -.91)
        ..lineTo(-1.77, -1.25)
        ..lineTo(-1.31, -1.40)
        ..quadraticBezierTo(-1.15, -1.00, -1.45, -.83)
        ..lineTo(-1.84, -.68)
        ..close(),
      Path()
        ..moveTo(.18, -1.99)
        ..quadraticBezierTo(.8, -2.34, 1.35, -1.93)
        ..lineTo(1.44, -1.65)
        ..lineTo(.61, -1.47)
        ..close(),
      Path()
        ..moveTo(1.27, -.65)
        ..lineTo(1.63, -.71)
        ..lineTo(1.72, -.38)
        ..lineTo(1.38, -.20)
        ..close(),
      Path()
        ..moveTo(-5, 1.40)
        ..cubicTo(-2.3, 1.07, -.43, 1.58, .52, 2.50)
        ..lineTo(-5, 3.1)
        ..close(),
    ];
    for (final park in parks) {
      canvas.drawPath(park, Paint()..color = const Color(0xffd8e6c9));
    }

    final water = Path()
      ..moveTo(-9, 1.66)
      ..cubicTo(-5, 1.65, -2.2, 1.39, -.41, 1.88)
      ..cubicTo(1.26, 2.23, 1.25, 3.32, 4.3, 3.03)
      ..cubicTo(5.90, 2.89, 6.62, 2.45, 10, 2.78)
      ..lineTo(10, 3.49)
      ..cubicTo(6.12, 3.40, 5.7, 3.70, 3.92, 3.80)
      ..cubicTo(1.45, 3.95, .52, 3.09, -.65, 2.65)
      ..cubicTo(-2.4, 2.0, -5, 2.34, -9, 2.49)
      ..close();
    canvas.drawPath(water, Paint()..color = const Color(0xffcfe5e4));

    final streets = [
      Path()
        ..moveTo(-8, .59)
        ..cubicTo(-3.53, .81, -2.04, .37, -.70, .08)
        ..cubicTo(.35, -.06, 1.43, -.66, 7.9, -1.06),
      Path()
        ..moveTo(-3.84, -6)
        ..cubicTo(-2.85, -3.68, -2.27, -1.26, -1.19, .58)
        ..cubicTo(-.49, 1.99, -.22, 2.65, .46, 6.6),
      Path()
        ..moveTo(-8, -1.98)
        ..cubicTo(-3.98, -1.83, -1.25, -2.10, .16, -1.16)
        ..cubicTo(.90, -.63, 1.45, -.31, 8, -.29),
      Path()
        ..moveTo(2.75, -5.9)
        ..cubicTo(1.78, -2.42, .98, -1.72, .82, -.48)
        ..cubicTo(.60, .68, 1.30, 1.14, 2.36, 5.9),
      Path()
        ..moveTo(-7.92, 1.25)
        ..cubicTo(-2.88, .89, -1.18, 1.15, .62, 1.09)
        ..cubicTo(2.33, .94, 4.02, .25, 8.7, .29),
      Path()
        ..moveTo(-1.89, -6.4)
        ..cubicTo(-.87, -2.40, -.88, -1.47, -.26, -.58)
        ..cubicTo(.58, .73, .84, 1.09, .92, 2.49),
    ];
    for (final (index, street) in streets.indexed) {
      final major = index < 2;
      canvas.drawPath(
        street,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = major ? .128 : .087
          ..color = const Color(0xffdce0d2),
      );
      canvas.drawPath(
        street,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = major ? .104 : .066
          ..color = major ? const Color(0xfffdf8e8) : const Color(0xfffafbf7),
      );
    }

    final transit = Path()
      ..moveTo(-8, -.07)
      ..cubicTo(-3.31, -.31, -1.16, .97, -.51, .46)
      ..cubicTo(.1, -.04, .49, -.53, 1.18, -.55)
      ..cubicTo(2.09, -.58, 4.55, .65, 8, .22);
    canvas.drawPath(
      transit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .023
        ..color = const Color(0xff81a56d),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TestMapBackdrop oldDelegate) =>
      focus != oldDelegate.focus ||
      center != oldDelegate.center ||
      scale != oldDelegate.scale;
}
