'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {createDailyCareHandlers, normalizeDailyRecord} = require('../daily-care');
const {workspaceAction} = require('../workspace');
const {sharedCareAction} = require('../shared-care');

const at = '2026-01-01T01:00:00.000Z';
const firstDue = '2026-01-01T03:30:00.000Z';
const med = {
  type: 'reminder',
  reminderKind: 'medication',
  petId: 'spring',
  note: '보호자가 입력한 아침 복약',
  at,
  dueAt: firstDue,
};
const code = (expected) => (error) => error.code === expected;

test('medication validation is explicit and regular reminders preserve their existing format', () => {
  assert.equal(normalizeDailyRecord(med).notifyEnabled, true);
  assert.equal(normalizeDailyRecord({...med, notifyEnabled: false}).notifyEnabled, false);
  for (const invalid of [
    {note: ' '},
    {dueAt: null},
    {dueAt: 'not-a-date'},
    {type: 'food'},
    {reminderKind: 'unrecognised'},
    {notifyEnabled: 1},
    {repeat: {unit: 'month'}},
    {repeat: {unit: 'week', interval: 2}},
  ]) {
    assert.throws(() => normalizeDailyRecord({...med, ...invalid}), code('invalid-argument'));
  }
  assert.throws(
    () => normalizeDailyRecord({...med, reminderKind: null, notifyEnabled: true}),
    code('invalid-argument'),
  );
  const legacy = normalizeDailyRecord({type: 'reminder', petId: med.petId, note: '정기 검진', at});
  assert.equal(Object.hasOwn(legacy, 'reminderKind'), false);
  assert.equal(Object.hasOwn(legacy, 'notifyEnabled'), false);
});

