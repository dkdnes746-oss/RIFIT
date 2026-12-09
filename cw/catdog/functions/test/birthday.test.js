'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {birthdayAction, removeBirthdayAds} = require('../birthday');
const {workspaceAction} = require('../workspace');
const {hash, petView} = require('../care-data');
const code = (expected) => (err) => err.code === expected;
const local = process.env.FIRESTORE_EMULATOR_HOST;

const fields = {
  requestId: 'apply-1',
  shopName: '예시 간식 공방',
  title: '생일 케이크',
  description: '예약 상품 안내',
  region: '서울',
  categories: ['cake'],
  species: ['dog'],
  url: 'https://store.example.com/birthday',
  contactEmail: 'owner@example.org',
};
const apply = (ctx, data) => birthdayAction(ctx, 'birthday.adApply', data);
test('application validation rejects unsafe links and non-admins cannot review', async () => {
  assert.throws(() => birthdayAction({}, 'birthday.shops', {}), code('unauthenticated'));
  const owner = {uid: 'owner', auth: {token: {}}};
  for (const url of [
    'http://example.com',
    'https://localhost',
    'https://127.0.0.1/path',
    'https://user:pw@example.com',
    'javascript:void(0)',
  ]) {
    await assert.rejects(apply(owner, {...fields, url}), code('invalid-argument'));
  }
  for (const patch of [
    {species: []},
    {species: ['?"']},
    {categories: ['medical']},
    {contactEmail: 'no-email'},
  ]) {
    await assert.rejects(apply(owner, {...fields, ...patch}), code('invalid-argument'));
  }
  await assert.rejects(
    birthdayAction(owner, 'birthday.adAdminList', {psigAdsAdmin: true}),
    code('permission-denied'),
  );
  await assert.rejects(
    birthdayAction(owner, 'birthday.adAdminApprove', {received: true}),
    code('permission-denied'),
  );
});

