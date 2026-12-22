import 'models.dart';

enum RfpPhase {
  initial('입찰 접수'),
  qualification('개찰 후 적격심사'),
  contract('계약 준비');

  const RfpPhase(this.label);
  final String label;
}

enum RfpObligation {
  required('필수'),
  optional('선택'),
  conditional('조건부');

  const RfpObligation(this.label);
  final String label;
}

enum RfpApplication {
  pending('적용 여부 미확인'),
  applies('해당'),
  skip('해당 없음');

  const RfpApplication(this.label);
  final String label;
}

enum RfpMethod {
  upload('파일 첨부'),
  electronic('전산 확인'),
  onsite('방문 제출'),
  post('우편 제출');

  const RfpMethod(this.label);
  final String label;
}

enum RfpStatus {
  missing('준비 전'),
  registered('등록됨'),
  complete('확인 완료'),
  supplement('보완 필요'),
  recheck('재확인 필요');

  const RfpStatus(this.label);
  final String label;
}

enum RfpDisposition {
  active('진행 중'),
  notSubmitted('미제출'),
  withdrawn('철회');

  const RfpDisposition(this.label);
  final String label;
}

enum RfpSubmissionType {
  proposal('제안서 제출'),
  price('가격입찰'),
  other('기타 제출');

  const RfpSubmissionType(this.label);
  final String label;
}

T _pick<T extends Enum>(List<T> options, Object? key, T fallback) =>
    options.where((option) => option.name == key).firstOrNull ?? fallback;

