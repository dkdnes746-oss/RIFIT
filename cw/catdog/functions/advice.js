'use strict';

const {FieldValue} = require('firebase-admin/firestore');
const {
  fail,
  id,
  text,
  hash,
  ownerRoot,
  deletionRef,
  assertActive,
  sliceData,
  petView,
  recordView,
  reportView,
  vetView,
} = require('./care-data');
const {notify} = require('./psig-account');

const pending = ['requested', 'awaiting_info'];
const publicFields = [
  'petId',
  'pet',
  'question',
  'status',
  'vetId',
  'vetName',
  'expectedAt',
  'createdAt',
  'answer',
  'answeredAt',
  'sharedRecords',
  'report',
  'infoQuestion',
  'information',
  'infoRequestedAt',
  'informationAt',
];
function view(snap, uid) {
  const data = snap.data();
  return {id: snap.id, ...sliceData(data, publicFields), mine: data.ownerId === uid};
}

async function consultationPage(ctx) {
  const coll = ctx.db.collection('consultations');
  const queries = [coll.where('ownerId', '==', ctx.uid)];
  if (ctx.isVet) queries.push(coll.where('vetId', '==', ctx.uid));
  const pages = await Promise.all(queries.map((q) => q.orderBy('createdAt', 'desc').limit(50).get()));
  const docs = pages.flatMap((page) => page.docs);
  const assigned = docs.filter(
    (doc) => doc.get('ownerId') !== ctx.uid && !['cancelled', 'expired'].includes(doc.get('status')),
  );
  const owners = [...new Set(assigned.map((doc) => doc.get('ownerId')))];
  const tasks = owners.length
    ? await ctx.db.getAll(...owners.map((uid) => ctx.db.collection('psigDeletions').doc(uid)))
    : [];
  const activeOwners = new Set(tasks.filter((task) => !task.exists).map((task) => task.id));
  const visible = docs.filter(
    (doc) =>
      doc.get('ownerId') === ctx.uid ||
      (activeOwners.has(doc.get('ownerId')) && !['cancelled', 'expired'].includes(doc.get('status'))),
  );
  const entries = new Map(visible.map((doc) => [doc.id, view(doc, ctx.uid)]));
  return [...entries.values()].sort((a, b) => b.createdAt.localeCompare(a.createdAt));
}

async function create(ctx, data) {
  const petId = id(data.petId, '반려동물'),
    vetId = id(data.vetId, '담당 수의사'),
    requestId = id(data.requestId, '요청 번호');
  const reportId = data.reportId ? id(data.reportId, '리포트') : null;
  if (data.consent !== true)
    fail('failed-precondition', '선택한 기록을 담당 수의사에게 공유하는 데 동의해 주세요.');
  if (!Array.isArray(data.urgentFlags) || data.urgentFlags.length)
    fail(
      'failed-precondition',
      '위급 징후가 있으면 자문 답변을 기다리지 말고 가까운 동물병원에 전화하세요.',
    );
  if (!Array.isArray(data.recordIds) || data.recordIds.length > 10)
    fail('invalid-argument', '공유할 기록을 최대 10건 선택해 주세요.');
  const recordIds = [...new Set(data.recordIds.map((key) => id(key, '기록')))].sort();
  const question = text(data.question, 1500, '질문'),
    fp = hash(petId, vetId, reportId, recordIds, question);
  const root = ownerRoot(ctx),
    wallet = ctx.db.collection('entitlements').doc(ctx.uid);
  const ref = ctx.db.collection('consultations').doc(hash(ctx.uid, requestId));
  return ctx.db.runTransaction(async (tx) => {
    const [account, del, prior] = await tx.getAll(root, deletionRef(ctx), ref);
    assertActive(account, del);
    if (prior.exists) {
      if (prior.get('fingerprint') !== fp) fail('already-exists', '다른 질문과 같은 요청 번호입니다.');
      return view(prior, ctx.uid);
    }
    if (process.env.PSIG_ADVICE_ENABLED !== 'true')
      fail('failed-precondition', '수의사 자문 접수를 준비하고 있습니다.');
    if (ctx.uid === vetId) fail('failed-precondition', '다른 담당 수의사를 선택해 주세요.');
    const refs = [
      root.collection('pets').doc(petId),
      ctx.db.collection('vets').doc(vetId),
      ctx.db.collection('psigDeletions').doc(vetId),
      wallet,
      ...recordIds.map((key) => root.collection('records').doc(key)),
    ];
    if (reportId) refs.push(root.collection('reports').doc(reportId));
    const [pet, vet, vetDeletion, ent, ...shared] = await tx.getAll(...refs);
    if (!pet.exists || shared.some((s) => !s.exists || s.get('petId') !== petId)) {
      fail('not-found', '같은 반려동물의 기록과 리포트만 공유할 수 있습니다.');
    }
    if (reportId && shared.at(-1).get('status') === 'urgent')
      fail(
        'failed-precondition',
        '위급 징후가 있는 리포트입니다. 자문을 기다리지 말고 가까운 동물병원에 전화하세요.',
      );
    if (
      !vet.exists ||
      vetDeletion.exists ||
      vet.get('verified') !== true ||
      vet.get('available') !== true
    )
      fail('failed-precondition', '접수할 수 있는 담당 수의사를 선택해 주세요.');
    const credits = ent.get('vetCredits');
    if (!Number.isSafeInteger(credits) || credits <= 0)
      fail('resource-exhausted', '사용할 수 있는 수의사 자문 이용권이 없습니다.');
    const profile = vetView(vet),
      now = Date.now();
    const consultation = {
      petId,
      pet: petView(pet),
      question,
      vetId,
      vetName: profile.name,
      status: 'requested',
      createdAt: new Date(now).toISOString(),
      expectedAt: new Date(now + profile.expectedHours * 3600000).toISOString(),
      sharedRecords: shared.slice(0, recordIds.length).map(recordView),
      ...(reportId ? {report: reportView(shared.at(-1))} : {}),
    };
    tx.create(ref, {
      ...consultation,
      ownerId: ctx.uid,
      fingerprint: fp,
      reservation: 'held',
      consentAt: consultation.createdAt,
    });
    tx.update(wallet, {vetCredits: FieldValue.increment(-1)});
    return {id: ref.id, ...consultation, mine: true};
  });
}

