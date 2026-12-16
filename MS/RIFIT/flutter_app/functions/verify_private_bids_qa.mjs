import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { initializeTestEnvironment, assertFails } from '@firebase/rules-unit-testing';
import { doc, getDoc } from 'firebase/firestore';
import { researchBidStatus } from './private_bid_participation.mjs';
import { isNewBidForInterest } from './vendor_bids.mjs';

const projectId = 'demo-rifit-live-data-qa';
if (process.env.GCLOUD_PROJECT !== projectId || process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:58080') {
  throw new Error('민간 입찰 검증은 격리된 로컬 QA에서만 실행할 수 있습니다.');
}

async function account(name) {
  const idToken = JSON.stringify({
    sub: 'qa-data-' + name, email: name + '@rifit-qa.example', email_verified: true, name: 'QA ' + name,
  });
  const response = await fetch('http://127.0.0.1:59099/identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=fake-api-key', {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({
      requestUri: 'http://localhost:58891', returnSecureToken: true,
      postBody: new URLSearchParams({ id_token: idToken, providerId: 'google.com' }).toString(),
    }),
  });
  const result = await response.json();
  assert.equal(response.status, 200, result.error?.status ?? 'QA sign-in failed');
  return { uid: result.localId, token: result.idToken, orgId: 'qa-private-bids-' + name };
}

async function call(action, data, user) {
  const response = await fetch('http://127.0.0.1:5001/' + projectId + '/asia-northeast3/' + action, {
    method: 'POST', headers: { 'content-type': 'application/json', ...(user ? { authorization: 'Bearer ' + user.token } : {}) },
    body: JSON.stringify({ data: { ...data, ...(user ? { workspaceOrgId: user.orgId } : {}) } }),
  });
  return response.json();
}

const report = JSON.parse(await readFile(process.argv[2], 'utf8'));
const repeat = JSON.parse(await readFile(process.argv[3], 'utf8'));
assert.equal(report.mode, '--apply');
assert.equal(report.entries.length, 44);
assert.equal(report.sources, 19);
assert.equal(repeat.writes + repeat.sourceWrites, 0);
const entries = report.entries;
const insurance = entries.find(row => row.agency === '보험개발원');
const card = entries.find(row => row.agency === 'KB국민카드');
const hidden = entries.find(row => row.agency === '대동기어');
const terminal = entries.filter(row => row.agency === '한진부산컨테이너터미널');

