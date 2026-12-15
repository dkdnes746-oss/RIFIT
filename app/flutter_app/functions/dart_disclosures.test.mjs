import assert from 'node:assert/strict';
import { test } from 'node:test';
import { strToU8, zipSync } from 'fflate';
import { analyzeDisclosure, annualFinance, disclosureFiling, latestAnnualFilings, registrationNumber, segmentShare } from './dart_disclosures.mjs';
import { openDartClient } from './opendart_api.mjs';
import { apiFinance, corporation, hyosungXml, receipt, statement } from './dart_fixture.mjs';

test('효성ITX table keeps the published contact center segment and distinguishes charter purposes', () => {
  const report = disclosureFiling(statement(), 'annual');
  const data = analyzeDisclosure([hyosungXml], report);
  assert.deepEqual(data.period, { start: '2025-01-01', end: '2025-12-31' });
  assert.equal(data.operations[0].field, 'contactCenter');
  assert.equal(data.purposes[0].field, 'staffing');
  assert.equal(data.operations.some(({ field }) => field === 'staffing'), false);
  assert.equal(data.segments.length, 1);
  assert.equal(data.segments[0].label, '컨택센터 서비스');
  assert.equal(data.segments[0].amount, 390073000000);
  assert.equal(data.segments[0].unit, '백만원');
  assert.equal(data.segments[0].filing.receipt, receipt);
  assert.equal(data.segments[0].internal, true);
  const full = annualFinance(apiFinance(), report, data, 'CFS', corporation);
  assert.equal(segmentShare({ ...data.segments[0], sameBasis: true }, full), null);
  assert.equal(JSON.stringify(data).includes('상담 인력 운영 전용 매출'), false);
});

test('financial scope, fiscal period, currency and source receipt cannot be interchanged', () => {
  const corrected = statement('20260403001000', '[기재정정]사업보고서 (2025.12)', '20260403');
  const [report] = latestAnnualFilings([statement(), corrected, statement('20260317000002', '분기보고서 (2025.12)')]);
  assert.equal(report.receipt, corrected.rcept_no);
  assert.equal(report.corrected, true);
  const data = analyzeDisclosure([hyosungXml], report);
  const rows = apiFinance(report.receipt);
  const connected = annualFinance(rows, report, data, 'CFS', corporation);
  assert.equal(connected.sales, 519014000000);
  assert.equal(annualFinance(rows, report, data, 'OFS', corporation).sales, null);
  assert.equal(annualFinance(apiFinance(), report, data, 'CFS', corporation).sales, null);
  assert.equal(annualFinance(rows, report, { ...data, period: null }, 'CFS', corporation).status, 'unverified');
  assert.equal(annualFinance([{ ...rows[0], thstrm_amount: '0' }], report, data, 'CFS', corporation).sales, 0);
  const compatible = { ...data.segments[0], internal: false, sameBasis: true };
  assert.equal(segmentShare(compatible, connected), 390073 / 519014 * 100);
  for (const incompatible of [
    { scope: 'OFS' }, { currency: 'USD' }, { mixed: true }, { tableTotal: 1 },
    { period: { start: '2024-01-01', end: '2024-12-31' } }, { accounting: null }, { sameBasis: false },
  ]) assert.equal(segmentShare({ ...compatible, ...incompatible }, connected), null);
});

test('reads a unit header in a separate table and uses the segment subtotal', () => {
  const report = disclosureFiling(statement(), 'annual');
  const data = analyzeDisclosure([`<DOCUMENT><P>한국채택국제회계기준</P>
    <P>2025년 01월 01일 부터 2025년 12월 31일 까지</P>
    <TITLE>2. 주요 제품 및 서비스</TITLE>
    <TABLE><TR><TD>컨택센터 서비스</TD><TD>구축 및 운영을 제공</TD></TR></TABLE>
    <TITLE>4. 매출 및 수주상황</TITLE><P>연결실체의 사업별 매출실적입니다.</P>
    <TABLE><TR><TD>(단위 : 백만원)</TD></TR></TABLE>
    <TABLE><TR><TD>사업별</TD><TD>매출유형</TD><TD COLSPAN="2">품목</TD><TD>제29기(2025년도)</TD></TR>
    <TR><TD ROWSPAN="3">컨택센터서비스</TD><TD ROWSPAN="3">용역매출</TD><TD ROWSPAN="3">컨택센터서비스</TD><TD>수 출</TD><TD>487</TD></TR>
    <TR><TD>내 수</TD><TD>389,586</TD></TR><TR><TD>합 계</TD><TD>390,073</TD></TR>
    <TR><TD COLSPAN="3" ROWSPAN="3">합 계</TD><TD>수 출</TD><TD>4,441</TD></TR>
    <TR><TD>내 수</TD><TD>514,573</TD></TR><TR><TD>합 계</TD><TD>519,014</TD></TR></TABLE>
  </DOCUMENT>`], report);
  assert.equal(data.segments.length, 1);
  assert.equal(data.segments[0].label, '컨택센터 서비스');
  assert.equal(data.segments[0].amount, 390073000000);
  assert.equal(data.segments[0].tableTotal, 519014000000);
  assert.equal(data.segments[0].scope, 'CFS');
});