const local = process.env.FIRESTORE_EMULATOR_HOST;
test(
  'medication storage, private access, paging and schedule conflicts',
  {
    skip: !local && 'Requires local Firestore emulator.',
    timeout: 55000,
  },
  async (t) => {
    assert.match(local, /^(localhost|127\.0\.0\.1):\d+$/);
    const projectId = 'demo-med-' + randomUUID().slice(0, 8),
      app = initializeApp({projectId}, projectId);
    t.after(() => deleteApp(app));
    const db = getFirestore(app);
    const owner = {db, uid: 'guardian', auth: {token: {phone_number: '+821000000101'}}};
    const family = {db, uid: 'family', auth: {token: {phone_number: '+821000000102'}}};
    await db.doc('users/guardian/pets/spring').set({name: '봄', species: 'cat', breed: '믹스'});
    const save = (data) => workspaceAction(owner, 'record.save', data);
    const run = createDailyCareHandlers({now: () => new Date('2026-01-01T03:40:00.000Z')});
    const resolve = (record, dueAt, status, token) =>
      run(owner, 'reminder.occurrence', {
        id: record,
        dueAt,
        status,
        requestId: token,
        ...(status === 'snoozed' ? {snoozeMinutes: 30} : {}),
      });
    const docs = db.collection('users/guardian/records');
    await t.test(
      'one-time completion survives alarm and label edits; rescheduling preserves history',
      async () => {
        const saved = await save({...med, id: 'once'});
        assert.equal(saved.notifyEnabled, true);
        const occurred = await resolve('once', firstDue, 'done', 'done-1');
        const disable = await save({
          ...med,
          id: 'once',
          expectedDueAt: firstDue,
          notifyEnabled: false,
          taskStatus: 'skipped',
          lastOccurrence: {status: 'skipped'},
        });
        assert.equal(disable.taskStatus, 'done');
        assert.equal(disable.taskResolvedAt, occurred.record.taskResolvedAt);
        assert.equal(disable.lastOccurrence.status, 'done');
        const enabled = await save({
          ...med,
          id: 'once',
          expectedDueAt: firstDue,
          notifyEnabled: true,
          note: '새로 입력한 이름',
        });
        assert.equal(enabled.taskStatus, 'done');
        assert.equal((await docs.doc('once').get()).get('careRevision'), 'done-1');
        const newDue = '2025-12-25T03:30:00.000Z';
        const changed = await save({...med, id: 'once', expectedDueAt: firstDue, dueAt: newDue});
        assert.equal(changed.taskStatus, undefined);
        assert.equal(changed.taskResolvedAt, undefined);
        assert.deepEqual(changed.lastOccurrence, occurred.record.lastOccurrence);
        const row = await docs.doc('once').get();
        assert.equal(row.get('careRevision'), undefined);
        await assert.rejects(
          save({...med, id: 'once', expectedDueAt: firstDue, notifyEnabled: false}),
          code('failed-precondition'),
        );
        assert.equal((await docs.doc('once').get()).get('dueAt'), newDue);
        await assert.rejects(
          save({...med, id: 'deleted', expectedDueAt: firstDue}),
          code('failed-precondition'),
        );
      },
    );
    await t.test(
      'daily and weekly recurrence, snooze anchor, stale change and legacy editor',
      async () => {
        const repeat = {unit: 'week', interval: 1};
        await save({...med, id: 'repeat', repeat, notifyEnabled: false});
        await assert.rejects(
          run(owner, 'reminder.occurrence', {
            id: 'repeat',
            dueAt: firstDue,
            status: 'done',
            requestId: 'stale-device',
            source: 'notification',
          }),
          code('failed-precondition'),
        );
        assert.equal((await docs.doc('repeat').get()).get('lastOccurrence'), undefined);
        const snoozed = (await resolve('repeat', firstDue, 'snoozed', 'snooze-1')).record;
        const saved = await save({
          ...med,
          id: 'repeat',
          repeat,
          dueAt: snoozed.dueAt,
          expectedDueAt: snoozed.dueAt,
          notifyEnabled: true,
        });
        assert.equal(saved.repeatAnchorAt, firstDue);
        assert.equal((await docs.doc('repeat').get()).get('careRevision'), 'snooze-1');
        const done = (await resolve('repeat', saved.dueAt, 'done', 'done-repeat')).record;
        assert.equal(done.dueAt, '2026-01-08T03:30:00.000Z');
        const unchanged = await save({
          ...med,
          id: 'repeat',
          repeat,
          dueAt: '2026-01-08T12:30:00+09:00',
          expectedDueAt: done.dueAt,
          notifyEnabled: false,
        });
        assert.deepEqual(unchanged.lastOccurrence, done.lastOccurrence);
        assert.equal((await docs.doc('repeat').get()).get('careRevision'), 'done-repeat');
        await assert.rejects(
          save({...med, id: 'repeat', dueAt: saved.dueAt, expectedDueAt: saved.dueAt, repeat}),
          code('failed-precondition'),
        );
        const omitted = await save({
          ...med,
          id: 'repeat',
          repeat,
          dueAt: done.dueAt,
          expectedDueAt: done.dueAt,
        });
        assert.equal(omitted.notifyEnabled, false);
        await assert.rejects(
          save({...med, id: 'repeat', repeat, dueAt: firstDue}),
          code('failed-precondition'),
        );
        const legacy = await save({
          type: 'reminder',
          petId: 'spring',
          id: 'repeat',
          at,
          note: '기억',
          dueAt: done.dueAt,
          repeat,
        });
        assert.equal(legacy.reminderKind, 'medication');
        assert.equal(legacy.notifyEnabled, false);
        await assert.rejects(
          save({type: 'note', petId: 'spring', id: 'repeat', at, note: '일반'}),
          code('failed-precondition'),
        );
        const daily = await save({
          ...med,
          id: 'repeat',
          dueAt: done.dueAt,
          expectedDueAt: done.dueAt,
          repeat: {unit: 'day'},
        });
        assert.deepEqual(daily.repeat, {unit: 'day', interval: 1});
        assert.equal((await docs.doc('repeat').get()).get('careRevision'), undefined);
        assert.deepEqual(daily.lastOccurrence, done.lastOccurrence);
      },
    );
    await t.test(
      'generic family consent excludes private medication names, history and ID-based completion',
      async () => {
        const invite = (
          await sharedCareAction(owner, 'shared.invite', {
            petId: 'spring',
            phone: '+821000000102',
            role: 'caregiver',
            consent: true,
            types: ['reminder'],
            requestId: 'invite',
          })
        ).session;
        await sharedCareAction(family, 'shared.accept', {id: invite.id});
        await save({
          id: 'ordinary',
          type: 'reminder',
          petId: 'spring',
          note: '물그릇 확인',
          at,
          dueAt: firstDue,
        });
        const view = await sharedCareAction(family, 'shared.entries', {id: invite.id});
        assert.deepEqual(
          view.entries.map((row) => row.id),
          ['ordinary'],
        );
        await assert.rejects(
          sharedCareAction(family, 'shared.completeTask', {
            id: invite.id,
            recordId: 'once',
            dueAt: firstDue,
            requestId: 'guess',
          }),
          code('permission-denied'),
        );
        assert.equal((await workspaceAction(family, 'medication.page', {})).items.length, 0);
      },
    );
    await t.test(
      'older medication survives ordinary timeline limit; subtype pages do not expose other users',
      async () => {
        const writes = db.batch();
        for (let n = 0; n < 110; n++)
          writes.set(docs.doc('meal-' + n), {
            type: 'food',
            petId: 'spring',
            at: '2027-01-01T00:00:00.000Z',
            note: '식사',
          });
        await writes.commit();
        const snap = await workspaceAction(owner, 'snapshot', {});
        assert.deepEqual(snap.medications.map((x) => x.id).sort(), ['once', 'repeat']);
        assert.equal(snap.records.filter((x) => x.id === 'once').length, 1);
        assert.equal(snap.records.find((x) => x.id === 'repeat').reminderKind, 'medication');
        const batch = db.batch();
        for (let i = 0; i < 105; i++) batch.set(docs.doc('z-med-' + i), normalizeDailyRecord(med));
        await batch.commit();
        const p1 = await workspaceAction(owner, 'medication.page', {});
        const p2 = await workspaceAction(owner, 'medication.page', {cursor: p1.nextCursor});
        assert.equal(p1.items.length, 100);
        assert.equal(p2.items.length, 7);
        assert.equal(p2.nextCursor, null);
        assert.equal(new Set([...p1.items, ...p2.items].map((x) => x.id)).size, 107);
        await assert.rejects(
          workspaceAction(owner, 'medication.page', {cursor: 'meal-1'}),
          code('invalid-argument'),
        );
        await workspaceAction(owner, 'record.delete', {id: 'once'});
        assert.equal(
          (await workspaceAction(owner, 'snapshot', {})).records.some((x) => x.id === 'once'),
          false,
        );
      },
    );
  },
);
