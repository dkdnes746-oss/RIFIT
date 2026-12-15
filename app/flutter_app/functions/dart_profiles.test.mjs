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

test('catalog identifies a member by registration, creates independent records and never restores a withdrawal', async () => {
  const app = await import('./index.mjs');
  const db = getFirestore();
  const platform = platformAdminHandlers({ db, account: (req) => req.auth.uid, need });
  const admin = 'catalog-test-admin';
  const reader = 'catalog-test-buyer';
  const sampleId = '99887766';
  const memberCode = '11223344';
  const org = db.doc('rifitOrgs/existing-catalog-test-org');
  await db.doc('rifitPlatformAdmins/' + admin).set({ active: true });
  await org.set({ role: 'vendor', name: '다른 회원 표기명', businessRegistrationNumber: '555-55-55555' });
  const audit = statement('20260331003333', '감사보고서 (2025.12)', '20260331');
  const auditXml = `<DOCUMENT><P>일반기업회계기준</P>
    <P>2025년 1월 1일 부터 2025년 12월 31일 까지</P><P>손 익 계 산 서</P><P>(단위 : 원)</P>
    <TABLE><TR><TD>계정</TD><TD>당기</TD></TR><TR><TD>매출액</TD><TD>8000</TD></TR>
    <TR><TD>영업이익</TD><TD>0</TD></TR></TABLE></DOCUMENT>`;
  const client = {
    hasCorpCode: async (value) => [sampleId, memberCode].includes(value),
    company: async (corp_code) => ({
      corp_code, corp_name: '(주)가상동명법인',
      bizr_no: corp_code === sampleId ? '2222222222' : '5555555555', hm_url: 'www.example.invalid',
    }),
    filings: async (_, type) => type === 'F001' ? [audit] : [],
    document: async () => [auditXml],
    financials: async () => [],
  };
  const api = dartProfileHandlers({ db, platform, need, client: () => client,
    clock: () => Date.parse('2026-12-15T00:00:00Z'),
    company: async (req) => {
      need(req.auth.uid === reader, 'permission-denied', 'buyer only');
      return {};
    },
  });
  const options = { name: '가상동명법인', confirmed: true, aliases: ['가상 BPO'], identityType: 'business',
    identitySource: 'https://www.example.invalid/company' };
  const register = (data, uid = admin) =>
    api.administer(request(uid, { action: 'catalogRegister', ...options, ...data }));
  await assert.rejects(register({ corpCode: sampleId, identifier: '5555555555' }), { code: 'failed-precondition' });
  await assert.rejects(register({ corpCode: sampleId, identifier: '2222222222' }, reader), { code: 'permission-denied' });
  const matched = await register({ corpCode: memberCode, identifier: '5555555555' });
  assert.equal(matched.state, 'member_candidate');
  assert.equal(matched.candidates[0].id, org.id);
  assert.equal((await register({ corpCode: memberCode, identifier: '5555555555', memberId: org.id })).id, org.id);
  const standalone = { corpCode: sampleId, identifier: '2222222222' };
  const { id } = await register(standalone);
  assert.equal((await register(standalone)).id, id);
  assert.equal((await db.doc('rifitOrgs/' + id).get()).exists, false);
  const act = (action, data = {}) => api.administer(request(admin, { action, companyId: id, ...data }));
  const read = async () => (await api.approved(request(reader))).profiles.find(row => row.companyId === id);
  const { revision } = await act('retrieve');
  assert.equal(await read(), undefined);
  const dartRef = doc(environment.authenticatedContext(reader).firestore(), 'rifitDartCatalog/' + id);
  await assertFails(getDoc(dartRef));
  const approval = { revision, confirmed: true, financialRows: ['2025:OFS'],
    websiteEvidence: [{ confirmed: true, field: 'facilities', label: '시설 운영',
      excerpt: '건물 시설을 운영합니다.', url: 'https://www.example.invalid/facilities' }] };
  await assert.rejects(act('publish', { ...approval, websiteEvidence: [
    { ...approval.websiteEvidence[0], url: 'https://www.example.invalid.fake.invalid/wrong' },
  ] }), { code: 'invalid-argument' });
  await act('publish', approval);
  const profile = await read();
  assert.equal(profile.catalogProfile, true);
  assert.deepEqual(profile.aliases, ['가상 BPO']);
  assert.equal(profile.years[0].filing.kind, 'audit');
  assert.equal(profile.years[0].profit, 0);
  assert.equal(profile.operations[0].sourceType, 'company-website');
  assert.equal(profile.segmentStatus, 'unverified');
  await act('hide');
  assert.equal((await act('retrieve')).state, 'hidden');
  assert.equal(await read(), undefined);
  await assert.rejects(act('publish', approval), { code: 'failed-precondition' });
  await act('reopen');
  await act('publish', { ...approval, segmentsNotDisclosed: true });
  assert.equal((await read()).segmentStatus, 'not_disclosed');
});
