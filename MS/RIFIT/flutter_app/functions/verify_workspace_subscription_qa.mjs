
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc } from 'firebase/firestore';
import { getBytes, ref as storageRef } from 'firebase/storage';
import PDFDocument from 'pdfkit';
import { monthInSeoul } from './contract.mjs';
import { isLocalWorkspaceQa, subscriptionLimitsApplied, validBidSubscription } from './subscription_policy.mjs';

const projectId = 'demo-rifit-live-data-qa';
if (process.env.GCLOUD_PROJECT !== projectId || process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:58080') {
  throw new Error('이 검증은 격리된 로컬 QA Firestore에서만 실행할 수 있습니다.');
}
const localSettings = { GCLOUD_PROJECT: projectId, FUNCTIONS_EMULATOR: 'true', FIRESTORE_EMULATOR_HOST: '127.0.0.1:58080' };
assert.equal(isLocalWorkspaceQa(localSettings), true);
assert.equal(subscriptionLimitsApplied(localSettings), false);
assert.equal(subscriptionLimitsApplied({ ...localSettings, RIFIT_WORKSPACE_SUBSCRIPTION_LIMITS: 'on' }), true);
assert.equal(subscriptionLimitsApplied({ ...localSettings, GCLOUD_PROJECT: 'rifit-fb9a1' }), true);
assert.equal(subscriptionLimitsApplied({ ...localSettings, FUNCTIONS_EMULATOR: '' }), true);
assert.equal(subscriptionLimitsApplied({ GCLOUD_PROJECT: 'rifit-fb9a1', RIFIT_WORKSPACE_SUBSCRIPTION_LIMITS: 'off' }), false);
assert.equal(subscriptionLimitsApplied({ GCLOUD_PROJECT: 'other', RIFIT_WORKSPACE_SUBSCRIPTION_LIMITS: 'off' }), true);

const session = randomUUID().slice(0, 8);
const app = initializeApp({ projectId, storageBucket: projectId + '.appspot.com' });
const db = getFirestore(app);
const tests = await initializeTestEnvironment({ projectId, storage: { host: '127.0.0.1', port: 58199 } });
const orgs = db.collection('rifitOrgs');
const before = Date.now();
const expires = new Date(before + 86400000).toISOString();
async function signIn(account) {
  const email = account + '@rifit-qa.example';
  const idToken = JSON.stringify({ sub: 'qa-data-' + account, email, email_verified: true, name: 'QA ' + account });
  const response = await fetch('http://127.0.0.1:59099/identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=fake-api-key', {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ requestUri: 'http://localhost:58891', returnSecureToken: true,
      postBody: new URLSearchParams({ id_token: idToken, providerId: 'google.com' }).toString(),
    }),
  });
  assert.equal(response.status, 200);
  const body = await response.json();
  return { uid: body.localId, token: body.idToken, email };
}
async function createAccount(account, role, plan) {
  const login = await signIn(account);
  const orgId = 'qa-entitlement-' + account;
  const org = orgs.doc(orgId);
  const user = db.doc('rifitUsers/' + login.uid);
  if (!(await org.get()).exists) {
    const batch = db.batch();
    batch.create(org, { name: '권한 검수 ' + account, role,
      ...(plan == null ? {} : { plan }), ...(plan === 'paid' ? { subscriptionStatus: 'active', subscriptionExpiresAt: expires } : {}),
    });
    batch.create(org.collection('members').doc(login.uid), { access: 'admin', status: 'active' });
    batch.create(user, { orgId });
    await batch.commit();
  }
  return { ...login, orgId, org };
}
async function call(action, data = {}, user, orgId) {
  const response = await fetch('http://127.0.0.1:5001/' + projectId + '/asia-northeast3/' + action, {
    method: 'POST', headers: { 'content-type': 'application/json', ...(user ? { authorization: 'Bearer ' + user.token } : {}) },
    body: JSON.stringify({ data: { ...data, ...((orgId ?? user?.orgId) ? { workspaceOrgId: orgId ?? user.orgId } : {}) } }),
    signal: AbortSignal.timeout(15000),
  });
  return response.json();
}
async function ok(action, data, user) {
  const result = await call(action, data, user);
  assert.ok(result.result, action + ': ' + JSON.stringify(result.error));
  return result.result;
}
async function denied(action, data, user, status = 'PERMISSION_DENIED', orgId) {
  const result = await call(action, data, user, orgId);
  assert.equal(result.error?.status, status, action + ': ' + JSON.stringify(result));
}

