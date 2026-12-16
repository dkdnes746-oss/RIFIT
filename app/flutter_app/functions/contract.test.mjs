import assert from 'node:assert/strict';
import test from 'node:test';

import { decodePdf, extractRequirements, mergeRequirements, monthInSeoul, projectComparison } from './contract.mjs';
import { fetchPublicBids, mergeNotice, noticeTerms, parseNotice } from './public_bids.mjs';
import { approvedBid, feedState, isNewBidForInterest, validBidSubscription, vendorBidHandlers } from './vendor_bids.mjs';
import { validateRfpScope, vendorWorkflowPatch } from './vendor_workspace.mjs';

test('the same company report does not use another free view', () => {
  assert.deepEqual(projectComparison(['A', 'B', 'C'], 'C', false),
    { categories: ['A', 'B', 'C'], remaining: 0 });
  assert.equal(projectComparison(['A', 'B', 'C'], 'D', false), null);
  assert.equal(projectComparison(['A', 'B', 'C'], 'D', true).remaining, null);
  assert.equal(monthInSeoul(new Date('2026-11-30T15:00:00Z')), '2026-12');
});

test('PDF input is bounded and must have a PDF file marker', () => {
  const valid = Buffer.from('%PDF- test');
  assert.deepEqual(decodePdf(valid.toString('base64')), valid);
  assert.equal(decodePdf(Buffer.from('not a document').toString('base64')), null);
  assert.equal(decodePdf('JVBERi0h=invalid'), null);
  assert.equal(decodePdf('A'.repeat(12_000_000)), null);
});

test('Gemini suggestions require a page and evidence and preserve human review', () => {
  const proposed = extractRequirements(JSON.stringify([
    { title: '견적서', quote: '견적서 제출', page: 2, status: 'complete' },
    { title: '사업자등록증', quote: '등록증 첨부', page: 3, status: 'complete' },
    { title: '근거 없는 항목', quote: '', page: 2 },
    { title: '페이지 오류', quote: '예시', page: 0 },
    { title: '사 업 자 등 록 증', quote: '같은 서류', page: 3 },
  ]));
  assert.equal(proposed[0].status, 'review');
  const confirmed = { id: 'existing', title: '견적서', status: 'complete' };
  const merged = mergeRequirements([confirmed], proposed);
  assert.equal(merged.length, 2);
  assert.deepEqual(merged[0], confirmed);
  assert.equal(merged[1].status, 'review');
  assert.equal(merged[1].page, 3);
});

test('a notice preserves deadlines, explicit state and contract evidence', () => {
  const base = {
    bidNtceNo: 'R26BK001', bidNtceOrd: '1', bidNtceNm: '물류센터 운영 업무위탁',
    bidClseDt: '2026-12-15 12:30:00', bidNtceDtlUrl: 'https://unrelated.example/',
    bidNtceDt: '2026-12-10 14:15:00', cntrctCnclsMthdNm: '일반경쟁',
  };
  const first = parseNotice(base);
  assert.equal(first.revision, '001');
  assert.equal(first.submissionDeadline, '2026-12-15T03:30:00.000Z');
  assert.equal(first.updatedAt, '2026-12-10T05:15:00.000Z');
  assert.equal(first.sourceUrl, null);
  assert.equal(first.engagement, '확인 필요');
  assert.equal(first.field, '물류 운영');
  assert.equal(first.matches, true);
  assert.equal(parseNotice({ ...base, bidNtceNm: '물류·콜센터 운영 업무위탁' }).field, '확인 필요');
  assert.equal(parseNotice({ ...base, bidNtceNm: '공무국외출장 파견' }).matches, false);
  assert.equal(parseNotice({ ...base, bidNtceNm: '물류센터 도급' }).engagement, '확인 필요');
  assert.equal(parseNotice({ ...base, indstrytyNm: '근로자파견사업' }).engagement, '근로자파견');
  assert.equal(parseNotice({ ...base, bidNtceOrd: '' }), null);
  assert.deepEqual(noticeTerms({keywords: [' 현장 안내 ', '현장 안내']}), ['현장 안내']);

  const cancelled = parseNotice({ ...base, bidNtceNm: '', ntceKindNm: '취소공고',
    bidClseDt: '', chgDt: '2026-12-11 17:00:00' });
  const now = '2026-12-11T12:00:00.000Z';
  const current = mergeNotice(first, null, now);
  const changed = mergeNotice(cancelled, current, now);
  assert.equal(changed.withdrawn, true);
  assert.equal(changed.submissionDeadline, first.submissionDeadline);
  assert.equal(changed.deadline, '2026-12-11T08:00:00.000Z');
  assert.equal(changed.title, first.title);
  assert.equal(mergeNotice(first, changed, now), null);
});

