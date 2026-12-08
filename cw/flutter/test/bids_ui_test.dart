import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/bids.dart';
import 'package:rifit/concept_ledger.dart';
import 'package:rifit/workspace.dart';

const rfp = <String, dynamic>{
  'id': 'bid1',
  'title': '채용 운영',
  'description': '채용 업무를 위탁합니다.',
  'buyerId': 'buyer1',
  'buyerName': '발주 주식회사',
  'status': 'review',
  'effectiveStatus': 'review',
  'due': '2030-01-01T14:59:00Z',
  'sector': 'private',
  'visibility': 'invite',
  'version': 4,
  'invited': ['op1'],
  'rubric': [
    {'id': 'staff', 'label': '운영 인력 계획', 'weight': 100},
  ],
  'requirements': [
    {'id': 'offer', 'kind': 'pdf', 'label': '운영 제안서', 'required': true},
  ],
};
const proposal = <String, dynamic>{
  'operatorId': 'op1',
  'operatorName': '운영 주식회사',
  'version': 2,
  'revision': 1,
  'status': 'submitted',
  'submittedAt': '2026-01-03T02:00:00Z',
  'notes': '2개조 운영',
  'price': 100000,
  'files': [
    {'id': 'doc', 'name': '운영안.pdf', 'requirementId': 'offer'},
  ],
  'aiEvaluation': {
    'summary': '예상 운영 계획입니다.',
    'total': 75,
    'criteria': [
      {
        'label': '인력',
        'weight': 100,
        'score': 75,
        'page': 2,
        'fileName': '실적.pdf',
        'reason': '운영 계획 제시',
      },
    ],
  },
};

class _ReviewWorkspace extends Workspace {
  _ReviewWorkspace(String role) : super(token: () async => 'test') {
    data = {
      'role': role,
      'orgId': role == 'buyer' ? 'buyer1' : 'op1',
      'workPro': true,
      'rfps': [rfp],
      'bidFolder': [
        {'rfpId': 'bid1', 'status': 'submitted'},
      ],
      'directory': {
        'operators': [
          {'id': 'op1', 'name': '운영 주식회사'},
        ],
        'favoriteIds': ['op1'],
      },
    };
  }
  final calls = <String>[];
  Map<String, dynamic>? evaluation;
  @override
  Future<dynamic> act(
    String action, [
    Map<String, dynamic> input = const {},
  ]) async {
    calls.add(action);
    if (action == 'ai.evaluate') {
      return evaluation = {'summary': '새 분석 결과입니다.', 'total': 84};
    }
    if (action == 'bids.detail') {
      return {
        'rfp': rfp,
        'proposals': [
          {...proposal, if (evaluation != null) 'aiEvaluation': evaluation},
        ],
        'history': [
          {'summary': '제안서 제출', 'at': '2026-01-03T02:00:00Z'},
        ],
      };
    }
    throw UnsupportedError('Unexpected action: $action');
  }
}

