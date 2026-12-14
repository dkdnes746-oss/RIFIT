import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { after, before, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, setDoc } from 'firebase/firestore';
import { getBytes, ref, uploadBytes } from 'firebase/storage';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { FieldPath, getFirestore as adminFirestore } from 'firebase-admin/firestore';
import { getStorage as adminStorage } from 'firebase-admin/storage';
import { buyerRfpHandlers, decodeBuyerRfpFile } from './buyer_rfp.mjs';
import { parseNotice, recordNuriBids, recordPublicBids } from './public_bids.mjs';
import { vendorBidHandlers } from './vendor_bids.mjs';
import { digest } from './contract.mjs';

let environment;
const projectId = 'demo-rifit-rules';
const owner = 'alpha-owner';
const outsider = 'beta-user';
const teammate = 'alpha-teammate';
const file = 'rifitOrgs/alpha/archives/procurement/first-file';
const buyer = 'buyer-member';
const buyerTeam = 'buyer-teammate';

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    firestore: { rules: await readFile(new URL('../firestore.rules', import.meta.url), 'utf8') },
    storage: { rules: await readFile(new URL('../storage.rules', import.meta.url), 'utf8') },
  });
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all([
      setDoc(doc(db, 'rifitBids/public'), { kind: 'public', title: 'Example public bid' }),
      setDoc(doc(db, 'rifitUsers/' + owner), { orgId: 'alpha' }),
      setDoc(doc(db, 'rifitOrgs/alpha'), { plan: 'free', role: 'vendor' }),
      setDoc(doc(db, 'rifitOrgs/alpha/members/' + owner), { access: 'admin' }),
      setDoc(doc(db, 'rifitOrgs/alpha/members/' + teammate), { access: 'member' }),
      setDoc(doc(db, 'rifitOrgs/alpha/archives/procurement'), { title: 'Private proposal' }),
      setDoc(doc(db, 'rifitOrgs/alpha/archives/procurement/files/first-file'), { path: file }),
      setDoc(doc(db, 'rifitOrgs/buyer-firm'), { role: 'buyer' }),
      setDoc(doc(db, 'rifitOrgs/buyer-firm/members/' + buyer), { access: 'admin' }),
      setDoc(doc(db, 'rifitOrgs/buyer-firm/members/' + buyerTeam), { access: 'member' }),
    ]);
    await uploadBytes(ref(context.storage(), file), new Uint8Array([1, 2, 3]));
  });
});

after(async () => { if (environment) await environment.cleanup(); });

test('pending supplier membership cannot read company documents or private files', async () => {
  const uid = 'pending-workspace-member';
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'rifitOrgs/alpha/members/' + uid),
      { access: 'member', status: 'pending' });
  });
  const member = environment.authenticatedContext(uid);
  await assertFails(getDoc(doc(member.firestore(), 'rifitOrgs/alpha')));
  await assertFails(getDoc(doc(member.firestore(), 'rifitOrgs/alpha/archives/procurement')));
  await assertFails(getBytes(ref(member.storage(), file)));
});

