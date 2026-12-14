import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/vendor_bid_favorites.dart';
import 'package:rifit/data/vendor_bid_preparations.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/vendor_bids_view.dart';
import 'package:rifit/ui/vendor_workspace_view.dart';

class _PreviewStorage implements VendorBidPreparations {
  final _archives = <String, String>{};
  final _files = <String, Uint8List>{};

  Archive _decode(String id) =>
      Archive.fromJson(id, jsonDecode(_archives[id]!) as Json);

  @override
  Future<List<Archive>> list() async => _archives.keys.map(_decode).toList();

  @override
  Future<Archive?> find(String id) async =>
      _archives.containsKey(id) ? _decode(id) : null;

  @override
  Future<Archive> update(
    String id,
    Archive Function(Archive? current) edit, {
    PreparedBidUpload? upload,
  }) async {
    final archive = edit(_archives.containsKey(id) ? _decode(id) : null);
    _archives[id] = jsonEncode(archive.toJson());
    if (upload != null) _files[upload.path] = upload.bytes;
    return archive;
  }

  @override
  Future<Uint8List?> readFile(String path) async => _files[path];
}

void main() {
  test('saved preparation restores its completed items, files and original deadline', () async {
    final storage = _PreviewStorage();
    final favorites = VendorBidFavorites();
    final repo = DemoRepository(vendorBidFavorites: favorites, vendorBidPreparations: storage);
    final bid = await repo.vendorBidDetail(BidKind.public, 'sample-contact');
    favorites.toggle(bid);
    final created = await repo.prepareVendorBid((bid.kind, bid.id), fromFavorites: true);
    final item = created.requirements.first;
    final bytes = Uint8List.fromList([37, 80, 68, 70, 45]);
    final file = await repo.uploadVendorDocument(created.id, '샘플.pdf', FileKind.other, bytes);
    await repo.updateVendorWorkflow(created.id, 'attach', {'id': item.id, 'path': file.path});
    await repo.updateVendorWorkflow(created.id, 'review', {
      'id': item.id,
      'checked': true,
      'complete': true,
    });
    await repo.signOut();

    final resumed = DemoRepository(vendorBidFavorites: favorites, vendorBidPreparations: storage);
    final entries = (await resumed.loadWorkspace()).archives.where((archive) => archive.id == created.id);
    final archive = entries.single;
    expect(archive.workflow, created.workflow);
    expect(archive.requirements.map((item) => item.title), bid.requiredDocuments);
    expect(archive.completed, 1);
    expect(archive.requirements.first.rfp['state'], 'complete');
    expect(archive.requirements.first.rfp['attachment'], file.path);
    expect(archive.files.single.name, file.name);
    expect(await resumed.download(archive.files.single), bytes);

    final reopened = await resumed.prepareVendorBid((bid.kind, bid.id), fromFavorites: true);
    expect(reopened.id, created.id);
    expect(reopened.completed, 1);

    final buyer = DemoRepository(role: CompanyRole.buyer, vendorBidPreparations: storage);
    expect((await buyer.loadWorkspace()).archives, isEmpty);
  });

  test('favorites can be restored with their source and used once per bid', () async {
    String? storage;
    VendorBidFavorites favorites() => VendorBidFavorites(
      read: () => storage,
      write: (value) => storage = value,
    );
    final repo = DemoRepository(vendorBidFavorites: favorites());
    final bid = await repo.vendorBidDetail(BidKind.public, 'sample-contact');
    expect(repo.vendorBidFavorites.toggle(bid), isTrue);
    final restored = DemoRepository(vendorBidFavorites: favorites());
    expect(restored.favoriteVendorNotices.single.title, bid.title);
    final key = (bid.kind, bid.id);
    final first = await restored.prepareVendorBid(key, fromFavorites: true);
    final second = await restored.prepareVendorBid(key, fromFavorites: true);
    expect(first, same(second));
    expect(first.requirements.map((item) => item.title), bid.requiredDocuments);
    expect(first.requirements.every((item) => item.status == RequirementStatus.missing), isTrue);
    expect(first.workflow['agency'], bid.agency);
    expect(first.workflow['bidId'], bid.id);
    expect(restored.vendorBidFavorites.toggle(bid), isFalse);
    expect(repo.favoriteVendorNotices, isEmpty);
    await expectLater(
      restored.prepareVendorBid(key, fromFavorites: true),
      throwsA(isA<WorkspaceException>()),
    );
  });

  test('a document-free notice stays empty, and inaccessible notices cannot be imported', () async {
    final repo = DemoRepository();
    final noDocs = await repo.vendorBidDetail(BidKind.public, 'sample-missing-deadline');
    repo.vendorBidFavorites.toggle(noDocs);
    final archive = await repo.prepareVendorBid((noDocs.kind, noDocs.id), fromFavorites: true);
    expect(archive.requirements, isEmpty);
    expect(archive.workflow['deadline'], isNull);

    final closed = await repo.vendorBidDetail(BidKind.public, 'sample-cancelled');
    repo.vendorBidFavorites.toggle(closed);
    await expectLater(
      repo.prepareVendorBid((closed.kind, closed.id), fromFavorites: true),
      throwsA(isA<WorkspaceException>()),
    );

    repo.vendorBidDemoSubscription = true;
    final private = await repo.vendorBidDetail(BidKind.private, 'sample-private-logistics');
    repo.vendorBidFavorites.toggle(private);
    repo.vendorBidDemoSubscription = false;
    expect(repo.favoriteVendorNotices.any((notice) => notice.kind == BidKind.private), isFalse);
    await expectLater(
      repo.prepareVendorBid((private.kind, private.id), fromFavorites: true),
      throwsA(isA<WorkspaceException>()),
    );
  });

  testWidgets('supplier starts at bids, toggles Workspace, and imports a favorite', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 920);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<void> tap(Finder finder) async {
      expect(finder, findsOneWidget);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(RoleWorkspaceApp(repository: () async => throw StateError('sample')));
    await tester.pumpAndSettle();
    await tap(find.text('로그인 없이 샘플 체험'));
    await tap(find.text('공급기업 샘플 체험'));
    final bids = find.byType(VendorBidsView);
    expect(bids, findsOneWidget);
    final workspace = find.byKey(const ValueKey('role-menu-inbox'));
    final progress = find.byKey(const ValueKey(vendorProgressPath));
    final history = find.byKey(const ValueKey(vendorHistoryPath));
    expect(progress, findsOneWidget);
    expect(history, findsOneWidget);
    final profile = find.byKey(const ValueKey('role-menu-profile'));
    final expandedY = tester.getTopLeft(profile).dy;
    await tester.tap(workspace);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final animatingY = tester.getTopLeft(profile).dy;
    await tester.pumpAndSettle();
    expect(animatingY, lessThan(expandedY));
    expect(animatingY, greaterThan(tester.getTopLeft(profile).dy));
    expect(bids, findsOneWidget);
    expect(progress, findsNothing);
    expect(history, findsNothing);
    await tap(workspace);
    expect(progress, findsOneWidget);
    expect(history, findsOneWidget);
    await tap(find.byTooltip('찜하기 · 민원 콜센터 상담 업무위탁'));
    expect(find.byTooltip('찜 해제 · 민원 콜센터 상담 업무위탁'), findsOneWidget);
    await tap(progress);
    await tap(find.text('새 입찰 준비'));
    await tap(find.text('찜한 공고 불러오기'));
    await tap(find.text('민원 콜센터 상담 업무위탁'));
    expect(find.text('상담 운영 계획서'), findsOneWidget);
    expect(find.text('개인정보 관리 절차서'), findsOneWidget);
    await tap(find.text('입찰 준비 만들기'));
    expect(find.byType(VendorArchiveWorkspace), findsOneWidget);
    expect(find.text('파일을 올린 뒤 서류 확인에서 체크하고 저장하세요.'), findsOneWidget);
    final document = find.byKey(const ValueKey('bid-document-0'));
    final upload = find.descendant(of: document, matching: find.text('파일 올리기'));
    final review = find.descendant(of: document, matching: find.text('서류 확인'));
    expect(upload, findsOneWidget);
    expect(review, findsOneWidget);
    final documentTitle = find.descendant(of: document, matching: find.text('상담 운영 계획서'));
    expect(tester.getCenter(upload).dx, greaterThan(tester.getCenter(documentTitle).dx));
    expect((tester.getCenter(upload).dy - tester.getCenter(documentTitle).dy).abs(), lessThan(24));
    final stage = find.descendant(of: document, matching: find.text('제출 단계 · 입찰 접수'));
    expect(stage, findsOneWidget);
    expect(tester.getCenter(stage).dx, greaterThan(tester.getCenter(documentTitle).dx));
    expect(find.descendant(of: document, matching: find.text('제출 기한 · 미확인')), findsOneWidget);
    expect(find.descendant(of: document, matching: find.text('연결 파일 · 등록 전')), findsOneWidget);
    expect(find.descendant(of: document, matching: find.text('서류 정보 수정')), findsOneWidget);
    expect(find.descendant(of: document, matching: find.byType(ExpansionTile)), findsNothing);
    await tap(review);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tap(find.text('취소'));
    await tap(progress);
    final preparedBid = find.byKey(const ValueKey('progress-sample-contact'));
    final progressList = find.byKey(const PageStorageKey('vendor-progress-list'));
    await tester.scrollUntilVisible(
      preparedBid,
      160,
      scrollable: find.descendant(of: progressList, matching: find.byType(Scrollable)),
    );
    await tap(preparedBid);
    final archive = find.byType(VendorArchiveWorkspace);
    expect(tester.widget<VendorArchiveWorkspace>(archive).embedded, isTrue);
    final page = find.byKey(const PageStorageKey(vendorProgressPath));
    final pageScroll = find.descendant(of: page, matching: find.byType(Scrollable)).first;
    tester.state<ScrollableState>(pageScroll).position.jumpTo(0);
    await tester.pumpAndSettle();
    final openWorkspace = find.ancestor(
      of: find.text('업무함 열기'),
      matching: find.byWidgetPredicate((widget) => widget is OutlinedButton),
    );
    expect(openWorkspace.hitTestable(), findsOneWidget);
    await tester.tap(openWorkspace);
    await tester.pumpAndSettle();
    expect(tester.widget<VendorArchiveWorkspace>(archive).embedded, isFalse);
    await tap(find.text('RFP 진행 현황으로'));
    expect(tester.widget<VendorArchiveWorkspace>(archive).embedded, isTrue);
    expect(tester.takeException(), isNull);
  });
}
