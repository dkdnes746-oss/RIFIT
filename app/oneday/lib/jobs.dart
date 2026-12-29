import 'dart:math' as math;

const searchLatitude = 37.5536;
const searchLongitude = 126.9195;
const searchArea = '홍대·합정';
const _koreaOffset = Duration(hours: 9);

class JobArea {
  const JobArea(
    this.id,
    this.label,
    this.neighborhood,
    this.latitude,
    this.longitude,
  );

  final String id;
  final String label;
  final String neighborhood;
  final double latitude;
  final double longitude;
}

const homeArea = JobArea(
  'hongdae',
  searchArea,
  '마포구',
  searchLatitude,
  searchLongitude,
);

const jobAreas = [
  homeArea,
  JobArea('hongik', '홍대입구역', '동교동', 37.5572, 126.9240),
  JobArea('hapjeong', '합정역', '합정동', 37.5495, 126.9137),
  JobArea('mangwon', '망원역', '망원동', 37.5560, 126.9101),
  JobArea('sangsu', '상수역', '상수동', 37.5478, 126.9228),
  JobArea('sinchon', '신촌역', '창천동', 37.5551, 126.9369),
  JobArea('gongdeok', '공덕역', '공덕동', 37.5440, 126.9515),
  JobArea('yeouido', '여의도역', '여의도동', 37.5216, 126.9243),
];

enum JobCategory {
  cafe('카페'),
  restaurant('식당'),
  retail('판매'),
  event('행사');

  const JobCategory(this.label);
  final String label;
}

enum JobPayUnit {
  hourly('시급'),
  daily('일급'),
  perTask('건당');

  const JobPayUnit(this.label);
  final String label;
}

DateTime koreaTime(DateTime time) => time.toUtc().add(_koreaOffset);

DateTime koreaDay(DateTime time) {
  final korea = koreaTime(time);
  return DateTime.utc(korea.year, korea.month, korea.day);
}

DateTime koreaShiftStart(DateTime day, int minutes) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).add(Duration(minutes: minutes) - _koreaOffset);

String durationLabel(int minutes) {
  if (minutes == 0) return '없음';
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  return [
    if (hours > 0) '$hours시간',
    if (remainder > 0) '$remainder분',
  ].join(' ');
}

String dateLabel(DateTime date) =>
    '${date.month}.${date.day} (${['월', '화', '수', '목', '금', '토', '일'][date.weekday - 1]})';

