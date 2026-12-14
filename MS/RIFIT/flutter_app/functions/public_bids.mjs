import { isDeepStrictEqual } from 'node:util';
import { digest } from './contract.mjs';
import { bidClassificationSettings, classifyBid } from './bid_classification.mjs';
import { bidSourceFiles, confirmedBidBody } from './bid_source_documents.mjs';

export { bidFields, contractTypes, defaultNoticeTerms, noticeTerms } from './bid_classification.mjs';
const sources = {
  nara: {
    endpoint: 'https://apis.data.go.kr/1230000/ad/BidPublicInfoService02/',
    list: 'getBidPblancListInfoServc02', licenses: 'getBidPblancListInfoLicenseLimit02',
    divisions: ['1', '3'], kind: 'public', collection: 'rifitBids', series: 'rifitPublicBidSeries',
  },
  nuri: {
    endpoint: 'https://apis.data.go.kr/1230000/ao/PrvtBidNtceService/',
    list: 'getPrvtBidPblancListInfoServc', licenses: 'getPrvtBidPblancListInfoLicenseLimit',
    divisions: ['1', '2'], kind: 'private', collection: 'rifitPrivateBidNotices', series: 'rifitNuriBidSeries',
  },
};
const short = (value, length) => String(value ?? '').trim().slice(0, length);
const clock = (date) => new Date(date.getTime() + 32400000).toISOString().slice(0, 16).replace(/\D/g, '');
const noticeId = (source, number) => source + '-' + digest(number).slice(0, 30);
const day = 86400000;
const minute = 60000;
const pageSize = 100;
const pageBudget = 360;
const lookupBudget = 36;
const bodyBudget = 36;
const defaults = bidClassificationSettings();

export function koreaDate(value) {
  const match = /^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2})(?::(\d{2}))?$/.exec(short(value, 25));
  if (match) {
    const time = Date.parse(match[1] + 'T' + match[2] + ':' + (match[3] ?? '00') + '+09:00');
    return Number.isFinite(time) ? new Date(time).toISOString() : null;
  }
  const compact = /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?$/.exec(short(value, 25));
  return compact ? koreaDate(`${compact[1]}-${compact[2]}-${compact[3]} ${compact[4]}:${compact[5]}:${compact[6] ?? '00'}`) : null;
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

function identity(row) {
  const number = short(row?.bidNtceNo, 50);
  const ordinal = short(row?.bidNtceOrd, 4);
  return /^[A-Za-z0-9-]+$/.test(number) && /^\d{1,3}$/.test(ordinal)
    ? { number, revision: ordinal.padStart(3, '0') } : null;
}

