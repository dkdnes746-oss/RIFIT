typedef Json = Map<String, dynamic>;

enum CompanyRole {
  buyer('도입기업'),
  vendor('운영기업');

  const CompanyRole(this.label);
  final String label;
}

enum BidKind {
  public('공공'),
  private('민간 공개');

  const BidKind(this.label);
  final String label;
}

enum RequirementStatus {
  missing('미제출'),
  review('검토 필요'),
  complete('확인 완료');

  const RequirementStatus(this.label);
  final String label;
}

class Bid {
  const Bid({
    required this.id,
    required this.title,
    required this.agency,
    required this.field,
    required this.kind,
    required this.deadline,
    required this.sourceUrl,
    this.changeNotice,
    this.engagement,
  });

  factory Bid.fromJson(String id, Json data) => Bid(
    id: id,
    title: data['title'] as String,
    agency: data['agency'] as String,
    field: data['field'] as String,
    kind: BidKind.values.byName(data['kind'] as String),
    deadline: DateTime.parse(data['deadline'] as String),
    sourceUrl: Uri.tryParse(data['sourceUrl'] as String? ?? ''),
    changeNotice: data['changeNotice'] as String?,
    engagement: data['engagement'] as String?,
  );

  final String id;
  final String title;
  final String agency;
  final String field;
  final BidKind kind;
  final DateTime deadline;
  final Uri? sourceUrl;
  final String? changeNotice;
  final String? engagement;

  int get daysRemaining {
    final korea = DateTime.now().toUtc().add(const Duration(hours: 9));
    final closes = deadline.toUtc().add(const Duration(hours: 9));
    return DateTime.utc(
      closes.year,
      closes.month,
      closes.day,
    ).difference(DateTime.utc(korea.year, korea.month, korea.day)).inDays;
  }

  String get deadlineLabel {
    if (!deadline.isAfter(DateTime.now())) return '마감';
    return daysRemaining <= 0 ? '오늘 마감' : 'D-$daysRemaining';
  }
}

class Organization {
  const Organization({
    required this.id,
    required this.name,
    required this.role,
    required this.access,
    required this.plan,
    required this.hasPublishedRfp,
    this.industry,
  });

  factory Organization.fromJson(String id, Json data, String access) =>
      Organization(
        id: id,
        name: data['name'] as String,
        role: CompanyRole.values.byName(data['role'] as String),
        access: access,
        plan: data['plan'] as String? ?? 'free',
        hasPublishedRfp: data['hasPublishedRfp'] == true,
        industry: data['industry'] is String ? data['industry'] as String : null,
      );

  final String id;
  final String name;
  final CompanyRole role;
  final String access;
  final String plan;
  final bool hasPublishedRfp;
  final String? industry;

  bool get isAdmin => access == 'admin';
  bool get hasPremiumAlerts => plan == 'paid';
}

class Requirement {
  const Requirement({
    required this.id,
    required this.title,
    required this.status,
    this.page,
    this.quote,
    this.rfp = const {},
  });

  factory Requirement.fromJson(Json data) => Requirement(
    id: data['id'] as String,
    title: data['title'] as String,
    status: RequirementStatus.values.byName(data['status'] as String),
    page: (data['page'] as num?)?.toInt(),
    quote: data['quote'] as String?,
    rfp: (data['rfp'] as Map?)?.cast<String, dynamic>() ?? const {},
  );

  final String id;
  final String title;
  final RequirementStatus status;
  final int? page;
  final String? quote;
  final Json rfp;

  Json toJson() => {
    'id': id,
    'title': title,
    'status': status.name,
    'page': page,
    'quote': quote,
    if (rfp.isNotEmpty) 'rfp': rfp,
  };

  Requirement withStatus(RequirementStatus value) => Requirement(
    id: id,
    title: title,
    status: value,
    page: page,
    quote: quote,
    rfp: rfp,
  );
}

enum FileKind {
  rfp('RFP 원문'),
  proposal('제안서'),
  quote('견적서'),
  other('제출 서류');

  const FileKind(this.label);
  final String label;
}

class ArchiveFile {
  const ArchiveFile({
    required this.path,
    required this.name,
    required this.kind,
    required this.uploadedAt,
    this.readingIssue,
  });

  factory ArchiveFile.fromJson(Json data) => ArchiveFile(
    path: data['path'] as String,
    name: data['name'] as String,
    kind: FileKind.values.byName(data['kind'] as String),
    uploadedAt: DateTime.parse(data['uploadedAt'] as String),
    readingIssue: data['readingIssue'] as String?,
  );

  final String path;
  final String name;
  final FileKind kind;
  final DateTime uploadedAt;
  final String? readingIssue;

  Json toJson() => {
    'path': path,
    'name': name,
    'kind': kind.name,
    'uploadedAt': uploadedAt.toUtc().toIso8601String(),
    if (readingIssue != null) 'readingIssue': readingIssue,
  };
}

class TeamMember {
  const TeamMember(this.id, this.name, this.access);
  factory TeamMember.fromJson(Json data) => TeamMember(
    data['id'] as String,
    data['name'] as String,
    data['access'] as String,
  );
  final String id;
  final String name;
  final String access;
  bool get isAdmin => access == 'admin';
}

class Assignment {
  const Assignment(this.name, this.date, {this.previous});
  factory Assignment.fromJson(Json data) => Assignment(
    data['name'] as String,
    DateTime.parse(data['date'] as String),
    previous: data['previous'] as String?,
  );
  final String name;
  final DateTime date;
  final String? previous;
}