test('verified account enrolls once and invites are scoped, one-time and time-limited', async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST);
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  const api = await import('./index.mjs');
  const db = adminFirestore();
  const auth = (uid, verified = true) => ({
    uid,
    token: { firebase: { sign_in_provider: 'google.com' }, email_verified: verified },
  });
  const register = { name: 'QA Equal Name', role: 'buyer' };
  const ownerAuth = auth('workspace-account-owner');
  const memberAuth = auth('workspace-account-invitee');
  const pendingAuth = auth('workspace-account-pending');

  await assert.rejects(api.createWorkspace.run({ auth: auth('workspace-unverified', false), data: register }),
    { code: 'failed-precondition' });
  const initial = await api.createWorkspace.run({ auth: ownerAuth, data: register });
  await assert.rejects(api.createWorkspace.run({ auth: ownerAuth, data: register }),
    { code: 'already-exists' });
  const supplier = await api.createWorkspace.run({
    auth: auth('workspace-account-supplier'), data: { ...register, role: 'vendor' },
  });
  const first = await api.createInvite.run({ auth: ownerAuth, data: {} });
  assert.deepEqual(await api.inspectWorkspaceInvite.run({ auth: memberAuth, data: first }),
    { name: register.name, role: 'buyer' });
  assert.deepEqual((await api.workspaceAccount.run({ auth: memberAuth, data: {} })).workspaces, []);
  await api.joinWorkspace.run({ auth: memberAuth, data: { ...first, role: 'vendor' } });
  await assert.rejects(api.joinWorkspace.run({ auth: memberAuth, data: first }), { code: 'failed-precondition' });
  const duplicate = await api.createInvite.run({ auth: ownerAuth, data: {} });
  await assert.rejects(api.joinWorkspace.run({ auth: memberAuth, data: duplicate }), { code: 'already-exists' });

  const other = await api.createInvite.run({ auth: auth('workspace-account-supplier'), data: {} });
  await assert.rejects(api.selectWorkspace.run({ auth: memberAuth, data: { id: supplier.id } }),
    { code: 'permission-denied' });
  await api.joinWorkspace.run({ auth: memberAuth, data: other });
  const state = await api.workspaceAccount.run({ auth: memberAuth, data: {} });
  assert.deepEqual(state.workspaces.map(({ role, status }) => [role, status]), [
    ['buyer', 'active'], ['vendor', 'active'],
  ]);
  await api.selectWorkspace.run({ auth: memberAuth, data: { id: supplier.id } });
  const profile = await db.doc('rifitUsers/' + memberAuth.uid).get();
  assert.equal(profile.get('orgId'), initial.id);
  await api.listVendorBids.run({ auth: memberAuth, data: { workspaceOrgId: supplier.id, kind: 'public' } });
  await assert.rejects(api.listVendorBids.run({
    auth: memberAuth, data: { workspaceOrgId: initial.id, kind: 'public' },
  }), { code: 'permission-denied' });
  await assert.rejects(api.createInvite.run({
    auth: memberAuth, data: { workspaceOrgId: supplier.id },
  }), { code: 'permission-denied' });

  await db.doc('rifitUsers/' + pendingAuth.uid).set({ orgId: supplier.id });
  await db.doc('rifitOrgs/' + supplier.id + '/members/' + pendingAuth.uid)
    .set({ access: 'member', status: 'pending' });
  const pending = await api.workspaceAccount.run({ auth: pendingAuth, data: {} });
  assert.equal(pending.workspaces[0].status, 'pending');
  await assert.rejects(api.selectWorkspace.run({ auth: pendingAuth, data: { id: supplier.id } }),
    { code: 'permission-denied' });
  await assert.rejects(api.listVendorBids.run({ auth: pendingAuth, data: { kind: 'public' } }),
    { code: 'permission-denied' });

  const code = 'QAEXPIRED';
  await db.doc('rifitInvites/' + digest(code)).set({ orgId: initial.id, expires: Date.now() - 1000 });
  await assert.rejects(api.inspectWorkspaceInvite.run({ auth: memberAuth, data: { code } }), /만료된 초대/);
  await assert.rejects(api.joinWorkspace.run({ auth: memberAuth, data: { code } }), /만료된 초대/);
});

test('public bids are readable and all direct client writes are blocked', async () => {
  const guest = environment.unauthenticatedContext().firestore();
  const signedIn = environment.authenticatedContext(owner).firestore();
  await assertSucceeds(getDoc(doc(guest, 'rifitBids/public')));
  await assertFails(setDoc(doc(signedIn, 'rifitBids/forged'), { title: 'Invalid direct write' }));
  await assertFails(setDoc(doc(signedIn, 'rifitOrgs/alpha'), { plan: 'paid' }));
});