test(
  'paid birthday shop directory, applicant isolation and owner-only birthday alerts',
  {
    skip: !local && 'Requires a local Firestore emulator.',
    timeout: 60000,
  },
  async (t) => {
    assert.match(local, /^(localhost|127\.0\.0\.1):\d+$/);
    const projectId = 'demo-ads-' + randomUUID().slice(0, 8),
      app = initializeApp({projectId}, projectId);
    t.after(() => deleteApp(app));
    const db = getFirestore(app);
    const person = (uid, admin = false) => ({uid, db, auth: {token: admin ? {psigAdsAdmin: true} : {}}});
    const owner = person('advertiser'),
      user = person('guardian'),
      admin = person('admin', true);
    const call = (ctx, name, data = {}) => birthdayAction(ctx, 'birthday.' + name, data);
    const now = Date.now(),
      date = (ms) => new Date(ms).toISOString(),
      day = 86400000;
    const quote = {
      amountKrw: 77000,
      currency: 'KRW',
      startsAt: date(now - day),
      endsAt: date(now + day),
      invoiceRef: 'TEST-INVOICE-1',
      paymentInstructions: '운영자가 별도로 안내한 청구 내용',
    };
    let campaign, receiptId;

    await t.test(
      'birthday opt-in defaults off, requires a real birthday and is not in the consent-based pet projection',
      async () => {
        const data = {id: 'p', name: '봄', species: 'cat', breed: '믹스', birthday: '2020-02-29'};
        assert.equal((await workspaceAction(user, 'pet.save', data)).birthdayReminderEnabled, false);
        assert.equal(
          (await workspaceAction(user, 'pet.save', {...data, birthdayReminderEnabled: true}))
            .birthdayReminderEnabled,
          true,
        );
        await assert.rejects(
          workspaceAction(user, 'pet.save', {...data, birthdayReminderEnabled: 'yes'}),
          code('invalid-argument'),
        );
        const result = await workspaceAction(user, 'pet.page', {});
        assert.equal(result.items[0].birthdayReminderEnabled, true);
        const doc = await db.doc('users/guardian/pets/p').get();
        assert.equal(petView(doc).birthdayReminderEnabled, undefined);
        const stripped = await workspaceAction(user, 'pet.save', {
          ...data,
          birthday: null,
          birthdayReminderEnabled: true,
        });
        assert.equal(stripped.birthdayReminderEnabled, false);
        assert.equal(stripped.birthday, undefined);
      },
    );
    await t.test(
      'application replay and private contact details stay separate from public recommendations',
      async () => {
        const first = await apply(owner, {
          ...fields,
          status: 'approved',
          paymentConfirmed: true,
          amountKrw: 1,
        });
        campaign = first.application.id;
        assert.equal(first.application.status, 'submitted');
        assert.equal(first.application.amountKrw, undefined);
        assert.equal((await apply(owner, fields)).application.id, campaign);
        await assert.rejects(apply(owner, {...fields, title: '다른 신청'}), code('already-exists'));
        assert.equal((await call(user, 'adMine')).applications.length, 0);
        assert.equal((await call(owner, 'adMine')).applications[0].contactEmail, fields.contactEmail);
        assert.equal((await call(user, 'shops')).shops.length, 0);
        assert.equal((await call(admin, 'adAdminList', {status: 'submitted'})).applications.length, 1);
        await assert.rejects(
          call(admin, 'adAdminApprove', {id: campaign, received: true, paymentRef: 'ref'}),
          code('failed-precondition'),
        );
        for (const bad of [
          {amountKrw: 1.5},
          {amountKrw: 0},
          {currency: 'USD'},
          {endsAt: quote.startsAt},
        ]) {
          await assert.rejects(
            call(admin, 'adAdminQuote', {id: campaign, ...quote, ...bad}),
            code('invalid-argument'),
          );
        }
        const billed = await call(admin, 'adAdminQuote', {id: campaign, ...quote});
        assert.equal(billed.application.status, 'awaiting_payment');
        assert.equal(billed.application.amountKrw, 77000);
        assert.equal(
          (await call(admin, 'adAdminQuote', {id: campaign, ...quote})).application.invoiceRef,
          'TEST-INVOICE-1',
        );
        await assert.rejects(
          call(admin, 'adAdminQuote', {id: campaign, ...quote, amountKrw: 1}),
          code('failed-precondition'),
        );
        assert.deepEqual((await call(user, 'shops', {species: 'dog'})).shops, []);
      },
    );
    await t.test(
      'a confirmed deposit grants one immutable placement; filters, timing, pause and anonymous creative projection',
      async () => {
        const approval = {id: campaign, received: true, paymentRef: 'test-deposit-001'};
        await assert.rejects(call(owner, 'adAdminApprove', approval), code('permission-denied'));
        await assert.rejects(
          call(admin, 'adAdminApprove', {...approval, received: false}),
          code('failed-precondition'),
        );
        await assert.rejects(
          call(admin, 'adAdminApprove', {...approval, receivedAmountKrw: 80000}),
          code('failed-precondition'),
        );
        const [a, b] = await Promise.all([
          call(admin, 'adAdminApprove', approval),
          call(admin, 'adAdminApprove', approval),
        ]);
        assert.equal(a.application.receivedAt, b.application.receivedAt);
        assert.equal((await db.collection('birthdayAdReceipts').get()).size, 1);
        receiptId = (await db.collection('birthdayAdReceipts').get()).docs[0].id;
        const all = await call(user, 'shops', {
          species: 'dog',
          category: 'cake',
          birthday: '2000-02-02',
          symptoms: 'private',
        });
        assert.equal(all.shops.length, 1);
        const shop = all.shops[0];
        assert.equal(shop.label, '유료 광고');
        assert.deepEqual(
          Object.keys(shop).sort(),
          [
            'id',
            'shopName',
            'title',
            'description',
            'region',
            'categories',
            'species',
            'url',
            'label',
          ].sort(),
        );
        assert.equal((await call(user, 'shops', {species: 'cat'})).shops.length, 0);
        assert.equal((await call(user, 'shops', {category: 'treat'})).shops.length, 0);
        const place = db.doc('birthdayAdPlacements/' + campaign);
        await place.update({startsMs: now + 60000});
        assert.equal((await call(user, 'shops')).shops.length, 0);
        await place.update({startsMs: now - day, endsMs: now - 1});
        assert.equal((await call(user, 'shops')).shops.length, 0);
        await call(admin, 'adAdminPause', {id: campaign});
        assert.equal((await place.get()).exists, false);
        await call(admin, 'adAdminResume', {id: campaign});
        assert.equal((await call(user, 'shops')).shops.length, 1);
        assert.equal((await call(owner, 'adMine')).applications[0].paymentRef, undefined);
        assert.equal((await call(admin, 'adAdminList')).applications[0].paymentRef, approval.paymentRef);
      },
    );
    await t.test(
      'duplicate bank references cannot fund another placement, and unpaid applications can be declined',
      async () => {
        const second = (await apply(owner, {...fields, requestId: 'apply-2'})).application.id;
        await call(admin, 'adAdminQuote', {id: second, ...quote, invoiceRef: 'TEST-SECOND'});
        await assert.rejects(
          call(admin, 'adAdminApprove', {id: second, received: true, paymentRef: ' TEST-DEPOSIT-001 '}),
          code('already-exists'),
        );
        await call(admin, 'adAdminDecline', {id: second, reason: '표시 내용 확인 필요'});
        assert.equal(
          (await call(admin, 'adAdminList', {status: 'declined'})).applications[0].reason,
          '표시 내용 확인 필요',
        );
        await assert.rejects(
          call(admin, 'adAdminApprove', {id: second, received: true, paymentRef: 'unused'}),
          code('failed-precondition'),
        );
        assert.equal((await db.collection('birthdayAdReceipts').get()).size, 1);
        const listed = await call(user, 'shops');
        assert.deepEqual(
          listed.shops.map((x) => x.id),
          [campaign],
        );
      },
    );
    await t.test(
      'page cursors respect shopper filter and account scope; deletion hides campaign immediately',
      async () => {
        const batch = db.batch(),
          privateRows = db.collection('birthdayAdApplications'),
          publicRows = db.collection('birthdayAdPlacements');
        for (let i = 0; i < 27; i++) {
          const key = hash('fixtures', i),
            submitted = now - i - 3 * day;
          batch.set(privateRows.doc(key), {
            ...fields,
            advertiserId: 'fixture',
            status: 'approved',
            submittedMs: submitted,
            submittedAt: date(submitted),
          });
          batch.set(publicRows.doc(key), {
            ...fields,
            advertiserId: 'fixture',
            paymentConfirmed: true,
            filters: ['*:*', 'dog:*', '*:cake', 'dog:cake'],
            startsMs: now - day,
            endsMs: now + day,
          });
        }
        await batch.commit();
        const page = await call(user, 'shops'),
          next = await call(user, 'shops', {cursor: page.nextCursor});
        assert.equal(page.shops.length, 25);
        assert.equal(next.shops.length, 3);
        assert.equal(new Set([...page.shops, ...next.shops].map((x) => x.id)).size, 28);
        await assert.rejects(
          call(user, 'shops', {cursor: page.nextCursor, species: 'cat'}),
          code('invalid-argument'),
        );
        const personal = await call(person('fixture'), 'adMine');
        assert.equal(personal.applications.length, 25);
        await assert.rejects(
          call(owner, 'adMine', {cursor: personal.nextCursor}),
          code('invalid-argument'),
        );
        await db.doc('psigDeletions/advertiser').set({state: 'pending'});
        const onDelete = await call(user, 'shops');
        assert.equal(
          onDelete.shops.some((x) => x.id === campaign),
          false,
        );
        await assert.rejects(call(admin, 'adAdminPause', {id: campaign}), code('failed-precondition'));
        await removeBirthdayAds(owner);
        assert.equal((await privateRows.doc(campaign).get()).exists, false);
        assert.equal((await publicRows.doc(campaign).get()).exists, false);
        const ledger = (await db.doc('birthdayAdReceipts/' + receiptId).get()).data();
        assert.deepEqual(
          Object.keys(ledger).sort(),
          ['amountKrw', 'currency', 'campaignId', 'receivedAt'].sort(),
        );
      },
    );
  },
);

