'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {createHash} = require('node:crypto');
const {PDFDocument} = require('pdf-lib');
const {createExecutor, execute: productionExecute} = require('../analysis');

// An isolated store keeps these tests from sending proposal fixtures to a cloud project.
function store(initial) {
  const rows = new Map(Object.entries(initial));
  function doc(path) {
    return {id: path.split('/').at(-1), path, collection: name => collection(path + '/' + name),
      get: async () => ({id: path.split('/').at(-1), exists: rows.has(path), data: () => rows.get(path)})};
  }
  function collection(path, filter = [], max = Infinity) {
    return {doc: name => doc(path + '/' + name),
      where: (field, op, value) => {
        assert.equal(op, '==');
        return collection(path, [...filter, [field, value]], max);
      },
      limit: n => collection(path, filter, n),
      get: async () => {
        const keys = Array.from(rows.keys()).filter(key =>
          key.slice(0, key.lastIndexOf('/')) === path && filter.every(([field, value]) => rows.get(key)[field] === value));
        return {docs: await Promise.all(keys.slice(0, max).map(key => doc(key).get()))};
      }};
  }
  return {rows, collection, runTransaction: async work => work({
    get: ref => ref.get(), set: (ref, data) => rows.set(ref.path, data), delete: ref => rows.delete(ref.path),
    update: (ref, data) => rows.set(ref.path, {...rows.get(ref.path), ...data}),
  })};
}

async function fixture() {
  const pdf = await PDFDocument.create();
  pdf.addPage();
  pdf.addPage();
  const bytes = Buffer.from(await pdf.save());
  const name = '운영 계획.pdf';
  const path = 'rfps/r1/proposals/vendor/01234567-89ab-cdef-0123-456789abcdef.pdf';
  const rfp = {title:'고객센터', buyerId:'company', visibility:'public', status:'open', due:'2099-02-01T00:00:00Z',
    category:'고객센터', rubric:[{id:'staff', label:'운영 인력', weight:60}, {id:'price', label:'비용', weight:40}],
    version:4, rubricVersion:2, invited:[]};
  const proposal = {status:'submitted', revision:1, version:4, files:[
    {id:'pdf1', name, path, size:bytes.length, sha256:createHash('sha256').update(bytes).digest('hex')},
  ], assessment:{total:60}};
  const db = store({'rfps/r1':rfp, 'rfps/r1/proposals/vendor':proposal,
    'operatorDirectory/vendor':{name:'운영사', status:'published', category:'고객센터', promoUntil:'2099', finance:'SECRET'},
    'operatorDirectory/hidden':{name:'비공개', status:'private', category:'고객센터'}});
  const ctx = {db, orgId:'company', uid:'u', role:'buyer', workPro:true, promoPro:false,
    bucket:{file:key => ({download:async () => { assert.equal(key, path); return [bytes]; }})}};
  return {db, ctx, rfp, proposal};
}

const evaluator = () => ({summary:'인력 계획 중심의 제안입니다.', criteria:[
  {id:'staff', score:42, reason:'배치 계획 2쪽', fileId:'pdf1', page:2},
  {id:'price', score:0, reason:'비용표 누락', fileId:null, page:null},
]});
const run = generate => createExecutor({settings:() => ({model:'test', location:'test'}), generate});
const fails = (promise, status) => assert.rejects(promise, error => error.status === status);

test('free active matching uses published profiles without ad, finance, or report-quota data', async () => {
  const {ctx, db} = await fixture();
  ctx.workPro = false;
  let calls = 0;
  const execute = run(async ({data}) => {
    calls++;
    assert.deepEqual(data.candidates.map(c => c.id), ['vendor']);
    assert.doesNotMatch(JSON.stringify(data), /promoUntil|finance|SECRET|비공개/);
    return {matches:[{operatorId:'vendor', name:'untrusted', score:82, reason:'고객센터 분야 일치'}]};
  });
  const matched = await execute(ctx, 'ai.match', {rfpId:'r1'});
  assert.equal(matched.matches[0].name, '운영사');
  await execute(ctx, 'ai.match', {rfpId:'r1'});
  assert.equal(calls, 1);
  assert.equal([...db.rows.keys()].some(key => key.includes('Quota')), false);
});

