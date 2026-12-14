import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import 'buyer_rfp_record.dart' show newRfpId;
import 'models.dart';
import 'vendor_bid_favorites.dart';
import 'vendor_bid_preparations.dart';
import 'vendor_bids.dart';
import 'vendor_workspace.dart';
import 'vendor_workspace_demo.dart';
import 'repository.dart';

class DemoRepository implements RifitRepository {
  DemoRepository({
    CompanyRole role = CompanyRole.vendor,
    VendorBidFavorites? vendorBidFavorites,
    VendorBidPreparations? vendorBidPreparations,
  }) : vendorBidFavorites = vendorBidFavorites ?? VendorBidFavorites(),
       _vendorBidPreparations = vendorBidPreparations {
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
  final VendorBidFavorites vendorBidFavorites;
  final VendorBidPreparations? _vendorBidPreparations;
  final _storedPreparationIds = <String>{};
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

  List<VendorBidNotice> get favoriteVendorNotices {
    final keys = vendorBidFavorites.items;
    return [
      for (final kind in BidKind.values)
        if (kind == BidKind.public || vendorBidDemoSubscription)
          for (final notice in sampleVendorBids(kind))
            if (keys.contains((kind, notice.id))) notice,
    ];
  }

  Future<Archive> prepareVendorBid(
    VendorBidKey key, {
    required bool fromFavorites,
  }) async {
    final (kind, noticeId) = key;
    final notice = await vendorBidDetail(kind, noticeId);
    if (fromFavorites && !vendorBidFavorites.items.contains(key)) {
      throw const WorkspaceException('찜한 공고를 다시 선택하세요.');
    }
    if (!notice.status.active) {
      throw const WorkspaceException('마감되거나 취소된 공고는 입찰 준비를 시작할 수 없습니다.');
    }
    final existing = _opened[noticeId];
    final archiveId = existing == null || existing.workflow['bidId'] == noticeId
        ? noticeId
        : 'bid-${kind.name}-$noticeId';
    Archive build(Archive? existing) => existing ?? Archive(
        id: archiveId,
        title: notice.title,
        requirements: [
          for (final (index, title) in notice.requiredDocuments.indexed)
            Requirement(
              id: 'bid-document-$index',
              title: title,
              status: RequirementStatus.missing,
              rfp: const {'sourceRef': '체험용 공고 · 제출서류'},
            ),
        ],
        workflow: {
          'agency': notice.agency,
          'deadline': notice.deadline?.toUtc().toIso8601String(),
          'bidId': noticeId,
          'phase': 'initial',
        },
      );
    final store = _vendorBidPreparations;
    if (store == null) return _opened.putIfAbsent(archiveId, () => build(null));
    final saved = await store.update(archiveId, (current) => build(current ?? _opened[archiveId]));
    _storedPreparationIds.add(saved.id);
    return _opened[saved.id] = saved;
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

  Future<void> _restorePreparations() async {
    final store = _vendorBidPreparations;
    if (store == null) return;
    try {
      for (final archive in await store.list()) {
        _storedPreparationIds.add(archive.id);
        _opened[archive.id] = archive;
      }
    } catch (_) {
      // Keep the sample workspace usable when the browser blocks local data.
    }
  }

  @override
  Future<WorkspaceData> loadWorkspace() async {
    if (!_signedIn) return const WorkspaceData();
    final vendor = _organization.role == CompanyRole.vendor;
    if (vendor) await _restorePreparations();
    return WorkspaceData(
      organization: _organization,
      saved: Set.unmodifiable(_saved),
      archives: vendor ? List.unmodifiable(_opened.values) : const [],
      alertKinds: Set.unmodifiable(_alerts),
    );
  }

  @override
  Future<Archive> loadArchive(String orgId, String archiveId) async {
    const missing = WorkspaceException('입찰 보관함을 찾을 수 없습니다.');
    if (orgId != _organization.id || !_signedIn) throw missing;
    if (_organization.role == CompanyRole.vendor &&
        (_storedPreparationIds.contains(archiveId) || !_opened.containsKey(archiveId))) {
      final restored = await _vendorBidPreparations?.find(archiveId);
      if (restored != null) {
        _storedPreparationIds.add(archiveId);
        return _opened[archiveId] = restored;
      }
    }
    return _opened[archiveId] ?? (throw missing);
  }

  Future<void> _editVendorArchive(
    String id,
    Archive Function(Archive archive) edit, {
    PreparedBidUpload? upload,
  }) async {
    final cached = await loadArchive(_organization.id, id);
    final store = _vendorBidPreparations;
    if (store != null && _storedPreparationIds.contains(id)) {
      _opened[id] = await store.update(
        id,
        (current) => edit(current ?? (throw const WorkspaceException('저장된 입찰 준비를 찾을 수 없습니다.'))),
        upload: upload,
      );
      return;
    }
    _opened[id] = edit(cached);
    if (upload != null) _uploads[upload.path] = upload.bytes;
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
    if (saved) {
      _saved.add(bid.id);
    } else {
      _saved.remove(bid.id);
    }
  }

  @override
  Future<void> createArchive(Bid bid, {bool workspace = false}) async {
    _opened.putIfAbsent(
      bid.id,
      () => Archive(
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
    final id = 'manual-${DateTime.now().microsecondsSinceEpoch}';
    _opened[id] = Archive(id: id, title: title);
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
    _opened[archiveId] = archive.withRequirements(items);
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
    if (orgId != _organization.id) {
      throw const WorkspaceException('열람할 수 없는 회사입니다.');
    }
    await _restorePreparations();
    return _opened.values.toList(growable: false);
  }

  @override
  Future<void> updateVendorWorkflow(
    String archiveId,
    String action,
    Json input,
  ) async {
    _requireVendor();
    await _editVendorArchive(
      archiveId,
      (archive) => changeDemoWorkflow(archive, action, input),
    );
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
    if (bytes.isEmpty ||
        bytes.length > 8 * 1024 * 1024 ||
        !rfpUploadExtensions.contains(name.split('.').last.toLowerCase())) {
      throw const WorkspaceException(
        '8MB 이하의 PDF, DOCX, XLSX 파일을 확인하세요. 보관함은 최대 40개를 지원합니다.',
      );
    }
    final now = DateTime.now();
    final path = 'local-vws-${newRfpId()}';
    final file = ArchiveFile(
      path: path,
      name: name,
      kind: kind,
      uploadedAt: now,
      readingIssue: readingIssue,
    );
    await _editVendorArchive(
      archiveId,
      (archive) {
        if (archive.files.length >= 40) {
          throw const WorkspaceException('보관함은 최대 40개를 지원합니다.');
        }
        final updated = archive.withFile(file);
        return kind == FileKind.rfp
            ? updated.withPlanning(plan: {...archive.workflow, 'confirmed': false})
            : updated;
      },
      upload: (path: path, bytes: Uint8List.fromList(bytes)),
    );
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
    if (_uploads[file.path] case final bytes?) return bytes;
    if (_vendorBidPreparations case final store?
        when _organization.role == CompanyRole.vendor &&
            _signedIn &&
            _storedPreparationIds.any((id) => _opened[id]!.files.any((entry) => entry.path == file.path))) {
      if (await store.readFile(file.path) case final bytes?) return bytes;
    }
    throw const WorkspaceException('파일을 열 수 없습니다.');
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
