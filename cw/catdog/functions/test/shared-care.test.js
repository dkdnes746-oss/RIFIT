'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {execFileSync} = require('node:child_process');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {sharedCareAction, notifySharedCare, removeSharedCare} = require('../shared-care');
const {normalizePhoto} = require('../shared-photo');

const code = (expected) => (error) => error.code === expected;
const local = process.env.FIRESTORE_EMULATOR_HOST;
const date = (ms) => new Date(ms).toISOString();
function jpeg() {
  return execFileSync(require('@ffmpeg-installer/ffmpeg').path, [
    '-hide_banner',
    '-loglevel',
    'error',
    '-f',
    'lavfi',
    '-i',
    'color=c=red:size=64x64',
    '-frames:v',
    '1',
    '-c:v',
    'mjpeg',
    '-threads',
    '1',
    '-f',
    'image2pipe',
    'pipe:1',
  ]);
}
test('photo normalization strips identifying metadata and rejects invalid media', async () => {
  await assert.rejects(
    normalizePhoto(Buffer.from('not an image').toString('base64')),
    code('invalid-argument'),
  );
  const jpg = jpeg(),
    tag = Buffer.from('private-test-location');
  const segment = Buffer.from([255, 254, 0, tag.length + 2]);
  const annotated = Buffer.concat([jpg.subarray(0, 2), segment, tag, jpg.subarray(2)]);
  const normalized = await normalizePhoto(annotated.toString('base64'));
  assert.equal(normalized.readUInt16BE(0), 0xffd8);
  assert.equal(normalized.includes(tag), false);
  assert.ok(normalized.length <= 300 * 1024);
});