test('guard roles, ownership, stage, input scope and work subscription before invoking AI', async () => {
  const {ctx, db, rfp} = await fixture();
  const execute = run(() => assert.fail('called provider'));
  await fails(execute({...ctx, role:'operator'}, 'ai.match', {rfpId:'r1'}), 403);
  await fails(execute({...ctx, orgId:'someone'}, 'ai.evaluate', {rfpId:'r1', operatorId:'vendor'}), 404);
  await fails(execute({...ctx, workPro:false, promoPro:true}, 'ai.evaluate', {rfpId:'r1'}), 403);
  await fails(execute({...ctx, workPro:false, role:'operator'}, 'ai.guidance', {rfpId:'r1'}), 403);
  await fails(execute(ctx, 'ai.match', {rfpId:'../private'}), 400);
  for (const override of [{status:'draft'}, {status:'closed'}]) {
    db.rows.set('rfps/r1', {...rfp,...override});
    await fails(execute(ctx, 'ai.match', {rfpId:'r1'}), 409);
  }
});

test('the deadline changes the bidding screen to review and keeps the owner’s free matching entitlement', async () => {
  const {ctx, db, rfp} = await fixture();
  db.rows.set('rfps/r1', {...rfp, due:'2000-01-01'});
  const result = await run(async () => ({matches:[]}))({...ctx, workPro:false}, 'ai.match', {rfpId:'r1'});
  assert.equal(result.candidateCount, 1);
});

test('PDF evaluation sums criteria, records real page range, preserves final reviewer assessment and caches revision', async () => {
  const {ctx, db} = await fixture();
  let calls = 0;
  const execute = run(async request => {
    calls++;
    assert.equal(request.parts[1].inlineData.mimeType, 'application/pdf');
    assert.equal(request.data.documents[0].pages, 2);
    return evaluator();
  });
  const input = {rfpId:'r1', operatorId:'vendor'};
  const result = await execute(ctx, 'ai.evaluate', input);
  assert.equal(result.total, 42);
  assert.equal(result.criteria[0].fileName, '운영 계획.pdf');
  assert.equal(result.criteria[1].page, null);
  const path = 'rfps/r1/proposals/vendor';
  assert.deepEqual(db.rows.get(path).assessment, {total:60});
  assert.deepEqual(db.rows.get(path).aiEvaluation, result);
  await execute(ctx, 'ai.evaluate', input);
  assert.equal(calls, 1);
  db.rows.set(path, {...db.rows.get(path), revision:2});
  await execute(ctx, 'ai.evaluate', input);
  assert.equal(calls, 2);
});

test('bad evidence or score fails closed, releases reservation, then permits corrected output', async () => {
  const {ctx, db} = await fixture();
  let override = {page:3};
  const execute = run(async () => {
    const result = evaluator();
    Object.assign(result.criteria[0], override);
    return result;
  });
  const action = () => execute(ctx, 'ai.evaluate', {rfpId:'r1',operatorId:'vendor'});
  for (override of [{page:3}, {fileId:'other'}, {score:61}, {score:1, fileId:null, page:null}, {id:'price'}]) {
    await fails(action(), 502);
    assert.equal(db.rows.get('rfps/r1/proposals/vendor').aiEvaluation, undefined);
  }
  override = {};
  assert.equal((await action()).total, 42);
});

test('no evaluation applied when a new submission arrives during generation', async () => {
  const {ctx, db, proposal} = await fixture();
  const execute = run(async () => {
    db.rows.set('rfps/r1/proposals/vendor', {...proposal, revision:proposal.revision + 1});
    return evaluator();
  });
  await fails(execute(ctx, 'ai.evaluate', {rfpId:'r1',operatorId:'vendor'}), 409);
  assert.equal(db.rows.get('rfps/r1/proposals/vendor').aiEvaluation, undefined);
});

