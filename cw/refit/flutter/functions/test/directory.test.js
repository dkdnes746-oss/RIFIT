'use strict';

const assert = require('node:assert/strict');
const {test} = require('node:test');
const {Timestamp} = require('firebase-admin/firestore');
const {execute, snapshot} = require('../directory');

function workspace() {
  const store = new Map();
  let pending = Promise.resolve();

  function document(path) {
    const result = {
      id: path.split('/').at(-1),
      path,
      async get() {
        const value = store.get(path);
        return {id: result.id, ref: result, exists: value !== undefined, data: () => value, get: (key) => value?.[key]};
      },
      collection(name) { return collection(`${path}/${name}`); },
    };
    return result;
  }

  function compare(left, right) {
    return left?.toMillis && right?.toMillis
      ? left.toMillis() - right.toMillis()
      : String(left).localeCompare(String(right));
  }

  function collection(path, filters = [], count = Infinity, ordered = '__name__', after = '') {
    function query(nextFilters = filters, nextCount = count, nextOrder = ordered, nextAfter = after) {
      return collection(path, nextFilters, nextCount, nextOrder, nextAfter);
    }
    return {
      doc: (key) => document(`${path}/${key}`),
      where: (...filter) => query([...filters, filter]),
      limit: (value) => query(filters, value),
      orderBy: (field) => query(filters, count, String(field)),
      startAfter: (value) => query(filters, count, ordered, value),
      async get() {
        const rows = [...store.entries()].filter(([key, data]) =>
          key.slice(0, key.lastIndexOf('/')) === path &&
          key.split('/').at(-1) > after &&
          filters.every(([field, operation, expected]) => {
            if (operation === '==') return data[field] === expected;
            if (operation === 'in') return expected.includes(data[field]);
            if (operation === 'array-contains') return (data[field] || []).includes(expected);
            return operation === '>' && data[field] && compare(data[field], expected) > 0;
          }));
        rows.sort((left, right) => ordered === '__name__'
          ? compare(left[0], right[0]) : compare(left[1][ordered], right[1][ordered]));
        const docs = await Promise.all(rows.slice(0, count).map(([key]) => document(key).get()));
        return {docs, size: docs.length};
      },
    };
  }

  const db = {
    collection,
    runTransaction(run) {
      const task = pending.then(async () => {
        const updates = [];
        const get = (ref) => {
          assert.equal(updates.length, 0, 'reads precede writes');
          return ref.get();
        };
        const result = await run({
          get,
          getAll: (...refs) => Promise.all(refs.map(get)),
          set(ref, data, options) {
            updates.push(() => {
              const before = options?.merge ? {...store.get(ref.path)} : {};
              for (const [key, value] of Object.entries(data)) {
                before[key] = value?.constructor?.name === 'NumericIncrementTransform'
                  ? (before[key] || 0) + value.operand : value;
              }
              store.set(ref.path, before);
            });
          },
          delete: (ref) => updates.push(() => store.delete(ref.path)),
        });
        updates.forEach((apply) => apply());
        return result;
      });
      pending = task.catch(() => {});
      return task;
    },
  };
  const context = (orgId, role = 'buyer', plan = {}) => ({
    db, orgId, uid: `uid-${orgId}`, role, org: {name: `기업 ${orgId}`}, ...plan,
  });
  return {store, context};
}

function record(store, id, extra = {}) {
  store.set(`operatorDirectory/${id}`, {
    status: 'published',
    name: `업체 ${id}`,
    category: '물류센터',
    region: '경기',
    summary: '수도권 물류 운영 경험',
    filters: ['all', 'category:물류센터', 'region:경기', 'category:물류센터|region:경기'],
    specialties: [{name: '입출고', share: 100}],
    cases: [{title: '공개 실적', description: '현장 재고 관리'}],
    hasFinance: true,
    ...extra,
  });
  store.set(`directoryFinance/${id}`, {
    verified: true,
    year: 2025,
    grade: 'A',
    indicators: [{label: '매출', value: 150, unit: '억원', sourceFile: 'private.pdf'}],
    privateNote: '검토용 메모',
  });
}

