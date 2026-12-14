import { isDeepStrictEqual } from 'node:util';
import { digest } from './contract.mjs';

const endpoint = 'https://apis.data.go.kr/1230000/ad/BidPublicInfoService02/';
export const bidFields = ['물류 운영', '제조 운영', '유통 운영', '컨택센터', '시설관리', '의료 지원'];
export const contractTypes = ['도급', '근로자파견', '확인 필요'];
export const defaultNoticeTerms = ['파견', '업무위탁', '물류센터 운영', '콜센터 운영', '시설관리 용역'];
const normalize = (value) => String(value ?? '').normalize('NFKC').toLowerCase().replace(/\s+/g, '');
const short = (value, length) => String(value ?? '').trim().slice(0, length);
const clock = (date) => new Date(date.getTime() + 32400000).toISOString().slice(0, 16).replace(/\D/g, '');
const noticeId = (number) => 'nara-' + digest(number).slice(0, 30);
const hour = 3600000;

export function koreaDate(value) {
  const match = /^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2})(?::(\d{2}))?$/.exec(short(value, 25));
  if (!match) return null;
  const time = Date.parse(match[1] + 'T' + match[2] + ':' + (match[3] ?? '00') + '+09:00');
  return Number.isFinite(time) ? new Date(time).toISOString() : null;
}

export function safeNaraUrl(value) {
  try {
    const url = new URL(value);
    if (url.protocol === 'https:' && !url.username && !url.password &&
        (url.hostname === 'g2b.go.kr' || url.hostname.endsWith('.g2b.go.kr')) &&
        (url.pathname !== '/' || url.search)) return url.href;
  } catch (_) { /* A missing or invalid source stays unconfirmed. */ }
  return null;
}

export function noticeTerms(config) {
  if (!Array.isArray(config?.keywords)) return defaultNoticeTerms;
  const terms = [...new Set(config.keywords.filter((term) => typeof term === 'string')
    .map((term) => term.trim()).filter((term) => term.length >= 2 && term.length <= 40))].slice(0, 20);
  return terms.length ? terms : defaultNoticeTerms;
}

function relevant(title, terms) {
  const key = normalize(title);
  return !/해외파견연수|공무국외출장|파견교원|장비구매|물품구매|위탁교육|교육생모집/.test(key) &&
    terms.some((term) => key.includes(normalize(term)));
}

function fieldOf(title) {
  const key = normalize(title);
  const patterns = [
    /물류|풀필먼트|피킹/, /제조|생산라인|공정운영/, /유통|매장운영|반품센터/,
    /컨택센터|콜센터|고객상담|고객센터/, /시설관리|시설운영|청사관리|경비|미화/,
    /의료지원|병원운영|환자지원|의무기록/,
  ];
  const matches = bidFields.filter((_, index) => patterns[index].test(key));
  return matches.length === 1 ? matches[0] : '확인 필요';
}

export function parseNotice(row, terms = defaultNoticeTerms) {
  const number = short(row?.bidNtceNo, 50);
  const ordinal = short(row?.bidNtceOrd, 4);
  if (!/^[A-Za-z0-9-]+$/.test(number) || !/^\d{1,3}$/.test(ordinal)) return null;
  const revision = ordinal.padStart(3, '0');
  const title = short(row.bidNtceNm, 240);
  const kind = short(row.ntceKindNm ?? row.bidNtceSttusNm, 40);
  const withdrawn = kind.includes('취소');
  const correction = /변경|정정/.test(kind);
  const reissueEvent = kind.includes('재공고');
  const reissued = reissueEvent || String(row.reNtceYn ?? '').toUpperCase() === 'Y';
  if (!title && !withdrawn) return null;
  const submitted = koreaDate(row.bidClseDt);
  const publishedAt = koreaDate(row.bidNtceDt) ?? koreaDate(row.rgstDt);
  const updatedAt = koreaDate(row.chgDt) ?? (!withdrawn && !correction ? publishedAt : null);
  const explicitOriginal = short(row.orgnlBidNtceNo ?? row.originalBidNtceNo, 50);
  const sectorLicense = short(row.indstrytyNm, 120);
  const registration = koreaDate(row.bidQlfctRgstDt);
  const eligibility = [
    ifKnown('참가자격 등록 마감', registration ? short(row.bidQlfctRgstDt, 20) + ' KST' : ''),
    ifKnown('등록 업종', sectorLicense),
    ifKnown('지역 제한', row.prtcptLmtRgnNm),
    ifKnown('입찰 방식', row.bidMethdNm),
    ifKnown('계약체결 방식', row.cntrctCnclsMthdNm),
  ].filter(Boolean);
  return {
    number, revision, title, kind: 'public', field: fieldOf(title),
    agency: short(row.dminsttNm || row.ntceInsttNm, 140),
    submissionDeadline: submitted, publishedAt, updatedAt,
    startAt: koreaDate(row.bidBeginDt),
    sourceUrl: safeNaraUrl(row.bidNtceDtlUrl) ?? safeNaraUrl(row.bidNtceUrl),
    engagement: /근로자\s*파견\s*사업/.test(sectorLicense) ? '근로자파견' : '확인 필요',
    eligibility, withdrawn, correction, reissueEvent, reissued, matches: relevant(title, terms),
    originalNumber: explicitOriginal && explicitOriginal !== number && /^[A-Za-z0-9-]+$/.test(explicitOriginal)
      ? explicitOriginal : null,
  };
}

