import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/concepts.dart';
import 'package:rifit/market_landing.dart';

void main() {
  testWidgets(
    'market landing exposes both businesses and opens the chosen field',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 930);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final routes = <(String, String)>[];
      var paid = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: Concept.market.theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MarketLanding(
                open: (role, section) => routes.add((role, section)),
                preview: true,
                paid: () => paid = true,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('제안 요청 시작'));
      await tester.tap(find.text('운영기업 찾기'));
      await tester.tap(find.text('유료 기능 체험'));
      await tester.tap(find.text('예시 심사 열기'));
      await tester.tap(find.text('입찰공고'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('예시 공고 열기'));

      final customers = find.text('고객센터');
      await tester.ensureVisible(customers);
      await tester.tap(customers);

      expect(paid, isTrue);
      expect(routes, [
        ('buyer', 'bidNew'),
        ('buyer', 'directory'),
        ('buyer', 'bidOpen:preview-rfp-review'),
        ('operator', 'bidOpen:preview-rfp-public'),
        ('buyer', 'directory:고객센터'),
      ]);
      expect(tester.takeException(), isNull);
    },
  );
}
