import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../company_summary/buyer_comparison.dart';
import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_assistant.dart';
import '../data/buyer_favorites.dart';
import '../data/dart_company_profile.dart';
import '../data/demo_repository.dart';
import '../data/models.dart';
import '../data/platform_admin.dart';
import '../data/public_workspace_repository.dart';
import '../data/repository.dart';
import '../data/workspace_account.dart';
import '../data/vendor_bids.dart';

class WorkspaceController extends ChangeNotifier {
  WorkspaceController(this.repository, {bool prefetchBids = true}) {
    _subscription = repository.sessions.listen(
      _onSession,
      onError: (_) {
        _session++;
        _uid = null;
        signedIn = false;
        loadingAccount = false;
        error = '로그인 상태를 확인할 수 없습니다.';
        _notify();
      },
    );
    if (prefetchBids) ensureBids();
  }

  final RifitRepository repository;
  late final StreamSubscription<String?> _subscription;
  bool _disposed = false;
  bool _requestedBids = false;
  int _session = 0;
  String? _uid;
  bool loadingAccount = true;
  bool loadingBids = false;
  bool signedIn = false;
  bool accountLoadFailed = false;
  bool workspaceJustCreated = false;
  WorkspaceAccount? account;
  bool busy = false;
  String? error;
  String? bidError;
  String? notice;
  String filter = '';
  BidKind? kind;
  bool savedOnly = false;
  List<Bid> bids = const [];
  WorkspaceData workspace = const WorkspaceData();
  Comparison? comparison;
  BuyerComparisonSession buyerComparison = BuyerComparisonSession();
  final buyerFavorites = BuyerFavorites();
  BuyerAssistantSession buyerAssistant = BuyerAssistantSession();
  bool buyerAssistantOpen = false;
  List<Json>? matches;

  bool get isDemo => repository.isDemo;
  bool get isPublicPreview => repository is PublicWorkspaceRepository;
  DemoRepository? get previewRepository => switch (repository) {
    final DemoRepository demo when demo.previewStorage != null => demo,
    _ => null,
  };
  Organization? get organization => workspace.organization;
  bool get subscriptionLimitsApplied =>
      previewRepository == null &&
      (!signedIn ||
          isDemo ||
          organization == null ||
          account?.subscriptionLimitsApplied != false);
  (int, String)? _dartScope;
  Future<List<DartCompanyProfile>>? _dartCompanies;

  Future<List<DartCompanyProfile>>? get dartCompanies {
    final org = organization;
    final source = repository;
    if (org?.role != CompanyRole.buyer || source is! DartCompanyRepository) {
      return null;
    }
    final scope = (_session, org!.id);
    if (scope != _dartScope) {
      _dartCompanies = (source as DartCompanyRepository)
          .approvedDartCompanies();
      _dartScope = scope;
    }
    return _dartCompanies;
  }

  WorkspaceAccountRepository? get _accounts =>
      repository is WorkspaceAccountRepository
      ? repository as WorkspaceAccountRepository
      : null;

  void setBuyerAssistantOpen(bool open) {
    if (organization?.role != CompanyRole.buyer || buyerAssistantOpen == open) {
      return;
    }
    buyerAssistantOpen = open;
    _notify();
  }

  (String, String)? get vendorSmsScope {
    final org = organization;
    final uid = _uid;
    if (!signedIn ||
        org == null ||
        org.role != CompanyRole.vendor ||
        uid == null) {
      return null;
    }
    return (org.id, uid);
  }

  List<Bid> get visibleBids {
    final query = filter.trim().toLowerCase();
    return bids
        .where((bid) {
          if (kind != null && bid.kind != kind) return false;
          if (savedOnly && !workspace.saved.contains(bid.id)) return false;
          return query.isEmpty ||
              [
                bid.title,
                bid.agency,
                bid.field,
                bid.kind.label,
              ].any((value) => value.toLowerCase().contains(query));
        })
        .toList(growable: false);
  }

  Archive? archiveById(String? id) =>
      workspace.archives.where((archive) => archive.id == id).firstOrNull;

  void search(String value) {
    filter = value;
    _notify();
  }

  void findBids([String query = '']) {
    filter = query;
    kind = null;
    savedOnly = false;
    _notify();
  }

  void setKind(BidKind? value) {
    kind = value;
    _notify();
  }

  void toggleSavedFilter() {
    savedOnly = !savedOnly;
    _notify();
  }

