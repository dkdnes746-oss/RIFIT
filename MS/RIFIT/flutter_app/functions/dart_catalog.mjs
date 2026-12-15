import { FieldPath } from 'firebase-admin/firestore';
import { digest } from './contract.mjs';
import { registrationNumber } from './dart_disclosures.mjs';

export const catalogCollection = 'rifitDartCatalog';
const identityFields = {
  business: ['businessRegistrationNumber', 'businessNumber', 'bizrNo', 'bizr_no'],
  corporate: ['corporateRegistrationNumber', 'corporateNumber', 'jurirNo', 'jurir_no'],
};
export const identityKey = { business: 'bizr_no', corporate: 'jurir_no' };
const catalogFields = new Set(['logistics', 'manufacturing', 'retail', 'contactCenter', 'facilities', 'healthcare']);
const normalize = (name) => name.normalize('NFKC')
  .replace(/주식회사|유한책임회사|유한회사|\(주\)|\(유\)/g, '')
  .replace(/[^0-9a-z가-힣]/gi, '').toLowerCase();
const text = (value, limit) => typeof value === 'string' ? value.trim().slice(0, limit) : '';
const safeText = (value, limit) => typeof value === 'string' && value.trim() && value.trim().length <= limit &&
  !/[\u0000-\u001f\u007f]/.test(value);

export function registrationOnRecord(company, type) {
  return identityFields[type]?.map(field => company[field]).find(value => value != null);
}

function httpsSource(value) {
  if (!safeText(value, 400)) return null;
  try {
    const link = new URL(value);
    return link.protocol === 'https:' && !link.username && !link.password && !link.port &&
      /^(?:[a-z0-9-]+\.)+[a-z]{2,}$/i.test(link.hostname) ? link : null;
  } catch {
    return null;
  }
}

export function websiteOperations(entries, homepage, now, need) {
  const home = httpsSource(typeof homepage === 'string' ? homepage.replace(/^http:/, 'https:') : homepage);
  const domain = home?.hostname.replace(/^www\./, '');
  need(Array.isArray(entries) && entries.length <= 12, 'invalid-argument', '홈페이지 운영 근거는 최대 12건입니다.');
  return entries.map((entry) => {
    const url = httpsSource(entry?.url);
    need(entry?.confirmed === true && catalogFields.has(entry.field) && safeText(entry.label, 100) &&
      safeText(entry.excerpt, 210) && domain && url &&
      (url.hostname === domain || url.hostname.endsWith('.' + domain)), 'invalid-argument',
      '공식 회사 홈페이지의 실제 운영 업무와 출처를 확인하세요.');
    const label = entry.label.trim();
    const excerpt = entry.excerpt.trim();
    return { id: digest(JSON.stringify([entry.field, label, url.href])).slice(0, 24),
      kind: 'operation', sourceType: 'company-website', field: entry.field, label,
      excerpt, url: url.href, checkedAt: new Date(now).toISOString() };
  }).filter((entry, index, all) => all.findIndex(other => other.id === entry.id) === index);
}