test('workspace membership gates list, archive, and private documents', async () => {
  const member = environment.authenticatedContext(owner);
  const nonMember = environment.authenticatedContext(outsider);
  const guest = environment.unauthenticatedContext();
  const archive = 'rifitOrgs/alpha/archives/procurement';
  await assertSucceeds(getDoc(doc(member.firestore(), archive)));
  await assertSucceeds(getDocs(collection(member.firestore(), 'rifitOrgs/alpha/archives')));
  await assertFails(getDoc(doc(nonMember.firestore(), archive)));
  await assertFails(getDoc(doc(guest.firestore(), archive)));
  await assertFails(setDoc(doc(nonMember.firestore(), 'rifitOrgs/alpha/members/' + outsider), { access: 'admin' }));
  await assertSucceeds(getBytes(ref(member.storage(), file)));
  await assertFails(getBytes(ref(nonMember.storage(), file)));
  await assertFails(getBytes(ref(guest.storage(), file)));
  await assertFails(uploadBytes(ref(member.storage(), file + '-forged'), new Uint8Array([0])));

  await environment.withSecurityRulesDisabled(async (context) => {
    await deleteDoc(doc(context.firestore(), 'rifitOrgs/alpha/members/' + owner));
  });
  const current = environment.authenticatedContext(teammate);
  await assertFails(getDoc(doc(member.firestore(), archive)));
  await assertFails(getBytes(ref(member.storage(), file)));
  await assertSucceeds(getDoc(doc(current.firestore(), archive)));
  await assertSucceeds(getBytes(ref(current.storage(), file)));
});

test('buyer RFP files are format-checked', async () => {
  for (const format of ['pdf', 'docx', 'xlsx']) {
    const bytes = await readFile(new URL('../assets/rfp/review-example.' + format, import.meta.url));
    const encoded = bytes.toString('base64');
    assert.ok(decodeBuyerRfpFile(format, encoded));
    assert.equal(decodeBuyerRfpFile(format === 'pdf' ? 'docx' : 'pdf', encoded), null);
  }
});

test('buyer RFP upload, private commit, retry and access rules are consistent', async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost):\d+$/);
  assert.match(process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost):\d+$/);
  const app = initializeApp({ projectId, storageBucket: projectId + '.appspot.com' }, 'rfp-test');
  try {
    const db = adminFirestore(app);
    const bucket = adminStorage(app).bucket();
    const org = db.doc('rifitOrgs/buyer-firm');
    const need = (test, code, message) => {
      if (!test) throw Object.assign(new Error(message), { code });
    };
    const handlers = buyerRfpHandlers({
      db, bucket: () => bucket, need,
      text: (value) => value.trim(),
      company: async (request, role) => {
        need(request.auth?.uid === buyer && role === 'buyer', 'permission-denied', 'Unauthorized');
        return { org, uid: buyer };
      },
    });
    const recordId = '1'.repeat(32);
    const id = '2'.repeat(32);
    const secondId = '3'.repeat(32);
    const docPath = org.path + '/buyerRfps/' + recordId;
    const objectPath = docPath + '/' + id;
    const member = environment.authenticatedContext(buyerTeam);
    const outside = environment.authenticatedContext(outsider);
    const vendor = environment.authenticatedContext(teammate);
    const guest = environment.unauthenticatedContext();
    const objectRef = (context, path) => ref(context.storage('gs://' + bucket.name), path);
    const request = (data) => ({ auth: { uid: buyer }, data: { recordId, ...data } });
    const payload = Buffer.from('%PDF-1.7\nexample').toString('base64');

    const uploadData = { id, format: 'pdf', name: 'RFP 원문.pdf', base64: payload };
    await assert.rejects(handlers.upload({ data: { recordId, ...uploadData } }), { code: 'permission-denied' });
    await handlers.upload(request(uploadData));
    await handlers.upload(request(uploadData));
    assert.equal((await bucket.file(objectPath).exists())[0], true);
    await assertFails(getBytes(objectRef(member, objectPath)));
    await assert.rejects(handlers.save(request({ title: 'Sample RFP', ids: [], register: true })),
      { code: 'invalid-argument' });
    const { record: draft } = await handlers.save(request({ title: 'Sample RFP', ids: [id], register: false }));
    assert.equal(draft.registeredAt, null);
    assert.equal(draft.visibility, 'private');
    await assertSucceeds(getBytes(objectRef(member, objectPath)));
    await handlers.upload(request({ ...uploadData, id: secondId, name: '교체 자료.pdf' }));
    const { record: updated } = await handlers.save(request({
      title: 'Sample RFP updated', version: draft.version, ids: [secondId], register: false,
    }));
    await assertFails(getBytes(objectRef(member, objectPath)));
    await assert.rejects(handlers.upload(request(uploadData)), { code: 'failed-precondition' });
    await assert.rejects(handlers.save(request({
      title: 'Stale draft', version: draft.version, ids: [secondId], register: true,
    })), { code: 'aborted' });
    const commit = request({
      title: 'Sample RFP updated', version: updated.version, ids: [secondId], register: true,
    });
    const { record: saved } = await handlers.save(commit);
    assert.ok(saved.registeredAt);
    assert.equal((await handlers.save(commit)).record.version, saved.version);
    assert.equal((await assertSucceeds(getDoc(doc(member.firestore(), docPath)))).data().visibility, 'private');
    await assertSucceeds(getDocs(collection(member.firestore(), org.path + '/buyerRfps')));
    await assertFails(setDoc(doc(member.firestore(), docPath), { visibility: 'public' }));
    for (const context of [outside, vendor, guest]) {
      await assertFails(getDoc(doc(context.firestore(), docPath)));
      await assertFails(getBytes(objectRef(context, docPath + '/' + secondId)));
    }
    await assertSucceeds(getBytes(objectRef(member, docPath + '/' + secondId)));
    await db.doc(org.path + '/members/' + buyerTeam).delete();
    await assertFails(getDoc(doc(member.firestore(), docPath)));
    await assertFails(getBytes(objectRef(member, docPath + '/' + secondId)));
    assert.equal((await db.collection('rifitBids').where('kind', '==', 'private').get()).size, 0);
  } finally {
    await deleteApp(app);
  }
});