  void ensureBids() {
    if (!_requestedBids) unawaited(refreshBids());
  }

  Future<void> refreshBids() async {
    if (_disposed) return;
    _requestedBids = true;
    loadingBids = true;
    bidError = null;
    _notify();
    try {
      bids = await repository.listBids();
    } catch (_) {
      bidError = '공고 목록을 불러오지 못했습니다. 다시 시도하세요.';
    } finally {
      loadingBids = false;
      _notify();
    }
  }

  Future<void> _onSession(String? uid) async {
    final generation = ++_session;
    _uid = uid;
    signedIn = uid != null;
    loadingAccount = signedIn;
    account = null;
    accountLoadFailed = false;
    workspaceJustCreated = false;
    error = null;
    workspace = const WorkspaceData();
    comparison = null;
    buyerComparison = BuyerComparisonSession();
    buyerFavorites.useStore(null);
    buyerAssistant = BuyerAssistantSession();
    buyerAssistantOpen = false;
    matches = null;
    savedOnly = false;
    _notify();
    try {
      if (signedIn) {
        final data = await _loadAccount(generation);
        if (_session == generation) {
          workspace = data;
          if (isDemo && data.organization?.role == CompanyRole.buyer) {
            final storage = previewRepository?.previewStorage;
            buyerComparison = BuyerComparisonSession(sample: !isPublicPreview);
            buyerFavorites.useStore(
              storage == null
                  ? MemoryBuyerFavoriteStore()
                  : PreviewBuyerFavoriteStore(storage),
            );
            if (isPublicPreview) {
              final session = buyerComparison;
              session.filter = const BuyerCompanyFilter(
                operation: RevenueField.contactCenter,
              );
              try {
                final profiles =
                    await dartCompanies ?? const <DartCompanyProfile>[];
                if (_session == generation) {
                  final byId = {
                    for (final profile in profiles) profile.id: profile,
                  };
                  for (final id in contactCenterComparisonProfileIds) {
                    if (byId[id] case final profile?) {
                      session.add(ComparisonCompany.fromDart(profile));
                    }
                  }
                }
              } catch (_) {
                // The company screen reports a snapshot load failure.
              }
            }
          }
        }
      }
    } catch (_) {
      if (_session == generation) {
        accountLoadFailed = true;
        error = '회사 권한을 확인하지 못했습니다. 다시 시도하세요.';
      }
    } finally {
      if (_session == generation) {
        loadingAccount = false;
        _notify();
      }
    }
  }

  Future<WorkspaceData> _loadAccount(
    int session, {
    bool refreshEmail = false,
  }) async {
    final directory = _accounts;
    if (directory == null) return repository.loadWorkspace();
    final next = await directory.readAccount(refreshEmail: refreshEmail);
    if (_session != session || _disposed) return const WorkspaceData();
    account = next;
    if (next.available.length != 1) return const WorkspaceData();
    final chosen = next.available.single;
    await directory.selectAccountWorkspace(chosen.id);
    if (_session != session || _disposed) return const WorkspaceData();
    final data = await repository.loadWorkspace();
    if (data.organization?.id != chosen.id ||
        data.organization?.role != chosen.role) {
      throw const WorkspaceException('회사 권한이 변경되었습니다. 다시 확인하세요.');
    }
    return data;
  }

  Future<bool> refreshAccount() => _perform(() async {
    final session = _session;
    accountLoadFailed = false;
    try {
      final data = await _loadAccount(session, refreshEmail: true);
      if (session == _session) _applyWorkspace(data);
    } catch (_) {
      if (session == _session) accountLoadFailed = true;
      rethrow;
    }
  });

  Future<bool> openAccountWorkspace(AccountWorkspace option) =>
      _perform(() async {
        final session = _session;
        final directory = _accounts;
        if (directory == null ||
            account?.available.any(
                  (item) => item.id == option.id && item.role == option.role,
                ) !=
                true) {
          throw const WorkspaceException('이 회사 공간에 접근할 수 없습니다.');
        }
        await directory.selectAccountWorkspace(option.id);
        if (session != _session) return;
        final data = await repository.loadWorkspace();
        if (session != _session) return;
        if (data.organization?.id != option.id ||
            data.organization?.role != option.role) {
          throw const WorkspaceException('회사 권한이 변경되었습니다. 다시 확인하세요.');
        }
        _applyWorkspace(data);
      });

