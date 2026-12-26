import 'package:flutter_test/flutter_test.dart';
import 'package:oneday/jobs.dart';

void main() {
  final jobs = demoJobs(DateTime.utc(2026, 12, 23, 15));

  test('combines search, Korean date, time, category and distance', () {
    final target = jobs.first;
    final date = koreaTime(target.start);
    expect(date.day, 27);
    final visible = filterJobs(
      jobs,
      query: '서교 카페',
      date: DateTime.utc(date.year, date.month, date.day),
      fromMinute: 17 * 60,
      toMinute: 21 * 60,
      category: JobCategory.cafe,
      radiusKm: 1,
    );
    expect(visible.map((job) => job.id), [target.id]);
    expect(
      filterJobs(visible, radiusKm: 1, fromMinute: 17 * 60, toMinute: 20 * 60),
      isEmpty,
    );
  });

  test('uses straight-line distance and sorts the remaining results', () {
    expect(distanceFromSearchCenter(searchLatitude, searchLongitude), 0);
    final nearby = filterJobs(jobs, radiusKm: 3);
    final wider = filterJobs(jobs, radiusKm: 5);
    expect(nearby.length, 8);
    expect(wider.length, 10);
    expect(
      wider.map((job) => job.distanceKm),
      orderedEquals(wider.map((job) => job.distanceKm).toList()..sort()),
    );
  });

  test('availability includes exact endpoints and crosses Korean midnight', () {
    final cafe = jobs.first;
    final exact = AvailabilityWindow(
      cafe.day,
      startMinute: 17 * 60,
      endMinute: 21 * 60,
    );
    expect(exact.contains(cafe), isTrue);
    expect(
      AvailabilityWindow(cafe.day, startMinute: 17 * 60 + 1).contains(cafe),
      isFalse,
    );
    expect(
      AvailabilityWindow(cafe.day, endMinute: 21 * 60 - 1).contains(cafe),
      isFalse,
    );

    final nextMorning = jobs[4];
    final overnight = AvailabilityWindow(
      nextMorning.day.subtract(const Duration(days: 1)),
      startMinute: 23 * 60,
      endMinute: 1440 + 12 * 60,
    );
    expect(overnight.contains(nextMorning), isTrue);
    expect(filterJobs(jobs, availability: overnight).map((job) => job.id), [
      nextMorning.id,
    ]);
  });
}
