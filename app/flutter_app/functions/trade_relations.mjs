import { FieldPath } from 'firebase-admin/firestore';
import { digest } from './contract.mjs';

const fields = new Set(['logistics', 'manufacturing', 'retail', 'contactCenter', 'facilities', 'healthcare']);
const platforms = new Map([
  ['supplier', null], ['jobkorea', 'jobkorea.co.kr'], ['saramin', 'saramin.co.kr'],
  ['albamon', 'albamon.com'], ['other', null],
]);
const decisions = { approve: 'approved', hold: 'held', reject: 'rejected', hide: 'hidden' };
const checks = ['usageAllowed', 'publisherMatches', 'namedCustomerAndRoles', 'specificWork'];
const pageSize = 25;
const documentId = /^[a-zA-Z0-9_-]{1,110}$/;
const rowId = /^[a-f0-9]{40}$/;
const identifier = /^[a-zA-Z0-9][a-zA-Z0-9_.:-]{0,119}$/;
const customerKeyPattern = /^[a-z][a-z0-9_-]{2,63}$/;
const unidentified = /(?:비공개|미확인|미상|대기업|유명기업|미기재|익명|고객사정보없음|^고객사$|^[a-z]사$|^[○△□가나다]사$)/i;
const privateContact = /[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}|\b(?:0\d{1,2}[- .]\d{3,4}[- .]\d{4}|01[016789]\d{7,8})\b/i;

function shortText(value, maximum, message, need) {
  const result = typeof value === 'string' ? value.trim() : '';
  need((value == null || typeof value === 'string') && result.length <= maximum &&
    !/[\u0000-\u001f\u007f]/.test(result) && !privateContact.test(result), 'invalid-argument', message);
  return result;
}

function validDay(value) {
  return typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) &&
    Number.isFinite(Date.parse(value)) && new Date(value).toISOString().startsWith(value);
}

function allowedLink(value, host) {
  if (!value) return null;
  try {
    const url = new URL(value);
    if (url.protocol !== 'https:' || url.port || url.username || url.password ||
        !/^(?:[a-z0-9-]+\.)+[a-z]{2,}$/i.test(url.hostname) ||
        /\.(?:local|internal|localhost)$/i.test(url.hostname) ||
        [...url.searchParams.keys()].some(key => /token|password|api.?key|email|phone|secret|auth/i.test(key)) ||
        (host && url.hostname !== host && !url.hostname.endsWith('.' + host))) return null;
    url.hash = '';
    for (const key of [...url.searchParams.keys()]) if (/^utm_/i.test(key)) url.searchParams.delete(key);
    url.searchParams.sort();
    return url.href;
  } catch {
    return null;
  }
}

function sourceFromInput(data, today, need) {
  const platform = data?.platform;
  need(platforms.has(platform), 'invalid-argument', '출처 플랫폼을 선택하세요.');
  need(data.checks?.usageAllowed === true, 'failed-precondition',
    '저장 및 표시 권한을 확인한 공고 출처만 등록할 수 있습니다.');
  const postingId = shortText(data.postingId, 120, '공고 식별자만 입력하세요.', need);
  const rawLink = shortText(data.url, 360, '공개가 허용된 HTTPS 원문 링크를 입력하세요.', need);
  const url = allowedLink(rawLink, platforms.get(platform));
  need((!rawLink || url) && (!postingId || identifier.test(postingId)) && (postingId || url),
    'invalid-argument', '출처에 맞는 공개 HTTPS 링크 또는 공고 식별자를 입력하세요.');
  const { postedOn = null, checkedOn } = data;
  need(validDay(checkedOn) && checkedOn <= today &&
    (postedOn == null || (validDay(postedOn) && postedOn <= checkedOn)),
    'invalid-argument', '게시일과 확인일을 확인하세요. 확인일은 게시일 이후부터 오늘까지입니다.');
  const memo = shortText(data.memo, 200, '관리자 메모는 개인정보 없이 한 줄로 작성하세요.', need);
  return {
    id: digest(JSON.stringify([platform, postingId || url])).slice(0, 32),
    platform, postingId: postingId || null, url, postedOn, checkedOn, memo,
    checks: Object.fromEntries(checks.map(key => [key, data.checks?.[key] === true])),
    staffing: data.staffing === true,
  };
}

function reviewFromInput(data, today, need) {
  const customerKey = typeof data.customerKey === 'string' ? data.customerKey.trim().toLowerCase() : '';
  const workKey = typeof data.workKey === 'string' ? data.workKey.trim().toLowerCase() : '';
  need(customerKeyPattern.test(customerKey) && customerKeyPattern.test(workKey) && fields.has(data.field),
    'invalid-argument', '고객사 식별 코드, 업무 식별 코드와 리핏 업무 분야를 확인하세요.');
  const customerName = shortText(data.customerName, 80, '고객사명은 80자 이내로 입력하세요.', need);
  const work = shortText(data.work, 160, '주요 업무는 원문 복제나 개인정보 없이 한 줄로 요약하세요.', need);
  need(Array.isArray(data.sources) && data.sources.length >= 1 && data.sources.length <= 20,
    'invalid-argument', '확인할 출처는 1~20개 등록할 수 있습니다.');
  const sources = data.sources.map(source => sourceFromInput(source, today, need));
  need(new Set(sources.map(s => s.id)).size === sources.length, 'invalid-argument',
    '같은 플랫폼의 동일 공고는 기존 출처를 수정하세요.');
  const contractRef = shortText(data.contractRef, 120, '계약 증빙의 내부 식별자만 입력하세요.', need);
  need(!contractRef || identifier.test(contractRef), 'invalid-argument', '계약 증빙 식별자를 확인하세요.');
  return { customerKey, workKey, customerName, field: data.field, work, sources,
    contractRef: contractRef || null, contractVerified: data.contractVerified === true };
}

