'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {execFileSync} = require('node:child_process');
const {GoogleAuth} = require('google-auth-library');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {carePassAction, removeCarePasses} = require('../care-pass');

const code = expected => err => err.code === expected;
const run = (ctx, action, data = {}) => carePassAction(ctx, 'carePass.' + action, data);

test('hospital plan draft keeps original instructions together, adds no medical advice, validates inputs', async () => {
  const ctx = {uid: 'guardian'};
  assert.deepEqual(await run(ctx, 'draft', {sourceText: ' 병원에서 안내한 관찰을 기록하세요.\r\n\n재방문 일정을 확인하세요. '}), {
    items: ['병원에서 안내한 관찰을 기록하세요.', '재방문 일정을 확인하세요.'], source: 'text',
  });
  await assert.rejects(run(ctx, 'draft', {sourceText: 'a'.repeat(501)}), code('invalid-argument'));
  await assert.rejects(run(ctx, 'draft', {sourceText: Array(17).fill('기록').join('\n')}), code('invalid-argument'));
  await assert.rejects(run(ctx, 'draft', {sourceText: 'a'.repeat(4001)}), code('invalid-argument'));
  await assert.rejects(run({}, 'draft', {sourceText: '안내'}), code('unauthenticated'));
  await assert.rejects(run(ctx, 'grantCredit', {}), code('not-found'));
});

