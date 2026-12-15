import assert from 'node:assert/strict';
import { after, test } from 'node:test';

import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, getApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { doc, getDoc, setDoc } from 'firebase/firestore';
import { getBytes, ref } from 'firebase/storage';
import { HttpsError } from 'firebase-functions/v2/https';

import { companyDeckHandlers } from './company_deck.mjs';
import { extractDeckSource, exportCompanyDeck } from './company_deck_documents.mjs';
import { platformAdminHandlers } from './platform_admin.mjs';

const projectId = 'demo-rifit-rules';
const login = (uid) => ({ uid, token: {
  firebase: { sign_in_provider: 'google.com' }, email_verified: true,
  email: 'same-address@example.invalid',
} });
const miss = { code: 'permission-denied' };
const need = (condition, code, message) => {
  if (!condition) throw new HttpsError(code, message);
};
let api;
let environment;
after(async () => {
  if (environment) await environment.cleanup();
  if (api) await deleteApp(getApp());
});

test('platform account is separate from company admins, with private test workspaces and metadata only', async () => {
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST && process.env.FIREBASE_STORAGE_EMULATOR_HOST);
  process.env.FIREBASE_CONFIG = JSON.stringify({ projectId, storageBucket: `${projectId}.appspot.com` });
  api = await import('./index.mjs');
  const db = getFirestore();
  environment = await initializeTestEnvironment({ projectId });
  const member = login('platform-qa-company-admin');
  const admin = login('platform-qa-admin');
  const otherAdmin = login('platform-qa-other-admin');
  const grants = db.collection('rifitPlatformAdmins');
  const original = await api.createWorkspace.run({ auth: member, data: { name: '고객 기업 QA', role: 'vendor' } });
  const originalOrg = db.doc('rifitOrgs/' + original.id);
  const privateContent = '고객 원문과 미공개 내용 QA_SECRET';
  const realDocId = 'platform-qa-customer-document';
  await originalOrg.collection('companyDecks').doc(realDocId).set({
    title: privateContent, slides: [{ title: privateContent, body: privateContent }],
  });
  await originalOrg.collection('companyDeckUsage').doc('2026-12').set({ successes: 4 });
  await originalOrg.collection('companyDeckGenerationJobs').doc('legacy-failure').set({
    status: 'failed', failedAt: new Date(),
  });
  const ordinary = environment.authenticatedContext(member.uid);
  const grantPath = 'rifitPlatformAdmins/' + member.uid;
  await assertFails(setDoc(doc(ordinary.firestore(), grantPath), { active: true }));
  const acting = (auth, data = {}) => ({ auth, data });
  assert.equal((await api.workspaceAccount.run(acting(member))).platformAdmin, false);
  await assert.rejects(api.platformAdminOverview.run(acting(member)), miss);
  await assert.rejects(api.platformAdminCompany.run(acting(member, { companyId: original.id })), miss);
  await assert.rejects(api.startPlatformInspection.run(acting(member, { role: 'vendor', plan: 'paid' })), miss);
  await grants.doc(admin.uid).set({ active: true });
  await grants.doc(otherAdmin.uid).set({ active: true });
  assert.equal((await api.workspaceAccount.run(acting(admin))).platformAdmin, true);
  const customer = await api.platformAdminCompany.run(acting(admin, { companyId: original.id }));
  assert.equal(customer.successfulGenerations, 4);
  assert.equal(customer.savedDecks, 1);
  assert.equal(customer.deckEvents[0].reason, null);
  assert.equal(JSON.stringify(customer).includes(privateContent), false);
  await assert.rejects(api.openCompanyDeck.run(acting(admin, {
    workspaceOrgId: original.id, id: realDocId,
  })), miss);

  const start = (auth, role, plan) => api.startPlatformInspection.run(acting(auth, { role, plan }));
  const [vendor, free, buyer, other] = [
    await start(admin, 'vendor', 'paid'), await start(admin, 'vendor', 'free'),
    await start(admin, 'buyer', 'paid'), await start(otherAdmin, 'vendor', 'paid'),
  ];
  assert.equal(new Set([vendor.id, free.id, buyer.id, other.id]).size, 4);
  const own = environment.authenticatedContext(admin.uid, { firebase: { sign_in_provider: 'google.com' } });
  const scope = (entry, data = {}, auth = admin) => acting(auth, { inspectionOrgId: entry.id, ...data });
  const orgPath = (entry) => 'rifitInspectionOrgs/' + entry.id;
  await assertSucceeds(getDoc(doc(own.firestore(), orgPath(vendor))));
  await assertFails(getDoc(doc(own.firestore(), orgPath(other))));
  await assertFails(getDoc(doc(own.firestore(), originalOrg.path + '/companyDecks/' + realDocId)));
  await assert.rejects(api.platformInspectionAccount.run(scope(vendor, {}, otherAdmin)), miss);
  await assert.rejects(api.platformInspectionAccount.run(scope(vendor, {}, member)), miss);
  await assert.rejects(api.platformInspectionAccount.run(scope(vendor, { workspaceOrgId: original.id })),
    { code: 'invalid-argument' });
  const companyList = await api.platformAdminOverview.run(acting(admin, { role: 'vendor' }));
  assert.ok(companyList.companies.some((row) => row.id === original.id));
  assert.ok(companyList.companies.every((row) => row.id !== vendor.id));
  assert.equal((await api.workspaceAccount.run(acting(admin))).workspaces.length, 0);
  const privateCatalog = await api.listVendorBids.run(scope(vendor, { kind: 'private' }));
  assert.equal(privateCatalog.notices[0].id, 'inspection-private-logistics');
  assert.equal((await api.listVendorBids.run(scope(free, { kind: 'private' }))).access, 'subscription');
  await api.createArchive.run(scope(vendor, { bidId: 'inspection-logistics', workspace: true }));
  assert.ok((await db.doc(orgPath(vendor) + '/archives/inspection-logistics').get()).exists);
  await assert.rejects(api.publishRfp.run(scope(buyer)), miss);
  await assert.rejects(api.requestPaidService.run(scope(buyer)), miss);
  await assert.rejects(api.setAlert.run(scope(vendor)), miss);
  await assert.rejects(api.createInvite.run(scope(vendor)), miss);

  const recordId = 'a'.repeat(32);
  const fileId = 'b'.repeat(32);
  const pdf = Buffer.from('%PDF-1.4\n검증용');
  await api.uploadBuyerRfpFile.run(scope(buyer, {
    recordId, id: fileId, name: '기능 점검.pdf', format: 'pdf', base64: pdf.toString('base64'),
  }));
  await api.saveBuyerRfp.run(scope(buyer, { recordId, ids: [fileId], title: '점검 초안', register: true }));
  const filePath = orgPath(buyer) + '/buyerRfps/' + recordId + '/' + fileId;
  const object = (context) => ref(context.storage(`gs://${projectId}.appspot.com`), filePath);
  await assertSucceeds(getBytes(object(own)));
  await assertFails(getBytes(object(ordinary)));
  assert.equal((await db.doc('rifitOrgs/' + buyer.id + '/buyerRfps/' + recordId).get()).exists, false);

  const platform = platformAdminHandlers({ db, account: (req) => req.auth.uid, need });
  const sandboxDeck = companyDeckHandlers({
    db, company: platform.resolveInspection, need,
    aiAvailable: () => true, chooseDirection: async () => ({ focus: 'services', order: [0] }),
    extract: extractDeckSource, exportFile: exportCompanyDeck,
  });
  const requestId = 'platform-inspection-deck';
  const created = await sandboxDeck.generate(scope(vendor, {
    requestId, answers: { companyName: '점검용 회사', services: '가상 물류 운영' },
  }));
  assert.equal(created.source, 'ai');
  assert.equal(created.slides.length, 5);
  const slides = [...created.slides];
  slides[1] = { title: '점검 편집 제목', body: '점검 편집 본문' };
  await api.saveCompanyDeck.run(scope(vendor, { id: requestId, revision: 1, slides }));
  for (const format of ['pptx', 'pdf']) {
    const file = await api.downloadCompanyDeck.run(scope(vendor, { id: requestId, format, revision: 2 }));
    const result = await extractDeckSource(file.name, Buffer.from(file.base64, 'base64'));
    assert.match(result.text, /점검 편집 본문/);
  }
  assert.equal((await db.collection(orgPath(vendor) + '/companyDeckExportJobs').get()).size, 2);
  assert.equal((await originalOrg.collection('companyDeckUsage').doc('2026-12').get()).get('successes'), 4);
  assert.equal((await db.collection('rifitOrgs').doc(vendor.id).get()).exists, false);
  await assert.rejects(api.openCompanyDeck.run(scope(vendor, { id: realDocId })), { code: 'not-found' });
  await assert.rejects(api.openCompanyDeck.run(scope(free, { id: requestId })), miss);

  await grants.doc(admin.uid).update({ active: false });
  assert.equal((await api.workspaceAccount.run(acting(admin))).platformAdmin, false);
  await assert.rejects(api.platformAdminOverview.run(acting(admin)), miss);
  await assert.rejects(api.platformInspectionAccount.run(scope(vendor)), miss);
  await assert.rejects(api.downloadCompanyDeck.run(scope(vendor, { id: requestId, format: 'pdf', revision: 2 })), miss);
  await assertFails(getDoc(doc(own.firestore(), orgPath(vendor))));
  await assertFails(getBytes(object(own)));
});