function samplePdf() {
  return new Promise((resolve, reject) => {
    const chunks = [];
    const pdf = new PDFDocument({ info: { Title: 'Local QA only' } });
    pdf.on('data', chunk => chunks.push(chunk)); pdf.on('error', reject);
    pdf.on('end', () => resolve(Buffer.concat(chunks)));
    pdf.text('QA RFP - file access verification'); pdf.end();
  });
}

try {
  const [buyer, paidBuyer, vendor, existingLogin] = await Promise.all([
    createAccount('buyer-no-plan', 'buyer'),
    createAccount('buyer-with-plan', 'buyer', 'paid'),
    createAccount('vendor-no-plan', 'vendor'),
    signIn('paid'),
  ]);
  const existingOrgId = 'qa-private-bids-paid';
  const paidVendor = { ...existingLogin, orgId: existingOrgId, org: orgs.doc(existingOrgId) };
  const users = [buyer, paidBuyer, vendor, paidVendor];
  assert.equal(validBidSubscription((await paidVendor.org.get()).data(), before), true);
  assert.equal((await buyer.org.get()).get('plan'), undefined);
  assert.equal((await vendor.org.get()).get('plan'), undefined);
  const previousOrgs = await Promise.all(users.map(async user => (await user.org.get()).data()));
  for (const user of users) {
    const info = await ok('workspaceAccount', {}, user);
    assert.equal(info.subscriptionLimitsApplied, false, 'live callable must serve the new policy');
    assert.equal(info.platformAdmin, false);
    assert.ok(info.workspaces.some(row => row.id === user.orgId && row.status === 'active'));
  }

  const catalog = db.collection('rifitDartProfiles');
  const staging = db.batch();
  for (const [id, name, published, multiplier] of [
    ['qa-entitlement-bpo-a', 'QA 가상 운영사 A', true, 1],
    ['qa-entitlement-bpo-b', 'QA 가상 운영사 B', true, 2],
    ['qa-unpublished-company', 'QA 비공개 기업', false, 3],
  ]) {
    staging.set(catalog.doc(id), {
      name, published, data: {
        overview: { name }, operations: [{ field: 'facilities', label: '시설 운영 검수' }],
        years: [{ year: 2025, scope: 'OFS', currency: 'KRW', accounting: 'K-IFRS',
          period: { start: '2025-01-01', end: '2025-12-31' },
          sales: 42000000000 * multiplier, profit: 1100000000 * multiplier }],
      },
    });
  }
  await staging.commit();

  const approvedProfiles = await ok('listBuyerDartProfiles', {}, buyer);
  assert.ok(approvedProfiles.profiles.length > 0);
  assert.deepEqual(await ok('listBuyerDartProfiles', {}, paidBuyer), approvedProfiles);
  const quotaPath = 'quotas/' + monthInSeoul() + '-comparison';
  const full = { categories: ['물류 인력 운영', '고객 상담', '현장 인력 운영'] };
  for (const user of [buyer, paidBuyer]) {
    await db.doc(user.org.path + '/' + quotaPath).set(full);
    const companies = approvedProfiles.profiles.slice(0, 2).map(row => row.companyId);
    const comparison = await ok('authorizeDartComparison', { field: 'facilities', companies }, user);
    assert.equal(comparison.remaining, null);
    assert.equal((await ok('compareSuppliers', { category: '급여·인사 운영' }, user)).remaining, null);
    assert.deepEqual((await db.doc(user.org.path + '/' + quotaPath).get()).data(), full);
    await denied('authorizeDartComparison', { field: 'facilities', companies: ['qa-unpublished-company'] }, user);
  }
  const pdf = await samplePdf();
  const recordId = randomUUID().replaceAll('-', '');
  const file = randomUUID().replaceAll('-', '');
  await ok('uploadBuyerRfpFile', { recordId, id: file, format: 'pdf', name: 'qa-private.pdf', base64: pdf.toString('base64') }, buyer);
  const buyerFileRequest = { kind: 'buyerRfp', orgId: buyer.orgId, recordId, fileId: file };
  await denied('readWorkspaceFile', buyerFileRequest, buyer, 'NOT_FOUND');
  for (const user of [buyer, paidBuyer]) {
    const saved = await ok('saveBuyerRfp', { recordId, title: '로컬 비공개 RFP 검수',
      ids: user === buyer ? [file] : [], register: user === buyer }, user);
    assert.equal(saved.record.visibility, 'private');
  }
  const downloadedRfp = await ok('readWorkspaceFile', buyerFileRequest, buyer);
  assert.deepEqual(Buffer.from(downloadedRfp.base64, 'base64'), pdf);
  await denied('readWorkspaceFile', buyerFileRequest, paidBuyer, 'PERMISSION_DENIED', buyer.orgId);
  await denied('readWorkspaceFile', buyerFileRequest, vendor);
  await denied('readWorkspaceFile', buyerFileRequest, undefined, 'UNAUTHENTICATED');
  await ok('requestPaidService', { service: 'consulting' }, buyer);
  assert.equal((await db.doc(buyer.org.path + '/serviceRequests/consulting').get()).get('status'), 'received');

  const market = db.collection('rifitPrivateBidNotices');
  const sourceRows = await market.where('source', '==', 'private-bpo-csv').get();
  const held = sourceRows.docs.find(row => row.get('agency') === '대동기어' && row.get('approvalStatus') === 'pending');
  const heldIds = new Set(sourceRows.docs.filter(row => row.get('approvalStatus') === 'pending').map(row => row.id));
  assert.ok(held);
  assert.equal(heldIds.size, 28);
  let approvedIds;
  const documentIds = [];
  for (const user of [vendor, paidVendor]) {
    const active = await ok('listVendorBids', { kind: 'private', status: 'active' }, user);
    const past = await ok('listVendorBids', { kind: 'private', status: 'closed' }, user);
    assert.equal(active.access, 'allowed');
    const notices = [...active.notices, ...past.notices];
    const imported = notices.filter(row => row.source === 'private-bpo-csv');
    assert.equal(imported.length, 10);
    assert.ok(notices.every(row => !heldIds.has(row.id)));
    const ids = imported.map(row => row.id).sort();
    if (approvedIds == null) approvedIds = ids;
    else assert.deepEqual(ids, approvedIds);
    const card = past.notices.find(row => row.agency === 'KB국민카드');
    assert.ok(card && ['registrationClosed', 'closed'].includes(card.status));
    assert.equal((await ok('getVendorBid', { kind: 'private', id: card.id }, user)).notice.id, card.id);
    assert.deepEqual((await ok('listVendorBids', { kind: 'private', search: '대동기어' }, user)).notices, []);
    const firstReview = await ok('listVendorBids', { kind: 'private', status: 'review' }, user);
    assert.ok(firstReview.next, 'The 28 review entries should paginate.');
    const lastReview = await ok('listVendorBids', { kind: 'private', status: 'review', cursor: firstReview.next }, user);
    const listedReview = [...firstReview.notices, ...lastReview.notices];
    assert.deepEqual(new Set(listedReview.map(row => row.id)), heldIds);
    assert.ok(listedReview.every(row => row.status === 'review' && row.research.nextDeadlineAt === null));
    const reviewSearch = await ok('listVendorBids', { kind: 'private', status: 'review', search: '대동기어' }, user);
    assert.deepEqual(reviewSearch.notices.map(row => row.id), [held.id]);
    const reviewDetail = await ok('getVendorBid', { kind: 'private', id: held.id }, user);
    assert.equal(reviewDetail.notice.status, 'review');
    assert.ok(reviewDetail.notice.research.reviewReasons.includes('공고 본문 비공개'));
    assert.deepEqual(reviewDetail.notice.attachments, []);
    await denied('downloadVendorBidAttachment', { kind: 'private', id: held.id, fileId: 'original' }, user, 'NOT_FOUND');

    const receipts = user.org.collection('privateBidAlerts');
    const receiptCount = (await receipts.get()).size;
    const prefs = db.doc(user.org.path + '/settings/alerts');
    const previousPrefs = (await prefs.get()).data();
    try {
      assert.deepEqual((await ok('vendorBidInterests', { fields: ['시설관리', '컨택센터'] }, user)).fields, ['시설관리', '컨택센터']);
      await ok('setAlert', { kind: 'private', enabled: true }, user);
      assert.ok((await prefs.get()).get('kinds').includes('private'));
      const alerts = await ok('listVendorBidAlerts', {}, user);
      assert.ok(alerts.notices.every(row => !heldIds.has(row.id)));
      assert.equal((await receipts.get()).size, receiptCount);
    } finally {
      if (previousPrefs) await prefs.set(previousPrefs);
      else await prefs.delete();
    }
    const archive = await ok('createManualArchive', { title: 'QA 입찰 서류함' }, user);
    await ok('updateRequirement', {
      archiveId: archive.id, requirement: { id: 'proof', title: '실적 확인', status: 'complete' },
    }, user);
    assert.equal((await db.doc(user.org.path + '/archives/' + archive.id).get()).get('requirements')[0].status, 'complete');
    user.archiveId = archive.id;
    const archiveUpload = await ok('archivePdf', { archiveId: archive.id, name: 'qa-workspace.pdf',
      kind: 'proposal', workspace: true, base64: pdf.toString('base64') }, user);
    const archiveFileRequest = { kind: 'archive', orgId: user.orgId, recordId: archive.id,
      fileId: archiveUpload.file.path.split('/').at(-1) };
    const archiveDownload = await ok('readWorkspaceFile', archiveFileRequest, user);
    assert.deepEqual(Buffer.from(archiveDownload.base64, 'base64'), pdf);
    await denied('readWorkspaceFile', archiveFileRequest, buyer);
    await denied('readWorkspaceFile', archiveFileRequest, user === vendor ? paidVendor : vendor);
    const access = await ok('companyDeckStatus', {}, user);
    assert.equal(access.allowed, true);
    assert.equal(access.paid, user === paidVendor);
    assert.equal(access.ai, false);
    const requestId = 'qa-deck-' + session + '-' + user.orgId;
    const draft = await ok('createManualCompanyDeck', { requestId,
      answers: { companyName: '검수 운영사', services: '물류 입고 검수', region: '서울', operations: '현장별 체크리스트' },
    }, user);
    assert.ok([5, 6].includes(draft.slides.length));
    assert.equal((await ok('openCompanyDeck', { id: draft.id }, user)).id, draft.id);
    const saved = await ok('saveCompanyDeck', { id: draft.id, revision: draft.revision, slides: draft.slides }, user);
    for (const format of ['pptx', 'pdf']) {
      const file = await ok('downloadCompanyDeck', { id: saved.id, revision: saved.revision, format }, user);
      assert.ok(file.name.endsWith('.' + format));
      const bytes = Buffer.from(file.base64, 'base64');
      assert.ok(bytes.subarray(0, 4).toString().startsWith(format === 'pdf' ? '%PDF' : 'PK'));
    }
    documentIds.push(saved.id);
  }

  await denied('listVendorBids', { kind: 'private', status: 'review' }, undefined, 'UNAUTHENTICATED');
  await denied('getVendorBid', { kind: 'private', id: held.id }, buyer);
  await denied('getVendorBid', { kind: 'private', id: held.id }, undefined, 'UNAUTHENTICATED');
  await denied('listVendorBids', { kind: 'private' }, buyer);
  await denied('listBuyerDartProfiles', {}, vendor);
  await denied('uploadBuyerRfpFile', { recordId, id: file, format: 'pdf' }, vendor);
  await denied('saveBuyerRfp', { recordId, title: '접근 차단' }, paidBuyer, 'PERMISSION_DENIED', buyer.orgId);
  await denied('openCompanyDeck', { id: documentIds[0] }, paidVendor, 'PERMISSION_DENIED', vendor.orgId);
  await denied('openCompanyDeck', { id: documentIds[0] }, paidVendor, 'NOT_FOUND');
  await denied('companyDeckStatus', {}, buyer);
  await denied('platformAdminOverview', {}, vendor);
  const paths = {
    rfp: buyer.org.path + '/buyerRfps/' + recordId,
    archive: vendor.org.path + '/archives/' + vendor.archiveId,
    deck: vendor.org.path + '/companyDecks/' + documentIds[0],
  };
  const testFirestore = (user) => (user ? tests.authenticatedContext(user.uid) : tests.unauthenticatedContext()).firestore();
  for (const [user, path] of [[paidBuyer, paths.rfp], [vendor, paths.rfp], [paidVendor, paths.archive],
    [paidVendor, paths.deck], [null, paths.rfp], [null, paths.archive], [vendor, held.ref.path]]) {
    await assertFails(getDoc(doc(testFirestore(user), path)));
  }
  assert.equal((await getDoc(doc(testFirestore(buyer), paths.rfp))).exists(), true);
  assert.equal((await getDoc(doc(testFirestore(vendor), paths.archive))).exists(), true);
  const bucket = 'gs://' + projectId + '.appspot.com';
  const object = paths.rfp + '/' + file;
  await assertFails(getBytes(storageRef(tests.authenticatedContext(buyer.uid).storage(bucket), object)));
  await assertFails(getBytes(storageRef(tests.authenticatedContext(paidBuyer.uid).storage(bucket), object)));
  await assertFails(getBytes(storageRef(tests.unauthenticatedContext().storage(bucket), object)));
  assert.deepEqual(await Promise.all(users.map(async user => (await user.org.get()).data())), previousOrgs);
  console.log(JSON.stringify({ buyerProfiles: approvedProfiles.profiles.length, approvedPrivateNotices: approvedIds.length,
    researchNoticesListedForSuppliers: heldIds.size, noPlanAndPaidSameRole: true, comparisonQuotaUnchanged: true,
    privateRfpAndFileAccess: true, privateWorkspace: true, companyDeckPptxAndPdf: true,
    alertsSettingsOnly: true, roleAndMembershipDenied: true, organizationPlansUnchanged: true, aiProviderConnected: false }));
} finally {
  await tests.cleanup();
  await deleteApp(app);
}
