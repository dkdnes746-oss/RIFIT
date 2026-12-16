import 'dart:convert';

import 'package:http/http.dart' as http;

import 'dart_company_profile.dart';
import 'demo_repository.dart';
import 'models.dart';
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
    implements DartCompanyRepository {
  PublicWorkspaceRepository({
    required super.role,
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

  List<VendorBidNotice> _notices(Json data) {
    final currentTime = now();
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

  @override
  Future<List<Bid>> listBids() async {
    if (_role != CompanyRole.vendor) return const [];
    return [
      for (final notice in _notices(await _sources())) ?notice.archiveBid,
    ];
  }

  @override
  Future<bool> vendorBidPrivateAccess() async => false;

  @override
  Future<VendorBidPage> vendorBidPage(
    BidKind kind,
    VendorBidQuery query, {
    Json? cursor,
  }) async {
    _checkVendor();
    if (kind == BidKind.private) {
      return const VendorBidPage(subscriptionRequired: true);
    }
    final data = await _sources();
    final rows = filterVendorNotices(
      _notices(data),
      query,
      defaultSort: query.closed ? VendorBidSort.latest : VendorBidSort.earliest,
    );
    final offset = cursor?['offset'];
    final start = offset is int && offset >= 0 ? offset : 0;
    const pageLength = 20;
    return VendorBidPage(
      notices: rows.skip(start).take(pageLength).toList(),
      feed: PublicBidFeedStatus.ready,
      lastSuccessAt: DateTime.tryParse(
        dartText(data['procurementCollectedAt'], ''),
      ),
      next: start + pageLength < rows.length
          ? {'offset': start + pageLength}
          : null,
    );
  }

  @override
  Future<VendorBidNotice> vendorBidDetail(BidKind kind, String id) async {
    _checkVendor();
    if (kind == BidKind.private) {
      throw const WorkspaceException('공급기업 계정으로 로그인해 민간 공고를 확인하세요.');
    }
    final notice = _notices(await _sources())
        .where((bid) => bid.id == id)
        .firstOrNull;
    if (notice == null) throw const WorkspaceException('열람할 수 없는 공고입니다.');
    return notice;
  }

  @override
  Future<VendorBidDownload> vendorBidDownload(String id, String fileId) async {
    throw const WorkspaceException('공급기업 계정으로 로그인해 첨부파일을 확인하세요.');
  }

  @override
  Future<VendorBidAlertsData> vendorBidAlerts() async =>
      const VendorBidAlertsData(subscriptionRequired: true);
}
