'use strict';

const personalDomains = new Set([
  'gmail.com', 'googlemail.com', 'naver.com', 'daum.net', 'hanmail.net',
  'kakao.com', 'nate.com', 'outlook.com', 'hotmail.com', 'live.com',
  'yahoo.com', 'icloud.com', 'me.com', 'proton.me', 'protonmail.com',
]);

function fail(status, message, code) {
  throw Object.assign(new Error(message), {status, code});
}

function corporateIdentity(claims) {
  const email = String(claims.email || '').trim().toLowerCase();
  const parts = email.split('@');
  const domain = parts[1];
  if (!claims.uid || !claims.email_verified || claims.firebase?.sign_in_provider !== 'password') {
    fail(403, '회사 이메일 인증 링크로 다시 로그인해 주세요.');
  }
  if (parts.length !== 2 || !parts[0] || !domain || domain.length > 253 ||
      !/^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,63}$/.test(domain) ||
      personalDomains.has(domain)) {
    fail(403, '개인 이메일 대신 회사 도메인 이메일로 로그인해 주세요.');
  }
  return {uid: claims.uid, email, domain, platformAdmin: claims.rifitAdmin === true};
}

const consentVersion = '2026-12';
function hasConsents(value) {
  return value?.version === consentVersion && ['terms', 'privacy', 'evidence'].every(key => value[key] === true);
}

async function membership(db, actor) {
  const record = await db.collection('memberships').doc(actor.uid).get();
  if (!record.exists) return null;
  const member = record.data();
  if (member.status === 'withdrawn') fail(403, '탈퇴한 회원입니다. 다시 로그인해 주세요.');
  if (member.domain !== actor.domain || member.email !== actor.email || member.status !== 'approved') return null;
  const org = await db.collection('organizations').doc(member.orgId).get();
  if (!org.exists || org.get('domain') !== actor.domain || org.get('status') !== 'approved') return null;
  return {orgId: org.id, org: org.data(), admin: member.admin === true};
}

async function status(db, actor) {
  const active = await membership(db, actor);
  if (active) return {state:'approved', name:active.org.name, platformAdmin:actor.platformAdmin};
  const [request, mapping] = await Promise.all([
    db.collection('membershipRequests').doc(actor.uid).get(),
    db.collection('companyDomains').doc(actor.domain).get(),
  ]);
  const own = request.exists && request.get('email') === actor.email ? request.data() : null;
  // A prior approval cannot reactivate a revoked membership or a suspended company.
  const pendingConsent = own?.status === 'pending' && !hasConsents(own.consents);
  const state = pendingConsent ? 'consent' : own?.status === 'approved' ? 'inactive' : own?.status || 'new';
  return {state, domain: actor.domain, email: actor.email,
    registered: mapping.exists, name: mapping.get('name') || own?.name || '',
    role: mapping.get('role') || own?.role || 'buyer', platformAdmin: actor.platformAdmin};
}

async function apply(db, actor, input) {
  if (!hasConsents(input.consents)) fail(400, '현재 약관과 개인정보·증빙 처리 안내를 확인하고 모두 동의해 주세요.');
  await db.runTransaction(async tx => {
    const request = db.collection('membershipRequests').doc(actor.uid);
    const member = db.collection('memberships').doc(actor.uid);
    const mapping = db.collection('companyDomains').doc(actor.domain);
    const [prior, active, company] = await Promise.all([tx.get(request), tx.get(member), tx.get(mapping)]);
    if (active.exists) fail(409, '기존 소속이 있습니다. 회사 관리자에게 문의해 주세요.');
    const consents = {version:consentVersion, terms:true, privacy:true, evidence:true, acceptedAtMs:Date.now()};
    if (prior.exists && prior.get('status') === 'pending' && prior.get('email') === actor.email) {
      if (!hasConsents(prior.get('consents'))) tx.update(request, {consents});
      return;
    }
    const name = company.exists ? company.get('name') : String(input.name || '').trim();
    const role = company.exists ? company.get('role') : input.role;
    if (!name || name.length > 100 || !['buyer', 'operator'].includes(role)) {
      fail(400, '회사명과 기업 유형을 확인해 주세요.');
    }
    tx.set(request, {email:actor.email, domain:actor.domain, name, role, consents, status:'pending',
      pendingDomain:actor.domain, platformQueue:!company.exists, createdAt:new Date()});
  });
  return status(db, actor);
}

