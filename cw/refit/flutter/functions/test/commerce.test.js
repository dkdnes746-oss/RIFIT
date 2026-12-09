'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {snapshot, execute} = require('../commerce');

function fixture() {
  const rows = new Map();
  const collection = path => ({doc: id => ({
    id, path: path + '/' + id, collection: name => collection(path + '/' + id + '/' + name),
  })});
  const db = {
    collection, runTransaction: async perform => {
      const changes = new Map();
      const tx = {
        get: async ref => {
          assert.equal(changes.size, 0, 'all Firestore transaction reads must precede writes');
          return {exists: rows.has(ref.path), ref, data: () => rows.get(ref.path)};
        },
        set: (ref,value) => changes.set(ref.path,value),
        update: (ref,value) => {
          assert.ok(rows.has(ref.path), 'update requires an existing document');
          changes.set(ref.path,{...rows.get(ref.path),...value});
        },
        delete: ref => changes.set(ref.path,null),
      };
      const result = await perform(tx);
      for(const [path,value] of changes) {
        if (value) rows.set(path,value);
        else rows.delete(path);
      }
      return result;
    },
  };
  function company(id, role) {
    const org = {name:'회사 ' + id};
    rows.set('organizations/'+id,org);
    return {db, org, orgId:id, role, uid:'user-'+id, admin:true, platformAdmin:false};
  }
  const buyer=company('buyer','buyer');
  const operator=company('operator','operator');
  const staff={...company('rifit','operator'),platformAdmin:true};
  rows.set('operatorDirectory/operator', {name:'운영사'});
  return {rows,buyer,operator,staff};
}

const act=(ctx,name,data)=>execute(ctx,'commerce.'+name,data);
const fails=(promise,status)=>assert.rejects(promise,e=>e.status===status);
const request={sku:'promotion',requestId:'random-request-groupA',purpose:'고객센터 사례 상단 노출',desiredDate:'2099-12-31'};
const quote={totalKrw:120000,scope:'홍보관 노출',schedule:'입금 확인일부터',deliverables:'상단 노출 및 성과표',
  paymentInstructions:'계약서에 명시된 계좌로 입금',termDays:30};
const bank={totalKrw:120000,reference:'INVOICE-9834'};

async function orderOf(ctx, staff, sku='promotion',key=request.requestId) {
  const {id} = await act(ctx,'request',{...request,sku,requestId:key});
  await act(staff,'quote',{orderId:id,...quote});
  await act(ctx,'accept',{orderId:id});
  return {orderId:id};
}

test('only operators can buy promotion, and browsing has no commerce quota', async()=>{
  const {buyer,operator}=fixture();
  const {commerce:buy}=await snapshot(buyer);
  const {commerce:sell}=await snapshot(operator);
  assert.ok(!buy.services.some(row=>row.id==='promotion'));
  assert.deepEqual(buy.promoFeatures,[]);
  assert.ok(sell.services.some(row=>row.id==='promotion'));
  assert.equal(buy.freeFeatures[0],'홍보관 열람·찜·제안 요청');
  await fails(act(buyer,'request',request),403);
  await fails(act(operator,'request',{...request,sku:'onsite'}),403);
  await fails(act(buyer,'list',{management:true}),403);
});

test('subscription activates on confirmed invoice only, retries grant once, termination isolates the other plan', async()=>{
  const {rows,buyer,operator,staff}=fixture();
  const payload=await orderOf(operator,staff);
  const order=()=>rows.get('commerceOrders/'+payload.orderId);
  assert.equal(order().status,'accepted');
  assert.equal(rows.get('organizations/operator').promoUntil,undefined);
  await fails(act(operator,'settle',{...payload,...bank}),403);
  await fails(act(staff,'settle',{...payload,...bank,totalKrw:1}),409);
  await fails(act(buyer,'accept',payload),403);
  await act(staff,'settle',{...payload,...bank});
  assert.equal(order().status,'settled');
  const expiration=order().termEnd.getTime();
  assert.equal(expiration-order().termStart.getTime(),30*86400000);
  assert.equal(rows.get('operatorDirectory/operator').promoUntil.getTime(),expiration);
  assert.equal(rows.get('organizations/operator').workUntil,undefined);
  await act(staff,'settle',{...payload,...bank});
  assert.equal(order().termEnd.getTime(),expiration);
  await fails(act(operator,'request',{...request,requestId:'second-request-for-same-plan'}),409);
  await fails(act({...operator,admin:false},'end',payload),403);
  await act(operator,'end',payload);
  await act(operator,'end',payload);
  assert.equal(order().status,'ended');
  assert.ok(rows.get('operatorDirectory/operator').promoUntil.getTime()<=Date.now());
  assert.ok(rows.get('organizations/operator').promoUntil.getTime()<=Date.now());
  const next=await orderOf(operator,staff,'promotion','second-request-for-same-plan');
  await fails(act(staff,'settle',{...next,...bank,reference:bank.reference.toLowerCase()}),409);
  assert.equal(rows.get('commerceOrders/'+next.orderId).status,'accepted');
});

