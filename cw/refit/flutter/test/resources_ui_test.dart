import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/preview_workspace.dart';
import 'package:rifit/resources.dart';

void main() {
  testWidgets(
    'resource library, role community and private inquiries work on a small screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final buyer = PreviewWorkspace('buyer');
      final operator = PreviewWorkspace('operator');
      addTearDown(buyer.dispose);
      addTearDown(operator.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                child: ResourcesPage(workspace: buyer),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder target) async {
        await tester.pumpAndSettle();
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(find.byTooltip('입찰 참여 체크리스트 다운로드'), findsOneWidget);
      expect(find.byTooltip('BPO 제안서 기본 양식 다운로드'), findsOneWidget);
      await tap(find.text('도급과 파견을 검토할 때 확인할 자료'));
      expect(find.textContaining('관련 법령 원문'), findsOneWidget);

      await tap(find.text('커뮤니티'));
      await tap(find.text('새 글 작성'));
      await tester.enterText(find.byType(TextField).first, '현장 방문 일정');
      await tester.enterText(find.byType(TextField).last, '방문 절차를 문의합니다.');
      await tap(find.text('게시글 등록'));
      await tap(find.text('현장 방문 일정'));
      await tap(find.text('댓글 작성'));
      await tester.enterText(find.byType(TextField), '일정을 공지했습니다.');
      await tap(find.text('댓글 등록'));
      expect(find.text('일정을 공지했습니다.'), findsOneWidget);
      final publicPosts = await operator.act('resources.listPosts');
      expect(
        publicPosts['items'].where((post) => post['title'] == '현장 방문 일정'),
        isEmpty,
      );

      await tap(find.text('고객문의'));
      await tap(find.text('문의하기'));
      await tester.enterText(find.byType(TextField), '서류 발급 방법을 알려 주세요.');
      await tap(find.text('문의 접수'));
      expect(find.text('서류 발급 방법을 알려 주세요.'), findsOneWidget);
      final otherTickets = await operator.act('resources.myTickets');
      expect(otherTickets['items'], isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
