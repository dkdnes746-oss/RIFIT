import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_company_catalog.dart';
import 'package:rifit/data/buyer_showroom.dart';
import 'package:rifit/data/showroom_profile.dart';
import 'package:rifit/ui/buyer_showroom_view.dart';
import 'package:rifit/ui/vendor_showroom_profile.dart';

void main() {
  test(
    'featured showroom order applies only to companies that match the filter',
    () {
      const entries = [
        (id: 'dart-00372882', name: 'KT CS'),
        (id: 'dart-00372873', name: 'KT is'),
        (id: 'dart-00414850', name: '효성ITX'),
      ];
      final promotions = entries.map(
        (entry) => BuyerPromotion.fromPublished({
          'companyId': entry.id,
          'company': entry.name,
          'field': 'contactCenter',
          'summary': '고객 상담',
          'revision': 'fixture',
          'kind': 'video',
        }),
      );
      final now = DateTime.utc(2026, 12, 17);
      expect(
        const ShowroomFilter()
            .results(promotions, now)
            .map((promotion) => promotion.company),
        ['효성ITX', 'KT is', 'KT CS'],
      );
      expect(
        const ShowroomFilter(keyword: 'KT')
            .results(promotions, now)
            .map((promotion) => promotion.company),
        ['KT is', 'KT CS'],
      );
      expect(
        const ShowroomFilter(field: RevenueField.logistics)
            .results(promotions, now),
        isEmpty,
      );
    },
  );

  for (final video in [false, true]) {
    testWidgets('390px teaser keeps its actions visible for video=$video', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var mediaOpens = 0;
      var detailsOpens = 0;
      final promotion = BuyerPromotion(
        id: 'test',
        companyId: 'company',
        company: '리핏 수도권 물류센터 운영 및 입출고 지원 협력기업 테스트',
        field: RevenueField.logistics,
        serviceSummary: '물류센터 운영 지원',
        caseTitle: '',
        tasks: const [],
        scale: '',
        duration: '',
        services: const [],
        startsAt: DateTime.utc(2026),
        expiresAt: DateTime.utc(2027),
        companyVideo: video,
        slides: const [
          (title: '입고', body: '검수를 지원합니다.'),
          (title: '출고', body: '포장을 지원합니다.'),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BuyerPromotionCard(
              promotion: promotion,
              onMedia: () => mediaOpens++,
              onOpen: () => detailsOpens++,
            ),
          ),
        ),
      );
      expect(find.text('기업 홍보'), findsOneWidget);
      expect(find.text('2장'), video ? findsNothing : findsOneWidget);
      expect(
        find.byIcon(Icons.play_arrow_rounded),
        video ? findsWidgets : findsNothing,
      );
      await tester.tap(find.text(video ? '영상 보기' : '기업소개 보기'));
      expect(mediaOpens, 1);
      expect(detailsOpens, 0);
      await tester.tap(find.text('홍보 상세 보기'));
      expect(detailsOpens, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Company Profile stops adding slides at five', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VendorShowroomProfile(
              canEdit: true,
              store: ShowroomProfileStore(
                (_, _) async => {'draft': null, 'publishedRevision': null},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final add = find.widgetWithText(TextButton, '슬라이드 추가');
    for (var index = 1; index < 5; index++) {
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
    }
    expect(find.text('슬라이드 5'), findsOneWidget);
    expect(tester.widget<TextButton>(add).onPressed, isNull);
    expect(find.text('홍보관에 게시'), findsNothing);
  });
}
