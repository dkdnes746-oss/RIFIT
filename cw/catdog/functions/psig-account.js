'use strict';
const {getAuth} = require('firebase-admin/auth');
const {getMessaging} = require('firebase-admin/messaging');
const {fail, text, hash, ownerRoot, deletionRef, assertActive} = require('./care-data');

async function device(ctx, action, data) {
  const token = text(data.token, 4000, '알림 기기 토큰');
  if (token.length < 20 || /\s/.test(token)) fail('invalid-argument', '알림 기기 토큰을 확인해 주세요.');
  const key = hash(token),
    root = ownerRoot(ctx),
    owner = ctx.db.collection('notificationOwners').doc(key);
  const ref = root.collection('devices').doc(key);
  return ctx.db.runTransaction(async (tx) => {
    const [user, del, prior] = await tx.getAll(root, deletionRef(ctx), owner);
    assertActive(user, del);
    if (action === 'notification.unregister') {
      tx.delete(ref);
      if (prior.get('uid') === ctx.uid) tx.delete(owner);
      return {registered: false};
    }
    if (prior.exists && prior.get('uid') !== ctx.uid)
      tx.delete(ctx.db.collection('users').doc(prior.get('uid')).collection('devices').doc(key));
    tx.set(ref, {token, updatedAt: new Date().toISOString()});
    tx.set(owner, {uid: ctx.uid});
    return {registered: true};
  });
}

async function notify(ctx, uid) {
  const root = ctx.db.collection('users').doc(uid);
  const devices = await root.collection('devices').orderBy('updatedAt', 'desc').limit(10).get();
  if (devices.empty) return;
  const owners = await ctx.db.getAll(
    ...devices.docs.map((doc) => ctx.db.collection('notificationOwners').doc(doc.id)),
  );
  const live = devices.docs.filter((doc, i) => owners[i].get('uid') === uid);
  if (!live.length) return;
  const result = await (ctx.messaging || getMessaging()).sendEachForMulticast({
    tokens: live.map((doc) => doc.get('token')),
    notification: {title: '펫시그널', body: '새 알림이 있습니다. 앱에서 확인해 주세요.'},
    data: {screen: 'inbox'},
  });
  for (let i = 0; i < live.length; i++) {
    if (
      ['messaging/invalid-registration-token', 'messaging/registration-token-not-registered'].includes(
        result.responses[i].error?.code,
      )
    ) {
      await device({...ctx, uid}, 'notification.unregister', {token: live[i].get('token')});
    }
  }
}

async function authCleanup(ctx) {
  try {
    await (ctx.authClient || getAuth()).deleteUser(ctx.uid);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
  }
}

async function removeDocs(query, handle) {
  for (;;) {
    const page = await query.limit(100).get();
    if (page.empty) return;
    for (const snap of page.docs) await handle(snap);
  }
}

async function completeDeletion(ctx, task) {
  const pending = await task.get();
  if (!pending.exists || pending.get('state') === 'complete') return;
  const {db, uid} = ctx,
    root = ownerRoot(ctx);
  // Process the vet side first. Ending an unanswered assignment restores exactly
  // one credit to the other owner even when both deletions run concurrently.
  const assigned = db.collection('consultations').where('vetId', '==', uid);
  await removeDocs(assigned, (doc) =>
    db.runTransaction(async (tx) => {
      const live = await tx.get(doc.ref);
      if (!live.exists || live.get('vetId') !== uid) return;
      const row = live.data();
      if (row.ownerId === uid) {
        tx.delete(doc.ref);
        return;
      }
      const recipientTask = await tx.get(db.collection('psigDeletions').doc(row.ownerId));
      if (
        ['requested', 'awaiting_info'].includes(row.status) &&
        row.reservation === 'held' &&
        !recipientTask.exists
      ) {
        const {FieldValue} = require('firebase-admin/firestore');
        tx.set(
          db.collection('entitlements').doc(row.ownerId),
          {vetCredits: FieldValue.increment(1)},
          {merge: true},
        );
        tx.update(doc.ref, {
          vetId: null,
          vetName: '탈퇴한 수의사',
          status: 'cancelled',
          reservation: 'returned',
        });
      } else {
        tx.update(doc.ref, {vetId: null, vetName: '탈퇴한 수의사'});
      }
    }),
  );
  await removeDocs(db.collection('consultations').where('ownerId', '==', uid), (doc) =>
    doc.ref.delete(),
  );
  await removeDocs(db.collection('notificationOwners').where('uid', '==', uid), (doc) =>
    db.runTransaction(async (tx) => {
      const live = await tx.get(doc.ref);
      if (live.get('uid') === uid) tx.delete(doc.ref);
    }),
  );
  for (const coll of ['analysisRequests', 'analysisVideos']) {
    await removeDocs(db.collection(coll).where('uid', '==', uid), (doc) => doc.ref.delete());
  }
  await require('./shared-care').removeSharedCare(ctx);
  await require('./care-pass').removeCarePasses(ctx);
  await require('./birthday').removeBirthdayAds(ctx);
  await ctx.bucket.deleteFiles({prefix: 'users/' + uid + '/'});
  // A tombstone stays in psigDeletions. It blocks requests already in flight
  // until the Firebase user and their per-account collections have been erased.
  // All per-user collections are flat. Delete each page in one atomic commit so
  // a retried worker can resume without fetching or logging the health content.
  for (const collection of ['pets', 'records', 'reports', 'devices']) {
    for (;;) {
      const page = await root.collection(collection).select().limit(250).get();
      if (page.empty) break;
      const batch = db.batch();
      for (const doc of page.docs) batch.delete(doc.ref);
      await batch.commit();
    }
  }
  await root.delete();
  await db.collection('entitlements').doc(uid).delete();
  await db.collection('vets').doc(uid).delete();
  await authCleanup(ctx);
  await task.set({state: 'complete', completedAt: new Date()}, {merge: true});
}

async function accountDelete(ctx, data) {
  if (data.confirm !== true) fail('invalid-argument', '계정 삭제를 먼저 확인해 주세요.');
  const authTime = ctx.auth?.token?.auth_time;
  if (!Number.isFinite(authTime) || Math.abs(Date.now() / 1000 - authTime) > 600) {
    fail('failed-precondition', '계정을 삭제하려면 다시 로그인해 주세요.');
  }
  const task = ctx.db.collection('psigDeletions').doc(ctx.uid);
  await ctx.db.runTransaction(async (tx) => {
    const prior = await tx.get(task);
    if (prior.exists) return;
    tx.set(ownerRoot(ctx), {deleting: true}, {merge: true});
    tx.create(task, {state: 'pending', requestedAt: new Date()});
  });
  return {deleting: true};
}

module.exports = {device, notify, accountDelete, completeDeletion};
