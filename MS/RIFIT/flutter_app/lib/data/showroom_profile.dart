import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../company_summary/buyer_comparison.dart'
    show contactCenterComparisonProfileIds;
import '../company_summary/buyer_company_catalog.dart' show RevenueField;
import 'buyer_showroom.dart';
import 'dart_company_profile.dart' show companyDisplayName;
import 'entry_config.dart';
import 'models.dart';

typedef ShowroomProfile = ({BuyerPromotion? draft, String? publishedRevision});
typedef PromotionVideo = ({Uint8List bytes, String captions});

class ShowroomProfileStore {
  const ShowroomProfileStore(this.call);
  final Future<Json> Function(String, Json) call;

  Future<ShowroomProfile> supplier(Json payload) async {
    final row = await call('supplierShowroomProfile', payload);
    return (
      draft: row['draft'] is Map
          ? BuyerPromotion.fromPublished(row['draft'] as Map)
          : null,
      publishedRevision: row['publishedRevision'] as String?,
    );
  }

  Future<PromotionVideo> video(
    BuyerPromotion promotion, {
    bool draft = false,
  }) async {
    final result = await call(
      draft ? 'supplierShowroomProfile' : 'buyerShowroomPromotions',
      {
        'action': 'video',
        'companyId': promotion.companyId,
        'revision': promotion.publishedRevision,
      },
    );
    return (
      bytes: base64Decode(result['video'] as String),
      captions: result['captions'] as String,
    );
  }

  Future<List<BuyerPromotion>> published() async {
    final results = <BuyerPromotion>[];
    String? cursor;
    do {
      final page = await call('buyerShowroomPromotions', {
        'action': 'list',
        'cursor': ?cursor,
      });
      results.addAll(
        (page['cards'] as List).cast<Map>().map(BuyerPromotion.fromPublished),
      );
      cursor = page['next'] as String?;
    } while (cursor != null);
    return results;
  }
}

bool get showroomQaEnabled =>
    const bool.fromEnvironment('REFIT_SHOWROOM_QA') &&
    (isLocalWebPreview ||
        (Uri.base.scheme == 'https' &&
            Uri.base.host == 'rifit-fb9a1-ms.web.app'));

Future<List<BuyerPromotion>> loadShowroomQaVideos() async {
  if (!showroomQaEnabled) return const [];
  final base = Uri.base.resolve('/showroom-qa/');
  final response = await http
      .get(base.resolve('sources.json'))
      .timeout(const Duration(seconds: 5));
  if (response.statusCode != 200) throw StateError('QA 홍보 영상 목록을 읽을 수 없습니다.');
  final rows = (jsonDecode(utf8.decode(response.bodyBytes)) as List)
      .cast<Map>();
  final clips = <BuyerPromotion>[];
  for (final row in rows) {
    final id = row['id'] as String;
    if (!contactCenterComparisonProfileIds.contains(id)) continue;
    final alias = row['name'] as String;
    final company = companyDisplayName(row['legalName'] as String? ?? alias);
    final service = row['work'] as List;
    clips.add(
      BuyerPromotion(
        id: 'qa-$id',
        companyId: id,
        company: company,
        companyAliases: [if (company != alias) alias],
        field: RevenueField.contactCenter,
        serviceSummary: service.last as String,
        caseTitle: '',
        tasks: const [],
        scale: '',
        duration: '',
        services: const [],
        startsAt: DateTime.utc(1970),
        expiresAt: DateTime.utc(9999),
        videoUrl: base.resolve('$id/intro.mp4').toString(),
        captionsUrl: base.resolve('$id/captions.vtt').toString(),
        posterUrl: base.resolve('$id/poster.jpg').toString(),
        sourceLabel: row['source'] as String,
        sourceUrl: row['url'] as String,
      ),
    );
  }
  return clips;
}
