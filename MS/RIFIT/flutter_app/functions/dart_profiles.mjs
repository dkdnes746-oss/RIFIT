import { FieldPath } from 'firebase-admin/firestore';
import { randomUUID } from 'node:crypto';
import { digest } from './contract.mjs';
import { DartSourceError } from './opendart_api.mjs';
import { dartCatalogHandlers, identityKey, registrationOnRecord, websiteOperations } from './dart_catalog.mjs';
import {
  analyzeDisclosure, annualFinance, disclosureFiling, latestAnnualFilings, registrationNumber, segmentShare,
} from './dart_disclosures.mjs';

export const dartCollections = {
  links: 'rifitDartLinks', codes: 'rifitDartCorpCodes', profiles: 'rifitDartProfiles',
};
const day = 86400000;
const trim = (value, max) => typeof value === 'string' ? value.trim().slice(0, max) : '';
const corpId = (value) => typeof value === 'string' && /^\d{8}$/.test(value);
const documentId = (value) => typeof value === 'string' && /^[a-zA-Z0-9_-]{1,110}$/.test(value);
const kyDate = (milliseconds) => new Date(milliseconds + 9 * 3600000).toISOString().slice(0, 10).replace(/-/g, '');
const iso = (milliseconds) => new Date(milliseconds).toISOString();
const sourceError = (error) => error instanceof DartSourceError ? error.dartCode : 'internal';
const completeFinancialEvidence = (row) => row?.status === 'reported' && row.sales != null && row.profit != null;

function publicOverview(data) {
  const homepage = trim(data.hm_url, 260);
  let url = null;
  if (homepage) try {
    const candidate = new URL(/^[a-z][a-z0-9+.-]*:/i.test(homepage) ? homepage : 'https://' + homepage);
    if (['https:', 'http:'].includes(candidate.protocol) && !candidate.username && !candidate.password) url = candidate.href;
  } catch { /* A malformed website is left blank. */ }
  return {
    name: trim(data.corp_name, 140), representative: trim(data.ceo_nm, 140),
    established: /^\d{8}$/.test(data.est_dt) ? data.est_dt.replace(/^(\d{4})(\d{2})(\d{2})$/, '$1-$2-$3') : null,
    address: trim(data.adres, 240), homepage: url, industry: trim(data.induty_code, 35),
    url: 'https://dart.fss.or.kr/dsae001/selectPopup.ax?selectKey=' + data.corp_code,
  };
}

async function filingSources(client, code, now) {
  const begin = kyDate(now - 5 * 366 * day);
  const end = kyDate(now);
  const annual = latestAnnualFilings(await client.filings(code, 'A001', begin, end));
  const audit = await Promise.all(['F001', 'F002'].map((type) => client.filings(code, type, begin, end)));
  return [...annual, ...audit.flatMap((rows, index) => {
    const items = rows.map((row) => disclosureFiling(row, 'audit', index === 0 ? 'OFS' : 'CFS')).filter(Boolean)
      .sort((a, b) => b.filedAt.localeCompare(a.filedAt) || b.receipt.localeCompare(a.receipt));
    const kept = new Map();
    for (const item of items) {
      const group = item.year ?? 'unknown-' + (Number(item.filedAt.slice(0, 4)) - 1);
      if (!kept.has(group)) kept.set(group, item);
    }
    return [...kept.values()].slice(0, 3);
  })];
}

