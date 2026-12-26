import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { assertFails } from '@firebase/rules-unit-testing';
import { createUserWithEmailAndPassword, signInWithEmailAndPassword } from 'firebase/auth';
import {
  collection,
  doc,
  getDocFromServer,
  getDocsFromServer,
  query,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';
import {
  createEmulatorClient,
  demoAccounts,
  demoPassword,
  draftJobId,
  publishedJobId,
  seedDemo,
} from '../demo-data.mjs';
import { projectId } from '../local-config.mjs';

const clients = {};
let users;

before(async () => {
  users = await seedDemo();
  clients.guest = createEmulatorClient();

  for (const [role, email] of Object.entries(demoAccounts)) {
    const client = createEmulatorClient();
    clients[role] = client;
    await signInWithEmailAndPassword(client.auth, email, demoPassword);
  }
});

after(async () => {
  await Promise.all(Object.values(clients).map((client) => client.close()));
});

test('Auth Emulator issues email/password tokens for the demo project', async () => {
  for (const [role, email] of Object.entries(demoAccounts)) {
    const user = clients[role].auth.currentUser;
    const token = await user.getIdTokenResult();
    assert.equal(user.email, email);
    assert.equal(user.uid, users[role]);
    assert.equal(token.claims.aud, projectId);
    assert.equal(token.signInProvider, 'password');
  }
});

test('anonymous visitors can query published jobs without seeing drafts or street addresses', async () => {
  const { db } = clients.guest;
  const jobs = collection(db, 'jobs');
  const published = await getDocsFromServer(query(jobs, where('status', '==', 'published')));
  assert.deepEqual(published.docs.map((result) => result.id), [publishedJobId]);
  assert.equal(published.docs[0].data().areaLabel, '홍대입구역 주변');
  assert.equal(published.docs[0].get('address'), undefined);
  await assertFails(getDocsFromServer(jobs));
  await assertFails(getDocFromServer(doc(jobs, draftJobId)));
});

test('a draft is accessible to its employer and hidden from another employer', async () => {
  const ownDraft = await getDocFromServer(doc(clients.otherEmployer.db, 'jobs', draftJobId));
  assert.equal(ownDraft.get('status'), 'draft');
  await assertFails(getDocFromServer(doc(clients.employer.db, 'jobs', draftJobId)));
});

test('only the job owner and its confirmed worker can see the precise work location', async () => {
  for (const role of ['employer', 'confirmedWorker']) {
    const location = await getDocFromServer(doc(clients[role].db, 'jobLocations', publishedJobId));
    assert.equal(location.get('address'), '가상 근무지 A동 101호');
  }
  for (const role of ['guest', 'otherEmployer', 'offeredWorker']) {
    await assertFails(getDocFromServer(doc(clients[role].db, 'jobLocations', publishedJobId)));
  }
  await assertFails(getDocsFromServer(collection(clients.employer.db, 'jobLocations')));
});

test('an applicant can read their application but cannot read another worker’s application', async () => {
  const { db } = clients.offeredWorker;
  const applications = collection(db, 'jobs', publishedJobId, 'applications');
  const own = await getDocFromServer(doc(applications, users.offeredWorker));
  assert.equal(own.get('status'), 'offered');
  await assertFails(getDocFromServer(doc(applications, users.confirmedWorker)));
  await assertFails(getDocsFromServer(applications));
});

test('only the job owner can list its applicants', async () => {
  const own = await getDocsFromServer(collection(clients.employer.db, 'jobs', publishedJobId, 'applications'));
  assert.deepEqual(own.docs.map((result) => result.id).sort(), [
    users.confirmedWorker,
    users.offeredWorker,
  ].sort());
  await assertFails(getDocsFromServer(collection(clients.otherEmployer.db, 'jobs', publishedJobId, 'applications')));
});

test('account type can only be set once by its owner and is not public', async () => {
  const client = createEmulatorClient();
  try {
    const email = 'type-test-' + Date.now() + '@oneday.test';
    const { user } = await createUserWithEmailAndPassword(client.auth, email, demoPassword);
    const ownProfile = doc(client.db, 'accountProfiles', user.uid);
    const outsideView = doc(clients.employer.db, 'accountProfiles', user.uid);
    await assertFails(setDoc(outsideView, { role: 'employer' }));
    await assertFails(setDoc(ownProfile, { role: 'admin' }));
    await assertFails(setDoc(ownProfile, { role: 'worker', admin: true }));
    await setDoc(ownProfile, { role: 'worker' });
    assert.equal((await getDocFromServer(ownProfile)).get('role'), 'worker');
    await assertFails(getDocFromServer(outsideView));
    await assertFails(updateDoc(ownProfile, { role: 'employer' }));
  } finally {
    await client.close();
  }
});

test('a worker can manage only their own validated preferences', async () => {
  const uid = users.confirmedWorker;
  const preference = doc(clients.confirmedWorker.db, 'workerPreferences', uid);
  await updateDoc(preference, { noticesAllowed: true });
  assert.equal((await getDocFromServer(preference)).get('noticesAllowed'), true);
  await assertFails(updateDoc(preference, { noticesAllowed: 'yes' }));
  await assertFails(updateDoc(preference, { role: 'admin' }));

  const otherView = doc(clients.offeredWorker.db, 'workerPreferences', uid);
  await assertFails(getDocFromServer(otherView));
  await assertFails(updateDoc(otherView, { noticesAllowed: false }));
});

test('clients cannot publish jobs or confirm offers through direct Firestore writes', async () => {
  const { db } = clients.employer;
  await assertFails(setDoc(doc(db, 'jobs', 'new-job'), {
    employerUid: users.employer,
    status: 'published',
  }));
  for (const role of ['employer', 'offeredWorker']) {
    const application = doc(clients[role].db, 'jobs', publishedJobId, 'applications', users.offeredWorker);
    await assertFails(updateDoc(application, { status: 'confirmed' }));
  }
});