test('firm scoped case quote requires corporate acceptance, preserves price and deliverable, no subscription granted', async()=>{
  const {buyer,staff,rows}=fixture();
  const {id}=await act(buyer,'request',{...request,sku:'onsite'});
  const payload={orderId:id};
  await fails(act(buyer,'quote',{...payload,...quote}),403);
  await fails(act(staff,'quote',{...payload,...quote,totalKrw:0}),400);
  await act(staff,'quote',{...payload,...quote});
  await act(staff,'quote',{...payload,...quote});
  await fails(act(staff,'quote',{...payload,...quote,totalKrw:100}),409);
  await fails(act(staff,'settle',{...payload,...bank}),409);
  await fails(act({...buyer,admin:false},'accept',payload),403);
  await act(buyer,'accept',payload);
  await act(staff,'settle',{...payload,...bank});
  await act(staff,'complete',{...payload,delivery:'현장 확인 보고서를 회사 담당자에게 전달'});
  const order=rows.get('commerceOrders/'+id);
  assert.equal(order.status,'completed');
  assert.equal(order.quote.termDays,null);
  assert.equal(order.delivery,'현장 확인 보고서를 회사 담당자에게 전달');
  assert.equal(rows.get('organizations/buyer').workUntil,undefined);
});

test('retries share a request, cancellation requires payment reconciliation after purchase acceptance', async()=>{
  const {operator,staff,rows}=fixture();
  const a=await act(operator,'request',request);
  const b=await act(operator,'request',request);
  assert.deepEqual(a,b);
  await fails(act(operator,'request',{...request,purpose:'다른 제공 범위'}),409);
  await fails(act(operator,'request',{...request,requestId:'another-request-groupA'}),409);
  await act(operator,'cancel',{orderId:a.id});
  const renewed=await orderOf(operator,staff,'promotion','another-request-groupA');
  await act(operator,'cancel',renewed);
  await fails(act(operator,'void',{...renewed,resolution:'미입금 확인'}),403);
  assert.equal(rows.get('commerceOrders/'+renewed.orderId).status,'cancellationPending');
  await act(staff,'void',{...renewed,resolution:'입금 미수령 확인'});
  await fails(act(staff,'settle',{...renewed,...bank}),409);
  assert.equal(rows.get('commerceOrders/'+renewed.orderId).status,'cancelled');
});

test('expiration allows a fresh term without changing other subscriptions or publishing an unpublished profile', async()=>{
  const {operator,staff,rows} = fixture();
  rows.delete('operatorDirectory/operator');
  const company=rows.get('organizations/operator');
  company.workUntil=new Date('2099-12-31');
  company.promoUntil=new Date(0);
  const payload=await orderOf(operator,staff);
  await act(staff,'settle',{...payload,...bank});
  assert.equal(rows.has('operatorDirectory/operator'),false);
  assert.deepEqual(rows.get('organizations/operator').workUntil,company.workUntil);
  await fails(act(operator,'request',{...request,sku:'work',requestId:'plan-renew-other-term'}),409);
});

test('invalid KST dates, order ids, and service parameters are rejected', async()=>{
  const {operator}=fixture();
  for(const desiredDate of ['2099-02-30','02/11/2099','2000-01-01']) {
    await fails(act(operator,'request',{...request,desiredDate}),400);
  }
  await fails(act(operator,'request',{...request,requestId:'../../other'}),400);
  await fails(act(operator,'accept',{orderId:'org/another'}),400);
});
