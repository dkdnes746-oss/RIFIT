'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {workspaceAction} = require('../workspace');
const {adviceAction, consultationPage, expireAdvice} = require('../advice');
const {accountDelete, completeDeletion, device, notify} = require('../psig-account');
const {id, iso} = require('../care-data');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');

function code(expected) {
  return (error) => error.code === expected;
}

test('reject malformed IDs and dates before any database access', () => {
  for (const invalid of ['a/b', '..', '', null]) {
    assert.throws(() => id(invalid), code('invalid-argument'));
  }
  assert.throws(() => iso('tomorrow', '날짜'), code('invalid-argument'));
  assert.throws(() => iso('2026-02-30', '날짜'), code('invalid-argument'));
  assert.equal(iso('2026-01-01T12:30:00+09:00', '날짜'), '2026-01-01T03:30:00.000Z');
});

const localEndpoint = process.env.PSIG_TEST_FIRESTORE_HOST || process.env.FIRESTORE_EMULATOR_HOST;
test(
  'authenticated PSIG care workflow and permissions',
  {
    skip:
      !localEndpoint &&
      'Set PSIG_TEST_FIRESTORE_HOST to a loopback Firestore emulator to run integration coverage.',
    timeout: 60000,
  },
  async (t) => {
    assert.match(localEndpoint, /^(localhost|127\.0\.0\.1):\d+$/);
    const projectId = 'demo-psig-' + randomUUID().slice(0, 8);
    const app = initializeApp({projectId}, projectId);
    const db = getFirestore(app);
    db.settings({host: localEndpoint, ssl: false});
    const priorGate = process.env.PSIG_ADVICE_ENABLED;
    process.env.PSIG_ADVICE_ENABLED = 'true';
    t.after(async () => {
      if (priorGate === undefined) delete process.env.PSIG_ADVICE_ENABLED;
      else process.env.PSIG_ADVICE_ENABLED = priorGate;
      await deleteApp(app);
    });
    const endpoint = (uid, isVet = false) => ({
      db,
      uid,
      isVet,
      auth: {token: {auth_time: Date.now() / 1000}},
    });
    const owner = endpoint('guardian'),
      vet = endpoint('vet-one', true),
      other = endpoint('another-guardian');
    const vetRef = db.collection('vets').doc(vet.uid);
    const wallet = db.collection('entitlements').doc(owner.uid);
    const profile = {
      name: '예시 수의사',
      clinic: '예시 동물병원',
      verified: true,
      available: true,
      expectedHours: 12,
      privateLicense: 'private-license',
    };
    const request = {
      petId: 'pet-one',
      vetId: vet.uid,
      question: '요즘 활동 변화를 어떻게 기록할까요?',
      recordIds: ['r1'],
      reportId: 'summary',
      consent: true,
      urgentFlags: [],
      requestId: 'one',
    };
    const at = '2026-01-01T00:00:00.000Z';
    let consultation;
    const create = (ctx, payload) => adviceAction(ctx, 'advice.create', payload);
    const act = (ctx, verb, id, extra = {}) => adviceAction(ctx, 'advice.' + verb, {id, ...extra});
    const credit = async () => (await wallet.get()).get('vetCredits');

    await t.test('personal records, scoped paging and well-formed safe projections', async () => {
      await vetRef.set(profile);
      await db
        .collection('vets')
        .doc('pending-vet')
        .set({...profile, verified: false});
      await wallet.set({vetCredits: 4});
      const pet = await workspaceAction(owner, 'pet.save', {
        id: 'pet-one',
        name: '봄',
        species: 'dog',
        breed: '믹스',
        birthday: '2020-01-03',
      });
      assert.equal(pet.name, '봄');
      await assert.rejects(
        workspaceAction(owner, 'pet.save', {name: '토토', species: 'rabbit'}),
        code('invalid-argument'),
      );
      for (const record of ['r1', 'r2']) {
        await workspaceAction(owner, 'record.save', {
          id: record,
          petId: 'pet-one',
          type: 'activity',
          note: record,
          at,
        });
      }
      const report = db.doc('users/guardian/reports/summary');
      await report.set({
        petId: 'pet-one',
        kind: 'walk',
        status: 'ready',
        observations: ['관찰'],
        followUp: ['기록'],
        nextAction: '기록',
        at,
        rawVideo: 'private/path',
      });
      await assert.rejects(
        workspaceAction(other, 'record.save', {petId: 'pet-one', type: 'note', note: '타인', at}),
        code('not-found'),
      );
      await workspaceAction(other, 'record.delete', {id: 'r1'});
      const page = await workspaceAction(owner, 'snapshot', {});
      assert.equal(page.records.length, 2);
      assert.equal(page.adviceEnabled, true);
      assert.equal(page.vets.length, 1);
      assert.equal(page.vets[0].privateLicense, undefined);
      assert.equal(page.reports[0].rawVideo, undefined);
      assert.equal((await workspaceAction(other, 'snapshot', {})).pets.length, 0);
    });

    await t.test('water and walk measurements validate units and remain scoped to the pet', async () => {
      for (const [type, value] of [ ['water', 230], ['walk', 24.5] ]) {
        const payload = {id: 'metric-' + type, petId: 'pet-one', type, value, at};
        for (const invalid of [null, '24', 0, -1, Infinity, type === 'walk' ? 1441 : 1000001]) {
          await assert.rejects(workspaceAction(owner, 'record.save', {...payload, value: invalid}),
            code('invalid-argument'));
        }
        await assert.rejects(workspaceAction(other, 'record.save', payload), code('not-found'));
        assert.equal((await workspaceAction(owner, 'record.save', payload)).value, value);
        assert.equal((await workspaceAction(owner, 'record.save', payload)).id, payload.id);
        const {items} = await workspaceAction(owner, 'record.page', {});
        assert.deepEqual(items.filter((row) => row.type === type).map((row) => row.value), [value]);
        await workspaceAction(owner, 'record.delete', {id: payload.id});
      }
    });

    await t.test(
      'private video preparation signs exact owner, length, type and first write only',
      async () => {
        const {generateKeyPairSync} = require('node:crypto');
        const {cert} = require('firebase-admin/app');
        const {getStorage} = require('firebase-admin/storage');
        const {prepareUpload} = require('../private-upload');
        const storageApp = initializeApp(
          {
            projectId,
            storageBucket: projectId + '.appspot.com',
            credential: cert({
              projectId,
              clientEmail: 'test@example.invalid',
              privateKey: generateKeyPairSync('rsa', {modulusLength: 2048}).privateKey.export({
                format: 'pem',
                type: 'pkcs8',
              }),
            }),
          },
          'sign-' + projectId,
        );
        try {
          const ctx = {...owner, bucket: getStorage(storageApp).bucket()};
          for (const data of [
            {extension: 'exe', size: 12},
            {extension: 'mp4', size: 0},
            {extension: 'mp4', size: 26214401},
          ]) {
            await assert.rejects(prepareUpload(ctx, data), code('invalid-argument'));
          }
          const upload = await prepareUpload(ctx, {extension: 'mp4', size: 24});
          assert.match(upload.path, /^users\/guardian\/videos\/[a-f0-9-]{36}\.mp4$/);
          const url = new URL(upload.url);
          assert.equal(url.protocol, 'https:');
          assert.equal(url.host, 'storage.googleapis.com');
          assert.equal(url.pathname, '/' + projectId + '.appspot.com/' + upload.path);
          assert.equal(url.searchParams.get('X-Goog-Algorithm'), 'GOOG4-RSA-SHA256');
          assert.equal(
            url.searchParams.get('X-Goog-SignedHeaders'),
            'content-length;content-type;host;x-goog-if-generation-match',
          );
          assert.ok(
            Number(url.searchParams.get('X-Goog-Expires')) >= 598 &&
              Number(url.searchParams.get('X-Goog-Expires')) <= 600,
          );
          assert.deepEqual(upload.headers, {
            'Content-Length': '24',
            'Content-Type': 'video/mp4',
            'x-goog-if-generation-match': '0',
          });
          const root = db.doc('users/' + ctx.uid);
          assert.equal((await root.get()).get('uploadCount'), 1);
          await assert.rejects(
            prepareUpload(
              {
                ...ctx,
                bucket: {
                  file: () => ({
                    getSignedUrl: async () => {
                      throw Error('signing failed');
                    },
                  }),
                },
              },
              {extension: 'mp4', size: 24},
            ),
            code('unavailable'),
          );
          assert.equal((await root.get()).get('uploadCount'), 1);
          await root.update({uploadCount: 24});
          await assert.rejects(
            prepareUpload(ctx, {extension: 'mp4', size: 24}),
            code('resource-exhausted'),
          );
        } finally {
          await deleteApp(storageApp);
        }
      },
    );

    await t.test(
      'consent, urgent findings, intake gate, balance, ownership and duplicate IDs',
      async () => {
        await assert.rejects(create(owner, {...request, consent: false}), code('failed-precondition'));
        await assert.rejects(
          create(owner, {...request, urgentFlags: ['collapse']}),
          code('failed-precondition'),
        );
        await assert.rejects(create(owner, {...request, recordIds: ['missing']}), code('not-found'));
        await assert.rejects(
          create(owner, {...request, vetId: 'pending-vet'}),
          code('failed-precondition'),
        );
        await assert.rejects(create(other, request), code('not-found'));
        const report = db.doc('users/guardian/reports/summary');
        await report.update({status: 'urgent'});
        await assert.rejects(create(owner, request), code('failed-precondition'));
        await report.update({status: 'ready'});
        process.env.PSIG_ADVICE_ENABLED = 'false';
        await assert.rejects(create(owner, request), code('failed-precondition'));
        process.env.PSIG_ADVICE_ENABLED = 'true';
        consultation = await create(owner, request);
        assert.equal(consultation.sharedRecords.length, 1);
        assert.equal(consultation.sharedRecords[0].id, 'r1');
        assert.equal(consultation.report.rawVideo, undefined);
        assert.equal(consultation.reservation, undefined);
        assert.equal(consultation.ownerId, undefined);
        assert.equal((await create(owner, request)).id, consultation.id);
        await assert.rejects(create(owner, {...request, question: '다른 요청'}), code('already-exists'));
        assert.equal(await credit(), 3);
      },
    );

    await t.test('only assigned and currently verified vets share the selected records', async () => {
      const ref = consultation.id;
      assert.equal((await consultationPage(other)).length, 0);
      assert.equal((await consultationPage({...vet, isVet: false})).length, 0);
      assert.equal((await consultationPage(vet))[0].mine, false);
      await assert.rejects(act(other, 'cancel', ref), code('not-found'));
      await assert.rejects(act(other, 'reply', ref, {answer: '잘못된 답변'}), code('not-found'));
      await assert.rejects(
        act({...vet, isVet: false}, 'reply', ref, {answer: '미검증'}),
        code('not-found'),
      );
      await vetRef.update({verified: false});
      await assert.rejects(
        act(vet, 'askInfo', ref, {question: '일시를 적어주세요.'}),
        code('not-found'),
      );
      await vetRef.update({verified: true});
      assert.equal(
        (await act(vet, 'askInfo', ref, {question: '일시를 적어주세요.'})).status,
        'awaiting_info',
      );
      assert.equal(
        (await act(owner, 'provideInfo', ref, {information: '어제 오후'})).status,
        'requested',
      );
      assert.equal(
        (await act(vet, 'reply', ref, {answer: '활동 시각을 기록해 주세요.'})).status,
        'answered',
      );
      assert.equal(
        (await act(vet, 'reply', ref, {answer: '활동 시각을 기록해 주세요.'})).status,
        'answered',
      );
      await assert.rejects(act(owner, 'cancel', ref), code('failed-precondition'));
      assert.equal(await credit(), 3);
    });

    await t.test(
      'cancellations, expiry and deletion do not duplicate or resurrect credits',
      async () => {
        const c = await create(owner, {...request, requestId: 'two'});
        assert.equal(await credit(), 2);
        assert.equal((await act(owner, 'cancel', c.id)).status, 'cancelled');
        await act(owner, 'cancel', c.id);
        assert.equal(await credit(), 3);
        assert.equal(
          (await consultationPage(vet)).some((row) => row.id === c.id),
          false,
        );
        const exp = await create(owner, {...request, requestId: 'three'});
        await db.doc('consultations/' + exp.id).update({expectedAt: at});
        assert.equal((await expireAdvice({db})).expired, 1);
        assert.equal((await expireAdvice({db})).expired, 0);
        assert.equal(await credit(), 3);
      },
    );

    await t.test(
      'concurrent requests reserve once and a withdrawn assigned vet restores one credit',
      async () => {
        const second = endpoint('vet-two', true),
          vetDoc = db.doc('vets/' + second.uid);
        await vetDoc.set(profile);
        await wallet.update({vetCredits: 0});
        const input = {...request, vetId: second.uid, requestId: 'concurrent'};
        await assert.rejects(create(owner, input), code('resource-exhausted'));
        await wallet.update({vetCredits: 3});
        const [first, repeat] = await Promise.all([create(owner, input), create(owner, input)]);
        assert.equal(first.id, repeat.id);
        assert.equal(await credit(), 2);
        await accountDelete(second, {confirm: true});
        await assert.rejects(
          create(owner, {...input, requestId: 'after-withdrawal'}),
          code('failed-precondition'),
        );
        const task = db.doc('psigDeletions/' + second.uid);
        const cleanup = {
          ...second,
          bucket: {deleteFiles: async () => {}},
          authClient: {deleteUser: async () => {}},
        };
        await completeDeletion(cleanup, task);
        await completeDeletion(cleanup, task);
        const closed = await db.doc('consultations/' + first.id).get();
        assert.equal(closed.get('status'), 'cancelled');
        assert.equal(closed.get('vetId'), null);
        assert.equal(await credit(), 3);
      },
    );
    await t.test(
      'device transfer removes stale notification recipient and messages omit health details',
      async () => {
        const token = 'test-firebase-token-device-0001';
        assert.deepEqual(await device(owner, 'notification.register', {token}), {registered: true});
        let messages = [];
        const messaging = {
          sendEachForMulticast: async (payload) => {
            messages.push(payload);
            return {responses: [{success: true}]};
          },
        };
        await notify({...vet, messaging}, owner.uid);
        assert.deepEqual(messages[0].data, {screen: 'inbox'});
        assert.equal(JSON.stringify(messages).includes('pet-one'), false);
        await device(other, 'notification.register', {token});
        await device(owner, 'notification.unregister', {token});
        await notify({...vet, messaging}, owner.uid);
        assert.equal(messages.length, 1);
        await notify({...vet, messaging}, other.uid);
        assert.equal(messages.length, 2);
      },
    );

    await t.test(
      'deletion requires recent sign-in, blocks sharing and purges personal records',
      async () => {
        await assert.rejects(accountDelete(owner, {confirm: false}), code('invalid-argument'));
        await assert.rejects(
          accountDelete({...owner, auth: {token: {auth_time: 1}}}, {confirm: true}),
          code('failed-precondition'),
        );
        const exp = await create(owner, {...request, requestId: 'four'});
        const ref = db.doc('consultations/' + exp.id);
        await accountDelete(owner, {confirm: true});
        await assert.rejects(
          workspaceAction(owner, 'pet.save', {name: '가을', species: 'cat'}),
          code('failed-precondition'),
        );
        assert.equal((await consultationPage(vet)).length, 0);
        await assert.rejects(act(vet, 'reply', exp.id, {answer: '이전 요청'}), code('not-found'));
        await ref.update({expectedAt: at});
        await expireAdvice({db});
        assert.equal(await credit(), 2);
        const uid = owner.uid,
          removed = [];
        const task = db.doc('psigDeletions/' + uid);
        const cleanup = {
          ...owner,
          bucket: {deleteFiles: async (opt) => removed.push(opt.prefix)},
          authClient: {deleteUser: async (id) => removed.push(id)},
        };
        await completeDeletion(cleanup, task);
        await completeDeletion(cleanup, task);
        assert.deepEqual(removed, ['users/guardian/', 'guardian']);
        assert.equal((await task.get()).get('state'), 'complete');
        assert.equal((await db.doc('users/guardian/records/r1').get()).exists, false);
        assert.equal((await ref.get()).exists, false);
        assert.equal((await wallet.get()).exists, false);
        assert.equal((await vetRef.get()).exists, true);
      },
    );
  },
);

