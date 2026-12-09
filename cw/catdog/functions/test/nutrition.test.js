'use strict';

const assert = require('node:assert/strict');
const {readFileSync} = require('node:fs');
const {join} = require('node:path');
const test = require('node:test');
const {createNutritionHandler} = require('../nutrition');

const photo = readFileSync(join(__dirname, '../../assets/images/mocha.jpg'));
const request = {petId: 'mocha', imageBase64: photo.toString('base64')};
const time = new Date('2026-12-09T06:00:00.000Z');

function fixture(rows = {}) {
  const data = new Map(Object.entries({
    'users/owner/pets/mocha': {species: 'dog'},
    'users/other/pets/foreign': {species: 'cat'},
    ...rows,
  }));
  const doc = (path) => ({path, collection: (name) => collection(path + '/' + name)});
  const collection = (path) => ({doc: (name) => doc(path + '/' + name)});
  let waiting = Promise.resolve();
  return {
    uid: 'owner',
    db: {
      data,
      collection,
      runTransaction(run) {
        const next = waiting.then(async () => {
          const writes = [];
          const result = await run({
            getAll: async (...refs) => refs.map((ref) => ({
              exists: data.has(ref.path),
              get: (key) => data.get(ref.path)?.[key],
            })),
            set: (ref, row) => writes.push(() => data.set(ref.path, row)),
          });
          for (const write of writes) write();
          return result;
        });
        waiting = next.catch(() => undefined);
        return next;
      },
    },
  };
}

const recognized = (label = undefined) => ({
  status: 'ready',
  singleItem: true,
  items: [{name: '강아지 건식 사료', label}],
});

const per100g = {
  basis: 'per_100g',
  basisText: '100 g당',
  calories: {value: 375, evidence: '열량 375 kcal'},
  protein: {value: 24, evidence: '단백질 24 g'},
  fat: {value: 15, evidence: '지방 15 g'},
  carbs: {value: 32, evidence: '탄수화물 32 g'},
};

test('verified printed label and entered mass yield rounded estimates, with no retained image', async () => {
  const ctx = fixture();
  const secret = Buffer.from('Exif\u0000\u0000 private-photo-metadata-fixture');
  const header = Buffer.from([0xff, 0xe1, 0, secret.length + 2]);
  const withMetadata = Buffer.concat([photo.subarray(0, 2), header, secret, photo.subarray(2)]);
  const handler = createNutritionHandler({
    now: () => time,
    evaluate: async (_ctx, input) => {
      assert.equal(input.species, 'dog');
      assert.equal(input.portionGrams, undefined);
      assert.equal(Buffer.from(input.imageBase64, 'base64').includes(secret), false);
      return recognized(per100g);
    },
  });
  const result = await handler(ctx, 'nutrition.analyze', {
    ...request,
    imageBase64: withMetadata.toString('base64'),
    portionGrams: 35,
  });
  assert.equal(result.status, 'ready');
  assert.equal(result.portionGrams, 35);
  assert.deepEqual(
    Object.fromEntries(['calories', 'protein', 'fat', 'carbs'].map((key) => [key, result.items[0][key]])),
    {calories: 131, protein: 8.4, fat: 5.3, carbs: 11.2},
  );
  assert.match(result.items[0].basis, /환산/);
  assert.match(result.notes[1], /kcal/);
  const stored = JSON.stringify([...ctx.db.data]);
  assert.equal(stored.includes(withMetadata.toString('base64')), false);
  assert.equal(stored.includes('강아지 건식 사료'), false);
  assert.deepEqual(ctx.db.data.get('users/owner/usage/meal-photo'), {
    day: '2026-12-09', count: 1, lastAtMs: time.getTime(),
  });
});

test('unlabeled, unweighed, mixed or unreadable meals never acquire guessed values', async () => {
  const mixed = {
    ...recognized(per100g),
    singleItem: false,
    items: [{name: '건식 사료', label: per100g}, {name: '물'}],
  };
  const cases = [
    [recognized(), 40, 'ready'],
    [recognized(per100g), null, 'ready'],
    [mixed, 40, 'ready'],
    [{status: 'insufficient', singleItem: false, items: []}, 40, 'insufficient'],
  ];
  for (const [output, grams, status] of cases) {
    const handler = createNutritionHandler({now: () => time, evaluate: async () => output});
    const result = await handler(fixture(), 'nutrition.analyze', {...request, portionGrams: grams});
    assert.equal(result.status, status);
    for (const item of result.items) {
      assert.deepEqual([item.calories, item.protein, item.fat, item.carbs], [null, null, null, null]);
    }
  }
});

