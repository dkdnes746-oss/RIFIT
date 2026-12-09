'use strict';

const {createHash} = require('node:crypto');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore} = require('firebase-admin/firestore');
const {onDocumentCreated} = require('firebase-functions/v2/firestore');
const bids = require('./bids');
const {fail} = require('./identity');

const memberRef = ctx => ctx.db.collection('memberships').doc(ctx.uid);
const settingsRef = ctx => memberRef(ctx).collection('preferences').doc('account');

function iso(value) {
  const date = typeof value?.toDate === 'function' ? value.toDate() : new Date(value ?? NaN);
  return Number.isFinite(date.getTime()) ? date.toISOString() : null;
}

function requireActive(doc, ctx) {
  if (!doc.exists || doc.get('status') !== 'approved' || doc.get('orgId') !== ctx.orgId) fail(403, '현재 계정의 기업 소속을 확인할 수 없습니다.');
}

async function accountSettings(ctx) {
  const [member, settings] = await ctx.db.getAll(memberRef(ctx), settingsRef(ctx));
  requireActive(member, ctx);
  return {email:member.get('email'), joinedAt:iso(member.get('approvedAt') || member.createTime), alertEnabled:settings.get('alertEnabled') !== false};
}

async function saveSettings(ctx, input) {
  if (typeof input.alertEnabled !== 'boolean') fail(400, '업무 알림을 받을지 선택해 주세요.');
  return ctx.db.runTransaction(async tx => {
    const member = await tx.get(memberRef(ctx));
    requireActive(member, ctx);
    tx.set(settingsRef(ctx), {alertEnabled:input.alertEnabled}, {merge:true});
    return {email:member.get('email'), joinedAt:iso(member.get('approvedAt') || member.createTime), alertEnabled:input.alertEnabled};
  });
}

function notificationId(ctx, key) {
  return createHash('sha256').update(JSON.stringify([ctx.uid, ctx.orgId, ...key])).digest('hex').slice(0,32);
}

async function notifications(ctx) {
  const [member, settings] = await ctx.db.getAll(memberRef(ctx), settingsRef(ctx));
  requireActive(member, ctx);
  const alertEnabled = settings.get('alertEnabled') !== false;
  const readIds = new Set(settings.get('readIds') || []);
  const items = [];
  function add(key, title, body, time, route) {
    const at = iso(time);
    const id = notificationId(ctx,key);
    items.push({id,title,body,at,route,read:readIds.has(id)});
  }
  add(['member-approved'], '기업 소속 승인', `${ctx.org.name}의 업무 공간을 사용할 수 있습니다.`,
    member.get('approvedAt') || member.createTime || ctx.org.createdAt, 'home');

  if (alertEnabled) {
    // The same bid visibility and subscription checks also govern the notification list.
    const [board, specialty] = await Promise.all([bids.snapshot(ctx), ctx.role === 'operator' ?
      ctx.db.collection('specialtyVerifications').doc(ctx.orgId).get() : null]);
    const eligible = new Set((board.bidAlerts || []).map(item => item.rfpId));
    for (const bid of board.rfps) {
      if (ctx.role === 'buyer') {
        if (bid.effectiveStatus === 'review') add(['review',bid.id,bid.version],
          '제안서 심사 시작', bid.title, bid.status === 'open' ? bid.due : bid.updatedAt, 'review');
        else if (bid.status === 'closed') add(['closed',bid.id,bid.version], '입찰 종료', bid.title, bid.updatedAt, 'review');
        else if (bid.status === 'open') add(['published',bid.id], '입찰 공고 게시', bid.title, bid.publishedAt || bid.updatedAt, 'bids');
      } else if (bid.effectiveStatus === 'open' && (bid.invited.includes(ctx.orgId) || eligible.has(bid.id))) {
        add(['tender',bid.id], bid.invited.includes(ctx.orgId) ? '제안서 제출 초대' : '관심 분야 입찰 공고',
          bid.title, bid.publishedAt || bid.updatedAt, 'bids');
      }
    }
    if (specialty?.exists && ['approved','correction'].includes(specialty.get('status'))) {
      const approved = specialty.get('status') === 'approved';
      add(['specialty',specialty.get('revision'),specialty.get('status')],
        approved ? '주력 분야 검증 승인' : '주력 분야 증빙 보완 요청',
        '주력 분야 관리에서 검토 결과를 확인하세요.', specialty.get('reviewedAt'),'specialty');
    }
  }
  items.sort((a,b)=>(b.at || '').localeCompare(a.at || '') || a.id.localeCompare(b.id));
  const visible = items.slice(0,40);
  return {items:visible, alertEnabled, unread:visible.filter(item=>!item.read).length};
}

