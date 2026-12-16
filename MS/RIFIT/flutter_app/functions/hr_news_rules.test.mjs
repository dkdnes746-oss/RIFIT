import assert from 'node:assert/strict';
import { after, test } from 'node:test';
import { deleteApp, getApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc } from 'firebase/firestore';
import { hrNewsHandlers } from './hr_news.mjs';
import { fixtureLawFetch } from './hr_news_law_preview.test.mjs';
import { dayMs, hrNewsCollectors, parseMinistryRss } from './hr_news_sources.mjs';
import { platformAdminHandlers } from './platform_admin.mjs';

const need = (condition, code, message) => { if (!condition) throw new HttpsError(code, message); };
const req = (uid, data = {}) => ({
  auth: { uid, token: { firebase: { sign_in_provider: 'google.com' }, email_verified: true } }, data,
});
let env;
after(async () => {
  await env?.cleanup();
  await deleteApp(getApp());
});

function requestJson(handler, query, method = 'GET') {
  const output = { code: 200, headers: {}, data: null };
  const response = {
    status(code) { output.code = code; return this; },
    set(key, value) { output.headers[key] = value; return this; },
    json(data) { output.data = data; return this; },
  };
  return handler({ method, query }, response).then(() => output);
}

test('approved-only API, linked source updates and daily retry isolation', async () => {
  assert.equal(process.env.GCLOUD_PROJECT, 'demo-rifit-rules');
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST);
  const app = await import('./index.mjs');
  const db = getFirestore();
  env = await initializeTestEnvironment({ projectId: process.env.GCLOUD_PROJECT });
  const admin = 'hr-news-admin', viewer = 'hr-news-viewer';
  await db.doc('rifitPlatformAdmins/' + admin).set({ active: true });
  const platform = platformAdminHandlers({ db, account: r => r.auth.uid, need });
  const proposal = parseMinistryRss(`<rss><channel><title>QA</title><item>
    <title>근로기준법 입법예고</title><link>https://www.moel.go.kr/info/lawinfo/lawmaking/view.do?bbs_seq=111</link>
    <pubDate>Fri, 11 Dec 2026 01:00:00 GMT</pubDate></item></channel></rss>`, 'notices')[0];
  const policy = parseMinistryRss(`<rss><channel><title>QA</title><item>
    <title>고용 지원사업</title><link>https://www.moel.go.kr/policy/policydata/view.do?bbs_seq=222</link>
    <pubDate>Fri, 11 Dec 2026 01:00:00 GMT</pubDate></item></channel></rss>`, 'policy')[0];
  let time = Date.parse('2026-12-15T08:10:00+09:00');
  let fail = false;
  let observed = 0;
  const api = hrNewsHandlers({ db, platform, need, clock: () => time, sourceCollectors: () => ({
    notices: async () => { observed++; return [proposal]; },
    policy: async () => { if (fail) throw new Error('feed offline'); return [policy]; },
  }) });
  const adminCall = (action, args = {}, uid = admin) => api.admin(req(uid, { action, ...args }));
  const valid = { kind: 'article', title: 'QA 인사 뉴스', sourceName: '예시신문', postedOn: '2026-12-12',
    topics: ['wage'], url: 'https://news.example.com/hr/1',
    important: { verifiedReason: '검토용 설명', sourceChecked: true } };
  const get = query => requestJson(api.publicHttp, query);
  // Check the deployed callable entry point, including its existing account gate.
  await assert.rejects(app.adminHrNews.run(req(viewer, { action: 'list' })), { code: 'permission-denied' });
  const created = await adminCall('create', { item: valid });
  const dupe = await adminCall('create', { item: { ...valid, url: valid.url + '?utm_source=feed' } });
  assert.deepEqual(dupe, { state: 'existing', id: created.id });
  await assert.rejects(adminCall('create', { item: { ...valid, url: 'https://news.google.com/example' } }),
    { code: 'invalid-argument' });
  await assert.rejects(adminCall('create', { item: { ...valid, url: 'https://n.news.naver.com/example' } }),
    { code: 'invalid-argument' });
  const legacy = await adminCall('create', { item: { ...proposal, topics: ['wage'] } });
  assert.equal((await get({ id: created.id })).code, 404);
  assert.deepEqual((await get({ tab: 'news' })).data.rows, []);
  assert.deepEqual((await get({ tab: 'industry' })).data.rows, []);
  await assertFails(getDoc(doc(env.authenticatedContext(viewer).firestore(), 'rifitHrNewsDrafts/' + created.id)));
  await assertFails(getDoc(doc(env.authenticatedContext(viewer).firestore(), 'rifitHrNewsPublic/' + created.id)));
  await assert.rejects(adminCall('publish', { id: created.id, revision: 1, confirmed: false }), { code: 'failed-precondition' });
  await adminCall('publish', { id: created.id, revision: 1, confirmed: true });
  const published = (await get({ id: created.id })).data.item;
  assert.equal(published.sourceName, valid.sourceName);
  assert.equal(published.important.verifiedReason, valid.important.verifiedReason);
  assert.equal(Object.hasOwn(published, 'updatedBy'), false);
  assert.equal((await get({ tab: 'industry', topic: 'wage', source: '예시', days: '7' })).data.rows[0].id, created.id);
  assert.equal((await get({ tab: 'industry', topic: 'safety', source: '예시', days: '7' })).data.rows.length, 0);
  await adminCall('publish', { id: legacy.id, revision: 1, confirmed: true });
  const concurrent = await Promise.all([api.sync(), api.sync()]);
  assert.equal(observed, 1);
  assert.ok(concurrent.some(result => result.state === 'already-run'));
  const policyRow = (await adminCall('list')).rows.find(row => row.item.source === 'policy');
  await adminCall('publish', { id: policyRow.id, revision: 1, confirmed: true });
  assert.deepEqual((await get({ tab: 'news' })).data.rows.map(row => row.kind).sort(), ['article', 'policy', 'proposal']);
  assert.deepEqual((await get({ tab: 'news', topic: 'bpo', latest: '1' })).data.rows, []);
  assert.equal((await get({ tab: 'law' })).data.rows[0].kind, 'proposal');
  assert.deepEqual((await get({ tab: 'law', law: 'labor-standards' })).data.rows, []);
  assert.equal((await get({ tab: 'law', law: 'unknown' })).code, 400);
  await adminCall('edit', { id: created.id, revision: 2, item: { ...valid, topics: ['wage', 'bpo'] } });
  assert.equal((await get({ id: created.id })).data.item.title, valid.title);
  assert.deepEqual((await get({ id: created.id })).data.item.topics, ['wage']);
  assert.deepEqual((await get({ tab: 'news', topic: 'bpo' })).data.rows, []);
  await assert.rejects(adminCall('publish', { id: created.id, revision: 2, confirmed: true }), { code: 'failed-precondition' });
  await adminCall('publish', { id: created.id, revision: 3, confirmed: true });
  const bpoResults = (await get({ tab: 'news', topic: 'bpo' })).data.rows;
  assert.deepEqual(bpoResults.map(row => [row.id, row.title, row.url]), [[created.id, valid.title, valid.url]]);
  assert.equal((await get({ id: created.id })).data.item.postedOn, valid.postedOn);
  await adminCall('hide', { id: created.id, revision: 4 });
  assert.equal((await get({ id: created.id })).code, 404);
  assert.equal((await get({ id: legacy.id })).data.item.status, '입법예고');
  const priorSync = (await get({ tab: 'policy' })).data.sources.find(row => row.id === 'policy');
  time += dayMs;
  fail = true;
  await api.sync();
  const result = (await get({ tab: 'policy' })).data;
  assert.equal(result.rows[0].id, policyRow.id);
  const outage = result.sources.find(row => row.id === 'policy');
  assert.equal(outage.state, 'failed');
  assert.equal(outage.lastSuccessAt, priorSync.lastSuccessAt);
  assert.equal(result.sources.find(row => row.id === 'notices').state, 'no-new');
  assert.equal(result.sources.find(row => row.id === 'law').state, 'disabled');
  await adminCall('hold', { id: legacy.id, revision: 2 });
  time += dayMs;
  await api.sync();
  assert.equal((await get({ id: legacy.id })).code, 404);
  assert.equal((await db.collection('rifitHrNewsDrafts').get()).size, 3);

  const { law } = hrNewsCollectors({ key: 'fixture', disabled: new Set(), fetcher: fixtureLawFetch });
  const amendments = await law({ now: time, range: { from: '2026-06-09', to: '2026-06-09' } });
  assert.equal(await api.stageLawAmendments(amendments), 1);
  const pendingLaw = (await adminCall('list')).rows.find(row => row.item.kind === 'law');
  assert.equal((await get({ id: pendingLaw.id })).code, 404);
  await adminCall('publish', { id: pendingLaw.id, revision: pendingLaw.revision, confirmed: true });
  const applicable = (await get({ tab: 'law', law: 'labor-standards' })).data.rows;
  assert.equal(applicable[0].id, pendingLaw.id);
  assert.deepEqual(applicable[0].law.clauses.map(clause => clause.status), ['시행 중', '공포·시행 예정']);
  assert.deepEqual((await get({ tab: 'law', law: 'occupational-safety' })).data.rows, []);
  assert.ok((await get({ tab: 'news' })).data.rows.every(row => row.kind !== 'law'));

  const topicDrafts = [
    {
      kind: 'policy', title: '근로자파견 판단 지침', postedOn: '2019-12-30',
      topics: ['dispatch', 'illegal-dispatch'], url: 'https://www.moel.go.kr/news/enews/report/enewsView.do?news_seq=10630',
      sourceName: '고용노동부',
    },
    {
      kind: 'policy', title: '2027년 적용 최저임금 고시', postedOn: '2026-08-05',
      topics: ['wage', 'minimum-wage'], url: 'https://www.minimumwage.go.kr/customer/notice/view.do?bultnId=4774',
      sourceName: '최저임금위원회',
    },
  ];
  await assert.rejects(adminCall('create', { item: { ...topicDrafts[1], topics: ['wage'] } }),
    { code: 'invalid-argument' });
  for (const item of topicDrafts) {
    const { id } = await adminCall('create', { item });
    const [related, topic] = item.topics;
    assert.equal((await get({ id })).code, 404);
    assert.deepEqual((await get({ tab: 'news', topic })).data.rows, []);
    await adminCall('publish', { id, revision: 1, confirmed: true });
    const results = (await get({ tab: 'news', topic })).data.rows;
    assert.deepEqual(results.map(row => [row.id, row.sourceName, row.url]), [[id, item.sourceName, item.url]]);
    assert.ok((await get({ tab: 'news', topic: related })).data.rows.some(row => row.id === id));
  }
});
