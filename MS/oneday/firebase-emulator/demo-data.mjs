import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase/app';
import {
  connectAuthEmulator,
  createUserWithEmailAndPassword,
  getAuth,
  signInWithEmailAndPassword,
} from 'firebase/auth';
import { connectFirestoreEmulator, getFirestore } from 'firebase/firestore';
import { authEndpoint, firestoreEndpoint, projectId, requireEmulators } from './local-config.mjs';

export const demoPassword = 'oneday-local-demo';
export const demoAccounts = {
  employer: 'employer@oneday.test',
  otherEmployer: 'other-employer@oneday.test',
  confirmedWorker: 'confirmed-worker@oneday.test',
  offeredWorker: 'offered-worker@oneday.test',
};
export const publishedJobId = 'demo-cafe';
export const draftJobId = 'demo-draft';

let clientNumber = 0;

export function createEmulatorClient() {
  const app = initializeApp({ projectId, apiKey: 'demo-oneday-key' }, 'oneday-client-' + ++clientNumber);
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://' + authEndpoint.host + ':' + authEndpoint.port, {
    disableWarnings: true,
  });
  const db = getFirestore(app);
  connectFirestoreEmulator(db, firestoreEndpoint.host, firestoreEndpoint.port);
  return { auth, db, close: () => deleteApp(app) };
}

async function createOrSignIn(auth, email) {
  try {
    return await createUserWithEmailAndPassword(auth, email, demoPassword);
  } catch (error) {
    if (error.code !== 'auth/email-already-in-use') throw error;
    return signInWithEmailAndPassword(auth, email, demoPassword);
  }
}

export async function seedDemo() {
  await requireEmulators();
  const client = createEmulatorClient();
  const users = {};
  try {
    for (const [role, email] of Object.entries(demoAccounts)) {
      const { user } = await createOrSignIn(client.auth, email);
      users[role] = user.uid;
    }
  } finally {
    await client.close();
  }

  const environment = await initializeTestEnvironment({ projectId, firestore: firestoreEndpoint });
  try {
    await environment.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      const batch = db.batch();

      for (const [role, uid] of Object.entries(users)) {
        batch.set(db.doc('accountProfiles/' + uid), {
          role: ['employer', 'otherEmployer'].includes(role) ? 'employer' : 'worker',
        });
      }

      batch.set(db.doc('jobs/' + publishedJobId), {
        title: '테스트 카페 포장 보조',
        employerUid: users.employer,
        status: 'published',
        areaId: 'hongdae',
        areaLabel: '홍대입구역 주변',
        hourlyPay: 14000,
      });
      batch.set(db.doc('jobs/' + draftJobId), {
        title: '공개 전 테스트 공고',
        employerUid: users.otherEmployer,
        status: 'draft',
        areaId: 'mangwon',
      });
      batch.set(db.doc('jobLocations/' + publishedJobId), {
        address: '가상 근무지 A동 101호',
        instructions: '테스트용 출입 안내',
      });
      batch.set(db.doc('jobs/' + publishedJobId + '/applications/' + users.confirmedWorker), {
        status: 'confirmed',
      });
      batch.set(db.doc('jobs/' + publishedJobId + '/applications/' + users.offeredWorker), {
        status: 'offered',
      });
      batch.set(db.doc('workerPreferences/' + users.confirmedWorker), {
        areaId: 'hongdae',
        noticesAllowed: false,
      });

      await batch.commit();
    });
  } finally {
    await environment.cleanup();
  }
  return users;
}
