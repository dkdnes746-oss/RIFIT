import { XMLParser } from 'fast-xml-parser';

export const topicNames = {
  wage: '임금·근로시간', dispatch: '파견·도급', safety: '산업안전',
  relations: '노사관계', employment: '고용지원',
};
const laborLaws = {
  근로기준법: 'wage', 최저임금법: 'wage', 파견근로자보호등에관한법률: 'dispatch',
  산업안전보건법: 'safety', 노동조합및노동관계조정법: 'relations',
};
const lawApi = 'https://www.law.go.kr/DRF/lawSearch.do';
export const ministryTerms = 'https://www.moel.go.kr/site/copyright/copyrightList.do';
export const rssSources = {
  policy: 'https://www.moel.go.kr/rss/policy.do',
  notices: 'https://www.moel.go.kr/rss/lawinfo.do',
};
export const newsSources = ['law', 'policy', 'notices'];
export const dayMs = 86400000;
export const kstDay = (now) => new Date(now + 9 * 3600000).toISOString().slice(0, 10);
export const cleanNewsText = (value, max = 240) => typeof value === 'string'
  ? value.replace(/[\u0000-\u001f\u007f\s]+/g, ' ').trim().slice(0, max) : '';
const list = (value) => value == null ? [] : Array.isArray(value) ? value : [value];
const toCode = (value) => /^\d{1,12}$/.test(String(value ?? '')) ? String(value) : '';

export function newsDate(value) {
  if (typeof value !== 'string' && typeof value !== 'number') return null;
  const day = String(value).trim().replace(/^(\d{4})(\d{2})(\d{2})$/, '$1-$2-$3');
  if (!/^20\d{2}-\d{2}-\d{2}$/.test(day)) return null;
  const parsed = new Date(day);
  return Number.isFinite(parsed.valueOf()) && parsed.toISOString().startsWith(day) ? day : null;
}

export function newsUrl(value) {
  if (typeof value !== 'string' || value.length > 1000) return null;
  try {
    const url = new URL(value);
    if (url.protocol !== 'https:' || url.username || url.password || url.port ||
      !/^(?:[a-z0-9-]+\.)+[a-z]{2,}$/i.test(url.hostname) ||
      /[\u0000-\u001f\u007f]/.test(value)) return null;
    for (const name of [...url.searchParams.keys()]) {
      if (/^(utm_.+|fbclid|gclid|oc|api_?key|access_token|token)$/i.test(name)) url.searchParams.delete(name);
    }
    return url;
  } catch { return null; }
}

export function canonicalNewsUrl(url) {
  const key = new URL(url);
  key.hostname = key.hostname.replace(/^www\./, '');
  key.hash = '';
  key.pathname = key.pathname.replace(/\/+$/, '') || '/';
  key.searchParams.sort();
  return key.href;
}

export function legalStatus(entry, today) {
  if (entry.kind === 'proposal') return '입법예고';
  if (entry.kind !== 'law') return null;
  if (entry.clauseReview || !entry.effectiveOn || !entry.promulgatedOn || entry.promulgatedOn > today) {
    return entry.clauseReview ? '공포 · 조문별 확인 필요' : '확인 필요';
  }
  return entry.effectiveOn > today ? '공포·시행 예정' : '시행 중';
}

const rss = new XMLParser({ ignoreAttributes: true, parseTagValue: false, processEntities: false });
const topicPatterns = {
  wage: /임금|근로시간|근로기준|휴게|연차|유급/,
  dispatch: /파견|도급|아웃소싱|위탁/,
  safety: /산업안전|산재|산업재해|중대재해|안전보건/,
  relations: /노사|노동조합|단체교섭|쟁의|근로자대표/,
  employment: /고용|취업|채용|일자리|지원금|직업훈련/,
};
function titleTags(title) {
  return Object.keys(topicPatterns).filter(key => topicPatterns[key].test(title));
}

function ministryDate(value) {
  if (typeof value !== 'string') return null;
  const local = /^(20\d{2}-\d{2}-\d{2})[ T](?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d+)?$/.exec(value);
  if (local) return newsDate(local[1]); // MOEL's dc:date is civil time in Korea.
  if (!/(?:Z|(?:[+-]\d\d:?\d\d)|GMT|UTC|KST)\s*$/i.test(value)) return newsDate(value);
  const parsed = Date.parse(value.replace(/KST\s*$/i, '+0900'));
  return Number.isFinite(parsed) ? kstDay(parsed) : null;
}

export function parseMinistryRss(xml, source) {
  if (/<!DOCTYPE|<!ENTITY/i.test(xml)) throw new Error('rss-format');
  const channel = rss.parse(xml).rss?.channel;
  if (!channel || typeof channel !== 'object' || !channel.title) throw new Error('rss-format');
  let valid = 0;
  const items = list(channel.item);
  const rows = [];
  for (const item of items) {
    const link = newsUrl(typeof item.link === 'string' ? item.link.replace(/^http:/i, 'https:').replaceAll('&amp;', '&') : '');
    if (!link || !['www.moel.go.kr', 'moel.go.kr'].includes(link.hostname)) continue;
    const postedOn = ministryDate(item.pubDate ?? item['dc:date']);
    const title = cleanNewsText(item.title).replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>');
    if (!title || !postedOn) continue;
    valid++;
    const topics = titleTags(title);
    // Labor-policy items can be reviewed even when the title alone has no category.
    const proposal = source === 'notices' && /입법\s*예고/.test(title);
    rows.push({
      kind: proposal ? 'proposal' : 'policy', tab: proposal ? 'law' : 'policy',
      title, sourceName: '고용노동부', source, postedOn, topics,
      url: link.href, termsUrl: ministryTerms,
      sourceId: String(link.searchParams.get('bbs_seq') ?? link.pathname + link.search).slice(0, 250),
      law: null, important: null,
    });
  }
  if (items.length && !valid) throw new Error('rss-items-format');
  return rows;
}