test('audit fallback keeps only evidence found in the statement and treats missing segment data as absent', () => {
  const audit = disclosureFiling(statement(receipt, '감사보고서'), 'audit', 'OFS');
  const data = analyzeDisclosure([`<DOCUMENT><P>한국채택국제회계기준</P>
    <P>2026년 03월 18일</P><P>2025년 01월 01일 부터 2025년 12월 31일 까지</P>
    <TITLE>손익계산서</TITLE><P>(단위 : 원)</P>
    <TABLE><TR><TD>계정</TD><TD>당기</TD></TR><TR><TD>매출액</TD><TD>210000</TD></TR>
    <TR><TD>영업이익</TD><TD>-</TD></TR></TABLE></DOCUMENT>`], audit);
  assert.equal(data.statements.OFS.period.end, '2025-12-31');
  assert.equal(data.statements.OFS.sales, 210000);
  assert.equal(data.statements.OFS.profit, undefined);
  assert.equal(data.statements.CFS, undefined);
  assert.deepEqual(data.segments, []);
});

test('OpenDART list paging, no-data handling and transport failure do not leak keys', async () => {
  const key = 'a'.repeat(40);
  const calls = [];
  const api = openDartClient(key, { fetcher: async (url) => {
    calls.push(url.pathname + ':' + (url.searchParams.get('page_no') ?? ''));
    if (url.pathname.endsWith('corpCode.xml')) {
      return new Response(zipSync({ 'CORPCODE.xml': strToU8(`<result><list><corp_code>${corporation}</corp_code></list></result>`) }));
    }
    if (url.pathname.endsWith('list.json')) {
      const page = url.searchParams.get('page_no');
      assert.equal(url.searchParams.get('last_reprt_at'), 'Y');
      return Response.json({ status: '000', total_page: 2, list: [statement(receipt.replace(/.$/, page))] });
    }
    if (url.pathname.endsWith('document.xml')) return new Response('<result><status>014</status></result>');
    throw new Error(url.href);
  } });
  assert.equal(await api.hasCorpCode(corporation), true);
  assert.equal(await api.hasCorpCode('00888888'), false);
  assert.equal((await api.filings(corporation, 'A001', '20250101', '20261214')).length, 2);
  assert.deepEqual(await api.document(receipt), []);
  await assert.rejects(api.company(corporation), (error) => error.dartCode === 'network' && !String(error).includes(key));
  assert.equal(calls.filter((path) => path.includes('corpCode')).length, 1);
  assert.equal(registrationNumber('123-45-67891', 'business'), '1234567891');
  assert.equal(registrationNumber('123-45-67891', 'corporate'), null);
});

test('audit captions can occupy a table and unescaped footnotes are text', () => {
  const audit = disclosureFiling(statement(receipt, '연결감사보고서 (2025.12)'), 'audit', 'CFS');
  const data = analyzeDisclosure([`<DOCUMENT><P>한국채택국제회계기준</P>
    <TABLE><TR><TE>재무상태표의 항목 &lt;주석2&gt;</TE><TE>1</TE></TR>
    <TR><TE>재무상태표의 다른 항목 &lt;주석3&gt;</TE><TE>2</TE></TR></TABLE>
    <TABLE><TR><TE>연 결 포 괄 손 익 계 산 서</TE></TR>
    <TR><TE>제 27(당)기 2025년 1월 1일부터 2025년 12월 31일까지</TE></TR>
    <TR><TE>(단위 : 백만원)</TE></TR></TABLE>
    <TABLE><TR><TE>과 목</TE><TE>주석</TE><TE>제 27(당) 기</TE><TE>제 26(전) 기</TE></TR>
    <TR><TE>I. 매출액&lt;주석16&gt;</TE><TE>16</TE><TE>1,500</TE><TE>2,700</TE></TR>
    <TR><TE>Ⅴ. 영업이익</TE><TE></TE><TE>(200)</TE><TE>300</TE></TR></TABLE>
    </DOCUMENT>`.replaceAll('&lt;', '<').replaceAll('&gt;', '>')], audit);
  assert.equal(data.statements.CFS?.sales, 1500000000);
  assert.equal(data.statements.CFS?.profit, -200000000);
  assert.equal(data.statements.OFS, undefined);
});
