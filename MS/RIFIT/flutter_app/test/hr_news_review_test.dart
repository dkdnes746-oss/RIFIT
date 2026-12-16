import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/platform_admin.dart';
import 'package:rifit/ui/hr_news_review_panel.dart';

void main() {
  testWidgets(
    'admin reviews a link and adds the BPO topic to a published story on mobile',
    (tester) async {
      tester.view.physicalSize = const Size(390, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Json? item;
      bool approved = false;
      int revision = 1;
      final store = PlatformAdminStore((name, [body = const {}]) async {
        expect(name, 'adminHrNews');
        return switch (body['action']) {
          'list' => {
            'rows': [
              if (item != null &&
                  (body['state'] == 'approved' ? approved : !approved))
                {
                  'id': 'story-1',
                  'revision': revision,
                  'state': approved ? 'approved' : 'pending',
                  'published': approved || revision > 1,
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
          'edit' => () {
            expect(body['id'], 'story-1');
            expect(body['revision'], 2);
            final revised = Map<String, dynamic>.from(body['item'] as Map);
            expect(revised['topics'], [
              'relations',
              'bpo',
              'illegal-dispatch',
              'minimum-wage',
            ]);
            expect(revised['title'], item?['title']);
            expect(revised['url'], item?['url']);
            item = revised;
            revision++;
            approved = false;
            return {'state': 'pending'};
          }(),
          'publish' => () {
            expect(body['id'], 'story-1');
            expect(body['revision'], revision);
            expect(body['confirmed'], true);
            revision++;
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

      await tester.tap(find.widgetWithText(ChoiceChip, '공개 승인'));
      await tester.pumpAndSettle();
      final edit = find.text('검토 내용 수정');
      if (edit.evaluate().isEmpty) {
        final story = find.text('가상 노사관계 기사');
        await tester.ensureVisible(story);
        await tester.tap(story);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      for (final label in ['BPO 업계', '불법파견', '최저임금']) {
        final chip = find.widgetWithText(FilterChip, label);
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(chip).selected, isTrue);
      }
      await tester.tap(find.text('검토 대기로 저장'));
      await tester.pumpAndSettle();
      expect(approved, isFalse);
      expect(revision, 3);
      expect(tester.takeException(), isNull);
    },
  );
}