async function queue(db, actor, scope, cursor) {
  const manager = await membership(db, actor);
  let query = db.collection('membershipRequests');
  if (scope === 'company' && manager?.admin) {
    query = query.where('pendingDomain', '==', actor.domain);
  } else if (scope === 'platform' && actor.platformAdmin) {
    query = query.where('platformQueue', '==', true);
  } else {
    fail(403, '승인 담당자만 신청 목록을 확인할 수 있습니다.');
  }
  if (cursor && (typeof cursor !== 'string' || cursor.length > 128 || cursor.includes('/'))) {
    fail(400, '다음 페이지 위치를 확인해 주세요.');
  }
  query = query.orderBy('__name__');
  if (cursor) query = query.startAfter(cursor);
  const snapshot = await query.limit(26).get();
  const page = snapshot.docs.slice(0, 25);
  let registered = new Set();
  if (scope === 'platform' && page.length) {
    const domains = [...new Set(page.map(doc => doc.get('domain')))];
    const mappings = await db.getAll(...domains.map(domain => db.collection('companyDomains').doc(domain)));
    registered = new Set(mappings.filter(s => s.exists).map(s => s.id));
  }
  const rows = page.filter(doc => !registered.has(doc.get('domain'))).map(doc => ({
    uid:doc.id, email:doc.get('email'), name:doc.get('name'), domain:doc.get('domain'), role:doc.get('role'),
  }));
  return {rows, nextCursor: snapshot.size > 25 ? page[page.length - 1].id : null};
}

async function decide(db, actor, input) {
  if (!['approve', 'reject'].includes(input.decision) || typeof input.uid !== 'string' ||
      !input.uid || input.uid.length > 128 || input.uid.includes('/')) fail(400, '승인 요청을 확인해 주세요.');
  if (input.uid === actor.uid) fail(403, '다른 승인 담당자가 신청을 검토해야 합니다.');
  const newOrgRef = db.collection('organizations').doc();
  return db.runTransaction(async tx => {
    const request = db.collection('membershipRequests').doc(input.uid);
    const manager = db.collection('memberships').doc(actor.uid);
    const member = db.collection('memberships').doc(input.uid);
    const [pending, approver, existingMember] = await Promise.all([tx.get(request), tx.get(manager), tx.get(member)]);
    if (!pending.exists || pending.get('status') !== 'pending') fail(409, '이미 처리된 신청입니다. 목록을 새로고침해 주세요.');
    if (approver.get('status') === 'withdrawn') fail(403, '탈퇴한 계정은 승인할 수 없습니다.');
    const claim = pending.data();
    if (input.decision === 'approve' && !hasConsents(claim.consents)) {
      fail(409, '신청자가 최신 약관과 처리 안내에 동의한 뒤 승인할 수 있습니다.');
    }
    const mapping = db.collection('companyDomains').doc(claim.domain);
    const registered = await tx.get(mapping);
    const orgRef = registered.exists ? db.collection('organizations').doc(registered.get('orgId')) : newOrgRef;
    if (registered.exists) {
      const org = await tx.get(orgRef);
      const m = approver.data();
      if (!org.exists || org.get('status') !== 'approved' || org.get('domain') !== actor.domain ||
          !m?.admin || m.status !== 'approved' || m.orgId !== orgRef.id || m.domain !== actor.domain ||
          m.email !== actor.email || claim.domain !== actor.domain) {
        fail(403, '해당 회사 관리자만 구성원 신청을 처리할 수 있습니다.');
      }
    } else if (!actor.platformAdmin) {
      fail(403, 'RIFIT 운영 담당자가 신규 기업을 승인할 수 있습니다.');
    }
    const now = new Date();
    if (input.decision === 'approve') {
      if (existingMember.exists) fail(409, '이미 등록된 구성원입니다.');
      if (!registered.exists) {
        tx.create(orgRef, {name:claim.name, domain:claim.domain, role:claim.role, status:'approved', createdAt:now});
        tx.create(mapping, {orgId:orgRef.id, name:claim.name, role:claim.role});
      }
      tx.create(member, {orgId:orgRef.id, email:claim.email, domain:claim.domain,
        admin:!registered.exists, status:'approved', approvedAt:now, approvedBy:actor.uid});
    }
    tx.update(request, {status:input.decision === 'approve' ? 'approved' : 'rejected', pendingDomain:null,
      platformQueue:false, reviewedAt:now, reviewedBy:actor.uid});
    return {processed:true};
  });
}

function context(db, bucket, actor, member) {
  if (!member) fail(403, '기업 승인이 필요합니다.', 'approval_required');
  const {org, orgId, admin} = member;
  const active = until => typeof until?.toMillis === 'function' && until.toMillis() > Date.now();
  return {db, bucket, org, orgId, uid:actor.uid, role:org.role, admin, platformAdmin:actor.platformAdmin,
    workPro:active(org.workUntil), promoPro:org.role === 'operator' && active(org.promoUntil)};
}

module.exports = {consentVersion, hasConsents, fail, corporateIdentity, membership, status, apply, queue, decide, context};
