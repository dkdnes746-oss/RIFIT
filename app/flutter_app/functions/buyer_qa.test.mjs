import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc } from 'firebase/firestore';

const projectId = 'demo-rifit-live-data-qa';

test('Buyer Q&A is shared across confirmed buyer companies and editable only by its authors', async t => {
  assert.equal(process.env.GCLOUD_PROJECT, projectId);
  assert.equal(process.env.FIRESTORE_EMULATOR_HOST, '127.0.0.1:58080');
  const app = initializeApp({ projectId });
  const db = getFirestore(app);
  const rules = await initializeTestEnvironment({ projectId });
  const questionId = 'qa-test-' + randomUUID();
  const replyId = 'qa-test-' + randomUUID();
  const post = db.collection('rifitBuyerQaQuestions').doc(questionId);
  t.after(async () => {
    await db.recursiveDelete(post);
    await rules.cleanup();
    await deleteApp(app);
  });

  async function account(handle, role, { status = 'active', verified = true } = {}) {
    const email = handle + '@rifit-qa.example';
    const providerToken = JSON.stringify({
      sub: 'qa-data-' + handle, email, email_verified: verified, name: '비공개 검수 사용자',
    });
    const response = await fetch('http://127.0.0.1:59099/identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=fake-api-key', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        requestUri: 'http://127.0.0.1:58923', returnSecureToken: true,
        postBody: new URLSearchParams({ id_token: providerToken, providerId: 'google.com' }).toString(),
      }),
      signal: AbortSignal.timeout(15000),
    });
    assert.equal(response.status, 200);
    const { localId: uid, idToken } = await response.json();
    const orgId = 'qa-community-' + handle;
    const org = db.doc('rifitOrgs/' + orgId);
    const entries = db.batch();
    entries.set(org, { name: '비공개 QA 기업', role });
    entries.set(org.collection('members').doc(uid), { access: 'member', status });
    entries.set(db.doc('rifitUsers/' + uid), { orgId });
    await entries.commit();
    return { uid, idToken, orgId };
  }

  const [author, peer, vendor, pending, unverified] = await Promise.all([
    account('buyer', 'buyer'),
    account('buyer-peer', 'buyer'),
    account('paid', 'vendor'),
    account('buyer-pending', 'buyer', { status: 'pending' }),
    account('buyer-unverified', 'buyer', { verified: false }),
  ]);

  async function request(data, user) {
    const response = await fetch('http://127.0.0.1:5001/' + projectId + '/asia-northeast3/buyerQa', {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        ...(user ? { authorization: 'Bearer ' + user.idToken } : {}),
      },
      body: JSON.stringify({ data }),
      signal: AbortSignal.timeout(15000),
    });
    return response.json();
  }

  async function ok(data, user = author) {
    const response = await request(data, user);
    assert.ok(response.result, JSON.stringify(response.error));
    return response.result;
  }

  async function deny(data, user, status) {
    const result = await request(data, user);
    assert.equal(result.error?.status, status, JSON.stringify(result));
  }

  const query = { action: 'list', title: '미검수 Q&A 검수', field: 'contactCenter', topic: 'operations' };
  const title = '미검수 Q&A 검수 · 야간 컨택센터 지표';
  const question = {
    action: 'addQuestion', questionId, field: 'contactCenter', topic: 'operations',
    title, situation: '야간 응답률 기준을 정하는 중입니다.', question: '어떤 지표를 확인하시나요?',
    nickname: '클라이언트가 지정한 이름', replyCount: 100,
  };
  await deny(query, null, 'UNAUTHENTICATED');
  await deny(query, vendor, 'PERMISSION_DENIED');
  await deny(query, pending, 'PERMISSION_DENIED');
  await deny(query, unverified, 'FAILED_PRECONDITION');
  await deny({ ...query, workspaceOrgId: author.orgId }, peer, 'PERMISSION_DENIED');
  await deny({ ...query, inspectionOrgId: author.orgId }, author, 'PERMISSION_DENIED');
  await Promise.all([ok(question), ok(question)]);

  const waiting = (await ok({ ...query, status: 'waiting' }, peer)).rows.find(row => row.id === questionId);
  assert.equal(waiting.title, title);
  assert.equal(waiting.replyCount, 0);
  assert.equal(waiting.canEdit, false);
  assert.match(waiting.nickname, /^실무자-[a-f0-9]{10}$/);
  assert.equal(waiting.ownerUid, undefined);
  assert.equal(waiting.ownerOrgId, undefined);
  assert.equal(waiting.situation, undefined);
  assert.equal((await ok({ ...query, field: 'logistics' }, peer)).rows.some(row => row.id === questionId), false);
  await deny({ action: 'thread', questionId }, vendor, 'PERMISSION_DENIED');
  await deny({ ...question, action: 'editQuestion', version: waiting.version }, peer, 'PERMISSION_DENIED');
  await deny({ action: 'deleteQuestion', questionId, version: waiting.version }, peer, 'PERMISSION_DENIED');

  const reply = { action: 'addReply', questionId, replyId, text: '야간 응답률과 재문의율을 함께 봅니다.' };
  await Promise.all([ok(reply, peer), ok(reply, peer)]);
  const thread = await ok({ action: 'thread', questionId });
  assert.equal(thread.question.canEdit, true);
  assert.equal(thread.question.replyCount, 1);
  assert.equal(thread.replies.length, 1);
  assert.equal(thread.replies[0].text, reply.text);
  assert.equal(thread.replies[0].canEdit, false);
  assert.match(thread.replies[0].nickname, /^실무자-/);
  assert.equal(thread.replies[0].ownerUid, undefined);
  assert.equal((await ok({ ...query, status: 'waiting' }, peer)).rows.some(row => row.id === questionId), false);
  assert.equal((await ok({ ...query, status: 'answered' }, peer)).rows.find(row => row.id === questionId).replyCount, 1);
  await deny({ ...reply, action: 'editReply', version: 1 }, author, 'PERMISSION_DENIED');
  await deny({ action: 'deleteReply', questionId, replyId, version: 1 }, author, 'PERMISSION_DENIED');
  await ok({ ...reply, action: 'editReply', version: 1, text: '응답률과 재문의율을 시간대별로 봅니다.' }, peer);
  await deny({ ...reply, action: 'editReply', version: 1 }, peer, 'ABORTED');

  const client = rules.authenticatedContext(author.uid).firestore();
  await assertFails(getDoc(doc(client, post.path)));
  await assertFails(getDoc(doc(client, post.path + '/replies/' + replyId)));
  await assertFails(getDoc(doc(client, 'rifitOrgs/' + author.orgId + '/buyerQaIdentity/' + author.uid)));
  await assertFails(setDoc(doc(client, post.path), { title: '직접 API 위조' }));

  await ok({ action: 'deleteReply', questionId, replyId, version: 2 }, peer);
  assert.equal((await ok({ action: 'thread', questionId })).question.replyCount, 0);
  await ok({ ...question, action: 'editQuestion', version: 1, title: '수정된 질문' });
  assert.equal((await ok({ action: 'thread', questionId }, peer)).question.title, '수정된 질문');
  await ok({ action: 'deleteQuestion', questionId, version: 2 });
  await deny({ action: 'thread', questionId }, author, 'NOT_FOUND');
  assert.equal((await ok(query, peer)).rows.some(row => row.id === questionId), false);
});
