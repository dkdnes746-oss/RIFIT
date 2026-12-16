import { XMLParser } from 'fast-xml-parser';

export const topicNames = {
  wage: '임금·근로시간', 'minimum-wage': '최저임금',
  dispatch: '파견·도급', 'illegal-dispatch': '불법파견',
  safety: '산업안전', relations: '노사관계', employment: '고용지원', bpo: 'BPO 업계',
};
const laborLaws = {
  근로기준법: 'wage', 최저임금법: 'wage', 파견근로자보호등에관한법률: 'dispatch',
  산업안전보건법: 'safety', 노동조합및노동관계조정법: 'relations',
};
const lawApi = 'https://www.law.go.kr/DRF/lawSearch.do';
const lawDetailApi = 'https://www.law.go.kr/DRF/lawService.do';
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

export function lawClauseStatus(effectiveOn, promulgatedOn, today) {
  if (!effectiveOn) return '조문별 확인 필요';
  return legalStatus({
    kind: 'law', effectiveOn, promulgatedOn,
  }, today);
}

const rss = new XMLParser({ ignoreAttributes: true, parseTagValue: false, processEntities: false });
const topicPatterns = {
  wage: /임금|근로시간|근로기준|휴게|연차|유급/,
  'minimum-wage': /최저\s*임금/,
  dispatch: /파견|도급|아웃소싱|위탁/,
  'illegal-dispatch': /불법\s*파견/,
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
    typeof value === 'object' && value != null ? list(value.jo ?? value.조문정보 ?? value) : []);
}

function articleLabel(value, branch) {
  const label = /^제\s*(\d+)\s*조(?:\s*의\s*(\d+))?/.exec(String(value ?? ''));
  if (label) return `제${Number(label[1])}조${label[2] ? '의' + Number(label[2]) : ''}`;
  const code = toCode(value);
  if (!code || Number(code) === 0) return '';
  const article = Number(code.length === 6 ? code.slice(0, 4) : code);
  const sub = Number(code.length === 6 ? code.slice(4) : toCode(branch));
  return article ? `제${article}조${sub ? '의' + sub : ''}` : '';
}