test('a correction needs source evidence or two different confirmed deadlines', () => {
  const now = '2026-12-10T04:00:00.000Z';
  const first = parseNotice({
    bidNtceNo: 'R26TEST', bidNtceOrd: '000', bidNtceNm: '물류센터 운영 업무위탁',
    ntceKindNm: '등록공고', bidClseDt: '2026-12-20 14:00:00',
  });
  const stored = mergeNotice(first, null, now);
  const reread = mergeNotice({ ...first, revision: '001', updatedAt: now }, stored, now);
  assert.equal(reread.vendorConfirmedChange, null);
  assert.equal(reread.changeNotice, null);
  const deadline = '2026-12-22T05:00:00.000Z';
  const changed = mergeNotice({ ...first, revision: '002', submissionDeadline: deadline }, reread, now);
  assert.equal(changed.vendorConfirmedChange, '마감일 변경');
  assert.equal(changed.changeNotice, '마감일 변경');
  assert.equal(changed.previousSubmissionDeadline, '2026-12-20T05:00:00.000Z');
  assert.equal(changed.submissionDeadline, deadline);
  const repeated = mergeNotice({ ...first, revision: '002', submissionDeadline: deadline,
    updatedAt: '2026-12-10T04:01:00.000Z' }, changed, now);
  assert.equal(repeated.vendorConfirmedChange, '마감일 변경');
  assert.equal(repeated.previousSubmissionDeadline, changed.previousSubmissionDeadline);
});

test('service ingestion retains distinct number/ordinal events and protects the key on failure', async () => {
  const key = 'test-key-not-production';
  const now = new Date('2026-12-10T01:00:00Z');
  const operations = [];
  const mocked = async (url) => {
    assert.equal(url.searchParams.get('serviceKey'), key);
    operations.push([url.pathname, url.searchParams.get('inqryDiv')]);
    const revision = url.searchParams.get('inqryDiv') === '3' ? '002' : '001';
    const item = { bidNtceNo: 'R26BK001', bidNtceOrd: revision, bidNtceNm: '물류센터 운영', bidClseDt: '2026-12-15 12:30' };
    return new Response(JSON.stringify({ response: { header: { resultCode: '00' },
      body: { items: { item: [item, item] }, totalCount: 2 },
    } }));
  };
  const rows = await fetchPublicBids(key, { now, lastSuccessAt: '2026-12-09T23:00:00.000Z', fetcher: mocked });
  assert.deepEqual(rows.map((row) => row.revision), ['001', '002']);
  assert.deepEqual(operations.map((op) => op[1]), ['1', '3']);
  assert.ok(operations.every((op) => op[0].endsWith('getBidPblancListInfoServc')));
  await assert.rejects(() => fetchPublicBids(key, { now, fetcher: async () => { throw new Error(key); } }),
    (error) => error.message === 'Public bid feed request failed.' && !error.message.includes(key));
  await assert.rejects(() => fetchPublicBids(key, { now, terms: ['파견'], fetcher: async () =>
    new Response(JSON.stringify({ response: { header: { resultCode: '00' }, body: { items: '', totalCount: 10 } } })),
  }), /incomplete/);
});

test('feed errors preserve the timestamp and remain distinct from absent integration', () => {
  const latest = '2026-12-10T01:00:00.000Z';
  const now = Date.parse(latest) + 1000;
  assert.deepEqual(feedState(undefined, now), { status: 'unconfigured', lastSuccessAt: null });
  assert.deepEqual(feedState({ status: 'failed', lastSuccessAt: latest }, now), { status: 'failed', lastSuccessAt: latest });
  assert.deepEqual(feedState({ status: 'ready', lastSuccessAt: latest }, now), { status: 'ready', lastSuccessAt: latest });
});

test('only active vendor subscriptions and explicitly approved publications qualify', () => {
  const now = Date.parse('2026-12-10T15:00:00.000Z');
  const org = { role: 'vendor', plan: 'paid', subscriptionExpiresAt: '2027-01-01T15:00:00.000Z' };
  assert.equal(validBidSubscription(org, now), true);
  assert.equal(validBidSubscription({ ...org, role: 'buyer' }, now), false);
  assert.equal(validBidSubscription({ ...org, subscriptionExpiresAt: null }, now), false);
  assert.equal(validBidSubscription({ ...org, subscriptionExpiresAt: new Date(now).toISOString() }, now), false);
  const publication = { visibility: 'refit-public', approvalStatus: 'approved', audience: 'subscribers',
    publishedAt: '2026-12-10T14:00:00.000Z', deadline: '2026-12-14T15:00:00.000Z', field: '물류 운영' };
  assert.equal(approvedBid(publication, now), true);
  for (const excluded of [
    { audience: 'invite-only' }, { visibility: 'private' }, { approvalStatus: 'draft' }, { invitationId: 'secret' },
    { invitedVendorIds: ['id'] },
  ]) assert.equal(approvedBid({ ...publication, ...excluded }, now), false);
  assert.equal(isNewBidForInterest(publication, { '물류 운영': '2026-12-10T13:00:00.000Z' }, 0, now), true);
  assert.equal(isNewBidForInterest(publication, { '제조 운영': '2026-12-10T13:00:00.000Z' }, 0, now), false);
  assert.equal(isNewBidForInterest(publication, { '물류 운영': '2026-12-10T15:00:00.000Z' }, 0, now), false);
});

