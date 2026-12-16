import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import 'models.dart';
import 'vendor_bids.dart';
import 'vendor_workspace.dart';
import 'vendor_workspace_demo.dart';
import 'repository.dart';
import 'workspace_preview_storage.dart';

class DemoRepository implements RifitRepository {
  DemoRepository({CompanyRole role = CompanyRole.vendor, this.previewStorage}) {
    _organization = _makeOrg('리핏 예시 워크스페이스', role);
    if (role == CompanyRole.vendor) _opened.addAll(vendorWorkspaceSamples());
  }

  static const _done = RequirementStatus.complete;
  static const seedRequirements = [
    Requirement(id: 'general', title: '사업자등록증', status: _done, page: 4),
    Requirement(id: 'plan', title: '현장 운영 계획서', status: _done, page: 4),
    Requirement(id: 'staff', title: '운영 인력 배치표', status: _done, page: 4),
    Requirement(id: 'training', title: '안전교육 계획', status: _done, page: 5),
    Requirement(id: 'privacy', title: '개인정보 처리 서약서', status: _done, page: 5),
    Requirement(id: 'quote', title: '견적서', status: _done, page: 5),
    Requirement(
      id: 'evidence',
      title: '최근 3년 유사 사업 실적증명서',
      status: RequirementStatus.missing,
      page: 4,
      quote: '최근 3년 이내의 유사 사업 실적증명서를 제출해야 합니다.',
    ),
    Requirement(
      id: 'seal',
      title: '가격산출내역서 직인',
      status: RequirementStatus.review,
      page: 5,
      quote: '가격산출내역서의 직인란을 담당자가 확인해야 합니다.',
    ),
  ];
  final _sessions = StreamController<String?>.broadcast();
  final _saved = <String>{};
  final _bookmarkedKinds = <String, BidKind>{};
  final WorkspacePreviewStorage? previewStorage;
  late final Future<void> _restored = _restoreWorkspace();

  Future<void> _restoreWorkspace() async {
    final storage = previewStorage;
    if (storage == null || _organization.role != CompanyRole.vendor) return;
    final saved = await storage.read('bids');
    final bookmarks = saved['bookmarks'] as Map? ?? const {};
    for (final entry in bookmarks.entries) {
      final kind = BidKind.values
          .where((kind) => kind.name == entry.value)
          .firstOrNull;
      if (entry.key is String && kind != null)
        _bookmarkedKinds[entry.key as String] = kind;
    }
    _saved.addAll(_bookmarkedKinds.keys);
    final archives = await storage.read('archives');
    for (final entry in archives.entries) {
      _opened[entry.key] = Archive.fromJson(
        entry.key,
        Map<String, dynamic>.from(entry.value as Map),
      );
    }
  }

  Future<void> _saveArchive(
    Archive next, {
    String? filePath,
    Uint8List? bytes,
  }) async {
    final storage = previewStorage;
    if (storage != null && _organization.role == CompanyRole.vendor) {
      await storage.write(
        'archives',
        {
          for (final archive in _opened.values)
            if (archive.id != next.id) archive.id: archive.toJson(),
          next.id: next.toJson(),
        },
        filePath: filePath,
        bytes: bytes,
      );
    }
    _opened[next.id] = next;
  }

  Future<void> saveNotice(VendorBidNotice notice, bool saved) =>
      _saveBookmark(notice.id, notice.kind, saved);

  Future<void> _saveBookmark(String id, BidKind kind, bool saved) async {
    _requireVendor();
    await _restored;
    final next = {..._bookmarkedKinds};
    if (saved) {
      next[id] = kind;
    } else {
      next.remove(id);
    }
    await previewStorage?.write('bids', {
      'bookmarks': next.map((id, kind) => MapEntry(id, kind.name)),
    });
    _bookmarkedKinds
      ..clear()
      ..addAll(next);
    saved ? _saved.add(id) : _saved.remove(id);
  }

  Future<List<VendorBidNotice>> bookmarkedNotices() async {
    _requireVendor();
    await _restored;
    final notices = <VendorBidNotice>[];
    for (final entry in _bookmarkedKinds.entries) {
      try {
        notices.add(await vendorBidDetail(entry.value, entry.key));
      } on WorkspaceException {
        // A removed notice stays bookmarked, but cannot be opened or imported.
      }
    }
    return notices;
  }

