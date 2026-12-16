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
  'privateNotices': [
    {
      ..._notice('approved-guest', kind: 'private', source: 'private-bpo-csv'),
      'entryClosesAt': '2026-12-15T00:00:00Z',
      'research': {'buyerType': '민간기업'},
    },
    {
      ..._notice('research-guest', kind: 'private', source: 'private-bpo-csv'),
      'review': true,
      'deadline': null,
      'attachments': [
        {'id': 'leak-test', 'name': 'private.pdf'},
      ],
      'research': {'buyerType': '민간기업'},
    },
  ],
};

void main() {
  test('every research record is in the default private list', () async {
    final source = _sources();
    final privateNotices = source['privateNotices'] as List<Json>;
    final original = privateNotices.last;
    privateNotices
      ..removeLast()
      ..addAll([
        for (var i = 1; i <= 28; i++) {...original, 'id': 'research-$i'},
      ]);
    final repo = PublicWorkspaceRepository(
      role: CompanyRole.vendor,
      now: () => DateTime.parse(_now),
      load: () async => source,
    );
    final list = await repo.vendorBidPage(
      BidKind.private,
      const VendorBidQuery(allStatuses: true),
    );
    expect(list.notices, hasLength(29));
    expect(
      list.notices.where((row) => row.status == VendorBidStatus.review),
      hasLength(28),
    );
    expect(list.next, isNull);
  });

  test(
    'published private notices are filtered and no attachments are served',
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
      final all = await repo.vendorBidPage(
        BidKind.private,
        const VendorBidQuery(allStatuses: true),
      );
      expect(all.subscriptionRequired, isFalse);
      expect(all.total, 2);
      expect(all.notices.map((row) => row.status), [
        VendorBidStatus.registrationClosed,
        VendorBidStatus.review,
      ]);
      final review = await repo.vendorBidPage(
        BidKind.private,
        const VendorBidQuery(review: true, search: '상담센터 운영'),
      );
      expect(review.notices.map((row) => row.id), ['research-guest']);
      expect(review.notices.single.attachments, isEmpty);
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
      expect(await repo.vendorBidPrivateAccess(), isTrue);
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