test('vendor callables gate all private surfaces and create one alert per approved notice', async () => {
  const app = initializeApp({ projectId, storageBucket: projectId + '.appspot.com' }, 'vendor-bid-test');
  try {
    const db = adminFirestore(app);
    const bucket = adminStorage(app).bucket();
    let now = Date.parse('2026-12-10T09:00:00.000Z');
    const after = '2026-12-10T12:00:00.000Z';
    const future = '2026-12-25T09:00:00.000Z';
    const privatePath = 'rifitPrivateBidNotices/approved';
    const filePath = privatePath + '/rfp';
    const regularOrg = db.doc('rifitOrgs/vendor-free');
    const paidOrg = db.doc('rifitOrgs/vendor-paid');
    const buyerOrg = db.doc('rifitOrgs/vendor-test-buyer');
    const need = (condition, code, message) => {
      if (!condition) throw Object.assign(new Error(message), { code });
    };
    const nuriFileUrl = 'https://www.g2b.go.kr/pn/pnp/pnpe/UntyAtchFile/downloadFile.do?fileSeq=1';
    let nuriDownloads = 0;
    const handlers = vendorBidHandlers({
      db, need, clock: () => now, documentId: FieldPath.documentId(), bucket: () => bucket,
      fetcher: async (url) => {
        assert.equal(url, nuriFileUrl);
        nuriDownloads++;
        return new Response('%PDF-1.7\nNuri sample', { headers: { 'Content-Type': 'application/pdf' } });
      },
      company: async (request, role) => {
        const user = request.auth?.uid;
        need(user, 'unauthenticated', 'Login required');
        const org = db.doc('rifitOrgs/' + user);
        const data = (await org.get()).data();
        need(data?.role === role && (await org.collection('members').doc(user).get()).exists,
          'permission-denied', 'Vendor membership required');
        return { org, data, uid: user };
      },
    });
    for (const [org, data] of [
      [regularOrg, { plan: 'free', role: 'vendor' }],
      [paidOrg, { plan: 'paid', role: 'vendor', subscriptionStartedAt: '2026-12-09T09:00:00.000Z', subscriptionExpiresAt: future }],
      [buyerOrg, { plan: 'paid', role: 'buyer', subscriptionExpiresAt: future }],
    ]) {
      await org.set(data);
      await org.collection('members').doc(org.id).set({ access: 'admin' });
    }
    const meta = db.doc('rifitSystem/publicBidFeed');
    await meta.set({ status: 'ready', lastSuccessAt: new Date(now).toISOString() });
    await db.doc('rifitBids/vendor-public').set({
      kind: 'public', title: '공공 검수 업무위탁', agency: '예시 공공기관',
      field: '물류 운영', deadline: future, sourceUrl: 'https://www.g2b.go.kr/test/notice',
    });
    const legacyPrivate = db.doc('rifitBids/legacy-private');
    await legacyPrivate.set({ kind: 'private', title: 'LEGACY-PRIVATE', deadline: future });
    const request = (org, data = {}) => ({ auth: org ? { uid: org.id } : undefined, data });
    const readPrivate = { kind: 'private', id: 'approved', fileId: 'rfp' };
    const guest = environment.unauthenticatedContext();
    const paidClient = environment.authenticatedContext(paidOrg.id);

    await handlers.interests(request(paidOrg, { fields: ['물류 운영'] }));
    const approval = {
      title: '샘플 private 물류', agency: '가상 발주기업', field: '물류 운영', engagement: '도급',
      visibility: 'refit-public', approvalStatus: 'approved', audience: 'subscribers',
      publishedAt: after, deadline: future, attachments: [{ id: 'rfp', name: '공고 원문.pdf', original: true }],
    };
    await Promise.all([
      db.doc(privatePath).set(approval),
      db.doc('rifitPrivateBidNotices/draft').set({ ...approval, title: 'DRAFT', approvalStatus: 'draft' }),
      db.doc('rifitPrivateBidNotices/invited').set({ ...approval, title: 'INVITED', invitedVendorIds: ['someone'] }),
      db.doc('rifitPrivateBidNotices/hidden').set({ ...approval, title: 'HIDDEN', visibility: 'private' }),
      db.doc('rifitPrivateBidNotices/other-field').set({ ...approval, title: '다른 분야', field: '컨택센터' }),
      db.doc('rifitPrivateBidNotices/prior').set({ ...approval, title: '이전 공고', publishedAt: '2026-12-10T08:00:00.000Z' }),
      bucket.file(filePath).save(Buffer.from('%PDF-1.7\nexample')),
    ]);
    now = Date.parse('2026-12-10T13:00:00.000Z');

    assert.deepEqual((await handlers.list(request(regularOrg))).notices.map((bid) => bid.id), ['vendor-public']);
    assert.equal((await handlers.detail(request(regularOrg, { id: 'vendor-public' }))).notice.sourceUrl,
      'https://www.g2b.go.kr/test/notice');
    const amended = db.doc('rifitBids/vendor-amended');
    const correctedDeadline = '2026-12-24T11:00:00.000Z';
    await amended.set({
      kind: 'public', title: '공공 정정 시험 공고', agency: '예시 공공기관',
      field: '물류 운영', deadline: correctedDeadline, submissionDeadline: correctedDeadline,
      previousSubmissionDeadline: after, changeNotice: '마감일 변경',
      sourceUrl: 'https://www.g2b.go.kr/test/amended',
    });
    for (const [sort, expected] of [
      ['earliest', ['vendor-amended', 'vendor-public']],
      ['latest', ['vendor-public', 'vendor-amended']],
    ]) {
      const sorted = (await handlers.list(request(regularOrg, { sort }))).notices;
      assert.deepEqual(sorted.map((bid) => bid.id), expected);
      assert.equal(sorted.find((bid) => bid.id === 'vendor-public').correction, false);
      assert.equal(sorted.find((bid) => bid.id === 'vendor-amended').correction, true);
    }
    const amendedDetail = (await handlers.detail(request(regularOrg, { id: amended.id }))).notice;
    assert.equal(amendedDetail.deadline, correctedDeadline);
    assert.equal(amendedDetail.previousDeadline, new Date(after).toISOString());
    assert.equal(amendedDetail.sourceUrl, 'https://www.g2b.go.kr/test/amended');
    assert.deepEqual(await handlers.list(request(regularOrg, { ...readPrivate, search: 'private' })),
      { access: 'subscription', notices: [] });
    await assert.rejects(handlers.detail(request(regularOrg, readPrivate)), { code: 'permission-denied' });
    await assert.rejects(handlers.download(request(regularOrg, readPrivate)), { code: 'permission-denied' });
    await assert.rejects(handlers.list(request(buyerOrg, readPrivate)), { code: 'permission-denied' });
    await assert.rejects(handlers.detail(request(null, readPrivate)), { code: 'unauthenticated' });
    await assert.rejects(handlers.detail(request(paidOrg, { id: 'legacy-private' })), { code: 'not-found' });
    await assertFails(getDoc(doc(guest.firestore(), legacyPrivate.path)));
    await assertFails(getDoc(doc(paidClient.firestore(), privatePath)));
    await assertFails(getBytes(ref(paidClient.storage('gs://' + bucket.name), filePath)));

    const results = await handlers.list(request(paidOrg, { kind: 'private', search: 'private', field: '물류 운영' }));
    assert.deepEqual(results.notices.map((bid) => bid.id), ['approved']);
    const detail = (await handlers.detail(request(paidOrg, readPrivate))).notice;
    assert.deepEqual(detail.attachments, [{ id: 'rfp', name: '공고 원문.pdf', original: true }]);
    const bytes = await handlers.download(request(paidOrg, readPrivate));
    assert.equal(Buffer.from(bytes.base64, 'base64').toString(), '%PDF-1.7\nexample');
    for (const id of ['invited', 'hidden', 'draft']) {
      await assert.rejects(handlers.detail(request(paidOrg, { id, kind: 'private' })), { code: 'not-found' });
    }

    const nuriRow = {
      bidNtceNo: 'R26NURI-PROTECTED', bidNtceOrd: '000', ntceNm: '물류센터 운영 및 매장 운영',
      ntceInsttNm: '예시 누리장터 발주처', ntceDivNm: '등록공고', nticeDt: '2026-12-10 21:00',
      rgstDt: '2026-12-10 21:00', bidClseDt: '2026-12-25 18:30',
      ntceSpecDocNm1: '공고문.pdf', ntceSpecDocUrl1: nuriFileUrl,
    };
    const nuri = parseNotice(nuriRow, undefined, { source: 'nuri' });
    const nuriId = 'nuri-' + digest(nuriRow.bidNtceNo).slice(0, 30);
    const nuriPath = 'rifitPrivateBidNotices/' + nuriId;
    const nuriRequest = { kind: 'private', id: nuriId, fileId: nuri.attachments[0].id };
    assert.equal(await recordNuriBids(db, [nuri, nuri], new Date(now)), 1);
    assert.equal(await recordNuriBids(db, [nuri], new Date(now)), 0);
    assert.deepEqual((await db.doc(privatePath).get()).data(), approval);
    for (const [org, code] of [[regularOrg, 'permission-denied'], [buyerOrg, 'permission-denied'], [null, 'unauthenticated']]) {
      await assert.rejects(handlers.detail(request(org, nuriRequest)), { code });
      await assert.rejects(handlers.download(request(org, nuriRequest)), { code });
    }
    assert.equal(nuriDownloads, 0);
    await assertFails(getDoc(doc(paidClient.firestore(), nuriPath)));
    for (const field of ['물류 운영', '유통 운영']) {
      const visible = (await handlers.list(request(paidOrg, { kind: 'private', field, search: '누리장터' }))).notices;
      assert.equal(visible.length, 1);
      assert.equal(visible[0].id, nuriId);
      assert.equal(visible[0].source, 'nuri');
      assert.equal(visible[0].attachments, undefined);
    }
    const nuriDetail = (await handlers.detail(request(paidOrg, nuriRequest))).notice;
    assert.deepEqual(nuriDetail.fields, ['물류 운영', '유통 운영']);
    assert.deepEqual(nuriDetail.attachments, [{ id: nuriRequest.fileId, name: '공고문.pdf', original: true }]);
    assert.equal(JSON.stringify(nuriDetail).includes(nuriFileUrl), false);
    assert.equal(Buffer.from((await handlers.download(request(paidOrg, nuriRequest))).base64, 'base64').toString(),
      '%PDF-1.7\nNuri sample');

    const notices = await Promise.all([handlers.alerts(request(paidOrg)), handlers.alerts(request(paidOrg))]);
    for (const result of notices) assert.deepEqual(result.notices.map((bid) => bid.id), ['approved']);
    assert.equal((await paidOrg.collection('privateBidAlerts').get()).size, 1);
    assert.deepEqual((await handlers.alerts(request(paidOrg))).notices.map((bid) => bid.id), ['approved']);

    const cancelled = parseNotice({
      ...nuriRow, bidNtceOrd: '001', ntceDivNm: '취소공고', ntceNm: '', bidClseDt: '',
    }, undefined, { source: 'nuri' });
    assert.equal(await recordNuriBids(db, [cancelled], new Date(now)), 0);
    const cancelledView = (await handlers.detail(request(paidOrg, nuriRequest))).notice;
    assert.equal(cancelledView.status, 'cancelled');
    assert.equal(cancelledView.title, nuriRow.ntceNm);
    assert.equal(cancelledView.deadline, '2026-12-25T09:30:00.000Z');

    now = Date.parse(future);
    assert.deepEqual(await handlers.alerts(request(paidOrg)),
      { access: 'subscription', notices: [], fields: [] });
    await assert.rejects(handlers.detail(request(paidOrg, readPrivate)), { code: 'permission-denied' });
    await assert.rejects(handlers.download(request(paidOrg, readPrivate)), { code: 'permission-denied' });
    await assert.rejects(handlers.detail(request(paidOrg, nuriRequest)), { code: 'permission-denied' });
    await assert.rejects(handlers.download(request(paidOrg, nuriRequest)), { code: 'permission-denied' });
    await assert.rejects(handlers.interests(request(paidOrg, { fields: ['유통 운영'] })), { code: 'permission-denied' });
  } finally { await deleteApp(app); }
});

