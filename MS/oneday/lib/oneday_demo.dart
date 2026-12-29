import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'jobs.dart';

enum HireStatus {
  applied('지원 완료'),
  offered('채용 제안'),
  confirmed('채용 확정'),
  completed('근무 완료');

  const HireStatus(this.label);
  final String label;
}

class DemoProfile {
  DemoProfile({
    this.nickname = '테스트 구직자',
    Set<String> areaIds = const {'hongdae'},
    Set<JobCategory> categories = const {},
    this.minimumGross = 0,
    this.noticesAllowed = false,
  }) : areaIds = Set.unmodifiable(areaIds),
       categories = Set.unmodifiable(categories);

  final String nickname;
  final Set<String> areaIds;
  final Set<JobCategory> categories;
  final int minimumGross;
  final bool noticesAllowed;

  Map<String, Object> toJson() => {
    'nickname': nickname,
    'areas': areaIds.toList(),
    'categories': categories.map((category) => category.name).toList(),
    'minimumGross': minimumGross,
    'noticesAllowed': noticesAllowed,
  };

  factory DemoProfile.fromJson(Map<String, dynamic> json) => DemoProfile(
    nickname: json['nickname'] as String,
    areaIds: (json['areas'] as List).cast<String>().toSet(),
    categories: (json['categories'] as List)
        .map((name) => JobCategory.values.byName(name as String))
        .toSet(),
    minimumGross: json['minimumGross'] as int,
    noticesAllowed: json['noticesAllowed'] as bool,
  );
}

bool matchesDemoNotice(
  DemoProfile profile,
  Set<DateTime> available,
  DemoJob job,
) {
  final lastWorkDay = koreaDay(job.end.subtract(const Duration(minutes: 1)));
  return profile.noticesAllowed &&
      profile.areaIds.contains(job.areaId) &&
      (profile.categories.isEmpty ||
          profile.categories.contains(job.category)) &&
      job.expectedPay >= profile.minimumGross &&
      available.contains(job.day) &&
      available.contains(lastWorkDay);
}

String? postingError(DemoJob job, DateTime now) {
  if (job.start.isBefore(now.add(const Duration(hours: 72)))) {
    return '근무 시작 72시간 전까지만 공고를 등록할 수 있어요.';
  }
  if (job.durationMinutes <= 0 ||
      job.breakMinutes < 0 ||
      job.breakMinutes >= job.durationMinutes) {
    return '근무시간과 휴게시간을 확인해 주세요.';
  }
  if (job.pay <= 0 || job.positions <= 0) {
    return '급여와 모집 인원을 확인해 주세요.';
  }
  if ([
    job.business,
    job.title,
    job.description,
  ].any((value) => value.trim().isEmpty)) {
    return '업체명, 공고 제목, 업무 내용을 입력해 주세요.';
  }
  if (!jobAreas.any((area) => area.id == job.areaId)) {
    return '공개할 동네나 역을 선택해 주세요.';
  }
  return null;
}

typedef DemoMessage = ({String text, DateTime at});

class OnedayDemo extends ChangeNotifier {
  OnedayDemo({DateTime Function()? clock, String? saved, this._save})
    : _clock = clock ?? DateTime.now {
    _anchor = _clock();
    if (saved != null) {
      try {
        _restore(jsonDecode(saved) as Map<String, dynamic>);
      } catch (error) {
        debugPrint(
          'Could not restore Oneday demo settings: ${error.runtimeType}',
        );
        _anchor = _clock();
      }
    }
    final samples = demoJobs(_anchor);
    final previous = samples.first;
    final pastStart = koreaShiftStart(
      koreaDay(_anchor).subtract(const Duration(days: 2)),
      13 * 60,
    );
    _samples = [
      ...samples,
      DemoJob(
        id: 'demo-history',
        title: '카페 오후 포장 보조',
        business: previous.business,
        neighborhood: previous.neighborhood,
        category: previous.category,
        latitude: previous.latitude,
        longitude: previous.longitude,
        start: pastStart,
        end: pastStart.add(const Duration(hours: 4)),
        pay: previous.pay,
        hourly: true,
        description: previous.description,
        breakMinutes: 30,
      ),
    ];
  }