  Future<WorkspaceInvite?> inspectInvite(String code) async {
    final session = _session;
    WorkspaceInvite? invite;
    await _perform(() async {
      final directory = _accounts;
      if (directory == null) {
        throw const WorkspaceException('초대 확인 기능이 연결되어 있지 않습니다.');
      }
      invite = await directory.inspectWorkspaceInvite(code);
    });
    return session == _session ? invite : null;
  }

  Future<bool> _perform(Future<void> Function() action) async {
    if (busy || _disposed) return false;
    error = null;
    notice = null;
    busy = true;
    _notify();
    try {
      await action();
      return true;
    } on WorkspaceException catch (failure) {
      error = failure.message;
    } on FirebaseAuthException catch (failure) {
      error = switch (failure.code) {
        'operation-not-allowed' => '이 Firebase 프로젝트에서 Google 로그인을 활성화해야 합니다.',
        'unauthorized-domain' => '현재 웹 주소가 Firebase 로그인 허용 목록에 없습니다.',
        _ => 'Google 로그인에 실패했습니다. 다시 시도하세요.',
      };
    } catch (_) {
      error = '요청을 완료하지 못했습니다. 잠시 후 다시 시도하세요.';
    } finally {
      busy = false;
      _notify();
    }
    return false;
  }

  Future<bool> signIn() => _perform(repository.signIn);
  Future<bool> signOut() => _perform(repository.signOut);

  bool get supportsEmailAuth => switch (repository) {
    EmailWorkspaceAuth provider => provider.emailPasswordAuthAvailable,
    _ => false,
  };

  EmailWorkspaceAuth get _emailAuth => repository as EmailWorkspaceAuth;

  Future<bool> signInWithEmail(String email, String password) =>
      _perform(() => _emailAuth.signInWithEmail(email, password));

  Future<bool> registerEmail(String name, String email, String password) =>
      _perform(() => _emailAuth.registerEmail(name, email, password));

  Future<bool> sendVerificationEmail() =>
      _perform(_emailAuth.sendVerificationEmail);

  Future<bool> sendPasswordReset(String email) =>
      _perform(() => _emailAuth.sendPasswordReset(email));

  bool get localRoleLoginAvailable => switch (repository) {
    LocalRoleLoginRepository local => local.localRoleLoginAvailable,
    _ => false,
  };

  Future<bool> signInAsLocalRole(CompanyRole role) => _perform(() async {
    if (repository case LocalRoleLoginRepository local
        when local.localRoleLoginAvailable) {
      await local.signInAsLocalRole(role);
      return;
    }
    throw const WorkspaceException('로컬 테스트 로그인이 꺼져 있습니다.');
  });

  Future<bool> signInAsAdmin(String alias, String password) => _perform(
    () => (repository as AdminCredentialsRepository).signInAsAdmin(
      alias,
      password,
    ),
  );

  Future<bool> resetAdminPassword(String alias) => _perform(
    () => (repository as AdminCredentialsRepository).resetAdminPassword(alias),
  );

  void _applyWorkspace(WorkspaceData data) {
    final previous = organization;
    final next = data.organization;
    if (previous?.id != next?.id || previous?.role != next?.role) {
      buyerComparison = BuyerComparisonSession(
        sample: isDemo && next?.role == CompanyRole.buyer,
      );
      buyerAssistant = BuyerAssistantSession();
      buyerAssistantOpen = false;
      buyerFavorites.useStore(
        isDemo && next?.role == CompanyRole.buyer
            ? MemoryBuyerFavoriteStore()
            : null,
      );
    }
    workspace = data;
  }

  Future<bool> createWorkspace(String name, CompanyRole role) =>
      _perform(() async {
        final session = _session;
        await repository.createWorkspace(name, role);
        final data = await _loadAccount(session);
        if (session != _session) return;
        _applyWorkspace(data);
        workspaceJustCreated = data.organization != null;
        comparison = null;
        matches = null;
      });

  Future<bool> joinWorkspace(String code) => _perform(() async {
    final session = _session;
    await repository.joinWorkspace(code);
    final data = await _loadAccount(session);
    if (session == _session) _applyWorkspace(data);
  });

  Future<String?> invite() async {
    String? code;
    await _perform(() async {
      code = await repository.createInvite();
    });
    return code;
  }