export function parseNotice(row, settings = defaults, { source = 'nara', licenses = [], body = null } = {}) {
  const id = identity(row);
  if (!id) return null;
  const { number, revision } = id;
  const title = short(row.bidNtceNm ?? row.ntceNm, 240);
  const event = [row.ntceKindNm, row.ntceDivNm, row.bidNtceSttusNm, row.bidNtceClsfc].join(' ');
  const withdrawn = /취소/.test(event);
  const correction = /변경|정정/.test(event);
  const reissueEvent = /재공고/.test(event);
  const reissued = reissueEvent || String(row.reNtceYn ?? '').toUpperCase() === 'Y';
  if (!title && !withdrawn && !correction) return null;
  const submitted = koreaDate(row.bidClseDt);
  const registered = koreaDate(row.rgstDt);
  const publishedAt = koreaDate(row.bidNtceDt ?? row.nticeDt) ?? registered;
  const updatedAt = koreaDate(row.chgDt) ?? (source === 'nuri' ? registered ?? publishedAt : null) ??
    (!withdrawn && !correction ? publishedAt : null);
  const explicitOriginal = short(row.befBidBbancNo ?? row.orgnlBidNtceNo ?? row.originalBidNtceNo, 50);
  const sectorLicense = short(row.indstrytyNm, 120);
  const licenseNames = [...new Set(licenses.flatMap((item) =>
    [item.lcnsLmtNm, item.permsnIndstrytyList].map((value) => short(value, 1200)).filter(Boolean)))];
  const qualification = short(row.bidQlfctNm, 1600);
  const classification = classifyBid({
    title, qualification, body, industryCode: row.indstrytyCd,
    licenses: [sectorLicense, ...licenseNames].filter(Boolean),
    subject: [row.servcDtlList, row.srvceDivNm, row.pubPrcrmntClsfcNm, row.pubPrcrmntMidClsfcNm].join(' ').slice(0, 3500),
  }, Array.isArray(settings) ? bidClassificationSettings({ keywords: settings }) : settings);
  const registration = koreaDate(row.bidQlfctRgstDt);
  const eligibility = [
    ifKnown('참가자격 등록 마감', registration ? short(row.bidQlfctRgstDt, 20) + ' KST' : ''),
    ifKnown('등록 업종', sectorLicense),
    ifKnown('입찰 자격', qualification),
    ...licenseNames.slice(0, 4).map((value) => ifKnown('면허 제한', value)),
    ifKnown('지역 제한', row.prtcptLmtRgnNm ?? row.rgnLmtDivNm),
    ifKnown('입찰 방식', row.bidMethdNm),
    ifKnown('계약체결 방식', row.cntrctCnclsMthdNm ?? row.cntrctMthdNm),
  ].filter(Boolean);
  return {
    number, revision, title, source, kind: sources[source].kind,
    field: classification.fields[0] ?? '확인 필요', fields: classification.fields,
    agency: short(row.dminsttNm || row.ntceInsttNm || row.aptHsmpNm, 140),
    submissionDeadline: submitted, publishedAt, updatedAt,
    startAt: koreaDate(row.bidBeginDt),
    sourceUrl: safeNaraUrl(row.bidNtceDtlUrl) ?? safeNaraUrl(row.bidNtceUrl),
    attachments: source === 'nuri' ? bidSourceFiles(row) : [],
    engagement: classification.staffing ? '근로자파견' : '확인 필요',
    eligibility, withdrawn, correction, reissueEvent, reissued,
    matches: classification.included, excluded: classification.excluded,
    originalNumber: explicitOriginal && explicitOriginal !== number && /^[A-Za-z0-9-]+$/.test(explicitOriginal)
      ? explicitOriginal : null,
  };
}

function ifKnown(label, value) {
  return value ? label + ' · ' + short(value, 100) : null;
}

export class ProcurementFeedError extends Error {
  constructor(message, diagnostic) {
    super(message);
    this.diagnostic = diagnostic;
  }
}

async function fetchFeedPage(url, fetcher, budget, label) {
  for (let attempt = 0; attempt < 3; attempt++) {
    const remaining = budget.cutoff - Date.now();
    if (budget.left <= 0 || remaining <= 0) {
      throw new ProcurementFeedError('Procurement feed exceeded the request limit.', { ...label, limit: true });
    }
    budget.left--;
    let response;
    try {
      response = await fetcher(url, { signal: AbortSignal.timeout(Math.min(15000, remaining)), redirect: 'error' });
    } catch (error) {
      const transport = error?.name === 'TimeoutError' ? 'timeout' : 'network';
      const cause = error?.cause?.code;
      const networkCode = /^(?:ENOTFOUND|EAI_AGAIN|ETIMEDOUT|ECONNREFUSED|ECONNRESET|UND_ERR_[A-Z_]+|ERR_TLS_[A-Z_]+|UNABLE_TO_[A-Z_]+|CERT_HAS_EXPIRED|SELF_SIGNED_CERT_IN_CHAIN)$/.test(cause)
        ? cause : null;
      const transient = transport === 'timeout' || /^(?:EAI_AGAIN|ETIMEDOUT|ECONNRESET|UND_ERR_CONNECT_TIMEOUT)$/.test(networkCode);
      if (!transient || attempt === 2) {
        throw new ProcurementFeedError('Procurement feed request failed.', { ...label, transport, networkCode });
      }
    }
    if (response) {
      const transient = response.status === 429 || response.status >= 500;
      if (!transient || attempt === 2) return response;
      await response.body?.cancel().catch(() => {});
    }
    const retryAfter = Number(response?.headers.get('retry-after'));
    const delay = Math.max(300 * (attempt + 1), Math.min(5000, (retryAfter || 0) * 1000));
    await new Promise((resolve) => setTimeout(resolve, delay));
  }
}

