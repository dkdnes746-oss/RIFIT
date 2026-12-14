import assert from 'node:assert/strict';
import { after, test } from 'node:test';

import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, getApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { doc, getDoc } from 'firebase/firestore';
import { HttpsError } from 'firebase-functions/v2/https';

import { companyDeckHandlers } from './company_deck.mjs';
import { monthInSeoul } from './contract.mjs';
import { extractDeckSource, exportCompanyDeck } from './company_deck_documents.mjs';

const projectId = 'demo-rifit-rules';
const answers = {
  companyName: 'QA 첫 소개서',
  services: '질문에서 입력한 포장\n자료에서 확인한 입고 검수',
  experience: '팀의 이전 경력',
};
const expiry = () => new Date(Date.now() + 86400000).toISOString();
const login = (uid) => ({ uid,
  token: { firebase: { sign_in_provider: 'google.com' }, email_verified: true },
});
let api;
let environment;

async function boot() {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST);
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  api ??= await import('./index.mjs');
  return getFirestore();
}

after(async () => {
  if (environment) await environment.cleanup();
  if (api) await deleteApp(getApp());
});

async function company(db, uid, role = 'vendor', paid = false) {
  const auth = login(uid);
  const result = await api.createWorkspace.run({ auth, data: { name: 'QA ' + uid, role } });
  const org = db.collection('rifitOrgs').doc(result.id);
  if (paid) await org.update({ plan: 'paid', subscriptionExpiresAt: expiry() });
  return { auth, org };
}

test('real callables gate free, buyer, expired and foreign documents and preserve saved slides', async () => {
  const db = await boot();
  const first = await company(db, 'deck-qa-one');
  const second = await company(db, 'deck-qa-other', 'vendor', true);
  const buyer = await company(db, 'deck-qa-buyer', 'buyer', true);
  const requestId = 'manual-company-deck-test';
  const create = { requestId, answers };
  assert.equal((await api.companyDeckStatus.run({ auth: first.auth })).paid, false);
  await assert.rejects(api.createManualCompanyDeck.run({ auth: first.auth, data: create }),
    { code: 'permission-denied' });
  await assert.rejects(api.listCompanyDecks.run({ auth: buyer.auth }),
    { code: 'permission-denied' });

  await first.org.update({ plan: 'paid', subscriptionExpiresAt: expiry() });
  const status = await api.companyDeckStatus.run({ auth: first.auth });
  assert.equal(status.paid, true);
  assert.equal(status.ai, false);
  await assert.rejects(api.generateCompanyDeck.run({ auth: first.auth, data: create }),
    { code: 'failed-precondition' });
  const created = await api.createManualCompanyDeck.run({ auth: first.auth, data: create });
  assert.equal(created.revision, 1);
  assert.equal(created.slides.length, 5);
  assert.equal(created.source, 'manual');
  assert.equal((await api.createManualCompanyDeck.run({ auth: first.auth, data: create })).id, created.id);
  assert.equal((await api.listCompanyDecks.run({ auth: first.auth })).documents.length, 1);
  const open = { id: created.id };
  const other = { auth: second.auth, data: open };
  await assert.rejects(api.openCompanyDeck.run(other), { code: 'not-found' });
  await assert.rejects(api.saveCompanyDeck.run({ ...other, data: { ...open, slides: created.slides, revision: 1 } }),
    { code: 'not-found' });
  await assert.rejects(api.downloadCompanyDeck.run({ ...other, data: { ...open, format: 'pdf', revision: 1 } }),
    { code: 'not-found' });
  await assert.rejects(api.openCompanyDeck.run({
    auth: second.auth, data: { ...open, workspaceOrgId: first.org.id },
  }), { code: 'permission-denied' });

  const changed = [...created.slides];
  changed[1] = { title: '저장한 편집 제목', body: '실제 편집한 내용' };
  const save = { ...open, revision: 1, slides: changed };
  assert.equal((await api.saveCompanyDeck.run({ auth: first.auth, data: save })).revision, 2);
  assert.equal((await api.saveCompanyDeck.run({ auth: first.auth, data: save })).revision, 2);
  for (const format of ['pptx', 'pdf']) {
    const file = await api.downloadCompanyDeck.run({
      auth: first.auth, data: { ...open, format, revision: 2 },
    });
    const text = await extractDeckSource(file.name, Buffer.from(file.base64, 'base64'));
    assert.ok(text.text?.includes('실제 편집한 내용'), text.issue);
  }
  assert.equal((await first.org.collection('companyDeckUsage').get()).size, 0);
  await first.org.update({ subscriptionExpiresAt: new Date(Date.now() - 5000).toISOString() });
  for (const fn of [api.openCompanyDeck, api.saveCompanyDeck, api.downloadCompanyDeck]) {
    await assert.rejects(fn.run({ auth: first.auth, data: open }), { code: 'permission-denied' });
  }
  assert.equal((await first.org.collection('companyDecks').doc(created.id).get()).exists, true);
  environment = await initializeTestEnvironment({ projectId });
  const own = environment.authenticatedContext(first.auth.uid);
  await assertFails(getDoc(doc(own.firestore(), first.org.path + '/companyDecks/' + created.id)));
  await first.org.update({ subscriptionExpiresAt: expiry() });
  assert.equal((await api.openCompanyDeck.run({ auth: first.auth, data: open })).revision, 2);
});

test('failed, simultaneous and repeated AI requests charge exactly one success per draft', async () => {
  const db = await boot();
  const member = await company(db, 'deck-qa-usage', 'vendor', true);
  let calls = 0;
  let started;
  let allowCompletion;
  const requestStarted = new Promise((resolve) => { started = resolve; });
  const unblock = new Promise((resolve) => { allowCompletion = resolve; });
  const handlers = companyDeckHandlers({
    db,
    company: async () => ({ org: member.org, uid: member.auth.uid, data: (await member.org.get()).data() }),
    need: (ok, code, message) => { if (!ok) throw new HttpsError(code, message); },
    aiAvailable: () => true,
    chooseDirection: async () => {
      calls++;
      if (calls === 1) throw new Error('Fictional AI failure');
      if (calls === 2) {
        started();
        await unblock;
      }
      return { focus: 'services', order: [1, 0] };
    },
    extract: extractDeckSource,
    exportFile: exportCompanyDeck,
  });
  const id = 'company-deck-retry-001';
  const req = { auth: member.auth, data: { requestId: id, answers } };
  const usage = member.org.collection('companyDeckUsage').doc(monthInSeoul());
  await assert.rejects(handlers.generate(req), { code: 'internal' });
  assert.equal((await usage.get()).exists, false);
  const pending = handlers.generate(req);
  await requestStarted;
  try {
    await assert.rejects(handlers.generate(req), { code: 'aborted' });
  } finally {
    allowCompletion();
  }
  assert.equal((await pending).source, 'ai');
  assert.equal((await handlers.generate(req)).id, id);
  assert.equal(calls, 2);
  assert.equal((await usage.get()).get('successes'), 1);
  const record = (await member.org.collection('companyDeckGenerationJobs').doc(id).get()).data();
  assert.deepEqual(Object.keys(record).sort(), ['completedAt', 'status']);
  await handlers.generate({ ...req, data: { ...req.data, requestId: 'company-deck-new-002' } });
  assert.equal((await usage.get()).get('successes'), 2);
});
