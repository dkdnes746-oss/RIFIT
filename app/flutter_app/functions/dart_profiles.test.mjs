import assert from 'node:assert/strict';
import { after, test } from 'node:test';

import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, getApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { doc, getDoc, setDoc } from 'firebase/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { dartProfileHandlers } from './dart_profiles.mjs';
import { DartSourceError } from './opendart_api.mjs';
import { apiFinance, corporation, hyosungXml, receipt, sampleCompany, statement } from './dart_fixture.mjs';
import { platformAdminHandlers } from './platform_admin.mjs';

const projectId = 'demo-rifit-rules';
const need = (condition, code, message) => { if (!condition) throw new HttpsError(code, message); };
const request = (uid, data = {}) => ({ auth: { uid, token: {
  firebase: { sign_in_provider: 'google.com' }, email_verified: true, email: uid + '@example.invalid',
} }, data });
let environment;
after(async () => {
  await environment?.cleanup();
  await deleteApp(getApp());
});

test('platform draft review, changed filings and buyer approvals stay isolated in Firestore', async () => {
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST);
  const app = await import('./index.mjs');
  const db = getFirestore();
  environment = await initializeTestEnvironment({ projectId });
  const admin = 'dart-root', vendor = 'dart-vendor', buyer = 'dart-buyer';
  const orgs = db.collection('rifitOrgs');
  const vendorOrg = await app.createWorkspace.run(request(vendor, { role: 'vendor', name: '효성ITX 검수' }));
  const buyerOrg = await app.createWorkspace.run(request(buyer, { role: 'buyer', name: '발주사 검수' }));
  await orgs.doc(vendorOrg.id).update({ businessRegistrationNumber: '1234567891' });
  await orgs.doc('dart-same-name').set({ name: '효성ITX 검수', role: 'vendor', businessRegistrationNumber: '9999999991' });
  await orgs.doc(vendorOrg.id).collection('companyDecks').doc('prior').set({ title: '기존 공급사 제출 자료' });
  await db.doc('rifitPlatformAdmins/' + admin).set({ active: true });
  const platform = platformAdminHandlers({ db, account: (req) => req.auth.uid, need });
  let configured = false;
  let offline = false;
  let corrected = false;
  let empty = false;
  let time = Date.parse('2026-12-10T00:00:00Z');
  const correctedReceipt = '20260403000001';
  const inputReceipt = () => corrected ? correctedReceipt : receipt;
  const client = {
    hasCorpCode: async (value) => value === corporation,
    company: async () => sampleCompany,
    filings: async (_, type) => {
      if (offline) throw new DartSourceError('020');
      if (empty || type !== 'A001') return [];
      return [statement(), ...(corrected ? [statement(correctedReceipt, '[기재정정]사업보고서 (2025.12)', '20260403')] : [])];
    },
    document: async () => [hyosungXml],
    financials: async (_, _year, scope) => apiFinance(inputReceipt(), scope),
  };
  const api = dartProfileHandlers({
    db, need, platform, client: () => configured ? client : null, clock: () => time,
    company: async (req, role) => {
      need(req.auth.uid === buyer && role === 'buyer', 'permission-denied', 'buyer only');
      return { inspection: req.data.inspection === true };
    },
  });
  const act = (action, data = {}, uid = admin, companyId = vendorOrg.id) =>
    api.administer(request(uid, { action, companyId, ...data }));
  const answer = (uid = buyer, data = {}) => api.approved(request(uid, data));
  const id = { corpCode: corporation, identifier: '123-45-67891', identityType: 'business', confirmed: true };
  const pendingPath = 'rifitDartLinks/' + vendorOrg.id;
  const approvedPath = 'rifitDartProfiles/' + vendorOrg.id;
  assert.equal((await act('status')).configured, false);
  await assert.rejects(act('link', id), { code: 'failed-precondition' });
  configured = true;
  await assert.rejects(act('link', id, vendor), { code: 'permission-denied' });
  await assert.rejects(act('link', id, admin, 'dart-same-name'), { code: 'failed-precondition' });
  await assert.rejects(act('link', { ...id, confirmed: false }), { code: 'invalid-argument' });
  await act('link', id);
  assert.equal(JSON.stringify((await db.doc(pendingPath).get()).data()).includes('1234567891'), false);
  const [{ revision }] = await Promise.all([act('retrieve'), act('retrieve')]);
  const status = await act('status');
  const pending = status.revision;
  if (revision) assert.equal(pending, revision);
  assert.equal(status.pending.segments[0].label, '컨택센터 서비스');
  assert.equal((await db.doc(pendingPath).collection('drafts').get()).size, 1);
  assert.deepEqual((await answer()).profiles, []);
  assert.deepEqual((await app.listBuyerDartProfiles.run(request(buyer))).profiles, []);
  const authorize = (field, uid = buyer) => app.authorizeDartComparison.run(request(uid, { field, companies: [vendorOrg.id] }));
  await assert.rejects(authorize('contactCenter'), { code: 'permission-denied' });
  for (const uid of [admin, buyer, vendor]) {
    const dbUser = environment.authenticatedContext(uid).firestore();
    await assertFails(getDoc(doc(dbUser, pendingPath + '/drafts/' + pending)));
    await assertFails(setDoc(doc(dbUser, approvedPath), { published: true }));
  }
  const publish = (revision, fields = {}) => act('publish', { revision, confirmed: true, ...fields });
  const segment = status.pending.segments[0].id;
  await assert.rejects(publish(pending, { segments: [segment], sameBasisSegments: [segment] }), { code: 'invalid-argument' });
  await publish(pending, { segments: [segment], operations: [status.pending.operations[0].id] });
  const published = (await answer()).profiles[0];
  assert.equal(published.segments[0].share, null);
  assert.equal(published.years[0].filing.receipt, receipt);
  assert.equal((await app.listBuyerDartProfiles.run(request(buyer))).profiles[0].companyId, vendorOrg.id);
  assert.equal((await authorize('contactCenter')).remaining, 2);
  assert.equal((await authorize('contactCenter')).remaining, 2);
  await assert.rejects(authorize('contactCenter', vendor), { code: 'permission-denied' });
  assert.equal((await authorize('manufacturing')).remaining, 1);
  assert.equal((await authorize('healthcare')).remaining, 0);
  await assert.rejects(authorize('logistics'), { code: 'resource-exhausted' });
  await orgs.doc(buyerOrg.id).update({ hasPublishedRfp: true });
  assert.equal((await authorize('logistics')).remaining, null);
  await assert.rejects(app.listBuyerDartProfiles.run(request(vendor)), { code: 'permission-denied' });
  assert.deepEqual((await answer(buyer, { inspection: true })).profiles, []);
  await assertFails(getDoc(doc(environment.authenticatedContext(buyer).firestore(), approvedPath)));

  corrected = true;
  time += 2 * 86400000;
  await api.scheduled();
  const correction = await act('status');
  assert.equal(correction.pending.filings[0].receipt, correctedReceipt);
  assert.equal((await answer()).profiles[0].filings[0].receipt, receipt);
  await assert.rejects(publish(pending), { code: 'failed-precondition' });
  await act('retrieve');
  assert.equal((await db.doc(pendingPath).collection('drafts').get()).size, 2);
  await publish(correction.revision, { segments: [correction.pending.segments[0].id] });
  assert.equal((await answer()).profiles[0].filings[0].receipt, correctedReceipt);
  offline = true;
  assert.equal((await act('retrieve')).state, 'failed');
  const stillApproved = (await answer()).profiles[0];
  assert.equal(stillApproved.filings[0].receipt, correctedReceipt);
  assert.equal(stillApproved.lastCheckFailed, true);
  offline = false;
  empty = true;
  assert.equal((await act('retrieve')).state, 'not_disclosed');
  await assert.rejects(publish((await act('status')).revision), { code: 'failed-precondition' });
  assert.equal((await orgs.doc(vendorOrg.id).collection('companyDecks').doc('prior').get()).get('title'), '기존 공급사 제출 자료');
  await db.doc('rifitPlatformAdmins/' + admin).update({ active: false });
  await assert.rejects(act('status'), { code: 'permission-denied' });
  await assert.rejects(app.adminDartProfile.run(request(vendor, { action: 'status', companyId: vendorOrg.id })), { code: 'permission-denied' });
  assert.ok(buyerOrg.id);
});