test('public sync applies changes and cancellations in place and links a separate reannouncement', async () => {
  const app = initializeApp({ projectId }, 'public-feed-test');
  try {
    const db = adminFirestore(app);
    const syndicate = {
      bidNtceNo: 'R26BKTEST002', bidNtceOrd: '000', bidNtceNm: '시설관리 용역',
      ntceInsttNm: '예시 시설 감독기관', bidClseDt: '2026-12-18 17:00:00',
      bidNtceDt: '2026-12-10 16:00:00', bidNtceDtlUrl: 'https://www.g2b.go.kr/test/original',
    };
    const scheduledAt = new Date('2026-12-12T07:00:00.000Z');
    const latest = async () => (await db.collection('rifitBids').where('number', '==', syndicate.bidNtceNo).get()).docs;
    const feed = async (...rows) => recordPublicBids(db, rows.map((row) => parseNotice(row)), scheduledAt);
    const correction = { ...syndicate, bidNtceOrd: '001', ntceKindNm: '변경공고',
      chgDt: '2026-12-11 16:00:00', bidClseDt: '2026-12-19 17:00:00' };
    await feed(syndicate, correction);
    let entries = await latest();
    assert.equal(entries.length, 1);
    const first = entries[0];
    assert.equal(first.get('correction'), true);
    assert.equal(first.get('deadline'), '2026-12-19T08:00:00.000Z');
    assert.equal((await first.ref.collection('changes').get()).size, 2);

    const rebid = { ...syndicate, bidNtceOrd: '002', ntceKindNm: '재공고',
      bidNtceDt: '2026-12-12 13:00:00', reNtceYn: 'Y', bidClseDt: '2026-12-21 17:00:00' };
    await feed(rebid, rebid);
    entries = await latest();
    assert.equal(entries.length, 2);
    const reopened = entries.find((doc) => doc.id !== first.id);
    assert.equal(reopened.get('originalId'), first.id);
    assert.equal(reopened.get('reissued'), true);
    const original = await first.ref.get();
    assert.equal(original.get('supersededBy'), reopened.id);
    assert.equal(original.get('submissionDeadline'), '2026-12-19T08:00:00.000Z');
    assert.equal(original.get('deadline'), '2026-12-12T04:00:00.000Z');

    await feed({ ...rebid, bidNtceOrd: '003', ntceKindNm: '취소공고', bidClseDt: '', bidNtceNm: '',
      chgDt: '2026-12-12 14:00:00' });
    assert.equal((await latest()).length, 2);
    const cancelled = await reopened.ref.get();
    assert.equal(cancelled.get('withdrawn'), true);
    assert.equal(cancelled.get('title'), syndicate.bidNtceNm);
    assert.equal(cancelled.get('submissionDeadline'), '2026-12-21T08:00:00.000Z');

    const latestSync = '2026-12-12T06:00:00.000Z';
    await db.doc('rifitSystem/publicBidFeed').set({ status: 'failed', lastSuccessAt: latestSync });
    const handlers = vendorBidHandlers({
      db, clock: () => scheduledAt.getTime(), documentId: FieldPath.documentId(),
      company: async () => ({ org: null, data: { role: 'vendor' } }),
      need: (condition) => assert.ok(condition),
    });
    const closed = await handlers.list({ data: { status: 'closed', search: '시설관리' } });
    assert.deepEqual(closed.feed, { status: 'failed', lastSuccessAt: latestSync });
    assert.deepEqual(new Set(closed.notices.map((notice) => notice.status)), new Set(['closed', 'cancelled']));

    const prior = { ...syndicate, bidNtceNo: 'R26BKLINKORIG', bidNtceNm: '물류센터 운영' };
    const reissued = { ...prior, bidNtceNo: 'R26BKLINKNEXT', befBidBbancNo: prior.bidNtceNo,
      ntceKindNm: '재공고', bidNtceDt: '2026-12-12 13:00:00' };
    assert.equal(await feed(reissued, prior), 2);
    const parent = (await db.collection('rifitBids').where('number', '==', prior.bidNtceNo).get()).docs[0];
    const child = (await db.collection('rifitBids').where('number', '==', reissued.bidNtceNo).get()).docs[0];
    assert.equal(child.get('originalId'), parent.id);
    assert.equal(await feed(reissued, prior), 0);
    const empty = await handlers.list({ data: { search: 'Unmatched text' } });
    assert.equal(empty.notices.length, 0);
    assert.equal(empty.feed.status, 'failed');
  } finally { await deleteApp(app); }
});