async function buildSnapshot(client, code, company, filings) {
  const profile = { overview: publicOverview(company), filings: [], years: [], operations: [], purposes: [], segments: [], customers: [] };
  for (const filing of filings) {
    const anticipatedYear = filing.year ?? Number(filing.filedAt.slice(0, 4)) - 1;
    if (filing.kind === 'audit' && profile.years.some(row =>
      row.scope === filing.scope && row.year === anticipatedYear && completeFinancialEvidence(row))) continue;
    const files = await client.document(filing.receipt);
    const analysis = analyzeDisclosure(files, filing);
    profile.filings.push(filing);
    if (filing.kind === 'annual') {
      const both = await Promise.all(['CFS', 'OFS'].map((scope) => client.financials(code, filing.year, scope)));
      profile.years.push(...both.map((rows, index) => annualFinance(rows, filing, analysis, index === 0 ? 'CFS' : 'OFS', code)));
    } else {
      const found = analysis.statements[filing.scope];
      if (found?.period) {
        const year = Number(found.period.end.slice(0, 4));
        profile.years.push({
          year, scope: filing.scope, currency: found.currency, unit: found.unit,
          period: found.period, accounting: found.accounting, sales: found.sales ?? null, profit: found.profit ?? null,
          sources: Object.fromEntries(['sales', 'profit'].filter((metric) => found[metric] != null)
            .map((metric) => [metric, { source: '감사보고서 원문', unit: found.unit }])),
          cashLiquidityRatio: null, status: found.sales != null && found.profit != null ? 'reported' : 'unverified',
          filing: { ...filing, year },
        });
      } else {
        profile.years.push({ year: anticipatedYear, scope: filing.scope, sales: null, profit: null,
          status: 'unverified', filing: { ...filing, year: anticipatedYear } });
      }
    }
    for (const key of ['operations', 'purposes', 'segments', 'customers']) profile[key].push(...analysis[key]);
  }
  profile.years.sort((a, b) => b.year - a.year || a.scope.localeCompare(b.scope) ||
    Number(completeFinancialEvidence(b)) - Number(completeFinancialEvidence(a)) ||
    Number(b.filing.kind === 'annual') - Number(a.filing.kind === 'annual') ||
    b.filing.receipt.localeCompare(a.filing.receipt));
  const latestYears = new Set([...new Set(profile.years.map(row => row.year))].slice(0, 3));
  const seenYears = new Set();
  profile.years = profile.years.filter((row) => {
    const identifier = row.year + '/' + row.scope;
    if (!latestYears.has(row.year) || seenYears.has(identifier)) return false;
    seenYears.add(identifier);
    return true;
  });
  for (const key of ['operations', 'purposes', 'segments', 'customers']) profile[key] = profile[key].slice(0, 36);
  return profile;
}

function publicSnapshot(snapshot, body, need) {
  function selected(kind) {
    const ids = body[kind] ?? [];
    need(Array.isArray(ids) && ids.length <= 36 && ids.every((id) => /^[a-f0-9]{24}$/.test(id)),
      'invalid-argument', '검토 항목이 올바르지 않습니다.');
    const rows = snapshot[kind].filter(({ id }) => ids.includes(id));
    need(rows.length === new Set(ids).size, 'invalid-argument', '수집한 자료에서만 공개 항목을 선택하세요.');
    return rows;
  }
  const shareIds = body.sameBasisSegments ?? [];
  const segments = selected('segments');
  need(Array.isArray(shareIds) && shareIds.length <= 36 &&
    shareIds.every((id) => segments.some((entry) => entry.id === id)),
  'invalid-argument', '공개할 매출 항목에서만 동일 기준을 확인할 수 있습니다.');
  const years = body.financialRows == null ? snapshot.years : snapshot.years.filter(row =>
    Array.isArray(body.financialRows) && body.financialRows.includes(row.year + ':' + row.scope));
  need(body.financialRows == null || (Array.isArray(body.financialRows) &&
    years.length === new Set(body.financialRows).size), 'invalid-argument', '수집한 결산기간만 선택하세요.');
  const operations = selected('operations');
  const purposes = selected('purposes');
  const customers = selected('customers');
  const sources = new Set([...years, ...operations, ...purposes, ...customers, ...segments]
    .map(row => row.filing.receipt));
  return {
    overview: snapshot.overview, filings: snapshot.filings.filter(filing => sources.has(filing.receipt)), years,
    operations, purposes, customers,
    segments: segments.map((entry) => {
      const finance = years.find((row) => row.scope === entry.scope && row.year === entry.year);
      const share = segmentShare({ ...entry, sameBasis: shareIds.includes(entry.id) }, finance);
      if (shareIds.includes(entry.id)) need(share != null, 'invalid-argument',
        '원문의 결산기간·회계·통화·연결 범위와 전체 매출이 맞는 항목만 비중을 공개할 수 있습니다.');
      return { ...entry, share };
    }),
  };
}

