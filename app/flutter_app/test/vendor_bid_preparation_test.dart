import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/vendor_bid_favorites.dart';
import 'package:rifit/data/vendor_bids.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/vendor_bids_view.dart';
import 'package:rifit/ui/vendor_workspace_view.dart';

void main() {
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
    await tap(workspace);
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
    expect(find.text('상담 운영 계획서'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