async function readNotification(ctx, input) {
  if (typeof input.id !== 'string' || !/^[a-f0-9]{32}$/.test(input.id)) fail(400, '읽음으로 표시할 알림을 확인해 주세요.');
  const list = await notifications(ctx);
  if (!list.items.some(item=>item.id===input.id)) fail(404, '내 계정에서 확인할 수 있는 알림이 아닙니다.');
  await ctx.db.runTransaction(async tx => {
    const [member, settings] = await tx.getAll(memberRef(ctx), settingsRef(ctx));
    requireActive(member, ctx);
    const prior = settings.get('readIds') || [];
    if (!prior.includes(input.id)) tx.set(settingsRef(ctx), {readIds:[...prior.slice(-99),input.id]}, {merge:true});
  });
  return {read:true};
}

// A deactivated member can no longer call workspace APIs. Auth cleanup is repeatable
// after a Cloud Function interruption or an unavailable Firebase Auth service.
async function completeWithdrawal(ref, auth) {
  const snap = await ref.get();
  if (!snap.exists || snap.get('status') === 'completed') return;
  try {
    await auth.updateUser(ref.id,{disabled:true});
    await auth.revokeRefreshTokens(ref.id);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
  }
  await ref.set({status:'completed',completedAt:new Date()},{merge:true});
}

const finalizeAccountWithdrawal = onDocumentCreated({
  region:'asia-northeast3', document:'accountWithdrawals/{uid}', retry:true,
}, async event => {
  if (!event.data) return;
  await completeWithdrawal(getFirestore().collection('accountWithdrawals').doc(event.params.uid),getAuth());
});

async function withdraw(ctx, input, auth = getAuth()) {
  if (input.confirm !== true) fail(400, '개인 계정 탈퇴를 확인해 주세요.');
  const member = memberRef(ctx);
  const task = ctx.db.collection('accountWithdrawals').doc(ctx.uid);
  await ctx.db.runTransaction(async tx => {
    const record = await tx.get(member);
    if (record.exists && record.get('status') === 'withdrawn' && record.get('orgId') === ctx.orgId) return;
    requireActive(record, ctx);
    if (record.get('admin') === true) {
      const admins = await tx.get(ctx.db.collection('memberships').where('orgId','==',ctx.orgId)
        .where('admin','==',true).where('status','==','approved').limit(2));
      if (!admins.docs.some(doc=>doc.id!==ctx.uid)) fail(409, '회사의 마지막 관리자입니다. 다른 구성원에게 관리자 권한을 인계한 뒤 탈퇴해 주세요.');
    }
    const now = new Date();
    tx.update(member,{status:'withdrawn',admin:false,withdrawnAt:now});
    tx.delete(settingsRef(ctx));
    tx.set(ctx.db.collection('membershipRequests').doc(ctx.uid), {status:'withdrawn',pendingDomain:null,
      platformQueue:false,withdrawnAt:now}, {merge:true});
    tx.set(task,{status:'pending',orgId:ctx.orgId,requestedAt:now});
  });
  try {
    await completeWithdrawal(task,auth);
  } catch {
    // The retry-enabled trigger owns the durable task; no private data is logged.
    return {withdrawn:true,authCleanup:'pending'};
  }
  return {withdrawn:true};
}

async function execute(ctx, action, input={}) {
  switch (action) {
    case 'account.settings': return accountSettings(ctx);
    case 'account.saveSettings': return saveSettings(ctx,input);
    case 'account.notifications': return notifications(ctx);
    case 'account.readNotification': return readNotification(ctx,input);
    case 'account.withdraw': return withdraw(ctx,input);
    default: fail(404,'요청한 계정 기능을 찾을 수 없습니다.');
  }
}

module.exports = {execute, withdraw, completeWithdrawal, finalizeAccountWithdrawal};
