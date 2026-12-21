import assert from 'node:assert/strict';
import { test } from 'node:test';
import { deleteApp, getApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc } from 'firebase/firestore';

test('contract reviews are scoped to buyers, private until approved, and projected without private fields', async (t) => {
  const projectId = 'demo-rifit-review';
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost):\d+$/);
  process.env.FIREBASE_CONFIG = JSON.stringify({ projectId });
  const { buyerContractReviews } = await import('./index.mjs');
  const db = getFirestore();
  const env = await initializeTestEnvironment({ projectId });
  t.after(async () => { await env.cleanup(); await deleteApp(getApp()); });

  const batch = db.batch();
  for (const [uid, orgId, role, name, industry] of [
    ['author', 'buyer-one', 'buyer', '비공개 가상 작성기업', '유통업'],
    ['peer', 'buyer-two', 'buyer', '가상 구매사 2', null],
    ['vendor', 'vendor-qa', 'vendor', '가상 공급기업', null],
  ]) {
    const org = db.doc('rifitOrgs/' + orgId);
    batch.set(org, { name, role, industry });
    batch.set(org.collection('members').doc(uid), { access: 'member', status: 'active' });
    batch.set(db.doc('rifitUsers/' + uid), { orgId });
  }
  batch.set(db.doc('rifitDartProfiles/fictional-supplier'), { published: true, name: '가상 공급기업 A' });
  batch.set(db.doc('rifitDartProfiles/hidden-supplier'), { published: false, name: '미승인 기업' });
  batch.set(db.doc('rifitShowroomPublished/fictional-showroom'), { company: '가상 홍보관 회사' });
  for (const [uid, access, status] of [['viewer', 'viewer', 'active'], ['waiting', 'member', 'pending']]) {
    batch.set(db.doc('rifitOrgs/buyer-one/members/' + uid), { access, status });
    batch.set(db.doc('rifitUsers/' + uid), { orgId: 'buyer-one' });
  }
  await batch.commit();

  const call = (data, uid = 'author', verifiedEmail = true) => buyerContractReviews.run({
    auth: { uid, token: { firebase: { sign_in_provider: 'google.com' }, email_verified: verifiedEmail } },
    data,
  });
  const review = {
    supplierId: 'fictional-supplier', supplierName: '위조 이름',
    field: 'logistics', startMonth: '2025-01', endMonth: '2025-12',
    work: '창고 입고 검수', strengths: '체크리스트로 인수인계', cautions: '성수기 인원 확인',
    otherOpinion: '현장마다 업무 인계 일정이 달랐습니다.', directUseConfirmed: true,
    consent: false, verified: true, status: 'published',
    evidence: '비공개 원본', authorLabel: '위조 작성자',
  };
  const request = { action: 'submit', reviewId: 'review-a', version: 0, review };

  assert.deepEqual((await call({ action: 'catalog' })).rows, [{ id: 'fictional-supplier', name: '가상 공급기업 A' }]);
  assert.equal((await call({ action: 'catalog', source: 'showroom' })).rows[0].name, '가상 홍보관 회사');
  await assert.rejects(buyerContractReviews.run({ data: { action: 'list' } }), { code: 'unauthenticated' });
  await assert.rejects(call(request, 'vendor'), { code: 'permission-denied' });
  await assert.rejects(call(request, 'waiting'), { code: 'permission-denied' });
  await assert.rejects(call(request, 'viewer'), { code: 'permission-denied' });
  await assert.rejects(call(request, 'author', false), { code: 'failed-precondition' });
  await assert.rejects(call({ ...request, review: { ...review, directUseConfirmed: false } }), { code: 'invalid-argument' });
  await assert.rejects(call({ ...request, review: { ...review, supplierId: 'hidden-supplier' } }), { code: 'not-found' });
  await assert.rejects(call({ ...request, review: { ...review, field: 'staffing' } }), { code: 'invalid-argument' });

  const draft = (await call({ ...request, action: 'draft' })).row;
  assert.equal(draft.status, 'draft');
  const pending = (await call({ ...request, version: draft.version })).row;
  assert.equal(pending.status, 'pending');
  assert.equal(pending.authorLabel, '유통업 사용기업');
  assert.equal(pending.supplierName, '가상 공급기업 A');
  assert.equal(pending.verified, undefined);
  assert.equal(pending.otherOpinion, review.otherOpinion);
  assert.equal(pending.evidence, undefined);
  assert.deepEqual((await call({ action: 'list' }, 'peer')).rows, []);
  assert.deepEqual((await call({ action: 'mine' }, 'peer')).rows, []);
  await assert.rejects(call({ action: 'mine', workspaceOrgId: 'buyer-one' }, 'peer'), { code: 'permission-denied' });
  await assert.rejects(call({ ...request, version: pending.version }, 'peer'), { code: 'aborted' });
  await assert.rejects(call({ action: 'withdraw', reviewId: 'review-a', version: pending.version }, 'peer'), { code: 'aborted' });
  await assert.rejects(call(request), { code: 'aborted' });

  const privatePath = 'rifitOrgs/buyer-one/contractReviews/review-a';
  const stored = (await db.doc(privatePath).get()).data();
  assert.equal(stored.evidence, undefined);
  assert.equal(stored.directUseConfirmed, true);
  const projectionPath = 'rifitContractReviewsPublished/' + stored.publicId;
  const author = env.authenticatedContext('author').firestore();
  const peer = env.authenticatedContext('peer').firestore();
  await assertFails(getDoc(doc(peer, privatePath)));
  await assertFails(getDoc(doc(author, privatePath)));
  await assertFails(setDoc(doc(author, projectionPath), { status: 'published' }));

  // A trusted approval is seeded only in this isolated emulator to check the reader.
  await db.doc(projectionPath).set({
    ...stored, status: 'published', verified: true, ownerOrgId: 'buyer-one',
    authorLabel: '비공개 가상 작성기업', legalName: '비공개 가상 작성기업', evidence: '비공개 원본',
  });
  await assertFails(getDoc(doc(peer, projectionPath)));
  const publicRow = (await call({ action: 'list' }, 'peer')).rows[0];
  assert.equal(publicRow.verified, undefined);
  assert.equal(publicRow.directUseConfirmed, undefined);
  assert.equal(publicRow.otherOpinion, review.otherOpinion);
  assert.equal(publicRow.authorLabel, '유통업 사용기업');
  assert.equal(publicRow.evidence, undefined);
  assert.equal(publicRow.ownerOrgId, undefined);
  assert.equal(publicRow.legalName, undefined);
  assert.equal(JSON.stringify(publicRow).includes('비공개 가상 작성기업'), false);

  const withdrawn = (await call({ action: 'withdraw', reviewId: 'review-a', version: pending.version })).row;
  assert.equal(withdrawn.status, 'private');
  assert.deepEqual((await call({ action: 'list' }, 'peer')).rows, []);
  assert.equal((await call({ action: 'mine' })).rows[0].status, 'private');

  const outside = { ...review, supplierId: '', supplierName: '외부 이용 가상 공급업체', externalSupplier: true };
  const externalRequest = { ...request, reviewId: 'review-external', review: outside };
  await assert.rejects(call({ ...externalRequest, review: { ...outside, supplierId: 'fictional-supplier' } }), { code: 'invalid-argument' });
  await assert.rejects(call({ ...externalRequest, review: { ...outside, supplierName: '비공개 가상 작성기업' } }), { code: 'invalid-argument' });
  const external = (await call(externalRequest)).row;
  assert.equal(external.status, 'pending');
  assert.equal(external.supplierName, '외부 이용 가상 공급업체');
  assert.equal(external.supplierId, '');
  assert.equal(external.externalSupplier, true);
  assert.equal((await call({ action: 'catalog' })).rows.some((row) => row.name === external.supplierName), false);
  assert.deepEqual((await call({ action: 'list' }, 'peer')).rows, []);
});
