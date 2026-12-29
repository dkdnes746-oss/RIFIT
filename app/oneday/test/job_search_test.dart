import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneday/jobs.dart';
import 'package:oneday/main.dart';
import 'package:oneday/oneday_account.dart';
import 'package:oneday/oneday_demo.dart';

final _now = DateTime.utc(2026, 12, 25, 0);

Future<OnedayDemo> _show(
  WidgetTester tester,
  Size size, {
  OnedayRole? role,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  const maps = MethodChannel('com.rifit.oneday/maps');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(maps, (_) async => false);
  addTearDown(() => messenger.setMockMethodCallHandler(maps, null));
  final demo = OnedayDemo(clock: () => _now);
  await tester.pumpWidget(OnedayApp(demo: demo, demoRole: role));
  await tester.pumpAndSettle();
  return demo;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) =>
    _tap(tester, find.byType(BackButton).hitTestable());

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _browseAll(WidgetTester tester) async {
  await _tap(tester, _key('시간대 선택'));
  await _tap(tester, find.text('전체 공고 보기'));
}

void main() {
  for (final role in OnedayRole.values) {
    testWidgets('a ${role.name} demo only shows its selected role', (
      tester,
    ) async {
      await _show(tester, const Size(390, 844), role: role);
      final employer = role == OnedayRole.employer;
      expect(
        find.text(employer ? '공고 관리' : '틈알바').hitTestable(),
        findsOneWidget,
      );
      expect(find.text(employer ? '틈알바' : '공고 관리').hitTestable(), findsNothing);
      expect(_key('switch-role'), findsNothing);
    });
  }

  testWidgets('틈알바 opens one shift search with an optional task-pay filter', (
    tester,
  ) async {
    await _show(tester, const Size(390, 844));
    expect(find.text('틈알바'), findsOneWidget);
    expect(find.text('내 시간 안에 끝나는 알바'), findsOneWidget);
    expect(_key('근무 형태'), findsNothing);

    await _tap(tester, _key('시간대 선택'));
    await _tap(tester, find.text('시간에 맞는 공고 보기'));
    expect(_key('map-pin-demo-0'), findsOneWidget);
    expect(_key('map-pin-demo-2'), findsNothing);

    await _browseAll(tester);
    await _tap(tester, _key('급여 선택'));
    await _tap(tester, find.text('건당 공고'));
    expect(_key('map-pin-demo-2'), findsOneWidget);
    expect(_key('map-pin-demo-1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('weekly timetable shows saved and confirmed shifts by day', (
    tester,
  ) async {
    final demo = await _show(tester, const Size(390, 844));
    final saved = demo.discoverable.first;
    final confirmed = demo.applications.firstWhere(
      (job) => demo.status(job.id) == HireStatus.confirmed,
    );
    demo.toggleFavorite(saved.id);
    demo.toggleFavorite(confirmed.id);

    await _tap(tester, find.text('내 일정').hitTestable());
    await _tap(tester, find.byTooltip('다음 주'));
    final visibleTooltips = tester
        .widgetList<Tooltip>(find.byType(Tooltip))
        .map((tooltip) => tooltip.message);
    final savedShift =
        '${saved.title}, ${timeLabel(saved.startMinute)}–${saved.shiftEndLabel}';
    final confirmedShift =
        '${confirmed.title}, ${timeLabel(confirmed.startMinute)}–${confirmed.shiftEndLabel}';
    expect(visibleTooltips, contains('찜, $savedShift'));
    expect(visibleTooltips, contains('확정, $confirmedShift'));
    expect(visibleTooltips, isNot(contains('찜, $confirmedShift')));

    await _tap(tester, _key('week-day-${saved.day.toIso8601String()}'));
    expect(find.text(saved.title).hitTestable(), findsOneWidget);
    await _tap(tester, find.text('이날 틈알바 보기'));
    expect(
      find.textContaining(dateLabel(saved.day)).hitTestable(),
      findsWidgets,
    );
    expect(_key('map-pin-${saved.id}'), findsOneWidget);
    expect(_key('map-pin-demo-1'), findsNothing);

    await _tap(tester, find.text('내 일정').hitTestable());
    final scheduleView = Scrollable.of(tester.element(find.text('월간 달력')));
    scheduleView.position.jumpTo(0);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('월간 달력'));
    expect(_key('calendar-${saved.day.toIso8601String()}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop filters the same jobs in results and map pins', (
    tester,
  ) async {
    final demo = await _show(tester, const Size(1440, 960));
    expect(find.text('테스트 지도'), findsOneWidget);
    await _browseAll(tester);
    expect(find.text('공고 8개'), findsOneWidget);

    await _tap(tester, _key('업종 선택'));
    await _tap(tester, find.widgetWithText(ListTile, '카페'));
    expect(find.text('공고 2개'), findsOneWidget);
    expect(_key('map-pin-demo-0'), findsOneWidget);
    expect(_key('map-pin-demo-1'), findsNothing);
    await _tap(tester, _key('급여 선택'));
    await _tap(tester, find.text('시급 13,000원 이상'));
    expect(find.text('공고 1개'), findsOneWidget);
    expect(_key('map-pin-demo-4'), findsNothing);
    final shiftDay = demo.discoverable.first.day;
    await _tap(tester, _key('날짜 선택'));
    await _tap(tester, find.widgetWithText(ListTile, dateLabel(shiftDay)));
    await _tap(tester, _key('거리 선택'));
    await _tap(tester, find.text('1 km 이내'));
    expect(find.text('공고 1개'), findsOneWidget);

    await tester.enterText(_key('job-search'), '일치하지 않는 검색어');
    await tester.pumpAndSettle();
    expect(find.text('조건에 맞는 공고가 없어요'), findsOneWidget);
    await _tap(tester, find.text('초기화').first);
    await _browseAll(tester);
    await _tap(tester, _key('지역 선택'));
    await tester.enterText(_key('region-search'), '여의도');
    await tester.pumpAndSettle();
    await _tap(tester, _key('area-yeouido'));
    expect(demo.searchArea.id, 'yeouido');
    expect(_key('map-pin-demo-8'), findsOneWidget);
    expect(find.text('행사 등록 데스크 운영'), findsWidgets);

    final map = _key('test-map-canvas');
    final origin = tester.getTopLeft(map);
    await tester.dragFrom(
      origin + const Offset(156, 142),
      const Offset(125, 54),
    );
    await tester.pumpAndSettle();
    expect(_key('search-this-area'), findsOneWidget);
    await _tap(tester, _key('search-this-area'));
    expect(demo.searchArea.id, 'map-search');
    expect(_key('search-this-area'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'desktop returns to the same map and supports apply, offer and accept',
    (tester) async {
      final demo = await _show(tester, const Size(1440, 960));
      await _browseAll(tester);
      await _tap(tester, _key('map-pin-demo-1'));
      final selectedCard = _key('result-demo-1');
      expect(selectedCard, findsOneWidget);
      expect(
        tester.getTopLeft(selectedCard).dy,
        lessThan(tester.getTopLeft(_key('result-demo-0')).dy),
      );

      await tester.enterText(_key('job-search'), '모모');
      await tester.pumpAndSettle();
      final mapOrigin = tester.getTopLeft(_key('test-map-canvas'));
      await tester.dragFrom(
        mapOrigin + const Offset(155, 141),
        const Offset(67, 21),
      );
      await tester.pumpAndSettle();
      final pinPosition = tester.getCenter(_key('map-pin-demo-0'));
      await _tap(tester, _key('favorite-demo-0'));
      expect(demo.isFavorite('demo-0'), isTrue);
      await _tap(tester, _key('open-application-demo-0'));
      expect(find.text('업무 소개'), findsOneWidget);
      await _tap(tester, _key('detail-apply'));
      expect(demo.status('demo-0'), HireStatus.applied);
      await _back(tester);
      expect(
        tester.widget<TextField>(_key('job-search')).controller!.text,
        '모모',
      );
      expect(_key('map-pin-demo-0'), findsOneWidget);
      expect(tester.getCenter(_key('map-pin-demo-0')), pinPosition);

      await _tap(tester, _key('switch-role'));
      await _tap(tester, _key('owner-job-demo-0'));
      await _tap(tester, _key('employer-offer'));
      expect(demo.status('demo-0'), HireStatus.offered);
      await _back(tester);
      await _tap(tester, _key('switch-role'));
      await _tap(tester, _key('job-card-demo-0'));
      expect(find.text('채용 제안 수락하기'), findsOneWidget);
      await _tap(tester, _key('detail-apply'));
      expect(demo.status('demo-0'), HireStatus.confirmed);
      await _back(tester);
      await _tap(tester, find.text('내 일정').hitTestable());
      expect(find.text('예정 근무'), findsOneWidget);
      expect(find.text('완료 근무'), findsOneWidget);
      expect(find.text('테이크아웃 카페 마감 보조').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '390px view has a draggable panel, stable list toggle and saved jobs',
    (tester) async {
      final demo = await _show(tester, const Size(390, 844));
      expect(find.text('테스트 지도'), findsOneWidget);
      await _browseAll(tester);
      final handle = _key('sheet-grab-handle');
      final before = tester.getTopLeft(handle).dy;
      await tester.drag(handle, const Offset(0, -220));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(handle).dy, lessThan(before - 30));
      await _tap(tester, _key('favorite-demo-0'));
      expect(demo.isFavorite('demo-0'), isTrue);
      final card = _key('job-card-demo-0');
      await tester.ensureVisible(card);
      final position = Scrollable.of(tester.element(card)).position.pixels;
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('업무 소개'), findsOneWidget);
      await _back(tester);
      expect(Scrollable.of(tester.element(card)).position.pixels, position);

      await _tap(tester, _key('view-목록'));
      expect(find.text('테스트 지도'), findsNothing);
      expect(find.text('공고 8개'), findsOneWidget);
      await _tap(tester, find.text('찜').hitTestable());
      expect(find.text('찜한 공고'), findsOneWidget);
      expect(_key('job-card-demo-0'), findsOneWidget);
      await _tap(tester, find.text('탐색').hitTestable());
      expect(find.text('테스트 지도'), findsNothing);
      await _tap(tester, _key('view-지도'));
      expect(find.text('테스트 지도'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a time and date change replaces both pins and recommendations', (
    tester,
  ) async {
    await _show(tester, const Size(1440, 960));
    expect(find.text('공고 2개'), findsOneWidget);
    expect(_key('map-pin-demo-0'), findsOneWidget);
    expect(_key('map-pin-demo-4'), findsOneWidget);
    expect(_key('map-pin-demo-1'), findsNothing);
    expect(find.text('가능한 시간 안에 끝나요'), findsWidgets);

    await _tap(tester, _key('시간대 선택'));
    await _tap(tester, _key('availability-day-4'));
    await _tap(tester, find.text('종료 시간'));
    final dialogFields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(dialogFields.at(0), '15');
    await tester.enterText(dialogFields.at(1), '00');
    await _tap(tester, find.text('선택'));
    await _tap(tester, _key('apply-availability'));
    expect(find.text('공고 1개'), findsOneWidget);
    expect(_key('map-pin-demo-1'), findsOneWidget);
    expect(_key('result-demo-1'), findsOneWidget);
    expect(_key('map-pin-demo-3'), findsNothing);
    expect(_key('map-pin-demo-0'), findsNothing);

    await _tap(tester, _key('업종 선택'));
    await _tap(tester, find.widgetWithText(ListTile, '행사'));
    expect(find.text('조건에 맞는 공고가 없어요'), findsOneWidget);
    expect(find.text('공고 0개'), findsOneWidget);
    expect(_key('map-pin-demo-3'), findsNothing);
    expect(_key('map-pin-demo-1'), findsNothing);
    expect(find.text('일할 시간 변경'), findsOneWidget);
    expect(find.text('거리 변경'), findsOneWidget);
    expect(find.textContaining('00:00–15:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('390px owner form reviews and publishes a new demo job', (
    tester,
  ) async {
    final demo = await _show(tester, const Size(390, 844));
    await _tap(tester, _key('switch-role'));
    await _tap(tester, _key('new-post'));

    for (final (key, text) in const [
      ('post-business', '테스트 매장'),
      ('post-title', '테스트 오전 업무'),
      ('post-description', '가상의 손님 안내 실습입니다.'),
      ('post-payout', '15000'),
    ]) {
      final field = _key(key);
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
    }
    await _tap(tester, _key('post-review'));
    expect(find.text('등록 전 확인'), findsOneWidget);
    expect(find.text('유급 5시간 30분 · 휴게 30분 · 1명 모집'), findsOneWidget);
    await _tap(tester, _key('post-publish'));
    expect(demo.discoverable.first.title, '테스트 오전 업무');
    expect(find.text('테스트 오전 업무').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