test('an archive and prices require a vendor membership even at a direct path', async () => {
  const wrongRolePath = 'rifitOrgs/buyer-firm/archives/vendor-price';
  const directFile = wrongRolePath + '/price';
  const vendorArchive = 'rifitOrgs/alpha/archives/timeline-private';
  const evidence = vendorArchive + '/receipt';
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), wrongRolePath), { title: 'Synthetic price archive' });
    await setDoc(doc(context.firestore(), wrongRolePath + '/files/price'), { path: directFile });
    await uploadBytes(ref(context.storage(), directFile), new Uint8Array([8, 9]));
    await setDoc(doc(context.firestore(), vendorArchive), {
      title: 'Synthetic submission', submissionVersions: [{ submissionType: 'price' }],
    });
    await setDoc(doc(context.firestore(), vendorArchive + '/files/receipt'), { path: evidence });
    await uploadBytes(ref(context.storage(), evidence), new Uint8Array([1, 2]));
  });
  const buyerAccount = environment.authenticatedContext(buyer);
  await assertFails(getDoc(doc(buyerAccount.firestore(), wrongRolePath)));
  await assertFails(getBytes(ref(buyerAccount.storage(), directFile)));
  const vendorMember = environment.authenticatedContext(teammate);
  const unrelated = environment.authenticatedContext(outsider);
  await assertSucceeds(getDoc(doc(vendorMember.firestore(), vendorArchive)));
  await assertSucceeds(getBytes(ref(vendorMember.storage(), evidence)));
  await assertFails(getDoc(doc(unrelated.firestore(), vendorArchive)));
  await assertFails(getBytes(ref(unrelated.storage(), evidence)));
  await assertFails(getBytes(ref(buyerAccount.storage(), evidence)));
});

