import { XMLParser } from 'fast-xml-parser';
import { digest } from './contract.mjs';
import { DartSourceError } from './opendart_api.mjs';

const sectorPatterns = {
  logistics: /물류센터|물류\s*운영|입출고|풀필먼트|창고\s*운영/,
  manufacturing: /생산라인|제조\s*(?:공정|운영)|생산\s*도급|생산\s*보조/,
  retail: /매장\s*운영|판매\s*대행|상품\s*진열|유통\s*운영/,
  contactCenter: /컨[택텍]\s*센터|콜\s*센터|고객\s*센터|전화\s*상담/,
  facilities: /시설\s*관리|건물\s*관리|청소\s*용역|경비\s*용역|환경\s*미화/,
  healthcare: /병원\s*운영|원무\s*지원|환자\s*이송|병동\s*지원|의료\s*지원/,
  staffing: /근로자\s*파견|인력\s*파견/,
};
const fieldsFor = (text) => Object.keys(sectorPatterns).filter((field) => sectorPatterns[field].test(text));
const workVerb = /운영|관리|도급|지원|제공|수행|대행|위탁|공급|영위/;
const goodDate = (date) => typeof date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(date) &&
  Number.isFinite(Date.parse(date)) && new Date(date).toISOString().startsWith(date);
const clean = (value, max = 220) => String(value ?? '').replace(/&nbsp;|&amp;|&lt;|&gt;/g,
  (s) => ({ '&nbsp;': ' ', '&amp;': '&', '&lt;': '<', '&gt;': '>' })[s]).replace(/\s+/g, ' ').trim().slice(0, max);
const plain = (value) => clean(value).replace(/\s/g, '');
const safeAmount = (n) => typeof n === 'number' && Number.isSafeInteger(n);
const periodKey = (value) => value ? value.start + '/' + value.end : null;

export function registrationNumber(value, type) {
  if (typeof value !== 'string' || !/^[\d\s-]+$/.test(value)) return null;
  const digits = value.replace(/[\s-]/g, '');
  const length = { business: 10, corporate: 13 }[type];
  return digits.length === length && !/^0+$/.test(digits) ? digits : null;
}

export function disclosureFiling(row, kind, scope = null) {
  const receipt = clean(row?.rcept_no, 40);
  const title = clean(row?.report_nm, 140);
  const filedAt = String(row?.rcept_dt ?? '').replace(/^(\d{4})(\d{2})(\d{2})$/, '$1-$2-$3');
  const year = Number(/\((20\d\d)\s*[.\-/]\s*\d{1,2}(?:[.\-/]\s*\d{1,2})?\s*\)/.exec(title)?.[1]);
  if (!/^\d{14}$/.test(receipt) || !goodDate(filedAt) || !title ||
      /철/.test(row?.rm ?? '') || /^\[(?:정정명령부과|정정제출요구)\]/.test(title)) return null;
  return { receipt, title, filedAt, year: Number.isSafeInteger(year) ? year : null, kind, scope,
    url: 'https://dart.fss.or.kr/dsaf001/main.do?rcpNo=' + receipt, corrected: /정정/.test(title) };
}

const latestFirst = (a, b) => b.filedAt.localeCompare(a.filedAt) || b.receipt.localeCompare(a.receipt);

export function latestAnnualFilings(rows) {
  const annual = rows.map((row) => disclosureFiling(row, 'annual')).filter((row) => row?.year && /사업보고서/.test(row.title));
  return [...new Map(annual.sort(latestFirst).reverse().map((row) => [row.year, row])).values()]
    .sort((a, b) => b.year - a.year).slice(0, 3);
}

const parser = new XMLParser({ preserveOrder: true, ignoreAttributes: false, trimValues: false,
  parseTagValue: false, processEntities: false, allowBooleanAttributes: true });
const tag = (node) => Object.keys(node).find((key) => key !== ':@') ?? '';
const children = (node) => Array.isArray(node[tag(node)]) ? node[tag(node)] : [];
const textOf = (node) => tag(node) === '#text' ? node['#text'] : children(node).map(textOf).join(' ');

function* descendants(nodes, type) {
  for (const node of nodes) {
    if (tag(node).toUpperCase() === type) yield node;
    else yield* descendants(children(node), type);
  }
}

