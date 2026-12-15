import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { test } from 'node:test';
import { deleteApp, getApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc } from 'firebase/firestore';
import { adminAlias, firebasePasswordApi } from './admin_auth.mjs';

const password = () => randomBytes(24).toString('base64url');

test('Firebase alias sign-in, grant checks, authenticated inspection and official password reset', async t => {
  const project = process.env.GCLOUD_PROJECT;
  const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  assert.equal(project, 'demo-rifit-admin-login');
  assert.match(authHost, /^(127\.0\.0\.1|localhost):\d+$/);
  assert.match(process.env.FIRESTORE_EMULATOR_HOST, /^(127\.0\.0\.1|localhost):\d+$/);
  const app = await import('./index.mjs');
  const auth = getAuth();
  const db = getFirestore();
  const rules = await initializeTestEnvironment({ projectId: project });
  t.after(async () => {
    await rules.cleanup();
    await deleteApp(getApp());
  });

  const admin = await auth.createUser({ email: 'admin@example.test', emailVerified: true });
  const grant = db.doc(`rifitPlatformAdmins/${admin.uid}`);
  await grant.set({ active: true, loginAlias: adminAlias });
  const org = db.doc('rifitOrgs/qa-buyer');
  await org.set({ name: '검수 사용기업', role: 'buyer' });
  const nonAdmins = await Promise.all(['member', 'admin'].map(async access => {
    const user = await auth.createUser({ email: `company-${access}@example.test`, emailVerified: true });
    await org.collection('members').doc(user.uid).set({ access, status: 'active' });
    return user;
  }));

  const request = (data = {}, decoded) => ({
    data, rawRequest: { ip: '127.0.0.1' }, auth: decoded && { uid: decoded.uid, token: decoded },
  });
  const google = user => ({ uid: user.uid, email_verified: true, firebase: { sign_in_provider: 'google.com' } });
  for (const user of nonAdmins) {
    assert.equal((await app.workspaceAccount.run(request({}, google(user)))).platformAdmin, false);
    await assert.rejects(app.platformAdminOverview.run(request({}, google(user))), { code: 'permission-denied' });
  }
  await assert.rejects(app.platformAdminOverview.run(request()), { code: 'unauthenticated' });
  await assert.rejects(app.signInPlatformAdmin.run(request({ alias: adminAlias, password: password() })),
    { code: 'unauthenticated' });

  const outstanding = await Promise.all([
    app.resetPlatformAdminPassword.run(request({ alias: '9999' })),
    app.resetPlatformAdminPassword.run(request({ alias: adminAlias })),
  ]);
  assert.deepEqual(outstanding, [{ accepted: true }, { accepted: true }]);
  const { oobCodes } = await (await fetch(`http://${authHost}/emulator/v1/projects/${project}/oobCodes`)).json();
  const reset = oobCodes.filter(code => code.email === admin.email && code.requestType === 'PASSWORD_RESET');
  assert.equal(reset.length, 1);
  const setPassword = password();
  const idp = firebasePasswordApi('');
  assert.ok(await idp('resetPassword', { oobCode: reset[0].oobCode, newPassword: setPassword }));
  const passwordSession = await idp('signInWithPassword', {
    email: admin.email, password: setPassword, returnSecureToken: true,
  });
  const passwordIdentity = await auth.verifyIdToken(passwordSession.idToken);
  await assert.rejects(app.platformAdminOverview.run(request({}, passwordIdentity)), { code: 'unauthenticated' });

  const signed = await app.signInPlatformAdmin.run(request({ alias: adminAlias, password: setPassword }));
  assert.deepEqual(Object.keys(signed), ['token']);
  const session = await idp('signInWithCustomToken', { token: signed.token, returnSecureToken: true });
  const identity = await auth.verifyIdToken(session.idToken);
  assert.equal(identity.uid, admin.uid);
  assert.equal(identity.rifitAdminAlias, true);
  assert.deepEqual(await app.workspaceAccount.run(request({}, identity)), {
    emailVerified: true, workspaces: [], platformAdmin: true, adminSession: true,
  });
  assert.equal((await app.platformAdminOverview.run(request({}, identity))).buyerCount, 1);
  const inspection = await app.startPlatformInspection.run(request({ role: 'buyer', plan: 'free' }, identity));
  const inspectionPath = `rifitInspectionOrgs/${inspection.id}`;
  const client = rules.authenticatedContext(admin.uid, {
    rifitAdminAlias: true, email_verified: true, firebase: { sign_in_provider: 'custom' },
  }).firestore();
  await assertSucceeds(getDoc(doc(client, inspectionPath)));
  await assertFails(getDoc(doc(client, grant.path)));
  await assertFails(getDoc(doc(rules.unauthenticatedContext().firestore(), inspectionPath)));

  await grant.update({ loginAlias: null });
  await assert.rejects(app.workspaceAccount.run(request({}, identity)), { code: 'permission-denied' });
  await assert.rejects(app.platformAdminOverview.run(request({}, identity)), { code: 'permission-denied' });
  await assertFails(getDoc(doc(client, inspectionPath)));
  assert.equal((await app.workspaceAccount.run(request({}, google(admin)))).platformAdmin, true);
});