test(
  'family and hotel care enforce per-pet consent, staff assignments, dates and attachment scope',
  {
    skip: !local && 'Requires a local Firestore emulator.',
    timeout: 90000,
  },
  async (t) => {
    assert.match(local, /^(localhost|127\.0\.0\.1):\d+$/);
    const projectId = 'demo-shared-' + randomUUID().slice(0, 8);
    const app = initializeApp({projectId}, projectId),
      db = getFirestore(app);
    t.after(() => deleteApp(app));
    const person = (uid, phone) => ({db, uid, auth: {token: {phone_number: phone}}});
    const owner = person('owner', '+821000000001'),
      family = person('family', '+821000000002'),
      viewer = person('viewer', '+821000000003'),
      stranger = person('other', '+821000000004');
    const manager = person('manager'),
      worker = person('worker'),
      otherWorker = person('wrong-staff');
    const run = (user, verb, payload = {}) => sharedCareAction(user, 'shared.' + verb, payload);
    const now = Date.now(),
      daily = db.collection('users/owner/records');
    const petId = 'spring';
    let grant, readOnly, stay, photoId;
    await db
      .doc('users/owner/pets/spring')
      .set({name: '봄', species: 'dog', breed: '믹스', secret: 'private'});
    await daily
      .doc('allowed')
      .set({petId, type: 'water', at: date(now), note: 'water', value: 1, privateField: 'private'});
    await daily.doc('hidden').set({petId, type: 'weight', at: date(now), note: 'private'});
    await daily
      .doc('before')
      .set({petId, type: 'water', at: date(now - 2 * 86400000), note: 'before stay'});
    await daily.doc('other-pet').set({petId: 'another', type: 'water', at: date(now), note: 'other'});
    await db
      .doc('sharedHotels/approved')
      .set({verified: true, active: true, name: '테스트 호텔', region: '서울', license: 'private'});
    await db.doc('sharedHotels/unapproved').set({verified: false, active: true, name: '미승인'});
    for (const [uid, role] of [
      ['worker', 'staff'],
      ['wrong-staff', 'staff'],
      ['manager', 'manager'],
    ]) {
      await db
        .doc('hotelStaff/' + uid)
        .set({hotelId: 'approved', active: true, verified: true, role, name: '직원'});
    }
    const invitation = {
      petId,
      phone: '010-0000-0002',
      role: 'caregiver',
      consent: true,
      sharePhotos: true,
      types: ['note', 'water', 'reminder'],
      requestId: 'invite',
    };
    const hotel = {
      petId,
      hotelId: 'approved',
      consent: true,
      familyView: true,
      sharePhotos: true,
      types: ['water', 'note'],
      requestId: 'stay',
      instructions: '식사 후 물',
      startsAt: date(now - 60000),
      endsAt: date(now + 86400000),
    };
    await t.test(
      'verified-phone invitations, same-pet ownership and no unauthorised reads',
      async () => {
        await assert.rejects(run(stranger, 'invite', invitation), code('permission-denied'));
        await assert.rejects(
          run(owner, 'invite', {...invitation, consent: false}),
          code('failed-precondition'),
        );
        assert.equal((await run(owner, 'snapshot')).hotels.length, 1);
        grant = (await run(owner, 'invite', invitation)).session;
        assert.equal((await run(owner, 'invite', invitation)).session.id, grant.id);
        assert.equal((await run(stranger, 'snapshot')).sessions.length, 0);
        assert.equal((await run(family, 'snapshot')).sessions[0].status, 'pending');
        await assert.rejects(run(stranger, 'accept', {id: grant.id}), code('permission-denied'));
        await assert.rejects(run(family, 'entries', {id: grant.id}), code('permission-denied'));
        assert.equal((await run(family, 'accept', {id: grant.id})).session.canWrite, true);
        const list = await run(family, 'entries', {id: grant.id});
        assert.deepEqual(
          list.entries.map((x) => x.id),
          ['allowed', 'before'],
        );
        assert.equal(list.entries[0].privateField, undefined);
        const shared = (
          await run(family, 'addEntry', {
            id: grant.id,
            type: 'water',
            note: '가족 기록',
            value: 3,
            requestId: 'entry',
          })
        ).entry;
        assert.equal((await daily.doc(shared.id).get()).get('value'), 3);
        assert.equal(
          (
            await run(family, 'addEntry', {
              id: grant.id,
              type: 'water',
              note: '가족 기록',
              value: 3,
              requestId: 'entry',
            })
          ).entry.id,
          shared.id,
        );
        await assert.rejects(
          run(family, 'addEntry', {id: grant.id, type: 'weight', note: '거부', requestId: 'hidden'}),
          code('permission-denied'),
        );
        await daily.doc(shared.id).delete();
        await notifySharedCare(owner, petId);
        assert.equal(
          (await run(family, 'entries', {id: grant.id})).entries.some((x) => x.id === shared.id),
          false,
        );
        const live = (await db.doc('sharedLive/' + grant.id).get()).data();
        assert.deepEqual(Object.keys(live).sort(), ['revision', 'updatedAt']);
        readOnly = (
          await run(owner, 'invite', {
            ...invitation,
            phone: viewer.auth.token.phone_number,
            role: 'viewer',
            types: ['water'],
            sharePhotos: false,
            requestId: 'view',
          })
        ).session;
        await run(viewer, 'accept', {id: readOnly.id});
        await assert.rejects(
          run(viewer, 'addEntry', {id: readOnly.id, type: 'water', value: 1, requestId: 'no'}),
          code('permission-denied'),
        );
      },
    );
    await t.test(
      'the same scheduled occurrence is completed once across family members and retries',
      async () => {
        const due = date(Date.now() + 120000);
        await daily.doc('task').set({
          petId,
          type: 'reminder',
          at: date(now),
          note: '물그릇 확인',
          dueAt: due,
          repeat: {unit: 'day', interval: 1},
        });
        const input = {id: grant.id, recordId: 'task', dueAt: due, requestId: 'once'};
        const [a, b] = await Promise.all([
          run(family, 'completeTask', input),
          run(owner, 'completeTask', {...input, requestId: 'parallel'}),
        ]);
        const current = await daily.doc('task').get();
        assert.ok(a.replayed !== b.replayed);
        assert.equal(Date.parse(current.get('dueAt')) - Date.parse(due), 86400000);
        assert.equal(current.get('lastOccurrence').status, 'done');
        assert.ok(['보호자', '가족 돌봄자'].includes(current.get('lastOccurrence').actorName));
        await assert.rejects(
          run(viewer, 'completeTask', {...input, id: readOnly.id}),
          code('permission-denied'),
        );
        await assert.rejects(
          run(family, 'completeTask', {...input, dueAt: date(now - 10000), requestId: 'stale'}),
          code('failed-precondition'),
        );
        assert.equal((await run(family, 'completeTask', input)).replayed, true);
      },
    );
    await t.test(
      'approved hotel and one assigned worker only; cross-family visibility intersects choice',
      async () => {
        await assert.rejects(
          run(owner, 'requestStay', {...hotel, hotelId: 'unapproved'}),
          code('failed-precondition'),
        );
        stay = (await run(owner, 'requestStay', hotel)).session;
        assert.equal((await run(manager, 'snapshot')).sessions[0].role, 'manager');
        assert.equal((await run(worker, 'snapshot')).sessions.length, 0);
        await assert.rejects(
          run(worker, 'assign', {id: stay.id, staffId: 'worker'}),
          code('permission-denied'),
        );
        assert.equal(
          (await run(manager, 'assign', {id: stay.id, staffId: 'worker'})).session.status,
          'active',
        );
        await assert.rejects(run(otherWorker, 'entries', {id: stay.id}), code('permission-denied'));
        const feed = await run(worker, 'entries', {id: stay.id});
        assert.deepEqual(feed.entries, []);
        assert.equal(
          (await run(family, 'snapshot')).sessions.find((x) => x.id === stay.id).role,
          'family',
        );
        const view = await run(viewer, 'entries', {id: stay.id});
        assert.equal(view.session.sharePhotos, false);
        assert.deepEqual(view.session.types, ['water']);
        await assert.rejects(
          run(family, 'addEntry', {id: stay.id, type: 'water', value: 2, requestId: 'edit'}),
          code('permission-denied'),
        );
        const photo = (
          await run(worker, 'addEntry', {
            id: stay.id,
            type: 'note',
            note: '산책 후',
            photoBase64: jpeg().toString('base64'),
            requestId: 'photo',
          })
        ).entry;
        assert.ok(photo.photoId);
        photoId = photo.photoId;
        assert.equal((await daily.doc(photo.id).get()).exists, false);
        assert.equal((await run(owner, 'photo', {id: stay.id, photoId})).contentType, 'image/jpeg');
        assert.ok((await run(family, 'photo', {id: stay.id, photoId})).base64.length > 30);
        await assert.rejects(run(viewer, 'photo', {id: stay.id, photoId}), code('permission-denied'));
        await assert.rejects(run(stranger, 'photo', {id: stay.id, photoId}), code('permission-denied'));
        await assert.rejects(run(family, 'photo', {id: grant.id, photoId}), code('permission-denied'));
        await db.doc('hotelStaff/worker').update({verified: false});
        await assert.rejects(run(worker, 'entries', {id: stay.id}), code('permission-denied'));
        await db.doc('hotelStaff/worker').update({verified: true});
      },
    );
    await t.test(
      'expiry, immediate revoke, hotel closing, owner archive and actual deletion',
      async () => {
        const future = (
          await run(owner, 'requestStay', {
            ...hotel,
            requestId: 'future',
            startsAt: date(now + 86400000),
            endsAt: date(now + 2 * 86400000),
          })
        ).session;
        await run(manager, 'assign', {id: future.id, staffId: 'worker'});
        await assert.rejects(run(worker, 'entries', {id: future.id}), code('permission-denied'));
        await db
          .doc('careSessions/' + future.id)
          .update({startsMs: now - 2 * 86400000, endsMs: now - 1});
        await assert.rejects(run(worker, 'entries', {id: future.id}), code('permission-denied'));
        await run(owner, 'revoke', {id: grant.id});
        await assert.rejects(run(family, 'entries', {id: grant.id}), code('permission-denied'));
        await assert.rejects(run(family, 'photo', {id: stay.id, photoId}), code('permission-denied'));
        await run(owner, 'close', {id: stay.id});
        await assert.rejects(run(worker, 'entries', {id: stay.id}), code('permission-denied'));
        assert.equal((await run(owner, 'entries', {id: stay.id})).session.canRead, true);
        await db.doc('psigDeletions/owner').set({state: 'pending'});
        await assert.rejects(run(viewer, 'entries', {id: readOnly.id}), code('permission-denied'));
        await removeSharedCare(owner);
        assert.equal(
          (await db.doc('careSessions/' + stay.id + '/photos/' + photoId).get()).exists,
          false,
        );
        assert.equal((await db.doc('sharedLive/' + stay.id).get()).exists, false);
      },
    );
  },
);

