'use strict';

const assert = require('node:assert/strict');
const test = require('node:test');
const {createHandlers, cleanupVideos, trackVideoUpload, cleanVideo} = require('../analysis');

class MemoryFirestore {
  constructor(fixture = {}) {
    this.rows = new Map(Object.entries(structuredClone(fixture)));
    this.queue = Promise.resolve();
  }

  doc(path) {
    const db = this;
    return {
      path,
      async get() {
        const row = structuredClone(db.rows.get(path));
        return {exists: row !== undefined, data: () => row, ref: this};
      },
      async delete() { db.rows.delete(path); },
    };
  }

  collection(path) {
    const db = this;
    return {
      where(field, operator, cutoff) {
        assert.equal(operator, '<=');
        return {
          limit(max) {
            return {async get() {
              const rows = [...db.rows].filter(([key, value]) =>
                key.startsWith(path + '/') && value[field] && value[field] <= cutoff).slice(0, max);
              return {docs: await Promise.all(rows.map(([key]) => db.doc(key).get()))};
            }};
          },
        };
      },
    };
  }

  async runTransaction(action) {
    let release;
    const prior = this.queue;
    this.queue = new Promise((resolve) => { release = resolve; });
    await prior;
    const writes = [];
    try {
      const result = await action({
        get(ref) {
          assert.equal(writes.length, 0, 'read before write');
          return ref.get();
        },
        set: (ref, data, config = {}) => writes.push(() => {
          const row = config.merge ? {...this.rows.get(ref.path), ...data} : data;
          this.rows.set(ref.path, structuredClone(row));
        }),
        delete: (ref) => writes.push(() => this.rows.delete(ref.path)),
      });
      for (const write of writes) write();
      return result;
    } finally {
      release();
    }
  }
}

const patient = 'test-pet';
const req = {petId: patient, kind: 'text', symptoms: '평소보다 걸음이 느립니다.', requestId: 'request-1'};
const assess = (handlers, ctx, data = req) => handlers.analysisAction(ctx, 'analysis.create', data);
const success = {status: 'ready', observations: ['평소보다 느리게 걷는다고 기록했습니다.'], followUp: ['onset']};
const fixture = (other = {}) => ({
  uid: 'owner', projectId: 'demo-psig',
  db: new MemoryFirestore({['users/owner/pets/' + patient]: {species: 'dog'}, ...other}),
});
function credits(ctx) { return ctx.db.rows.get('entitlements/' + ctx.uid); }
function reports(ctx) {
  return [...ctx.db.rows.keys()].filter((path) => path.startsWith('users/' + ctx.uid + '/reports/'));
}
function deferred() {
  let resolve;
  const promise = new Promise((yes) => { resolve = yes; });
  return {promise, resolve};
}

test('the five declared urgent signs store a free result and do not call the provider', async () => {
  const ctx = fixture({'entitlements/owner': {textChecks: 0, walkCredits: 0, behaviorCredits: 0}});
  const handlers = createHandlers({
    evaluate: async () => assert.fail('unexpected AI use'),
    transcode: async () => assert.fail('unexpected video processing'),
  });
  const flags = ['breathing_difficulty', 'collapse', 'seizure', 'uncontrolled_bleeding', 'poisoning'];
  const input = {...req, kind: 'walk', symptoms: '', urgentFlags: flags, videoPath: 'unused.mp4'};
  const report = await assess(handlers, ctx, input);
  assert.equal(report.status, 'urgent');
  assert.equal(report.observations.length, 5);
  assert.match(report.nextAction, /응급 진료/);
  assert.deepEqual(report.followUp, []);
  assert.equal(credits(ctx).walkCredits, 0);
  assert.equal(reports(ctx).length, 1);
  assert.deepEqual(await assess(handlers, ctx, {...input, urgentFlags: flags.reverse()}), report);
  assert.equal(reports(ctx).length, 1);
  await assert.rejects(assess(handlers, {...ctx, uid: 'different-owner'}, input), {code: 'not-found'});
});