async function requestPages({ endpoint, operation, parameters, serviceKey, fetcher, budget, onRow }) {
  for (let page = 1; budget.left > 0 && Date.now() < budget.cutoff; page++) {
    const url = new URL(operation, endpoint);
    url.search = new URLSearchParams({
      serviceKey, type: 'json', numOfRows: String(pageSize), pageNo: String(page), ...parameters,
    });
    const response = await fetchFeedPage(url, fetcher, budget, { operation, page });
    const status = response.status;
    const payload = await response.json().catch(() => null);
    if (!response.ok) {
      const hint = [payload?.message, payload?.error?.message, payload?.response?.header?.resultMsg].join(' ');
      const rejectedKey = /SERVICE[_ ]KEY[_ ]IS[_ ]NOT[_ ]REGISTERED|SERVICE_KEY_IS_NOT_REGISTERED_ERROR/i.test(hint);
      throw new ProcurementFeedError('Procurement feed request failed.', { operation, page, status, rejectedKey });
    }
    const result = payload?.response;
    const code = String(result?.header?.resultCode ?? '');
    if (code === '03' && page === 1) return;
    if (!['00', '0000'].includes(code) || !result.body) {
      throw new ProcurementFeedError('Procurement feed rejected the query.', {
        operation, page, status, code: /^\d{1,5}$/.test(code) ? code : null,
      });
    }
    const items = result.body.items;
    const raw = items?.item ?? items;
    const rows = Array.isArray(raw) ? raw : raw && typeof raw === 'object' && raw.bidNtceNo ? [raw] : [];
    const count = result.body.totalCount;
    const total = typeof count === 'number' || (typeof count === 'string' && /^\d+$/.test(count)) ? Number(count) : NaN;
    if (!Number.isSafeInteger(total) || total < 0) {
      throw new ProcurementFeedError('Procurement feed returned an invalid count.', { operation, page, status });
    }
    const expected = Math.min(pageSize, Math.max(0, total - (page - 1) * pageSize));
    if (rows.length !== expected) {
      throw new ProcurementFeedError('Procurement feed returned an incomplete page.', {
        operation, page, status, expected, received: rows.length,
      });
    }
    rows.forEach(onRow);
    if (page * pageSize >= total) return;
  }
  throw new ProcurementFeedError('Procurement feed exceeded the request limit.', { operation, limit: true });
}