function preview(snapshot) {
  if (!snapshot) return null;
  return { ...snapshot, segments: snapshot.segments.map((row) => ({
    ...row,
    shareEligible: segmentShare(
      { ...row, sameBasis: true },
      snapshot.years.find((entry) => entry.scope === row.scope && entry.year === row.year),
    ) != null,
  })) };
}

export function dartProfileHandlers({ db, platform, company, need, client, clock = Date.now }) {
  const links = db.collection(dartCollections.links);
  const codes = db.collection(dartCollections.codes);
  const profiles = db.collection(dartCollections.profiles);
  const companies = db.collection('rifitOrgs');
  const disabled = () => !client();
  const checkId = (value) => {
    need(documentId(value), 'invalid-argument', '리핏 기업을 선택하세요.');
    return value;
  };
  async function vendor(id) {
    const registered = (await companies.doc(id).get()).data();
    need(registered?.role === 'vendor', 'not-found', '등록된 공급기업을 선택하세요.');
    return registered;
  }
  function requireSource() {
    const source = client();
    need(source, 'failed-precondition', 'OpenDART 연동 미설정');
    return source;
  }
  const catalog = dartCatalogHandlers({ db, links, codes, companies, need, requireSource, clock });

  async function refresh(id, { scheduled = false } = {}) {
    const source = requireSource();
    const start = clock();
    const link = links.doc(id);
    const lock = randomUUID();
    const linked = await db.runTransaction(async (tx) => {
      const row = (await tx.get(link)).data();
      const [owner, entry] = await tx.getAll(companies.doc(id), catalog.ref(id));
      need(row?.active === true && (owner.get('role') === 'vendor' || entry.get('corpCode') === row.corpCode),
        'failed-precondition', '먼저 기업의 DART 법인을 연결하세요.');
      if (row.leaseUntil > start) return null;
      tx.update(link, { lock, leaseUntil: start + 200000, nextCheckAt: start + day });
      return row;
    });
    if (!linked) return { state: 'busy' };
    try {
      const filings = await filingSources(source, linked.corpCode, start);
      const receiptKey = digest(filings.map((entry) => entry.receipt).join('|'));
      if (scheduled && linked.receiptKey === receiptKey) {
        await db.runTransaction(async (tx) => {
          const current = (await tx.get(link)).data();
          if (current?.lock === lock) tx.update(link, {
            leaseUntil: 0, lastCheckedAt: iso(start), issue: null,
            state: current.pendingId ? (filings.length ? 'pending' : 'not_disclosed')
              : current.withdrawn ? 'hidden' : 'published',
          });
        });
        return { state: 'unchanged' };
      }
      const lookup = await source.company(linked.corpCode);
      if (lookup?.corp_code !== linked.corpCode ||
          digest(registrationNumber(lookup[identityKey[linked.identityType]], linked.identityType) ?? '') !== linked.identityDigest) {
        throw new DartSourceError('identity-changed');
      }
      const data = await buildSnapshot(source, linked.corpCode, lookup, filings);
      const revision = digest(JSON.stringify(data)).slice(0, 36);
      return await db.runTransaction(async (tx) => {
        const current = (await tx.get(link)).data();
        const draft = link.collection('drafts').doc(revision);
        const previous = await tx.get(draft);
        need(current?.lock === lock, 'aborted', '수집 요청이 변경되었습니다. 다시 확인하세요.');
        const state = !filings.length ? 'not_disclosed' : 'pending';
        if (!previous.exists) tx.create(draft, { data, createdAt: iso(start), state });
        const reviewed = previous.get('state') === 'published' && current.pendingId !== revision;
        const nextState = reviewed ? (current.withdrawn ? 'hidden' : 'published') : state;
        tx.update(link, { pendingId: reviewed ? null : revision, receiptKey, leaseUntil: 0,
          lastCheckedAt: iso(start), issue: null, state: nextState });
        return { state: nextState, revision };
      });
    } catch (error) {
      await db.runTransaction(async (tx) => {
        if ((await tx.get(link)).get('lock') === lock) tx.update(link, {
          leaseUntil: 0, state: 'failed', issue: sourceError(error), lastCheckedAt: iso(start),
        });
      });
      return { state: 'failed', issue: sourceError(error) };
    }
  }

  return {
    async administer(req) {
      const uid = await platform.requireAdmin(req);
      const body = req.data ?? {};
      if (body.action === 'catalogList') return catalog.list(body.cursor);
      if (body.action === 'catalogRegister') return catalog.register(body, uid);
      const id = checkId(body.companyId);
      const catalogRecord = (await catalog.ref(id).get()).data();
      const registered = catalogRecord ?? await vendor(id);
      const link = links.doc(id);
      switch (body.action) {
        case 'status': {
          const [entry, approval] = await db.getAll(link, profiles.doc(id));
          const row = entry.data();
          const pending = row?.pendingId ? (await link.collection('drafts').doc(row.pendingId).get()).get('data') : null;
          return {
            configured: !disabled(), corpCode: row?.corpCode ?? null, checkedAt: row?.lastCheckedAt ?? null,
            state: row?.state ?? null, issue: row?.issue ?? null, revision: row?.pendingId ?? null,
            pending: preview(pending), approved: approval.exists ? approval.get('data') : null,
            published: approval.get('published') === true, catalog: catalogRecord ?? null,
          };
        }
        case 'link': {
          need(!catalogRecord, 'failed-precondition', '공시 프로필에 연결된 법인은 이 화면에서 바꿀 수 없습니다.');
          const source = requireSource();
          const type = body.identityType;
          const identifier = registrationNumber(body.identifier, type);
          need(body.confirmed === true && corpId(body.corpCode) && identifier,
            'invalid-argument', '확인한 등록번호와 DART 고유번호를 입력하세요.');
          const registeredNumber = registrationOnRecord(registered, type);
          if (registeredNumber != null) need(registrationNumber(registeredNumber, type) === identifier,
            'failed-precondition', '리핏에 등록된 번호와 일치하지 않습니다.');
          let lookup;
          try {
            if (await source.hasCorpCode(body.corpCode)) lookup = await source.company(body.corpCode);
          } catch {
            need(false, 'unavailable', 'OpenDART에서 법인 정보를 조회하지 못했습니다.');
          }
          need(lookup?.corp_code === body.corpCode && registrationNumber(lookup[identityKey[type]], type) === identifier,
            'failed-precondition', 'OpenDART 법인의 등록번호와 일치하지 않습니다.');
          const code = codes.doc(body.corpCode);
          await db.runTransaction(async (tx) => {
            const old = (await tx.get(link)).data();
            const reverse = (await tx.get(code)).data();
            need(!old || old.corpCode === body.corpCode, 'failed-precondition', '이미 다른 DART 법인과 연결되어 있습니다.');
            need(!reverse || reverse.companyId === id, 'already-exists', '이 DART 법인은 다른 리핏 기업에 연결되어 있습니다.');
            if (!old) {
              tx.create(link, {
                corpCode: body.corpCode, identityType: type, identityDigest: digest(identifier),
                confirmedBy: uid, connectedAt: iso(clock()), nextCheckAt: 0, active: true, state: 'linked',
              });
              tx.create(code, { companyId: id });
            }
          });
          return { state: 'linked' };
        }
        case 'retrieve':
          return refresh(id);
        case 'reopen':
        case 'hide': {
          need(catalogRecord, 'invalid-argument', '공시 기반 프로필을 선택하세요.');
          const approval = profiles.doc(id);
          await db.runTransaction(async (tx) => {
            const [record, current] = await tx.getAll(approval, link);
            need(record.exists, 'failed-precondition', '공개를 검토한 자료가 없습니다.');
            if (body.action === 'hide') {
              tx.update(approval, { published: false, withdrawnAt: iso(clock()), withdrawnBy: uid });
              tx.update(link, { withdrawn: true, state: 'hidden' });
            } else if (!current.get('pendingId')) {
              tx.update(link, { pendingId: record.get('revision'), state: 'pending' });
            }
          });
          return { state: body.action === 'hide' ? 'hidden' : 'pending' };
        }
        case 'publish': {
          need(body.confirmed === true && typeof body.revision === 'string' && /^[a-f0-9]{36}$/.test(body.revision),
            'invalid-argument', '검토한 DART 자료를 선택하세요.');
          const revision = link.collection('drafts').doc(body.revision);
          await db.runTransaction(async (tx) => {
            const current = (await tx.get(link)).data();
            const draft = (await tx.get(revision)).data();
            const owner = (await tx.get(companies.doc(id))).data();
            const approved = (await tx.get(profiles.doc(id))).data();
            const entry = (await tx.get(catalog.ref(id))).data();
            need((owner?.role === 'vendor' || (entry && entry.corpCode === current?.corpCode)) &&
              current?.pendingId === body.revision && draft &&
              (['pending', 'not_disclosed'].includes(draft.state) ||
                (entry && draft.state === 'published' && approved?.revision === body.revision)),
            'failed-precondition', '최신 검토 대기 자료를 다시 열어주세요.');
            need(draft.data.filings.length || !approved?.data?.filings?.length,
              'failed-precondition', '새 공시가 확인되지 않아 기존 승인본을 유지합니다.');
            const data = publicSnapshot(draft.data, body, need);
            if (entry) {
              data.operations.push(...websiteOperations(
                body.websiteEvidence ?? [], entry.verifiedHomepage ?? data.overview.homepage, clock(), need));
              data.segmentStatus = data.segments.length ? 'reported'
                : body.segmentsNotDisclosed === true && draft.data.segments.length === 0 ? 'not_disclosed' : 'unverified';
              need(data.years.some(completeFinancialEvidence) || data.operations.length,
                'failed-precondition', '공개할 재무 또는 실제 운영 근거를 먼저 확인하세요.');
            }
            tx.set(profiles.doc(id), {
              published: true, name: trim(entry?.name ?? owner?.name, 140), revision: body.revision,
              approvedAt: iso(clock()), data,
              ...(entry ? { catalogProfile: true, aliases: entry.aliases, sourceCheckedAt: draft.createdAt } : {}),
            });
            tx.update(revision, { state: 'published', reviewedBy: uid, reviewedAt: iso(clock()) });
            tx.update(link, { state: 'published', pendingId: null, withdrawn: false });
          });
          return { state: 'published' };
        }
        default:
          need(false, 'invalid-argument', 'DART 처리 요청을 확인하세요.');
      }
    },
    async approved(req) {
      const scope = await company(req, 'buyer');
      if (scope.inspection) return { profiles: [], next: null };
      let query = profiles.where('published', '==', true).orderBy(FieldPath.documentId()).limit(26);
      if (req.data?.cursor != null) query = query.startAfter(checkId(req.data.cursor));
      const page = await query.get();
      const found = page.docs.slice(0, 25);
      const linkRows = found.length ? await db.getAll(...found.map((row) => links.doc(row.id))) : [];
      const failed = new Set(linkRows.filter((link) => link.get('state') === 'failed').map((link) => link.id));
      return {
        profiles: found.map((row) => ({ ...row.get('data'), companyId: row.id, name: row.get('name'),
          approvedAt: row.get('approvedAt'), lastCheckFailed: failed.has(row.id),
          ...(row.get('catalogProfile') === true ? { catalogProfile: true, aliases: row.get('aliases'),
            sourceCheckedAt: row.get('sourceCheckedAt') } : {}) })),
        next: page.size > 25 ? found.at(-1).id : null,
      };
    },
    async scheduled() {
      if (disabled()) return;
      const pending = await links.where('nextCheckAt', '<=', clock()).orderBy('nextCheckAt').limit(4).get();
      await Promise.allSettled(pending.docs.map((doc) => refresh(doc.id, { scheduled: true })));
    },
  };
}