  Future<String> prepareNotice(VendorBidNotice notice) async {
    _requireVendor();
    await _restored;
    final existing = _opened[notice.id];
    if (existing != null) return existing.id;
    final reference = [
      notice.sample ? '체험용 공고의 구비서류' : '공고의 제출서류',
      if (notice.number case final number?) number,
    ].join(' · ');
    await _saveArchive(
      Archive(
        id: notice.id,
        title: notice.title,
        requirements: [
          for (final (index, title) in notice.requiredDocuments.indexed)
            workspaceRequirement('notice-$index', title, {
              'phase': 'initial',
              'obligation': 'required',
              'method': 'upload',
              'state': 'missing',
              'sourceRef': reference,
              'deadline': notice.deadline?.toUtc().toIso8601String(),
            }),
        ],
        workflow: {
          'agency': notice.agency,
          'bidId': notice.id,
          'deadline': notice.deadline?.toUtc().toIso8601String(),
          'phase': 'initial',
          'confirmed': false,
        },
      ),
    );
    return notice.id;
  }

  final _alerts = <BidKind>{BidKind.public};
  final _opened = <String, Archive>{
    'logistics': Archive(
      id: 'logistics',
      title: '물류센터 인력운영 위탁',
      requirements: seedRequirements,
      files: [
        ArchiveFile(
          path: 'sample-rfp',
          name: '물류센터 제안요청서.pdf',
          kind: FileKind.rfp,
          uploadedAt: DateTime.utc(2026, 11, 27),
        ),
        ArchiveFile(
          path: 'sample-proposal',
          name: '지난 입찰 제안서.pdf',
          kind: FileKind.proposal,
          uploadedAt: DateTime.utc(2025, 11, 18),
        ),
        ArchiveFile(
          path: 'sample-quote',
          name: '지난 입찰 견적서.pdf',
          kind: FileKind.quote,
          uploadedAt: DateTime.utc(2025, 11, 18),
        ),
      ],
    ),
  };
  final _uploads = <String, Uint8List>{};
  final _analyzed = <String>{};
  final _extraBids = <Bid>[];
  final _services = <String>{};
  final _team = <TeamMember>[
    const TeamMember('demo-admin', '예시 관리자', 'admin'),
    const TeamMember('demo-member', '예시 담당자', 'member'),
  ];
  final _compared = <String>{};
  final _privateAlertIds = <String>{};
  final _vendorInterests = <String>{};
  bool vendorBidDemoSubscription = false;
  late Organization _organization;
  bool _signedIn = true;
  bool _registered = false;

  Organization _makeOrg(String name, CompanyRole role) => Organization(
    id: 'demo',
    name: name,
    role: role,
    access: 'admin',
    plan: 'free',
    hasPublishedRfp: _registered,
  );

  @override
  bool get isDemo => true;
  @override
  Stream<String?> get sessions async* {
    yield _signedIn ? 'demo' : null;
    yield* _sessions.stream;
  }

  @override
  Future<void> signIn() async {
    _signedIn = true;
    _sessions.add('demo');
  }

  @override
  Future<void> signOut() async {
    _signedIn = false;
    vendorBidDemoSubscription = false;
    _vendorInterests.clear();
    _privateAlertIds.clear();
    _sessions.add(null);
  }

  @override
  Future<List<Bid>> listBids() async {
    final now = DateTime.now();
    return [
      Bid(
        id: 'logistics',
        title: '물류센터 인력운영 위탁',
        agency: '예시 공공기관',
        field: '물류 인력 운영',
        kind: BidKind.public,
        deadline: now.add(const Duration(days: 7)),
        sourceUrl: null,
      ),
      Bid(
        id: 'contact',
        title: '고객센터 운영 파트너 모집',
        agency: '예시 민간기업',
        field: '고객 상담',
        kind: BidKind.private,
        deadline: now.add(const Duration(days: 11)),
        sourceUrl: null,
      ),
      Bid(
        id: 'facility',
        title: '공공시설 안내 인력 운영',
        agency: '예시 공공기관',
        field: '현장 인력 운영',
        kind: BidKind.public,
        deadline: now.add(const Duration(days: 15)),
        sourceUrl: null,
      ),
      ..._extraBids,
    ]..sort((a, b) => a.deadline.compareTo(b.deadline));
  }