Future<void> _showBidsPage(
  WidgetTester tester,
  _ReviewWorkspace workspace,
  String section,
  Size size,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(workspace.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            child: BidsPage(
              workspace: workspace,
              section: section,
              navigate: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'interactive ledger compares evidence with a tap on 320px and desktop',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final width in [320.0, 1180.0]) {
        tester.view.physicalSize = Size(width, 800);
        var entered = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: LedgerLanding(login: () => entered = true),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final target = find.text('32');
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(find.text('12쪽'), findsOneWidget);
        expect(find.text('이음오퍼레이션 제안서.pdf'), findsOneWidget);
        const enterLabel = bool.fromEnvironment('PUBLIC_PREVIEW')
            ? '기업 역할로 체험하기'
            : '회사 이메일로 입장';
        final login = find.text(enterLabel);
        await tester.ensureVisible(login);
        await tester.tap(login);
        expect(entered, isTrue);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'mobile buyer opens review, checks AI source and reviewer inputs',
    (tester) async {
      final workspace = _ReviewWorkspace('buyer');
      await _showBidsPage(tester, workspace, 'review', const Size(360, 680));
      await tester.tap(find.text('채용 운영'));
      await tester.pumpAndSettle();
      expect(workspace.calls, contains('bids.detail'));
      final panel = find.widgetWithText(ExpansionTile, '운영 주식회사');
      await tester.ensureVisible(panel);
      await tester.tap(panel);
      await tester.pumpAndSettle();
      expect(find.text('실적.pdf 2쪽 · 운영 계획 제시'), findsOneWidget);
      expect(find.text('PDF 1개 첨부'), findsOneWidget);
      expect(find.text('운영안.pdf'), findsOneWidget);
      final evaluate = find.widgetWithText(OutlinedButton, 'AI 예비 평가');
      await tester.ensureVisible(evaluate);
      await tester.tap(evaluate);
      await tester.pumpAndSettle();
      await tester.tap(find.text('분석 실행'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('bid-score-comparison')),
          matching: find.text('84 / 100'),
        ),
        findsOneWidget,
      );
      expect(find.text('새 분석 결과입니다.'), findsOneWidget);
      final score = find.text('심사 점수 입력');
      await tester.ensureVisible(score);
      await tester.tap(score);
      await tester.pumpAndSettle();
      await tester.tap(find.text('평가 저장'));
      await tester.pumpAndSettle();
      expect(find.textContaining('사이로 입력'), findsOneWidget);
      expect(workspace.calls, isNot(contains('bids.review')));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'comparison shows formatted prices and gated AI scores at mobile and desktop sizes',
    (tester) async {
      final workspace = _ReviewWorkspace('buyer');
      workspace.data['workPro'] = false;
      await _showBidsPage(
        tester,
        workspace,
        'bidOpen:bid1',
        const Size(320, 680),
      );
      for (final width in [320.0, 1100.0]) {
        tester.view.physicalSize = Size(width, 680);
        await tester.pumpAndSettle();
        final comparison = find.byKey(const ValueKey('bid-score-comparison'));
        for (final value in ['100,000원', '구독 시 확인', '미평가']) {
          expect(
            find.descendant(of: comparison, matching: find.text(value)),
            findsOneWidget,
          );
        }
        expect(
          find.byType(DataTable),
          width == 320 ? findsNothing : findsOneWidget,
        );
        expect(find.text('75 / 100'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    '320px operator filters own folder, clears query and opens a proposal',
    (tester) async {
      final workspace = _ReviewWorkspace('operator');
      await _showBidsPage(tester, workspace, 'review', const Size(320, 680));
      expect(find.text('내 제안 · 제출 완료'), findsOneWidget);
      final search = find.byType(TextField);
      await tester.enterText(search, '없는입찰');
      await tester.pumpAndSettle();
      expect(find.text('검색 조건에 맞는 입찰이 없습니다.'), findsOneWidget);
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('초대받은 입찰'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('채용 운영'));
      await tester.tap(find.text('채용 운영'));
      await tester.pumpAndSettle();
      expect(find.text('우리 회사 제안서'), findsOneWidget);
      expect(find.text('제안 금액 100,000원'), findsOneWidget);
      expect(find.text('제안서 비교'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'deep link private RFP draft uses selected operator and fixed rubric',
    (tester) async {
      final workspace = _ReviewWorkspace('buyer');
      await _showBidsPage(
        tester,
        workspace,
        'bidNew:op1',
        const Size(320, 600),
      );
      expect(find.widgetWithText(Dialog, '입찰 작성'), findsOneWidget);
      expect(find.widgetWithText(InputChip, '운영 주식회사'), findsOneWidget);
      final staff = tester
          .widgetList<TextField>(find.byType(TextField))
          .firstWhere((field) => field.controller?.text == '운영 인력 계획');
      expect(staff.readOnly, isTrue);
      await tester.tap(find.text('초안 저장'));
      await tester.pumpAndSettle();
      expect(find.textContaining('마감일을 입력'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('supplier cannot score and sees own submitted file history', (
    tester,
  ) async {
    final workspace = _ReviewWorkspace('operator');
    await _showBidsPage(
      tester,
      workspace,
      'bidOpen:bid1',
      const Size(740, 350),
    );
    expect(find.text('우리 회사 제안서'), findsOneWidget);
    expect(find.text('제출본 기록'), findsOneWidget);
    expect(find.text('심사 점수 입력'), findsNothing);
    expect(find.text('업체 추가 초대'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
