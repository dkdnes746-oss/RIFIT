'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const id = require('../identity');

function actor(uid, email, extra={}) {
  return id.corporateIdentity({
    uid, email, email_verified:true, firebase:{sign_in_provider:'password'}, ...extra,
  });
}

test('only a verified company email from the configured provider enters approval', () => {
  const claims = {email:' Dev@FirM.co.kr ', uid:'ID', email_verified:true, firebase:{sign_in_provider:'password'}};
  assert.deepEqual(id.corporateIdentity(claims), {uid:'ID',email:'dev@firm.co.kr',domain:'firm.co.kr',platformAdmin:false});
  for (const invalid of [{email:'worker@naver.com'},{email_verified:false},{email:'broken'},
    {email:'a@domain/company.test'},{firebase:{sign_in_provider:'anonymous'}}]) {
    assert.throws(() => id.corporateIdentity({...claims,...invalid}), {status:403});
  }
  assert.equal(id.corporateIdentity({...claims,rifitAdmin:'true'}).platformAdmin,false);
});

test('pending memberships fail closed; paid marketing requires an operator with an unexpired server entitlement', () => {
  const person = actor('example', 'owner@firm.co.kr');
  assert.throws(() => id.context({}, {}, person, null), {status:403,code:'approval_required'});
  const subscription = {workUntil:Timestamp.fromMillis(Date.now()+60_000),promoUntil:Timestamp.fromMillis(Date.now()+60_000)};
  const get = (role,extras={}) => id.context({}, {}, person, {orgId:'org',admin:false,org:{role,...subscription,...extras}});
  assert.equal(get('buyer').workPro,true);
  assert.equal(get('buyer').promoPro,false);
  assert.equal(get('operator').promoPro,true);
  assert.equal(get('operator',{promoUntil:Timestamp.fromMillis(10)}).promoPro,false);
  assert.equal(get('operator',{promoUntil:'never'}).promoPro,false);
});

test('new domain, employee approvals, cross-company rejection, and idempotency', {
  skip: !process.env.RIFIT_TEST_FIRESTORE_HOST,
  timeout:60_000,
}, async () => {
  const hostname = process.env.RIFIT_TEST_FIRESTORE_HOST;
  assert.match(hostname,/^(127\.0\.0\.1|localhost):\d+$/);
  const prefix = randomUUID().slice(0,8);
  const app = initializeApp({projectId:'demo-rifit'}, 'identity-'+prefix);
  const db = getFirestore(app);
  db.settings({host:hostname,ssl:false});
  const domain = 'org-'+prefix+'.co.kr';
  const platform=actor('staff-'+prefix,'staff@rifit.co.kr',{rifitAdmin:true});
  const first=actor('chief-'+prefix,'chief@'+domain);
  const coworker=actor('ops-'+prefix,'ops@'+domain);
  const foreign=actor('other-'+prefix,'employee@other-'+prefix+'.co.kr');
  const consents = {version:'2026-12',terms:true,privacy:true,evidence:true};
  try {
    assert.equal((await id.status(db,first)).state,'new');
    await assert.rejects(id.apply(db,first,{name:'회사',role:'buyer'}),{status:400});
    await assert.rejects(id.apply(db,first,{name:'회사',role:'buyer',consents:{...consents,evidence:false}}),{status:400});
    let status=await id.apply(db,first,{consents,name:'예시 사용기업',role:'buyer',admin:true});
    assert.equal(status.state,'pending');
    assert.equal(status.registered,false);
    const signUp=db.collection('membershipRequests').doc(first.uid);
    assert.ok((await signUp.get()).get('consents.acceptedAtMs')>0);
    await signUp.update({consents:null});
    assert.equal((await id.status(db,first)).state,'consent');
    await assert.rejects(id.decide(db,platform,{uid:first.uid,decision:'approve'}),{status:409});
    await id.apply(db,first,{consents,name:'덮어쓰기',role:'operator'});
    await id.apply(db,coworker,{consents,name:'경합 신청',role:'operator'});
    await assert.rejects(id.decide(db,first,{uid:first.uid,decision:'approve'}),{status:403});
    await assert.rejects(id.decide(db,foreign,{uid:first.uid,decision:'approve'}),{status:403});
    await id.decide(db,platform,{uid:first.uid,decision:'approve'});
    const manager=await id.membership(db,first);
    assert.equal(manager.admin,true);
    assert.equal(manager.org.name,'예시 사용기업');
    assert.equal(manager.org.role,'buyer');
    assert.equal((await id.membership(db,{...first,email:'changed@'+domain})),null);
    assert.equal((await id.status(db,coworker)).registered,true);
    await assert.rejects(id.decide(db,platform,{uid:coworker.uid,decision:'approve'}),{status:403});
    assert.ok((await id.queue(db,first,'company')).rows.some(r=>r.uid===coworker.uid));
    await id.decide(db,first,{uid:coworker.uid,decision:'approve'});
    const employee=await id.membership(db,coworker);
    assert.equal(employee.admin,false);
    assert.equal(employee.orgId,manager.orgId);
    await db.collection('memberships').doc(coworker.uid).update({status:'suspended'});
    assert.equal(await id.membership(db,coworker),null);
    assert.equal((await id.status(db,coworker)).state,'inactive');
    await assert.rejects(id.decide(db,first,{uid:coworker.uid,decision:'approve'}),{status:409});
    await assert.rejects(id.queue(db,coworker,'company'),{status:403});
    await id.apply(db,foreign,{consents,name:'타사',role:'operator'});
    await assert.rejects(id.decide(db,first,{uid:foreign.uid,decision:'approve'}),{status:403});
    await id.decide(db,platform,{uid:foreign.uid,decision:'reject'});
    status=await id.status(db,foreign);
    assert.equal(status.state,'rejected');
    await id.apply(db,foreign,{consents,name:'수정한 회사명',role:'operator'});
    assert.equal((await id.status(db,foreign)).state,'pending');
  } finally {
    await db.terminate();
    await deleteApp(app);
  }
});
