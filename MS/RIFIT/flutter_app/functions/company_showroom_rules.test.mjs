import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { deleteApp, getApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc } from 'firebase/firestore';
import { getBytes, ref } from 'firebase/storage';

const projectId = 'demo-rifit-showroom-qa';
const auth = (uid) => ({ uid, token: { firebase: { sign_in_provider: 'google.com' }, email_verified: true } });

test('private showroom drafts and media, publish, replace, withdraw', async (t) => {
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  for (const key of ['FIRESTORE_EMULATOR_HOST', 'FIREBASE_STORAGE_EMULATOR_HOST']) {
    assert.match(process.env[key] ?? '', /^(127\.0\.0\.1|localhost):\d+$/);
  }
  const storageBucket = `${projectId}.appspot.com`;
  process.env.FIREBASE_CONFIG = JSON.stringify({ projectId, storageBucket });
  const api = await import('./index.mjs');
  const db = getFirestore();
  const testEnv = await initializeTestEnvironment({ projectId });
  t.after(async () => { await testEnv.cleanup(); await deleteApp(getApp()); });
  const identities = [
    ['admin', 'supplier', 'vendor', 'admin'], ['team', 'supplier', 'vendor', 'member'],
    ['other', 'other-company', 'vendor', 'admin'], ['buyer', 'buyer-company', 'buyer', 'admin'],
  ];
  const batch = db.batch();
  for (const [uid, company, role, access] of identities) {
    const org = db.doc(`rifitOrgs/${company}`);
    if (uid !== 'team') batch.set(org, { name: company, role });
    batch.set(org.collection('members').doc(uid), { access, status: 'active' });
    batch.set(db.doc(`rifitUsers/${uid}`), { orgId: company });
  }
  await batch.commit();

  const supplier = (data, uid = 'admin') => api.supplierShowroomProfile.run({ auth: auth(uid), data });
  const buyer = (data = { action: 'list' }) => api.buyerShowroomPromotions.run({ auth: auth('buyer'), data });
  const findSupplier = async () => (await buyer()).cards.find((row) => row.companyId === 'supplier');
  const form = { action: 'save', field: 'contactCenter', summary: '공개 서비스 소개', kind: 'slides' };
  const slides = Array.from({ length: 5 }, (_, index) => ({ title: `소개 ${index + 1}`, body: '공개할 내용' }));
  await assert.rejects(supplier({ ...form, slides: [...slides, slides[0]] }), { code: 'invalid-argument' });
  const first = (await supplier({ ...form, slides })).draft;
  assert.equal(first.slides.length, 5);
  assert.equal(await findSupplier(), undefined);
  assert.equal((await supplier({ action: 'read' }, 'team')).draft.revision, first.revision);
  await assert.rejects(supplier({ action: 'read', workspaceOrgId: 'supplier' }, 'other'), { code: 'permission-denied' });
  await assert.rejects(supplier({ action: 'read' }, 'buyer'), { code: 'permission-denied' });
  await assert.rejects(supplier({ ...form, slides }, 'team'), { code: 'permission-denied' });
  await assert.rejects(api.buyerShowroomPromotions.run({ data: { action: 'list' } }), { code: 'unauthenticated' });
  await assert.rejects(supplier({ action: 'publish', revision: first.revision }), { code: 'failed-precondition' });
  await supplier({ action: 'publish', revision: first.revision, confirmed: true });
  assert.equal((await findSupplier()).revision, first.revision);

  const asset = new URL('../../qa/showroom/dart-00414850/', import.meta.url);
  const [bytes, captions] = await Promise.all([readFile(new URL('intro.mp4', asset)), readFile(new URL('captions.vtt', asset), 'utf8')]);
  const videoInput = { ...form, revision: first.revision, kind: 'video', video: bytes.toString('base64'), captions };
  await assert.rejects(supplier({ ...videoInput, captions: '잘못된 파일' }), { code: 'invalid-argument' });
  const second = (await supplier(videoInput)).draft;
  assert.equal((await findSupplier()).kind, 'slides');
  assert.equal((await supplier({ action: 'video', revision: second.revision })).video, videoInput.video);
  const watch = { action: 'video', companyId: 'supplier', revision: second.revision };
  await assert.rejects(buyer(watch), { code: 'not-found' });
  await assert.rejects(supplier({ action: 'publish', revision: first.revision, confirmed: true }), { code: 'failed-precondition' });
  await supplier({ action: 'publish', revision: second.revision, confirmed: true });
  assert.equal((await buyer(watch)).video, videoInput.video);
  assert.equal((await buyer(watch)).captions, captions.trim().replaceAll('\r\n', '\n') + '\n');
  assert.equal((await findSupplier()).videoPath, undefined);
  const direct = testEnv.authenticatedContext('buyer');
  await assertFails(getDoc(doc(direct.firestore(), 'rifitOrgs/supplier/showroom/draft')));
  await assertFails(getDoc(doc(direct.firestore(), 'rifitShowroomPublished/supplier')));
  const file = (await db.doc('rifitOrgs/supplier/showroom/draft').get()).get('videoPath');
  await assertFails(getBytes(ref(direct.storage(`gs://${storageBucket}`), file)));
  await assert.rejects(supplier({ action: 'withdraw', revision: second.revision }, 'team'), { code: 'permission-denied' });
  await supplier({ action: 'withdraw', revision: second.revision });
  assert.equal(await findSupplier(), undefined);
  await assert.rejects(buyer(watch), { code: 'not-found' });
  assert.equal((await supplier({ action: 'read' })).draft.revision, second.revision);
});
