import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rifit/data/company_deck.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/ui/vendor_company_deck_view.dart';

void main() {
  testWidgets('free mobile supplier sees the subscription introduction only', (
    tester,
  ) async {
    final api = _Api(paid: false);
    await _open(tester, api, const Size(390, 844));
    expect(find.text(vendorCompanyDeckLabel), findsOneWidget);
    expect(find.text('공급기업 유료 구독 기능'), findsOneWidget);
    expect(find.text('질문에 답하고 시작하기'), findsNothing);
    expect(find.text('자료 선택'), findsNothing);
    expect(api.requests, ['companyDeckStatus']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'first supplier deck from questions can be edited, saved and exported',
    (tester) async {
      final api = _Api();
      final files = <String>[];
      await _open(tester, api, const Size(1440, 900), downloads: files);
      await tester.enterText(
        find.byKey(const ValueKey('company-deck-services')),
        '피킹과 포장',
      );
      await _tap(tester, '직접 초안 만들기');
      expect(api.creationAnswers!['services'], '피킹과 포장');
      expect(find.text('회사 내부 · 비공개'), findsOneWidget);
      await _tap(tester, '2장');
      final body = find.widgetWithText(TextFormField, '본문');
      await tester.ensureVisible(body);
      await tester.enterText(body, '수정한 피킹과 포장');
      await tester.pumpAndSettle();
      final pptx = find.widgetWithText(OutlinedButton, 'PPTX 다운로드');
      await tester.ensureVisible(pptx);
      expect(tester.widget<OutlinedButton>(pptx).onPressed, isNull);
      await _tap(tester, '수정 내용 저장');
      expect(api.savedSlides![1]['body'], '수정한 피킹과 포장');
      await _tap(tester, 'PPTX 다운로드');
      await _tap(tester, 'PDF 다운로드');
      expect(files, ['sample.pptx', 'sample.pdf']);
      expect(api.downloads.map((row) => row['revision']), [2, 2]);
      expect(
        api.requests.where((name) => name == 'createManualCompanyDeck'),
        hasLength(1),
      );
      expect(api.requests, isNot(contains('generateCompanyDeck')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'success and error in uploaded sources can accompany direct answers and AI retries',
    (tester) async {
      final api = _Api(ai: true, failOnce: true);
      await _open(
        tester,
        api,
        const Size(1150, 900),
        pick: () async => [_Source('운영자료.docx'), _Source('스캔.pdf')],
      );
      await _tap(tester, '자료 선택');
      await _tap(tester, '운영자료.docx');
      expect(find.text('자료의 입고 검수'), findsOneWidget);
      expect(find.text('스캔 문서는 직접 입력해 주세요.'), findsOneWidget);
      final services = find.byKey(const ValueKey('company-deck-services'));
      await tester.ensureVisible(services);
      await tester.enterText(services, '직접 입력한 포장\n자료의 입고 검수');
      await _tap(tester, 'AI 초안 만들기');
      expect(api.ids, hasLength(1));
      await _tap(tester, 'AI 초안 만들기');
      expect(api.ids.toSet(), hasLength(1));
      expect(api.ids, hasLength(2));
      expect(api.creationAnswers!['services'], contains('자료의 입고 검수'));
      expect(find.text('AI 구성 초안'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _open(
  WidgetTester tester,
  _Api api,
  Size size, {
  List<String>? downloads,
  Future<List<PlatformFile>> Function()? pick,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: VendorCompanyDeckView(
            store: CompanyDeckStore(api.call),
            pickFiles: pick ?? () async => [],
            downloadFile: (name, _, _) => downloads?.add(name),
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final item = find.text(label);
  final page = find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      )
      .first;
  if (item.evaluate().isEmpty) {
    tester.state<ScrollableState>(page).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(item, 160, scrollable: page);
  }
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

class _Api {
  _Api({this.paid = true, this.ai = false, this.failOnce = false});
  final bool paid;
  final bool ai;
  final bool failOnce;
  final requests = <String>[];
  final ids = <String>[];
  final downloads = <Json>[];
  Json? draft;
  Json? creationAnswers;
  List<Json>? savedSlides;

  Future<Json> call(String name, [Json body = const {}]) async {
    requests.add(name);
    switch (name) {
      case 'companyDeckStatus':
        return {'paid': paid, 'ai': ai, 'companyName': 'QA 공급기업'};
      case 'listCompanyDecks':
        return {
          'documents': [
            if (draft != null) {'id': draft!['id'], 'title': 'QA 소개서'},
          ],
        };
      case 'createManualCompanyDeck':
      case 'generateCompanyDeck':
        ids.add(body['requestId'] as String);
        if (failOnce && ids.length == 1) {
          throw const WorkspaceException('테스트 AI 일시 실패');
        }
        creationAnswers = Map<String, dynamic>.from(body['answers'] as Map);
        draft = {
          'id': ids.last,
          'slides': [
            for (var i = 1; i <= 5; i++)
              {'title': '테스트 제목 $i', 'body': '내용 $i'},
          ],
          'revision': 1,
          'source': ai ? 'ai' : 'manual',
        };
        return draft!;
      case 'saveCompanyDeck':
        savedSlides = (body['slides'] as List).cast<Json>();
        draft = {...draft!, 'slides': savedSlides, 'revision': 2};
        return draft!;
      case 'readCompanyDeckSource':
        return body['name'] == '스캔.pdf'
            ? {'issue': '스캔 문서는 직접 입력해 주세요.'}
            : {'text': '자료의 입고 검수'};
      case 'downloadCompanyDeck':
        downloads.add(body);
        return {'name': 'sample.${body['format']}', 'base64': 'AQ=='};
      default:
        throw StateError('Unexpected request: $name');
    }
  }
}

final class _Source extends PlatformFile {
  _Source(this.name);
  @override
  final String name;
  @override
  Uri get uri => Uri.file(name);
  @override
  Never get xFile => throw UnimplementedError();
  @override
  Future<int> length() async => 1;
  @override
  int lengthSync() => 1;
  @override
  Future<Uint8List> readAsBytes() async => Uint8List.fromList([1]);
  @override
  Stream<Uint8List> readAsByteStream() => Stream.fromFuture(readAsBytes());
}