test(
  'Firebase rules do not let an advertiser create a paid placement or inspect a competitor contact',
  {
    skip: process.env.PSIG_TEST_RULES !== 'true' && 'Requires official Auth and Firestore emulators.',
  },
  async (t) => {
    const projectId = process.env.GCLOUD_PROJECT;
    assert.match(projectId, /^demo-[a-z0-9-]+$/);
    const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
    assert.match(authHost, /^(localhost|127\.0\.0\.1):\d+$/);
    assert.match(local, /^(localhost|127\.0\.0\.1):\d+$/);
    const app = initializeApp({projectId}, 'birthday-rules-' + randomUUID()),
      db = getFirestore(app);
    t.after(() => deleteApp(app));
    const auth = await fetch(
      'http://' + authHost + '/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo',
      {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({
          email: randomUUID() + '@example.test',
          password: randomUUID() + 'A1',
          returnSecureToken: true,
        }),
      },
    );
    assert.equal(auth.status, 200);
    const {idToken} = await auth.json();
    const key = randomUUID();
    await db
      .doc('birthdayAdApplications/' + key)
      .set({advertiserId: 'someone-else', contactEmail: 'ops@example.com'});
    const base = 'http://' + local + '/v1/projects/' + projectId + '/databases/(default)/documents/';
    const headers = {Authorization: 'Bearer ' + idToken, 'Content-Type': 'application/json'};
    assert.equal((await fetch(base + 'birthdayAdApplications/' + key, {headers})).status, 403);
    for (const collection of ['birthdayAdPlacements', 'birthdayAdReceipts', 'birthdayAdApplications']) {
      assert.equal(
        (
          await fetch(base + collection + '/' + key, {
            method: 'PATCH',
            headers,
            body: JSON.stringify({fields: {paymentConfirmed: {booleanValue: true}}}),
          })
        ).status,
        403,
      );
    }
  },
);