test('one opening text credit is reserved once across concurrent calls and duplicate requests', async () => {
  const ctx = fixture();
  const started = deferred();
  const release = deferred();
  let calls = 0;
  const handlers = createHandlers({evaluate: async (_ctx, input) => {
    assert.equal(input.species, 'dog');
    assert.equal(input.symptoms, req.symptoms);
    calls++;
    started.resolve();
    return release.promise;
  }});
  const first = assess(handlers, ctx);
  await started.promise;
  assert.equal(credits(ctx).textChecks, 0);
  await assert.rejects(assess(handlers, ctx), {code: 'aborted'});
  await assert.rejects(assess(handlers, ctx, {...req, requestId: 'new-request'}), {code: 'resource-exhausted'});
  release.resolve(success);
  const report = await first;
  assert.equal(report.status, 'ready');
  assert.deepEqual(Object.keys(report).sort(), [
    'at', 'followUp', 'id', 'kind', 'nextAction', 'observations', 'petId', 'status',
  ]);
  assert.match(report.followUp[0], /시작된 시각/);
  assert.deepEqual(await assess(handlers, ctx), report);
  await assert.rejects(assess(handlers, ctx, {...req, symptoms: '다른 내용'}), {code: 'already-exists'});
  assert.equal(calls, 1);
  assert.equal(reports(ctx).length, 1);
});

test('provider failures, insufficient media and excluded medical directives return the reserved credit', async () => {
  const ctx = fixture({'entitlements/owner': {textChecks: 4, walkCredits: 2}});
  let response = new Error('secret upstream detail must not escape');
  const handlers = createHandlers({evaluate: async () => {
    if (response instanceof Error) throw response;
    return response;
  }});
  await assert.rejects(assess(handlers, ctx), (err) => err.code === 'unavailable' && !err.message.includes('secret'));
  assert.equal(credits(ctx).textChecks, 4);
  assert.equal(reports(ctx).length, 0);
  response = {status: 'ready', observations: ['항생제를 투여하세요.', '진통제 5mg을 먹이세요.'], followUp: ['custom', 'setting']};
  const report = await assess(handlers, ctx);
  assert.equal(report.status, 'insufficient');
  assert.deepEqual(report.observations, []);
  assert.equal(report.followUp.length, 1);
  assert.equal(credits(ctx).textChecks, 4);
  assert.equal(credits(ctx).walkCredits, 2);
  assert.deepEqual(await assess(handlers, ctx), report);
  assert.equal(credits(ctx).textChecks, 4);
});

test('purchased media uses its own credit and cannot process another user’s object', async () => {
  const ctx = fixture({'entitlements/owner': {
    subscription: true, subscriptionExpiresAtMs: 1, textChecks: 2, walkCredits: 1, behaviorCredits: 1,
  }});
  const calledPaths = [];
  const handlers = createHandlers({
    transcode: async (_ctx, path) => { calledPaths.push(path); return 'example-silent-video'; },
    evaluate: async (_ctx, input) => {
      assert.equal(input.videoPath, undefined);
      assert.equal(input.clip, 'example-silent-video');
      return success;
    },
  });
  const input = {...req, kind: 'behavior'};
  await assert.rejects(assess(handlers, ctx, {...input, videoPath: 'users/another/videos/a.mp4'}), {code: 'permission-denied'});
  assert.equal(credits(ctx).behaviorCredits, 1);
  const ownPath = 'users/owner/videos/clip.mov';
  assert.equal((await assess(handlers, ctx, {...input, videoPath: ownPath})).status, 'ready');
  assert.deepEqual(calledPaths, [ownPath]);
  assert.equal(credits(ctx).behaviorCredits, 0);
  assert.equal(credits(ctx).walkCredits, 1);
  assert.equal(credits(ctx).textChecks, 2);
});