function tableRows(table) {
  const carry = new Map();
  return [...descendants(children(table), 'TR')].slice(0, 450).map((row) => {
    const values = [];
    for (const [column, item] of carry) {
      values[column] = item.value;
      if (--item.rows === 0) carry.delete(column);
    }
    let column = 0;
    for (const cell of children(row).filter((entry) => /^(TD|TH|TU|TE)$/i.test(tag(entry)))) {
      while (values[column] !== undefined) column++;
      const content = clean(textOf(cell), 400);
      const colspan = Math.min(20, Math.max(1, Number(cell[':@']?.['@_COLSPAN']) || 1));
      const rowspan = Math.min(100, Math.max(1, Number(cell[':@']?.['@_ROWSPAN']) || 1));
      for (let i = 0; i < colspan; i++, column++) {
        values[column] = content;
        if (rowspan > 1) carry.set(column, { value: content, rows: rowspan - 1 });
      }
    }
    return values;
  });
}

function disclosureBlocks(contents) {
  const blocks = [];
  function visit(nodes) {
    for (const node of nodes) {
      const name = tag(node).toUpperCase();
      if (name === 'TABLE') blocks.push({ rows: tableRows(node), value: clean(textOf(node), 900) });
      else if (/^(TITLE|SUBTITLE|P|PGBRK|COVER-TITLE)$/.test(name)) {
        const value = clean(textOf(node), 900);
        if (value) blocks.push({ value, title: /TITLE/.test(name) });
        if (name === 'P' && children(node).some((child) => tag(child).toUpperCase() === 'TABLE')) visit(children(node));
      } else visit(children(node));
    }
  }
  for (const xml of contents) {
    if (/<!ENTITY/i.test(xml)) throw new DartSourceError('document-format');
    try {
      const document = xml.replace(/&nbsp;/g, ' ')
        .replace(/<\s*(주석\s*\d[\d.,\s·및~∼-]*)>/g, '($1)');
      visit(parser.parse(document));
    }
    catch { throw new DartSourceError('document-format'); }
  }
  return blocks;
}

function normalizedDate(value) {
  const match = /(20\d\d)\s*(?:년|[.\-/])\s*(\d{1,2})\s*(?:월|[.\-/])\s*(\d{1,2})\s*일?/.exec(value);
  if (!match) return null;
  const date = [match[1], match[2].padStart(2, '0'), match[3].padStart(2, '0')].join('-');
  return goodDate(date) ? date : null;
}

function findPeriod(text, year, filedAt) {
  const date = '20\\d\\d\\s*(?:년|[.\\-/])\\s*\\d{1,2}\\s*(?:월|[.\\-/])\\s*\\d{1,2}\\s*일?';
  const annualCover = new RegExp('사업\\s*연도\\s*[:：]?\\s*(' + date + ')\\s*부터\\s*(' + date + ')\\s*까지');
  const cover = year == null ? null : annualCover.exec(text.slice(0, 2300));
  if (cover) {
    const start = normalizedDate(cover[1]);
    const end = normalizedDate(cover[2]);
    if (start && end && Number(end.slice(0, 4)) === year && start < end && end < filedAt) {
      return { start, end };
    }
  }
  const dates = [...text.matchAll(/20\d\d\s*(?:년|[.\-/])\s*\d{1,2}\s*(?:월|[.\-/])\s*\d{1,2}\s*일?/g)]
    .slice(0, 160).map((match) => normalizedDate(match[0]));
  const candidates = new Map();
  for (let i = 1; i < dates.length; i++) {
    const start = dates[i - 1];
    const end = dates[i];
    if (!start || !end || (year != null && Number(end.slice(0, 4)) !== year) || end >= filedAt) continue;
    const anniversary = new Date(start + 'T00:00:00Z');
    anniversary.setUTCFullYear(anniversary.getUTCFullYear() + 1);
    anniversary.setUTCDate(anniversary.getUTCDate() - 1);
    if (anniversary.toISOString().startsWith(end)) candidates.set(start + end, { start, end });
  }
  const ordered = [...candidates.values()].sort((a, b) => b.end.localeCompare(a.end));
  if (year == null && ordered[0] && ordered[0].end !== ordered[1]?.end) return ordered[0];
  return candidates.size === 1 ? ordered[0] : null;
}

function unitIn(value) {
  const unit = /단위\s*[:：]\s*(백만\s*원|천\s*원|억\s*원|원|USD|달러)(?=[\s,)%]|$)/i.exec(value)?.[1];
  if (!unit) return null;
  return { currency: /USD|달러/i.test(unit) ? 'USD' : 'KRW',
    unit, factor: { 백만원: 1000000, 천원: 1000, 억원: 100000000 }[unit.replace(/\s/g, '')] ?? 1 };
}