  Future<List<TeamMember>?> listTeam() async {
    List<TeamMember>? members;
    final session = _session;
    await _perform(() async {
      members = await repository.listTeam();
    });
    return session == _session ? members : null;
  }

  Future<bool> revoke(TeamMember member) => _perform(() async {
    await repository.revokeMember(member);
    notice = '팀원의 회사 공간 권한을 해제했습니다.';
  });

  Future<bool> assign(Archive archive, TeamMember member) => _perform(() async {
    final session = _session;
    final orgId = organization!.id;
    await repository.assignArchive(archive.id, member);
    final refreshed = await repository.loadArchive(orgId, archive.id);
    if (session == _session) _putArchive(refreshed);
  });

  Future<bool> recordSubmission(Archive archive) => _perform(() async {
    final session = _session;
    final orgId = organization!.id;
    await repository.recordSubmission(archive.id);
    final refreshed = await repository.loadArchive(orgId, archive.id);
    if (session != _session) return;
    _putArchive(refreshed);
    notice = '제출 일시를 기록했습니다.';
  });

  Future<bool> save(Bid bid) => _perform(() async {
    final session = _session;
    final saved = {...workspace.saved};
    final enable = !saved.contains(bid.id);
    await repository.saveBid(bid, enable);
    if (session != _session) return;
    if (enable) {
      saved.add(bid.id);
    } else {
      saved.remove(bid.id);
    }
    _replaceWorkspace(saved: saved);
    notice = enable ? '공고를 저장했습니다.' : '공고 저장을 취소했습니다.';
  });

  Future<bool> toggleNotice(VendorBidNotice notice) => _perform(() async {
    final demo = previewRepository;
    if (demo == null) return;
    final session = _session;
    await demo.saveNotice(notice, !workspace.saved.contains(notice.id));
    final data = await demo.loadWorkspace();
    if (session == _session) _replaceWorkspace(saved: data.saved);
  });

  Future<String?> prepareBookmarkedNotice(VendorBidNotice notice) async {
    String? id;
    await _perform(() async {
      final demo = previewRepository;
      if (demo == null) return;
      final session = _session;
      final archiveId = await demo.prepareNotice(notice);
      final archive = await demo.loadArchive(organization!.id, archiveId);
      if (session == _session) {
        _putArchive(archive);
        id = archiveId;
      }
    });
    return id;
  }

  Future<bool> openArchive(Bid bid, {bool vendorWorkspace = false}) =>
      _perform(() async {
        if (archiveById(bid.id) != null) return;
        final session = _session;
        final orgId = organization!.id;
        await repository.createArchive(bid, workspace: vendorWorkspace);
        final archive = await repository.loadArchive(orgId, bid.id);
        if (session == _session) _putArchive(archive);
      });

  Future<String?> newArchive(String title) async {
    String? selected;
    await _perform(() async {
      final session = _session;
      final orgId = organization!.id;
      final id = await repository.createManualArchive(title);
      final archive = await repository.loadArchive(orgId, id);
      if (session != _session) return;
      _putArchive(archive);
      selected = id;
    });
    return selected;
  }

  Future<bool> loadAllVendorHistory() => _perform(() async {
    final session = _session;
    final records = await repository.loadVendorHistory(organization!.id);
    if (session == _session) _replaceWorkspace(archives: records);
  });

