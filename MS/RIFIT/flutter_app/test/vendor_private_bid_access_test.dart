import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/vendor_bids.dart';
import 'package:rifit/data/workspace_account.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/vendor_bids_view.dart';

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('private bids use the signed-in supplier at $width px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final live = _SupplierWithoutSubscription();
      await live.signOut();
      await tester.pumpWidget(
        RoleWorkspaceApp(
          repository: () async => live,
          entryConfig: () async => const EntryConfig(
            publicRolePreview: true,
            publicSourceData: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final roleButton = find.text('공급기업 로그인');
      final router = GoRouter.of(tester.element(roleButton));
      router.go('$vendorBidsPath?entry=onboarding&tab=private');
      await tester.pumpAndSettle();

      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('공급기업 로그인');
      expect(find.text('구독 전용'), findsNothing);
      expect(find.text('구독 계정으로 로그인'), findsNothing);
      expect(find.text('공급기업 로그인 후 민간 공고를 볼 수 있습니다.'), findsOneWidget);
      expect(live.privateQueries, isEmpty);

      await tap('공급기업 계정으로 로그인');
      expect(router.routeInformationProvider.value.uri.path, vendorBidsPath);
      expect(
        router.routeInformationProvider.value.uri.queryParameters['tab'],
        'private',
      );
      expect(
        find.text('민간 공고는 공급기업 소속 계정으로 로그인하면 구독 없이 볼 수 있습니다.'),
        findsOneWidget,
      );
      await tap('로그인');

      expect(find.text('구독 전용'), findsNothing);
      final noActive = find.text('현재 신규 참여가 가능한 민간 공고가 없습니다.');
      if (width < 500) {
        await tester.scrollUntilVisible(
          noActive,
          140,
          scrollable: find.byType(Scrollable).first,
        );
      }
      expect(noActive, findsOneWidget);
      await tap('확인 필요 자료 보기');
      expect(live.privateQueries.last.review, isTrue);
      await tap(_review.title);
      expect(find.text(_review.title), findsWidgets);
      expect(live.detailIds, contains(_review.id));
      expect(tester.takeException(), isNull);
    });
  }
}

const _review = VendorBidNotice(
  id: 'vendor-qa-review',
  kind: BidKind.private,
  title: '시설관리 민간 공고 확인 자료',
  agency: '검수용 발주처',
  field: '시설관리',
  engagement: '확인 필요',
  status: VendorBidStatus.review,
);

class _SupplierWithoutSubscription extends DemoRepository
    implements WorkspaceAccountRepository {
  _SupplierWithoutSubscription() : super(role: CompanyRole.vendor);

  final privateQueries = <VendorBidQuery>[];
  final detailIds = <String>[];

  @override
  bool get isDemo => false;

  @override
  Future<WorkspaceAccount> readAccount({bool refreshEmail = false}) async {
    final org = (await loadWorkspace()).organization!;
    return WorkspaceAccount(
      emailVerified: true,
      subscriptionLimitsApplied: false,
      workspaces: [
        AccountWorkspace(
          id: org.id,
          name: org.name,
          role: org.role,
          pending: false,
        ),
      ],
    );
  }

  @override
  Future<void> selectAccountWorkspace(String id) async {}

  @override
  Future<WorkspaceInvite> inspectWorkspaceInvite(String code) async =>
      throw UnimplementedError();

  @override
  Future<VendorBidPage> vendorBidPage(
    BidKind kind,
    VendorBidQuery query, {
    Json? cursor,
  }) async {
    expect(kind, BidKind.private);
    privateQueries.add(query);
    return VendorBidPage(notices: query.review ? const [_review] : const []);
  }

  @override
  Future<VendorBidNotice> vendorBidDetail(BidKind kind, String id) async {
    expect(kind, BidKind.private);
    detailIds.add(id);
    return _review;
  }
}
