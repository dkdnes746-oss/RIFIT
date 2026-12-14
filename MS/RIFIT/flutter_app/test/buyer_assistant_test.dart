import 'package:flutter_test/flutter_test.dart';
import 'package:rifit/company_summary/buyer_assistant.dart';
import 'package:rifit/company_summary/buyer_company_catalog.dart';
import 'package:rifit/company_summary/buyer_comparison.dart';
import 'package:rifit/company_summary/data.dart';
import 'package:rifit/data/demo_repository.dart';
import 'package:rifit/data/models.dart';
import 'package:rifit/ui/workspace_controller.dart';

const _comparison = (
  companies: [logisticsComparisonA, logisticsComparisonB, logisticsComparisonC],
  field: RevenueField.logistics,
);

const _menus = {
  AssistantDestination.rfpRegistration: (
    label: 'RFP등록',
    path: '/register',
    action: 'RFP 등록 열기',
  ),
  AssistantDestination.rfpList: (
    label: 'RFP등록',
    path: '/list',
    action: '내 RFP 목록 열기',
  ),
  AssistantDestination.comparison: (
    label: '업체 비교 → 직접선택',
    path: '/compare',
    action: '직접 선택 열기',
  ),
  AssistantDestination.favorites: (
    label: '업체 비교 → 직접선택',
    path: '/compare',
    action: '찜한 기업 비교 열기',
  ),
};

