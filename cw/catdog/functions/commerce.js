'use strict';

const {createHash} = require('node:crypto');
const {HttpsError} = require('firebase-functions/v2/https');
const {GoogleAuth} = require('google-auth-library');
const {
  AppStoreServerAPIClient, Environment, ReceiptUtility, SignedDataVerifier, Status, Type, VerificationException, VerificationStatus,
} = require('@apple/app-store-server-library');

const bundle = 'com.catdog7a067.catdog';
const productionProject = 'catdog-7a067';
const plus = 'psig_plus_monthly';
const caseProducts = new Map([
  ['psig_walk_case', 'walkCredits'],
  ['psig_behavior_case', 'behaviorCredits'],
  ['psig_vet_case', 'vetCredits'],
  ['psig_care_pass_14d', 'carePassCredits'],
]);
const androidAuth = new GoogleAuth({scopes: ['https://www.googleapis.com/auth/androidpublisher']});
const androidRoot = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/' + bundle;
const appleRoots = [
  ['https://www.apple.com/certificateauthority/AppleRootCA-G3.cer', '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179'],
  ['https://www.apple.com/certificateauthority/AppleRootCA-G2.cer', 'c2b9b042dd57830e7d117dac55ac8ae19407d38e41d88f3215bc3a890444a050'],
  ['https://www.apple.com/appleca/AppleIncRootCertificate.cer', 'b0b1730ecbc7ff4505142c49f1295e6eda6bcaed7e2c68c5be91b5a11001f024'],
];
let appleServicesPromise;