export function dartCatalogHandlers({ db, links, codes, companies, need, requireSource, clock }) {
  const catalog = db.collection(catalogCollection);
  const byIdentifier = async (type, value) => {
    const formatted = type === 'business'
      ? value.replace(/^(\d{3})(\d{2})(\d{5})$/, '$1-$2-$3')
      : value.replace(/^(\d{6})(\d{7})$/, '$1-$2');
    const hits = (await Promise.all(identityFields[type].map(field =>
      companies.where(field, 'in', [value, formatted]).limit(20).get()))).flatMap(page => page.docs);
    return [...new Map(hits.filter(doc => doc.get('role') === 'vendor' &&
      registrationNumber(registrationOnRecord(doc.data(), type), type) === value)
      .map(doc => [doc.id, { id: doc.id, name: text(doc.get('name'), 140), match: 'registration' }])).values()];
  };

  return {
    ref: id => catalog.doc(id),
    async list(cursor) {
      let query = catalog.orderBy(FieldPath.documentId()).limit(26);
      if (cursor != null) {
        need(typeof cursor === 'string' && /^[A-Za-z0-9_-]{1,110}$/.test(cursor),
          'invalid-argument', '공시 프로필 목록 위치를 확인하세요.');
        query = query.startAfter(cursor);
      }
      const docs = (await query.get()).docs;
      const rows = docs.slice(0, 25);
      const states = rows.length ? await db.getAll(...rows.map(doc => links.doc(doc.id))) : [];
      return { rows: rows.map((doc, index) => ({
        id: doc.id, name: doc.get('name'), aliases: doc.get('aliases'),
        corpCode: doc.get('corpCode'), memberLinked: doc.get('memberLinked') === true,
        state: states[index].get('state') ?? 'pending',
      })), next: docs.length > 25 ? rows.at(-1).id : null };
    },
    async register(input, uid) {
      const source = requireSource();
      const type = input.identityType;
      const value = registrationNumber(input.identifier, type);
      const identitySource = httpsSource(input.identitySource);
      const verifiedHomepage = input.verifiedHomepage == null ? null : httpsSource(input.verifiedHomepage);
      need(input.confirmed === true && /^\d{8}$/.test(input.corpCode ?? '') && value && identitySource &&
        safeText(input.name, 140) && Array.isArray(input.aliases) && input.aliases.length <= 10 &&
        input.aliases.every(alias => safeText(alias, 70)) &&
        (input.verifiedHomepage == null || verifiedHomepage) &&
        (input.memberId == null || (typeof input.memberId === 'string' && /^[A-Za-z0-9_-]{1,110}$/.test(input.memberId))),
        'invalid-argument',
        '공식 법인명, 검증한 별칭과 등록번호, DART 고유번호, 대조 출처를 입력하세요.');
      let official;
      try {
        if (await source.hasCorpCode(input.corpCode)) official = await source.company(input.corpCode);
      } catch {
        need(false, 'unavailable', 'OpenDART에서 법인 정보를 조회하지 못했습니다.');
      }
      need(official?.corp_code === input.corpCode &&
        normalize(official.corp_name ?? '') === normalize(input.name) &&
        registrationNumber(official[identityKey[type]], type) === value,
        'failed-precondition', '공식 법인명과 등록번호가 OpenDART 조회 결과와 일치해야 합니다.');

      const corpCode = input.corpCode;
      const code = codes.doc(corpCode);
      const matches = await byIdentifier(type, value);
      const previousLink = (await code.get()).get('companyId');
      if (previousLink && !matches.some(candidate => candidate.id === previousLink)) {
        const prior = await companies.doc(previousLink).get();
        if (prior.get('role') === 'vendor') {
          matches.push({ id: prior.id, name: text(prior.get('name'), 140), match: 'dart-linked' });
        }
      }

      const targetId = previousLink ?? input.memberId ?? 'dart-' + corpCode;
      const target = catalog.doc(targetId);
      return db.runTransaction(async (tx) => {
        const [reverse, record, original, linked] = await tx.getAll(code, target, companies.doc(targetId), links.doc(targetId));
        need((reverse.get('companyId') ?? null) === (previousLink ?? null),
          'aborted', '법인 연결이 변경되었습니다. 후보를 다시 조회하세요.');
        need(!linked.exists || linked.get('corpCode') === corpCode,
          'failed-precondition', '이미 다른 DART 법인과 연결되어 있습니다.');
        if (input.memberId != null) {
          need(input.memberId === targetId && matches.some(row => row.id === targetId) &&
            original.get('role') === 'vendor' &&
            (reverse.get('companyId') === targetId ||
              registrationNumber(registrationOnRecord(original.data(), type), type) === value),
            'failed-precondition', '등록번호가 일치하는 회원 기업을 선택하세요.');
        } else if (!record.exists && (matches.length || original.exists)) {
          return { state: 'member_candidate', candidates: matches };
        }
        need(!record.exists || record.get('corpCode') === corpCode, 'already-exists',
          '다른 공시 프로필이 등록돼 있습니다.');
        const aliases = [...new Set(input.aliases.map(alias => alias.trim()))];
        tx.set(target, { corpCode, name: text(official.corp_name, 140), aliases,
          identitySource: identitySource.href, memberLinked: original.exists,
          verifiedHomepage: verifiedHomepage?.href ?? record.get('verifiedHomepage') ?? null,
          verifiedBy: uid, checkedAt: new Date(clock()).toISOString() });
        if (!linked.exists) {
          tx.create(links.doc(targetId), {
            corpCode, identityType: type, identityDigest: digest(value), confirmedBy: uid,
            connectedAt: new Date(clock()).toISOString(), nextCheckAt: 0, active: true, state: 'pending',
          });
        }
        if (!reverse.exists) tx.create(code, { companyId: targetId });
        return { state: record.exists ? 'existing' : 'pending', id: targetId, candidates: matches };
      });
    },
  };
}
