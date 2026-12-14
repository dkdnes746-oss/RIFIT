// Minimal synthetic XML shaped like the cited filing tables. Only the named
// segment, its year/amount and its public receipt are used as factual evidence.
export const receipt = '20260318006285';
export const corporation = '00991001';
export const statement = (receiptNo = receipt, title = '사업보고서 (2025.12)', date = '20260318') => ({
  corp_code: corporation, rcept_no: receiptNo, report_nm: title, rcept_dt: date,
});
export const sampleCompany = {
  corp_code: corporation, corp_name: '효성아이티엑스 주식회사', bizr_no: '1234567891', jurir_no: '1234567890123',
  ceo_nm: '검수용 대표자', est_dt: '19970509', hm_url: 'www.hyosungitx.com',
};
export const hyosungXml = `<DOCUMENT>
  <TABLE><TR><TD ROWSPAN="2">사업연도</TD><TD>2025년 01월 01일</TD><TD>부터</TD></TR>
  <TR><TD>2025년 12월 31일</TD><TD>까지</TD></TR></TABLE>
  <P>한국채택국제회계기준을 적용합니다.</P>
  <TITLE>정관에 관한 사항</TITLE><P>사업목적 현황</P>
  <TABLE><TR><TD>근로자파견</TD></TR></TABLE>
  <TITLE>2. 주요 제품 및 서비스</TITLE>
  <TABLE><TR><TD>사업별</TD><TD>사업내용</TD></TR>
  <TR><TD>컨택센터 서비스</TD><TD>컨설팅, 컨택센터 구축 및 운영, 클라우드 인프라 운영</TD></TR></TABLE>
  <TITLE>4. 매출 및 수주상황</TITLE>
  <P>연결실체의 사업별 매출실적입니다.</P><P>가. 매출실적</P><P>(단위 : 백만원)</P>
  <TABLE><TR><TH>사업별</TH><TH>매출 유형</TH><TH COLSPAN="2">품 목</TH>
  <TH>제29기 (2025년도)</TH><TH>제28기 (2024년도)</TH><TH>제27기 (2023년도)</TH></TR>
  <TR><TD ROWSPAN="3">컨택<BR/>센터<BR/>서비스</TD><TD ROWSPAN="3">용역 매출</TD>
  <TD ROWSPAN="3">컨택 센터 서비스</TD><TD>수 출</TD><TD>487</TD><TD>610</TD><TD>742</TD></TR>
  <TR><TD>내 수</TD><TD>389,586</TD><TD>377,408</TD><TD>377,081</TD></TR>
  <TR><TD>합 계</TD><TD>390,073</TD><TD>378,018</TD><TD>377,823</TD></TR>
  <TR><TD COLSPAN="3">합 계</TD><TD>합 계</TD><TD>519,014</TD><TD>506,354</TD><TD>503,775</TD></TR></TABLE>
  <P>※ 기타서비스는 자회사 매출과 내부거래 제거액을 조정한 금액입니다.</P>
</DOCUMENT>`;

export function apiFinance(receiptNo = receipt, scope = 'CFS') {
  const row = { rcept_no: receiptNo, corp_code: corporation, bsns_year: '2025', reprt_code: '11011',
    sj_div: 'IS', fs_div: scope, currency: 'KRW' };
  return [
    { ...row, account_id: 'ifrs-full_Revenue', account_nm: '매출액', thstrm_amount: scope === 'CFS' ? '519014000000' : '475000000000' },
    { ...row, account_id: 'dart_OperatingIncomeLoss', account_nm: '영업이익', thstrm_amount: scope === 'CFS' ? '18959000000' : '17000000000' },
  ];
}