DateTime? rfpTime(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;
String rfpDate(DateTime? date, {bool includeTime = true}) {
  if (date == null) return '미확인';
  final seoul = date.toUtc().add(const Duration(hours: 9));
  String two(int part) => part.toString().padLeft(2, '0');
  final day = [
    seoul.year.toString(),
    two(seoul.month),
    two(seoul.day),
  ].join('.');
  return includeTime ? '$day ${two(seoul.hour)}:${two(seoul.minute)} KST' : day;
}

class RfpItem {
  const RfpItem(this.requirement);
  final Requirement requirement;

  String get id => requirement.id;
  String get title => requirement.title;
  Json get details => requirement.rfp;
  bool get draft => details['draft'] == true;
  RfpPhase get phase =>
      _pick(RfpPhase.values, details['phase'], RfpPhase.initial);
  RfpObligation get obligation => _pick(
    RfpObligation.values,
    details['obligation'],
    RfpObligation.required,
  );
  RfpApplication get application => _pick(
    RfpApplication.values,
    details['application'],
    RfpApplication.pending,
  );
  RfpMethod get method =>
      _pick(RfpMethod.values, details['method'], RfpMethod.upload);
  RfpStatus get status => _pick(
    RfpStatus.values,
    details['state'],
    requirement.status == RequirementStatus.complete
        ? RfpStatus.complete
        : RfpStatus.missing,
  );
  DateTime? get deadline => rfpTime(details['deadline']);
  String? get sourcePath => details['sourcePath'] as String?;
  String? get sourceRef => details['sourceRef'] as String?;
  String? get assignee => details['assignee'] as String?;
  String? get attachment => details['attachment'] as String?;
  String? get evidence => details['evidence'] as String?;
  String? get note => details['note'] as String?;
  bool get unresolved =>
      draft ||
      obligation == RfpObligation.conditional &&
          application == RfpApplication.pending;
  bool get expected =>
      !draft &&
      (obligation == RfpObligation.required ||
          obligation == RfpObligation.conditional &&
              application == RfpApplication.applies);
  bool get sourceKnown =>
      (sourceRef?.trim().isNotEmpty ?? false) || requirement.page != null;
}

class RfpSubmission {
  const RfpSubmission(this.data);
  final Json data;
  String get id => data['id'] as String? ?? 'legacy';
  int get version => (data['version'] as num?)?.toInt() ?? 0;
  DateTime? get at => rfpTime(data['at']);
  String get channel => data['channel'] as String? ?? '제출 경로 미기록';
  RfpSubmissionType? get type => RfpSubmissionType.values
      .where((option) => option.name == data['submissionType'])
      .firstOrNull;
  String get versionLabel => version == 0 ? '기존 제출 일시 기록' : '제출본 V$version';
  String? get evidence => data['evidence'] as String?;
  List<ArchiveFile> get files => _files(data['files']);
  List<ArchiveFile> get receipts => _files(data['receipts']);

  static List<ArchiveFile> _files(Object? value) => (value as List? ?? const [])
      .map((row) => ArchiveFile.fromJson(Map<String, dynamic>.from(row as Map)))
      .toList(growable: false);
}

class RfpWorkspacePlan {
  const RfpWorkspacePlan(this.archive);
  final Archive archive;
  Json get data => archive.workflow;
  String get agency {
    final value = (data['agency'] as String?)?.trim() ?? '';
    return value.isEmpty ? '발주처 미확인' : value;
  }

  DateTime? get deadline => rfpTime(data['deadline']);
  RfpPhase get phase => _pick(RfpPhase.values, data['phase'], RfpPhase.initial);
  RfpDisposition get disposition =>
      _pick(RfpDisposition.values, data['disposition'], RfpDisposition.active);
  String? get correction => data['correction'] as String?;
  String? get bidId => data['bidId'] as String?;
  List<RfpItem> get items =>
      archive.requirements.map(RfpItem.new).toList(growable: false);
  List<RfpItem> get current => items
      .where((item) => item.phase == phase && !item.draft)
      .toList(growable: false);
  List<RfpItem> get required =>
      current.where((item) => item.expected).toList(growable: false);
  List<RfpItem> get pending => required
      .where((item) => item.status != RfpStatus.complete)
      .toList(growable: false);
  List<ArchiveFile> get unreviewedSources {
    final checked = (data['reviewedSources'] as List? ?? const []);
    return archive.files
        .where(
          (file) =>
              file.kind == FileKind.rfp &&
              file.readingIssue != null &&
              !checked.contains(file.path),
        )
        .toList(growable: false);
  }

  List<Json> get sourceExceptions =>
      (data['sourceExceptions'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList(growable: false);
  bool get hasUnreadSources =>
      unreviewedSources.isNotEmpty ||
      sourceExceptions.any((item) => item['reviewed'] != true);

  bool get hasOpenConditions => current.any((item) => item.unresolved);
  List<RfpItem> get drafts =>
      items.where((item) => item.draft).toList(growable: false);
  bool get canFinalize =>
      !hasOpenConditions &&
      drafts.isEmpty &&
      !hasUnreadSources &&
      required.isNotEmpty &&
      required.every((item) => item.sourceKnown);
  bool get confirmed => data['confirmed'] == true && canFinalize;
  bool get ready => confirmed && pending.isEmpty;
  int get completed => required.length - pending.length;
  String get progress =>
      required.isEmpty || !confirmed && completed == required.length
      ? '요건 확인 중'
      : '필수 $completed/${required.length} 완료';
  RfpItem? get nextActionItem =>
      hasUnreadSources || drafts.isNotEmpty || hasOpenConditions
      ? null
      : pending.firstOrNull;
  String get nextAction => hasUnreadSources
      ? '읽지 못한 원문 수동 확인'
      : drafts.isNotEmpty
      ? '구비서류 초안 검토'
      : hasOpenConditions
      ? '조건부 서류 적용 여부 확인'
      : nextActionItem?.title ??
            (confirmed ? '실제 제출 후 제출 기록 남기기' : '현 단계의 필수 요건 확정');
  DateTime? get nextDeadline {
    final deadlines = [
      ...pending.map((item) => item.deadline).whereType<DateTime>(),
      ?deadline,
    ]..sort();
    return deadlines.firstOrNull;
  }

  List<RfpSubmission> get versions => [
    if (archive.submissionVersions.isEmpty && archive.submittedAt != null)
      RfpSubmission({'at': archive.submittedAt!.toUtc().toIso8601String()}),
    ...archive.submissionVersions.map(RfpSubmission.new),
  ];
  List<RfpSubmission> get newestSubmissions => versions
    ..sort((first, second) {
      final a = first.at;
      final b = second.at;
      if (a != null && b != null) {
        final byDate = b.compareTo(a);
        if (byDate != 0) return byDate;
      } else if (a != b) {
        return a == null ? 1 : -1;
      }
      return second.version.compareTo(first.version);
    });
  bool get hasProposal =>
      versions.any((item) => item.type == RfpSubmissionType.proposal);
  bool get hasPrice =>
      versions.any((item) => item.type == RfpSubmissionType.price);
  String get submissionCoverage => !hasProposal && !hasPrice
      ? '제안서·가격입찰 분리 기록 없음'
      : '${hasProposal ? '제안서 기록 있음' : '제안서 미기록'} · ${hasPrice ? '가격입찰 기록 있음' : '가격입찰 미기록'}';
  bool get inProgress =>
      disposition == RfpDisposition.active &&
      (versions.isEmpty || hasProposal != hasPrice);
}

Requirement workspaceRequirement(
  String id,
  String title,
  Json details, {
  int? page,
  String? quote,
}) => Requirement(
  id: id,
  title: title,
  page: page,
  quote: quote,
  status: details['state'] == 'complete'
      ? RequirementStatus.complete
      : details['state'] == 'missing'
      ? RequirementStatus.missing
      : RequirementStatus.review,
  rfp: details,
);

const rfpSubmissionChannels = ['나라장터', '민간 전자조달', '이메일', '방문', '우편', '기타'];
const rfpUploadExtensions = ['pdf', 'docx', 'xlsx'];

abstract interface class VendorWorkspaceStore {
  Future<List<Archive>> loadVendorHistory(String orgId);
  Future<void> updateVendorWorkflow(
    String archiveId,
    String action,
    Json input,
  );
  Future<ArchiveFile> uploadVendorDocument(
    String archiveId,
    String name,
    FileKind kind,
    List<int> bytes, {
    String? readingIssue,
  });
  Future<int> analyzeVendorSource(String archiveId, ArchiveFile file);
}
