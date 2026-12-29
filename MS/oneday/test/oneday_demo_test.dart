import 'package:flutter_test/flutter_test.dart';
import 'package:oneday/jobs.dart';
import 'package:oneday/oneday_demo.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25, 9);

  DemoJob posting(
    DateTime start, {
    int breakMinutes = 30,
    String id = 'test-post',
    bool perTask = false,
  }) => DemoJob(
    id: id,
    title: '테스트 업무',
    business: '테스트 업체',
    neighborhood: homeArea.neighborhood,
    description: '가상 공고입니다.',
    category: JobCategory.cafe,
    areaId: homeArea.id,
    latitude: homeArea.latitude,
    longitude: homeArea.longitude,
    start: start,
    end: start.add(const Duration(hours: 5)),
    pay: 14000,
    hourly: !perTask,
    payByTask: perTask,
    breakMinutes: breakMinutes,
  );

  test('task pay persists and does not appear in daily-pay results', () async {
    String? saved;
    final demo = OnedayDemo(
      clock: () => now,
      save: (value) async => saved = value,
    );
    final job = posting(now.add(const Duration(days: 4)), perTask: true);
    expect(demo.publish(job), isNull);
    await Future<void>.delayed(Duration.zero);

    final restored = OnedayDemo(clock: () => now, saved: saved);
    final posted = restored.jobs.singleWhere((item) => item.id == job.id);
    expect(posted.payLabel, '건당 14,000원');
    expect(JobPayFilter.perTask.matches(posted), isTrue);
    expect(JobPayFilter.daily.matches(posted), isFalse);
  });

  test(
    'posting enforces the exact 72-hour deadline and verifies paid time',
    () {
      final boundary = now.add(const Duration(hours: 72));
      expect(
        postingError(
          posting(boundary.subtract(const Duration(seconds: 1))),
          now,
        ),
        contains('72시간'),
      );
      expect(postingError(posting(boundary), now), isNull);
      expect(
        postingError(posting(boundary, breakMinutes: 300), now),
        contains('휴게시간'),
      );
      final demo = OnedayDemo(clock: () => now);
      final job = posting(boundary);
      expect(demo.publish(job), isNull);
      expect(job.paidMinutes, 270);
      expect(job.expectedPay, 63000);
      expect(demo.publish(job), contains('이미 등록'));
    },
  );

  test('the owner offer never confirms a job before the worker accepts', () {
    var current = now;
    final demo = OnedayDemo(clock: () => current);
    final job = posting(now.add(const Duration(hours: 72)));
    expect(demo.publish(job), isNull);
    expect(demo.offer(job), isFalse);
    expect(demo.apply(job), isTrue);
    expect(demo.apply(job), isFalse);
    expect(demo.accept(job), isFalse);
    expect(demo.offer(job), isTrue);
    expect(demo.filled(job), 0);
    expect(demo.status(job.id), HireStatus.offered);
    expect(demo.accept(job), isTrue);
    expect(demo.filled(job), 1);
    expect(demo.complete(job), isFalse);
    current = job.end;
    expect(demo.complete(job), isTrue);
    expect(demo.status(job.id), HireStatus.completed);
  });

  test(
    'acceptance rejects overlaps and allows a shift at the exact end time',
    () {
      final demo = OnedayDemo(clock: () => now);
      final first = posting(now.add(const Duration(hours: 72)));
      final overlaps = posting(
        first.end.subtract(const Duration(minutes: 1)),
        id: 'overlaps',
      );
      final next = posting(first.end, id: 'next');
      for (final job in [first, overlaps, next]) {
        expect(demo.publish(job), isNull);
        expect(demo.apply(job), isTrue);
        expect(demo.offer(job), isTrue);
      }
      expect(demo.accept(first), isTrue);
      expect(demo.conflictingShift(overlaps)?.id, first.id);
      expect(demo.accept(overlaps), isFalse);
      expect(demo.status(overlaps.id), HireStatus.offered);
      expect(demo.accept(next), isTrue);
    },
  );

  test(
    'notice matching requires consent, area, shift day, category, and pay',
    () {
      final job = posting(now.add(const Duration(hours: 72)));
      final eligible = DemoProfile(
        noticesAllowed: true,
        categories: {JobCategory.cafe},
        minimumGross: 63000,
      );
      expect(matchesDemoNotice(eligible, {job.day}, job), isTrue);
      expect(matchesDemoNotice(eligible, {}, job), isFalse);
      expect(matchesDemoNotice(DemoProfile(), {job.day}, job), isFalse);
      expect(
        matchesDemoNotice(
          DemoProfile(noticesAllowed: true, categories: {JobCategory.event}),
          {job.day},
          job,
        ),
        isFalse,
      );
      expect(
        matchesDemoNotice(
          DemoProfile(noticesAllowed: true, areaIds: {'yeouido'}),
          {job.day},
          job,
        ),
        isFalse,
      );
      expect(
        matchesDemoNotice(
          DemoProfile(noticesAllowed: true, minimumGross: 63001),
          {job.day},
          job,
        ),
        isFalse,
      );
    },
  );

  test(
    'local snapshots preserve dates, availability, favorites and applications',
    () async {
      String? saved;
      final local = OnedayDemo(
        clock: () => now,
        save: (snapshot) async => saved = snapshot,
      );
      final job = local.discoverable.first;
      local.toggleFavorite(job.id);
      local.toggleAvailability(job.day);
      local.apply(job);
      await Future<void>.delayed(Duration.zero);

      final restored = OnedayDemo(
        saved: saved,
        clock: () => now.add(const Duration(days: 1)),
      );
      expect(restored.isFavorite(job.id), isTrue);
      expect(restored.isAvailable(job.day), isTrue);
      expect(restored.status(job.id), HireStatus.applied);
      expect(
        restored.jobs.firstWhere((item) => item.id == job.id).start,
        job.start,
      );
    },
  );
}