function readLawRow(row) {
  const name = cleanNewsText(row.법령명한글, 100);
  const tag = laborLaws[name.replace(/\s/g, '')];
  const version = toCode(row.법령일련번호);
  const lawId = toCode(row.법령ID);
  const number = toCode(row.공포번호);
  const promulgatedOn = newsDate(row.공포일자);
  const effectiveOn = newsDate(row.시행일자);
  const revisionName = cleanNewsText(row.제개정구분명, 70).replace(/\s/g, '');
  if (!tag || !['일부개정', '전부개정', '타법개정'].includes(revisionName) ||
      (row.법령구분명 && row.법령구분명 !== '법률')) return null;
  if (!version || !lawId || !number || !promulgatedOn) throw new Error('law-metadata');
  const url = new URL('https://www.law.go.kr/LSW/lsInfoP.do');
  url.searchParams.set('lsiSeq', version);
  const clauses = clausesFor(row).flatMap(item => {
    const label = articleLabel(item.조문번호, item.조문가지번호);
    return label ? [{ label, effectiveOn: newsDate(item.조문시행일 ?? item.조문시행일자),
      changedOn: newsDate(item.조문개정일), reason: cleanNewsText(item.변경사유, 85) }] : [];
  });
  return {
    kind: 'law', tab: 'law', title: name, sourceName: '국가법령정보센터', source: 'law',
    postedOn: promulgatedOn, topics: [tag], sourceId: version,
    url: url.href, termsUrl: null, important: null,
    law: {
      name, lawId, version, number, promulgatedOn, effectiveOn,
      revisionName, clauses,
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
  return [...versions.values()];
}

function explicitDate(rule, promulgatedOn) {
  const absolute = /^(20\d{2})\s*년\s*(\d{1,2})\s*월\s*(\d{1,2})\s*일$/.exec(rule);
  if (absolute) return newsDate(absolute[1] + absolute[2].padStart(2, '0') + absolute[3].padStart(2, '0'));
  if (rule === '공포한 날') return promulgatedOn;
  const relative = /^공포 후 (\d{1,2})\s*(개월|년)이 경과한 날$/.exec(rule);
  if (!relative) return null;
  const day = new Date(promulgatedOn);
  const originalDate = day.getUTCDate();
  day.setUTCMonth(day.getUTCMonth() + Number(relative[1]) * (relative[2] === '년' ? 12 : 1));
  // Month-end exceptions need separate confirmation. The supported clauses start the day after the period elapses.
  if (day.getUTCDate() !== originalDate) return null;
  day.setUTCDate(originalDate + 1);
  return day.toISOString().slice(0, 10);
}

function supplementaryDates(value, promulgatedOn) {
  const text = cleanNewsText(list(value).filter(part => typeof part === 'string').join(' '), 16000);
  const start = /제\s*1\s*조\s*\(\s*시행일\s*\)\s*/.exec(text);
  const section = (start ? text.slice(start.index + start[0].length) : text)
    .split(/\s제\s*\d+\s*조\s*\(/, 1)[0];
  const parts = section.split('.').map(part => part.trim()).filter(Boolean);
  const main = /^(?:이 법|이 법률)은 (.+)부터 시행한다$/.exec(parts[0] ?? '');
  let fallback = main ? explicitDate(main[1], promulgatedOn) : null;
  const overrides = new Map();
  for (const part of parts.slice(1)) {
    const exception = /^(?:다만,\s*)?(.+?)의 개정규정은 (.+)부터 시행한다$/.exec(part);
    const labels = exception?.[1].match(/제\s*\d+\s*조(?:\s*의\s*\d+)?/g) ?? [];
    if (!labels.length) {
      fallback = null;
      continue;
    }
    const complete = !exception[1].replace(/제\s*\d+\s*조(?:\s*의\s*\d+)?|[\sㆍ·,및과와]/g, '');
    const day = complete ? explicitDate(exception[2], promulgatedOn) : null;
    for (const label of labels.map(value => articleLabel(value))) {
      overrides.set(label, overrides.has(label) ? null : day);
    }
  }
  return label => overrides.has(label) ? overrides.get(label) : fallback;
}

function officialClauseUrl(law, label, date) {
  if (!date) return null;
  const compact = value => value.replaceAll('-', '');
  const revision = `(${compact(date)},${law.number},${compact(law.promulgatedOn)})`;
  return new URL(`/법령/${encodeURIComponent(law.name)}/${revision}/${encodeURIComponent(label)}`, lawApi).href;
}

function confirmLawVersion(row, raw) {
  const law = row.law;
  const body = raw?.법령;
  const info = body?.기본정보;
  const sameCode = (left, right) => toCode(left) && Number(left) === Number(right);
  if (!sameCode(info?.법령ID, law.lawId) || !sameCode(info?.공포번호, law.number) ||
      newsDate(info?.공포일자) !== law.promulgatedOn || info.공포법령여부 === 'N') throw new Error('law-detail-mismatch');
  const supplementary = list(body.부칙?.부칙단위).filter(item =>
    sameCode(item.부칙공포번호, law.number) && newsDate(item.부칙공포일자) === law.promulgatedOn);
  const byAddendum = supplementary.length === 1
    ? supplementaryDates(supplementary[0].부칙내용, law.promulgatedOn) : () => null;
  const apiDates = new Map(list(body.조문?.조문단위).filter(item => item.조문여부 !== '전문').map(item =>
    [articleLabel(item.조문번호, item.조문가지번호), newsDate(item.조문시행일자)]));
  return row.law.clauses.map(clause => {
    const official = byAddendum(clause.label);
    const apiDate = apiDates.get(clause.label);
    const reported = [clause.effectiveOn, apiDate].filter(Boolean);
    const effectiveOn = official && official >= law.promulgatedOn &&
      reported.length && reported.every(date => date === official) ? official : null;
    return { ...clause, effectiveOn, url: officialClauseUrl(law, clause.label, effectiveOn) };
  });
}

async function confirmedAmendments(fetcher, versions, key) {
  const grouped = new Map();
  for (const row of mergeLawRows(versions)) {
    const law = row.law;
    const identity = `${Number(law.lawId)}:${Number(law.number)}:${law.promulgatedOn}`;
    if (!law.clauses.length) continue;
    const url = new URL(lawDetailApi);
    url.search = new URLSearchParams({ OC: key, target: 'law', type: 'JSON', MST: law.version });
    const clauses = confirmLawVersion(row, JSON.parse(await sourceText(fetcher, url, 8_000_000)));
    const group = grouped.get(identity) ?? { ...row, sourceId: identity, law: { ...law, clauses: [], versions: [] } };
    group.law.versions.push(law.version);
    group.law.clauses.push(...clauses);
    grouped.set(identity, group);
  }
  return [...grouped.values()].map(row => {
    const clauses = new Map();
    for (const clause of row.law.clauses) {
      const previous = clauses.get(clause.label);
      clauses.set(clause.label, previous && previous.effectiveOn !== clause.effectiveOn
        ? { ...clause, effectiveOn: null, url: null } : clause);
    }
    const values = [...clauses.values()].sort((a, b) => a.label.localeCompare(b.label, 'ko', { numeric: true }));
    return { ...row, law: { ...row.law, clauses: values.slice(0, 80),
      clauseReview: values.length > 80 || values.some(clause => !clause.effectiveOn) } };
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
  if (key && !disabled.has('law')) collectors.law = async ({ now, lastSuccessAt, range }) => {
    const end = now - dayMs;
    const begin = Number.isFinite(lastSuccessAt) ? Math.min(lastSuccessAt - dayMs, now - 2 * dayMs) : now - 7 * dayMs;
    const from = range ? newsDate(range.from) : kstDay(begin);
    const to = range ? newsDate(range.to) : kstDay(end);
    if (!from || !to || from > to || to > kstDay(end)) throw new Error('law-date-range');
    const rows = [];
    let fetched = 0;
    for (let page = 1; page <= 30; page++) {
      const url = new URL(lawApi);
      url.search = new URLSearchParams({ OC: key, target: 'lsJoHstInf', type: 'JSON',
        fromRegDt: from.replaceAll('-', ''), toRegDt: to.replaceAll('-', ''), page: String(page) });
      const result = parseLawPage(JSON.parse(await sourceText(fetcher, url)));
      rows.push(...result.rows.filter(row => row.law.promulgatedOn <= kstDay(now)));
      fetched += result.count;
      if (fetched >= result.total) return confirmedAmendments(fetcher, rows, key);
    }
    throw new Error('law-page-limit');
  };
  return collectors;
}
