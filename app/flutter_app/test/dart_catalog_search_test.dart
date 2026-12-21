import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/company_summary/buyer_company_catalog.dart';
import 'package:rifit/data/dart_company_profile.dart';
import 'package:rifit/ui/buyer_companies_view.dart';

void main() {
  const qaFile = String.fromEnvironment('DART_CATALOG_QA');
  final actual = qaFile.isEmpty
      ? const <String, dynamic>{}
      : dartMap(jsonDecode(File(qaFile).readAsStringSync()));
  final profiles = qaFile.isNotEmpty
      ? dartRows(actual['profiles']).map(DartCompanyProfile.new).toList()
      : [
          const DartCompanyProfile({
            'companyId': 'qa-example',
            'name': '가상서비스 브랜드',
            'overview': {'name': '주식회사 가상서비스'},
            'aliases': ['가상BPO'],
            'catalogProfile': true,
            'sourceCheckedAt': '2026-12-15T00:00:00Z',
            'operations': [
              {'field': 'logistics'},
            ],
            'purposes': [
              {'field': 'retail'},
            ],
          }),
        ];

  test('approved alias matches an individual profile and operations drive the field filter', () {
    final catalog = profiles.map(BuyerCompanyRecord.fromDart).toList();
    for (final row
        in qaFile.isEmpty
            ? [
                {
                  'companyId': 'qa-example',
                  'aliases': [
                    '가상BPO',
                    '가상 BPO',
                    '가상서비스 브랜드',
                    '주식회사 가상서비스',
                    '(주)가상서비스',
                  ],
                  'operation': 'logistics',
                },
              ]
            : dartRows(actual['known'])) {
      final operation = RevenueField.values.byName(row['operation'] as String);
      for (final alias in row['aliases'] as List) {
        final filter = BuyerCompanyFilter(
          name: alias as String,
          operation: operation,
        );
        expect(filter.applyTo(catalog).map((row) => row.id), [
          row['companyId'],
        ]);
      }
    }
    final staffing = const BuyerCompanyFilter(operation: RevenueField.staffing);
    expect(staffing.applyTo(catalog), isEmpty);
    if (qaFile.isEmpty) {
      const retail = BuyerCompanyFilter(operation: RevenueField.retail);
      expect(retail.applyTo(catalog), isEmpty);
    }
  });

  for (final width in [1440.0, 390.0]) {
    testWidgets('company search and detail at ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: RoleCompanyDashboard(
                comparePath: '/compare',
                location: state.uri,
                profiles: profiles,
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      final alias = qaFile.isEmpty ? '가상 BPO' : '효성 ITX';
      final input = find.byKey(const ValueKey('buyer-company-name'));
      await tester.enterText(input, alias);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('검색 결과 1건'), findsOneWidget);
      final row = find.text(qaFile.isEmpty ? '(주)가상서비스' : '효성아이티엑스(주)');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('공시 기반 정보'), findsOneWidget);
      final back = find.text('검색 결과로 돌아가기');
      await tester.ensureVisible(back);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('검색 결과 1건'), findsOneWidget);
      expect(tester.widget<TextField>(input).controller?.text, alias);
      if (width == 1440 && qaFile.isNotEmpty) {
        for (final profile in profiles) {
          await tester.enterText(input, profile.aliases.first);
          await tester.testTextInput.receiveAction(TextInputAction.search);
          await tester.pumpAndSettle();
          expect(find.text('검색 결과 1건'), findsOneWidget);
          expect(find.text(profile.name), findsOneWidget);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}