function approvedProjection(row, need) {
  need(row.customerName && !unidentified.test(row.customerName.replace(/\s/g, '')) && row.work,
    'failed-precondition', '확인된 고객사 실명과 구체적인 업무가 필요합니다.');
  need(row.sources.every(source => source.memo && checks.every(key => source.checks[key])),
    'failed-precondition', '공고별 이용 권한, 게시기업, 고객사 관계, 주요 업무와 확인 메모를 확인하세요.');
  need(!row.contractVerified || row.contractRef, 'failed-precondition', '별도로 검토한 계약 증빙 식별자가 필요합니다.');
  return {
    customerName: row.customerName,
    field: row.field,
    work: row.work,
    evidence: row.contractVerified ? 'contract' : 'hiring',
    staffing: row.sources.some(source => source.staffing),
    sources: row.sources.map(({ platform, postingId, url, postedOn, checkedOn }) =>
      ({ platform, postingId, url, postedOn, checkedOn })),
  };
}

export function tradeRelationHandlers({ db, platform, company, need, clock = Date.now }) {
  const profiles = db.collection('rifitDartProfiles');
  const profile = key => {
    need(typeof key === 'string' && documentId.test(key), 'invalid-argument', '공시 기업을 선택하세요.');
    return profiles.doc(key);
  };
  const page = async (collection, cursor) => {
    let query = collection.orderBy(FieldPath.documentId());
    if (cursor != null) {
      need(typeof cursor === 'string' && rowId.test(cursor), 'invalid-argument', '목록 위치를 확인하세요.');
      query = query.startAfter(cursor);
    }
    const found = (await query.limit(pageSize + 1).get()).docs;
    const rows = found.slice(0, pageSize).map(doc => ({ ...doc.data(), id: doc.id }));
    return { rows, next: found.length > pageSize ? rows.at(-1).id : null };
  };

  return {
    async administer(req) {
      const uid = await platform.requireAdmin(req);
      const input = req.data ?? {};
      const supplier = profile(input.companyId);
      need((await supplier.get()).get('published') === true,
        'not-found', '공개 승인된 DART 기업을 선택하세요.');
      const drafts = supplier.collection('tradeReviews');
      if (input.action === 'list') {
        const data = await page(drafts, input.cursor);
        await platform.requireAdmin(req);
        return data;
      }
      const save = input.action === 'save';
      need(save || Object.hasOwn(decisions, input.action), 'invalid-argument', '검토 작업을 확인하세요.');
      const now = new Date(clock());
      const today = new Date(now.getTime() + 9 * 3600000).toISOString().slice(0, 10);
      const edited = save ? reviewFromInput(input.record ?? {}, today, need) : null;
      const key = save ? digest(JSON.stringify([edited.customerKey, edited.field, edited.workKey])).slice(0, 40) : input.id;
      need(typeof key === 'string' && rowId.test(key) && (!save || input.id == null || input.id === key),
        'invalid-argument', '기존 행의 고객사·업무 식별 코드와 업무 분야는 유지하세요.');
      const record = drafts.doc(key);
      const publicDoc = supplier.collection('approvedTradeRelations').doc(key);
      const grant = db.collection('rifitPlatformAdmins').doc(uid);
      const reason = !save && input.action !== 'approve'
        ? shortText(input.reason, 200, '검토 사유는 개인정보 없이 한 줄로 작성하세요.', need) : '';
      if (!save && input.action !== 'approve') {
        need(reason, 'invalid-argument', '보류·반려·비공개 사유를 입력하세요.');
      }
      if (input.action === 'approve') need(input.confirmed === true, 'failed-precondition', '공개 미리보기를 확인하세요.');
      const touchedAt = now.toISOString();
      return db.runTransaction(async tx => {
        const [admin, owner, old] = await tx.getAll(grant, supplier, record);
        need(admin.get('active') === true, 'permission-denied', '활성 플랫폼 관리자 권한이 필요합니다.');
        need(owner.get('published') === true, 'not-found', '공개 승인된 DART 기업을 선택하세요.');
        need(save || old.exists, 'not-found', '거래업체 검토 건을 찾을 수 없습니다.');
        need(!save || input.id != null || !old.exists, 'already-exists',
          '같은 고객사와 업무가 등록되어 있습니다. 기존 행에서 출처를 추가하세요.');
        need(input.revision === (old.get('revision') ?? 0), 'aborted',
          '다른 검토가 먼저 저장되었습니다. 목록을 새로고침하세요.');
        const next = (old.get('revision') ?? 0) + 1;
        const state = save ? 'pending' : decisions[input.action];
        if (save) {
          tx.set(record, { ...edited, state, revision: next, updatedAt: touchedAt,
            hasPublished: old.get('hasPublished') === true, reviewReason: '' });
        } else {
          const published = state === 'approved';
          if (published) tx.set(publicDoc, approvedProjection(old.data(), need));
          else tx.delete(publicDoc);
          tx.update(record, { state, revision: next, updatedAt: touchedAt, hasPublished: published, reviewReason: reason });
        }
        tx.create(record.collection('events').doc(String(next)), {
          action: input.action, uid, at: touchedAt,
        });
        return { id: key, state, revision: next };
      });
    },
    async approved(req) {
      const scope = await company(req, 'buyer');
      if (scope.inspection) return { rows: [], next: null };
      const supplier = profile(req.data?.companyId);
      if ((await supplier.get()).get('published') !== true) {
        return { rows: [], next: null };
      }
      return page(supplier.collection('approvedTradeRelations'), req.data?.cursor);
    },
  };
}
