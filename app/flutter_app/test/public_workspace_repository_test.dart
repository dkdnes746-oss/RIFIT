import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/public_workspace_repository.dart';
import 'package:rifit/data/vendor_bids.dart';

const _now = '2026-12-15T04:23:00Z';

Json _notice(String id, {String kind = 'public', String source = 'nara'}) => {
  'id': id,
  'kind': kind,
  'source': source,
  'title': '상담센터 운영 $id',
  'agency': '검수 발주처',
  'field': '컨택센터',
  'fields': ['컨택센터'],
  'engagement': '확인 필요',
  'deadline': '2026-12-16T02:00:00Z',
};

Json _sources() => {
  'schema': 1,
  'procurementCollectedAt': _now,
  'profiles': [
    {'companyId': 'public-company', 'name': '공시 검수 기업', 'publicSource': true},
    {'companyId': 'restricted-company', 'name': '노출 금지 기업'},
  ],
  'notices': [
    _notice('public-bid'),
    _notice('private-bid', kind: 'private', source: 'nuri'),
    _notice('wrong-source', source: 'nuri'),
  ],
};

void main() {
  test(
    'only public notice data is visible and the saved source is reused',
    () async {
      var loads = 0;
      final repo = PublicWorkspaceRepository(
        role: CompanyRole.vendor,
        now: () => DateTime.parse(_now),
        load: () async {
          loads++;
          return _sources();
        },
      );
      final first = await repo.vendorBidPage(
        BidKind.public,
        const VendorBidQuery(field: '컨택센터'),
      );
      expect(first.notices.map((row) => row.id), ['public-bid']);
      expect(first.lastSuccessAt, DateTime.parse(_now));
      expect(
        (await repo.vendorBidDetail(BidKind.public, 'public-bid')).id,
        'public-bid',
      );
      expect(
        (await repo.vendorBidPage(
          BidKind.private,
          const VendorBidQuery(),
        )).subscriptionRequired,
        isTrue,
      );
      await expectLater(
        repo.vendorBidDetail(BidKind.private, 'private-bid'),
        throwsA(isA<WorkspaceException>()),
      );
      await expectLater(
        repo.vendorBidDetail(BidKind.public, 'private-bid'),
        throwsA(isA<WorkspaceException>()),
      );
      await expectLater(
        repo.vendorBidDownload('private-bid', 'file'),
        throwsA(isA<WorkspaceException>()),
      );
      expect(await repo.vendorBidPrivateAccess(), isFalse);
      expect(loads, 1);
    },
  );

  test(
    'only the published source set is available for guest comparison',
    () async {
      final repo = PublicWorkspaceRepository(
        role: CompanyRole.buyer,
        load: () async => _sources(),
      );
      expect((await repo.approvedDartCompanies()).map((row) => row.id), [
        'public-company',
      ]);
      expect(
        await repo.authorizeDartComparison('contactCenter', ['public-company']),
        isNull,
      );
      await expectLater(
        repo.authorizeDartComparison('contactCenter', ['restricted-company']),
        throwsA(isA<WorkspaceException>()),
      );
    },
  );
}
