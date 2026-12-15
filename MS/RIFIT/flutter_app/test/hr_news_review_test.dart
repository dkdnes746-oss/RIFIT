import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/platform_admin.dart';
import 'package:rifit/ui/hr_news_review_panel.dart';

void main() {
  testWidgets(
    'admin registers a link and explicitly approves a pending story on mobile',
    (tester) async {
      tester.view.physicalSize = const Size(390, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Json? item;
      bool approved = false;
      final store = PlatformAdminStore((name, [body = const {}]) async {
        expect(name, 'adminHrNews');
        return switch (body['action']) {
          'list' => {
            'rows': [
              if (item != null && !approved)
                {
                  'id': 'story-1',
                  'revision': 1,
                  'state': 'pending',
                  'published': false,
                  'item': item,
                },
            ],
            'sources': [],
          },
          'create' => () {
            item = Map<String, dynamic>.from(body['item'] as Map);
            expect(item?['topics'], ['relations']);
            expect(item?['kind'], 'article');
            return {'state': 'pending'};
          }(),
          'publish' => () {
            expect(body['id'], 'story-1');
            expect(body['revision'], 1);
            expect(body['confirmed'], true);
            approved = true;
            return {'state': 'approved'};
          }(),
          _ => throw StateError('Unexpected admin action'),
        };
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: HrNewsReviewPanel(store: store)),
          ),
        ),
      );
      await tester.tap(find.text('인사·노무 뉴스 검토'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('원문 링크 등록'));
      await tester.pumpAndSettle();
      Future<void> fill(String label, String value) async {
        final field = find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.labelText == label,
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
      }

      await fill('제목', '가상 노사관계 기사');
      await fill('매체명', '예시신문');
      await fill('출처 원문 링크 (HTTPS)', 'https://news.example.com/hr/story');
      await fill('게시일 (YYYY-MM-DD)', '2026-12-11');
      await tester.ensureVisible(find.text('노사관계'));
      await tester.tap(find.text('노사관계'));
      await tester.tap(find.text('검토 대기로 저장'));
      await tester.pumpAndSettle();
      expect(approved, isFalse);
      await tester.ensureVisible(find.text('가상 노사관계 기사'));
      await tester.tap(find.text('가상 노사관계 기사'));
      await tester.pumpAndSettle();
      final publish = find.widgetWithText(FilledButton, '공개 승인');
      await tester.ensureVisible(publish);
      await tester.tap(publish);
      await tester.pumpAndSettle();
      expect(approved, isFalse);
      await tester.tap(find.text('검토 완료 · 공개'));
      await tester.pumpAndSettle();
      expect(approved, isTrue);
      expect(find.text('검토한 소식을 공개했습니다.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