  void _requireVendor() {
    if (!_signedIn || _organization.role != CompanyRole.vendor) {
      throw const WorkspaceException('공급기업으로 로그인하세요.');
    }
  }

  void _requireBidDemoSubscription() {
    _requireVendor();
    if (!vendorBidDemoSubscription) {
      throw const WorkspaceException('유효한 구독이 있어야 민간 공고를 열 수 있습니다.');
    }
  }

  @override
  Future<bool> vendorBidPrivateAccess() async {
    _requireVendor();
    return vendorBidDemoSubscription;
  }

  @override
  Future<VendorBidPage> vendorBidPage(
    BidKind kind,
    VendorBidQuery query, {
    Json? cursor,
  }) async {
    _requireVendor();
    if (kind == BidKind.private && !vendorBidDemoSubscription) {
      return const VendorBidPage(subscriptionRequired: true);
    }
    return sampleVendorBidPage(kind, query);
  }

  @override
  Future<VendorBidNotice> vendorBidDetail(BidKind kind, String id) async {
    _requireVendor();
    if (kind == BidKind.private) _requireBidDemoSubscription();
    final notice = sampleVendorBids(kind)
        .where((bid) => bid.id == id)
        .firstOrNull;
    if (notice == null) throw const WorkspaceException('열람할 수 없는 공고입니다.');
    return notice;
  }

  @override
  Future<VendorBidDownload> vendorBidDownload(String id, String fileId) async {
    _requireBidDemoSubscription();
    throw const WorkspaceException('체험용 공고에는 첨부파일이 없습니다.');
  }

  @override
  Future<VendorBidAlertsData> vendorBidAlerts() async {
    _requireVendor();
    if (!vendorBidDemoSubscription) {
      return const VendorBidAlertsData(subscriptionRequired: true);
    }
    final notices = sampleVendorBids(BidKind.private);
    _privateAlertIds.addAll(
      notices
          .where((bid) => _vendorInterests.contains(bid.field))
          .map((bid) => bid.id),
    );
    return VendorBidAlertsData(
      fields: _vendorInterests.toList(growable: false),
      notices: notices
          .where((notice) => _privateAlertIds.contains(notice.id))
          .toList(),
    );
  }

  @override
  Future<void> saveVendorBidInterests(List<String> fields) async {
    _requireBidDemoSubscription();
    _vendorInterests
      ..clear()
      ..addAll(fields.where(vendorBidFields.contains));
  }

  @override
  Future<WorkspaceData> loadWorkspace() async {
    await _restored;
    return _signedIn
        ? WorkspaceData(
            organization: _organization,
            saved: Set.unmodifiable(_saved),
            archives: _organization.role == CompanyRole.vendor
                ? List.unmodifiable(_opened.values)
                : const [],
            alertKinds: Set.unmodifiable(_alerts),
          )
        : const WorkspaceData();
  }

  @override
  Future<Archive> loadArchive(String orgId, String archiveId) async {
    await _restored;
    final archive = _opened[archiveId];
    if (orgId != _organization.id || archive == null || !_signedIn) {
      throw const WorkspaceException('입찰 보관함을 찾을 수 없습니다.');
    }
    return archive;
  }

  @override
  Future<void> createWorkspace(String name, CompanyRole role) async {
    _organization = _makeOrg(name, role);
  }

  @override
  Future<String> createInvite() async => 'DEMO2026';
  @override
  Future<List<TeamMember>> listTeam() async => List.unmodifiable(_team);
  @override
  Future<void> revokeMember(TeamMember member) async {
    if (member.isAdmin) throw const WorkspaceException('관리자 권한은 해제할 수 없습니다.');
    _team.removeWhere((item) => item.id == member.id);
  }

  @override
  Future<void> assignArchive(String archiveId, TeamMember member) async {
    if (!_team.any((item) => item.id == member.id)) {
      throw const WorkspaceException('현재 팀원을 선택하세요.');
    }
    final archive = _opened[archiveId]!;
    if (archive.assignee != member.name) {
      _opened[archiveId] = archive.withAssignee(member.name);
    }
  }

  @override
  Future<void> recordSubmission(String archiveId) async {
    _opened[archiveId] = _opened[archiveId]!.submitted(DateTime.now());
  }

