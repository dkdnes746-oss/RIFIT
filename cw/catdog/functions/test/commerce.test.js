'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {Environment, SignedDataVerifier, Status, Type} = require('@apple/app-store-server-library');
const {commerceAction, createCommerceAction, publicEntitlements, createStoreNotifications} = require('../commerce');

const uid = 'guardian-22';
const owner = '2cb65d50-c518-51b7-89d2-985bd43a8fcc';
const bundle = 'com.catdog7a067.catdog';
const plus = 'psig_plus_monthly';
const walk = 'psig_walk_case';
const behavior = 'psig_behavior_case';
const vet = 'psig_vet_case';
const month = 30 * 86400000;
const token = 'google_token_example_0123456789';
const order = 'GPA.1111-2222-3333-44444';
const projectId = 'catdog-7a067';
const code = (value) => (error) => error.code === value;

class MemoryDb {
  constructor() { this.rows = new Map(); this.tail = Promise.resolve(); }
  collection(name) {
    return {
      doc: (key) => name + '/' + key,
      where: (field, op, value) => ({limit: (max) => ({get: async () => {
        assert.equal(op, '==');
        const matches = [...this.rows].filter(([key, row]) => key.startsWith(name + '/') && row[field] === value).slice(0, max);
        return {empty: !matches.length, docs: matches.map(([, row]) => ({get: (k) => row[k]}))};
      }})}),
    };
  }
  async runTransaction(work) {
    const run = this.tail.then(async () => {
      const writes = new Map();
      const result = await work({
        get: async (ref) => ({exists: this.rows.has(ref), data: () => structuredClone(this.rows.get(ref))}),
        set: (ref, row, options) => writes.set(ref, options?.merge ? {...this.rows.get(ref), ...row} : row),
      });
      for (const [ref, value] of writes) this.rows.set(ref, structuredClone(value));
      return result;
    });
    this.tail = run.catch(() => {});
    return run;
  }
}

function android(productId = walk, extras = {}) {
  return {platform: 'android', verificationData: token, productId, purchaseId: order, ...extras};
}
function product(productId = walk) {
  return {
    obfuscatedExternalAccountId: owner, orderId: order, purchaseStateContext: {purchaseState: 'PURCHASED'},
    productLineItem: [{productId, productOfferDetails: {quantity: 1, refundableQuantity: 1}}],
  };
}
function playSub() {
  return {
    externalAccountIdentifiers: {obfuscatedExternalAccountId: owner}, subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
    lineItems: [{productId: plus, latestSuccessfulOrderId: order, expiryTime: new Date(Date.now() + month).toISOString()}],
  };
}
function appleTx(productId = walk, transactionId = '1234556') {
  return {
    productId, transactionId, originalTransactionId: '1234556', bundleId: bundle,
    type: productId === plus ? Type.AUTO_RENEWABLE_SUBSCRIPTION : Type.CONSUMABLE,
    quantity: 1, inAppOwnershipType: 'PURCHASED', appAccountToken: owner.toUpperCase(),
    expiresDate: Date.now() + month, environment: Environment.PRODUCTION,
  };
}
function ios(productId = walk, transactionId = '1234556', extraClaims = {}) {
  const payload = Buffer.from(JSON.stringify({transactionId, ...extraClaims})).toString('base64url');
  return {platform: 'ios', productId, purchaseId: transactionId, verificationData: 'header.' + payload + '.signature'};
}
function appleFixture(first, latest = first) {
  const appId = 12345;
  const item = {originalTransactionId: first.originalTransactionId, signedTransactionInfo: 'latest-signature', status: Status.ACTIVE};
  const statuses = {bundleId: bundle, environment: Environment.PRODUCTION, appAppleId: appId, data: [{lastTransactions: [item]}]};
  const api = {
    environment: Environment.PRODUCTION, appId,
    client: {
      getTransactionInfo: async (id) => { assert.equal(id, first.transactionId); return {signedTransactionInfo: 'server-signature'}; },
      getAllSubscriptionStatuses: async (id) => { assert.equal(id, first.originalTransactionId); return statuses; },
    },
    verifier: {
      verifyAndDecodeTransaction: async (data) => {
        assert.ok(['server-signature', 'latest-signature'].includes(data));
        return data === 'server-signature' ? first : latest;
      },
    },
  };
  return {api, statuses, item};
}
function fixture(adapters) {
  const db = new MemoryDb();
  const action = createCommerceAction(adapters);
  return {db, verify: (input, other = {}) => action({db, uid, projectId, ...other}, 'commerce.verify', input)};
}