class Archive {
  const Archive({
    required this.id,
    required this.title,
    this.requirements = const [],
    this.files = const [],
    this.assignee,
    this.assignments = const [],
    this.submittedAt,
    this.workflow = const {},
    this.submissionVersions = const [],
  });

  factory Archive.fromJson(String id, Json data) => Archive(
    id: id,
    title: data['title'] as String,
    requirements: (data['requirements'] as List? ?? const [])
        .map(
          (row) => Requirement.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false),
    files: (data['files'] as List? ?? const [])
        .map(
          (row) => ArchiveFile.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false),
    assignee: data['assigneeName'] as String?,
    submittedAt: DateTime.tryParse(data['submittedAt'] as String? ?? ''),
    workflow: (data['workflow'] as Map?)?.cast<String, dynamic>() ?? const {},
    submissionVersions: (data['submissionVersions'] as List? ?? const [])
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList(growable: false),
    assignments: (data['assignments'] as List? ?? const [])
        .map(
          (row) => Assignment.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false),
  );

  final String id;
  final String title;
  final List<Requirement> requirements;
  final List<ArchiveFile> files;
  final String? assignee;
  final List<Assignment> assignments;
  final DateTime? submittedAt;
  final Json workflow;
  final List<Json> submissionVersions;

  Json toJson() => {
    'title': title,
    'requirements': requirements.map((item) => item.toJson()).toList(),
    'files': files.map((file) => file.toJson()).toList(),
    'assigneeName': assignee,
    'assignments': [
      for (final item in assignments)
        {
          'name': item.name,
          'date': item.date.toIso8601String(),
          'previous': item.previous,
        },
    ],
    'submittedAt': submittedAt?.toIso8601String(),
    'workflow': workflow,
    'submissionVersions': submissionVersions,
  };

  Archive withPlanning({
    Json? plan,
    List<Requirement>? requirements,
    List<Json>? versions,
    DateTime? firstSubmission,
  }) => Archive(
    id: id,
    title: title,
    requirements: requirements ?? this.requirements,
    files: files,
    assignee: assignee,
    assignments: assignments,
    submittedAt: submittedAt ?? firstSubmission,
    workflow: plan ?? workflow,
    submissionVersions: versions ?? submissionVersions,
  );

  int get completed => requirements
      .where((item) => item.status == RequirementStatus.complete)
      .length;
  Archive withRequirements(List<Requirement> items) => Archive(
    id: id,
    title: title,
    files: files,
    requirements: items,
    assignee: assignee,
    assignments: assignments,
    submittedAt: submittedAt,
    workflow: workflow,
    submissionVersions: submissionVersions,
  );
  Archive withFile(ArchiveFile file) => Archive(
    id: id,
    title: title,
    files: [file, ...files],
    requirements: requirements,
    assignee: assignee,
    assignments: assignments,
    submittedAt: submittedAt,
    workflow: workflow,
    submissionVersions: submissionVersions,
  );
  Archive withAssignee(String name) => Archive(
    id: id,
    title: title,
    files: files,
    requirements: requirements,
    assignee: name,
    submittedAt: submittedAt,
    workflow: workflow,
    submissionVersions: submissionVersions,
    assignments: [
      Assignment(name, DateTime.now(), previous: assignee),
      ...assignments,
    ],
  );
  Archive submitted(DateTime date) => Archive(
    id: id,
    title: title,
    files: files,
    requirements: requirements,
    assignee: assignee,
    assignments: assignments,
    submittedAt: submittedAt ?? date,
    workflow: workflow,
    submissionVersions: submissionVersions,
  );
}

class Supplier {
  const Supplier({
    required this.name,
    required this.expertise,
    required this.source,
    required this.verifiedAt,
    required this.metrics,
    this.performance,
  });

  factory Supplier.fromJson(Json data) => Supplier(
    name: data['name'] as String,
    expertise: data['expertise'] as String,
    source: data['source'] as String?,
    verifiedAt: data['verifiedAt'] as String?,
    performance: data['performance'] as String?,
    metrics: Map<String, List<double?>>.fromEntries(
      (data['metrics'] as Map? ?? const {}).entries.map(
        (entry) => MapEntry(
          entry.key as String,
          (entry.value as List)
              .map((value) => (value as num?)?.toDouble())
              .toList(growable: false),
        ),
      ),
    ),
  );

  final String name;
  final String expertise;
  final String? source;
  final String? verifiedAt;
  final Map<String, List<double?>> metrics;
  final String? performance;
}

class Comparison {
  const Comparison({
    required this.years,
    required this.suppliers,
    required this.remaining,
  });

  factory Comparison.fromJson(Json data) => Comparison(
    years: List<int>.from(data['years'] as List),
    suppliers: (data['suppliers'] as List)
        .map((row) => Supplier.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList(growable: false),
    remaining: (data['remaining'] as num?)?.toInt(),
  );

  final List<int> years;
  final List<Supplier> suppliers;
  final int? remaining;
}

class WorkspaceData {
  const WorkspaceData({
    this.organization,
    this.saved = const {},
    this.archives = const [],
    this.alertKinds = const {},
  });

  final Organization? organization;
  final Set<String> saved;
  final List<Archive> archives;
  final Set<BidKind> alertKinds;
}

class WorkspaceException implements Exception {
  const WorkspaceException(this.message);
  final String message;
}
