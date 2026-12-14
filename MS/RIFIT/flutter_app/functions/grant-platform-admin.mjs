import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const [project, uid, decision] = process.argv.slice(2);
if (!/^[a-z][a-z0-9-]{4,29}$/.test(project ?? '') ||
    !/^[A-Za-z0-9_-]{1,128}$/.test(uid ?? '') ||
    !['grant', 'revoke'].includes(decision) || process.argv.length !== 5) {
  throw new Error('Usage: node grant-platform-admin.mjs PROJECT AUTH_UID grant|revoke');
}
const app = initializeApp({ projectId: project, credential: applicationDefault() });
const user = await getAuth(app).getUser(uid);
const active = decision === 'grant';
if (active && (user.disabled || !user.providerData.some((provider) => provider.providerId === 'google.com'))) {
  throw new Error('Grant requires an enabled account with the Google sign-in provider.');
}
const db = getFirestore(app);
const grant = db.collection('rifitPlatformAdmins').doc(uid);
const write = db.batch();
write.set(grant, { active, changedAt: FieldValue.serverTimestamp() }, { merge: true });
write.create(grant.collection('grantAudit').doc(), {
  action: decision, at: FieldValue.serverTimestamp(), source: 'server-cli',
});
await write.commit();
console.log(`Platform administrator ${decision} completed for the supplied account UID in ${project}.`);
