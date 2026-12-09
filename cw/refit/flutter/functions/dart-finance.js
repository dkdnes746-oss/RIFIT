'use strict';

const annualReport = '11011';
const revenueIds = new Set(['ifrs-full_Revenue', 'ifrs_Revenue', 'dart_Revenue', 'dart_OperatingRevenue']);
const revenueNames = new Set([
  '매출', '매출액', '매출액합계', '영업수익', '영업수익합계',
  '수익(매출액)', '매출액(수익)', '영업수익(매출액)', '매출액(영업수익)',
]);

function fail(status, message) {
  throw Object.assign(new Error(message), {status});
}

function parseWon(raw) {
  if (typeof raw !== 'string') fail(422, '공시에서 당기 원화 매출 금액을 확인할 수 없습니다.');
  const value = raw.trim();
  if (!/^-?(?:\d+|\d{1,3}(?:,\d{3})+)$/.test(value)) {
    fail(422, '공시 매출액의 금액 형식을 확인해 주세요.');
  }
  const amount = Number(value.replaceAll(',', ''));
  if (!Number.isSafeInteger(amount)) fail(422, '공시 매출액을 원 단위 정수로 확인할 수 없습니다.');
  return amount;
}

function revenueLine(row) {
  if (!row || !['IS', 'CIS'].includes(row.sj_div)) return false;
  // XBRL segment/member rows report a component, even with the same account ID.
  if (!['', '-'].includes(String(row.account_detail ?? '').trim())) return false;
  const id = String(row.account_id ?? '').trim();
  if (revenueIds.has(id)) return true;
  const name = String(row.account_nm ?? '').normalize('NFKC').replace(/\s/g, '');
  if (!revenueNames.has(name)) return false;
  // A total label may be used on company-specific non-standard codes. A standardized
  // code for a different item (e.g. goods alone) cannot stand in for total revenue.
  if (/^(?:ifrs(?:-full)?|dart)_/.test(id)) fail(422, '공시의 매출 항목명과 표준 계정이 달라 직접 확인이 필요합니다.');
  return true;
}

/** Returns the current-period annual revenue from an OpenDART standalone filing, in KRW. */
async function lookupAnnualRevenue({corpCode, year} = {}, fetcher = fetch) {
  const yearText = String(year);
  const currentYear = new Date(Date.now() + 9 * 3600000).getUTCFullYear();
  if (typeof corpCode !== 'string' || !/^\d{8}$/.test(corpCode) ||
      !['number', 'string'].includes(typeof year) || !/^\d{4}$/.test(yearText) ||
      Number(year) < 2015 || Number(year) > currentYear) {
    fail(400, 'OpenDART 고유번호 8자리와 2015년 이후 사업연도를 확인해 주세요.');
  }
  const key = process.env.OPENDART_API_KEY;
  if (!key?.trim()) fail(503, 'OpenDART 공시 조회 키 설정이 필요합니다.');
  const endpoint = new URL('https://opendart.fss.or.kr/api/fnlttSinglAcntAll.json');
  endpoint.search = new URLSearchParams({
    crtfc_key:key, corp_code:corpCode, bsns_year:yearText, reprt_code:annualReport, fs_div:'OFS',
  }).toString();

  let response, data;
  try {
    response = await fetcher(endpoint, {method:'GET', redirect:'error',
      signal:AbortSignal.timeout(12000), headers:{Accept:'application/json'}});
    if (response.ok) data = await response.json();
  } catch {
    // Fetch errors can contain the credential-bearing URL. Never forward them.
    fail(503, 'OpenDART 공시 서버에 연결할 수 없습니다. 잠시 후 다시 조회해 주세요.');
  }
  if (response.status === 429 || data?.status === '020') fail(429, 'OpenDART 조회 한도에 도달했습니다. 잠시 후 다시 조회해 주세요.');
  if (!response.ok) fail(503, 'OpenDART 공시 서버가 응답하지 않습니다. 잠시 후 다시 조회해 주세요.');
  if (['013', '014'].includes(data?.status)) fail(404, '해당 기업·사업연도의 별도재무제표가 없습니다.');
  if (['010', '011', '012'].includes(data?.status)) fail(503, '운영 담당자가 OpenDART 조회 권한을 확인해야 합니다.');
  if (data?.status !== '000' || !Array.isArray(data.list)) fail(503, 'OpenDART 공시 응답을 확인할 수 없습니다.');

  const matches = data.list.filter(revenueLine);
  if (!matches.length) fail(404, '별도 손익계산서에서 연간 매출 총액을 확인할 수 없습니다.');
  let totalWon, receipt;
  for (const row of matches) {
    if (row.corp_code !== corpCode || String(row.bsns_year) !== yearText ||
        String(row.reprt_code) !== annualReport || (row.fs_div != null && row.fs_div !== 'OFS') ||
        typeof row.rcept_no !== 'string' || !/^\d{14}$/.test(row.rcept_no)) {
      fail(422, '공시의 기업·사업연도·접수번호가 조회 조건과 일치하지 않습니다.');
    }
    if (row.currency !== 'KRW') fail(422, '원화로 표시된 별도재무제표만 매출 증빙으로 확인할 수 있습니다.');
    const amount = parseWon(row.thstrm_amount);
    const cumulative = String(row.thstrm_add_amount ?? '').trim();
    if (cumulative && cumulative !== '-' && parseWon(cumulative) !== amount) {
      fail(422, '사업보고서의 당기와 누적 매출이 달라 확인이 필요합니다.');
    }
    if (receipt !== undefined && (receipt !== row.rcept_no || totalWon !== amount)) {
      fail(422, '공시에 여러 매출 총액 또는 접수번호가 있어 직접 확인이 필요합니다.');
    }
    totalWon = amount;
    receipt = row.rcept_no;
  }
  return {totalWon, reference:`https://dart.fss.or.kr/dsaf001/main.do?rcpNo=${receipt}`,
    sourceLabel:`금융감독원 OpenDART · ${yearText}년 사업보고서 별도재무제표 · ${corpCode}`};
}

module.exports = {lookupAnnualRevenue};