  final DateTime Function() _clock;
  final Future<void> Function(String)? _save;
  Future<void> _writes = Future.value();
  late DateTime _anchor;
  late final List<DemoJob> _samples;
  JobArea _searchArea = homeArea;
  DemoProfile _profile = DemoProfile();
  Set<DateTime> _available = {};
  Set<String> _favorites = {};
  Map<String, HireStatus> _applications = {
    'demo-8': HireStatus.confirmed,
    'demo-history': HireStatus.completed,
  };
  Map<String, List<DemoMessage>> _messages = {};
  List<DemoJob> _posts = [];

  DateTime get now => _clock();
  DateTime get today => koreaDay(now);
  JobArea get searchArea => _searchArea;
  DemoProfile get profile => _profile;
  List<DemoJob> get jobs => [..._posts.reversed, ..._samples];
  List<DemoJob> get discoverable =>
      jobs.where((job) => job.start.isAfter(now)).toList();
  List<DemoJob> get favorites =>
      jobs.where((job) => isFavorite(job.id)).toList();
  List<DemoJob> get applications =>
      jobs.where((job) => status(job.id) != null).toList();
  List<DemoJob> get ownedPosts => jobs;
  bool isFavorite(String id) => _favorites.contains(id);
  bool isAvailable(DateTime day) => _available.contains(day);
  HireStatus? status(String id) => _applications[id];
  List<DemoMessage> messages(String id) =>
      List.unmodifiable(_messages[id] ?? []);

  int filled(DemoJob job) => switch (status(job.id)) {
    HireStatus.confirmed || HireStatus.completed => 1,
    _ => 0,
  };

  bool isOpen(DemoJob job) =>
      now.isBefore(job.start) && filled(job) < job.positions;

  bool canApply(DemoJob job) => isOpen(job) && status(job.id) == null;
  bool canOffer(DemoJob job) =>
      isOpen(job) && status(job.id) == HireStatus.applied;
  bool canAccept(DemoJob job) =>
      isOpen(job) &&
      status(job.id) == HireStatus.offered &&
      conflictingShift(job) == null;

  DemoJob? conflictingShift(DemoJob job) => jobs
      .where(
        (other) =>
            other.id != job.id &&
            status(other.id) == HireStatus.confirmed &&
            job.start.isBefore(other.end) &&
            other.start.isBefore(job.end),
      )
      .firstOrNull;
  bool canComplete(DemoJob job) =>
      !now.isBefore(job.end) && status(job.id) == HireStatus.confirmed;

  void moveSearchTo(JobArea area) {
    if (_searchArea == area) return;
    _searchArea = area;
    notifyListeners();
  }

  void toggleFavorite(String id) {
    if (!_favorites.remove(id)) _favorites.add(id);
    _changed();
  }

  void toggleAvailability(DateTime day) {
    if (day.isBefore(today)) return;
    if (!_available.remove(day)) _available.add(day);
    _changed();
  }

  void updateProfile(DemoProfile profile) {
    _profile = profile;
    _changed();
  }

  bool apply(DemoJob job) =>
      _transition(job, canApply(job), HireStatus.applied);
  bool offer(DemoJob job) =>
      _transition(job, canOffer(job), HireStatus.offered);
  bool accept(DemoJob job) =>
      _transition(job, canAccept(job), HireStatus.confirmed);
  bool complete(DemoJob job) =>
      _transition(job, canComplete(job), HireStatus.completed);

  bool _transition(DemoJob job, bool allowed, HireStatus next) {
    if (!allowed) return false;
    _applications[job.id] = next;
    _changed();
    return true;
  }

  void sendMessage(DemoJob job, String text) {
    final message = text.trim();
    if (message.isEmpty || status(job.id) == null) return;
    (_messages[job.id] ??= []).add((text: message, at: now.toUtc()));
    _changed();
  }

  String? publish(DemoJob job) {
    final error = postingError(job, now);
    if (error != null) return error;
    if (jobs.any((item) => item.id == job.id)) return '이미 등록한 공고예요.';
    _posts.add(job);
    _changed();
    return null;
  }

