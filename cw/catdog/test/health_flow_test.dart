import 'package:catdog/psig_store.dart';
import 'package:catdog/screens/health.dart';
import 'package:catdog/screens/hospitals.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

Future<void> mount(
  WidgetTester tester,
  Widget widget, {
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          padding: const EdgeInsets.only(top: 24, bottom: 20),
        ),
        child: child!,
      ),
      home: Scaffold(body: widget),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      140,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

PsigHealth health(ProbeStore store, List<Object> routes) => PsigHealth(
  store: store,
  onShop: () => routes.add('shop'),
  onHospitals: () => routes.add('hospitals'),
  onAdvice: routes.add,
);

void main() {
  testWidgets('text check validates, records result and opens consultation', (
    tester,
  ) async {
    final store = ProbeStore();
    addTearDown(store.dispose);
    final routes = <Object>[];
    await mount(tester, health(store, routes));
    await tap(tester, find.text('문진 체크'));
    await tap(tester, find.text('AI 건강 체크 시작'));
    expect(store.calls, isEmpty);
    final field = find.byType(TextFormField);
    await tester.ensureVisible(field);
    await tester.enterText(field, '평소보다 조금 덜 움직여요.');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tap(tester, find.text('오늘'));
    await tap(tester, find.text('AI 건강 체크 시작'));
    expect(find.text('문진 체크 결과'), findsOneWidget);
    expect(store.calls.single.$2['symptoms'], contains('오늘'));
    expect(store.calls.single.$2['requestId'], isNotEmpty);
    expect(store.entitlements['textChecks'], 0);
    await tap(tester, find.text('수의사 상담에 결과 첨부'));
    expect(routes, [store.reports.single]);
  });

  testWidgets('urgent guidance and hospital route require no credits', (
    tester,
  ) async {
    final store = ProbeStore();
    store.entitlements['textChecks'] = 0;
    addTearDown(store.dispose);
    final routes = <Object>[];
    await mount(tester, health(store, routes), scale: 1.6);
    await tap(tester, find.text('무료 응급 안내'));
    final hospital = find.text('동물병원 찾기');
    await tap(tester, hospital);
    expect(store.calls, isEmpty);
    expect(routes, ['hospitals']);
    await tap(tester, find.text('보행 체크'));
    await tap(tester, find.text('쓰러졌거나 불러도 반응이 없어요'));
    expect(find.text('유료 기능'), findsNothing);
    await tap(tester, find.text('병원에 연락'));
    expect(store.calls, isEmpty);
    expect(routes, ['hospitals', 'hospitals']);
  });

  testWidgets(
    'cat video preview and insufficient status work without media permission',
    (tester) async {
      final store = ProbeStore();
      store.selectPet('gureum');
      await store.buy('psig_behavior_case');
      store.insufficient = true;
      addTearDown(store.dispose);
      final routes = <Object>[];
      await mount(tester, health(store, routes));
      await tap(tester, find.text('행동 체크'));
      await tap(tester, find.text('예시 영상 사용'));
      expect(find.text('고양이 행동 영상'), findsOneWidget);
      await tap(tester, find.text('AI 건강 체크 시작'));
      expect(find.text('정보 보완 필요'), findsOneWidget);
      expect(
        store.calls.single.$2['videoPath'],
        'preview/behavior-example.mp4',
      );
      expect(store.calls.single.$2['petId'], 'gureum');
    },
  );

  testWidgets(
    'place preview validates empty input and opens each real category search',
    (tester) async {
      final store = ProbeStore();
      addTearDown(store.dispose);
      final launcher = ProbeLauncher();
      final oldLauncher = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = oldLauncher);
      await mount(tester, PsigHospitals(store: store), scale: 1.6);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byTooltip('지도 확대'), findsNothing);
      await tap(tester, find.byTooltip('장소 검색'));
      expect(find.text('지역 또는 장소 이름을 입력해 주세요.'), findsOneWidget);
      expect(store.calls, isEmpty);
      for (final (label, keyword) in [
        ('동물병원', '동물병원'),
        ('미용실', '반려동물 미용실'),
        ('반려동물샵', '반려동물용품점'),
        ('무인샵', '무인 반려동물용품점'),
      ]) {
        await tap(tester, find.widgetWithText(ChoiceChip, label));
        await tap(tester, find.text('내 주변 $label 찾기'));
        expect(launcher.urls.last.path, '/maps/search/');
        expect(launcher.urls.last.queryParameters['query'], keyword);
      }
      expect(store.calls, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the map pans and zooms with touch and modified wheel', (
    tester,
  ) async {
    final store = ProbeStore();
    addTearDown(store.dispose);
    await mount(tester, PsigHospitals(store: store), scale: 1.6);
    tester.view.physicalSize = const Size(320, 450);
    await tester.pumpAndSettle();
    final mapFinder = find.byType(FlutterMap);
    final controller = tester.widget<FlutterMap>(mapFinder).mapController!;
    final center = tester.getCenter(mapFinder);
    final initialPoint = controller.camera.center;

    expect(find.byTooltip('지도 확대'), findsNothing);
    expect(find.byTooltip('지도 축소'), findsNothing);
    expect(find.byTooltip('내 위치 표시'), findsOneWidget);

    await tester.dragFrom(center, const Offset(50, 0));
    await tester.pumpAndSettle();
    expect(controller.camera.center, isNot(initialPoint));
    final beforeVerticalDrag = controller.camera.center;
    await tester.dragFrom(center, const Offset(0, 42));
    await tester.pumpAndSettle();
    expect(controller.camera.center, isNot(beforeVerticalDrag));

    final beforeDoubleTap = controller.camera.zoom;
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(controller.camera.zoom, greaterThan(beforeDoubleTap));

    final beforePinch = controller.camera.zoom;
    final left = await tester.startGesture(
      center - const Offset(28, 0),
      pointer: 21,
    );
    final right = await tester.startGesture(
      center + const Offset(28, 0),
      pointer: 22,
    );
    await left.moveBy(const Offset(-25, 0));
    await right.moveBy(const Offset(25, 0));
    await left.moveBy(const Offset(-22, 0));
    await right.moveBy(const Offset(22, 0));
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(controller.camera.zoom, greaterThan(beforePinch));

    final beforeWheel = controller.camera.zoom;
    final pageScroll = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final previousOffset = pageScroll.pixels;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: center,
        scrollDelta: const Offset(0, 70),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.camera.zoom, beforeWheel);
    expect(pageScroll.pixels, greaterThan(previousOffset));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: tester.getCenter(mapFinder),
        scrollDelta: const Offset(0, -70),
      ),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(controller.camera.zoom, greaterThan(beforeWheel));
  });

  testWidgets('birthday map opens real nearby and regional shop searches', (
    tester,
  ) async {
    final store = LivePlacesStore();
    addTearDown(store.dispose);
    final launcher = ProbeLauncher();
    final oldLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = oldLauncher);
    await mount(
      tester,
      PsigHospitals(store: store, birthdayOnly: true),
      scale: 1.6,
    );
    expect(find.text('생일 케이크·간식 가게'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    await tap(tester, find.text('내 주변 생일 케이크·간식 찾기'));
    expect(launcher.urls.last.queryParameters['query'], '반려동물 생일 케이크 수제간식');
    await tester.enterText(find.byType(TextField), '마포구');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(launcher.urls.last.queryParameters['query'], '마포구 반려동물 생일 케이크 수제간식');
    expect(store.calls, isEmpty);
  });

  testWidgets('public pins change with filters and offer a real destination', (
    tester,
  ) async {
    const placesAsset = 'assets/data/psig_places_seoul.json';
    rootBundle.evict(placesAsset);
    await rootBundle.loadString(placesAsset);
    final store = ProbeStore();
    addTearDown(store.dispose);
    final launcher = ProbeLauncher();
    final oldLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = oldLauncher);
    await mount(tester, PsigHospitals(store: store), scale: 1.6);
    final mapLayer = find.byType(MarkerLayer);
    expect(tester.widget<MarkerLayer>(mapLayer).markers, isNotEmpty);
    final initial = tester
        .widget<MarkerLayer>(mapLayer)
        .markers
        .map((pin) => pin.key)
        .toSet();
    for (final category in ['미용실', '반려동물샵']) {
      await tap(tester, find.widgetWithText(ChoiceChip, category));
      final pins = tester.widget<MarkerLayer>(mapLayer).markers;
      expect(pins, isNotEmpty);
      expect(pins.any((pin) => initial.contains(pin.key)), isFalse);
    }
    await tap(tester, find.widgetWithText(ChoiceChip, '무인샵'));
    final pin = tester.widget<MarkerLayer>(mapLayer).markers.single;
    expect((pin.child as IconButton).tooltip, '견생냥품 무인24시');
    await tap(tester, find.byTooltip('견생냥품 무인24시'));
    expect(find.text('이 공개 지도 데이터에는 영업 상태가 없어요.'), findsOneWidget);
    expect(find.textContaining('Overture Maps Foundation'), findsOneWidget);
    await tap(tester, find.text('길찾기'));
    expect(launcher.urls.last.path, '/maps/dir/');
    expect(
      launcher.urls.last.queryParameters['destination'],
      '37.5870661,126.9815015',
    );
    await tap(tester, find.text('영업 정보 보기'));
    expect(
      launcher.urls.last.queryParameters['query'],
      contains('종로구 삼청로 131 2층'),
    );
  });

  testWidgets('dog walking paywall and same-request retry', (tester) async {
    final store = ProbeStore();
    addTearDown(store.dispose);
    final routes = <Object>[];
    await mount(tester, health(store, routes), scale: 1.6);
    await tap(tester, find.text('보행 체크'));
    await tap(tester, find.text('이용권 확인'));
    expect(routes, ['shop']);
    await store.buy('psig_walk_case');
    await tester.pumpAndSettle();
    await tap(tester, find.text('보행 체크'));
    await tap(tester, find.text('예시 영상 사용'));
    expect(find.text('강아지 보행 영상'), findsOneWidget);
    store.failNext = true;
    await tap(tester, find.text('AI 건강 체크 시작'));
    expect(find.textContaining('검사를 완료하지 못했어요'), findsOneWidget);
    expect(store.entitlements['walkCredits'], 1);
    await tap(tester, find.text('AI 건강 체크 시작'));
    expect(find.text('보행 체크 결과'), findsOneWidget);
    expect(store.entitlements['walkCredits'], 0);
    expect(store.calls.first.$2['requestId'], store.calls.last.$2['requestId']);
  });

  testWidgets(
    'guest map-only search uses real Google Maps and skips Places calls',
    (tester) async {
      final store = ProbeStore();
      addTearDown(store.dispose);
      final launcher = ProbeLauncher();
      final oldLauncher = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = oldLauncher);
      await mount(
        tester,
        PsigHospitals(store: store, mapOnly: true),
        scale: 1.6,
      );
      await tap(tester, find.text('내 주변 동물병원 찾기'));
      expect(launcher.urls.single.host, 'www.google.com');
      expect(launcher.urls.single.path, '/maps/search/');
      expect(launcher.urls.single.queryParameters['query'], '동물병원');
      expect(store.calls, isEmpty);
      await tester.enterText(find.byType(TextField), '마포구');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(launcher.urls.last.queryParameters['query'], '마포구 동물병원');
      expect(store.calls, isEmpty);
    },
  );

  testWidgets(
    'live results use category, scoped directions, and fresh status',
    (tester) async {
      final store = LivePlacesStore();
      addTearDown(store.dispose);
      final launcher = ProbeLauncher();
      final oldLauncher = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = oldLauncher);
      await mount(tester, PsigHospitals(store: store), scale: 2);
      await tap(tester, find.widgetWithText(ChoiceChip, '무인샵'));
      await tester.enterText(find.byType(TextField), '마포구');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(store.calls.single.$2, {'category': 'unmanned', 'query': '마포구'});
      expect(find.byType(FlutterMap), findsNothing);
      expect(find.bySemanticsLabel('Google Maps'), findsOneWidget);
      expect(find.textContaining('무인 운영 여부'), findsOneWidget);
      expect(find.text('영업 중'), findsOneWidget);
      await tap(tester, find.text('길찾기').first);
      expect(launcher.urls.single.path, '/maps/dir/');
      expect(
        launcher.urls.single.queryParameters['destination_place_id'],
        'place_1',
      );
      expect(
        launcher.urls.single.queryParameters['destination'],
        '연남 반려동물용품 서울 마포구',
      );
      await tester.scrollUntilVisible(find.text('영업 종료'), 180);
      expect(find.text('영업 종료'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('영업 여부 미확인'), 180);
      expect(find.text('영업 여부 미확인'), findsOneWidget);
      await tap(tester, find.byTooltip('영업 정보 새로고침'));
      expect(store.calls.length, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'nearby uses current coordinates and keeps Places off OpenStreetMap',
    (tester) async {
      final store = LivePlacesStore();
      addTearDown(store.dispose);
      final oldLocation = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = ProbeLocation();
      addTearDown(() => GeolocatorPlatform.instance = oldLocation);
      await mount(tester, PsigHospitals(store: store));
      await tap(tester, find.widgetWithText(ChoiceChip, '미용실'));
      await tap(tester, find.text('내 주변 미용실 찾기'));
      expect(store.calls.single.$2, {
        'category': 'grooming',
        'lat': 37.55,
        'lng': 126.92,
      });
      expect(find.byType(FlutterMap), findsNothing);
      Navigator.of(tester.element(find.byType(AppBar))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(FlutterMap), findsOneWidget);
      final marker = tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .singleWhere((marker) => marker.child is Semantics);
      expect(marker.point.latitude, 37.55);
      expect(marker.point.longitude, 126.92);
      expect((marker.child as Semantics).properties.label, '현재 위치');
    },
  );
}

class LivePlacesStore extends ProbeStore {
  @override
  bool get preview => false;

  @override
  Future<PsigJson> action(String action, [PsigJson input = const {}]) async {
    if (action != 'hospital.search') return super.action(action, input);
    calls.add((action, input));
    final now = DateTime.now();
    return {
      'items': [
        {
          'placeId': 'place_1',
          'name': '연남 반려동물용품',
          'address': '서울 마포구',
          'status': 'open',
          'checkedAt': now.toIso8601String(),
        },
        {
          'placeId': 'place_2',
          'name': '다른 용품점',
          'status': 'closed',
          'checkedAt': now.toIso8601String(),
        },
        {
          'placeId': 'place_3',
          'name': '오래 전 정보',
          'status': 'open',
          'checkedAt': now
              .subtract(const Duration(minutes: 20))
              .toIso8601String(),
        },
      ],
    };
  }
}

class ProbeLocation extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 37.55,
    longitude: 126.92,
    timestamp: DateTime.now(),
    accuracy: 10,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

class ProbeStore extends PsigStore {
  ProbeStore() : super.demo();

  final calls = <(String, Map<String, dynamic>)>[];
  bool insufficient = false;
  bool failNext = false;

  @override
  Future<Map<String, dynamic>> action(
    String action, [
    Map<String, dynamic> input = const {},
  ]) async {
    calls.add((action, input));
    if (failNext) {
      failNext = false;
      throw const PsigException('연결 실패');
    }
    final result = await super.action(action, input);
    if (insufficient && action == 'analysis.create') {
      result['status'] = 'insufficient';
    }
    return result;
  }
}

class ProbeLauncher extends UrlLauncherPlatform {
  final urls = <Uri>[];

  @override
  Null get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(Uri.parse(url));
    return true;
  }
}