test('public projection has one initial check, derives expiry, and never exposes private ledger fields', () => {
  assert.deepEqual(publicEntitlements(), {
    subscription: false, subscriptionExpiresAtMs: 0, textChecks: 1, walkCredits: 0, behaviorCredits: 0, vetCredits: 0, carePassCredits: 0,
  });
  assert.equal(publicEntitlements({subscription: true, subscriptionExpiresAtMs: 40}, 40).subscription, false);
  assert.equal(publicEntitlements({subscription: true, subscriptionExpiresAtMs: 41}, 40).subscription, true);
  assert.equal(publicEntitlements({subscription: false, subscriptionExpiresAtMs: 41}, 40).subscription, false);
  assert.deepEqual(publicEntitlements({textChecks: 0, vetCredits: -1, storeToken: 'secret'}), {...publicEntitlements(), textChecks: 0});
});
test('invalid products, unauthenticated requests and garbage tokens fail before a store call', async () => {
  const {verify, db} = fixture({google: async () => assert.fail()});
  await assert.rejects(verify(android(), {uid: ''}), code('unauthenticated'));
  await assert.rejects(verify(android('__proto__')), code('invalid-argument'));
  await assert.rejects(verify(android(walk, {verificationData: '..'})), code('invalid-argument'));
  await assert.rejects(verify({...ios(), purchaseId: '8888'}), code('failed-precondition'));
  assert.equal(db.rows.size, 0);
});
test('Google verifies its own package/product/token URL, credits all consumables and rejects cross-account redemption', async () => {
  let row = product();
  const visited = [];
  const {verify, db} = fixture({google: async (url) => { visited.push(url); return row; }});
  for (const [id, field] of [[walk, 'walkCredits'], [behavior, 'behaviorCredits'], [vet, 'vetCredits'], ['psig_care_pass_14d', 'carePassCredits']]) {
    row = product(id);
    const input = android(id, {verificationData: token + '_' + id, quantity: 9999, uid: 'untrusted'});
    const [first, replay] = await Promise.all([verify(input), verify(input)]);
    assert.equal(first.entitlements[field], 1);
    assert.equal(replay.entitlements[field], 1);
    assert.equal(visited.at(-1), 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/' + bundle + '/purchases/productsv2/tokens/' + input.verificationData);
    await assert.rejects(verify(input, {uid: 'other'}), code('permission-denied'));
  }
  assert.equal([...db.rows.keys()].filter((key) => key.startsWith('storePurchaseLedger/')).length, 4);
  assert.ok(!JSON.stringify([...db.rows]).includes(token));
});
test('Google rejects pending, unbound, foreign SKU/order, test purchases and store outages', async () => {
  const row = product();
  const {verify, db} = fixture({google: async () => row});
  row.purchaseStateContext.purchaseState = 'PENDING';
  await assert.rejects(verify(android()), code('failed-precondition'));
  row.purchaseStateContext.purchaseState = 'PURCHASED';
  await assert.rejects(verify(android(behavior)), code('failed-precondition'));
  await assert.rejects(verify(android(walk, {purchaseId: 'OTHER'})), code('failed-precondition'));
  row.obfuscatedExternalAccountId = '';
  await assert.rejects(verify(android()), code('permission-denied'));
  row.obfuscatedExternalAccountId = owner;
  row.testPurchaseContext = {};
  await assert.rejects(verify(android()), code('failed-precondition'));
  const failure = fixture({google: async () => { throw Object.assign(new Error('sensitive upstream body'), {response: {status: 403}}); }});
  await assert.rejects(failure.verify(android()), (err) => err.code === 'unavailable' && !err.message.includes('sensitive'));
  assert.equal(db.rows.size, 0);
});
test('one verified partial/refund update debits once even if submitted repeatedly', async () => {
  const row = product();
  const offer = row.productLineItem[0].productOfferDetails;
  offer.quantity = 3; offer.refundableQuantity = 3;
  const {verify, db} = fixture({google: async () => row});
  assert.equal((await verify(android())).entitlements.walkCredits, 3);
  offer.refundableQuantity = 1;
  assert.equal((await verify(android())).entitlements.walkCredits, 1);
  assert.equal((await verify(android())).entitlements.walkCredits, 1);
  row.purchaseStateContext.purchaseState = 'CANCELLED';
  for (let i = 0; i < 2; i++) await assert.rejects(verify(android()), code('failed-precondition'));
  assert.equal(db.rows.get('entitlements/' + uid).walkCredits, 0);
});
test('Google paid monthly renewals grant once per successful order, grace extends access, on hold removes access', async () => {
  const row = playSub();
  const {verify, db} = fixture({google: async (url) => {
    assert.ok(url.includes('/purchases/subscriptionsv2/tokens/')); return row;
  }});
  const input = android(plus);
  assert.equal((await verify(input)).entitlements.textChecks, 11);
  assert.equal((await verify(input)).entitlements.textChecks, 11);
  const ent = db.rows.get('entitlements/' + uid);
  ent.textChecks = 7;
  row.lineItems[0].latestSuccessfulOrderId = order + '..0';
  row.lineItems[0].expiryTime = new Date(Date.now() + 2 * month).toISOString();
  assert.equal((await verify(input)).entitlements.textChecks, 17);
  row.subscriptionState = 'SUBSCRIPTION_STATE_CANCELED';
  assert.equal((await verify(input)).entitlements.subscription, true);
  row.subscriptionState = 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD';
  assert.equal((await verify(input)).entitlements.textChecks, 17);
  row.subscriptionState = 'SUBSCRIPTION_STATE_ON_HOLD';
  await assert.rejects(verify(input), code('failed-precondition'));
  assert.equal(publicEntitlements(db.rows.get('entitlements/' + uid)).subscription, false);
});
test('Apple confirms signed server transaction ID/SKU/owner/bundle/type and ignores client-side grant claims', async () => {
  const row = appleTx();
  const f = appleFixture(row);
  const {verify, db} = fixture({apple: async () => f.api});
  const input = ios(walk, row.transactionId, {quantity: 99999, appAccountToken: 'fake'});
  assert.equal((await verify(input)).entitlements.walkCredits, 1);
  assert.equal((await verify({...input, purchaseId: undefined})).entitlements.walkCredits, 1);
  await assert.rejects(verify(input, {uid: 'other'}), code('permission-denied'));
  await assert.rejects(verify({...input, productId: vet}), code('failed-precondition'));
  for (const [key, bad] of [['transactionId', '9'], ['environment', 'Sandbox'], ['bundleId', 'other'], ['type', 'Non-Consumable'], ['inAppOwnershipType', 'FAMILY_SHARED']]) {
    const saved = row[key]; row[key] = bad;
    if (key === 'transactionId') f.api.client.getTransactionInfo = async () => ({signedTransactionInfo: 'server-signature'});
    await assert.rejects(verify(input), code('failed-precondition'));
    row[key] = saved;
  }
  row.revocationDate = Date.now();
  await assert.rejects(verify(input), code('failed-precondition'));
  assert.equal(db.rows.get('entitlements/' + uid).walkCredits, 0);
});
test('Apple restore checks latest signed renewal and status, prevents stale first-transaction replay', async () => {
  const first = appleTx(plus), latest = appleTx(plus, '1234570');
  const f = appleFixture(first, latest);
  const {verify, db} = fixture({apple: async () => f.api});
  const input = ios(plus);
  assert.equal((await verify(input)).entitlements.textChecks, 11);
  const signedGraceExpiry = Date.now() + month + 600000;
  f.item.status = Status.BILLING_GRACE_PERIOD;
  f.item.signedRenewalInfo = 'signed-grace';
  f.api.verifier.verifyAndDecodeRenewalInfo = async (raw) => {
    assert.equal(raw, 'signed-grace');
    return {originalTransactionId: first.originalTransactionId, productId: plus, gracePeriodExpiresDate: signedGraceExpiry};
  };
  assert.equal((await verify(input)).entitlements.subscriptionExpiresAtMs, signedGraceExpiry);
  assert.equal((await verify(input)).entitlements.textChecks, 11);
  f.item.status = Status.REVOKED;
  await assert.rejects(verify(input), code('failed-precondition'));
  assert.equal(publicEntitlements(db.rows.get('entitlements/' + uid)).subscription, false);
  f.statuses.appAppleId = 9;
  await assert.rejects(verify(input), code('failed-precondition'));
});
test('an inactive Apple subscription cannot revoke a separate active Play subscription', async () => {
  const first = appleTx(plus);
  const f = appleFixture(first);
  const {verify} = fixture({apple: async () => f.api, google: async () => playSub()});
  await verify(ios(plus));
  await verify(android(plus));
  f.item.status = Status.EXPIRED;
  await assert.rejects(verify(ios(plus)), code('failed-precondition'));
  assert.equal((await verify(android(plus))).entitlements.subscription, true);
});
test('official Apple verifier rejects an unsigned server response and unconfigured credential path fails closed', async () => {
  const f = appleFixture(appleTx());
  f.api.verifier = new SignedDataVerifier([], true, Environment.PRODUCTION, bundle, f.api.appId);
  const {verify, db} = fixture({apple: async () => f.api});
  await assert.rejects(verify(ios()), code('unavailable'));
  assert.equal(db.rows.size, 0);
  if (!process.env.PSIG_APPLE_PRIVATE_KEY) {
    await assert.rejects(commerceAction({uid, db, projectId}, 'commerce.verify', ios()), code('unavailable'));
    assert.equal(db.rows.size, 0);
  }
});

test('a deletion tombstone blocks an in-flight verified purchase and cannot resurrect entitlements', async () => {
  const {verify, db} = fixture({google: async () => product()});
  db.rows.set('psigDeletions/' + uid, {requested: true});
  await assert.rejects(verify(android()), code('failed-precondition'));
  assert.equal(db.rows.size, 1);
});
test('a delayed approved Google response cannot restore a purchase canceled by a newer verification', async () => {
  const confirmed = product();
  const canceled = product();
  canceled.purchaseStateContext.purchaseState = 'CANCELLED';
  let finish;
  const delayed = new Promise((resolve) => { finish = resolve; });
  let calls = 0;
  const {verify, db} = fixture({google: async () => calls++ === 0 ? delayed : canceled});
  const oldRequest = verify(android());
  await new Promise((resolve) => setTimeout(resolve, 4));
  await assert.rejects(verify(android()), code('failed-precondition'));
  finish(confirmed);
  await assert.rejects(oldRequest, code('aborted'));
  assert.equal(publicEntitlements(db.rows.get('entitlements/' + uid)).walkCredits, 0);
});

test('Google RTDN fetches current store data, credits renewed cycle once and drops foreign package or unknown account', async () => {
  const row = playSub();
  let calls = 0;
  const google = async (url) => { calls++; assert.ok(url.includes('subscriptionsv2')); return row; };
  const {verify, db} = fixture({google});
  const {googleStoreNotification} = createStoreNotifications({google});
  const ctx = {db, projectId};
  const payload = {packageName: bundle, subscriptionNotification: {purchaseToken: token}};
  await googleStoreNotification(ctx, {...payload, packageName: 'foreign.app'});
  assert.equal(calls, 0);
  await googleStoreNotification(ctx, payload);
  assert.equal(db.rows.size, 0);
  await verify(android(plus));
  row.lineItems[0].latestSuccessfulOrderId += '..1';
  await googleStoreNotification(ctx, payload);
  await googleStoreNotification(ctx, payload);
  assert.equal(db.rows.get('entitlements/' + uid).textChecks, 21);
  row.subscriptionState = 'SUBSCRIPTION_STATE_EXPIRED';
  await googleStoreNotification(ctx, payload);
  assert.equal(db.rows.get('entitlements/' + uid).subscription, false);
});
test('Google voided purchase re-fetches exact fully refunded order and debits an older cycle only once', async () => {
  const row = playSub();
  const confirmedOrder = {orderId: order, state: 'REFUNDED', purchaseToken: token, lineItems: [{productId: plus}]};
  const google = async (url) => url.includes('/orders/') ? confirmedOrder : row;
  const {verify, db} = fixture({google});
  await verify(android(plus));
  row.lineItems[0].latestSuccessfulOrderId += '..1';
  await verify(android(plus));
  const {googleStoreNotification} = createStoreNotifications({google});
  const payload = {packageName: bundle, voidedPurchaseNotification: {purchaseToken: token, orderId: order, productType: 1}};
  confirmedOrder.purchaseToken = 'different';
  await googleStoreNotification({db, projectId}, payload);
  assert.equal(db.rows.get('entitlements/' + uid).textChecks, 21);
  confirmedOrder.purchaseToken = token;
  await googleStoreNotification({db, projectId}, payload);
  await googleStoreNotification({db, projectId}, payload);
  assert.equal(db.rows.get('entitlements/' + uid).textChecks, 11);
  assert.equal(db.rows.get('entitlements/' + uid).subscription, true);
});
test('Apple V2 requires official envelope authentication before account lookup or writes', async () => {
  const f = appleFixture(appleTx());
  f.api.verifier = new SignedDataVerifier([], true, Environment.PRODUCTION, bundle, f.api.appId);
  const {appleStoreNotification} = createStoreNotifications({apple: async () => f.api});
  const db = new MemoryDb();
  await assert.rejects(appleStoreNotification({db, projectId}, 'forged'), code('permission-denied'));
  await assert.rejects(appleStoreNotification({db, projectId}, ''), code('invalid-argument'));
  assert.equal(db.rows.size, 0);
});
test('Apple V2 re-fetches signed latest state for duplicate renewals and refunds, rejects wrong bundle and deleted accounts', async () => {
  const first = appleTx(plus);
  const latest = appleTx(plus);
  const f = appleFixture(first, latest);
  const nested = ios(plus, first.transactionId).verificationData;
  const notice = {notificationType: 'DID_RENEW', data: {
    bundleId: bundle, environment: Environment.PRODUCTION, appAppleId: f.api.appId, signedTransactionInfo: nested,
  }};
  f.api.verifier.verifyAndDecodeNotification = async raw => {assert.equal(raw, 'signed-envelope'); return notice;};
  const check = f.api.verifier.verifyAndDecodeTransaction;
  f.api.verifier.verifyAndDecodeTransaction = raw => raw === nested ? first : check(raw);
  const apple = async () => f.api;
  const {verify, db} = fixture({apple});
  const {appleStoreNotification} = createStoreNotifications({apple});
  const receive = () => appleStoreNotification({db, projectId}, 'signed-envelope');
  await verify(ios(plus));
  latest.transactionId = '1234577';
  await receive();
  await receive();
  assert.equal(db.rows.get('entitlements/' + uid).textChecks, 21);
  db.rows.get('entitlements/' + uid).textChecks = 3;
  notice.notificationType = 'REFUND'; first.revocationDate = Date.now();
  await receive();
  await receive();
  assert.equal(db.rows.get('entitlements/' + uid).textChecks, 0);
  assert.equal(db.rows.get('entitlements/' + uid).subscription, true);
  delete first.revocationDate; notice.notificationType = 'REFUND_REVERSED';
  await receive();
  assert.equal(db.rows.get('entitlements/' + uid).textChecks, 3);
  notice.data.bundleId = 'other';
  await assert.rejects(receive(), code('failed-precondition'));
  notice.data.bundleId = bundle;
  db.rows.set('psigDeletions/' + uid, {requested: true});
  latest.transactionId = '1234578';
  await assert.rejects(receive(), code('failed-precondition'));
  assert.equal(db.rows.get('entitlements/' + uid).textChecks, 3);
});

test('Google confirms a fully refunded consumable through Orders even after the purchase-token lookup expired', async () => {
  let expired = false;
  const google = async url => {
    if (url.includes('/orders/')) return {state: 'REFUNDED', orderId: order, purchaseToken: token, lineItems: [{productId: walk}]};
    if (expired) throw Object.assign(new Error('expired'), {response: {status: 410}});
    return product();
  };
  const {verify, db} = fixture({google});
  await verify(android());
  expired = true;
  const {googleStoreNotification} = createStoreNotifications({google});
  const notice = {packageName: bundle, voidedPurchaseNotification: {purchaseToken: token, orderId: order, productType: 2}};
  await googleStoreNotification({db, projectId}, notice);
  await googleStoreNotification({db, projectId}, notice);
  assert.equal(db.rows.get('entitlements/' + uid).walkCredits, 0);
});