export function dartAmount(value, factor = 1) {
  const source = String(value ?? '').trim().replace(/[,\s]/g, '').replace(/^\((\d+(?:\.\d+)?)\)$/, '-$1');
  if (!/^[+-]?\d+(?:\.\d{1,6})?$/.test(source)) return null;
  const amount = Number(source) * factor;
  return Number.isSafeInteger(amount) ? amount : null;
}

function evidence(kind, field, label, excerpt, filing, extra = {}) {
  const id = digest([kind, field, filing.receipt, label, excerpt].join('|')).slice(0, 24);
  return { id, kind, field, label: clean(label, 120), excerpt: clean(excerpt, 210), filing, ...extra };
}

const profitNames = /^(?:영업이익|영업손익|영업이익\(손실\)|영업이익\(영업손실\)|영업손실)$/;
const salesNames = /^(?:매출액|매출|수익\(매출액\)|영업수익|영업수익\(매출액\))$/;
const statementName = /^(?:연결|별도|개별)?(?:포괄)?손익계산서(?=$|제\d+(?:\(당\))?기20\d{2}년)/;
const statementAccount = (value) => plain(value).replace(/^(?:[ⅠⅡⅢⅣⅤⅥⅦⅧⅨⅩ]+|[IVX]+|\d+)[.．]/i, '')
  .replace(/\((?:주석|주:?)[^)]+\)$/i, '');
const isCurrentColumn = (cell, year) => /당기|\(당\)기/.test(plain(cell)) ||
  (year != null && new RegExp('^' + year + '(?:년|년도)?$').test(plain(cell)));