const errorStatus = (expected) => (error) => error.status === expected;
const future = () => new Date(Date.now() + 2 * 86400000).toISOString();

test('ten public detail opens and favorite changes remain free after the report allowance is exhausted', async () => {
  const {store, context} = workspace();
  const buyer = context('original');
  for (let i = 1; i <= 12; i += 1) record(store, `operator-${i}`);
  for (let i = 1; i <= 3; i += 1) {
    await execute(buyer, 'directory.finance', {operatorId: `operator-${i}`});
  }
  for (let i = 1; i <= 10; i += 1) {
    const operatorId = `operator-${i}`;
    const result = await execute(buyer, 'directory.detail', {operatorId});
    assert.equal(result.profile.cases[0].title, '공개 실적');
    assert.deepEqual(result.profile.specialties, []);
    assert.equal(result.profile.specialtyVerification, null);
    assert(!Object.hasOwn(result.profile, 'grade'));
    await execute(buyer, 'directory.favorite', {operatorId, saved: true});
  }
  const data = (await snapshot(buyer)).directory;
  assert.equal(data.quota.used, 3);
  assert.equal(data.favoriteIds.length, 10);
  assert.equal((await snapshot(context('another'))).directory.favoriteIds.length, 0);
});

test('reports charge each vetted company once per KST month and never charge missing reports', async () => {
  const {store, context} = workspace();
  const buyer = context('buyer');
  for (const id of ['one', 'two', 'three', 'four', 'missing']) record(store, id);
  store.delete('directoryFinance/missing');
  await assert.rejects(execute(buyer, 'directory.finance', {operatorId: 'missing'}), errorStatus(404));
  assert.equal((await snapshot(buyer)).directory.quota.used, 0);

  const first = await execute(buyer, 'directory.finance', {operatorId: 'one'});
  assert.equal(first.quota.remaining, 2);
  assert(!Object.hasOwn(first, 'privateNote'));
  assert.deepEqual(first.indicators, [{label: '매출', value: 150, unit: '억원'}]);
  assert.equal((await execute(buyer, 'directory.finance', {operatorId: 'one'})).quota.used, 1);

  await Promise.all(['two', 'three'].map((operatorId) => execute(buyer, 'directory.finance', {operatorId})));
  assert.equal((await snapshot(buyer)).directory.quota.used, 3);
  await assert.rejects(execute(buyer, 'directory.finance', {operatorId: 'four'}), errorStatus(429));
  assert.equal((await execute(buyer, 'directory.finance', {operatorId: 'one'})).quota.used, 3);
  await assert.rejects(execute(context('buyer', 'buyer', {workPro: true}), 'directory.finance', {operatorId: 'four'}), errorStatus(429));
  await assert.rejects(execute(context('four', 'operator'), 'directory.finance', {operatorId: 'one'}), errorStatus(403));
});

test('only owned active or reviewing tenders grant waivers for invited or submitted companies', async () => {
  const {store, context} = workspace();
  const buyer = context('buyer');
  for (const id of ['one', 'two', 'three', 'invited', 'submitted', 'unrelated']) record(store, id);
  for (const operatorId of ['one', 'two', 'three']) await execute(buyer, 'directory.finance', {operatorId});
  store.set('rfps/own', {buyerId: 'buyer', status: 'open', due: future(), invited: ['invited']});
  store.set('rfps/own/proposals/submitted', {status: 'submitted'});
  store.set('rfps/own/proposals/unrelated', {status: 'draft'});
  store.set('rfps/other', {buyerId: 'another', status: 'open', due: future(), invited: ['unrelated']});

  assert.equal((await execute(buyer, 'directory.finance', {operatorId: 'invited'})).quota.used, 3);
  assert.equal((await execute(buyer, 'directory.finance', {operatorId: 'submitted'})).quota.used, 3);
  await assert.rejects(execute(buyer, 'directory.finance', {operatorId: 'unrelated'}), errorStatus(429));
  await assert.rejects(execute(buyer, 'directory.finance', {operatorId: 'unrelated', rfpId: 'other'}), errorStatus(429));
  store.get('rfps/own').status = 'review';
  assert.equal((await execute(buyer, 'directory.finance', {operatorId: 'invited'})).quota.used, 3);
  store.get('rfps/own').status = 'closed';
  await assert.rejects(execute(buyer, 'directory.finance', {operatorId: 'invited'}), errorStatus(429));

  for (let i = 0; i < 30; i += 1) {
    store.set(`rfps/first-${String(i).padStart(2, '0')}`, {buyerId: 'buyer', status: 'open', due: future()});
  }
  store.set('rfps/later', {buyerId: 'buyer', status: 'review', invited: ['invited']});
  assert.equal((await execute(buyer, 'directory.finance', {operatorId: 'invited'})).quota.used, 3);
});