function ifKnown(label, value) {
  return value ? label + ' · ' + short(value, 100) : null;
}

async function requestPages({ operation, parameters, serviceKey, fetcher, onRow }) {
  const pageSize = 100;
  for (let page = 1; page <= 60; page++) {
    const url = new URL(operation, endpoint);
    url.search = new URLSearchParams({
      serviceKey, type: 'json', numOfRows: String(pageSize), pageNo: String(page), ...parameters,
    });
    let payload;
    try {
      const response = await fetcher(url, { signal: AbortSignal.timeout(8000), redirect: 'error' });
      if (!response.ok) throw new Error();
      payload = await response.json();
    } catch (_) {
      throw new Error('Public bid feed request failed.');
    }
    const result = payload?.response;
    const code = String(result?.header?.resultCode ?? '');
    if (code === '03') return; // No data.
    if (!['00', '0000'].includes(code) || !result.body) throw new Error('Public bid feed rejected the query.');
    const items = result.body.items;
    const raw = items?.item ?? items;
    const rows = Array.isArray(raw) ? raw : raw && typeof raw === 'object' && raw.bidNtceNo ? [raw] : [];
    const total = Number(result.body.totalCount);
    if (!rows.length && total > (page - 1) * pageSize) throw new Error('Public bid feed returned an incomplete page.');
    rows.forEach(onRow);
    if (Number.isFinite(total) ? page * pageSize >= total : rows.length < pageSize) return;
  }
  throw new Error('Public bid feed exceeded the page limit.');
}

export async function fetchPublicBids(serviceKey, {
  now = new Date(), lastSuccessAt, terms = defaultNoticeTerms, fetcher = fetch,
} = {}) {
  const updates = new Map();
  const onRow = (row) => {
    const item = parseNotice(row, terms);
    if (!item) return;
    const key = item.number + '|' + item.revision;
    const current = updates.get(key);
    if (!current || newer(item, current)) updates.set(key, item);
  };
  const windowStart = Math.max(now.getTime() - (7 * 24 - 1) * hour, Date.parse(lastSuccessAt) - 2 * hour || 0);
  const windowParams = { inqryBgnDt: clock(new Date(windowStart)), inqryEndDt: clock(now) };
  if (!lastSuccessAt || now.getTime() - Date.parse(lastSuccessAt) >= (7 * 24 - 1) * hour) {
    for (const term of terms) {
      await requestPages({ operation: 'getBidPblancListInfoServcPPSSrch',
        parameters: { ...windowParams, inqryDiv: '1', bidNtceNm: term }, serviceKey, fetcher, onRow });
    }
  } else {
    for (const inqryDiv of ['1', '3']) {
      await requestPages({ operation: 'getBidPblancListInfoServc',
        parameters: { ...windowParams, inqryDiv }, serviceKey, fetcher, onRow });
    }
  }
  return [...updates.values()].sort((left, right) =>
    left.number.localeCompare(right.number) || left.revision.localeCompare(right.revision));
}

function newer(next, previous) {
  const dateOrder = (next.updatedAt ?? '').localeCompare(previous.updatedAt ?? '');
  if (dateOrder !== 0) return dateOrder > 0;
  if (next.withdrawn !== previous.withdrawn) return next.withdrawn;
  return next.correction || !previous.correction;
}