String timeLabel(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

class AvailabilityWindow {
  const AvailabilityWindow(
    this.day, {
    this.startMinute = 0,
    this.endMinute = 1440,
  }) : assert(startMinute >= 0 && startMinute < 1440),
       assert(endMinute > startMinute && endMinute < 2880);

  final DateTime day;
  final int startMinute;
  final int endMinute;

  String get timeRange {
    final end = endMinute > 1440
        ? '익일 ${timeLabel(endMinute % 1440)}'
        : timeLabel(endMinute);
    return '${timeLabel(startMinute)}–$end';
  }

  bool contains(DemoJob job) =>
      !job.start.isBefore(koreaShiftStart(day, startMinute)) &&
      !job.end.isAfter(koreaShiftStart(day, endMinute));
}

String won(int amount) {
  final digits = amount.toString();
  return '${digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}원';
}

class DemoJob {
  const DemoJob({
    required this.id,
    required this.title,
    required this.business,
    required this.neighborhood,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.start,
    required this.end,
    required this.pay,
    required this.hourly,
    required this.description,
    this.breakMinutes = 0,
    this.positions = 1,
    this.areaId = 'hongdae',
    this.payByTask = false,
  }) : assert(!hourly || !payByTask);

  final String id;
  final String title;
  final String business;
  final String neighborhood;
  final JobCategory category;
  final double latitude;
  final double longitude;
  final DateTime start;
  final DateTime end;
  final int pay;
  final bool hourly;
  final String description;
  final int breakMinutes;
  final int positions;
  final String areaId;
  final bool payByTask;

  JobPayUnit get payUnit => payByTask
      ? JobPayUnit.perTask
      : (hourly ? JobPayUnit.hourly : JobPayUnit.daily);

  double get distanceKm => distanceFromSearchCenter(latitude, longitude);
  double distanceFrom(JobArea area) =>
      distanceFromSearchCenter(latitude, longitude, area: area);

  String distanceFromLabel(JobArea area) =>
      '${distanceFrom(area).toStringAsFixed(1)} km';
  String get payType => payUnit.label;
  String get payLabel => '$payType ${won(pay)}';
  String get distanceLabel => '${distanceKm.toStringAsFixed(1)} km';
  int get durationMinutes => end.difference(start).inMinutes;
  int get paidMinutes => math.max(0, durationMinutes - breakMinutes);
  int get expectedPay => hourly ? (pay * paidMinutes / 60).round() : pay;
  DateTime get day => koreaDay(start);
  double get publicLatitude => (latitude * 1000).round() / 1000;
  double get publicLongitude => (longitude * 1000).round() / 1000;
  int get startMinute => koreaTime(start).hour * 60 + koreaTime(start).minute;
  int get endMinute => startMinute + durationMinutes;
  String get shiftEndLabel => endMinute < 1440
      ? timeLabel(endMinute)
      : '익일 ${timeLabel(endMinute % 1440)}';
  String get shiftLabel =>
      '${dateLabel(day)} · ${timeLabel(startMinute)}–$shiftEndLabel';
}

double distanceFromSearchCenter(
  double latitude,
  double longitude, {
  JobArea area = homeArea,
}) {
  const radians = math.pi / 180;
  final halfLatitude = (latitude - area.latitude) * radians / 2;
  final halfLongitude = (longitude - area.longitude) * radians / 2;
  final a =
      math.pow(math.sin(halfLatitude), 2) +
      math.cos(area.latitude * radians) *
          math.cos(latitude * radians) *
          math.pow(math.sin(halfLongitude), 2);
  return 12742 * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
}

enum JobPayFilter {
  any('급여'),
  hourly('시급 13,000원 이상'),
  daily('일급 80,000원 이상'),
  perTask('건당 공고'),
  gross('예상 수입 60,000원 이상');

  const JobPayFilter(this.label);
  final String label;

  bool matches(DemoJob job) => switch (this) {
    any => true,
    hourly => job.hourly && job.pay >= 13000,
    daily => job.payUnit == JobPayUnit.daily && job.pay >= 80000,
    perTask => job.payByTask,
    gross => job.expectedPay >= 60000,
  };
}

List<DemoJob> filterJobs(
  Iterable<DemoJob> jobs, {
  String query = '',
  JobCategory? category,
  DateTime? date,
  int? fromMinute,
  int? toMinute,
  AvailabilityWindow? availability,
  int radiusKm = 3,
  JobArea area = homeArea,
  JobPayFilter pay = JobPayFilter.any,
}) {
  final terms = query.trim().toLowerCase().split(RegExp(r'\s+'));
  final matches = jobs.where((job) {
    final day = koreaTime(job.start);
    final text =
        '${job.title} ${job.business} ${job.neighborhood} '
                '${job.category.label} ${area.label}'
            .toLowerCase();
    return job.distanceFrom(area) <= radiusKm &&
        pay.matches(job) &&
        (category == null || job.category == category) &&
        (availability == null || availability.contains(job)) &&
        (date == null ||
            (date.year == day.year &&
                date.month == day.month &&
                date.day == day.day)) &&
        (fromMinute == null || job.startMinute >= fromMinute) &&
        (toMinute == null || job.endMinute <= toMinute) &&
        terms.every(text.contains);
  }).toList();
  matches.sort((left, right) {
    final byDistance = left
        .distanceFrom(area)
        .compareTo(right.distanceFrom(area));
    return byDistance != 0 ? byDistance : left.start.compareTo(right.start);
  });
  return matches;
}

List<DemoJob> demoJobs(DateTime now) {
  final koreaNow = koreaTime(now);
  final base = DateTime.utc(
    koreaNow.year,
    koreaNow.month,
    koreaNow.day,
  ).subtract(_koreaOffset);
  const entries =
      <
        ({
          String title,
          String business,
          String neighborhood,
          JobCategory category,
          double latitude,
          double longitude,
          int offset,
          int hour,
          int duration,
          int pay,
          bool hourly,
          String description,
        })
      >[
        (
          title: '테이크아웃 카페 마감 보조',
          business: '모모 커피바',
          neighborhood: '서교동',
          category: JobCategory.cafe,
          latitude: 37.5540,
          longitude: 126.9221,
          offset: 3,
          hour: 17,
          duration: 4,
          pay: 13000,
          hourly: true,
          description:
              '주문한 음료와 디저트를 전달하고, 영업 종료 후 바와 테이블을 정리해요. 마감 순서는 현장에서 안내해 드려요.',
        ),
        (
          title: '주말 점심 홀 서빙',
          business: '사이 식탁',
          neighborhood: '합정동',
          category: JobCategory.restaurant,
          latitude: 37.5510,
          longitude: 126.9159,
          offset: 4,
          hour: 11,
          duration: 4,
          pay: 14000,
          hourly: true,
          description:
              '점심 손님 안내와 음식 전달을 도와요. 주문 접수는 매장 직원이 맡고, 교대 전에 함께 업무를 확인해요.',
        ),
        (
          title: '소품 편집숍 진열 정리',
          business: '오후 상점',
          neighborhood: '상수동',
          category: JobCategory.retail,
          latitude: 37.5477,
          longitude: 126.9237,
          offset: 5,
          hour: 13,
          duration: 5,
          pay: 68000,
          hourly: false,
          description: '입고 상품 한 묶음을 분류하고 진열대 재고를 확인해요. 작은 소품과 문구류가 중심이에요.',
        ),
        (
          title: '플리마켓 입장 안내',
          business: '망원 마켓팀',
          neighborhood: '망원동',
          category: JobCategory.event,
          latitude: 37.5562,
          longitude: 126.9095,
          offset: 4,
          hour: 10,
          duration: 7,
          pay: 98000,
          hourly: false,
          description: '방문객에게 행사장 위치를 안내하고 입장 대기줄을 정리해요. 야외 근무와 실내 휴게 공간이 있어요.',
        ),
        (
          title: '베이커리 오전 포장 보조',
          business: '연남 빵작업실',
          neighborhood: '연남동',
          category: JobCategory.cafe,
          latitude: 37.5633,
          longitude: 126.9254,
          offset: 3,
          hour: 8,
          duration: 4,
          pay: 12500,
          hourly: true,
          description: '예약 주문에 맞춰 빵을 포장하고 라벨을 붙여요. 생산 장비를 사용하지 않고 포장과 진열을 도와요.',
        ),
        (
          title: '저녁 주방 준비 보조',
          business: '신촌 주방',
          neighborhood: '창천동',
          category: JobCategory.restaurant,
          latitude: 37.5561,
          longitude: 126.9384,
          offset: 6,
          hour: 16,
          duration: 5,
          pay: 14500,
          hourly: true,
          description: '재료를 소분하고 조리대와 식기를 정리해요. 업무 시작 전에 위생 교육을 진행해요.',
        ),
        (
          title: '전시 설치 현장 지원',
          business: '마포 전시팀',
          neighborhood: '성산동',
          category: JobCategory.event,
          latitude: 37.5672,
          longitude: 126.9003,
          offset: 7,
          hour: 10,
          duration: 6,
          pay: 90000,
          hourly: false,
          description: '가벼운 안내물과 전시 라벨을 배치해요. 무거운 장비는 담당자가 옮겨요.',
        ),
        (
          title: '팝업 스토어 판매 보조',
          business: '프레임 스토어',
          neighborhood: '동교동',
          category: JobCategory.retail,
          latitude: 37.5585,
          longitude: 126.9266,
          offset: 8,
          hour: 12,
          duration: 6,
          pay: 82000,
          hourly: false,
          description: '방문객에게 제품 위치와 옵션을 안내해요. 포장과 상품 보충을 도와요.',
        ),
        (
          title: '행사 등록 데스크 운영',
          business: '여의 행사팀',
          neighborhood: '여의도동',
          category: JobCategory.event,
          latitude: 37.5227,
          longitude: 126.9222,
          offset: 9,
          hour: 9,
          duration: 6,
          pay: 96000,
          hourly: false,
          description: '행사 참가자 이름표를 전달하고 세션 위치를 안내해요.',
        ),
        (
          title: '팝업 마감 재고 확인',
          business: '공덕 편집실',
          neighborhood: '공덕동',
          category: JobCategory.retail,
          latitude: 37.5442,
          longitude: 126.9575,
          offset: 10,
          hour: 17,
          duration: 4,
          pay: 13500,
          hourly: true,
          description: '남은 재고를 수량표와 대조하고 상품을 포장해요.',
        ),
      ];
  return [
    for (final (index, item) in entries.indexed)
      DemoJob(
        id: 'demo-$index',
        title: item.title,
        business: item.business,
        neighborhood: item.neighborhood,
        category: item.category,
        latitude: item.latitude,
        longitude: item.longitude,
        start: base.add(Duration(days: item.offset, hours: item.hour)),
        end: base.add(
          Duration(days: item.offset, hours: item.hour + item.duration),
        ),
        pay: item.pay,
        hourly: item.hourly,
        payByTask: index == 2,
        description: item.description,
        breakMinutes: 30,
        positions: 1 + index % 3,
        areaId: switch (index) {
          1 => 'hapjeong',
          2 => 'sangsu',
          3 => 'mangwon',
          5 => 'sinchon',
          7 => 'hongik',
          8 => 'yeouido',
          9 => 'gongdeok',
          _ => homeArea.id,
        },
      ),
  ];
}