function clausesFor(row) {
  return list(row.jo ?? row.조문 ?? row.조문정보).flatMap(value =>
    typeof value === 'object' && value != null ? list(value.jo ?? value) : []);
}

function readLawRow(row) {
  const name = cleanNewsText(row.법령명한글, 100);
  const tag = laborLaws[name.replace(/\s/g, '')];
  const version = toCode(row.법령일련번호);
  const lawId = toCode(row.법령ID);
  const number = toCode(row.공포번호);
  const promulgatedOn = newsDate(row.공포일자);
  const effectiveOn = newsDate(row.시행일자);
  if (!tag) return null;
  if (!version || !lawId || !number || !promulgatedOn) throw new Error('law-metadata');
  const url = new URL('https://www.law.go.kr/LSW/lsInfoP.do');
  url.searchParams.set('lsiSeq', version);
  const clauses = clausesFor(row).flatMap(item => {
    const label = cleanNewsText(item.조문번호, 34);
    return label ? [{ label, effectiveOn: newsDate(item.조문시행일 ?? item.조문시행일자),
      changedOn: newsDate(item.조문개정일), reason: cleanNewsText(item.변경사유, 85) }] : [];
  });
  return {
    kind: 'law', tab: 'law', title: name, sourceName: '국가법령정보센터', source: 'law',
    postedOn: promulgatedOn, topics: [tag], sourceId: version,
    url: url.href, termsUrl: null, important: null,
    law: {
      name, lawId, version, number, promulgatedOn, effectiveOn,
      revisionName: cleanNewsText(row.제개정구분명, 70), clauses,
    },
  };
}

export function parseLawPage(raw) {
  // The API wraps rows and its total in a service-specific top-level object.
  const root = Object.values(raw ?? {}).find(value =>
    value && typeof value === 'object' && /^\d+$/.test(String(value.totalCnt ?? '')));
  if (!root || Number(root.totalCnt) < 0) throw new Error('law-response');
  const items = list(root.law);
  if (Number(root.totalCnt) && !items.length) throw new Error('law-pagination');
  return { total: Number(root.totalCnt), count: items.length, rows: items.map(readLawRow).filter(Boolean) };
}

function mergeLawRows(rows) {
  const versions = new Map();
  for (const row of rows) {
    const old = versions.get(row.sourceId);
    if (old && (old.law.promulgatedOn !== row.law.promulgatedOn ||
        old.law.effectiveOn !== row.law.effectiveOn || old.law.lawId !== row.law.lawId)) throw new Error('law-version-conflict');
    if (old) old.law.clauses.push(...row.law.clauses);
    else versions.set(row.sourceId, row);
  }
  return [...versions.values()].map(row => {
    const clauses = [...new Map(row.law.clauses.map(clause => [JSON.stringify(clause), clause])).values()];
    const clauseReview = !clauses.length || clauses.some(item => !item.effectiveOn || item.effectiveOn !== row.law.effectiveOn);
    return { ...row, law: { ...row.law, clauses: clauses.slice(0, 80), clauseReview: clauseReview || clauses.length > 80 } };
  });
}

async function sourceText(fetcher, url, max = 2_000_000) {
  const response = await fetcher(url, { signal: AbortSignal.timeout(12500), redirect: 'error' });
  if (!response.ok || !response.body) throw new Error('source-http');
  const chunks = [];
  let bytes = 0;
  for await (const chunk of response.body) {
    bytes += chunk.length;
    if (bytes > max) throw new Error('source-size');
    chunks.push(Buffer.from(chunk));
  }
  return Buffer.concat(chunks).toString('utf8');
}

export function hrNewsCollectors({ key, disabled, fetcher = fetch }) {
  const collectors = {};
  for (const [id, url] of Object.entries(rssSources)) {
    if (!disabled.has(id)) collectors[id] = async () => parseMinistryRss(await sourceText(fetcher, url), id);
  }
  if (key && !disabled.has('law')) collectors.law = async ({ now, lastSuccessAt }) => {
    const end = now - dayMs;
    const begin = Number.isFinite(lastSuccessAt) ? Math.min(lastSuccessAt - dayMs, now - 2 * dayMs) : now - 7 * dayMs;
    const rows = [];
    let fetched = 0;
    for (let page = 1; page <= 30; page++) {
      const url = new URL(lawApi);
      url.search = new URLSearchParams({ OC: key, target: 'lsJoHstInf', type: 'JSON',
        fromRegDt: kstDay(begin).replaceAll('-', ''), toRegDt: kstDay(end).replaceAll('-', ''), page: String(page) });
      const result = parseLawPage(JSON.parse(await sourceText(fetcher, url)));
      rows.push(...result.rows);
      fetched += result.count;
      if (fetched >= result.total) return mergeLawRows(rows);
    }
    throw new Error('law-page-limit');
  };
  return collectors;
}