void main() {
  test(
    'a follow-up about weekend and night picking needs separate shift evidence',
    () {
      final session = BuyerAssistantSession();
      session.send('입고 검수가 중요해요', menus: _menus, current: _comparison);
      expect(session.messages.last.text, contains('샘플 물류 A부터 검토하세요'));
      session.send('이번엔 주말 야간 피킹이 필수예요', menus: _menus, current: _comparison);
      expect(
        session.messages.last.text,
        contains('주말·야간 운영 시간대를 확인할 수 없어 추천을 보류'),
      );
      expect(
        session.messages.last.text,
        contains('샘플 물류 A · 피킹 수행 사례가 있어요. 주말·야간 운영 시간 미확인'),
      );
      expect(session.messages.last.text, isNot(contains('A부터 검토하세요')));
    },
  );

  test(
    'menu directions require available destinations and answer RFP follow-ups',
    () {
      final session = BuyerAssistantSession();
      session.send('RFP가 궁금한데', menus: _menus, current: null);
      expect(session.messages.last.text, contains('새로 등록'));
      session.send('제안요청서 양식을 어디에서 받아?', menus: _menus, current: null);
      expect(session.messages.last.text, contains('리핏 표준 RFP 양식 받기 (.docx)'));
      expect(
        session.messages.last.destination,
        AssistantDestination.rfpRegistration,
      );
      session.send('즐겨찾기한 회사끼리 보고 싶어요', menus: _menus, current: null);
      expect(session.messages.last.text, contains('찜한 기업 불러오기'));
      expect(session.messages.last.destination, AssistantDestination.favorites);
      session.send('제안요청서 양식은 어디서 받아?', menus: {}, current: null);
      expect(session.messages.last.destination, isNull);
      expect(session.messages.last.text, contains('이용할 수 없어요'));
    },
  );

  test('compares the named pair, recognizes follow-up requirements and holds on missing evidence', () {
    final session = BuyerAssistantSession();
    void ask(String query) =>
        session.send(query, menus: _menus, current: _comparison);
    ask('A업체와 B업체 중 어디가 나아요?');
    expect(session.messages.last.text, contains('입고 검수 경험이 꼭 필요한가요'));
    ask('입고검수·피킹·포장 경험이 필수예요');
    expect(session.messages.last.text, contains('샘플 물류 A부터 검토'));
    expect(
      session.messages.last.text,
      contains('샘플 물류 B · 피킹 수행 사례가 있어요. 입고 검수·포장 미확인.'),
    );
    ask('그럼 통관이 필수예요');
    expect(session.messages.last.text, contains('추천을 보류'));
    ask('A와 새한물류 중 입고검수를 해본 곳은?');
    expect(session.messages.last.destination, AssistantDestination.comparison);
    ask('A와 B 중 입고 검수와 배송 경험이 필수예요');
    expect(session.messages.last.text, contains('추천을 보류'));
    ask('삼성의 매출은요?');
    expect(session.messages.last.text, contains('표에 표시된 업체 이름'));
  });

  test('a comparison follow-up cannot reuse replaced companies or the previous field', () {
    final session = BuyerAssistantSession();
    session.send('A와 B 중 어디가 나아?', menus: _menus, current: _comparison);
    session.send(
      '입고검수와 포장이 필수입니다.',
      menus: _menus,
      current: (
        companies: [logisticsComparisonA, logisticsComparisonC],
        field: RevenueField.logistics,
      ),
    );
    expect(session.messages.last.text, isNot(contains('샘플 물류 B')));
    session.send('A와 B 중 피킹 경험이 중요해요', menus: _menus, current: _comparison);
    session.send(
      'A와 B 중 포장 경험은요?',
      menus: _menus,
      current: (
        companies: _comparison.companies,
        field: RevenueField.manufacturing,
      ),
    );
    expect(session.messages.last.text, contains('추천을 보류'));
  });

  test('financial answers distinguish monetary figures and exclude mismatched scopes', () {
    final session = BuyerAssistantSession();
    session.send(
      '선택한 업체의 전사 매출액과 물류 매출액, 매출 비중을 비교해 줘',
      menus: _menus,
      current: _comparison,
    );
    final text = session.messages.last.text;
    expect(text, contains('전사 매출액 · 샘플 물류 C'));
    expect(text, contains('물류 운영 매출액 · 샘플 물류 A'));
    expect(text, contains('전사 매출 중 물류 운영 비중 · 샘플 물류 B'));
    expect(text, contains('샘플 물류 C · 860억 원'));
    expect(text, contains('샘플 물류 A · 445.2억 원'));
    expect(text, contains('샘플 물류 B · 70%'));

    final mismatched = ComparisonCompany(
      company: logisticsComparisonB.company,
      scope: FinancialScope.consolidated,
      fieldScope: FinancialScope.consolidated,
    );
    const old = ComparisonCompany(
      company: BuyerCompanyRecord(
        id: 'comparison-old',
        name: '샘플 물류 C',
        summary: CompanySummaryData(
          years: [CompanyFinancialYear(year: 2024, revenue: 1800)],
        ),
      ),
      scope: comparisonScope,
    );
    session.send(
      '선택한 업체의 전사 매출액을 비교해 줘',
      menus: _menus,
      current: (
        companies: [logisticsComparisonA, mismatched, old],
        field: RevenueField.logistics,
      ),
    );
    expect(session.messages.last.text, contains('추천을 보류'));
    expect(session.messages.last.text, contains('샘플 물류 B · 기준 다름'));
    expect(session.messages.last.text, contains('샘플 물류 C · 미확인 (기준연도 다름)'));
    expect(session.messages.last.text, isNot(contains('1800억 원')));
  });

  test(
    'closing a signed-in workspace scope clears the chat and its open state',
    () async {
      final repository = _SwitchingBuyer();
      final controller = WorkspaceController(repository, prefetchBids: false);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      controller.setBuyerAssistantOpen(true);
      controller.buyerAssistant.send('RFP 양식', menus: _menus, current: null);
      controller.buyerAssistant.draft = '다른 회사에 보이면 안 되는 초안';
      expect(controller.buyerAssistantOpen, isTrue);
      expect(controller.buyerAssistant.messages, hasLength(2));
      await controller.joinWorkspace('next-org');
      expect(controller.organization?.role, CompanyRole.buyer);
      expect(controller.organization?.id, 'next-org');
      expect(controller.buyerAssistantOpen, isFalse);
      expect(controller.buyerAssistant.messages, isEmpty);
      expect(controller.buyerAssistant.draft, isEmpty);
      controller.dispose();
    },
  );
}

class _SwitchingBuyer extends DemoRepository {
  _SwitchingBuyer() : super(role: CompanyRole.buyer);

  String orgId = 'first-org';

  @override
  Future<WorkspaceData> loadWorkspace() async => WorkspaceData(
    organization: Organization(
      id: orgId,
      name: orgId,
      role: CompanyRole.buyer,
      access: 'admin',
      plan: 'free',
      hasPublishedRfp: false,
    ),
  );

  @override
  Future<void> joinWorkspace(String code) async {
    orgId = code;
  }
}
