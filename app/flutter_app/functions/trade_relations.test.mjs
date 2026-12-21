import assert from 'node:assert/strict';
import { after, test } from 'node:test';

import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, getApps } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { doc, getDoc, setDoc } from 'firebase/firestore';

const projectId = 'demo-rifit-rules';
const request = (uid, data = {}) => ({ auth: uid ? { uid, token: {
  firebase: { sign_in_provider: 'google.com' }, email_verified: true,
} } : undefined, data });
const admin = 'trade-platform-admin', vendor = 'trade-supplier', buyer = 'trade-buyer';
const checks = { usageAllowed: true, publisherMatches: true, namedCustomerAndRoles: true, specificWork: true };
const source = (patch = {}) => ({
  platform: 'supplier', postingId: 'post-2024-01', postedOn: '2024-12-01', checkedOn: '2024-12-02',
  checks, memo: '공급기업이 사용 허용한 자료이며 역할과 업무를 확인함', ...patch,
});

let environment;
after(async () => {
  await environment?.cleanup();
  await Promise.all(getApps().map(deleteApp));
});

test('DART-only companies keep their own approved hiring and contract evidence', async () => {
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST);
  const app = await import('./index.mjs');
  const db = getFirestore();
  environment = await initializeTestEnvironment({ projectId });
  const supplier = await app.createWorkspace.run(request(vendor, { role: 'vendor', name: '가상 나무 운영사' }));
  const buyerOrg = await app.createWorkspace.run(request(buyer, { role: 'buyer', name: '가상 발주사' }));
  const dart = db.collection('rifitDartProfiles').doc('dart-90000001');
  const futureDart = db.collection('rifitDartProfiles').doc('dart-90000002');
  const publishedProfile = { published: true, data: { customers: [{ label: '기존 공시 계약 근거' }] } };
  await dart.set(publishedProfile);
  await db.doc('rifitPlatformAdmins/' + admin).set({ active: true });
  const apply = (action, data = {}, uid = admin) =>
    app.adminTradeRelations.run(request(uid, { companyId: dart.id, action, ...data }));
  const buyerList = (uid = buyer, args = {}) =>
    app.listBuyerTradeRelations.run(request(uid, { companyId: dart.id, ...args }));
  const original = {
    customerKey: 'sample-logistics', workKey: 'warehouse-ops',
    customerName: '가상 새싹기업', field: 'logistics',
    work: '물류센터 입출고·재고관리 운영대행', sources: [source()],
  };
  const save = (record, old) =>
    apply('save', { id: old?.id ?? null, revision: old?.revision ?? 0, record });
  const approve = (row, confirmed = true) =>
    apply('approve', { id: row.id, revision: row.revision, confirmed });

  await assert.rejects(apply('list', {}, vendor), { code: 'permission-denied' });
  await assert.rejects(apply('list', {}, buyer), { code: 'permission-denied' });
  await assert.rejects(buyerList(vendor), { code: 'permission-denied' });
  await assert.rejects(buyerList(null), { code: 'unauthenticated' });
  await assert.rejects(buyerList(buyer, { workspaceOrgId: supplier.id }), { code: 'permission-denied' });
  await assert.rejects(save({ ...original, sources: [source({ url: 'https://example.org/?access_token=test' })] }),
    { code: 'invalid-argument' });
  await assert.rejects(save({ ...original, sources: [source(), source()] }), { code: 'invalid-argument' });

  const draft = await save(original);
  assert.equal(draft.state, 'pending');
  assert.deepEqual((await buyerList()).rows, []);
  await assert.rejects(approve(draft, false), { code: 'failed-precondition' });
  for (const uid of [admin, buyer, vendor]) {
    const client = environment.authenticatedContext(uid).firestore();
    await assertFails(getDoc(doc(client, dart.path + '/tradeReviews/' + draft.id)));
    await assertFails(getDoc(doc(client, dart.path + '/approvedTradeRelations/' + draft.id)));
    await assertFails(setDoc(doc(client, dart.path + '/approvedTradeRelations/' + draft.id), { work: 'override' }));
  }

  const placeOnly = await save({
    ...original, customerKey: 'place-only', customerName: '가상 숲물류', work: '가상 숲물류센터 근무',
    sources: [source({ checks: { ...checks, namedCustomerAndRoles: false, specificWork: false } })],
  });
  await assert.rejects(approve(placeOnly), { code: 'failed-precondition' });
  const rejected = await apply('reject', { ...placeOnly, reason: '근무 장소만 기재됨' });
  assert.equal(rejected.state, 'rejected');
  const unnamed = await save({ ...original, customerKey: 'hidden-customer', customerName: '고객사 비공개' });
  await assert.rejects(approve(unnamed), { code: 'failed-precondition' });
  const held = await apply('hold', { ...unnamed, reason: '고객사 법인 정보 미확인' });
  assert.equal(held.state, 'held');
  await assert.rejects(save({
    ...original, customerKey: 'rights-pending',
    sources: [source({ checks: { ...checks, usageAllowed: false } })],
  }), { code: 'failed-precondition' });
  assert.deepEqual((await buyerList()).rows, []);

  const firstApproval = await approve(draft);
  assert.equal(firstApproval.state, 'approved');
  const publicRows = await buyerList();
  assert.equal(publicRows.rows.length, 1);
  assert.deepEqual(publicRows.rows[0], {
    id: draft.id, customerName: '가상 새싹기업', work: original.work, field: 'logistics', evidence: 'hiring', staffing: false,
    sources: [{
      platform: 'supplier', postingId: 'post-2024-01', url: null,
      postedOn: '2024-12-01', checkedOn: '2024-12-02',
    }],
  });
  const buyerDb = environment.authenticatedContext(buyer).firestore();
  await assertFails(getDoc(doc(buyerDb, dart.path + '/approvedTradeRelations/' + draft.id)));

  await futureDart.set(publishedProfile);
  assert.deepEqual((await buyerList(buyer, { companyId: futureDart.id })).rows, []);
  const future = await apply('save', {
    companyId: futureDart.id, revision: 0,
    record: { ...original, customerName: '별도 고객사', sources: [source({ postedOn: null })] },
  });
  await apply('approve', { companyId: futureDart.id, id: future.id, revision: future.revision, confirmed: true });
  assert.equal((await buyerList(buyer, { companyId: futureDart.id })).rows[0].customerName, '별도 고객사');
  assert.equal((await buyerList()).rows[0].customerName, '가상 새싹기업');

  const repost = source({ platform: 'jobkorea', postingId: 'republished-01',
    url: 'https://www.jobkorea.co.kr/sample?GI_No=0123&utm_source=refit', staffing: true });
  const revised = await save({ ...original, sources: [...original.sources, repost] }, firstApproval);
  assert.equal(revised.id, draft.id);
  assert.equal((await buyerList()).rows[0].sources.length, 1);
  await assert.rejects(approve(firstApproval), { code: 'aborted' });
  await assert.rejects(save(original), { code: 'already-exists' });
  const repostApproval = await approve(revised);
  const afterRepost = (await buyerList()).rows;
  assert.equal(afterRepost.length, 1);
  assert.equal(afterRepost[0].sources.length, 2);
  assert.equal(afterRepost[0].sources[1].url, 'https://www.jobkorea.co.kr/sample?GI_No=0123');
  assert.equal(afterRepost[0].staffing, true);

  const anotherField = {
    ...original, field: 'contactCenter', work: '대표전화 상담센터 운영', contractVerified: true,
  };
  const withoutProof = await save(anotherField);
  await assert.rejects(approve(withoutProof), { code: 'failed-precondition' });
  const withProof = await save({ ...anotherField, contractRef: 'contract-review-test-01' }, withoutProof);
  await approve(withProof);
  const sameName = await save({ ...original, customerKey: 'separate-legal-entity' });
  assert.notEqual(sameName.id, draft.id);
  await approve(sameName);
  const sameField = await save({ ...original, workKey: 'inventory-audit', work: '재고 실사' });
  assert.notEqual(sameField.id, draft.id);
  await approve(sameField);
  const all = (await buyerList()).rows;
  assert.equal(all.length, 4);
  assert.equal(all.filter(row => row.evidence === 'hiring').length, 3);
  assert.equal(all.filter(row => row.evidence === 'contract').length, 1);
  assert.ok(!JSON.stringify(all).includes('contract-review-test-01'));
  assert.ok(!JSON.stringify(all).includes('확인함'));

  const hidden = await apply('hide', { ...repostApproval, reason: '공고 삭제로 근거를 다시 확인해야 함' });
  assert.equal(hidden.state, 'hidden');
  assert.ok(!(await buyerList()).rows.some(row => row.id === draft.id));
  assert.ok((await apply('list')).rows.some(row => row.id === draft.id && row.state === 'hidden' && row.sources.length === 2));
  assert.deepEqual((await dart.get()).data(), publishedProfile);

  await dart.update({ published: false });
  assert.deepEqual((await buyerList()).rows, []);
  await db.doc('rifitPlatformAdmins/' + admin).set({ active: false });
  await assert.rejects(apply('list'), { code: 'permission-denied' });
  await assert.rejects(apply('approve', { ...hidden, confirmed: true }), { code: 'permission-denied' });
  assert.equal((await db.doc('rifitOrgs/' + buyerOrg.id).get()).get('plan'), 'free');
});