test(
  'official client rules expose only live revisions to authorised accounts',
  {
    skip:
      process.env.PSIG_TEST_RULES !== 'true' && 'Requires the official Auth and Firestore emulators.',
  },
  async (t) => {
    const projectId = process.env.GCLOUD_PROJECT;
    assert.match(projectId, /^demo-[a-z0-9-]+$/);
    const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
    assert.match(authHost, /^(localhost|127\.0\.0\.1):\d+$/);
    assert.match(local, /^(localhost|127\.0\.0\.1):\d+$/);
    const app = initializeApp({projectId}, 'rules-' + randomUUID()),
      db = getFirestore(app);
    t.after(() => deleteApp(app));
    const testId = randomUUID(),
      key = 'watch-' + testId,
      hotel = 'hotel-' + testId;
    const make = async () => {
      const resp = await fetch(
        'http://' + authHost + '/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo',
        {
          method: 'POST',
          headers: {'Content-Type': 'application/json'},
          body: JSON.stringify({
            email: randomUUID() + '@example.test',
            password: randomUUID() + 'z',
            returnSecureToken: true,
          }),
        },
      );
      assert.equal(resp.status, 200);
      return resp.json();
    };
    const [owner, member, staff, other] = await Promise.all([make(), make(), make(), make()]);
    const url = 'http://' + local + '/v1/projects/' + projectId + '/databases/(default)/documents/';
    const get = (u, path) => fetch(url + path, {headers: {Authorization: 'Bearer ' + u.idToken}});
    const state = db.doc('careSessions/' + key),
      marker = db.doc('sharedLive/' + key);
    const now = Date.now();
    await state.set({
      ownerId: owner.localId,
      petId: 'p',
      kind: 'family',
      memberId: member.localId,
      status: 'active',
      startsMs: now - 1000,
      endsMs: now + 86400000,
    });
    await marker.set({revision: 1, updatedAt: date(now)});
    assert.equal((await get(owner, 'sharedLive/' + key)).status, 200);
    assert.equal((await get(member, 'sharedLive/' + key)).status, 200);
    assert.equal((await get(other, 'sharedLive/' + key)).status, 403);
    assert.equal((await get(member, 'careSessions/' + key)).status, 403);
    assert.equal((await get(owner, 'sharedLive')).status, 403);
    await state.update({status: 'revoked'});
    assert.equal((await get(member, 'sharedLive/' + key)).status, 403);
    await db
      .doc('hotelStaff/' + staff.localId)
      .set({hotelId: hotel, active: true, verified: true, role: 'staff'});
    await db.doc('sharedHotels/' + hotel).set({active: true, verified: true});
    await state.set({
      ownerId: owner.localId,
      petId: 'p',
      kind: 'hotel',
      hotelId: hotel,
      staffId: staff.localId,
      status: 'active',
      startsMs: now - 10,
      endsMs: now + 86400000,
      familyView: true,
    });
    assert.equal((await get(staff, 'sharedLive/' + key)).status, 200);
    await db
      .doc('sharedFamilies/' + owner.localId + '/pets/p/members/' + member.localId)
      .set({sessionId: key, endsMs: now + 20000});
    assert.equal((await get(member, 'sharedLive/' + key)).status, 200);
    await db.doc('psigDeletions/' + owner.localId).set({state: 'pending'});
    assert.equal((await get(staff, 'sharedLive/' + key)).status, 403);
    assert.equal((await get(member, 'sharedLive/' + key)).status, 403);
  },
);
