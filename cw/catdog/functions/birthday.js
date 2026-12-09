'use strict';

const {FieldPath} = require('firebase-admin/firestore');
const {isIP} = require('node:net');
const {fail, id, text, iso, hash, sliceData} = require('./care-data');

const PAGE = 25;
const STATUSES = ['submitted', 'awaiting_payment', 'approved', 'paused', 'declined'];
const CATEGORIES = ['cake', 'treat'];
const SPECIES = ['cat', 'dog'];
const creativeKeys = ['shopName', 'title', 'description', 'region', 'categories', 'species', 'url'];
const privateKeys = [
  'contactEmail',
  'status',
  'submittedAt',
  'amountKrw',
  'currency',
  'invoiceRef',
  'paymentInstructions',
  'startsAt',
  'endsAt',
  'receivedAt',
  'reason',
];
const canManage = (ctx) => ctx.auth?.token?.psigAdsAdmin === true;
const ads = (db) => db.collection('birthdayAdApplications');
const placements = (db) => db.collection('birthdayAdPlacements');
const paymentKey = (ref) => hash('birthday.receipt', ref.trim().normalize('NFKC').toUpperCase());
const unavailable = () => fail('failed-precondition', '현재 상태에서 처리할 수 없는 광고입니다.');

function choices(value, allowed, label) {
  if (
    !Array.isArray(value) ||
    !value.length ||
    value.length > allowed.length ||
    value.some((x) => !allowed.includes(x))
  ) {
    fail('invalid-argument', label + '을 확인해 주세요.');
  }
  return [...new Set(value)].sort();
}
function creative(data) {
  const raw = text(data.url, 1500, '업체 웹 주소');
  let url;
  try {
    url = new URL(raw);
  } catch {
    fail('invalid-argument', '업체의 HTTPS 웹 주소를 입력해 주세요.');
  }
  const hostname = url.hostname.toLowerCase();
  if (
    url.protocol !== 'https:' ||
    url.username ||
    url.password ||
    url.port ||
    isIP(hostname) ||
    !hostname.includes('.') ||
    hostname.endsWith('.') ||
    /\.(localhost|local|internal)$/.test(hostname)
  ) {
    fail('invalid-argument', '외부에서 열 수 있는 업체의 HTTPS 웹 주소를 입력해 주세요.');
  }
  const contactEmail = text(data.contactEmail, 254, '담당자 이메일').toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(contactEmail))
    fail('invalid-argument', '담당자 이메일 형식을 확인해 주세요.');
  return {
    shopName: text(data.shopName, 80, '업체명'),
    title: text(data.title, 100, '광고 제목'),
    description: text(data.description, 600, '상품 소개'),
    region: text(data.region, 80, '서비스 지역'),
    categories: choices(data.categories, CATEGORIES, '상품 종류'),
    species: choices(data.species, SPECIES, '대상 동물'),
    url: url.href,
    contactEmail,
  };
}
function application(doc, admin = false) {
  return {
    id: doc.id,
    ...sliceData(doc.data(), [...creativeKeys, ...privateKeys, ...(admin ? ['paymentRef'] : [])]),
  };
}
function publicShop(doc) {
  return {id: doc.id, ...sliceData(doc.data(), creativeKeys), label: '유료 광고'};
}
function pageInput(value, type) {
  if (value == null) return null;
  try {
    if (typeof value !== 'string' || value.length > 500 || !/^[a-zA-Z0-9_-]+$/.test(value))
      throw Error();
    const [scope, ...keys] = JSON.parse(Buffer.from(value, 'base64url').toString());
    if (
      scope !== type ||
      keys.length !== (type.startsWith('shops:') ? 3 : 2) ||
      keys.some((part, index) =>
        index === keys.length - 1 ? !/^[a-f0-9]{64}$/.test(part) : !Number.isSafeInteger(part),
      )
    )
      throw Error();
    return keys;
  } catch {
    fail('invalid-argument', '다음 페이지 위치를 확인해 주세요.');
  }
}
function token(scope, ...keys) {
  return Buffer.from(JSON.stringify([scope, ...keys])).toString('base64url');
}
function activeWindow(row, now) {
  return row.startsMs <= now && now < row.endsMs;
}
function assertOpen(end) {
  if (end <= Date.now()) fail('failed-precondition', '이미 종료된 광고 기간입니다.');
}
async function listShops(ctx, data) {
  const species = data.species ?? '*',
    category = data.category ?? '*';
  if (
    (species !== '*' && !SPECIES.includes(species)) ||
    (category !== '*' && !CATEGORIES.includes(category))
  )
    fail('invalid-argument', '광고 검색 조건을 확인해 주세요.');
  const filter = species + ':' + category,
    scope = 'shops:' + filter;
  let after = pageInput(data.cursor, scope);
  const db = ctx.db,
    now = Date.now(),
    visible = [];
  const base = placements(db)
    .where('filters', 'array-contains', filter)
    .where('startsMs', '<=', now)
    .where('endsMs', '>', now)
    .orderBy('startsMs', 'desc')
    .orderBy('endsMs', 'asc')
    .orderBy(FieldPath.documentId(), 'asc');
  // Deleting accounts become invisible immediately, including while their
  // asynchronous cleanup is finishing. Do not expose account IDs to shoppers.
  while (visible.length <= PAGE) {
    const query = after ? base.startAfter(...after) : base;
    const page = await query.limit(PAGE + 1).get();
    if (page.empty) break;
    const uids = [...new Set(page.docs.map((d) => d.get('advertiserId')))];
    const deletions = await db.getAll(...uids.map((uid) => db.collection('psigDeletions').doc(uid)));
    const removed = new Set(deletions.filter((d) => d.exists).map((d) => d.id));
    visible.push(
      ...page.docs.filter(
        (d) =>
          d.get('paymentConfirmed') === true &&
          !removed.has(d.get('advertiserId')) &&
          activeWindow(d.data(), now),
      ),
    );
    const last = page.docs.at(-1);
    after = [last.get('startsMs'), last.get('endsMs'), last.id];
    if (page.size <= PAGE) break;
  }
  const rows = visible.slice(0, PAGE),
    last = rows.at(-1);
  return {
    shops: rows.map(publicShop),
    canManageAds: canManage(ctx),
    nextCursor:
      visible.length > PAGE ? token(scope, last.get('startsMs'), last.get('endsMs'), last.id) : null,
  };
}
async function listApplications(ctx, data, admin) {
  if (admin && !canManage(ctx)) fail('permission-denied', '광고 운영자 권한이 필요합니다.');
  const status = admin ? data.status : null;
  if (status != null && !STATUSES.includes(status))
    fail('invalid-argument', '심사 상태를 확인해 주세요.');
  const scope = admin ? 'admin:' + (status ?? '*') : 'mine:' + ctx.uid;
  let query = ads(ctx.db);
  if (!admin) query = query.where('advertiserId', '==', ctx.uid);
  if (status) query = query.where('status', '==', status);
  query = query.orderBy('submittedMs', 'desc').orderBy(FieldPath.documentId(), 'desc');
  const cursor = pageInput(data.cursor, scope);
  const page = await (cursor ? query.startAfter(...cursor) : query).limit(PAGE + 1).get();
  const rows = page.docs.slice(0, PAGE),
    last = rows.at(-1);
  return {
    applications: rows.map((d) => application(d, admin)),
    canManageAds: canManage(ctx),
    nextCursor: page.size > PAGE ? token(scope, last.get('submittedMs'), last.id) : null,
  };
}
async function apply(ctx, data) {
  const requestId = id(data.requestId, '신청 번호'),
    fields = creative(data);
  const fingerprint = hash(fields),
    db = ctx.db,
    ref = ads(db).doc(hash('birthday.adApply', ctx.uid, requestId));
  return db.runTransaction(async (tx) => {
    const [deleted, previous] = await tx.getAll(db.doc('psigDeletions/' + ctx.uid), ref);
    if (deleted.exists) fail('failed-precondition', '계정 삭제를 처리하고 있습니다.');
    if (previous.exists) {
      if (previous.get('fingerprint') !== fingerprint)
        fail('already-exists', '다른 신청에서 사용한 요청 번호입니다.');
      return {application: application(previous)};
    }
    const submittedMs = Date.now();
    const row = {
      ...fields,
      advertiserId: ctx.uid,
      status: 'submitted',
      fingerprint,
      submittedMs,
      submittedAt: new Date(submittedMs).toISOString(),
    };
    tx.create(ref, row);
    return {application: application({id: ref.id, data: () => row})};
  });
}
function invoice(data) {
  const amountKrw = data.amountKrw;
  if (
    !Number.isSafeInteger(amountKrw) ||
    amountKrw < 1 ||
    amountKrw > 9_000_000_000_000_000 ||
    data.currency !== 'KRW'
  ) {
    fail('invalid-argument', '확인한 원화 청구 금액을 정수로 입력해 주세요.');
  }
  const startsAt = iso(data.startsAt, '게시 시작'),
    endsAt = iso(data.endsAt, '게시 종료');
  const startsMs = Date.parse(startsAt),
    endsMs = Date.parse(endsAt);
  if (startsMs >= endsMs) fail('invalid-argument', '게시 종료 시각은 시작 시각 이후여야 합니다.');
  return {
    amountKrw,
    currency: 'KRW',
    startsAt,
    endsAt,
    startsMs,
    endsMs,
    invoiceRef: text(data.invoiceRef, 100, '청구서 번호'),
    paymentInstructions: text(data.paymentInstructions, 800, '청구 안내'),
  };
}
function projection(row) {
  const filters = [];
  for (const s of ['*', ...row.species])
    for (const c of ['*', ...row.categories]) filters.push(s + ':' + c);
  return {
    ...sliceData(row, creativeKeys),
    filters,
    paymentConfirmed: true,
    advertiserId: row.advertiserId,
    startsMs: row.startsMs,
    endsMs: row.endsMs,
  };
}
async function review(ctx, action, data) {
  if (!canManage(ctx)) fail('permission-denied', '광고 운영자 권한이 필요합니다.');
  const db = ctx.db,
    ref = ads(db).doc(id(data.id, '신청 번호')),
    placement = placements(db).doc(ref.id);
  return db.runTransaction(async (tx) => {
    const [actorDeleted, doc] = await tx.getAll(db.doc('psigDeletions/' + ctx.uid), ref);
    if (actorDeleted.exists) fail('permission-denied', '광고 운영자 권한이 필요합니다.');
    if (!doc.exists) fail('not-found', '광고 신청을 찾을 수 없습니다.');
    const row = doc.data(),
      status = row.status;
    if ((await tx.get(db.doc('psigDeletions/' + row.advertiserId))).exists)
      fail('failed-precondition', '삭제 중인 광고 계정입니다.');
    const now = new Date().toISOString();
    let change;
    switch (action) {
      case 'birthday.adAdminQuote': {
        const bill = invoice(data),
          signature = hash(bill);
        if (status === 'awaiting_payment' && row.quoteSignature === signature)
          return {application: application(doc, true)};
        if (status !== 'submitted') unavailable();
        assertOpen(bill.endsMs);
        change = {...bill, status: 'awaiting_payment', quoteSignature: signature, quotedBy: ctx.uid};
        break;
      }
      case 'birthday.adAdminApprove': {
        if (data.received !== true) fail('failed-precondition', '실제 입금 내역을 확인해 주세요.');
        const paymentRef = text(data.paymentRef, 100, '입금 확인 번호'),
          key = paymentKey(paymentRef);
        if (data.receivedAmountKrw != null && data.receivedAmountKrw !== row.amountKrw)
          fail('failed-precondition', '청구 금액과 실제 입금액을 확인해 주세요.');
        if (['approved', 'paused'].includes(status) && row.paymentKey === key)
          return {application: application(doc, true)};
        if (status !== 'awaiting_payment') unavailable();
        assertOpen(row.endsMs);
        const receipt = db.collection('birthdayAdReceipts').doc(key);
        if ((await tx.get(receipt)).exists)
          fail('already-exists', '이미 광고 입금 확인에 사용된 번호입니다.');
        tx.create(receipt, {
          campaignId: ref.id,
          amountKrw: row.amountKrw,
          currency: row.currency,
          receivedAt: now,
        });
        change = {status: 'approved', paymentRef, paymentKey: key, receivedAt: now, verifiedBy: ctx.uid};
        tx.set(placement, projection(row));
        break;
      }
      case 'birthday.adAdminPause':
        if (status === 'paused') return {application: application(doc, true)};
        if (status !== 'approved') unavailable();
        change = {status: 'paused'};
        tx.delete(placement);
        break;
      case 'birthday.adAdminResume':
        if (status === 'approved') return {application: application(doc, true)};
        if (status !== 'paused' || !row.paymentKey) unavailable();
        assertOpen(row.endsMs);
        change = {status: 'approved'};
        tx.set(placement, projection(row));
        break;
      case 'birthday.adAdminDecline': {
        const reason = text(data.reason, 400, '반려 사유');
        if (status === 'declined' && row.reason === reason) return {application: application(doc, true)};
        if (!['submitted', 'awaiting_payment'].includes(status)) unavailable();
        change = {status: 'declined', reason};
        break;
      }
      default:
        fail('invalid-argument', '지원하지 않는 광고 심사 기능입니다.');
    }
    tx.update(ref, {...change, reviewedBy: ctx.uid, reviewedAt: now});
    return {application: application({id: doc.id, data: () => ({...row, ...change})}, true)};
  });
}
async function removeBirthdayAds({db, uid}) {
  for (;;) {
    const page = await ads(db).where('advertiserId', '==', uid).limit(150).select().get();
    if (page.empty) break;
    const batch = db.batch();
    for (const doc of page.docs) {
      batch.delete(placements(db).doc(doc.id));
      batch.delete(doc.ref);
    }
    await batch.commit();
  }
}
function birthdayAction(ctx, action, data = {}) {
  if (!ctx?.uid) fail('unauthenticated', '로그인 후 이용해 주세요.');
  if (action === 'birthday.shops') return listShops(ctx, data);
  if (action === 'birthday.adApply') return apply(ctx, data);
  if (action === 'birthday.adMine') return listApplications(ctx, data, false);
  if (action === 'birthday.adAdminList') return listApplications(ctx, data, true);
  if (action.startsWith('birthday.adAdmin')) return review(ctx, action, data);
  fail('not-found', '지원하지 않는 생일 서비스입니다.');
}
module.exports = {birthdayAction, removeBirthdayAds};