export function analyzeDisclosure(contents, filing) {
  const blocks = disclosureBlocks(contents);
  const reportText = blocks.map((item) => item.value).join(' ');
  const accounting = /K[ -]?IFRS|한국채택\s*국제회계기준/i.test(reportText) ? 'K-IFRS' :
    /일반기업회계기준/.test(reportText) ? 'K-GAAP' : null;
  const period = findPeriod(reportText.slice(0, 9000), filing.year, filing.filedAt);
  const year = filing.year ?? (period ? Number(period.end.slice(0, 4)) : null);
  const source = { ...filing, year: Number.isSafeInteger(year) ? year : null };
  const operations = new Map();
  const purposes = new Map();
  const segments = new Map();
  const customers = new Map();
  const statements = {};
  let section = '';
  let unit = null;
  let scope = filing.scope;
  let revenueContext = [];

  for (const [index, block] of blocks.entries()) {
    const { rows, value } = block;
    if (statementName.test(plain(value))) {
      section = 'statement';
      scope = /연결/.test(value) ? 'CFS' : /별도|개별/.test(value) ? 'OFS' : filing.scope ?? 'OFS';
      unit = unitIn(value);
      continue;
    }
    if (!rows) {
      if (/사업목적\s*현황|정관에 관한 사항/.test(value) && value.length < 100) {
        section = 'purpose';
      } else if (/주요\s*제품\s*및\s*서비스/.test(value) && value.length < 95) {
        section = 'operation';
      } else if (/^(?:[\d.\s-]+)?(?:매출\s*및\s*수주상황|영업\s*부문(?:정보)?|부문별\s*(?:정보|매출))/.test(value) && value.length < 90) {
        section = 'revenue';
        scope = filing.scope;
        unit = null;
        revenueContext = [];
      } else if (/^(?:[IVXⅠⅡⅢⅣⅤ\d]+[.\s-]+)?(?:원재료 및 생산설비|위험관리 및 파생거래|재무에 관한 사항|계열회사 등에 관한 사항|주요계약 및 연구개발활동)/.test(value) && (block.title || value.length < 64)) {
        section = '';
      }
      const nextScope = /연결실체|연결\s*기준|연결재무제표/.test(value) ? 'CFS' :
        /별도\s*기준|별도재무제표/.test(value) ? 'OFS' : null;
      if (nextScope && value.length < 240 && (section === 'revenue' || section === 'statement')) scope = nextScope;
      unit = unitIn(value) ?? unit;
      if (section === 'operation' && workVerb.test(value)) {
        const matches = fieldsFor(value);
        if (matches.length === 1) {
          const [field] = matches;
          if (!operations.has(field)) operations.set(field, evidence('operation', field, '주요 제품 및 서비스', value, source));
        }
      }
      if (section === 'purpose') {
        for (const field of fieldsFor(value)) {
          if (!purposes.has(field)) purposes.set(field, evidence('purpose', field, '정관 사업목적 현황', value, source));
        }
      }
      if (section === 'revenue' && !/^\(단위/.test(value)) revenueContext = [...revenueContext.slice(-2), value];
      continue;
    }

    if (section === 'purpose' || section === 'operation') {
      const target = section === 'purpose' ? purposes : operations;
      for (const row of rows) {
        const cells = row.filter(Boolean);
        const rowText = cells.join(' ');
        const label = cells.find((cell) => fieldsFor(cell).length && cell.length <= 120);
        if (!label || (section === 'operation' && !workVerb.test(rowText))) continue;
        for (const field of fieldsFor(label)) {
          const item = evidence(section, field, label, rowText, source);
          if (section === 'operation' || !target.has(field)) target.set(field, item);
        }
      }
    }
    const tableUnit = unitIn(value);
    if (section === 'statement' && tableUnit && rows.length <= 4 &&
      rows.some(row => row.some(cell => /^\(\s*단위\s*[:：]/.test(cell)))) {
      unit = tableUnit;
    }
    if (tableUnit && /^(?:\[[^\]]+\]\s*)?\(\s*단위\s*[:：][^)]+\)$/.test(value)) {
      unit = tableUnit;
      continue;
    }
    const localUnit = tableUnit ?? unit;
    const horizon = rows.slice(0, 4).map((row) => row.join(' ')).join(' ');
    if (section === 'statement' && scope && period && localUnit) {
      const current = rows.slice(0, 4).find((row) => row.some((cell) => isCurrentColumn(cell, year)));
      const columns = current?.flatMap((cell, i) => isCurrentColumn(cell, year) ? [i] : []) ?? [];
      const amounts = {};
      for (const row of rows) {
        const name = statementAccount(row[0]);
        if (!salesNames.test(name) && !profitNames.test(name)) continue;
        const metric = salesNames.test(name) ? 'sales' : 'profit';
        const values = new Set(columns.map((column) => dartAmount(row[column], localUnit.factor))
          .filter((item) => item != null));
        if (values.size === 1) amounts[metric] = values.values().next().value;
      }
      if (Object.keys(amounts).length) {
        statements[scope] ??= { ...amounts, ...localUnit, period, accounting };
      }
      if (columns.length && Object.keys(amounts).length) section = '';
    }
    if (section === 'revenue') {
      if (/발주처/.test(horizon) && /계약기간/.test(horizon) && /내용/.test(horizon)) {
        const header = rows.find((row) => row.some((cell) => plain(cell) === '발주처'));
        if (!header) continue;
        const client = header.findIndex((cell) => plain(cell) === '발주처');
        const task = header.findIndex((cell) => plain(cell) === '내용');
        const term = header.findIndex((cell) => plain(cell) === '계약기간');
        if (client >= 0 && task >= 0 && term >= 0) for (const row of rows) {
          const name = row[client];
          const work = row[task];
          const contractPeriod = row[term];
          if (!name || name === '발주처' || !work || !normalizedDate(contractPeriod ?? '') ||
              !/계약|도급|위탁|서비스|운영|구축|공급/.test(work)) continue;
          const item = evidence('customer', fieldsFor(work)[0] ?? null, name, work, source, { contractPeriod });
          customers.set(item.id, item);
        }
        continue;
      }
      if (!localUnit || !period || !Number.isSafeInteger(year) ||
          !/매출|사업별/.test(horizon) || !/당기|제\s*\d+\s*기|20\d\d/.test(horizon)) continue;
      const yearColumn = rows.slice(0, 4).flatMap((row) =>
        row.flatMap((cell, index) => cell.includes(String(year)) ? [index] : [])).at(0);
      if (yearColumn == null) continue;
      const totalRow = rows.find((row) => /^(?:합계|총계|전체매출|매출합계|매출액합계)$/.test(plain(row[0])) &&
        (!row.slice(1, yearColumn).some((cell) => /^(?:수출|내수)$/.test(plain(cell)))));
      const tableTotal = dartAmount(totalRow?.[yearColumn], localUnit.factor);
      const note = blocks.slice(index + 1, index + 4).find((next) =>
        !next.rows && !next.title && /^\s*(?:※|\*|주\s*\d|\(주)/.test(next.value));
      const internal = /내부\s*거래|부문\s*간|부문\s*사이/.test([...revenueContext, horizon, note?.value].join(' '));
      for (const row of rows) {
        const rawLabel = clean(row[0], 120);
        const operationLabel = [...operations.values()].find((item) => plain(item.label) === plain(rawLabel));
        const label = operationLabel?.label ?? rawLabel;
        const markers = row.slice(1, yearColumn).map(plain);
        const fields = fieldsFor(label).filter((field) => field !== 'staffing');
        const amount = dartAmount(row[yearColumn], localUnit.factor);
        if (!fields.length || amount == null || amount < 0 || markers.some((cell) => /^(?:수출|내수)$/.test(cell))) continue;
        const item = evidence('segment', fields.length === 1 ? fields[0] : null, label, label, source, {
          amount, reportedValue: clean(row[yearColumn], 34), ...localUnit, year, period, scope, accounting,
          mixed: fields.length !== 1 || /[·/+]|\s및\s|\s외\s/.test(label), tableTotal, internal,
        });
        segments.set(item.id, item);
      }
    }
  }
  return { period, accounting, statements, operations: [...operations.values()], purposes: [...purposes.values()],
    segments: [...segments.values()].slice(0, 24), customers: [...customers.values()].slice(0, 20) };
}

function apiMetric(rows, pattern, idPattern) {
  const matches = rows.filter((row) => /^(IS|CIS)$/.test(row.sj_div) &&
    (idPattern.test(row.account_id ?? '') || pattern.test(plain(row.account_nm))));
  const values = new Map();
  for (const row of matches) {
    const amount = dartAmount(row.thstrm_amount);
    const currency = /^[A-Z]{3}$/.test(row.currency ?? '') ? row.currency : null;
    if (amount != null && currency) values.set(currency + amount, { currency, amount });
  }
  return values.size === 1 ? values.values().next().value : null;
}

export function annualFinance(rows, filing, analysis, scope, corpCode) {
  const verified = rows.filter((row) => row.rcept_no === filing.receipt && row.corp_code === corpCode &&
    String(row.bsns_year) === String(filing.year) && String(row.reprt_code) === '11011' &&
    (row.fs_div == null || row.fs_div === scope));
  const sales = apiMetric(verified, salesNames, /^(?:ifrs-full_Revenue|dart_OperatingRevenue)$/);
  const profit = apiMetric(verified, profitNames, /^(?:dart_OperatingIncomeLoss|ifrs-full_ProfitLossFromOperatingActivities)$/);
  const statement = analysis.statements[scope];
  const period = analysis.period ?? statement?.period ?? null;
  const currency = sales?.currency ?? profit?.currency ?? statement?.currency ?? null;
  const amounts = {};
  const sources = {};
  for (const [field, api] of Object.entries({ sales, profit })) {
    if (period && api?.currency === currency && api) {
      amounts[field] = api.amount;
      sources[field] = { source: '재무 API', unit: currency === 'KRW' ? '원' : currency };
    } else if (period && statement?.currency === currency && safeAmount(statement?.[field])) {
      amounts[field] = statement[field];
      sources[field] = { source: '공시 원문', unit: statement.unit };
    } else {
      amounts[field] = null;
    }
  }
  return { year: filing.year, scope, currency, accounting: statement?.accounting ?? analysis.accounting, period, ...amounts, sources, cashLiquidityRatio: null,
    status: !period && (sales || profit) ? 'unverified' : amounts.sales == null && amounts.profit == null ? 'not_disclosed' : 'reported',
    unit: currency === 'KRW' ? '원' : currency, filing };
}

export function segmentShare(segment, finance) {
  const compatible = segment.sameBasis === true && !segment.mixed && !segment.internal && finance &&
    segment.filing.receipt === finance.filing.receipt && segment.year === finance.year &&
    segment.scope && segment.scope === finance.scope && segment.currency && segment.currency === finance.currency &&
    segment.accounting && segment.accounting === finance.accounting && periodKey(segment.period) &&
    periodKey(segment.period) === periodKey(finance.period) && safeAmount(segment.tableTotal) &&
    safeAmount(segment.amount) && Number.isSafeInteger(finance.sales) && finance.sales > 0 &&
    segment.amount >= 0 && segment.amount <= finance.sales &&
    Math.abs(segment.tableTotal - finance.sales) <= segment.factor;
  return compatible ? segment.amount / finance.sales * 100 : null;
}