  @override
  Future<void> joinWorkspace(String code) async {
    if (code.toUpperCase() != 'DEMO2026') {
      throw const WorkspaceException('초대 코드가 올바르지 않습니다.');
    }
    _organization = _makeOrg('리핏 예시 워크스페이스', CompanyRole.vendor);
  }

  @override
  Future<void> saveBid(Bid bid, bool saved) async {
    if (previewStorage != null) return _saveBookmark(bid.id, bid.kind, saved);
    if (saved) {
      _saved.add(bid.id);
    } else {
      _saved.remove(bid.id);
    }
  }

  @override
  Future<void> createArchive(Bid bid, {bool workspace = false}) async {
    await _restored;
    if (_opened.containsKey(bid.id)) return;
    await _saveArchive(
      Archive(
        id: bid.id,
        title: bid.title,
        workflow: workspace
            ? {
                'agency': bid.agency,
                'deadline': bid.deadline.toUtc().toIso8601String(),
                'bidId': bid.id,
                'phase': 'initial',
              }
            : const {},
      ),
    );
  }

  @override
  Future<String> createManualArchive(String title) async {
    await _restored;
    final id = 'manual-${DateTime.now().microsecondsSinceEpoch}';
    await _saveArchive(Archive(id: id, title: title));
    return id;
  }

  @override
  Future<void> updateRequirement(
    String archiveId,
    Requirement requirement,
  ) async {
    final archive = _opened[archiveId]!;
    final items = [...archive.requirements];
    final at = items.indexWhere((item) => item.id == requirement.id);
    if (at < 0) {
      items.add(requirement);
    } else {
      items[at] = requirement;
    }
    await _saveArchive(archive.withRequirements(items));
  }

