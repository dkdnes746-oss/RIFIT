'use strict';

const {initializeApp, getApps, getApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {getStorage} = require('firebase-admin/storage');
const {onCall, onRequest, HttpsError} = require('firebase-functions/v2/https');
const {onMessagePublished} = require('firebase-functions/v2/pubsub');
const {onSchedule} = require('firebase-functions/v2/scheduler');
const {onObjectFinalized} = require('firebase-functions/v2/storage');
const {onDocumentCreated, onDocumentWritten} = require('firebase-functions/v2/firestore');
const {workspaceAction} = require('./workspace');
const {adviceAction, expireAdvice} = require('./advice');
const {accountDelete, completeDeletion, device} = require('./psig-account');
const {analysisAction, hospitalAction, cleanupVideos, trackVideoUpload} = require('./analysis');
const {commerceAction, googleStoreNotification, appleStoreNotification} = require('./commerce');
const {fail} = require('./care-data');
const {prepareUpload} = require('./private-upload');
const {sharedCareAction, notifySharedCare} = require('./shared-care');
const {dailyCareAction} = require('./daily-care');
const {carePassAction} = require('./care-pass');
const {nutritionAction} = require('./nutrition');
const {birthdayAction} = require('./birthday');

if (!getApps().some((app) => app.name === '[DEFAULT]')) initializeApp();
const region = 'asia-northeast3';
const secretBindings = [];
if (process.env.PSIG_PLACES_ENABLED === 'true') secretBindings.push('GOOGLE_PLACES_API_KEY');
if (process.env.PSIG_APPLE_ENABLED === 'true') secretBindings.push('PSIG_APPLE_PRIVATE_KEY');

function services() {
  const storage = getStorage();
  return {
    db: getFirestore(),
    storage,
    bucket: storage.bucket(),
    projectId:
      getApp().options.projectId || process.env.GCLOUD_PROJECT || process.env.GOOGLE_CLOUD_PROJECT,
  };
}
exports.psigAction = onCall(
  {
    region,
    enforceAppCheck:
      process.env.PSIG_ENFORCE_APP_CHECK === 'true' ||
      (process.env.PSIG_ENFORCE_APP_CHECK !== 'false' && process.env.FUNCTIONS_EMULATOR !== 'true'),
    memory: '1GiB',
    maxInstances: 12,
    concurrency: 4,
    timeoutSeconds: 180,
    secrets: secretBindings,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (
      request.auth?.token?.firebase?.sign_in_provider === 'anonymous' ||
      typeof uid !== 'string' ||
      !uid ||
      uid.length > 128 ||
      uid.includes('/') ||
      uid === '.' ||
      uid === '..'
    )
      fail('unauthenticated', '로그인한 뒤 이용해 주세요.');
    const {action, data = {}} = request.data || {};
    if (
      typeof action !== 'string' ||
      action.length > 60 ||
      !data ||
      Array.isArray(data) ||
      typeof data !== 'object'
    ) {
      fail('invalid-argument', '요청 형식을 확인해 주세요.');
    }
    try {
      const ctx = {...services(), uid, auth: request.auth, isVet: false};
      const lookups = [ctx.db.collection('psigDeletions').doc(uid)];
      if (request.auth.token.psigVet === true) lookups.push(ctx.db.collection('vets').doc(uid));
      const [del, vet] = await ctx.db.getAll(...lookups);
      if (del.exists) {
        if (action === 'account.delete' && data.confirm === true) return {deleting: true};
        fail('failed-precondition', '계정을 삭제하고 있습니다.');
      }
      ctx.isVet = vet?.get('verified') === true;
      if (action === 'video.prepare') return await prepareUpload(ctx, data);
      if (action.startsWith('advice.')) return await adviceAction(ctx, action, data);
      if (action.startsWith('birthday.')) return await birthdayAction(ctx, action, data);
      if (action.startsWith('shared.')) return await sharedCareAction(ctx, action, data);
      if (action.startsWith('carePass.')) return await carePassAction(ctx, action, data);
      if (action.startsWith('care.') || action.startsWith('reminder.') || action === 'record.saveBatch')
        return await dailyCareAction(ctx, action, data);
      if (action.startsWith('analysis.')) return await analysisAction(ctx, action, data);
      if (action === 'nutrition.analyze') return await nutritionAction(ctx, action, data);
      if (action.startsWith('hospital.')) return await hospitalAction(ctx, action, data);
      if (action.startsWith('commerce.')) return await commerceAction(ctx, action, data);
      if (action === 'account.delete') return await accountDelete(ctx, data);
      if (action === 'notification.register' || action === 'notification.unregister')
        return await device(ctx, action, data);
      return await workspaceAction(ctx, action, data);
    } catch (e) {
      if (e instanceof HttpsError) throw e;
      // Raw provider, Firestore and notification errors can contain tokens, paths or pet records.
      console.error('PSIG request failed');
      throw new HttpsError('internal', '요청을 완료하지 못했습니다. 잠시 후 다시 시도해 주세요.');
    }
  },
);
exports.psigSharedRecordChanged = onDocumentWritten(
  {region, document: 'users/{uid}/records/{recordId}', retry: true},
  async (event) => {
    const petId = event.data?.after.get('petId') ?? event.data?.before.get('petId');
    if (typeof petId === 'string') await notifySharedCare({...services(), uid: event.params.uid}, petId);
  },
);
exports.psigUpload = onObjectFinalized(
  {region: process.env.PSIG_STORAGE_REGION || region, retry: true},
  async (e) => trackVideoUpload(services(), e.data),
);
exports.psigMaintenance = onSchedule(
  {
    region,
    schedule: 'every 15 minutes',
    timeZone: 'Asia/Seoul',
    timeoutSeconds: 480,
    memory: '512MiB',
    maxInstances: 1,
  },
  async () => {
    const ctx = services();
    const [advice, videos] = await Promise.all([expireAdvice(ctx), cleanupVideos(ctx)]);
    console.info('PSIG maintenance', {...advice, ...videos});
  },
);
exports.psigRemoveAccount = onDocumentCreated(
  {region, document: 'psigDeletions/{uid}', retry: true, timeoutSeconds: 540},
  async (event) => {
    if (event.data) await completeDeletion({...services(), uid: event.params.uid}, event.data.ref);
  },
);

// Google Play publishes to this topic through its service account; only grant it
// pubsub.publisher on the designated topic when wiring the Play Console.
exports.psigGooglePlayRTDN = onMessagePublished(
  {region, topic: 'psig-google-play-rtdn', retry: true, maxInstances: 4, timeoutSeconds: 120},
  async (event) => {
    let notification;
    try {
      notification = event.data.message.json;
    } catch {
      return;
    } // Invalid envelopes do not become perpetual retries.
    return googleStoreNotification(services(), notification);
  },
);

exports.psigAppStoreNotifications = onRequest(
  {
    region,
    invoker: 'public',
    maxInstances: 4,
    secrets: secretBindings.filter((key) => key === 'PSIG_APPLE_PRIVATE_KEY'),
    timeoutSeconds: 120,
  },
  async (req, res) => {
    if (req.method !== 'POST') {
      res.set('Allow', 'POST').status(405).end();
      return;
    }
    if (!req.is('application/json')) {
      res.status(415).end();
      return;
    }
    const signed = req.body?.signedPayload;
    if (typeof signed !== 'string' || !signed.length || signed.length > 200000) {
      res.status(400).end();
      return;
    }
    try {
      await appleStoreNotification(services(), signed);
      res.status(204).end();
    } catch (error) {
      const invalid = [
        'invalid-argument',
        'permission-denied',
        'failed-precondition',
        'unauthenticated',
      ].includes(error.code);
      res.status(invalid ? 400 : 503).end();
    }
  },
);
