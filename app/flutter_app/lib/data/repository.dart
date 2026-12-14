import 'dart:typed_data';

import 'models.dart';
import 'vendor_bids.dart';
import 'vendor_workspace.dart';

abstract interface class RifitRepository
    implements VendorBidCatalog, VendorWorkspaceStore {
  bool get isDemo;
  Stream<String?> get sessions;
  Future<void> signIn();
  Future<void> signOut();
  Future<List<Bid>> listBids();
  Future<WorkspaceData> loadWorkspace();
  Future<Archive> loadArchive(String orgId, String archiveId);
  Future<void> createWorkspace(String name, CompanyRole role);
  Future<void> joinWorkspace(String code);
  Future<String> createInvite();
  Future<List<TeamMember>> listTeam();
  Future<void> revokeMember(TeamMember member);
  Future<void> assignArchive(String archiveId, TeamMember member);
  Future<void> recordSubmission(String archiveId);
  Future<void> saveBid(Bid bid, bool saved);
  Future<void> createArchive(Bid bid, {bool workspace = false});
  Future<String> createManualArchive(String title);
  Future<void> updateRequirement(String archiveId, Requirement requirement);
  Future<void> upload(
    String archiveId,
    String name,
    FileKind kind,
    Uint8List bytes,
  );
  Future<Uint8List> download(ArchiveFile file);
  Future<int> analyze(String archiveId, ArchiveFile file);
  Future<Comparison> compare(String category);
  Future<void> publishRfp(String title, String field, DateTime deadline);
  Future<List<Json>> matchRfp(String title, String field);
  Future<void> setAlert(BidKind kind, bool enabled);
  Future<void> requestPaidService(String service);
}