test('per-kilogram energy and marked serving sizes are supported; guarantees and unmatched evidence are omitted', async () => {
  const make = (label) => createNutritionHandler({
    now: () => time,
    evaluate: async () => recognized(label),
  })(fixture(), 'nutrition.analyze', {...request, portionGrams: 50});
  const kilo = await make({
    basis: 'per_kg',
    basisText: '대사에너지 3,800 kcal/kg',
    calories: {value: 3800, evidence: '대사에너지 3,800 kcal/kg'},
    protein: {value: 30, evidence: '조단백질 30% 이상'},
    fat: {value: 21, evidence: '지방 15 g'},
    carbs: {value: 30, evidence: '탄수화물 30 g per 100 g'},
  });
  assert.deepEqual(
    [kilo.items[0].calories, kilo.items[0].protein, kilo.items[0].fat, kilo.items[0].carbs],
    [190, null, null, null],
  );
  const serving = await make({
    basis: 'per_serving',
    basisText: '1회 제공량 25그램',
    servingGrams: 25,
    calories: {value: 80, evidence: '열량 80 kcal'},
    protein: {value: 2, evidence: '단백질 2 g'},
  });
  assert.equal(serving.items[0].calories, 160);
  assert.equal(serving.items[0].protein, 4);
});

test('invalid JPEG, overly large images, nonowned pets and deleted owners never call Vertex', async () => {
  const handler = createNutritionHandler({now: () => time, evaluate: async () => assert.fail('unexpected provider call')});
  const badInputs = [
    {...request, imageBase64: 'AAECAwQ='},
    {...request, imageBase64: Buffer.alloc(2 * 1024 * 1024 + 1).toString('base64')},
    {...request, imageBase64: photo.subarray(0, photo.length - 4).toString('base64')},
    {...request, imageBase64: 'data:image/jpeg;base64,' + request.imageBase64},
    {...request, portionGrams: -1},
    {...request, portionGrams: 2000.1},
  ];
  for (const input of badInputs) {
    await assert.rejects(handler(fixture(), 'nutrition.analyze', input), {code: 'invalid-argument'});
  }
  await assert.rejects(handler(fixture(), 'nutrition.analyze', {...request, petId: 'foreign'}), {code: 'not-found'});
  await assert.rejects(handler(fixture({'psigDeletions/owner': {}}), 'nutrition.analyze', request), {
    code: 'failed-precondition',
  });
});

test('concurrent calls, daily ceilings and provider errors are bounded', async () => {
  const ctx = fixture();
  let now = time;
  let calls = 0;
  const handler = createNutritionHandler({now: () => now, evaluate: async () => {
    calls++;
    throw new Error('private provider response fixture');
  }});
  const both = await Promise.allSettled([
    handler(ctx, 'nutrition.analyze', request),
    handler(ctx, 'nutrition.analyze', request),
  ]);
  assert.equal(calls, 1);
  assert.deepEqual(both.map((row) => row.reason.code).sort(), ['resource-exhausted', 'unavailable']);
  assert(both.every((row) => !row.reason.message.includes('private')));

  for (let attempt = 1; attempt < 10; attempt++) {
    now = new Date(time.getTime() + attempt * 6000);
    await assert.rejects(handler(ctx, 'nutrition.analyze', request), {code: 'unavailable'});
  }
  now = new Date(time.getTime() + 100_000);
  await assert.rejects(handler(ctx, 'nutrition.analyze', request), {code: 'resource-exhausted'});
  assert.equal(calls, 10);
  await assert.rejects(handler(fixture({'psigUsage/meal-photo': {day: '2026-12-09', count: 240}}), 'nutrition.analyze', request), {
    code: 'resource-exhausted',
  });
  assert.equal(calls, 10);
});