  @override
  Future<void> upload(
    String archiveId,
    String name,
    FileKind kind,
    Uint8List bytes,
  ) async {
    if (bytes.length > 8 * 1024 * 1024 ||
        bytes.length < 5 ||
        String.fromCharCodes(bytes.take(5)) != '%PDF-') {
      throw const WorkspaceException('8MB 이하의 PDF 파일을 선택하세요.');
    }
    final path = 'local-${DateTime.now().microsecondsSinceEpoch}';
    _uploads[path] = bytes;
    _opened[archiveId] = _opened[archiveId]!.withFile(
      ArchiveFile(
        path: path,
        name: name,
        kind: kind,
        uploadedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<List<Archive>> loadVendorHistory(String orgId) async {
    _requireVendor();
    await _restored;
    if (orgId != _organization.id) {
      throw const WorkspaceException('열람할 수 없는 회사입니다.');
    }
    return _opened.values.toList(growable: false);
  }

  @override
  Future<void> updateVendorWorkflow(
    String archiveId,
    String action,
    Json input,
  ) async {
    _requireVendor();
    final archive = await loadArchive(_organization.id, archiveId);
    await _saveArchive(changeDemoWorkflow(archive, action, input));
  }

  @override
  Future<ArchiveFile> uploadVendorDocument(
    String archiveId,
    String name,
    FileKind kind,
    List<int> bytes, {
    String? readingIssue,
  }) async {
    _requireVendor();
    final archive = await loadArchive(_organization.id, archiveId);
    if (bytes.isEmpty ||
        bytes.length > 8 * 1024 * 1024 ||
        !rfpUploadExtensions.contains(name.split('.').last.toLowerCase()) ||
        archive.files.length >= 40) {
      throw const WorkspaceException(
        '8MB 이하의 PDF, DOCX, XLSX 파일을 확인하세요. 보관함은 최대 40개를 지원합니다.',
      );
    }
    final now = DateTime.now();
    final path = 'local-vws-${now.microsecondsSinceEpoch}-${_uploads.length}';
    final file = ArchiveFile(
      path: path,
      name: name,
      kind: kind,
      uploadedAt: now,
      readingIssue: readingIssue,
    );
    final binary = Uint8List.fromList(bytes);
    await _saveArchive(
      archive
          .withFile(file)
          .withPlanning(
            plan: kind == FileKind.rfp
                ? {...archive.workflow, 'confirmed': false}
                : archive.workflow,
          ),
      filePath: path,
      bytes: binary,
    );
    if (previewStorage == null) _uploads[path] = binary;
    return file;
  }

  @override
  Future<int> analyzeVendorSource(String archiveId, ArchiveFile file) async =>
      throw const WorkspaceException(
        '체험용입니다. 문서 자동 추출은 연결되어 있지 않습니다. 원문을 직접 읽고 항목을 추가하세요.',
      );

  @override
  Future<Uint8List> download(ArchiveFile file) async {
    if (file.path.startsWith('vws-sample-')) {
      _requireVendor();
      if (!_opened.values.any(
        (archive) => archive.files.any((entry) => entry.path == file.path),
      )) {
        throw const WorkspaceException('열람할 수 없는 파일입니다.');
      }
      final bytes = await rootBundle.load('assets/rfp/review-example.pdf');
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    }
    if (previewStorage != null) {
      _requireVendor();
      await _restored;
      if (_opened.values.any(
        (archive) => archive.files.any((entry) => entry.path == file.path),
      )) {
        final bytes = await previewStorage!.readFile(file.path);
        if (bytes != null) return bytes;
      }
    }
    return _uploads[file.path] ??
        (throw const WorkspaceException('예시 파일은 제출 이력의 형태만 보여줍니다.'));
  }

  @override
  Future<int> analyze(String archiveId, ArchiveFile file) async {
    if (file.path != 'sample-rfp') {
      throw const WorkspaceException('미리보기에서는 예시 RFP의 분석 결과를 체험할 수 있습니다.');
    }
    if (!_analyzed.add(file.path)) return 0;
    await updateRequirement(
      archiveId,
      const Requirement(
        id: 'example-contract',
        title: '계약 이행확약서',
        status: RequirementStatus.review,
        page: 6,
        quote: '계약 이행확약서를 첨부해야 합니다.',
      ),
    );
    return 1;
  }

  @override
  Future<Comparison> compare(String category) async {
    if (!_registered &&
        !_compared.contains(category) &&
        _compared.length >= 3) {
      throw const WorkspaceException('이번 달 무료 업체 비교 횟수를 모두 사용했습니다.');
    }
    _compared.add(category);
    return Comparison(
      years: sampleSupplierYears,
      remaining: _registered ? null : (3 - _compared.length).clamp(0, 3),
      suppliers: sampleSuppliers,
    );
  }

  static const sampleSupplierYears = [2023, 2024, 2025];
  static const sampleSuppliers = [
    Supplier(
      name: '예시 운영사 A',
      expertise: '교대 인력 운영 · 현장 안전교육',
      source: '예시 재무자료 및 수행실적',
      verifiedAt: '2026.11.27',
      metrics: {
        'sales': [94, 114, 132],
        'profit': [8, 10, 13],
        'liquidity': [1.1, 1.3, 1.5],
      },
    ),
    Supplier(
      name: '예시 운영사 B',
      expertise: '인력 충원 · 지역 거점 운영',
      source: '예시 재무자료',
      verifiedAt: null,
      metrics: {
        'sales': [84, 100, 118],
        'profit': [6, 9, 10],
        'liquidity': [1.0, null, 1.2],
      },
    ),
  ];

  @override
  Future<void> publishRfp(String title, String field, DateTime deadline) async {
    _registered = true;
    _organization = _makeOrg(_organization.name, _organization.role);
    _extraBids.add(
      Bid(
        id: 'new-${_extraBids.length}',
        title: title,
        agency: _organization.name,
        field: field,
        kind: BidKind.private,
        deadline: deadline,
        sourceUrl: null,
      ),
    );
  }

  @override
  Future<List<Json>> matchRfp(String title, String field) async => [
    {'name': '예시 운영사 A', 'reason': '$field 수행 경험이 등록된 예시입니다.'},
  ];
  @override
  Future<void> setAlert(BidKind kind, bool enabled) async {
    if (kind == BidKind.private && enabled) {
      throw const WorkspaceException('민간 공개입찰 알림은 유료 기능입니다.');
    }
    if (enabled) {
      _alerts.add(kind);
    } else {
      _alerts.remove(kind);
    }
  }

  @override
  Future<void> requestPaidService(String service) async {
    final allowed = _organization.role == CompanyRole.vendor
        ? const ['vendor-paid']
        : const ['consulting', 'bid-agency'];
    if (!allowed.contains(service)) {
      throw const WorkspaceException('회사 유형에 맞는 유료 서비스를 선택하세요.');
    }
    _services.add(service);
  }
}