test('invalid uploaded metadata bypasses download and video parsing', async () => {
  const ctx = fixture();
  const stored = {generation: '10', timeCreated: new Date().toISOString(), size: '2000', contentType: 'video/mp4'};
  const path = 'users/owner/videos/clip.mp4';
  for (const metadata of [
    {...stored, size: String(26 * 1024 * 1024)},
    {...stored, contentType: 'image/png'},
    {...stored, contentEncoding: 'gzip'},
  ]) {
    ctx.bucket = {file(name, options) {
      assert.equal(name, path);
      assert.equal(options, undefined, 'any download would pin a generation');
      return {async getMetadata() { return [metadata]; }};
    }};
    await assert.rejects(cleanVideo(ctx, path), {code: 'invalid-argument'});
  }
});

test('account deletion marker stops saving an in-flight report', async () => {
  const ctx = fixture();
  const active = deferred();
  const response = deferred();
  const handlers = createHandlers({evaluate: async () => {
    active.resolve();
    return response.promise;
  }});
  const pending = assess(handlers, ctx);
  await active.promise;
  ctx.db.rows.set('psigDeletions/owner', {state: 'pending'});
  response.resolve(success);
  await assert.rejects(pending, {code: 'aborted'});
  assert.equal(reports(ctx).length, 0);
  assert.equal([...ctx.db.rows.keys()].filter((key) => key.startsWith('analysisRequests/')).length, 0);
  await assert.rejects(assess(handlers, ctx), {code: 'failed-precondition'});
});

test('uploads finalized after account deletion remove only the confirmed object generation', async () => {
  const ctx = fixture({'users/owner': {deleting: true}});
  const path = 'users/owner/videos/late-clip.mp4';
  const generation = '12345';
  const object = {name: path, generation};
  const deletes = [];
  let failure;
  ctx.bucket = {file(name, options) {
    assert.equal(name, path);
    assert.equal(options.generation, generation);
    assert.equal(options.preconditionOpts.ifGenerationMatch, generation);
    return {async delete(options) {
      assert.equal(options.ignoreNotFound, true);
      deletes.push(name);
      if (failure) throw Object.assign(new Error('test storage error'), {code: failure});
    }};
  }};
  assert.equal(await trackVideoUpload(ctx, object), false);
  assert.deepEqual(deletes, []);
  ctx.db.rows.set('psigDeletions/owner', {state: 'complete'});
  assert.equal(await trackVideoUpload(ctx, {...object, name: 'users/owner/data/other.mp4'}), false);
  assert.equal(await trackVideoUpload(ctx, object), false);
  assert.deepEqual(deletes, [path]);
  for (const code of [404, 412]) {
    failure = code;
    assert.equal(await trackVideoUpload(ctx, object), false);
  }
  failure = 503;
  await assert.rejects(trackVideoUpload(ctx, object), {code: 503});
  assert.equal([...ctx.db.rows.keys()].filter((key) => key.startsWith('analysisVideos/')).length, 0);
});

test('scheduled cleanup deletes the exact expired generation and safely releases stale jobs', async () => {
  const ctx = fixture();
  const active = deferred();
  const response = deferred();
  const timestamp = new Date('2026-12-01T00:00:00.000Z');
  const handlers = createHandlers({now: () => timestamp, evaluate: async () => {
    active.resolve();
    return response.promise;
  }});
  const pending = assess(handlers, ctx);
  await active.promise;
  const path = 'users/owner/videos/clip.mp4';
  const deleted = [];
  ctx.bucket = {file(name, options) {
    assert.equal(name, path);
    assert.equal(options.generation, '1');
    assert.equal(options.preconditionOpts.ifGenerationMatch, '1');
    return {async delete(options) {
      assert.equal(options.ignoreNotFound, true);
      deleted.push(name);
    }};
  }};
  assert.equal(await trackVideoUpload(ctx, {name: 'users/owner/data/clip.mp4', generation: '1'}), false);
  assert.equal(await trackVideoUpload(ctx, {name: path, generation: '1', timeCreated: '2026-11-29T22:00:00Z'}), true);
  assert.equal(await trackVideoUpload(ctx, {name: path, generation: '2', timeCreated: '2026-12-01T00:00:00Z'}), true);
  const cutoff = new Date('2026-12-01T00:05:00.000Z');
  assert.deepEqual(await cleanupVideos(ctx, cutoff), {deleted: 1, failed: 0, released: 1});
  assert.deepEqual(deleted, [path]);
  assert.equal(credits(ctx).textChecks, 1);
  assert.deepEqual(await cleanupVideos(ctx, cutoff), {deleted: 0, failed: 0, released: 0});
  response.resolve(success);
  await assert.rejects(pending, {code: 'aborted'});
  assert.equal(credits(ctx).textChecks, 1);
});

