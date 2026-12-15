import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/entry_config.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/data/vendor_sms.dart';
import 'package:rifit/role_workspace.dart';
import 'package:rifit/ui/preferences.dart';
import 'package:rifit/ui/vendor_bids_view.dart';
import 'package:rifit/ui/vendor_sms_control.dart';

const _sample = ('demo', 'demo');

void main() {
  test('preview settings retain only a masked sample choice and exclude ineligible targets', () {
    const settings = VendorSmsSettings(
      number: VendorSmsSampleNumber.first,
      enabled: true,
      targets: {BidKind.public, BidKind.private},
      fields: {'물류 운영'},
    );
    expect(settings.allowedTargets(privateAccess: false), {BidKind.public});
    expect(settings.allowedTargets(privateAccess: true), {
      BidKind.public,
      BidKind.private,
    });
    expect(settings.disable().allowedTargets(privateAccess: true), isEmpty);
    expect(settings.encode(), isNot(contains('010')));
    expect(
      VendorSmsSettings.decode(settings.encode())?.number.masked,
      '010-••••-0001',
    );
    expect(VendorSmsSettings.decode('invalid json'), isNull);
    expect(
      vendorSmsPreviewKey(('same', 'a')),
      isNot(vendorSmsPreviewKey(('same', 'b'))),
    );
    expect(
      vendorSmsPreviewKey(('same', 'a')),
      isNot(vendorSmsPreviewKey(('other', 'a'))),
    );
  });

  testWidgets(
    'vendor saves, cancels and turns off the account-scoped demo settings',
    (tester) async {
      _resize(tester, const Size(1440, 900));
      _clear();
      await _start(tester);
      final toolbar = find.byType(VendorSmsControl);
      final home = tester.getTopLeft(toolbar);
      expect(find.text('미설정'), findsOneWidget);
      expect(home.dx, greaterThan(800));
      await _tap(tester, find.text('민간기업'));
      expect(tester.getTopLeft(toolbar), home);
      await _open(tester, '문자 알림 설정');
      final dialog = find.byType(AlertDialog);
      expect(
        find.descendant(of: dialog, matching: find.text('체험용 · 문자 미연동')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, '공공 신규 공고'),
            )
            .onChanged,
        isNull,
      );
      await _tap(tester, find.text('샘플 번호 확인'));
      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, '민간 신규 공고'),
            )
            .onChanged,
        isNull,
      );
      await _tap(tester, find.widgetWithText(FilterChip, '물류 운영'));
      await _tap(tester, find.widgetWithText(CheckboxListTile, '공공 신규 공고'));
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '설정 저장'))
            .onPressed,
        isNull,
      );
      await _tap(
        tester,
        find.widgetWithText(CheckboxListTile, '선택한 관심 분야의 신규 공고 문자 수신에 동의합니다.'),
      );
      await _tap(tester, find.widgetWithText(FilledButton, '설정 저장'));
      expect(find.text('설정됨'), findsOneWidget);
      final before = readVendorSmsPreview(vendorSmsPreviewKey(_sample));
      expect(before, isNotNull);

      await _open(tester, '설정 변경');
      expect(find.text('010-••••-0001'), findsOneWidget);
      await _tap(tester, find.text('번호 변경'));
      expect(find.text('수신번호를 확인한 뒤 선택할 수 있습니다.'), findsOneWidget);
      await _tap(tester, find.text('취소'));
      expect(readVendorSmsPreview(vendorSmsPreviewKey(_sample)), before);

      final router = GoRouter.of(tester.element(toolbar));
      router.go(WorkMenu.inbox.path);
      await tester.pumpAndSettle();
      router.go(vendorBidsPath);
      await tester.pumpAndSettle();
      expect(find.text('설정됨'), findsOneWidget);
      await _open(tester, '설정 변경');
      await _tap(tester, find.text('문자 끄기'));
      expect(find.text('수신 꺼짐'), findsOneWidget);
      expect(
        VendorSmsSettings.decode(
          readVendorSmsPreview(vendorSmsPreviewKey(_sample)),
        )?.enabled,
        isFalse,
      );
      expect(tester.takeException(), isNull);
      _clear();
    },
  );

  testWidgets(
    'on mobile a private-only SMS selection becomes inactive when the subscription ends',
    (tester) async {
      _resize(tester, const Size(390, 844));
      _clear();
      await _start(tester);
      final toolbar = find.byType(VendorSmsControl);
      final title = find.text('입찰 공고');
      expect(
        tester.getTopLeft(toolbar).dy,
        greaterThan(tester.getBottomLeft(title).dy),
      );
      expect(tester.getRect(toolbar).right, lessThanOrEqualTo(390));

      await _tap(tester, find.text('민간기업'));
      await _tap(tester, find.text('구독회원으로 체험'));
      await _open(tester, '문자 알림 설정');
      await _tap(tester, find.text('샘플 번호 확인'));
      await _tap(tester, find.widgetWithText(FilterChip, '컨택센터'));
      await _tap(tester, find.widgetWithText(CheckboxListTile, '민간 신규 공고'));
      await _tap(
        tester,
        find.widgetWithText(CheckboxListTile, '선택한 관심 분야의 신규 공고 문자 수신에 동의합니다.'),
      );
      await _tap(tester, find.widgetWithText(FilledButton, '설정 저장'));
      expect(find.text('설정됨'), findsOneWidget);
      await _tap(tester, find.text('일반회원으로 보기'));
      expect(find.text('수신 꺼짐'), findsOneWidget);

      await _open(tester, '설정 변경');
      final privateTile = tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, '민간 신규 공고'),
      );
      expect(privateTile.onChanged, isNull);
      expect(privateTile.value, isFalse);
      await _tap(tester, find.text('취소'));
      expect(tester.takeException(), isNull);
      _clear();
    },
  );
}

void _resize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _clear() => writeVendorSmsPreview(vendorSmsPreviewKey(_sample), '');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _start(WidgetTester tester) async {
  await tester.pumpWidget(
    RoleWorkspaceApp(
      repository: () async => throw StateError('offline fixture'),
      entryConfig: () async => const EntryConfig(showSampleEntries: true),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, find.text('로그인 없이 샘플 체험'));
  await _tap(tester, find.text('공급기업 샘플 체험'));
  if (tester.view.physicalSize.width < 820) {
    await _tap(tester, find.byTooltip('업무 메뉴 열기'));
  }
  await _tap(tester, find.byKey(const ValueKey('role-menu-bids')));
}

Future<void> _open(WidgetTester tester, String label) =>
    _tap(tester, find.widgetWithText(OutlinedButton, label));