test('SMS settings can check vendor access without querying any notice or delivering a message', async () => {
  let now = Date.parse('2026-12-10T15:00:00.000Z');
  const expires = '2026-12-11T15:00:00.000Z';
  const unreachable = () => assert.fail('access-only checks must not query notices');
  const db = { collection: () => ({ where: unreachable }), doc: () => ({ get: unreachable }) };
  const need = (condition, code) => {
    if (!condition) throw Object.assign(new Error(code), { code });
  };
  const { list } = vendorBidHandlers({
    db, need, clock: () => now,
    company: async (req, role) => {
      need(req.auth != null, 'unauthenticated');
      need(req.auth.role === role, 'permission-denied');
      return { data: req.auth };
    },
  });
  const data = { kind: 'private', accessOnly: true };
  const paid = { role: 'vendor', plan: 'paid', subscriptionExpiresAt: expires };
  assert.deepEqual(await list({ data, auth: paid }), { access: 'allowed', notices: [] });
  assert.deepEqual(await list({ data, auth: { role: 'vendor', plan: 'free' } }), { access: 'subscription', notices: [] });
  now = Date.parse(expires);
  assert.deepEqual(await list({ data, auth: paid }), { access: 'subscription', notices: [] });
  await assert.rejects(list({ data, auth: { ...paid, role: 'buyer' } }), { code: 'permission-denied' });
  await assert.rejects(list({ data }), { code: 'unauthenticated' });
});


test('Workspace keeps phase scopes, manual checks, and immutable actual submission versions', () => {
  const source = { path: 'source', name: 'RFP.pdf', kind: 'rfp' };
  const proposal = { path: 'proposal-v1', name: '제안서 V1.pdf', kind: 'proposal' };
  const replacement = { path: 'proposal-v2', name: '제안서 V2.pdf', kind: 'proposal' };
  const receipt = { path: 'receipt-v1', name: '접수증.pdf', kind: 'other' };
  const now = '2026-12-10T08:20:00.000Z';
  const fileSet = [source, proposal, replacement, receipt];
  const context = { uid: 'vendor-member', now, need: (condition, code) => { if (!condition) throw Error(code); } };
  let state = { requirements: [], files: fileSet, workflow: { phase: 'initial' } };
  function apply(action, input = {}) {
    const change = vendorWorkflowPatch(state, action, input, context);
    if (change) state = { ...state, ...change };
  }
  const add = (id, method = 'upload', phase = 'initial', obligation = 'required') => apply('item', {
    id, method, phase, obligation, title: '서류 ' + id, sourcePath: source.path, sourceRef: '제출 조건 2항',
  });
  add('electronic', 'electronic');
  add('post-evaluation', 'upload', 'qualification');
  add('original');
  add('onsite', 'onsite');
  add('optional', 'upload', 'initial', 'optional');
  const check = (id, extra = {}) => apply('review', { id, complete: true, checked: true, ...extra });
  assert.throws(() => apply('attach', { id: 'electronic', path: proposal.path }), /failed-precondition/);
  check('electronic', { evidence: '전산 등록 내역 확인' });
  assert.throws(() => check('onsite'), /failed-precondition/);
  assert.throws(() => apply('attach', { id: 'onsite', path: proposal.path }), /failed-precondition/);
  apply('attach', { id: 'original', path: proposal.path });
  apply('review', { id: 'original', complete: false, note: '병상 수가 표기된 실적증명서 필요' });
  assert.equal(state.requirements.find((item) => item.id === 'original').rfp.state, 'supplement');
  assert.equal(validateRfpScope(state.requirements, state.files, state.workflow), true);
  apply('flagSource', { id: '0'.repeat(32), name: '읽을 수 없는 원문.hwp', reason: '형식 확인 불가' });
  assert.throws(() => apply('finalize'), /failed-precondition/);
  apply('reviewException', { id: '0'.repeat(32) });
  apply('finalize');
  check('original');
  assert.equal(state.submittedAt, undefined);
  const details = { id: 'submission-1', at: now, channel: '방문', checked: true, submissionType: 'proposal',
    files: [proposal.path], receipts: [receipt.path] };
  assert.throws(() => apply('submit', { ...details, submissionType: 'sent' }), /invalid-argument/);
  apply('submit', details);
  apply('submit', details);
  assert.equal(state.submissionVersions.length, 1);
  apply('attach', { id: 'original', path: replacement.path });
  assert.equal(state.requirements.find((item) => item.id === 'original').rfp.state, 'registered');
  assert.equal(state.submissionVersions[0].files[0].path, proposal.path);
  apply('submit', { ...details, id: 'submission-2', submissionType: 'price', files: [replacement.path] });
  assert.deepEqual(state.submissionVersions.map((item) => item.submissionType), ['proposal', 'price']);
  assert.deepEqual(state.submissionVersions.map((item) => item.files[0].name),
    ['제안서 V1.pdf', '제안서 V2.pdf']);
  apply('correction', { note: '제출 기한 변경' });
  assert.equal(state.requirements[0].rfp.state, 'recheck');
  assert.equal(state.workflow.confirmed, false);
  assert.equal(state.submissionVersions.length, 2);
});