test('Places uses only real matching fields and handles missing settings and empty responses', async (t) => {
  const previous = process.env.GOOGLE_PLACES_API_KEY;
  t.after(() => {
    if (previous == null) delete process.env.GOOGLE_PLACES_API_KEY;
    else process.env.GOOGLE_PLACES_API_KEY = previous;
  });
  delete process.env.GOOGLE_PLACES_API_KEY;
  const ctx = fixture();
  const calls = [];
  const instant = new Date('2026-12-01T00:00:00Z');
  let places = [{id: 'place-1', displayName: {text: '예시 병원'}, formattedAddress: '예시 주소',
    nationalPhoneNumber: '02-000-0000', location: {latitude: 37.5, longitude: 127}, currentOpeningHours: {openNow: false}}];
  const handlers = createHandlers({now: () => instant, placesFetch: async (url, options) => {
    calls.push({url, options, data: JSON.parse(options.body)});
    return {ok: true, json: async () => ({places})};
  }});
  await assert.rejects(handlers.hospitalAction(ctx, 'hospital.search', {query: '종로구'}), {code: 'failed-precondition'});
  process.env.GOOGLE_PLACES_API_KEY = 'synthetic-testing-only';
  await assert.rejects(handlers.hospitalAction(ctx, 'hospital.search', {lat: 101, lng: 127}), {code: 'invalid-argument'});
  const result = await handlers.hospitalAction(ctx, 'hospital.search', {lat: 37.5, lng: 127});
  assert.match(calls[0].url, /searchNearby$/);
  assert.deepEqual(calls[0].data.includedTypes, ['veterinary_care']);
  assert.match(calls[0].options.headers['X-Goog-FieldMask'], /openNow/);
  assert.deepEqual(result.items, [{id: 'place-1', name: '예시 병원', address: '예시 주소', phone: '02-000-0000',
    lat: 37.5, lng: 127, status: 'closed', openNow: false, checkedAt: instant.toISOString(), attributions: []}]);
  places = [];
  assert.deepEqual(await handlers.hospitalAction(ctx, 'hospital.search', {query: '종로구'}), {items: []});
  assert.match(calls[1].url, /searchText$/);
  assert.equal(calls[1].data.textQuery, '동물병원 종로구');
  await handlers.hospitalAction(ctx, 'hospital.search', {category: 'petShop', lat: 37.5, lng: 127});
  assert.deepEqual(calls[2].data.includedTypes, ['pet_store']);
  await handlers.hospitalAction(ctx, 'hospital.search', {category: 'grooming', query: '종로구'});
  assert.equal(calls[3].data.textQuery, '반려동물 미용실 종로구');
  assert.equal(calls[3].data.includedType, undefined);
  places = [{id: 'place-2', displayName: {text: '테스트 매장'}, location: {latitude: 37.5, longitude: 127},
    businessStatus: 'CLOSED_TEMPORARILY', attributions: [{provider: '테스트', providerUri: 'https://example.com/'}, null]}];
  const unmanned = await handlers.hospitalAction(ctx, 'hospital.search', {category: 'unmanned', lat: 37.5, lng: 127});
  assert.equal(calls[4].data.textQuery, '무인 반려동물용품점');
  assert.equal(unmanned.items[0].status, 'temporarilyClosed');
  assert.equal(unmanned.items[0].openNow, undefined);
  assert.deepEqual(unmanned.items[0].attributions, [{provider: '테스트', providerUri: 'https://example.com/'}]);
  await assert.rejects(handlers.hospitalAction(ctx, 'hospital.search', {category: 'invalid', query: '종로구'}), {code: 'invalid-argument'});
});
