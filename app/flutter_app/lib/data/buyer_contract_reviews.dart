import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart';
import 'models.dart';
import 'workspace_preview_storage.dart';

enum ReviewIntent {
  yes('있음'),
  no('없음'),
  undecided('판단 보류');

  const ReviewIntent(this.label);
  final String label;
}

enum ReviewStatus {
  draft('임시저장'),
  pending('검토 중'),
  published('공개'),
  private('비공개');

  const ReviewStatus(this.label);
  final String label;
}

typedef ReviewSupplier = ({String id, String name});

const reviewFields = [
  RevenueField.logistics,
  RevenueField.manufacturing,
  RevenueField.retail,
  RevenueField.contactCenter,
  RevenueField.facilities,
  RevenueField.healthcare,
];

String reviewLocation(
  String supplierId,
  RevenueField? field, {
  String? supplierName,
}) => Uri(
  path: '/work/buyer/contracts',
  queryParameters: {
    'supplier': supplierId,
    'field': ?field?.name,
    'supplierName': ?supplierName,
  },
).toString();

class ContractReview {
  const ContractReview({
    required this.id,
    this.supplierId = '',
    this.supplierName = '',
    this.externalSupplier = false,
    this.field,
    this.dispatch = false,
    this.work = '',
    this.startMonth = '',
    this.endMonth = '',
    this.strengths = '',
    this.cautions = '',
    this.otherOpinion = '',
    this.intent,
    this.authorLabel = '사용기업',
    this.consent = false,
    this.directUseConfirmed = false,
    this.writtenAt = 0,
    this.version = 0,
    this.status = ReviewStatus.draft,
  });

  factory ContractReview.fromJson(Json row, {bool public = false}) =>
      ContractReview(
        id: row['id'] as String,
        supplierId: (row['supplierId'] as String?) ?? '',
        supplierName: (row['supplierName'] as String?) ?? '',
        externalSupplier: row['externalSupplier'] == true,
        field: RevenueField.values.asNameMap()[row['field']],
        dispatch: row['dispatch'] == true,
        work: (row['work'] as String?) ?? '',
        startMonth: (row['startMonth'] as String?) ?? '',
        endMonth: (row['endMonth'] as String?) ?? '',
        strengths: (row['strengths'] as String?) ?? '',
        cautions: (row['cautions'] as String?) ?? '',
        otherOpinion: (row['otherOpinion'] as String?) ?? '',
        intent: ReviewIntent.values.asNameMap()[row['intent']],
        authorLabel: (row['authorLabel'] as String?) ?? '사용기업',
        consent: row['consent'] == true,
        directUseConfirmed: row['directUseConfirmed'] == true,
        writtenAt: (row['writtenAt'] as num?)?.toInt() ?? 0,
        version: (row['version'] as num?)?.toInt() ?? 0,
        status: public
            ? ReviewStatus.published
            : ReviewStatus.values.byName(row['status'] as String),
      );

  final String id, supplierId, supplierName, work, startMonth, endMonth;
  final String strengths, cautions, otherOpinion, authorLabel;
  final RevenueField? field;
  final ReviewIntent? intent;
  final ReviewStatus status;
  final bool dispatch, consent, externalSupplier, directUseConfirmed;
  final int writtenAt, version;

  Json get input => {
    'supplierId': supplierId,
    'externalSupplier': externalSupplier,
    if (externalSupplier) 'supplierName': supplierName,
    'field': field?.name,
    'dispatch': dispatch,
    'work': work,
    'startMonth': startMonth,
    'endMonth': endMonth,
    'strengths': strengths,
    'cautions': cautions,
    'otherOpinion': otherOpinion,
    'intent': intent?.name,
    'consent': consent,
    'directUseConfirmed': directUseConfirmed,
  };
}

abstract interface class ContractReviewStore {
  Future<List<ReviewSupplier>> catalog();
  Future<List<ContractReview>> list({required bool mine});
  Future<void> save(ContractReview review, String action);
}

class FirebaseContractReviewStore implements ContractReviewStore {
  const FirebaseContractReviewStore(this.call);
  final Future<Json> Function(Json) call;

  Future<List<Json>> _pages(Json query) async {
    Object? cursor;
    final rows = <Json>[];
    do {
      final page = await call({...query, 'cursor': ?cursor});
      rows.addAll(
        (page['rows'] as List).whereType<Map>().map(
          (row) => Map<String, dynamic>.from(row),
        ),
      );
      cursor = page['next'];
    } while (cursor != null);
    return rows;
  }

  @override
  Future<List<ReviewSupplier>> catalog() async {
    final pages = await Future.wait([
      _pages({'action': 'catalog', 'source': 'dart'}),
      _pages({'action': 'catalog', 'source': 'showroom'}),
    ]);
    final byId = <String, ReviewSupplier>{};
    for (final page in pages) {
      for (final row in page) {
        final id = row['id'] as String;
        byId.putIfAbsent(id, () => (id: id, name: row['name'] as String));
      }
    }
    return byId.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<List<ContractReview>> list({required bool mine}) async => [
    for (final row in await _pages({'action': mine ? 'mine' : 'list'}))
      ContractReview.fromJson(row, public: !mine),
  ];

  @override
  Future<void> save(ContractReview review, String action) async {
    await call({
      'action': action,
      'reviewId': review.id,
      'version': review.version,
      if (action != 'withdraw') 'review': review.input,
    });
  }
}

class PreviewContractReviewStore implements ContractReviewStore {
  const PreviewContractReviewStore(this.storage, this.buyerName);
  final WorkspacePreviewStorage storage;
  final String buyerName;
  static const _storageKey = 'buyer-contract-reviews-v1';

  @override
  Future<List<ReviewSupplier>> catalog() async => [
    (id: buyerLogisticsCompany.id, name: buyerLogisticsCompany.name),
    for (final supplier in buyerComparisonCatalog)
      (id: supplier.id, name: supplier.name),
  ];

  @override
  Future<List<ContractReview>> list({required bool mine}) async {
    if (!mine) return const [];
    final stored = await storage.read(_storageKey);
    return [
      for (final row in stored.values.whereType<Map>())
        ContractReview.fromJson(Map<String, dynamic>.from(row)),
    ]..sort((a, b) => b.writtenAt.compareTo(a.writtenAt));
  }

  @override
  Future<void> save(ContractReview review, String action) async {
    if (action == 'submit' && !review.directUseConfirmed) {
      throw const WorkspaceException('우리 회사가 직접 이용한 업체인지 확인해 주세요.');
    }
    final stored = await storage.read(_storageKey);
    final current = stored[review.id] as Map?;
    if ((current?['version'] ?? 0) != review.version) {
      throw const WorkspaceException('후기가 변경되었습니다. 다시 불러와 주세요.');
    }
    final suppliers = await catalog();
    stored[review.id] = {
      if (action == 'withdraw') ...?current else ...review.input,
      'id': review.id,
      if (action != 'withdraw') ...{
        'supplierName': review.externalSupplier
            ? review.supplierName
            : suppliers
                      .where((item) => item.id == review.supplierId)
                      .firstOrNull
                      ?.name ??
                  '',
        'authorLabel': review.consent ? buyerName : '사용기업',
      },
      'version': review.version + 1,
      'writtenAt': DateTime.now().millisecondsSinceEpoch,
      'status': switch (action) {
        'submit' => ReviewStatus.pending.name,
        'withdraw' => ReviewStatus.private.name,
        _ => ReviewStatus.draft.name,
      },
    };
    await storage.write(_storageKey, stored);
  }
}