function returnCredit(tx, db, ref, row, status, ownerDeleted = false) {
  if (!pending.includes(row.status) || row.reservation !== 'held') return false;
  tx.update(ref, {status, reservation: 'returned', closedAt: new Date().toISOString()});
  if (!ownerDeleted)
    tx.set(
      db.collection('entitlements').doc(row.ownerId),
      {vetCredits: FieldValue.increment(1)},
      {merge: true},
    );
  return true;
}

async function change(ctx, action, data) {
  const ref = ctx.db.collection('consultations').doc(id(data.id, '자문'));
  const forVet = ['advice.reply', 'advice.askInfo'].includes(action);
  const field =
    action === 'advice.reply'
      ? {answer: text(data.answer, 3000, '답변')}
      : action === 'advice.askInfo'
        ? {infoQuestion: text(data.question, 1000, '보완 질문')}
        : action === 'advice.provideInfo'
          ? {information: text(data.information, 2000, '추가 정보')}
          : {};
  const result = await ctx.db.runTransaction(async (tx) => {
    const refs = [ref, ownerRoot(ctx), deletionRef(ctx)];
    if (forVet) refs.push(ctx.db.collection('vets').doc(ctx.uid));
    const [doc, account, del, vet] = await tx.getAll(...refs);
    assertActive(account, del);
    const row = doc.data();
    if (
      !row ||
      (forVet
        ? !ctx.isVet || vet?.get('verified') !== true || row.vetId !== ctx.uid
        : row.ownerId !== ctx.uid)
    ) {
      fail('not-found', '접근할 수 있는 자문 요청이 없습니다.');
    }
    if (forVet && (await tx.get(ctx.db.collection('psigDeletions').doc(row.ownerId))).exists) {
      fail('not-found', '접근할 수 있는 자문 요청이 없습니다.');
    }
    const prev = view(doc, ctx.uid);
    if (pending.includes(row.status) && Date.parse(row.expectedAt) <= Date.now()) {
      returnCredit(tx, ctx.db, ref, row, 'expired');
      return {
        response: forVet ? {id: doc.id, status: 'expired', mine: false} : {...prev, status: 'expired'},
      };
    }
    const now = new Date().toISOString();
    let patch;
    if (action === 'advice.cancel') {
      if (row.status === 'cancelled' || row.status === 'expired') return {response: prev};
      if (!returnCredit(tx, ctx.db, ref, row, 'cancelled'))
        fail('failed-precondition', '답변이 완료된 자문은 취소할 수 없습니다.');
      return {response: {...prev, status: 'cancelled'}};
    }
    if (action === 'advice.reply') {
      if (row.status === 'answered' && row.answer === field.answer) return {response: prev};
      if (!pending.includes(row.status) || row.reservation !== 'held')
        fail('failed-precondition', '답변 가능한 상태가 아닙니다.');
      patch = {...field, status: 'answered', answeredAt: now};
      tx.update(ref, {...patch, reservation: 'used'});
    } else if (action === 'advice.askInfo') {
      if (row.status === 'awaiting_info' && row.infoQuestion === field.infoQuestion)
        return {response: prev};
      if (row.status !== 'requested')
        fail('failed-precondition', '보완을 요청할 수 있는 상태가 아닙니다.');
      patch = {
        ...field,
        status: 'awaiting_info',
        infoRequestedAt: now,
        information: null,
        informationAt: null,
      };
      tx.update(ref, patch);
    } else {
      if (row.status === 'requested' && row.information === field.information) return {response: prev};
      if (row.status !== 'awaiting_info')
        fail('failed-precondition', '담당 수의사의 보완 요청이 없습니다.');
      patch = {...field, status: 'requested', informationAt: now};
      tx.update(ref, patch);
    }
    return {response: {...prev, ...patch}, notifyUid: forVet ? row.ownerId : null};
  });
  if (result.notifyUid) {
    try {
      await notify(ctx, result.notifyUid);
    } catch {
      /* The answer is already in the authenticated inbox. */
    }
  }
  return result.response;
}

async function expireAdvice({db}) {
  const due = await db
    .collection('consultations')
    .where('status', 'in', pending)
    .where('expectedAt', '<=', new Date().toISOString())
    .orderBy('expectedAt')
    .limit(150)
    .get();
  let expired = 0;
  for (const doc of due.docs) {
    const changed = await db.runTransaction(async (tx) => {
      const live = await tx.get(doc.ref);
      if (!live.exists || Date.parse(live.get('expectedAt')) > Date.now()) return false;
      const ownerDeletion = await tx.get(db.collection('psigDeletions').doc(live.get('ownerId')));
      return returnCredit(tx, db, doc.ref, live.data(), 'expired', ownerDeletion.exists);
    });
    if (changed) expired++;
  }
  return {expired};
}
function adviceAction(ctx, action, data) {
  if (action === 'advice.create') return create(ctx, data);
  if (['advice.cancel', 'advice.reply', 'advice.askInfo', 'advice.provideInfo'].includes(action))
    return change(ctx, action, data);
  fail('not-found', '지원하지 않는 자문 기능입니다.');
}
module.exports = {adviceAction, consultationPage, expireAdvice, returnCredit};
