import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:catdog/psig_palette.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../psig_store.dart';

const _paper = Color(0xfff7faf8);
const _quiet = Color(0xff45615b);
const _border = Color(0xffd8e5de);
const _statusLifetime = Duration(minutes: 15);

// `name` is the callable category; `keyword` is the external map query.
enum _Category {
  veterinary('동물병원', '동물병원'),
  grooming('미용실', '반려동물 미용실'),
  petShop('반려동물샵', '반려동물용품점'),
  unmanned('무인샵', '무인 반려동물용품점'),
  birthday('생일 케이크·간식', '반려동물 생일 케이크 수제간식');

  const _Category(this.label, this.keyword);
  final String label, keyword;

  IconData get markerIcon => switch (this) {
    veterinary => Icons.local_hospital_outlined,
    grooming => Icons.content_cut_rounded,
    petShop => Icons.storefront_outlined,
    unmanned => Icons.shopping_bag_outlined,
    birthday => Icons.cake_outlined,
  };

  Uri searchUrl([String? query]) => Uri.https(
    'www.google.com',
    '/maps/search/',
    {'api': '1', 'query': query == null ? keyword : '$query $keyword'},
  );
}

class PsigHospitals extends StatefulWidget {
  const PsigHospitals({
    required this.store,
    this.mapOnly = false,
    this.mapActive = true,
    this.birthdayOnly = false,
    super.key,
  });

  final PsigStore store;
  final bool mapOnly, mapActive, birthdayOnly;

  @override
  State<PsigHospitals> createState() => _PsigHospitalsState();
}

class _PsigHospitalsState extends State<PsigHospitals> {
  final _query = TextEditingController();
  _Category _category = _Category.veterinary;
  Future<_PublicPlaces?>? _publicPlaces;
  _PublicPlace? _selectedPlace;
  Position? _position;
  String? _error;
  bool _locating = false, _queryInvalid = false;
  int _mapRevision = 0;

  _Category get _activeCategory =>
      widget.birthdayOnly ? _Category.birthday : _category;

  bool get _external =>
      widget.mapOnly ||
      widget.birthdayOnly ||
      widget.store.preview ||
      widget.store.guest;

  @override
  void initState() {
    super.initState();
    _preparePublicPlaces();
  }

  @override
  void didUpdateWidget(covariant PsigHospitals oldWidget) {
    super.didUpdateWidget(oldWidget);
    _preparePublicPlaces();
  }

  void _preparePublicPlaces() {
    if (widget.mapActive && !widget.birthdayOnly) {
      _publicPlaces ??= _PublicPlaces.load();
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<Position?> _locate() async {
    if (_locating) return null;
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const PsigException('위치 기능을 켜거나 지역 이름으로 검색해 주세요.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        throw const PsigException('위치 권한을 허용하거나 지역 이름으로 검색해 주세요.');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (mounted) {
        setState(() {
          _position = position;
          _mapRevision++;
        });
      }
      return position;
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PsigException
              ? error.message
              : '현재 위치를 찾지 못했어요. 지역 이름으로 검색해 주세요.',
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _search({bool nearby = false}) async {
    if (_locating) return;
    final term = nearby ? null : _query.text.trim();
    final category = _activeCategory;
    if (term?.isEmpty == true) {
      setState(() => _queryInvalid = true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _queryInvalid = false;
      _error = null;
    });
    if (_external) {
      await _openLink(context, category.searchUrl(term));
      return;
    }
    final position = nearby ? await _locate() : null;
    if (!mounted || !widget.mapActive || (nearby && position == null)) return;
    await Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) => _PlaceResults(
          store: widget.store,
          category: category,
          query: term,
          position: position,
        ),
      ),
    );
  }

