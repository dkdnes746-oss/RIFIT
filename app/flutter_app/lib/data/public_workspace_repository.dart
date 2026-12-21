import 'dart:convert';

import 'package:http/http.dart' as http;

import 'dart_company_profile.dart';
import 'demo_repository.dart';
import 'models.dart';
import 'trade_relations.dart';
import 'vendor_bids.dart';

Future<Json> _readPublishedSources() async {
  final response = await http
      .get(Uri.base.resolve('/verified-workspace-data.json'))
      .timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) {
    throw const WorkspaceException('공개 검수 자료를 불러오지 못했습니다.');
  }
  return dartMap(jsonDecode(utf8.decode(response.bodyBytes)));
}

class PublicWorkspaceRepository extends DemoRepository
    implements DartCompanyRepository, TradeRelationsRepository {
  PublicWorkspaceRepository({
    required super.role,
    super.previewStorage,
    this.load = _readPublishedSources,
    this.now = DateTime.now,
  }) : _role = role;

  final CompanyRole _role;
  final Future<Json> Function() load;
  final DateTime Function() now;
  Future<Json>? _pending;

  Future<Json> _sources() => _pending ??= load()
      .then((data) {
        if (data['schema'] != 1) {
          throw const WorkspaceException('공개 검수 자료 형식을 확인해 주세요.');
        }
        return data;
      })
      .catchError((Object error, StackTrace stackTrace) {
        _pending = null;
        Error.throwWithStackTrace(error, stackTrace);
      });

  @override
  Future<List<DartCompanyProfile>> approvedDartCompanies() async {
    if (_role != CompanyRole.buyer) return const [];
    final data = await _sources();
    return [
      for (final row in dartRows(data['profiles']))
        if (row['publicSource'] == true) DartCompanyProfile(row),
    ];
  }

  @override
  Future<List<TradeRelation>> approvedTradeRelations(String companyId) async {
    if (_role != CompanyRole.buyer) return const [];
    final profile = (await approvedDartCompanies())
        .where((company) => company.id == companyId)
        .firstOrNull;
    return [
      for (final row in dartRows(profile?.data['approvedTradeRelations']))
        if (row['evidence'] == 'hiring' || row['evidence'] == 'contract')
          TradeRelation.fromReview(row),
    ];
  }

  @override
  Future<int?> authorizeDartComparison(String field, List<String> ids) async {
    final available = (await approvedDartCompanies())
        .map((row) => row.id)
        .toSet();
    if (ids.isEmpty || ids.length > 3 || !ids.every(available.contains)) {
      throw const WorkspaceException('공개 공시 자료만 비교할 수 있습니다.');
    }
    return null;
  }

  void _checkVendor() {
    if (_role != CompanyRole.vendor) {
      throw const WorkspaceException('공급기업 화면에서 확인하세요.');
    }
  }

  List<VendorBidNotice> _notices(Json data, BidKind kind) {
    final currentTime = now();
    if (kind == BidKind.private) {
      return [
        if (previewStorage != null)
          VendorBidNotice(
            id: 'preview-logistics-notice',
            kind: BidKind.private,
            title: '물류센터 입출고 운영 위탁 · 체험용',
            agency: '리핏 예시물류',
            field: '물류 운영',
            engagement: '도급',
            status: VendorBidStatus.open,
            deadline: currentTime.add(const Duration(days: 7)),
            requiredDocuments: const ['입찰참가신청서', '사업자등록증', '운영 제안서'],
            sample: true,
          ),
        for (final row in dartRows(data['privateNotices']))
          if (row['kind'] == 'private' &&
              (row['source'] == 'private-bpo-csv' || row['source'] == 'nuri'))
            _publishedPrivateNotice(row, currentTime),
      ];
    }
    return [
      for (final row in dartRows(data['notices']))
        if (row['kind'] == 'public' && row['source'] == 'nara')
          if (DateTime.tryParse(dartText(row['deadline'], ''))
              case final deadline?)
            VendorBidNotice.fromJson({
              ...row,
              'status': row['cancelled'] == true
                  ? 'cancelled'
                  : row['supersededBy'] != null ||
                        !deadline.isAfter(currentTime)
                  ? 'closed'
                  : DateTime.tryParse(dartText(row['startAt'], ''))
                            ?.isAfter(currentTime) ==
                        true
                  ? 'upcoming'
                  : 'open',
            }),
    ];
  }

  VendorBidNotice _publishedPrivateNotice(Json row, DateTime currentTime) {
    final deadline = DateTime.tryParse(dartText(row['deadline'], ''));
    final entry = DateTime.tryParse(dartText(row['entryClosesAt'], ''));
    final start = DateTime.tryParse(dartText(row['startAt'], ''));
    final research = dartMap(row['research']);
    final VendorBidStatus status;
    if (row['review'] == true || deadline == null) {
      status = VendorBidStatus.review;
    } else if (row['cancelled'] == true) {
      status = VendorBidStatus.cancelled;
    } else if (row['superseded'] == true || !deadline.isAfter(currentTime)) {
      status = VendorBidStatus.closed;
    } else if (entry != null && !entry.isAfter(currentTime)) {
      status = VendorBidStatus.registrationClosed;
    } else if (row['entryTimeUnverified'] == true) {
      status = VendorBidStatus.review;
    } else {
      status = start?.isAfter(currentTime) == true
          ? VendorBidStatus.upcoming
          : VendorBidStatus.open;
    }
    return VendorBidNotice.fromJson({
      ...row,
      'status': status.name,
      'attachments': const [],
      if (research.isNotEmpty)
        'research': {
          ...research,
          'nextDeadlineAt': status == VendorBidStatus.open
              ? row['entryClosesAt'] ?? row['deadline']
              : status == VendorBidStatus.registrationClosed
              ? row['deadline']
              : null,
        },
    });
  }

  @override
  Future<List<Bid>> listBids() async {
    if (_role != CompanyRole.vendor) return const [];
    return [
      for (final notice in _notices(await _sources(), BidKind.public))
        ?notice.archiveBid,
    ];
  }

  @override
  Future<bool> vendorBidPrivateAccess() async => _role == CompanyRole.vendor;

  @override
  Future<VendorBidPage> vendorBidPage(
    BidKind kind,
    VendorBidQuery query, {
    Json? cursor,
  }) async {
    _checkVendor();
    final data = await _sources();
    final filtered = filterVendorNotices(
      _notices(data, kind),
      query,
      defaultSort: query.closed || query.review || query.allStatuses
          ? VendorBidSort.latest
          : VendorBidSort.earliest,
    );
    final rows = query.allStatuses && query.sort == null
        ? [
            ...filtered.where((row) => row.status.active),
            ...filtered.where((row) => !row.status.active),
          ]
        : filtered;
    final offset = cursor?['offset'];
    final start = offset is int && offset >= 0 ? offset : 0;
    final pageLength = kind == BidKind.private ? rows.length : 20;
    return VendorBidPage(
      notices: rows.skip(start).take(pageLength).toList(),
      total: rows.length,
      feed: kind == BidKind.public ? PublicBidFeedStatus.ready : null,
      lastSuccessAt: kind == BidKind.public
          ? DateTime.tryParse(dartText(data['procurementCollectedAt'], ''))
          : null,
      next: start + pageLength < rows.length
          ? {'offset': start + pageLength}
          : null,
    );
  }

  @override
  Future<VendorBidNotice> vendorBidDetail(BidKind kind, String id) async {
    _checkVendor();
    final notice = _notices(
      await _sources(),
      kind,
    ).where((bid) => bid.id == id).firstOrNull;
    if (notice == null) throw const WorkspaceException('열람할 수 없는 공고입니다.');
    return notice;
  }

  @override
  Future<VendorBidDownload> vendorBidDownload(String id, String fileId) async {
    throw const WorkspaceException('공고 원문에서 첨부파일을 확인하세요.');
  }

  @override
  Future<VendorBidAlertsData> vendorBidAlerts() async =>
      const VendorBidAlertsData(subscriptionRequired: true);
}