test('expired sponsorship remains organic, active sponsorship respects filters, and operators cannot forge it', async () => {
  const {store, context} = workspace();
  record(store, 'current', {promoUntil: Timestamp.fromMillis(Date.now() + 86400000)});
  record(store, 'expired', {promoUntil: Timestamp.fromMillis(Date.now() - 60000)});
  store.set('organizations/forged', {name: '업체 forged', role: 'operator', status: 'approved'});
  await execute(context('forged', 'operator', {promoPro: true}), 'directory.saveProfile', {
    category: '물류센터',
    region: '경기',
    summary: '기업 운영 경험',
    specialties: [],
    cases: [],
    promoUntil: future(),
    grade: 'A',
  });
  const response = await execute(context('buyer'), 'directory.search', {category: '물류센터', region: '경기'});
  assert.deepEqual(response.sponsors.map((row) => row.id), ['current']);
  assert.deepEqual(response.operators.map((row) => row.id), ['current', 'expired', 'forged']);
  assert(response.operators.every((row) => !row.isSponsored));
  assert.equal(store.get('operatorDirectory/forged').promoUntil, null);
  assert(!Object.hasOwn(store.get('operatorDirectory/forged'), 'grade'));
  assert.deepEqual((await execute(context('buyer'), 'directory.search', {region: '서울'})).sponsors, []);
  assert.deepEqual(await execute(context('buyer'), 'directory.impressions', {operatorIds: ['expired', 'current']}), {counted: 1});
  assert.deepEqual(await execute(context('buyer'), 'directory.impressions', {operatorIds: ['current']}), {counted: 0});
});

test('favorites remain writable and discoverable beyond the first page', async () => {
  const {store, context} = workspace();
  const buyer = context('buyer');
  for (let i = 0; i < 81; i += 1) {
    const operatorId = `operator-${String(i).padStart(2, '0')}`;
    record(store, operatorId);
    await execute(buyer, 'directory.favorite', {operatorId, saved: true});
  }
  const first = (await snapshot(buyer)).directory;
  assert.equal(first.favorites.length, 80);
  const next = await execute(buyer, 'directory.favoritesList', {after: first.favoriteNextCursor});
  assert.deepEqual(next.favoriteIds, ['operator-80']);
  assert.equal(next.favoriteNextCursor, null);
  assert.equal((await execute(buyer, 'directory.detail', {operatorId: 'operator-80'})).saved, true);
});

test('only platform verification staff can write a vetted report and withdrawn data consumes no allowance', async () => {
  const {store, context} = workspace();
  record(store, 'company');
  store.set('organizations/company', {name: '업체 company', role: 'operator', status: 'approved'});
  const input = {
    operatorId: 'company', verified: true, year: 2025, asOf: '2025-12-31', source: '검증된 재무자료', grade: 'A',
    indicators: [{label: '매출', value: 150, unit: '억원'}],
  };
  await assert.rejects(execute(context('company', 'operator', {admin: true}), 'directory.setFinance', input), errorStatus(403));
  const verifier = context('verification', 'buyer', {platformAdmin: true});
  await execute(verifier, 'directory.setFinance', input);
  assert.equal(store.get('operatorDirectory/company').hasFinance, true);
  assert(!Object.hasOwn(store.get('operatorDirectory/company'), 'indicators'));
  await execute(verifier, 'directory.setFinance', {operatorId: 'company', verified: false});
  await assert.rejects(execute(context('buyer'), 'directory.finance', {operatorId: 'company'}), errorStatus(404));
  assert.equal((await snapshot(context('buyer'))).directory.quota.used, 0);
});

