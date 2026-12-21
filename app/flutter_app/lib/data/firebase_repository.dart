import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'buyer_rfp_record.dart';
import 'company_deck.dart';
import 'dart_company_profile.dart';
import 'entry_config.dart';
import 'firebase_buyer_rfp_store.dart';
import 'models.dart';
import 'platform_admin.dart';
import 'vendor_bids.dart';
import 'repository.dart';
import 'showroom_profile.dart';
import 'trade_relations.dart';
import 'buyer_contract_reviews.dart';
import 'buyer_qa.dart';
import 'workspace_account.dart';

class FirebaseRepository
    implements
        RifitRepository,
        WorkspaceAccountRepository,
        LocalRoleLoginRepository,
        DartCompanyRepository,
        TradeRelationsRepository,
        AdminCredentialsRepository,
        PlatformAdminRepository {
  FirebaseRepository({
    required this.auth,
    required this.db,
    required this.functions,
  }) : inspectionId = null;

  FirebaseRepository._inspection(FirebaseRepository original, this.inspectionId)
    : auth = original.auth,
      db = original.db,
      functions = original.functions;
  final FirebaseAuth auth;
  final FirebaseFirestore db;
  final FirebaseFunctions functions;
  final String? inspectionId;
  String get _orgCollection =>
      inspectionId == null ? 'rifitOrgs' : 'rifitInspectionOrgs';
  @override
  PlatformAdminStore get platformAdmin => PlatformAdminStore(_call);

  @override
  Future<List<DartCompanyProfile>> approvedDartCompanies() async {
    final result = <DartCompanyProfile>[];
    String? cursor;
    do {
      final page = await _call('listBuyerDartProfiles', {'cursor': ?cursor});
      result.addAll(dartRows(page['profiles']).map(DartCompanyProfile.new));
      cursor = page['next'] as String?;
    } while (cursor != null);
    return result;
  }

  @override
  Future<List<TradeRelation>> approvedTradeRelations(String companyId) async {
    final rows = <TradeRelation>[];
    String? cursor;
    do {
      final page = await _call('listBuyerTradeRelations', {
        'companyId': companyId,
        'cursor': ?cursor,
      });
      rows.addAll(dartRows(page['rows']).map(TradeRelation.fromReview));
      cursor = page['next'] as String?;
    } while (cursor != null);
    return rows;
  }

  @override
  Future<int?> authorizeDartComparison(
    String field,
    List<String> companyIds,
  ) async {
    final result = await _call('authorizeDartComparison', {
      'field': field,
      'companies': companyIds,
    });
    return (result['remaining'] as num?)?.toInt();
  }

  @override
  FirebaseRepository forInspection(String id) =>
      FirebaseRepository._inspection(this, id);
  ({String uid, String orgId})? _workspaceScope;

  String? get _selectedOrgId {
    final scope = _workspaceScope;
    return scope != null && scope.uid == auth.currentUser?.uid
        ? scope.orgId
        : null;
  }

  BuyerRfpStore buyerRfps(String orgId) => FirebaseBuyerRfpStore(
    db: db,
    orgId: orgId,
    orgCollection: _orgCollection,
    call: _call,
  );

  CompanyDeckStore get companyDecks => CompanyDeckStore(_call);

  ShowroomProfileStore? get showroom =>
      inspectionId == null &&
          (const bool.fromEnvironment('REFIT_SHOWROOM_LIVE') ||
              (const bool.fromEnvironment('RIFIT_LIVE_DATA_QA') &&
                  isLocalWebPreview &&
                  auth.app.options.projectId == localQaProject))
      ? ShowroomProfileStore(_call)
      : null;

  @override
  bool get isDemo => false;
  @override
  Stream<String?> get sessions =>
      auth.authStateChanges().map((user) => user?.uid);

  @override
  Future<void> signIn() async {
    try {
      await auth.signInWithPopup(GoogleAuthProvider());
    } on FirebaseAuthException catch (error) {
      if (error.code == 'popup-blocked') {
        await auth.signInWithRedirect(GoogleAuthProvider());
      } else if (error.code != 'popup-closed-by-user' &&
          error.code != 'cancelled-popup-request') {
        rethrow;
      }
    }
  }

  @override
  bool get localRoleLoginAvailable =>
      const bool.fromEnvironment('RIFIT_LIVE_DATA_QA') &&
      isLocalWebPreview &&
      inspectionId == null &&
      auth.app.options.projectId == localQaProject &&
      auth.app.name == localRoleAuthApp;

  @override
  Future<void> signInAsLocalRole(CompanyRole role) async {
    if (!localRoleLoginAvailable) {
      throw const WorkspaceException('로컬 테스트 로그인이 꺼져 있습니다.');
    }
    final (account, name) = switch (role) {
      CompanyRole.buyer => ('buyer', 'QA 사용기업'),
      CompanyRole.vendor => ('paid', 'QA 유료 공급기업'),
    };
    final credential = GoogleAuthProvider.credential(
      idToken: jsonEncode({
        'sub': 'qa-data-$account',
        'email': '$account@rifit-qa.example',
        'email_verified': true,
        'name': name,
      }),
    );
    _workspaceScope = null;
    try {
      await auth.setPersistence(Persistence.SESSION);
      await auth.signInWithCredential(credential);
    } on FirebaseAuthException {
      throw const WorkspaceException('로컬 테스트 계정에 로그인하지 못했습니다.');
    }
  }

  @override
  Future<void> signOut() async {
    _workspaceScope = null;
    await auth.signOut();
  }

  @override
  bool get adminPasswordAvailable =>
      const bool.fromEnvironment('RIFIT_ADMIN_ALIAS_ENABLED');

  @override
  Future<void> signInAsAdmin(String alias, String password) async {
    try {
      final reply = await _call('signInPlatformAdmin', {
        'alias': alias,
        'password': password,
      });
      final token = reply['token'] as String;
      await auth.signInWithCustomToken(token);
    } catch (_) {
      throw const WorkspaceException(adminLoginError);
    }
  }

  @override
  Future<void> resetAdminPassword(String alias) async {
    await _call('resetPlatformAdminPassword', {'alias': alias});
  }

  ContractReviewStore get contractReviews => FirebaseContractReviewStore(
    (body) => _call('buyerContractReviews', body),
  );

  BuyerQaStore get buyerQa => BuyerQaStore((body) => _call('buyerQa', body));

  Future<Json> _call(String name, [Json body = const {}]) async {
    try {
      final response = await functions
          .httpsCallable(
            name,
            options: HttpsCallableOptions(timeout: const Duration(minutes: 3)),
          )
          .call<Object?>({
            ...body,
            'workspaceOrgId': ?_selectedOrgId,
            'inspectionOrgId': ?inspectionId,
          });
      return Map<String, dynamic>.from(response.data as Map);
    } on FirebaseFunctionsException catch (error) {
      const actionable = {
        'permission-denied',
        'invalid-argument',
        'failed-precondition',
        'resource-exhausted',
        'unauthenticated',
        'not-found',
        'already-exists',
        'aborted',
        'unavailable',
      };
      throw WorkspaceException(
        actionable.contains(error.code) && error.message != null
            ? error.message!
            : '서버에서 요청을 처리하지 못했습니다. 잠시 후 다시 시도하세요.',
      );
    }
  }

  @override
  Future<WorkspaceAccount> readAccount({bool refreshEmail = false}) async {
    if (refreshEmail) {
      await auth.currentUser?.reload();
      await auth.currentUser?.getIdToken(true);
    }
    if (inspectionId != null) {
      final scope = await _call('platformInspectionAccount');
      return WorkspaceAccount.fromJson({
        'emailVerified': true,
        'platformAdmin': true,
        'workspaces': [scope],
      });
    }
    return WorkspaceAccount.fromJson(await _call('workspaceAccount'));
  }

  @override
  Future<void> selectAccountWorkspace(String id) async {
    if (inspectionId != null) {
      if (inspectionId != id) {
        throw const WorkspaceException('본인의 점검 기업에서만 이용할 수 있습니다.');
      }
      return;
    }
    final uid = auth.currentUser?.uid;
    await _call('selectWorkspace', {'id': id});
    if (uid != null && uid == auth.currentUser?.uid) {
      _workspaceScope = (uid: uid, orgId: id);
    }
  }

  @override
  Future<WorkspaceInvite> inspectWorkspaceInvite(String code) async {
    final data = await _call('inspectWorkspaceInvite', {'code': code});
    return WorkspaceInvite(
      name: data['name'] as String,
      role: CompanyRole.values.byName(data['role'] as String),
    );
  }

  @override
  Future<List<Bid>> listBids() async {
    final query = await db
        .collection(inspectionId == null ? 'rifitBids' : 'rifitInspectionBids')
        .where('kind', isEqualTo: 'public')
        .where(
          'deadline',
          isGreaterThan: DateTime.now().toUtc().toIso8601String(),
        )
        .orderBy('deadline')
        .limit(75)
        .get();
    return query.docs
        .map((doc) => Bid.fromJson(doc.id, doc.data()))
        .toList(growable: false);
  }

  @override
  Future<bool> vendorBidPrivateAccess() async {
    final result = await _call('listVendorBids', {
      'kind': 'private',
      'accessOnly': true,
    });
    return result['access'] == 'allowed';
  }

  @override
  Future<VendorBidPage> vendorBidPage(
    BidKind kind,
    VendorBidQuery query, {
    Json? cursor,
  }) async {
    final results = VendorBidPage.fromJson(
      await _call('listVendorBids', {
        'kind': kind.name,
        ...query.toJson(),
        'cursor': cursor,
      }),
    );
    return kind == BidKind.public &&
            results.feed == PublicBidFeedStatus.unconfigured &&
            results.lastSuccessAt == null
        ? sampleVendorBidPage(kind, query)
        : results;
  }

  @override
  Future<VendorBidNotice> vendorBidDetail(BidKind kind, String id) async {
    if (kind == BidKind.public &&
        (id.startsWith('sample-') || id == 'logistics')) {
      final feed = VendorBidPage.fromJson(await _call('listVendorBids'));
      if (feed.feed == PublicBidFeedStatus.unconfigured) {
        final sample = sampleVendorBids(kind)
            .where((bid) => bid.id == id)
            .firstOrNull;
        if (sample != null) return sample;
      }
    }
    final results = await _call('getVendorBid', {'kind': kind.name, 'id': id});
    return VendorBidNotice.fromJson(
      Map<String, dynamic>.from(results['notice'] as Map),
    );
  }

  @override
  Future<VendorBidDownload> vendorBidDownload(String id, String fileId) async {
    final data = await _call('downloadVendorBidAttachment', {
      'kind': 'private',
      'id': id,
      'fileId': fileId,
    });
    return (
      name: data['name'] as String,
      bytes: base64Decode(data['base64'] as String),
    );
  }

  @override
  Future<VendorBidAlertsData> vendorBidAlerts() async =>
      VendorBidAlertsData.fromJson(await _call('listVendorBidAlerts'));

  @override
  Future<void> saveVendorBidInterests(List<String> fields) async {
    await _call('vendorBidInterests', {'fields': fields});
  }

  @override
  Future<WorkspaceData> loadWorkspace() async {
    final uid = auth.currentUser?.uid;
    if (uid == null) return const WorkspaceData();
    final chosenId = inspectionId ?? _selectedOrgId;
    final profile = chosenId == null
        ? await db
              .doc('rifitUsers/$uid')
              .get(const GetOptions(source: Source.server))
        : null;
    final id = chosenId ?? profile?.data()?['orgId'] as String?;
    if (id == null) return const WorkspaceData();
    final org = db.doc('$_orgCollection/$id');
    const server = GetOptions(source: Source.server);
    final data = await org.get(server);
    if (!data.exists) return const WorkspaceData();
    final member = await org.collection('members').doc(uid).get(server);
    if (!member.exists || (member.data()?['status'] ?? 'active') != 'active') {
      return const WorkspaceData();
    }
    final organization = Organization.fromJson(
      id,
      data.data()!,
      member.data()?['access'] as String? ?? 'member',
    );
    final archives = organization.role == CompanyRole.vendor
        ? (await org
                  .collection('archives')
                  .orderBy('updatedAt', descending: true)
                  .limit(50)
                  .get())
              .docs
              .map((doc) => Archive.fromJson(doc.id, doc.data()))
              .toList(growable: false)
        : const <Archive>[];
    final saved = await org.collection('saved').limit(150).get();
    final settings = await org.collection('settings').doc('alerts').get();
    return WorkspaceData(
      organization: organization,
      archives: archives,
      saved: saved.docs.map((doc) => doc.id).toSet(),
      alertKinds: (settings.data()?['kinds'] as List? ?? const [])
          .map((kind) => BidKind.values.byName(kind as String))
          .toSet(),
    );
  }

  @override
  Future<Archive> loadArchive(String orgId, String archiveId) async {
    final doc = await db
        .doc('$_orgCollection/$orgId/archives/$archiveId')
        .get(const GetOptions(source: Source.server));
    if (!doc.exists) throw const WorkspaceException('입찰 보관함을 찾을 수 없습니다.');
    return Archive.fromJson(doc.id, doc.data()!);
  }

  @override
  Future<void> createWorkspace(String name, CompanyRole role) async {
    await _call('createWorkspace', {'name': name, 'role': role.name});
  }

  @override
  Future<void> joinWorkspace(String code) async {
    await _call('joinWorkspace', {'code': code});
  }

  @override
  Future<String> createInvite() async =>
      (await _call('createInvite'))['code'] as String;

  @override
  Future<List<TeamMember>> listTeam() async =>
      ((await _call('listTeam'))['team'] as List)
          .map(
            (item) =>
                TeamMember.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(growable: false);

  @override
  Future<void> revokeMember(TeamMember member) async {
    await _call('revokeMember', {'memberId': member.id});
  }

  @override
  Future<void> assignArchive(String archiveId, TeamMember member) async {
    await _call('assignArchive', {
      'archiveId': archiveId,
      'memberId': member.id,
    });
  }

  @override
  Future<void> recordSubmission(String archiveId) async {
    await _call('recordSubmission', {'archiveId': archiveId});
  }

  @override
  Future<void> saveBid(Bid bid, bool saved) async {
    await _call('saveBid', {'bidId': bid.id, 'saved': saved});
  }

  @override
  Future<void> createArchive(Bid bid, {bool workspace = false}) async {
    await _call('createArchive', {'bidId': bid.id, 'workspace': workspace});
  }

  @override
  Future<String> createManualArchive(String title) async =>
      (await _call('createManualArchive', {'title': title}))['id'] as String;
  @override
  Future<void> updateRequirement(
    String archiveId,
    Requirement requirement,
  ) async {
    await _call('updateRequirement', {
      'archiveId': archiveId,
      'requirement': requirement.toJson(),
    });
  }

  @override
  Future<void> upload(
    String archiveId,
    String name,
    FileKind kind,
    Uint8List bytes,
  ) async {
    await _call('archivePdf', {
      'archiveId': archiveId,
      'name': name,
      'kind': kind.name,
      'base64': base64Encode(bytes),
    });
  }

  @override
  Future<List<Archive>> loadVendorHistory(String orgId) async {
    final records = db.collection('$_orgCollection/$orgId/archives');
    final query = records.orderBy(FieldPath.documentId).limit(50);
    final result = <Archive>[];
    QueryDocumentSnapshot<Map<String, dynamic>>? last;
    while (true) {
      final page = await (last == null ? query : query.startAfterDocument(last))
          .get(const GetOptions(source: Source.server));
      result.addAll(
        page.docs.map((doc) => Archive.fromJson(doc.id, doc.data())),
      );
      if (page.size < 50) return result;
      last = page.docs.last;
    }
  }

  @override
  Future<void> updateVendorWorkflow(
    String archiveId,
    String action,
    Json input,
  ) async {
    await _call('updateVendorWorkflow', {
      'archiveId': archiveId,
      'action': action,
      'input': input,
    });
  }

  @override
  Future<ArchiveFile> uploadVendorDocument(
    String archiveId,
    String name,
    FileKind kind,
    List<int> bytes, {
    String? readingIssue,
  }) async {
    final response = await _call('archivePdf', {
      'archiveId': archiveId,
      'name': name,
      'kind': kind.name,
      'base64': base64Encode(bytes),
      'workspace': true,
      'readingIssue': readingIssue,
    });
    return ArchiveFile.fromJson(
      Map<String, dynamic>.from(response['file'] as Map),
    );
  }

  @override
  Future<int> analyzeVendorSource(String archiveId, ArchiveFile file) async {
    final response = await _call('analyzeRfp', {
      'archiveId': archiveId,
      'path': file.path,
      'draftMode': true,
    });
    return (response['added'] as num).toInt();
  }

  @override
  Future<Uint8List> download(ArchiveFile file) async {
    final parts = file.path.split('/');
    if (parts.length != 5 ||
        parts[0] != _orgCollection ||
        parts[2] != 'archives') {
      throw const WorkspaceException('저장된 파일 경로를 확인해 주세요.');
    }
    final result = await _call('readWorkspaceFile', {
      'kind': 'archive',
      'orgId': parts[1],
      'recordId': parts[3],
      'fileId': parts[4],
    });
    return base64Decode(result['base64'] as String);
  }

  @override
  Future<int> analyze(String archiveId, ArchiveFile file) async {
    final result = await _call('analyzeRfp', {
      'archiveId': archiveId,
      'path': file.path,
    });
    return (result['added'] as num).toInt();
  }

  @override
  Future<Comparison> compare(String category) async => Comparison.fromJson(
    await _call('compareSuppliers', {'category': category}),
  );
  @override
  Future<void> publishRfp(String title, String field, DateTime deadline) async {
    await _call('publishRfp', {
      'title': title,
      'field': field,
      'deadline': deadline.toUtc().toIso8601String(),
    });
  }

  @override
  Future<List<Json>> matchRfp(String title, String field) async {
    final result = await _call('matchRfp', {'title': title, 'field': field});
    return (result['matches'] as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList(growable: false);
  }

  @override
  Future<void> setAlert(BidKind kind, bool enabled) async {
    await _call('setAlert', {'kind': kind.name, 'enabled': enabled});
  }

  @override
  Future<void> requestPaidService(String service) async {
    await _call('requestPaidService', {'service': service});
  }
}