const [paid, free, expired] = await Promise.all([account('paid'), account('free'), account('expired')]);
const admin = initializeApp({ projectId });
const db = getFirestore(admin);
const rules = await initializeTestEnvironment({ projectId });
try {
  const seed = db.batch();
  const now = Date.now();
  for (const [user, plan, end] of [[paid, 'paid', 86400000], [free, 'free', 0], [expired, 'paid', -1]]) {
    const org = db.doc('rifitOrgs/' + user.orgId);
    if ((await org.get()).exists) continue;
    seed.create(org, {
      role: 'vendor', name: '민간입찰 QA 공급기업 · ' + plan, plan,
      ...(plan === 'paid' ? { subscriptionStatus: 'active', subscriptionExpiresAt: new Date(now + end).toISOString() } : {}),
    });
    seed.create(org.collection('members').doc(user.uid), { access: 'admin', status: 'active', name: 'QA 담당자' });
    seed.create(db.doc('rifitUsers/' + user.uid), { orgId: user.orgId });
  }
  await seed.commit();
  const market = db.collection('rifitPrivateBidNotices');
  const [kb, ins, daedong, sources, publicDocs] = await Promise.all([
    market.doc(card.id).get(), market.doc(insurance.id).get(), market.doc(hidden.id).get(),
    db.collection('rifitPrivateBidSourceDirectory').get(), db.collection('rifitBids').get(),
  ]);
  assert.equal(sources.size, 19);
  assert.equal((await market.get()).size, entries.filter(row => row.outcome !== 'outOfScope').length);
  assert.ok(publicDocs.docs.every(document => document.get('source') !== 'private-bpo-csv'));
  assert.equal(daedong.get('approvalStatus'), 'pending');
  assert.equal(daedong.get('visibility'), 'subscriber-research');
  assert.equal(daedong.get('research.verification'), '추가 확인 필요');
  assert.equal(kb.get('research.preApplicationOn'), '2026-12-11');
  assert.equal(kb.get('research.preApplicationAt'), null);
  assert.equal(researchBidStatus(kb.data(), Date.parse('2026-12-16T09:00+09:00')), 'registrationClosed');
  assert.equal(researchBidStatus(kb.data(), Date.parse('2026-12-17T15:00+09:00')), 'closed');
  assert.equal(ins.get('research.preApplicationAt'), '2026-12-16T06:00:00.000Z');
  assert.equal(ins.get('submissionDeadline'), '2026-12-16T06:00:00.000Z');
  assert.equal(ins.get('research.proposalMeetingAt'), '2026-12-18T05:00:00.000Z');
  assert.equal(researchBidStatus(ins.data(), Date.parse('2026-12-16T14:59+09:00')), 'open');
  assert.equal(researchBidStatus(ins.data(), Date.parse('2026-12-16T15:00+09:00')), 'closed');
  assert.equal(new Set(terminal.map(row => row.id)).size, 4);
  assert.equal(new Set(terminal.map(row => row.number)).size, 4);
  assert.ok(entries.filter(row => row.agency === 'IBK기업은행').every(row => row.reasons.includes('정책금융기관 별도 검토')));
  assert.ok(entries.every(row => row.agency !== '농협물류'));
  assert.equal(isNewBidForInterest(ins.data(), { '컨택센터': '2025-12-16T00:00:00Z' }, 0, now), false);
  assert.ok((await db.collectionGroup('privateBidAlerts').get()).empty);

  const active = await call('listVendorBids', { kind: 'private', status: 'active' }, paid);
  const past = await call('listVendorBids', { kind: 'private', status: 'closed' }, paid);
  assert.equal(active.result.access, 'allowed');
  assert.equal(past.result.access, 'allowed');
  const review = await call('listVendorBids', { kind: 'private', status: 'review' }, paid);
  assert.equal(review.result.notices.length, 20);
  const nextReview = await call('listVendorBids', { kind: 'private', status: 'review', cursor: review.result.next }, paid);
  const reviewResults = [...review.result.notices, ...nextReview.result.notices];
  assert.equal(new Set(reviewResults.map(row => row.id)).size, 28);
  assert.ok(reviewResults.every(row => row.status === 'review'));
  assert.ok([...active.result.notices, ...past.result.notices].every(row => row.status !== 'review'));
  const filteredReview = await call('listVendorBids', { kind: 'private', status: 'review', search: '대동기어' }, paid);
  assert.deepEqual(filteredReview.result.notices.map(row => row.id), [hidden.id]);
  for (const entry of [hidden, ...entries.filter(row => row.agency === 'IBK기업은행')]) {
    const result = await call('getVendorBid', { kind: 'private', id: entry.id }, paid);
    assert.equal(result.result.notice.status, 'review');
    assert.notEqual(result.result.notice.research.reviewReasons.length, 0);
    assert.deepEqual(result.result.notice.attachments, []);
    assert.equal((await call('downloadVendorBidAttachment',
      { kind: 'private', id: entry.id, fileId: 'original' }, paid)).error.status, 'NOT_FOUND');
  }
  const kbResult = await call('listVendorBids', {
    kind: 'private', search: 'KB국민카드', field: '컨택센터', status: 'closed',
  }, paid);
  assert.equal(kbResult.result.notices.length, 1);
  assert.equal(kbResult.result.notices[0].status, researchBidStatus(kb.data(), now));
  assert.equal(active.result.notices.some(row => row.id === card.id), false);
  const realInsurance = await call('getVendorBid', { kind: 'private', id: insurance.id }, paid);
  assert.equal(realInsurance.result.notice.research.proposalMeetingAt, ins.get('research.proposalMeetingAt'));
  assert.match(realInsurance.result.notice.sourceUrl, /R26BK01868563/);
  assert.deepEqual(realInsurance.result.notice.attachments, []);
  assert.equal((await call('downloadVendorBidAttachment', {
    kind: 'private', id: insurance.id, fileId: 'original',
  }, paid)).error.status, 'NOT_FOUND');
  for (const user of [free, expired]) {
    const list = await call('listVendorBids', { kind: 'private', status: 'review', search: '대동기어' }, user);
    const account = await call('workspaceAccount', {}, user);
    if (account.result.subscriptionLimitsApplied === false) {
      assert.equal(list.result.access, 'allowed');
      assert.deepEqual(list.result.notices.map(row => row.id), [hidden.id]);
      continue;
    }
    assert.deepEqual(list.result, { access: 'subscription', notices: [] });
    for (const action of ['getVendorBid', 'downloadVendorBidAttachment']) {
      const result = await call(action, { kind: 'private', id: insurance.id, fileId: 'original' }, user);
      assert.equal(result.error.status, 'PERMISSION_DENIED');
      assert.ok(!JSON.stringify(result).includes(realInsurance.result.notice.sourceUrl));
    }
  }
  assert.equal((await call('getVendorBid', { kind: 'private', id: insurance.id })).error.status, 'UNAUTHENTICATED');
  for (const user of [paid, free]) {
    const client = rules.authenticatedContext(user.uid).firestore();
    await assertFails(getDoc(doc(client, market.id, insurance.id)));
    await assertFails(getDoc(doc(client, sources.docs[0].ref.path)));
  }
  console.log(JSON.stringify({
    sourceDirectory: sources.size, active: active.result.notices.length, past: past.result.notices.length,
    reviewListed: reviewResults.length, kbStatus: kbResult.result.notices[0].status, insuranceStatus: realInsurance.result.notice.status,
    hjnc: terminal.map(row => row.number), repeatWrites: repeat.writes,
    planPolicyChecked: true, guestDenied: true, directFirestoreDenied: true, importAlertDelivered: false,
  }, null, 2));
} finally {
  await rules.cleanup();
  await deleteApp(admin);
}