async function fetchBidSource(source, serviceKey, {
  now = new Date(), lastSuccessAt, settings = defaults, terms, fetcher = fetch, readBody = confirmedBidBody,
} = {}) {
  const { endpoint, list, licenses, divisions } = sources[source];
  const budget = { left: pageBudget, cutoff: Date.now() + 420000 };
  const end = now.getTime();
  const firstSync = !Number.isFinite(Date.parse(lastSuccessAt));
  // Smaller windows avoid expensive offsets and the gateway's calendar-date limit.
  const ranges = firstSync
    ? Array.from({ length: 7 }, (_, index) => [end - (7 - index) * day + minute, end - (6 - index) * day])
    : [[end - 2 * day, end]];
  const windows = ranges.map(([start, finish]) => ({
    inqryBgnDt: clock(new Date(start)), inqryEndDt: clock(new Date(finish)),
  }));
  const classifyWith = terms ? bidClassificationSettings({ keywords: terms }) : settings;
  const updates = new Map();
  const qualifications = new Map();
  const onRow = (row) => {
    const item = parseNotice(row, classifyWith, { source });
    if (!item) return;
    const key = item.number + '|' + item.revision;
    const current = updates.get(key);
    if (!current || newer(item, current.item)) updates.set(key, { row, item });
  };
  for (const window of windows) {
    for (const inqryDiv of divisions) {
      await requestPages({ endpoint, operation: list, parameters: { ...window, inqryDiv },
        serviceKey, fetcher, budget, onRow });
    }
  }
  const collectLicense = (row) => {
    const id = identity(row);
    if (!id) return;
    const key = id.number + '|' + id.revision;
    if (!updates.has(key)) return;
    const known = qualifications.get(key) ?? [];
    if (known.length < 40) known.push(row);
    qualifications.set(key, known);
  };
  const readLicenses = (parameters) => requestPages({
    endpoint, operation: licenses, parameters, serviceKey, fetcher, budget, onRow: collectLicense,
  });
  if (updates.size) {
    for (const window of windows) await readLicenses({ ...window, inqryDiv: '1' });
    // A correction can refer to an older license registration outside the current window.
    const olderLicenses = [...updates].filter(([key, { item, row }]) =>
      !qualifications.has(key) && !item.withdrawn && !item.excluded &&
      (item.correction || item.reissued) && row.indstrytyLmtYn !== 'N')
      .slice(0, lookupBudget);
    for (let i = 0; i < olderLicenses.length; i += 4) {
      await Promise.all(olderLicenses.slice(i, i + 4).map(([, { row, item }]) =>
        readLicenses({ inqryDiv: '2', bidNtceNo: item.number, bidNtceOrd: short(row.bidNtceOrd, 4) })));
    }
  }
  const classified = [...updates].map(([key, { row }]) => ({
    row, licenses: qualifications.get(key) ?? [],
    item: parseNotice(row, classifyWith, { source, licenses: qualifications.get(key) ?? [] }),
  }));
  const bodyQueue = classified.filter(({ item }) => !item.withdrawn && !item.excluded &&
    (item.matches || /용역|업무|지원|운영|인력/.test(item.title)))
    .map((entry) => ({ ...entry, files: bidSourceFiles(entry.row) }))
    .filter(({ files }) => files.some(({ original, name }) => original && /\.(pdf|docx)$/i.test(name)))
    .sort((left, right) => left.item.fields.length - right.item.fields.length ||
      (right.item.updatedAt ?? '').localeCompare(left.item.updatedAt ?? ''))
    .slice(0, bodyBudget);
  const extracted = new Map();
  for (let i = 0; i < bodyQueue.length && Date.now() < budget.cutoff; i += 4) {
    await Promise.all(bodyQueue.slice(i, i + 4).map(async ({ row, files, licenses }) => {
      const body = await readBody(files, fetcher);
      if (body) extracted.set(row, parseNotice(row, classifyWith, { source, licenses, body }));
    }));
  }
  return classified.map(({ row, item }) => extracted.get(row) ?? item).sort((left, right) =>
    left.number.localeCompare(right.number) || left.revision.localeCompare(right.revision));
}

export const fetchPublicBids = (serviceKey, options) => fetchBidSource('nara', serviceKey, options);
export const fetchNuriBids = (serviceKey, options) => fetchBidSource('nuri', serviceKey, options);

function newer(next, previous) {
  const dateOrder = (next.updatedAt ?? '').localeCompare(previous.updatedAt ?? '');
  if (dateOrder !== 0) return dateOrder > 0;
  if (next.withdrawn !== previous.withdrawn) return next.withdrawn;
  return next.correction || !previous.correction;
}