test('invited operator guidance only includes published public rubrics and enforces invitation', async () => {
  const {ctx, db, rfp} = await fixture();
  ctx.role = 'operator';
  ctx.orgId = 'vendor';
  db.rows.set('rfps/r1', {...rfp, visibility:'invite', invited:['vendor'], rubric:[{id:'secret',label:'SECRET',weight:100}]});
  db.rows.set('rfps/history', {...rfp, status:'closed'});
  db.rows.set('rfps/unpublished', {...rfp, status:'draft', rubric:[{id:'pending',label:'DRAFT',weight:100}]});
  db.rows.set('rfps/unrelated', {...rfp, buyerId:'other', rubric:[{id:'other',label:'OTHER',weight:100}]});
  const execute = run(async ({data}) => {
    assert.doesNotMatch(JSON.stringify(data), /SECRET|DRAFT|OTHER|submitted/);
    assert.equal(data.publicRubrics.length, 1);
    return {summary:'공개 사례 1건 기준', tips:[{label:'운영 인력', advice:'배치표를 준비하세요.'}]};
  });
  assert.equal((await execute(ctx,'ai.guidance',{rfpId:'r1'})).publicRfpCount, 1);
  await fails(execute({...ctx, orgId:'no-invite'}, 'ai.guidance', {rfpId:'r1'}), 404);
});

test('concurrent free matching admits only one provider request', async () => {
  const {ctx} = await fixture();
  let release;
  let signal;
  const started = new Promise(resolve => { signal = resolve; });
  const execute = run(async () => {
    signal();
    await new Promise(resolve => { release = resolve; });
    return {matches:[]};
  });
  const first = execute(ctx,'ai.match',{rfpId:'r1'});
  await started;
  await fails(execute(ctx,'ai.match',{rfpId:'r1'}),409);
  release();
  assert.deepEqual(await first, {matches:[],candidateCount:1});
});

test('Vertex transport uses server credential, regional endpoint and document inlineData; provider failure leaves no stale lock', async t => {
  const {ctx} = await fixture();
  const {initializeApp, deleteApp} = require('firebase-admin/app');
  const app = initializeApp({projectId:'rifit-76e04', credential:{
    getAccessToken:async () => ({access_token:'test-token', expires_in:60}),
  }});
  const previous = {model:process.env.VERTEX_MODEL, location:process.env.VERTEX_LOCATION, fetch:global.fetch};
  t.after(async () => {
    global.fetch = previous.fetch;
    if (previous.model === undefined) delete process.env.VERTEX_MODEL;
    else process.env.VERTEX_MODEL = previous.model;
    if (previous.location === undefined) delete process.env.VERTEX_LOCATION;
    else process.env.VERTEX_LOCATION = previous.location;
    await deleteApp(app);
  });
  process.env.VERTEX_MODEL = 'gemini-test';
  process.env.VERTEX_LOCATION = 'asia-northeast3';
  const input = {rfpId:'r1', operatorId:'vendor'};
  global.fetch = async () => new Response('untrusted provider details', {status:403});
  await assert.rejects(productionExecute(ctx,'ai.evaluate',input), error => error.status === 503 &&
    !error.message.includes('untrusted'));
  global.fetch = async (url, options) => {
    assert.equal(url, 'https://asia-northeast3-aiplatform.googleapis.com/v1/projects/rifit-76e04/locations/asia-northeast3/publishers/google/models/gemini-test:generateContent');
    assert.equal(options.headers.Authorization, 'Bearer test-token');
    const body = JSON.parse(options.body);
    assert.equal(body.generationConfig.responseMimeType, 'application/json');
    assert.equal(body.contents[0].parts.at(-1).inlineData.mimeType, 'application/pdf');
    assert.ok(body.systemInstruction.parts[0].text);
    assert.doesNotMatch(options.body, /test-token/);
    return Response.json({candidates:[{finishReason:'STOP', content:{parts:[{text:JSON.stringify(evaluator())}]}}]});
  };
  assert.equal((await productionExecute(ctx, 'ai.evaluate', input)).total, 42);
});