function reject(code, message) {
  throw new HttpsError(code, message);
}
function requireReceipt(ok) {
  if (!ok) reject('failed-precondition', '이 결제 내역을 스토어에서 확인할 수 없습니다.');
}
function digest(value) {
  return createHash('sha256').update(value).digest('hex');
}
function accountId(uid) {
  const bytes = Buffer.from(digest('psig-store-account-v1:' + uid), 'hex').subarray(0, 16);
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = bytes.toString('hex');
  return [hex.slice(0, 8), hex.slice(8, 12), hex.slice(12, 16), hex.slice(16, 20), hex.slice(20)].join('-');
}
function checkOwner(value, uid) {
  if (typeof value !== 'string' || value.toLowerCase() !== accountId(uid)) {
    reject('permission-denied', '현재 로그인한 계정의 구매 내역만 복원할 수 있습니다.');
  }
}
function safeCount(value, fallback = 0) {
  return Number.isSafeInteger(value) && value >= 0 ? value : fallback;
}
function publicEntitlements(row = {}, nowMs = Date.now()) {
  const expires = safeCount(row?.subscriptionExpiresAtMs);
  return {
    subscription: row?.subscription === true && expires > nowMs,
    subscriptionExpiresAtMs: expires,
    textChecks: row?.textChecks === undefined ? 1 : safeCount(row.textChecks),
    walkCredits: safeCount(row?.walkCredits),
    behaviorCredits: safeCount(row?.behaviorCredits),
    vetCredits: safeCount(row?.vetCredits),
    carePassCredits: safeCount(row?.carePassCredits),
  };
}
function parseInput(data) {
  if (!data || !['ios', 'android'].includes(data.platform) ||
      !(data.productId === plus || caseProducts.has(data.productId)) ||
      typeof data.verificationData !== 'string' || !data.verificationData ||
      data.verificationData.length > (data.platform === 'ios' ? 524288 : 4096) ||
      (data.purchaseId != null && (typeof data.purchaseId !== 'string' || data.purchaseId.length > 180))) {
    reject('invalid-argument', '구매한 상품과 스토어 영수증을 확인해 주세요.');
  }
  return data;
}
function allowsTestStore(projectId) {
  return Boolean(projectId) && projectId !== productionProject && process.env.PSIG_STORE_TESTING === 'true';
}
async function lookupGoogle(url) {
  return (await androidAuth.request({url, method: 'GET', timeout: 10000, retry: false})).data;
}
async function googleReceipt(ctx, input, lookup, now) {
  const {productId, verificationData: token, purchaseId} = input;
  if (!/^[\w.:~+/=-]{8,4096}$/.test(token)) reject('invalid-argument', 'Google Play 구매 토큰을 확인해 주세요.');
  const subscription = productId === plus;
  const category = subscription ? 'subscriptionsv2' : 'productsv2';
  const purchase = await lookup(androidRoot + '/purchases/' + category + '/tokens/' + encodeURIComponent(token));
  requireReceipt(purchase && (!(purchase.testPurchase || purchase.testPurchaseContext) || allowsTestStore(ctx.projectId)));
  const sourceId = digest('android:token:' + token);
  if (subscription) {
    checkOwner(purchase.externalAccountIdentifiers?.obfuscatedExternalAccountId, ctx.uid);
    const item = purchase.lineItems?.find((entry) => entry.productId === productId);
    const order = item?.latestSuccessfulOrderId;
    requireReceipt(typeof order === 'string' && order.length > 0);
    // BillingClient can return the original order ID while subscriptionsv2 returns the latest renewal.
    requireReceipt(!purchaseId || purchaseId.replace(/\.\.\d+$/, '') === order.replace(/\.\.\d+$/, ''));
    const state = purchase.subscriptionState;
    requireReceipt(['SUBSCRIPTION_STATE_ACTIVE', 'SUBSCRIPTION_STATE_CANCELED', 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
      'SUBSCRIPTION_STATE_ON_HOLD', 'SUBSCRIPTION_STATE_EXPIRED', 'SUBSCRIPTION_STATE_PAUSED'].includes(state));
    const valid = ['SUBSCRIPTION_STATE_ACTIVE', 'SUBSCRIPTION_STATE_CANCELED', 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD'].includes(state);
    const end = Date.parse(item.expiryTime);
    requireReceipt(Number.isFinite(end));
    const active = valid && end > now;
    return {sourceId, event: order, expires: active ? end : 0, quantity: active && state !== 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD' ? 10 : 0};
  }
  checkOwner(purchase.obfuscatedExternalAccountId, ctx.uid);
  const item = purchase.productLineItem?.find((entry) => entry.productId === productId);
  const state = purchase.purchaseStateContext?.purchaseState;
  requireReceipt(item && ['PURCHASED', 'CANCELLED'].includes(state));
  requireReceipt(!purchaseId || purchase.orderId === purchaseId);
  const total = item.productOfferDetails?.quantity ?? 1;
  const remaining = item.productOfferDetails?.refundableQuantity ?? total;
  requireReceipt(Number.isSafeInteger(total) && total >= 1 && Number.isSafeInteger(remaining) && remaining >= 0 && remaining <= total);
  return {sourceId, event: sourceId, quantity: state === 'PURCHASED' ? remaining : 0};
}
async function loadAppleServices(projectId) {
  const environment = process.env.PSIG_APPLE_ENVIRONMENT || Environment.PRODUCTION;
  if (!(environment === Environment.PRODUCTION || (environment === Environment.SANDBOX && allowsTestStore(projectId)))) {
    reject('failed-precondition', '이 서버에 설정한 App Store 환경을 확인해 주세요.');
  }
  const key = process.env.PSIG_APPLE_PRIVATE_KEY?.replace(/\\n/g, '\n');
  const keyId = process.env.PSIG_APPLE_KEY_ID;
  const issuer = process.env.PSIG_APPLE_ISSUER_ID;
  const appId = Number(process.env.PSIG_APPLE_APP_ID);
  if (!key || !keyId || !issuer || !Number.isSafeInteger(appId) || appId <= 0) {
    reject('unavailable', 'App Store 결제 확인 설정이 필요합니다.');
  }
  if (!appleServicesPromise) {
    appleServicesPromise = Promise.all(appleRoots.map(async ([url, fingerprint]) => {
      const result = await fetch(url, {signal: AbortSignal.timeout(8000), redirect: 'error'});
      if (!result.ok) throw new Error('Apple PKI unavailable');
      const cert = Buffer.from(await result.arrayBuffer());
      if (digest(cert) !== fingerprint) throw new Error('Apple PKI root mismatch');
      return cert;
    })).then((roots) => ({
      environment, appId,
      client: new AppStoreServerAPIClient(key, keyId, issuer, bundle, environment),
      verifier: new SignedDataVerifier(roots, true, environment, bundle, appId),
    })).catch((error) => { appleServicesPromise = undefined; throw error; });
  }
  return appleServicesPromise;
}
function appleLookupId({purchaseId, verificationData}) {
  let locator;
  try {
    // A StoreKit 2 transaction or a legacy App Receipt supplies a locator, never the entitlements.
    const parts = verificationData.split('.');
    if (parts.length === 3) {
      const decoded = JSON.parse(Buffer.from(parts[1], 'base64url'));
      requireReceipt(decoded.transactionId && (!purchaseId || purchaseId === decoded.transactionId));
      locator = decoded.transactionId;
    } else {
      const first = new ReceiptUtility().extractTransactionIdFromAppReceipt(verificationData);
      requireReceipt(first);
      // A legacy receipt may cover multiple transactions.
      locator = purchaseId || first;
    }
  } catch (error) {
    if (error instanceof HttpsError) throw error;
    reject('invalid-argument', 'App Store 거래 번호를 확인해 주세요.');
  }
  if (typeof locator !== 'string' || !/^\d{1,32}$/.test(locator)) reject('invalid-argument', 'App Store 거래 번호를 확인해 주세요.');
  return locator;
}
function checkAppleTransaction(tx, uid, productId, environment) {
  checkOwner(tx?.appAccountToken, uid);
  requireReceipt(tx.productId === productId && tx.bundleId === bundle && tx.environment === environment &&
    tx.inAppOwnershipType === 'PURCHASED' && typeof tx.transactionId === 'string' && /^\d{1,32}$/.test(tx.transactionId) &&
    tx.type === (productId === plus ? Type.AUTO_RENEWABLE_SUBSCRIPTION : Type.CONSUMABLE));
}
async function appleReceipt(ctx, input, services, now) {
  const lookupId = appleLookupId(input);
  const {client, verifier, environment, appId} = await services(ctx.projectId);
  const info = await client.getTransactionInfo(lookupId);
  requireReceipt(info.signedTransactionInfo);
  const original = await verifier.verifyAndDecodeTransaction(info.signedTransactionInfo);
  checkAppleTransaction(original, ctx.uid, input.productId, environment);
  requireReceipt(original.transactionId === lookupId);
  if (input.productId !== plus) {
    const quantity = original.quantity;
    requireReceipt(Number.isSafeInteger(quantity) && quantity >= 1);
    return {
      sourceId: digest('ios:transaction:' + lookupId), event: lookupId,
      quantity: original.revocationDate != null || original.revocationPercentage > 0 ? 0 : quantity,
    };
  }
  const lineage = original.originalTransactionId;
  requireReceipt(typeof lineage === 'string' && /^\d{1,32}$/.test(lineage));
  const statuses = await client.getAllSubscriptionStatuses(lineage);
  requireReceipt(statuses.bundleId === bundle && statuses.environment === environment &&
    (environment !== Environment.PRODUCTION || statuses.appAppleId === appId));
  const item = statuses.data?.flatMap((group) => group.lastTransactions || []).find((entry) => entry.originalTransactionId === lineage);
  requireReceipt(item?.signedTransactionInfo);
  const latest = await verifier.verifyAndDecodeTransaction(item.signedTransactionInfo);
  checkAppleTransaction(latest, ctx.uid, input.productId, environment);
  requireReceipt(latest.originalTransactionId === lineage && Number.isSafeInteger(latest.expiresDate));
  let end = latest.expiresDate;
  if (item.status === Status.BILLING_GRACE_PERIOD && item.signedRenewalInfo) {
    const renewal = await verifier.verifyAndDecodeRenewalInfo(item.signedRenewalInfo);
    requireReceipt(renewal.originalTransactionId === lineage && renewal.productId === plus && Number.isSafeInteger(renewal.gracePeriodExpiresDate));
    end = renewal.gracePeriodExpiresDate;
  }
  const active = [Status.ACTIVE, Status.BILLING_GRACE_PERIOD].includes(item.status) && latest.revocationDate == null && !latest.isUpgraded && end > now;
  return {
    sourceId: digest('ios:subscription:' + lineage), event: latest.transactionId,
    expires: active ? end : 0, quantity: active && item.status === Status.ACTIVE ? 10 : 0,
  };
}
async function recordPurchase(ctx, {platform, productId}, receipt, observedAt) {
  const {uid, db} = ctx;
  const eventId = digest([platform, productId, receipt.event].join(':'));
  const eventRef = db.collection('storePurchaseLedger').doc(eventId);
  const entRef = db.collection('entitlements').doc(uid);
  const deletion = db.collection('psigDeletions').doc(uid);
  const subscription = productId === plus;
  return db.runTransaction(async (tx) => {
    const [ent, event, deleting] = await Promise.all([tx.get(entRef), tx.get(eventRef), tx.get(deletion)]);
    if (deleting.exists) reject('failed-precondition', '삭제를 요청한 계정입니다.');
    const row = ent.data() || {};
    const prior = event.data();
    if (prior && (prior.uid !== uid || prior.sourceId !== receipt.sourceId)) reject('permission-denied', '구매 소유 계정을 확인해 주세요.');
    const saved = publicEntitlements(row);
    // A delayed network response may finish after a newer refund/renewal was processed.
    const revoked = receipt.quantity === 0 && !receipt.expires;
    const source = row.subscriptionStores?.[platform];
    if ((prior && (prior.observedAt > observedAt || (prior.observedAt === observedAt && prior.revoked && !revoked && receipt.refundCycle !== false && !prior.cycleRefunded))) ||
        (subscription && !receipt.onlyCycle && source?.sourceId === receipt.sourceId && source.observedAt > observedAt)) {
      if (prior?.granted === receipt.quantity && prior.revoked === revoked &&
          (!subscription || source?.expires === receipt.expires)) return saved;
      reject('aborted', '더 최근의 구매 기록을 반영했습니다. 다시 확인해 주세요.');
    }
    const granted = safeCount(prior?.granted);
    const cycleRefunded = receipt.refundCycle ?? prior?.cycleRefunded ?? false;
    const actual = cycleRefunded ? 0 : subscription ? Math.max(granted, receipt.quantity) : receipt.quantity;
    const credit = subscription ? 'textChecks' : caseProducts.get(productId);
    const delta = actual - granted;
    const updates = {};
    let unrecovered = safeCount(prior?.unrecovered);
    if (delta < 0) {
      const removed = Math.min(saved[credit], -delta);
      updates[credit] = saved[credit] - removed;
      unrecovered += -delta - removed;
    } else if (delta > 0) {
      // A reversed refund restores only credits actually taken back; used credits stay used.
      const previouslySpent = Math.min(unrecovered, delta);
      updates[credit] = saved[credit] + delta - previouslySpent;
      unrecovered -= previouslySpent;
    }
    if (subscription && !receipt.onlyCycle) {
      const sources = {...(row.subscriptionStores || {})};
      const old = sources[platform];
      if (!old || (old.sourceId === receipt.sourceId && old.observedAt <= observedAt) ||
          (old.sourceId !== receipt.sourceId && receipt.expires > old.expires)) {
        sources[platform] = {sourceId: receipt.sourceId, expires: receipt.expires, observedAt};
        updates.subscriptionStores = sources;
        updates.subscriptionExpiresAtMs = Math.max(0, ...Object.values(sources).map((value) => safeCount(value.expires)));
        updates.subscription = updates.subscriptionExpiresAtMs > Date.now();
      }
    }
    if (Object.keys(updates).length) tx.set(entRef, updates, {merge: true});
    // Keep the latest verification time even for duplicates to reject a late, stale response.
    tx.set(eventRef, {uid, accountId: accountId(uid), platform, productId, sourceId: receipt.sourceId,
      granted: actual, unrecovered, cycleRefunded, revoked, observedAt});
    return publicEntitlements({...row, ...updates});
  });
}
function createCommerceAction({google = lookupGoogle, apple = loadAppleServices} = {}) {
  return async (ctx, action, data) => {
    if (!ctx?.uid) reject('unauthenticated', '로그인 후 구매를 확인해 주세요.');
    if (action !== 'commerce.verify') reject('invalid-argument', '지원하지 않는 결제 작업입니다.');
    const input = parseInput(data);
    const observedAt = Date.now();
    let receipt;
    try {
      receipt = input.platform === 'android' ? await googleReceipt(ctx, input, google, observedAt) : await appleReceipt(ctx, input, apple, observedAt);
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      const status = error.httpStatusCode || error.response?.status;
      if ([400, 404, 410].includes(status)) requireReceipt(false);
      reject('unavailable', '스토어에서 구매 내역을 확인하지 못했습니다. 잠시 후 다시 시도해 주세요.');
    }
    const entitlements = await recordPurchase(ctx, input, receipt, observedAt);
    if (!receipt.quantity && !receipt.expires) reject('failed-precondition', '만료 또는 취소된 구매입니다.');
    return {entitlements};
  };
}
// These adapters are invoked only by an Eventarc Pub/Sub trigger or Apple's authenticated V2 envelope.
// A notification arriving before the account's first app-side verification is reconciled by that verification.
async function ownerFromStore(db, sourceId, externalId) {
  const ledger = db.collection('storePurchaseLedger');
  let result = await ledger.where('sourceId', '==', sourceId).limit(1).get();
  if (result.empty && typeof externalId === 'string' && /^[0-9a-f-]{36}$/i.test(externalId)) {
    result = await ledger.where('accountId', '==', externalId.toLowerCase()).limit(1).get();
  }
  const uid = result.docs[0]?.get('uid');
  if (uid) checkOwner(externalId, uid);
  return uid;
}
function verificationError(error) {
  if (error instanceof HttpsError) return error;
  if (error instanceof VerificationException && error.status !== VerificationStatus.RETRYABLE_VERIFICATION_FAILURE) {
    return new HttpsError('permission-denied', 'App Store 서명을 확인할 수 없습니다.');
  }
  const status = error.httpStatusCode || error.response?.status;
  if ([400, 404, 410].includes(status)) return new HttpsError('failed-precondition', '스토어 거래 내역을 찾을 수 없습니다.');
  return new HttpsError('unavailable', '스토어 알림을 확인하지 못했습니다.');
}
function createStoreNotifications({google = lookupGoogle, apple = loadAppleServices} = {}) {
  async function googleStoreNotification(ctx, message) {
    if (!message || message.packageName !== bundle || message.testNotification) return;
    const notice = message.subscriptionNotification || message.oneTimeProductNotification || message.voidedPurchaseNotification;
    const token = notice?.purchaseToken;
    if (typeof token !== 'string' || !/^[\w.:~+/=-]{8,4096}$/.test(token)) return;
    const sub = Boolean(message.subscriptionNotification) || message.voidedPurchaseNotification?.productType === 1;
    const category = sub ? 'subscriptionsv2' : 'productsv2';
    const sourceId = digest('android:token:' + token);
    const observedAt = Date.now();
    try {
      // A full refund can outlive the purchase lookup retention window. Only a matching order
      // fetched from Google may reverse a prior, account-bound grant for its exact product.
      const voided = message.voidedPurchaseNotification;
      if (voided?.orderId && /^GPA\.[0-9.-]{1,90}$/.test(voided.orderId)) {
        const order = await google(androidRoot + '/orders/' + encodeURIComponent(voided.orderId));
        if (order.state === 'REFUNDED' && order.orderId === voided.orderId && order.purchaseToken === token) {
          const known = await ctx.db.collection('storePurchaseLedger').where('sourceId', '==', sourceId).limit(1).get();
          const uid = known.docs[0]?.get('uid');
          if (uid) {
            const owner = {...ctx, uid};
            for (const {productId} of (order.lineItems || [])) {
              if (productId !== plus && !caseProducts.has(productId)) continue;
              await recordPurchase(owner, {platform: 'android', productId}, {
                sourceId, event: productId === plus ? order.orderId : sourceId, quantity: 0, refundCycle: true, onlyCycle: true,
              }, observedAt);
            }
          }
        }
      }
      const purchase = await google(androidRoot + '/purchases/' + category + '/tokens/' + encodeURIComponent(token));
      const externalId = sub ? purchase.externalAccountIdentifiers?.obfuscatedExternalAccountId : purchase.obfuscatedExternalAccountId;
      const uid = await ownerFromStore(ctx.db, sourceId, externalId);
      if (!uid) return;
      const owner = {...ctx, uid};
      const ids = sub ? [plus] : [...new Set((purchase.productLineItem || []).map(item => item.productId).filter(id => caseProducts.has(id)))];
      for (const productId of ids) {
        const input = {platform: 'android', productId, verificationData: token};
        const receipt = await googleReceipt(owner, input, async () => purchase, observedAt);
        await recordPurchase(owner, input, receipt, observedAt);
      }
    } catch (error) {
      const failure = verificationError(error);
      if (['permission-denied', 'invalid-argument', 'failed-precondition'].includes(failure.code)) return;
      throw failure;
    }
  }
  async function appleStoreNotification(ctx, signedPayload) {
    if (typeof signedPayload !== 'string' || !signedPayload || signedPayload.length > 524288) {
      reject('invalid-argument', 'App Store 서명 알림 형식을 확인해 주세요.');
    }
    const observedAt = Date.now();
    try {
      const service = await apple(ctx.projectId);
      const {verifier, client, environment, appId} = service;
      const notice = await verifier.verifyAndDecodeNotification(signedPayload);
      const data = notice.data;
      if (!data?.signedTransactionInfo || notice.notificationType === 'TEST') return;
      requireReceipt(data.bundleId === bundle && data.environment === environment &&
        (environment !== Environment.PRODUCTION || data.appAppleId === appId));
      const tx = await verifier.verifyAndDecodeTransaction(data.signedTransactionInfo);
      const productId = tx.productId;
      if (productId !== plus && !caseProducts.has(productId)) return;
      const sub = productId === plus;
      const sourceId = sub ? digest('ios:subscription:' + tx.originalTransactionId) : digest('ios:transaction:' + tx.transactionId);
      const uid = await ownerFromStore(ctx.db, sourceId, tx.appAccountToken);
      if (!uid) return;
      checkAppleTransaction(tx, uid, productId, environment);
      const owner = {...ctx, uid};
      const input = {platform: 'ios', productId, purchaseId: tx.transactionId, verificationData: data.signedTransactionInfo};
      const receipt = await appleReceipt(owner, input, async () => service, observedAt);
      await recordPurchase(owner, input, receipt, observedAt);
      if (sub && ['REFUND', 'REFUND_REVERSED'].includes(notice.notificationType)) {
        const info = await client.getTransactionInfo(tx.transactionId);
        const cycle = await verifier.verifyAndDecodeTransaction(info.signedTransactionInfo);
        checkAppleTransaction(cycle, uid, productId, environment);
        requireReceipt(cycle.transactionId === tx.transactionId && cycle.originalTransactionId === tx.originalTransactionId);
        // Credit for an older refunded month can be removed without expiring a newer active month.
        const refunded = cycle.revocationDate != null && cycle.revocationType !== 'REFUND_PRORATED';
        const reversal = notice.notificationType === 'REFUND_REVERSED' && cycle.revocationDate == null;
        if (refunded || reversal) {
          await recordPurchase(owner, input, {
            sourceId, event: cycle.transactionId, quantity: reversal ? 10 : 0, refundCycle: refunded, onlyCycle: true,
          }, observedAt);
        }
      }
    } catch (error) { throw verificationError(error); }
  }
  return {googleStoreNotification, appleStoreNotification};
}

module.exports = {
  commerceAction: createCommerceAction(), publicEntitlements, createCommerceAction,
  ...createStoreNotifications(), createStoreNotifications,
};
