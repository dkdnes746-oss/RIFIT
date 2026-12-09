'use strict';

const assert = require('node:assert/strict');
const test = require('node:test');
const {createDailyCareHandlers} = require('../daily-care');

class MemoryFirestore {
  constructor(rows) {
    this.rows = new Map(Object.entries(structuredClone(rows)));
    this.tail = Promise.resolve();
  }
  collection(name) {
    return {doc: (key) => this.doc(name + '/' + key)};
  }
  doc(path) {
    return {
      path,
      id: path.split('/').at(-1),
      collection: (name) => this.collection(path + '/' + name),
    };
  }
  async getAll(...refs) {
    return refs.map((ref) => {
      const row = structuredClone(this.rows.get(ref.path));
      return {id: ref.id, ref, exists: row !== undefined, get: (key) => row?.[key], data: () => row};
    });
  }
  async runTransaction(run) {
    let resolve;
    const waiting = this.tail;
    this.tail = new Promise((done) => { resolve = done; });
    await waiting;
    const writes = [];
    const read = (...refs) => {
      assert.equal(writes.length, 0);
      return this.getAll(...refs);
    };
    try {
      const result = await run({
        getAll: read,
        get: async (ref) => (await read(ref))[0],
        set: (ref, data) => writes.push(() => this.rows.set(ref.path, structuredClone(data))),
        update: (ref, data) => writes.push(() => this.rows.set(ref.path, {...this.rows.get(ref.path), ...data})),
      });
      for (const write of writes) write();
      return result;
    } finally {
      resolve();
    }
  }
}

const at = '2026-12-09T00:00:00.000Z';
const ctxWith = (extra = {}) => ({
  uid: 'owner',
  db: new MemoryFirestore({
    'users/owner/pets/mocha': {species: 'dog'},
    'users/other/pets/foreign': {species: 'cat'},
    ...extra,
  }),
});
const recordPath = (key) => 'users/owner/records/' + key;
const meal = {id: 'meal-1', petId: 'mocha', type: 'food', note: '식사 반', at};
const walk = {id: 'walk-1', petId: 'mocha', type: 'walk', note: '산책', value: 20, at};
const now = () => new Date(at);
const handler = createDailyCareHandlers({now});

test('Korean compound input becomes separate drafts without changing records', async () => {
  const ctx = ctxWith();
  const recognize = createDailyCareHandlers({
    now,
    interpret: async (_ctx, input) => {
      assert.equal(input.userInput, '식사 반 + 산책 20분');
      assert.equal(input.species, 'dog');
      return {items: [
        {type: 'food', note: '식사 반'},
        {type: 'walk', note: '산책', value: 20, petId: 'foreign'},
      ]};
    },
  });
  const result = await recognize(ctx, 'care.interpret', {petId: 'mocha', text: '식사 반 + 산책 20분'});
  assert.deepEqual(result.items.map(({type, note, value}) => [type, note, value]), [
    ['food', '식사 반', undefined], ['walk', '산책', 20],
  ]);
  assert(result.items.every((item) => item.petId === 'mocha'));
  assert.equal(ctx.db.rows.has(recordPath('meal-1')), false);
});

test('batch confirmation commits all records once and rejects different-payload replay', async () => {
  const ctx = ctxWith();
  const input = {requestId: 'batch-1', items: [meal, walk]};
  const result = await Promise.all([
    handler(ctx, 'record.saveBatch', input),
    handler(ctx, 'record.saveBatch', input),
  ]);
  assert.deepEqual(result.map((entry) => entry.replayed), [false, true]);
  assert.equal(result[0].items.length, 2);
  assert.equal(result[1].items.length, 2);
  const rows = [...ctx.db.rows].filter(([key]) => key.startsWith(recordPath('')));
  assert.equal(rows.length, 2);
  await assert.rejects(handler(ctx, 'record.saveBatch', {
    ...input, items: [meal, {...walk, value: 42}],
  }), {code: 'already-exists'});
  assert.equal(ctx.db.rows.get(recordPath('walk-1')).value, 20);
});

test('foreign pet or invalid quantity cannot leave a partial batch', async () => {
  const ctx = ctxWith();
  for (const [bad, code] of [
    [{...walk, petId: 'foreign'}, 'not-found'],
    [{...walk, value: 0}, 'invalid-argument'],
  ]) {
    await assert.rejects(handler(ctx, 'record.saveBatch', {requestId: 'batch-2', items: [meal, bad]}), {code});
    assert.equal(ctx.db.rows.has(recordPath('meal-1')), false);
    assert.equal(ctx.db.rows.has(recordPath('walk-1')), false);
  }
});

test('completion, repeat, snooze, undo and stale operation checks preserve the original cadence', async () => {
  const due = '2026-12-09T00:15:00.000Z';
  const ctx = ctxWith({
    [recordPath('task-1')]: {
      petId: 'mocha', type: 'reminder', note: '돌봄 일정', at, dueAt: due,
      repeat: {unit: 'day', interval: 1},
    },
  });
  const snooze = {id: 'task-1', dueAt: due, requestId: 'snooze-1', status: 'snoozed', snoozeMinutes: 30};
  const snoozed = await handler(ctx, 'reminder.occurrence', snooze);
  assert.equal(snoozed.record.dueAt, '2026-12-09T00:45:00.000Z');
  assert.equal(snoozed.record.repeatAnchorAt, due);
  assert.equal((await handler(ctx, 'reminder.occurrence', snooze)).replayed, true);
  await assert.rejects(handler(ctx, 'reminder.occurrence', {...snooze, requestId: 'stale-1'}), {code: 'failed-precondition'});
  const done = await handler(ctx, 'reminder.occurrence', {
    id: 'task-1', dueAt: snoozed.record.dueAt, requestId: 'done-1', status: 'done',
  });
  assert.equal(done.record.dueAt, '2026-12-10T00:15:00.000Z');
  await assert.rejects(handler(ctx, 'reminder.undo', {undoToken: snoozed.undoToken}), {code: 'failed-precondition'});
  const restored = await handler(ctx, 'reminder.undo', {undoToken: done.undoToken});
  assert.equal(restored.record.dueAt, snoozed.record.dueAt);
  assert.equal((await handler(ctx, 'reminder.undo', {undoToken: done.undoToken})).replayed, true);
  assert.equal((await handler(ctx, 'reminder.undo', {undoToken: snoozed.undoToken})).record.dueAt, due);
});

test('one-off complete and restore and account deletion are enforced transactionally', async () => {
  const ctx = ctxWith({
    [recordPath('task-2')]: {petId: 'mocha', type: 'reminder', note: '한 번만', at, dueAt: at},
  });
  const request = {id: 'task-2', dueAt: at, requestId: 'done-2', status: 'done'};
  const result = await handler(ctx, 'reminder.occurrence', request);
  assert.equal(result.record.taskStatus, 'done');
  assert.equal((await handler(ctx, 'reminder.undo', {undoToken: result.undoToken})).record.taskStatus, undefined);
  ctx.db.rows.set('psigDeletions/owner', {state: 'pending'});
  await assert.rejects(handler(ctx, 'record.saveBatch', {requestId: 'batch-deleted', items: [meal]}), {code: 'failed-precondition'});
});