  Widget _mapSection() => FutureBuilder<_PublicPlaces?>(
    future: widget.birthdayOnly ? null : _publicPlaces,
    builder: (context, snapshot) {
      final source = snapshot.data;
      final places =
          source?.items
              .where((place) => place.category == _activeCategory)
              .toList() ??
          const [];
      final selected = _selectedPlace;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NeighborhoodMap(
            location: _position,
            revision: _mapRevision,
            onLocate: _locating ? null : _locate,
            places: places,
            selectedPlace: selected?.id,
            onPlace: (place) => setState(() => _selectedPlace = place),
          ),
          if (source != null && places.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => _openLink(context, source.sourceUrl),
                child: Text(
                  '서울 일부 · ${source.attribution}',
                  style: const TextStyle(color: _quiet),
                ),
              ),
            ),
          if (source != null && places.isEmpty && !widget.birthdayOnly)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: const Text(
                '이 유형의 공개 장소가 없어요. 아래에서 지도 검색을 이용해 주세요.',
                style: TextStyle(color: _quiet),
              ),
            ),
          if (selected != null && selected.category == _activeCategory)
            _PublicPlaceDetail(
              place: selected,
              onDismiss: () => setState(() => _selectedPlace = null),
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _paper,
    child: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(17, 12, 17, 22),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Semantics(
                header: true,
                child: Text(
                  widget.birthdayOnly ? '생일 케이크·간식 가게' : '반려동물 지도',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: psigBlackberry,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 9),
              TextField(
                controller: _query,
                enabled: !_locating,
                textInputAction: TextInputAction.search,
                maxLength: 80,
                onSubmitted: (_) => _search(),
                onChanged: (_) {
                  if (_queryInvalid) setState(() => _queryInvalid = false);
                },
                decoration: InputDecoration(
                  hintText: '지역 또는 장소 이름',
                  errorText: _queryInvalid ? '지역 또는 장소 이름을 입력해 주세요.' : null,
                  errorMaxLines: 3,
                  counterText: '',
                  filled: true,
                  fillColor: psigWhite,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _border),
                  ),
                  suffixIcon: IconButton(
                    tooltip: '장소 검색',
                    onPressed: _locating ? null : _search,
                    icon: const Icon(Icons.search_rounded, color: psigPlum),
                  ),
                ),
              ),
              if (!widget.birthdayOnly) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 3,
                  children: [
                    for (final category in _Category.values)
                      if (category != _Category.birthday)
                        ChoiceChip(
                          label: Text(category.label),
                          selected: _category == category,
                          onSelected: _locating
                              ? null
                              : (_) => setState(() {
                                  _category = category;
                                  _selectedPlace = null;
                                  _queryInvalid = false;
                                  _error = null;
                                }),
                          showCheckmark: false,
                          selectedColor: psigPlum,
                          backgroundColor: psigWhite,
                          shape: const StadiumBorder(),
                          side: BorderSide(
                            color: _category == category ? psigPlum : _border,
                          ),
                          labelStyle: TextStyle(
                            color: _category == category
                                ? psigWhite
                                : psigBlackberry,
                            fontWeight: _category == category
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                  ],
                ),
              ],
              if (widget.mapActive) ...[
                const SizedBox(height: 8),
                _mapSection(),
              ],
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _locating ? null : () => _search(nearby: true),
                style: FilledButton.styleFrom(
                  backgroundColor: psigPlum,
                  foregroundColor: psigWhite,
                  minimumSize: const Size(48, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.near_me_outlined, size: 20),
                label: Text(
                  _locating ? '위치 확인 중' : '내 주변 ${_activeCategory.label} 찾기',
                ),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: const TextStyle(color: psigBlackberry),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PublicPlaces {
  const _PublicPlaces(this.attribution, this.sourceUrl, this.items);

  final String attribution;
  final Uri sourceUrl;
  final List<_PublicPlace> items;

  static Future<_PublicPlaces?> load() async {
    try {
      final bundle = jsonDecode(
        await rootBundle.loadString('assets/data/psig_places_seoul.json'),
      );
      if (bundle is! PsigJson) return null;
      final attribution = _text(bundle['attribution']);
      final sourceUrl = Uri.tryParse(_text(bundle['sourceUrl']));
      if (attribution.isEmpty ||
          sourceUrl == null ||
          sourceUrl.scheme != 'https' ||
          sourceUrl.host.isEmpty) {
        return null;
      }
      return _PublicPlaces(
        attribution,
        sourceUrl,
        _rows(bundle['items']).map(_PublicPlace.parse).nonNulls.toList(),
      );
    } on FlutterError {
      return null;
    } on FormatException {
      return null;
    }
  }
}

class _PublicPlace {
  const _PublicPlace(
    this.id,
    this.name,
    this.address,
    this.category,
    this.point,
  );

  final String id, name, address;
  final _Category category;
  final LatLng point;

  String get coordinates => '${point.latitude},${point.longitude}';

  static _PublicPlace? parse(PsigJson item) {
    final id = _text(item['id']);
    final name = _text(item['name']);
    final category = _Category.values
        .where((type) => type.name == item['category'])
        .firstOrNull;
    final latitude = item['lat'];
    final longitude = item['lng'];
    if (id.isEmpty ||
        name.isEmpty ||
        category == null ||
        latitude is! num ||
        longitude is! num ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return null;
    }
    return _PublicPlace(
      id,
      name,
      _text(item['address']),
      category,
      LatLng(latitude.toDouble(), longitude.toDouble()),
    );
  }
}

class _PublicPlaceDetail extends StatelessWidget {
  const _PublicPlaceDetail({required this.place, required this.onDismiss});
  final _PublicPlace place;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: psigWhite,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _border),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 5, 5, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    place.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: '장소 정보 닫기',
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          if (place.address.isNotEmpty)
            Text(place.address, style: const TextStyle(color: _quiet)),
          const Text(
            '이 공개 지도 데이터에는 영업 상태가 없어요.',
            style: TextStyle(color: _quiet),
          ),
          Wrap(
            spacing: 6,
            children: [
              TextButton.icon(
                onPressed: () => _openLink(
                  context,
                  Uri.https('www.google.com', '/maps/dir/', {
                    'api': '1',
                    'destination': place.coordinates,
                  }),
                ),
                icon: const Icon(Icons.directions_outlined),
                label: const Text('길찾기'),
              ),
              TextButton.icon(
                onPressed: () => _openLink(
                  context,
                  Uri.https('www.google.com', '/maps/search/', {
                    'api': '1',
                    'query':
                        '${place.name} ${place.address.isEmpty ? '서울' : place.address}',
                  }),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
                label: const Text('영업 정보 보기'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _NeighborhoodMap extends StatefulWidget {
  const _NeighborhoodMap({
    required this.location,
    required this.revision,
    required this.onLocate,
    required this.places,
    required this.selectedPlace,
    required this.onPlace,
  });

  final Position? location;
  final int revision;
  final VoidCallback? onLocate;
  final List<_PublicPlace> places;
  final String? selectedPlace;
  final ValueChanged<_PublicPlace> onPlace;

  @override
  State<_NeighborhoodMap> createState() => _NeighborhoodMapState();
}

class _NeighborhoodMapState extends State<_NeighborhoodMap> {
  static const _seoul = LatLng(37.5665, 126.978);
  // Reduce saturation while retaining the contrast of map labels.
  static const _tileColors = ColorFilter.matrix([
    0.64,
    0.33,
    0.03,
    0,
    0,
    0.09,
    0.88,
    0.03,
    0,
    0,
    0.09,
    0.33,
    0.58,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);
  static final _tileAttribution = Uri.https(
    'www.openstreetmap.org',
    '/copyright',
  );
  static final _loadTiles =
      kIsWeb || Platform.environment['FLUTTER_TEST'] != 'true';
  final _map = MapController();
  bool _ready = false, _tileFailed = false;
  int _tileGeneration = 0;

  LatLng? get _location => switch (widget.location) {
    final position? => LatLng(position.latitude, position.longitude),
    null => null,
  };

  @override
  void didUpdateWidget(covariant _NeighborhoodMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision && _ready) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final location = _location;
        if (mounted && location != null) _map.move(location, 15);
      });
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _zoomWithModifiedWheel(PointerSignalEvent signal) {
    if (!_ready ||
        signal is! PointerScrollEvent ||
        signal.scrollDelta.dy == 0) {
      return;
    }
    final keys = HardwareKeyboard.instance;
    if (!keys.isControlPressed && !keys.isMetaPressed) return;
    GestureBinding.instance.pointerSignalResolver.register(signal, (event) {
      if (!mounted) return;
      final scroll = event as PointerScrollEvent;
      final camera = _map.camera;
      final zoom = (camera.zoom - scroll.scrollDelta.dy * .005).clamp(
        3.0,
        19.0,
      );
      _map.move(camera.focusedZoomCenter(scroll.localPosition, zoom), zoom);
    });
  }

  Iterable<_PublicPlace> _visiblePlaces(MapCamera camera) sync* {
    final current = widget.places.where(
      (place) => camera.visibleBounds.contains(place.point),
    );
    if (camera.zoom >= 14) {
      yield* current;
      return;
    }
    final positions = <Offset>[];
    final selected = current
        .where((place) => place.id == widget.selectedPlace)
        .firstOrNull;
    if (selected != null) {
      positions.add(camera.latLngToScreenOffset(selected.point));
      yield selected;
    }
    for (final place in current) {
      if (place == selected) continue;
      final offset = camera.latLngToScreenOffset(place.point);
      if (positions.any((other) => (offset - other).distanceSquared < 36 * 36)) {
        continue;
      }
      positions.add(offset);
      yield place;
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = _location;
    final height = (MediaQuery.sizeOf(context).height * .36).clamp(
      180.0,
      310.0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: height,
            child: Semantics(
              label: '주변 지역 지도',
              container: true,
              explicitChildNodes: true,
              child: Listener(
                onPointerSignal: _zoomWithModifiedWheel,
                child: FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: location ?? _seoul,
                    initialZoom: location == null ? 12 : 15,
                    minZoom: 3,
                    maxZoom: 19,
                    backgroundColor: const Color(0xffe9eee8),
                    interactionOptions: const InteractionOptions(
                      flags:
                          InteractiveFlag.all &
                          ~InteractiveFlag.rotate &
                          ~InteractiveFlag.scrollWheelZoom,
                    ),
                    onMapReady: () => _ready = true,
                  ),
                  children: [
                    if (_loadTiles)
                      ColorFiltered(
                        colorFilter: _tileColors,
                        child: TileLayer(
                          key: ValueKey(_tileGeneration),
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.catdog7a067.catdog',
                          maxNativeZoom: 19,
                          errorTileCallback: (_, _, _) {
                            if (mounted && !_tileFailed) {
                              setState(() => _tileFailed = true);
                            }
                          },
                        ),
                      ),
                    if (location != null || widget.places.isNotEmpty)
                      Builder(
                        builder: (context) => MarkerLayer(
                          markers: [
                            for (final place in _visiblePlaces(
                              MapCamera.of(context),
                            ))
                              Marker(
                                key: ValueKey(place.id),
                                point: place.point,
                                height: 46,
                                width: 46,
                                child: IconButton(
                                  tooltip: place.name,
                                  onPressed: () => widget.onPlace(place),
                                  icon: Container(
                                    width: 27,
                                    height: 27,
                                    decoration: BoxDecoration(
                                      color: widget.selectedPlace == place.id
                                          ? psigBlackberry
                                          : psigPlum,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: psigWhite,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Icon(
                                      place.category.markerIcon,
                                      color: psigWhite,
                                      size: 15,
                                    ),
                                  ),
                                ),
                              ),
                            if (location != null)
                              Marker(
                                point: location,
                                child: Semantics(
                                  label: '현재 위치',
                                  container: true,
                                  image: true,
                                  child: const Icon(
                                    Icons.my_location_rounded,
                                    color: psigPlum,
                                    size: 26,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    PositionedDirectional(
                      end: 8,
                      top: 8,
                      child: Material(
                        color: psigWhite,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: _border),
                        ),
                        child: IconButton(
                          tooltip: '내 위치 표시',
                          onPressed: widget.onLocate,
                          icon: const Icon(Icons.my_location_rounded),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: 6,
                      end: 6,
                      bottom: 4,
                      child: Align(
                        alignment: AlignmentDirectional.bottomStart,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: psigWhite,
                            foregroundColor: psigBlackberry,
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => _openLink(context, _tileAttribution),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '© OpenStreetMap contributors',
                              style: TextStyle(fontSize: 11),
                            ),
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
        if (_tileFailed)
          TextButton.icon(
            onPressed: () => setState(() {
              _tileFailed = false;
              _tileGeneration++;
            }),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('지도 다시 불러오기'),
          ),
      ],
    );
  }
}

class _PlaceResults extends StatefulWidget {
  const _PlaceResults({
    required this.store,
    required this.category,
    required this.query,
    required this.position,
  });

  final PsigStore store;
  final _Category category;
  final String? query;
  final Position? position;

  @override
  State<_PlaceResults> createState() => _PlaceResultsState();
}

class _PlaceResultsState extends State<_PlaceResults> {
  List<PsigJson> _places = const [];
  List<PsigJson> _attributions = const [];
  Timer? _expiry;
  bool _loading = false, _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final position = widget.position;
      final result = await widget.store.action('hospital.search', {
        'category': widget.category.name,
        'query': ?widget.query,
        if (position != null) 'lat': position.latitude,
        if (position != null) 'lng': position.longitude,
      });
      if (!mounted) return;
      setState(() {
        _places = _rows(
          result['items'],
        ).where((place) => _text(place['name']).isNotEmpty).toList();
        _attributions = _rows(result['attributions']);
      });
      _scheduleStatusExpiry();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _scheduleStatusExpiry() {
    _expiry?.cancel();
    final now = DateTime.now();
    DateTime? next;
    for (final row in _places) {
      final until = _checkedAt(row)?.add(_statusLifetime);
      if (until != null &&
          until.isAfter(now) &&
          (next == null || until.isBefore(next))) {
        next = until;
      }
    }
    if (next == null) return;
    _expiry = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleStatusExpiry();
    });
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        title: Text('${category.label} 검색'),
        backgroundColor: _paper,
        foregroundColor: psigBlackberry,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: '영업 정보 새로고침',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(17, 8, 17, 24),
              children: [
                if (_loading) ...[
                  const LinearProgressIndicator(color: psigPlum),
                  const SizedBox(height: 8),
                  Semantics(liveRegion: true, child: const Text('장소를 찾고 있어요.')),
                ],
                if (_failed)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _places.isEmpty
                          ? '검색 결과를 불러오지 못했어요.'
                          : '새로고침에 실패했어요. 최근 조회 결과를 표시합니다.',
                    ),
                  )
                else if (!_loading && _places.isEmpty)
                  const Text('검색 결과가 없어요. 다른 지역이나 장소 이름으로 검색해 보세요.'),
                if (_places.isNotEmpty) ...[
                  Text(
                    '${widget.query ?? '내 주변'} · ${_places.length}곳',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: psigBlackberry,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (category == _Category.unmanned)
                    const Text(
                      '무인샵 키워드 검색 결과입니다. 무인 운영 여부는 매장 안내를 확인하세요.',
                      style: TextStyle(color: _quiet, height: 1.4),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      color: psigWhite,
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 5),
                      child: Image.asset(
                        'assets/images/google-maps-attribution.png',
                        width: 98,
                        height: 18,
                        semanticLabel: 'Google Maps',
                      ),
                    ),
                  ),
                  _Attributions(items: _attributions),
                  for (final place in _places) _PlaceResult(place: place),
                ],
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _openLink(context, category.searchUrl(widget.query)),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Google Maps에서 검색'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

List<PsigJson> _rows(Object? value) =>
    value is List ? value.whereType<PsigJson>().toList() : const [];
String _text(Object? value) => value is String ? value.trim() : '';
DateTime? _checkedAt(PsigJson place) =>
    DateTime.tryParse(_text(place['checkedAt']))?.toLocal();

enum _PlaceStatus {
  open('영업 중', Color(0xff2b664a), Color(0xffe6f3e9)),
  closed('영업 종료', Color(0xff374c49), Color(0xffe8efec)),
  temporarilyClosed('임시 휴업', Color(0xff82551f), Color(0xfffbf0da)),
  permanentlyClosed('폐업', Color(0xff843c43), Color(0xfffbebec)),
  unknown('영업 여부 미확인', _quiet, _paper);

  const _PlaceStatus(this.label, this.ink, this.fill);
  final String label;
  final Color ink, fill;

  static _PlaceStatus checked(PsigJson place, DateTime? at) {
    final now = DateTime.now();
    if (at == null ||
        at.isAfter(now.add(const Duration(minutes: 1))) ||
        !now.isBefore(at.add(_statusLifetime))) {
      return unknown;
    }
    return switch (place['status']) {
      'open' => open,
      'closed' => closed,
      'temporarilyClosed' => temporarilyClosed,
      'permanentlyClosed' => permanentlyClosed,
      null when place['openNow'] == true => open,
      null when place['openNow'] == false => closed,
      _ => unknown,
    };
  }
}

class _PlaceResult extends StatelessWidget {
  const _PlaceResult({required this.place});
  final PsigJson place;

  @override
  Widget build(BuildContext context) {
    final name = _text(place['name']);
    final address = _text(place['address']);
    final phone = _text(place['phone']).replaceAll(RegExp(r'[^\d+]'), '');
    final placeId = _text(place['placeId']).isNotEmpty
        ? _text(place['placeId'])
        : _text(place['id']);
    final destination = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': [name, if (address.isNotEmpty) address].join(' '),
      if (placeId.isNotEmpty) 'destination_place_id': placeId,
    });
    final checkedAt = _checkedAt(place);
    final status = _PlaceStatus.checked(place, checkedAt);
    final checkedTime = checkedAt == null
        ? ''
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(checkedAt),
            alwaysUse24HourFormat: true,
          );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: psigWhite,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: _border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 12, 13, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: psigBlackberry,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (address.isNotEmpty)
                Text(address, style: const TextStyle(color: _quiet)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: status.fill,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      child: Text(
                        status.label,
                        style: TextStyle(
                          color: status.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (status != _PlaceStatus.unknown && checkedTime.isNotEmpty)
                    Text(
                      '$checkedTime 조회',
                      style: const TextStyle(color: _quiet),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 3,
                children: [
                  TextButton.icon(
                    onPressed: () => _openLink(context, destination),
                    icon: const Icon(Icons.directions_outlined, size: 19),
                    label: const Text('길찾기'),
                  ),
                  if (phone.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _openLink(
                        context,
                        Uri(scheme: 'tel', path: phone),
                        failure: '통화 앱을 열 수 없어요.',
                      ),
                      icon: const Icon(Icons.call_outlined, size: 18),
                      label: const Text('전화'),
                    ),
                ],
              ),
              _Attributions(items: _rows(place['attributions'])),
            ],
          ),
        ),
      ),
    );
  }
}

class _Attributions extends StatelessWidget {
  const _Attributions({required this.items});
  final List<PsigJson> items;

  @override
  Widget build(BuildContext context) {
    final credits = {
      for (final item in items)
        if (_text(item['provider']).isNotEmpty)
          _text(item['provider']): Uri.tryParse(_text(item['providerUri'])),
    };
    if (credits.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final entry in credits.entries)
          if (entry.value case final uri?
              when uri.scheme == 'https' && uri.host.isNotEmpty)
            TextButton(
              onPressed: () => _openLink(context, uri),
              child: Text(entry.key),
            )
          else
            Text(entry.key, style: const TextStyle(color: _quiet)),
      ],
    );
  }
}

Future<void> _openLink(
  BuildContext context,
  Uri uri, {
  String failure = '지도 앱을 열 수 없어요.',
}) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // The platform may not have an application that can open this URL.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(failure)));
  }
}