export function mergeNotice(notice, previous, now) {
  const explicitChange = notice.withdrawn && !previous?.withdrawn || notice.correction && !previous?.correction;
  if (previous && (notice.revision < previous.revision ||
    (notice.revision === previous.revision && !newer(notice, previous) &&
      !(explicitChange && !notice.updatedAt)))) return null;
  const earlier = previous && (Object.hasOwn(previous, 'submissionDeadline')
    ? previous.submissionDeadline : previous.deadline);
  const submitted = notice.submissionDeadline ?? earlier ?? null;
  const updatedAt = notice.updatedAt ?? previous?.updatedAt ?? null;
  const withdrawn = notice.withdrawn;
  const deadlineChanged = Boolean(earlier && notice.submissionDeadline && earlier !== submitted);
  const earlierChange = previous?.vendorConfirmedChange ?? previous?.changeNotice;
  const vendorConfirmedChange = withdrawn ? null : deadlineChanged ? '마감일 변경' :
    notice.correction ? '공고 정정' :
      ['공고 정정', '마감일 변경'].includes(earlierChange) ? earlierChange : null;
  const cutoff = withdrawn ? updatedAt ?? (previous?.withdrawn ? previous.deadline : now) :
    previous?.supersededBy ? previous.deadline : null;
  const deadline = [submitted, cutoff].filter(Boolean).sort()[0] ?? '9999-12-31T23:59:59.999Z';
  const preserveEvidence = previous && (withdrawn || !notice.title || notice.title === previous.title &&
    notice.revision === previous.revision && (!notice.updatedAt || notice.updatedAt === previous.updatedAt));
  const previousFields = previous?.fields ?? (previous?.field === '확인 필요' ? [] : [previous?.field].filter(Boolean));
  const fields = [...new Set([...notice.fields, ...(preserveEvidence ? previousFields : [])])];
  return {
    number: notice.number, revision: notice.revision, source: notice.source, kind: notice.kind,
    title: notice.title || previous?.title || '공고명 확인 필요',
    agency: notice.agency || previous?.agency || '확인 필요',
    fields, field: fields[0] ?? '확인 필요',
    engagement: notice.engagement !== '확인 필요' || !preserveEvidence
      ? notice.engagement : previous?.engagement ?? '확인 필요',
    deadline, submissionDeadline: submitted, startAt: notice.startAt ?? previous?.startAt ?? null,
    updatedAt, publishedAt: previous?.publishedAt ?? notice.publishedAt,
    sourceUrl: notice.sourceUrl ?? previous?.sourceUrl ?? null,
    ...(notice.kind === 'private' ? {
      attachments: withdrawn || !notice.title ? previous?.attachments ?? notice.attachments : notice.attachments,
    } : {}),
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

async function recordBidSource(source, db, notices, now = new Date()) {
  const collection = db.collection(sources[source].collection);
  const series = db.collection(sources[source].series);
  const groups = Map.groupBy(notices.filter((notice) => notice.source === source), (notice) => notice.number);
  let queue = [];
  let added = 0;
  async function worker() {
    for (let group = queue.shift(); group; group = queue.shift()) {
      const [number, rows] = group;
      const base = noticeId(source, number);
      for (const notice of rows.sort((first, second) => first.revision.localeCompare(second.revision))) {
        const created = await db.runTransaction(async (tx) => {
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
          if (source === 'nuri' && previous && previous.source !== 'nuri') return false;
          const parent = startsAnother ? (branch?.id ?? (notice.originalNumber ? noticeId(source, notice.originalNumber) : base)) :
            notice.reissued && notice.originalNumber ? noticeId(source, notice.originalNumber) : null;
          const parentRef = parent && parent !== entryId ? collection.doc(parent) : null;
          const original = parentRef ? (await tx.get(parentRef)).data() : null;
          if (!previous && !notice.matches && (!original || notice.excluded)) return false;
          const merged = mergeNotice(notice, previous, now.toISOString());
          if (!merged) return false;
          const retain = previous && previous.included !== false &&
            (notice.withdrawn || notice.correction || !notice.title || notice.title === previous.title);
          const included = notice.matches || (!notice.excluded && Boolean(retain || original && notice.reissued));
          const publication = source === 'nuri' ? {
            visibility: 'refit-public', approvalStatus: 'approved', audience: 'subscribers',
            ...previous,
          } : {};
          const data = {
            ...publication,
            ...merged,
            included,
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
          if (isDeepStrictEqual(previous, data)) return false;
          tx.set(ref, data);
          const revision = ref.collection('changes').doc(notice.revision);
          tx.set(revision, {
            revision: notice.revision, type: data.withdrawn ? '공고 취소' : data.correction ? '공고 정정' :
              data.reissued ? '재공고' : '등록공고', deadline: data.submissionDeadline, updatedAt: data.updatedAt,
          });
          return !previous && included && !data.withdrawn;
        });
        if (created) added++;
      }
    }
  }
  while (groups.size) {
    const ready = [...groups].filter(([, rows]) => rows.every(({ originalNumber }) => !groups.has(originalNumber)));
    queue = ready.length ? ready : [...groups];
    for (const [number] of queue) groups.delete(number);
    await Promise.all(Array.from({ length: Math.min(5, queue.length) }, worker));
  }
  return added;
}

export const recordPublicBids = (db, notices, now) => recordBidSource('nara', db, notices, now);
export const recordNuriBids = (db, notices, now) => recordBidSource('nuri', db, notices, now);