  Future<bool> loadVendorArchive(String archiveId) async {
    final session = _session;
    final org = organization;
    if (_disposed || org == null || org.role != CompanyRole.vendor) {
      return false;
    }
    final cached = archiveById(archiveId);
    try {
      final refreshed = await repository.loadArchive(org.id, archiveId);
      if (_disposed || session != _session) return false;
      if (identical(cached, archiveById(archiveId))) {
        _replaceWorkspace(
          archives: [
            for (final archive in workspace.archives)
              archive.id == archiveId ? refreshed : archive,
            if (cached == null) refreshed,
          ],
        );
        _notify();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateVendorWorkflow(
    String archiveId,
    String action, [
    Json input = const {},
  ]) => _perform(() async {
    final session = _session;
    final orgId = organization!.id;
    await repository.updateVendorWorkflow(archiveId, action, input);
    final refreshed = await repository.loadArchive(orgId, archiveId);
    if (session == _session) _putArchive(refreshed);
  });

  Future<ArchiveFile?> uploadVendorFile(
    String archiveId,
    String name,
    FileKind kind,
    Uint8List bytes, {
    String? readingIssue,
  }) async {
    final session = _session;
    ArchiveFile? saved;
    await _perform(() async {
      final orgId = organization!.id;
      saved = await repository.uploadVendorDocument(
        archiveId,
        name,
        kind,
        bytes,
        readingIssue: readingIssue,
      );
      final refreshed = await repository.loadArchive(orgId, archiveId);
      if (session == _session) _putArchive(refreshed);
    });
    return session == _session ? saved : null;
  }

  Future<bool> extractVendorDrafts(Archive archive, ArchiveFile file) =>
      _perform(() async {
        final session = _session;
        final orgId = organization!.id;
        final count = await repository.analyzeVendorSource(archive.id, file);
        final refreshed = await repository.loadArchive(orgId, archive.id);
        if (session != _session) return;
        _putArchive(refreshed);
        notice = count > 0
            ? '검토할 구비서류 초안 $count건을 추가했습니다.'
            : '새 초안을 찾지 못했습니다. 원문을 확인해 항목을 직접 추가하세요.';
      });

  Future<bool> setRequirement(Archive archive, Requirement requirement) =>
      _perform(() async {
        final session = _session;
        final orgId = organization!.id;
        await repository.updateRequirement(archive.id, requirement);
        final refreshed = await repository.loadArchive(orgId, archive.id);
        if (session == _session) _putArchive(refreshed);
      });

  Future<bool> upload(
    Archive archive,
    String name,
    FileKind kind,
    Uint8List bytes,
  ) => _perform(() async {
    final session = _session;
    final orgId = organization!.id;
    await repository.upload(archive.id, name, kind, bytes);
    final refreshed = await repository.loadArchive(orgId, archive.id);
    if (session != _session) return;
    _putArchive(refreshed);
    notice = 'PDF를 제출 이력에 보관했습니다.';
  });

  Future<Uint8List?> download(ArchiveFile file) async {
    final session = _session;
    Uint8List? bytes;
    await _perform(() async {
      bytes = await repository.download(file);
    });
    return session == _session ? bytes : null;
  }

  Future<bool> analyze(Archive archive, ArchiveFile file) => _perform(() async {
    final session = _session;
    final orgId = organization!.id;
    final added = await repository.analyze(archive.id, file);
    final refreshed = await repository.loadArchive(orgId, archive.id);
    if (session != _session) return;
    _putArchive(refreshed);
    notice = added == 0 ? '추가할 요구사항이 없습니다.' : '검토할 요구사항 $added건을 추가했습니다.';
  });

  Future<bool> compare(String field) => _perform(() async {
    final session = _session;
    final data = await repository.compare(field);
    if (session == _session) comparison = data;
  });

  Future<bool> publishRfp(String title, String field, DateTime deadline) =>
      _perform(() async {
        final session = _session;
        await repository.publishRfp(title, field, deadline);
        final data = await repository.loadWorkspace();
        if (session != _session) return;
        workspace = data;
        await refreshBids();
        notice = '민간 공개입찰 공고를 등록했습니다.';
      });

  Future<bool> matchRfp(String title, String field) => _perform(() async {
    final session = _session;
    final result = await repository.matchRfp(title, field);
    if (session == _session) matches = result;
  });

  Future<bool> setAlert(BidKind kind, bool enabled) => _perform(() async {
    final session = _session;
    await repository.setAlert(kind, enabled);
    if (session != _session) return;
    final changed = {...workspace.alertKinds};
    enabled ? changed.add(kind) : changed.remove(kind);
    _replaceWorkspace(alertKinds: changed);
  });

  Future<bool> requestPaidService(String service) => _perform(() async {
    await repository.requestPaidService(service);
    notice = subscriptionLimitsApplied
        ? '유료 서비스 문의를 접수했습니다.'
        : '상담 문의를 접수했습니다.';
  });

  void _putArchive(Archive archive) => _replaceWorkspace(
    archives: [
      archive,
      ...workspace.archives.where((current) => current.id != archive.id),
    ],
  );

  void _replaceWorkspace({
    Set<String>? saved,
    Set<BidKind>? alertKinds,
    List<Archive>? archives,
  }) {
    workspace = WorkspaceData(
      organization: organization,
      saved: saved ?? workspace.saved,
      alertKinds: alertKinds ?? workspace.alertKinds,
      archives: archives ?? workspace.archives,
    );
  }

  void clearNotice() {
    error = null;
    notice = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    buyerFavorites.dispose();
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