  List<String> noticePreview(DemoJob job) {
    final candidateDays = {
      for (var offset = 3; offset <= 30; offset++)
        today.add(Duration(days: offset)),
    };
    final fixtures = [
      (
        name: '샘플 구직자 A',
        profile: DemoProfile(
          areaIds: {'hongdae', 'hapjeong', 'hongik', 'mangwon'},
          categories: {
            JobCategory.cafe,
            JobCategory.restaurant,
            JobCategory.retail,
          },
          minimumGross: 45000,
          noticesAllowed: true,
        ),
        days: candidateDays,
      ),
      (
        name: '샘플 구직자 B',
        profile: DemoProfile(
          areaIds: {'sinchon', 'sangsu', 'gongdeok', 'yeouido'},
          categories: {JobCategory.retail, JobCategory.event},
          minimumGross: 60000,
          noticesAllowed: true,
        ),
        days: candidateDays
            .where((day) => day.weekday >= DateTime.saturday)
            .toSet(),
      ),
      (
        name: '샘플 구직자 C',
        profile: DemoProfile(areaIds: jobAreas.map((area) => area.id).toSet()),
        days: candidateDays,
      ),
    ];
    return [
      if (matchesDemoNotice(_profile, _available, job)) '내 구직자 프로필',
      for (final candidate in fixtures)
        if (matchesDemoNotice(candidate.profile, candidate.days, job))
          candidate.name,
    ];
  }

  void _changed() {
    final save = _save;
    if (save != null) {
      final snapshot = jsonEncode(_toJson());
      _writes = _writes.then((_) => save(snapshot)).catchError((Object error) {
        debugPrint('Could not save Oneday demo settings: ${error.runtimeType}');
      });
    }
    notifyListeners();
  }

  Map<String, Object> _toJson() => {
    'anchor': _anchor.toIso8601String(),
    'profile': _profile.toJson(),
    'available': _available.map((day) => day.toIso8601String()).toList(),
    'favorites': _favorites.toList(),
    'applications': _applications.map(
      (id, status) => MapEntry(id, status.name),
    ),
    'posts': _posts.map(_postToJson).toList(),
    'messages': _messages.map(
      (id, messages) => MapEntry(id, [
        for (final message in messages)
          {'text': message.text, 'at': message.at.toIso8601String()},
      ]),
    ),
  };

  void _restore(Map<String, dynamic> data) {
    final anchor = DateTime.parse(data['anchor'] as String);
    final profile = DemoProfile.fromJson(
      data['profile'] as Map<String, dynamic>,
    );
    final available = (data['available'] as List)
        .map((day) => DateTime.parse(day as String))
        .toSet();
    final favorites = (data['favorites'] as List).cast<String>().toSet();
    final applications = (data['applications'] as Map<String, dynamic>).map(
      (id, status) => MapEntry(id, HireStatus.values.byName(status as String)),
    );
    final posts = (data['posts'] as List)
        .map((post) => _postFromJson(post as Map<String, dynamic>))
        .toList();
    final messages = (data['messages'] as Map<String, dynamic>).map(
      (id, items) => MapEntry(id, [
        for (final item in (items as List).cast<Map<String, dynamic>>())
          (
            text: item['text'] as String,
            at: DateTime.parse(item['at'] as String),
          ),
      ]),
    );
    _anchor = anchor;
    _profile = profile;
    _available = available;
    _favorites = favorites;
    _applications = applications;
    _posts = posts;
    _messages = messages;
  }

  static Map<String, Object> _postToJson(DemoJob job) => {
    'id': job.id,
    'title': job.title,
    'business': job.business,
    'category': job.category.name,
    'area': job.areaId,
    'start': job.start.toIso8601String(),
    'end': job.end.toIso8601String(),
    'pay': job.pay,
    'hourly': job.hourly,
    'payByTask': job.payByTask,
    'description': job.description,
    'breakMinutes': job.breakMinutes,
    'positions': job.positions,
  };

  static DemoJob _postFromJson(Map<String, dynamic> json) {
    final area = jobAreas.firstWhere((area) => area.id == json['area']);
    return DemoJob(
      id: json['id'] as String,
      title: json['title'] as String,
      business: json['business'] as String,
      neighborhood: area.neighborhood,
      category: JobCategory.values.byName(json['category'] as String),
      latitude: area.latitude,
      longitude: area.longitude,
      start: DateTime.parse(json['start'] as String),
      end: DateTime.parse(json['end'] as String),
      pay: json['pay'] as int,
      hourly: json['hourly'] as bool,
      payByTask: json['payByTask'] as bool? ?? false,
      description: json['description'] as String,
      breakMinutes: json['breakMinutes'] as int,
      positions: json['positions'] as int,
      areaId: area.id,
    );
  }
}
