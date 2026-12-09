'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {initializeApp,deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {execute,withdraw,completeWithdrawal} = require('../account');
const {hasConsents,membership} = require('../identity');

test('signup requires the three positive consents for the published version', () => {
  const ok={version:'2026-12',terms:true,privacy:true,evidence:true};
  assert.equal(hasConsents(ok),true);
  for (const bad of [null,{...ok,version:'2024-01'},{...ok,evidence:'true'},{...ok,terms:false},{...ok,privacy:null}]) {
    assert.equal(hasConsents(bad),false);
  }
});

async function database(t) {
  const host=process.env.RIFIT_TEST_FIRESTORE_HOST;
  assert.match(host,/^(127\.0\.0\.1|localhost):\d+$/);
  const app=initializeApp({projectId:'demo-rifit'},'acct-'+randomUUID());
  const db=getFirestore(app);
  db.settings({host,ssl:false});
  t.after(async()=>{await db.terminate();await deleteApp(app);});
  return db;
}
const opts={skip:!process.env.RIFIT_TEST_FIRESTORE_HOST, timeout:60_000};
async function setup(ctx,admin=false) {
  await ctx.db.collection('memberships').doc(ctx.uid).set({status:'approved',orgId:ctx.orgId,admin,email:ctx.uid+'@test-firm.co.kr',
    domain:'test-firm.co.kr',approvedAt:new Date()});
}
test('personal settings and read state are private and survive a refresh',opts,async t=>{
  const db=await database(t);
  const group='test-'+randomUUID();
  const ctx={db,orgId:group,uid:'one-'+group,role:'buyer',org:{name:'알림 테스트'}};
  const second={...ctx,uid:'two-'+group};
  await setup(ctx);await setup(second);
  const all = db.collection('rfps');
  const bid={buyerId:ctx.orgId,title:'우리 입찰',due:'2099-01-01T00:00:00Z',status:'open',publishedAt:'2025-02-01T00:00:00Z',updatedAt:'2025-02-01T01:00:00Z',version:1};
  await all.doc(group).set(bid);
  await all.doc('foreign-'+group).set({...bid,buyerId:'unrelated-'+group,title:'타사 비공개 입찰'});
  const settings=await execute(ctx,'account.settings',{uid:second.uid});
  assert.equal(settings.email,ctx.uid+'@test-firm.co.kr');
  assert.equal(settings.alertEnabled,true);
  const list=await execute(ctx,'account.notifications');
  assert.equal(list.items.length,2);
  assert.ok(list.items.some(n=>n.body==='우리 입찰'));
  assert.equal(list.unread,2);
  const id=list.items[0].id;
  await assert.rejects(execute(second,'account.readNotification',{id}),{status:404});
  await execute(ctx,'account.readNotification',{id});
  await execute(ctx,'account.readNotification',{id});
  assert.equal((await execute(ctx,'account.notifications')).unread,1);
  assert.equal((await execute(second,'account.notifications')).unread,2);
  await execute(ctx,'account.saveSettings',{alertEnabled:false});
  assert.equal((await execute(ctx,'account.notifications')).items.length,1);
  await assert.rejects(execute(ctx,'account.saveSettings',{alertEnabled:'true'}),{status:400});
});

test('withdrawal protects last admin; durable deactivation survives Auth cleanup failures',opts,async t=>{
  const db=await database(t);
  const group='withdraw-'+randomUUID();
  const ctx={db,orgId:group,uid:'chief-'+group,role:'operator',admin:true};
  const colleague={...ctx,uid:'member-'+group};
  await setup(ctx,true);await setup(colleague);
  const task=db.collection('accountWithdrawals').doc(ctx.uid);
  const org=db.collection('organizations').doc(group);
  await org.set({name:'사업 기록',domain:'test-firm.co.kr',role:'operator',status:'approved'});
  const calls=[];
  const auth={
    updateUser:async(uid,fields)=>{calls.push(['disable',uid,fields.disabled]);},
    revokeRefreshTokens:async(uid)=>{calls.push(['revoke',uid]);},
  };
  await assert.rejects(withdraw(ctx,{confirm:false},auth),{status:400});
  await assert.rejects(withdraw(ctx,{confirm:true},auth),{status:409});
  assert.equal((await task.get()).exists,false);
  assert.deepEqual(calls,[]);
  await db.collection('memberships').doc(colleague.uid).update({admin:true});
  assert.equal((await withdraw(ctx,{confirm:true},{updateUser:async()=>{throw Error('Auth backend unavailable');}})).authCleanup,'pending');
  assert.equal((await task.get()).get('status'),'pending');
  assert.equal((await db.collection('memberships').doc(ctx.uid).get()).get('status'),'withdrawn');
  assert.equal((await org.get()).get('name'),'사업 기록');
  await assert.rejects(membership(db,{uid:ctx.uid,domain:'test-firm.co.kr',email:ctx.uid+'@test-firm.co.kr'}),{status:403});
  await completeWithdrawal(task,auth);
  await completeWithdrawal(task,auth);
  assert.deepEqual(calls,[['disable',ctx.uid,true],['revoke',ctx.uid]]);
  assert.equal((await task.get()).get('status'),'completed');
  await assert.rejects(withdraw(colleague,{confirm:true},auth),{status:409});
});