test(
  'callable entry derives vet rights from both a server claim and a verified directory entry',
  {
    skip: !localEndpoint && 'Requires a local Firestore emulator.',
  },
  async (t) => {
    assert.match(localEndpoint, /^(localhost|127\.0\.0\.1):\d+$/);
    const projectId = 'demo-calls-' + randomUUID().slice(0, 8);
    const oldConfig = process.env.FIREBASE_CONFIG;
    process.env.FIREBASE_CONFIG = JSON.stringify({projectId, storageBucket: projectId + '.appspot.com'});
    const app = initializeApp({projectId, storageBucket: projectId + '.appspot.com'});
    const db = getFirestore(app);
    db.settings({host: localEndpoint, ssl: false});
    t.after(async () => {
      await deleteApp(app);
      if (oldConfig === undefined) delete process.env.FIREBASE_CONFIG;
      else process.env.FIREBASE_CONFIG = oldConfig;
    });
    const {psigAction} = require('../index');
    const call = (auth, action, data = {}) => psigAction.run({auth, data: {action, data}});
    await assert.rejects(call(null, 'snapshot'), code('unauthenticated'));
    await assert.rejects(call({uid: 'invalid/id', token: {}}, 'snapshot'), code('unauthenticated'));
    await assert.rejects(
      call({uid: 'guest', token: {firebase: {sign_in_provider: 'anonymous'}}}, 'snapshot'),
      code('unauthenticated'),
    );
    const vet = {uid: 'doctor', token: {psigVet: true}};
    assert.equal((await call(vet, 'snapshot', {isVet: true})).isVet, false);
    await db.doc('vets/doctor').set({name: '예시', verified: true, available: true});
    assert.equal((await call({...vet, token: {}}, 'snapshot', {isVet: true})).isVet, false);
    assert.equal((await call(vet, 'snapshot')).isVet, true);
    await assert.rejects(call(vet, 'unknown.action'), code('not-found'));
    await db.doc('psigDeletions/doctor').set({state: 'pending'});
    await assert.rejects(call(vet, 'snapshot'), code('failed-precondition'));
  },
);
