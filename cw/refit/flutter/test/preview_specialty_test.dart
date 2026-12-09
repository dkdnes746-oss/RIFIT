import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/preview_specialty.dart';

const operatorId = 'preview-operator';
const rivalId = 'preview-rival';
const field = '현장·물류 운영';
const secondary = '채용대행';

Map<String, dynamic> record(dynamic value) =>
    Map<String, dynamic>.from(value as Map);

void main() {
  final operator = PreviewSpecialty('operator');
  final reviewer = PreviewSpecialty('reviewer');
  final buyer = PreviewSpecialty('buyer');
  final year = buyer.publicSummary(operatorId)!['year'];

  Map<String, dynamic> submit(String requestId, int first, int second) {
    return record(
      operator.execute('specialty.submit', {
        'requestId': requestId,
        'year': year,
        'claimedField': field,
        'corpCode': '00000000',
        'projects': [
          for (final (name, won) in [(field, first), (secondary, second)])
            {
              'field': name,
              'name': '$name 예시 프로젝트',
              'won': won,
              'contractPage': 1,
              'settlementPage': 2,
            },
        ],
        'file': operator.execute('specialty.exampleFile', {}),
      }),
    );
  }

  Map<String, dynamic> approve(dynamic revision, {String? dartReference}) {
    return record(
      reviewer.execute('specialty.review', {
        'operatorId': operatorId,
        'revision': revision,
        'status': 'approved',
        'source': dartReference == null ? 'documents' : 'dart',
        'reference': dartReference ?? '예시 매출 기준',
        'totalWon': 100000000,
        'rowIndices': [0, 1],
        'hiringNote': '검토자만 보는 메모',
      }),
    );
  }

  test(
    'example approval switches a public summary without disclosing its evidence',
    () {
      expect(buyer.publicSummary(rivalId)?['leader'], '고객센터 운영');
      expect(buyer.publicSummary('preview-works'), isNull);
      final example = record(operator.execute('specialty.exampleFile', {}));
      final pdf = ascii.decode(base64Decode(example['base64'] as String));
      expect(pdf, startsWith('%PDF-1.4'));
      expect(pdf, contains('/Count 2'));
      expect(pdf, contains('Contract'));
      expect(pdf, contains('Settlement'));
      expect(pdf, contains('Customer center: 5400 million KRW'));
      expect(pdf, contains('Recruitment: 1800 million KRW'));
      expect(pdf, contains('Payroll: 1600 million KRW'));

      final sent = submit('approval', 70000000, 20000000);
      expect(sent['status'], 'submitted');
      expect(buyer.publicSummary(operatorId)?['unclassifiedShare'], 13);
      final queue = record(reviewer.execute('specialty.queue', {}));
      final visible = (queue['items'] as List)
          .map(record)
          .firstWhere((item) => item['operatorId'] == operatorId);
      expect(visible['revision'], sent['revision']);
      expect(visible['projects'], isNull);
      final dateLookup = record(
        reviewer.execute('specialty.dartRevenue', {
          'operatorId': operatorId,
          'revision': sent['revision'],
        }),
      );
      expect(dateLookup['reference'], contains('$year'));
      expect(
        () => approve(sent['revision'], dartReference: '다른 공시 번호'),
        throwsStateError,
      );
      final downloaded = record(
        reviewer.execute('specialty.download', {
          'operatorId': operatorId,
          'revision': sent['revision'],
        }),
      );
      expect(downloaded['base64'], example['base64']);
      final approved = approve(
        sent['revision'],
        dartReference: dateLookup['reference'] as String,
      );
      expect(approved['decision']['hiringNote'], '검토자만 보는 메모');
      final summary = buyer.publicSummary(operatorId)!;
      final mine = record(operator.execute('specialty.mine', {}));
      expect(mine['decision']['hiringNote'], isNull);
      expect(mine['decision']['publicSummary'], summary);
      expect(summary['status'], 'verified');
      expect(summary['leader'], field);
      expect(summary['unclassifiedShare'], 10);
      expect(
        summary.keys,
        unorderedEquals([
          'year',
          'status',
          'leader',
          'checkedAt',
          'rows',
          'unclassifiedShare',
        ]),
      );
    },
  );

  test(
    'correction preserves the last public result and a tie remains unresolved',
    () {
      final previous = buyer.publicSummary(operatorId);
      final pending = submit('correction', 50000000, 20000000);
      final revision = pending['revision'];
      final same = submit('correction', 50000000, 20000000);
      expect(same['revision'], revision);
      expect(() => submit('correction', 49000000, 20000000), throwsStateError);
      expect(
        () => submit('new-but-pending', 50000000, 20000000),
        throwsStateError,
      );
      final corrected = record(
        reviewer.execute('specialty.review', {
          'operatorId': operatorId,
          'revision': revision,
          'status': 'correction',
          'note': '정산 자료를 다시 첨부해 주세요.',
        }),
      );
      expect(corrected['status'], 'correction');
      expect(buyer.publicSummary(operatorId), previous);
      expect(() => approve(revision), throwsStateError);
      final refiled = submit('resubmission', 50000000, 20000000);
      approve(refiled['revision']);
      expect(buyer.publicSummary(operatorId)?['leader'], isNull);
      expect(buyer.publicSummary(operatorId)?['status'], 'unresolved');
      expect(buyer.publicSummary(operatorId)?['unclassifiedShare'], 30);
    },
  );

  test('access and supplied criteria are enforced before publishing', () {
    expect(() => buyer.execute('specialty.queue', {}), throwsStateError);
    expect(
      () => buyer.execute('specialty.detail', {'operatorId': operatorId}),
      throwsStateError,
    );
    expect(
      () => operator.execute('specialty.download', {'operatorId': rivalId}),
      throwsStateError,
    );
    final publicBefore = buyer.publicSummary(operatorId);
    final record = submit('bad-total', 81000000, 20000000);
    expect(() => approve(record['revision']), throwsStateError);
    expect(buyer.publicSummary(operatorId), publicBefore);
    reviewer.execute('specialty.review', {
      'operatorId': operatorId,
      'revision': record['revision'],
      'status': 'correction',
      'note': '제출 금액을 확인해 주세요.',
    });
  });

  test(
    'sample selection has a matching DART total and specialty distribution',
    () {
      const fields = ['고객센터 운영', secondary, '급여·인사관리'];
      const won = [5400000000, 1800000000, 1600000000];
      final sent = record(
        operator.execute('specialty.submit', {
          'requestId': 'sample-selection',
          'year': year,
          'claimedField': fields.first,
          'corpCode': '00000001',
          'projects': [
            for (final (index, name) in fields.indexed)
              {
                'field': name,
                'name': name,
                'won': won[index],
                'contractPage': 1,
                'settlementPage': 2,
              },
          ],
          'file': operator.execute('specialty.exampleFile', {}),
        }),
      );
      final scope = {'operatorId': operatorId, 'revision': sent['revision']};
      final matched = record(reviewer.execute('specialty.dartRevenue', scope));
      expect(matched['totalWon'], 10000000000);
      reviewer.execute('specialty.review', {
        ...scope,
        'status': 'approved',
        'source': 'dart',
        'reference': matched['reference'],
        'totalWon': matched['totalWon'],
        'rowIndices': [0, 1, 2],
      });
      final result = buyer.publicSummary(operatorId)!;
      expect(result['leader'], fields.first);
      expect(result['unclassifiedShare'], 12);
      expect((result['rows'] as List).map((row) => row['share']), [54, 18, 16]);
    },
  );
}