const endpoint = process.env.PSIG_TEST_FIRESTORE_HOST || process.env.FIRESTORE_EMULATOR_HOST;
test('14-day care pass transactions, data minimization, permissions and lifecycle', {
  skip: !endpoint && 'Set PSIG_TEST_FIRESTORE_HOST to a loopback Firestore emulator.',
  timeout: 60000,
}, async (t) => {
  assert.match(endpoint, /^(?:127\.0\.0\.1|localhost):\d+$/);
  const projectId = 'demo-pass-' + randomUUID().slice(0, 8), app = initializeApp({projectId}, projectId);
  const db = getFirestore(app);
  db.settings({host: endpoint, ssl: false});
  const previous = process.env.PSIG_CARE_PASS_ENABLED;
  t.after(async () => {
    if (previous === undefined) delete process.env.PSIG_CARE_PASS_ENABLED;
    else process.env.PSIG_CARE_PASS_ENABLED = previous;
    await db.terminate(); await deleteApp(app);
  });
  const owner = {db, uid: 'guardian'};
  const doctor = {db, uid: 'vet-a', isVet: true, auth: {token: {psigVet: true}}};
  const foreign = {db, uid: 'vet-b', isVet: true, auth: {token: {psigVet: true}}};
  const user = db.collection('users').doc(owner.uid);
  const vet = db.collection('vets').doc(doctor.uid);
  const wallet = db.collection('entitlements').doc(owner.uid);
  const start = {petId: 'pet-a', vetId: doctor.uid, requestId: 'booking-1', instructions: ['병원 안내 원문'], consent: true};
  const review = {summary: '선택한 기록을 검토했습니다.', nextSteps: '생활 변화 기록', clinicQuestions: '다음 방문 일정 확인'};
  const balance = async () => (await wallet.get()).get('carePassCredits');
  let pass, ref;
  function action(ctx, name, data = {}) { return run(ctx, name, {id: pass.id, ...data}); }

  await t.test('disabled pilot, unverified vet, unconsented records and other products cannot open an actual pass', async () => {
    delete process.env.PSIG_CARE_PASS_ENABLED;
    await user.collection('pets').doc('pet-a').set({name: '봄', species: 'dog', privateField: 'secret'});
    await vet.set({verified: true, available: true, carePassEnabled: true, name: '예시 수의사', clinic: '예시', privateLicense: 'secret'});
    await db.collection('vets').doc(foreign.uid).set({verified: true, available: true});
    await wallet.set({walkCredits: 20, vetCredits: 10});
    assert.equal((await run(owner, 'list')).enabled, false);
    await assert.rejects(run(owner, 'start', start), code('failed-precondition'));
    process.env.PSIG_CARE_PASS_ENABLED = 'true';
    await assert.rejects(run(owner, 'start', {...start, consent: false}), code('failed-precondition'));
    await assert.rejects(run(owner, 'start', {...start, vetId: foreign.uid}), code('failed-precondition'));
    await assert.rejects(run(owner, 'start', {...start, credits: 9}), code('resource-exhausted'));
    await wallet.update({carePassCredits: 2});
  });
  await t.test('JPEG draft requires scoped consent and a pass, removes metadata, caps usage and fails closed on unclear OCR', async (photoTest) => {
    const old = process.env.PSIG_CARE_PASS_PHOTO_ENABLED;
    photoTest.after(() => {
      if (old === undefined) delete process.env.PSIG_CARE_PASS_PHOTO_ENABLED; else process.env.PSIG_CARE_PASS_PHOTO_ENABLED = old;
    });
    process.env.PSIG_CARE_PASS_PHOTO_ENABLED = 'true';
    const jpeg = execFileSync(require('@ffmpeg-installer/ffmpeg').path, [
      '-v', 'error', '-f', 'lavfi', '-i', 'color=black:size=128x128', '-frames:v', '1', '-threads', '1',
      '-c:v', 'mjpeg', '-f', 'image2pipe', 'pipe:1',
    ]);
    const metadata = Buffer.from('private-location-identifier');
    const photoBase64 = Buffer.concat([jpeg.subarray(0, 2), Buffer.from([255, 254, 0, metadata.length + 2]), metadata, jpeg.subarray(2)]).toString('base64');
    const input = {photoBase64, photoConsent: true};
    const ctx = {...owner, projectId};
    let calls = 0, answer = {uncertain: false, items: ['병원 원문을 확인하세요.']};
    photoTest.mock.method(GoogleAuth.prototype, 'request', async (config) => {
      calls++;
      assert.ok(config.url.startsWith('https://aiplatform.googleapis.com/v1/projects/' + projectId));
      const part = config.data.contents[0].parts[0].inlineData;
      assert.equal(part.mimeType, 'image/jpeg');
      assert.equal(Buffer.from(part.data, 'base64').includes(metadata), false);
      assert.equal(config.data.generationConfig.responseMimeType, 'application/json');
      return {data: {candidates: [{finishReason: 'STOP', content: {parts: [{text: JSON.stringify(answer)}]}}]}};
    });
    await assert.rejects(run(ctx, 'draft', {...input, photoConsent: false}), code('failed-precondition'));
    await assert.rejects(run(ctx, 'draft', {...input, photoBase64: 'AAAA'}), code('invalid-argument'));
    await assert.rejects(run(ctx, 'draft', {...input, photoBase64: 'a'.repeat(409601)}), code('invalid-argument'));
    await assert.rejects(run({...ctx, uid: 'unpaid'}, 'draft', input), code('resource-exhausted'));
    assert.equal(calls, 0);
    const result = await run(ctx, 'draft', input);
    assert.deepEqual(result, {items: answer.items, source: 'photo'});
    const profile = (await user.get()).data();
    assert.deepEqual(Object.keys(profile.carePassPhotoUsage).sort(), ['count', 'day']);
    assert.ok(!JSON.stringify(profile).includes(answer.items[0]));
    answer = {uncertain: true, items: ['추측한 문구']};
    await assert.rejects(run(ctx, 'draft', input), code('failed-precondition'));
    await assert.rejects(run(ctx, 'draft', input), code('failed-precondition'));
    await assert.rejects(run(ctx, 'draft', input), code('resource-exhausted'));
    assert.equal(calls, 3);
  });
  await t.test('concurrent starts and repeated submissions consume exactly one verified credit', async () => {
    const [a, b] = await Promise.all([run(owner, 'start', start), run(owner, 'start', start)]);
    pass = a.pass; ref = db.collection('carePasses').doc(pass.id);
    assert.equal(pass.id, b.pass.id);
    assert.equal(await balance(), 1);
    assert.equal(pass.currentDay, 1);
    assert.equal(pass.pet.privateField, undefined);
    const due = new Date(pass.checkpoints.D7.dueAt);
    assert.equal(due.getUTCHours(), 15); // Midnight in Korea.
    assert.equal(Date.parse(pass.checkpoints.D14.dueAt) - due.getTime(), 7 * 86400000);
    await assert.rejects(run(owner, 'start', {...start, instructions: ['다른 항목']}), code('already-exists'));
    assert.equal((await run(owner, 'list')).vets[0].privateLicense, undefined);
    await assert.rejects(action(owner, 'report'), code('failed-precondition'));
  });
  await t.test('sharing is stage-locked, single-pet and explicit; assigned vet sees only frozen selections', async () => {
    const {pass: first} = await action(owner, 'checkIn', {day: 1, value: 'same', done: [0]});
    const {pass: again} = await action(owner, 'checkIn', {day: 1, value: 'same'});
    assert.deepEqual(first.checkIns, again.checkIns);
    assert.deepEqual(first.checkIns['1'].done, [0]);
    await assert.rejects(action(owner, 'checkIn', {day: 1, value: 'same', done: [2]}), code('invalid-argument'));
    await assert.rejects(action(owner, 'checkIn', {day: 1, value: 'same', done: [0, 0]}), code('invalid-argument'));
    assert.equal((await run(doctor, 'list')).passes[0].checkIns, undefined);
    assert.equal((await run({...doctor, auth: {token: {}}}, 'list')).passes.length, 0);
    await assert.rejects(action(owner, 'checkIn', {day: 2, value: 'same'}), code('failed-precondition'));
    await assert.rejects(action(doctor, 'checkIn', {day: 1, value: 'same'}), code('not-found'));
    await assert.rejects(action(owner, 'share', {stage: 'D7', recordIds: [], consent: true}), code('failed-precondition'));
    // Advance only the fixture's timestamps. The production API accepts no user-supplied clock.
    const earlier = new Date(Date.now() - 6 * 86400000).toISOString();
    await ref.update({startedAt: earlier, 'checkpoints.D7.dueAt': earlier});
    const records = user.collection('records');
    await records.doc('kept').set({petId: 'pet-a', type: 'food', note: '선택한 기록', privateAttachment: 'secret'});
    await records.doc('private').set({petId: 'pet-a', type: 'food', note: '공유하지 않은 메모'});
    await records.doc('foreign').set({petId: 'pet-b', note: '다른 반려동물'});
    const share = {stage: 'D7', recordIds: ['kept'], consent: true};
    await assert.rejects(action(owner, 'share', {...share, consent: false}), code('failed-precondition'));
    await assert.rejects(action(owner, 'share', {...share, recordIds: ['foreign']}), code('not-found'));
    await vet.update({verified: false});
    await assert.rejects(action(owner, 'share', share), code('failed-precondition'));
    await vet.update({verified: true});
    const replies = await Promise.all([action(owner, 'share', share), action(owner, 'share', share)]);
    assert.equal(replies[0].pass.checkpoints.D7.sharedAt, replies[1].pass.checkpoints.D7.sharedAt);
    await assert.rejects(action(owner, 'share', {...share, recordIds: ['private']}), code('already-exists'));
    await assert.rejects(action(owner, 'checkIn', {day: 1, value: 'worse'}), code('failed-precondition'));
    await records.doc('kept').update({note: '개인 수정 내용'});
    const assigned = (await run(doctor, 'list')).passes[0];
    assert.equal(assigned.checkpoints.D7.sharedRecords[0].note, '선택한 기록');
    assert.equal(assigned.checkpoints.D7.sharedCheckIns[0].value, 'same');
    assert.ok(!JSON.stringify(assigned).includes('공유하지 않은 메모'));
    assert.ok(!JSON.stringify(assigned).includes('secret'));
    assert.equal(assigned.checkpoints.D7.shareFingerprint, undefined);
    assert.equal((await run(foreign, 'list')).passes.length, 0);
  });
  await t.test('both independently authorized reviews are immutable, PDF contains confirmed dated records and check-ins only', async () => {
    const before = new Date(Date.now() - 13 * 86400000).toISOString();
    await ref.update({startedAt: before, 'checkpoints.D14.dueAt': before});
    await action(owner, 'checkIn', {day: 14, value: 'better'});
    await action(owner, 'share', {stage: 'D14', recordIds: [], consent: true});
    await assert.rejects(action(owner, 'review', {...review, stage: 'D7'}), code('not-found'));
    await assert.rejects(action(foreign, 'review', {...review, stage: 'D7'}), code('not-found'));
    await assert.rejects(action({...doctor, auth: {token: {}}}, 'review', {...review, stage: 'D7'}), code('not-found'));
    await assert.rejects(action(doctor, 'review', {...review, stage: 'D14'}), code('failed-precondition'));
    await action(doctor, 'review', {...review, stage: 'D7'});
    await assert.rejects(action(doctor, 'review', {...review, stage: 'D7', summary: '수정'}), code('already-exists'));
    const [a, b] = await Promise.all([action(doctor, 'review', {...review, stage: 'D14'}), action(doctor, 'review', {...review, stage: 'D14'})]);
    assert.equal(a.pass.completedAt, b.pass.completedAt);
    const {report} = await action(owner, 'report');
    assert.equal(report.checkpoints.D7.review.summary, review.summary);
    assert.equal(report.checkpoints.D14.review.clinicQuestions, review.clinicQuestions);
    assert.deepEqual(report.checkIns.map(v => v.day), [1, 14]);
    assert.deepEqual(report.checkIns[0].done, [0]);
    assert.equal(report.checkpoints.D7.sharedRecords.length, 1);
    assert.equal(report.vetName, '예시 수의사');
    await assert.rejects(action(foreign, 'report'), code('not-found'));
  });
  await t.test('deleting, unverified, or retired accounts cannot read shared data; interrupted service returns just one credit', async () => {
    const {pass: unfinished} = await run(owner, 'start', {...start, requestId: 'second'});
    assert.equal(await balance(), 0);
    await vet.update({verified: false});
    assert.equal((await run(doctor, 'list')).passes.length, 0);
    await assert.rejects(action(doctor, 'report'), code('not-found'));
    await vet.update({verified: true});
    const del = db.collection('psigDeletions');
    await del.doc(owner.uid).set({state: 'pending'});
    assert.equal((await run(doctor, 'list')).passes.length, 0);
    await assert.rejects(action(doctor, 'report'), code('not-found'));
    await del.doc(owner.uid).delete();
    await del.doc(doctor.uid).set({state: 'pending'});
    const pending = db.collection('carePasses').doc(unfinished.id);
    await pending.update({'checkpoints.D7.dueAt': new Date(0).toISOString()});
    await assert.rejects(run(owner, 'share', {id: unfinished.id, stage: 'D7', recordIds: [], consent: true}), code('failed-precondition'));
    await Promise.all([removeCarePasses(doctor), removeCarePasses(doctor)]);
    assert.equal(await balance(), 1);
    assert.equal((await pending.get()).get('status'), 'cancelled');
    assert.equal((await ref.get()).get('status'), 'completed');
    assert.equal((await ref.get()).get('vetId'), null);
    await assert.rejects(run(doctor, 'list'), code('failed-precondition'));
    await removeCarePasses(owner);
    assert.equal((await ref.get()).exists, false);
    assert.equal((await pending.get()).exists, false);
  });
});
