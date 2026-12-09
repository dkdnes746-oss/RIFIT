import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/preview_workspace.dart';
import 'package:rifit/workspace.dart';

Future<Map<String, dynamic>> request(
  Workspace workspace,
  String action, [
  Map<String, dynamic> input = const {},
]) async =>
    Map<String, dynamic>.from(await workspace.act(action, input) as Map);

List<Map<String, dynamic>> records(Object? value) =>
    (value as List).cast<Map<String, dynamic>>();

String get due =>
    DateTime.now().toUtc().add(const Duration(days: 5)).toIso8601String();

const reviewId = 'preview-rfp-review';
const operatorId = 'preview-operator';
const rubric = [
  {'id': 'staff', 'label': '운영 인력 계획', 'weight': 40},
  {'id': 'experience', 'label': '유사 운영 실적', 'weight': 35},
  {'id': 'cost', 'label': '비용과 별도 조건', 'weight': 25},
];

void main() {
  test(
    'inviting a saved company allows proposal and review across roles',
    () async {
      final buyer = PreviewWorkspace('buyer');
      final operator = PreviewWorkspace('operator');
      addTearDown(buyer.dispose);
      addTearDown(operator.dispose);
      expect(buyer.data['preview'], isTrue);
      expect(operator.data['preview'], isTrue);

      await request(buyer, 'directory.favorite', {
        'operatorId': operatorId,
        'saved': true,
      });
      final favorites = await request(buyer, 'directory.favoritesList');
      expect(favorites['favoriteIds'], contains(operatorId));
      final created = await request(buyer, 'bids.create', {
        'title': '회귀 검증용 지명 공고',
        'description': '회사 역할 전환 검증',
        'category': '인력파견',
        'sector': 'private',
        'visibility': 'invite',
        'due': due,
        'invited': favorites['favoriteIds'],
        'rubric': rubric,
        'requirements': [
          {'id': 'proof', 'label': 'PDF 증빙', 'kind': 'pdf', 'required': true},
        ],
      });
      final input = {'rfpId': created['id']};
      await expectLater(
        request(operator, 'bids.detail', input),
        throwsA(isA<WorkspaceError>()),
      );
      await request(buyer, 'bids.publish', input);
      await operator.refresh();
      final publicDetail = await request(operator, 'bids.detail', input);
      expect(publicDetail['rfp']['invited'], [operatorId]);
      expect(publicDetail['rfp']['submittedCount'], isNull);

      final draft = await request(operator, 'bids.draft', {
        ...input,
        'notes': '초안',
      });
      final before = await request(buyer, 'bids.detail', input);
      expect(before['proposals'], isEmpty);
      await expectLater(
        request(operator, 'bids.submit', {
          ...input,
          'version': draft['proposal']['version'],
        }),
        throwsA(isA<WorkspaceError>()),
      );
      final sample = await request(buyer, 'bids.download', {
        'rfpId': reviewId,
        'operatorId': operatorId,
        'fileId': 'preview-review-operator-pdf',
      });
      expect(
        ascii.decode(base64Decode(sample['base64'] as String)),
        startsWith('%PDF-1.4'),
      );
      final submitted = await request(operator, 'bids.submit', {
        ...input,
        'version': draft['proposal']['version'],
        'notes': '제출 테스트',
        'price': 12000000,
        'files': [
          {
            'name': '제출 테스트.pdf',
            'base64': sample['base64'],
            'requirementId': 'proof',
          },
        ],
      });
      await buyer.refresh();
      final comparison = await request(buyer, 'bids.detail', input);
      expect(comparison['rfp']['submittedCount'], 1);
      expect(records(comparison['proposals']).single['price'], 12000000);
      expect(
        records(operator.data['bidFolder']).map((r) => r['rfpId']),
        contains(created['id']),
      );

      await request(buyer, 'bids.stage', {...input, 'status': 'review'});
      final assessed = await request(buyer, 'bids.review', {
        ...input,
        'operatorId': operatorId,
        'version': submitted['proposal']['version'],
        'scores': {'staff': 38, 'experience': 30, 'cost': 22},
      });
      expect(assessed['proposal']['assessment']['total'], 90);
      final ownDetail = await request(operator, 'bids.detail', input);
      expect(records(ownDetail['proposals']).single['assessment'], isNull);
      expect(
        records(
          ownDetail['history'],
        ).where((event) => event['type'] == 'review'),
        isEmpty,
      );
    },
  );

  test(
    'paid AI preview cites only example PDFs and can export its review',
    () async {
      final buyer = PreviewWorkspace('buyer');
      final operator = PreviewWorkspace('operator');
      addTearDown(buyer.dispose);
      addTearDown(operator.dispose);
      const input = {'rfpId': reviewId, 'operatorId': operatorId};
      await expectLater(request(buyer, 'ai.evaluate', input), throwsStateError);
      final order = await request(buyer, 'commerce.request', {
        'sku': 'work',
        'purpose': '예비 점수 화면 체험',
        'desiredDate': due,
      });
      await request(buyer, 'commerce.accept', {'orderId': order['id']});
      expect(buyer.workPro, isTrue);
      expect(operator.workPro, isFalse);
      final result = await request(buyer, 'ai.evaluate', input);
      expect(result['summary'], contains('예시'));
      expect(
        records(result['criteria']).first['fileId'],
        'preview-review-operator-pdf',
      );
      expect(records(result['criteria']).first['page'], 1);
      final reviewed = await request(buyer, 'bids.detail', input);
      final own = records(
        reviewed['proposals'],
      ).firstWhere((r) => r['operatorId'] == operatorId);
      expect(own['aiEvaluation']['total'], result['total']);
      final csv = await request(buyer, 'bids.export', input);
      expect(csv['csv'], contains('체험 예시'));
      await request(buyer, 'commerce.end', {'orderId': order['id']});
      expect(buyer.workPro, isFalse);
      await expectLater(
        request(buyer, 'bids.export', input),
        throwsA(isA<WorkspaceError>()),
      );
    },
  );

  test('direct paid mode enables each role without creating orders', () async {
    final buyer = PreviewWorkspace('buyer');
    final operator = PreviewWorkspace('operator');
    addTearDown(buyer.dispose);
    addTearDown(operator.dispose);

    buyer.setInstantAccess(true);
    operator.setInstantAccess(true);
    expect((buyer.workPro, buyer.promoPro), (true, false));
    expect((operator.workPro, operator.promoPro), (true, true));
    expect((await request(buyer, 'commerce.list'))['orders'], isEmpty);
    expect((await request(operator, 'commerce.list'))['orders'], isEmpty);
    expect(
      records(buyer.data['directory']['sponsors']).map((p) => p['id']),
      contains(operatorId),
    );

    final score = await request(buyer, 'ai.evaluate', {
      'rfpId': reviewId,
      'operatorId': operatorId,
    });
    expect(score['summary'], contains('예시'));
    expect(
      (await request(operator, 'ai.guidance', {
        'rfpId': 'preview-rfp-public',
      }))['tips'],
      isNotEmpty,
    );
    await expectLater(
      request(operator, 'ai.evaluate', {
        'rfpId': reviewId,
        'operatorId': operatorId,
      }),
      throwsStateError,
    );

    buyer.setInstantAccess(false);
    operator.setInstantAccess(false);
    expect(
      (buyer.workPro, operator.workPro, operator.promoPro),
      (false, false, false),
    );
    expect(
      records(buyer.data['directory']['sponsors']).map((p) => p['id']),
      isNot(contains(operatorId)),
    );
  });

  test(
    'promotion is independent of work and suppliers cannot download rival PDFs',
    () async {
      final buyer = PreviewWorkspace('buyer');
      final operator = PreviewWorkspace('operator');
      addTearDown(buyer.dispose);
      addTearDown(operator.dispose);
      expect(operator.promoPro, isFalse);
      final order = await request(operator, 'commerce.request', {
        'sku': 'promotion',
        'purpose': '상단 홍보 체험',
        'desiredDate': due,
      });
      await request(operator, 'commerce.accept', {'orderId': order['id']});
      expect(operator.promoPro, isTrue);
      expect(operator.workPro, isFalse);
      await buyer.refresh();
      expect(
        records(buyer.data['directory']['sponsors']).map((r) => r['id']),
        contains(operatorId),
      );
      await expectLater(
        request(operator, 'bids.download', {
          'rfpId': reviewId,
          'operatorId': 'preview-rival',
          'fileId': 'preview-review-operator-pdf',
        }),
        throwsA(isA<WorkspaceError>()),
      );
    },
  );
}