test('paid extra cases and campaigns disappear at expiry without hiding the representative case', async () => {
  const {store, context} = workspace();
  const operator = context('sponsored', 'operator', {promoPro: true});
  const buyer = context('buyer');
  const settings = {
    category: '급여·인사관리', region: '경기', summary: '인사 운영',
    specialties: [{name: '급여', share: 100}],
    cases: [
      {title: '대표 실적', description: '사례 본문'},
      {title: '추가 실적', description: '추가 본문'},
    ],
  };
  const company = {role: 'operator', status: 'approved', name: '후원 업체', promoUntil: Timestamp.fromMillis(Date.now() + 86400000)};
  store.set('organizations/sponsored', company);
  await execute(operator, 'directory.saveProfile', settings);
  await execute(operator, 'directory.savePromotion', {title: '광고 제목', body: '광고 소개'});
  const ads = await execute(buyer, 'directory.search', {category: '급여·인사관리'});
  assert.equal(ads.sponsors[0].campaign.title, '광고 제목');
  const paid = (await execute(buyer, 'directory.detail', {operatorId: 'sponsored', ad: true})).profile;
  assert.deepEqual(paid.cases.map((entry) => entry.title), ['대표 실적', '추가 실적']);
  await execute(buyer, 'directory.detail', {operatorId: 'sponsored', ad: true});
  assert.equal((await snapshot(operator)).directory.metrics.clicks, 1);
  assert.equal((await snapshot(operator)).directory.metrics.impressions, 1);
  const expiredAt = Timestamp.fromMillis(Date.now() - 1000);
  company.promoUntil = expiredAt;
  store.get('operatorDirectory/sponsored').promoUntil = expiredAt;
  await assert.rejects(execute(operator, 'directory.savePromotion', {title: '가짜', body: '가짜 광고'}), errorStatus(403));
  await assert.rejects(execute(operator, 'directory.saveProfile', settings), errorStatus(403));
  await execute(operator, 'directory.saveProfile', {...settings, cases: settings.cases.slice(0, 1)});
  const free = (await execute(buyer, 'directory.detail', {operatorId: 'sponsored'})).profile;
  assert.deepEqual(free.cases.map((entry) => entry.title), ['대표 실적']);
  assert(!Object.hasOwn(free, 'campaign'));
  const post = (await snapshot(context('sponsored', 'operator', {promoPro: false}))).directory;
  assert.equal(post.metrics, null);
  assert.equal(post.promotion.cases.length, 1);
  assert.equal(store.get('operatorDirectory/sponsored').caseExtras[0].title, '추가 실적');
});

test('finance exposes three yearly periods, preserving negatives and marking missing values', async () => {
  const {store, context} = workspace();
  record(store, 'company');
  store.set('organizations/company', {name: '업체 company', role: 'operator', status: 'approved'});
  const verifier = context('verification', 'buyer', {platformAdmin: true});
  await execute(verifier, 'directory.setFinance', {
    operatorId:'company', verified:true, year:2025, asOf:'2025-12-31', source:'검증된 재무자료', grade:'B',
    periods:[
      {year:2025, revenueMillionKrw:1600, operatingProfitMillionKrw:-30, cashLiquidityRatio:38.5},
      {year:2024, revenueMillionKrw:1400},
    ],
  });
  const report = await execute(context('reader'), 'directory.finance', {operatorId:'company'});
  assert.equal(report.asOf, '2025-12-31');
  assert.equal(report.grade, 'B');
  assert.deepEqual(report.periods, [
    {year:2023, revenueMillionKrw:null, operatingProfitMillionKrw:null, cashLiquidityRatio:null},
    {year:2024, revenueMillionKrw:1400, operatingProfitMillionKrw:null, cashLiquidityRatio:null},
    {year:2025, revenueMillionKrw:1600, operatingProfitMillionKrw:-30, cashLiquidityRatio:38.5},
  ]);
});