export function mergeNotice(notice, previous, now) {
  if (previous && (notice.revision < previous.revision ||
    (notice.revision === previous.revision && !newer(notice, previous) &&
      !(notice.withdrawn && !notice.updatedAt && !previous.withdrawn)))) return null;
  const submitted = notice.submissionDeadline ?? previous?.submissionDeadline ?? previous?.deadline ?? null;
  const updatedAt = notice.updatedAt ?? previous?.updatedAt ?? null;
  const withdrawn = notice.withdrawn;
  const earlier = previous && (Object.hasOwn(previous, 'submissionDeadline')
    ? previous.submissionDeadline : previous.deadline);
  const deadlineChanged = Boolean(earlier && notice.submissionDeadline && earlier !== submitted);
  const earlierChange = previous?.vendorConfirmedChange ?? previous?.changeNotice;
  const vendorConfirmedChange = withdrawn ? null : deadlineChanged ? '마감일 변경' :
    notice.correction ? '공고 정정' :
      ['공고 정정', '마감일 변경'].includes(earlierChange) ? earlierChange : null;
  const cutoff = withdrawn ? updatedAt ?? (previous?.withdrawn ? previous.deadline : now) :
    previous?.supersededBy ? previous.deadline : null;
  const deadline = [submitted, cutoff].filter(Boolean).sort()[0] ?? '0001-01-01T00:00:00.000Z';
  return {
    number: notice.number, revision: notice.revision, kind: 'public',
    title: notice.title || previous?.title || '공고명 확인 필요',
    agency: notice.agency || previous?.agency || '확인 필요',
    field: notice.matches ? notice.field : previous?.field ?? notice.field,
    engagement: notice.engagement !== '확인 필요' ? notice.engagement : previous?.engagement ?? '확인 필요',
    deadline, submissionDeadline: submitted, startAt: notice.startAt ?? previous?.startAt ?? null,
    updatedAt, publishedAt: previous?.publishedAt ?? notice.publishedAt,
    sourceUrl: notice.sourceUrl ?? previous?.sourceUrl ?? null,
    eligibility: notice.eligibility.length ? notice.eligibility : previous?.eligibility ?? [],
    withdrawn, correction: !withdrawn && (notice.correction || Boolean(previous && (
      previous.revision !== notice.revision || previous.submissionDeadline && previous.submissionDeadline !== submitted))),
    reissued: previous?.reissued === true || notice.reissued,
    originalNumber: previous?.originalNumber ?? notice.originalNumber,
    changeNotice: withdrawn ? '공고 취소' : (notice.correction ? '공고 정정' :
      previous?.submissionDeadline && previous.submissionDeadline !== submitted ? '마감일 변경' :
        previous?.changeNotice ?? null),
    vendorConfirmedChange,
    previousSubmissionDeadline: deadlineChanged ? earlier : previous?.previousSubmissionDeadline ?? null,
  };
}

export async function recordPublicBids(db, notices, now = new Date(), keywords = defaultNoticeTerms) {
  const collection = db.collection('rifitBids');
  const series = db.collection('rifitPublicBidSeries');
  const groups = Map.groupBy(notices, (notice) => notice.number);
  const queue = [...groups];
  async function worker() {
    for (let group = queue.shift(); group; group = queue.shift()) {
      const [number, rows] = group;
      const base = noticeId(number);
      for (const notice of rows) {
        await db.runTransaction(async (tx) => {
          const registry = series.doc(base);
          const known = (await tx.get(registry)).data()?.branches ?? [];
          const branch = known.findLast((item) => item.revision <= notice.revision);
          const rebidStart = notice.reissued && !notice.correction && !notice.withdrawn &&
            (notice.reissueEvent || !branch?.reissued) && branch?.revision !== notice.revision;
          const startsAnother = rebidStart && (branch || notice.originalNumber || notice.revision !== '000');
          const entryId = startsAnother ? base + '-r' + notice.revision : branch?.id ?? base;
          const ref = collection.doc(entryId);
          const snapshot = await tx.get(ref);
          const previous = snapshot.data();
          const parent = startsAnother ? (branch?.id ?? (notice.originalNumber ? noticeId(notice.originalNumber) : base)) :
            notice.reissued && notice.originalNumber ? noticeId(notice.originalNumber) : null;
          const parentRef = parent && parent !== entryId ? collection.doc(parent) : null;
          const original = parentRef ? (await tx.get(parentRef)).data() : null;
          if (!previous && !notice.matches && !original) return;
          const merged = mergeNotice(notice, previous, now.toISOString());
          if (!merged) return;
          const data = {
            ...merged,
            included: notice.matches || ((notice.withdrawn || notice.correction) &&
              relevant(previous?.title, keywords)) || Boolean(original && notice.reissued &&
              relevant(notice.title, keywords)),
            originalId: previous?.originalId ?? (original ? parent : null),
            supersededBy: previous?.supersededBy ?? null,
          };
          // A source-confirmed new issuance supersedes the old result when both share the same number.
          if (original && branch?.id === parent && !data.withdrawn && !original.supersededBy) {
            tx.update(parentRef, {
              supersededBy: entryId,
              submissionDeadline: original.submissionDeadline ?? original.deadline,
              deadline: [original.deadline, notice.publishedAt ?? now.toISOString()].sort()[0],
            });
          }
          if (!known.some((item) => item.id === entryId)) {
            const next = [...known, { id: entryId, revision: notice.revision, reissued: data.reissued }];
            next.sort((first, second) => first.revision.localeCompare(second.revision));
            tx.set(registry, { branches: next });
          }
          if (isDeepStrictEqual(previous, data)) return;
          tx.set(ref, data);
          const revision = ref.collection('changes').doc(notice.revision);
          tx.set(revision, {
            revision: notice.revision, type: data.withdrawn ? '공고 취소' : data.correction ? '공고 정정' :
              data.reissued ? '재공고' : '등록공고', deadline: data.submissionDeadline, updatedAt: data.updatedAt,
          });
        });
      }
    }
  }
  await Promise.all(Array.from({ length: Math.min(5, groups.size) }, worker));
}

