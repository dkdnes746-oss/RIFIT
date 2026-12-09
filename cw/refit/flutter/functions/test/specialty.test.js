'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {PDFDocument} = require('pdf-lib');
const {createExecutor,publicSummary} = require('../specialty');

const first = '고객센터 운영', second = '채용대행';

function fixture() {
  const docs = new Map(), blobs = new Map();
  function doc(path) {
    return {id:path.split('/').pop(),path,collection:name=>collection(path+'/'+name),
      get:async()=>({exists:docs.has(path),data:()=>structuredClone(docs.get(path))})};
  }
  const collection = path => ({doc:key=>doc(path+'/'+key)});
  const db = {collection,runTransaction:async perform=>{
    const writes=[];
    const result=await perform({get:r=>{assert.equal(writes.length,0);return r.get();},
      set:(r,v)=>writes.push(()=>docs.set(r.path,structuredClone(v))),
      create:(r,v)=>writes.push(()=>{assert(!docs.has(r.path));docs.set(r.path,structuredClone(v));}),
      update:(r,v)=>writes.push(()=>{assert(docs.has(r.path));docs.set(r.path,{...docs.get(r.path),...structuredClone(v)});})});
    for(const write of writes) write();
    return result;
  }};
  const bucket={file:path=>({save:async bytes=>blobs.set(path,bytes),download:async()=>[blobs.get(path)],delete:async()=>blobs.delete(path)})};
  const party={db,bucket,uid:'member',role:'operator',orgId:'op',org:{name:'운영기업'},admin:true};
  const staff={...party,uid:'staff',role:'buyer',orgId:'platform',platformAdmin:true};
  docs.set('operatorDirectory/op',{name:'운영기업',promoUntil:null});
  return {docs,blobs,party,staff};
}

async function file() {
  const pdf=await PDFDocument.create(); pdf.addPage(); pdf.addPage();
  return {name:'계약·정산 자료.pdf',base64:Buffer.from(await pdf.save()).toString('base64')};
}
const rows=[
  {name:'공급 계약',field:first,won:58,contractPage:1,settlementPage:2},
  {name:'현장 계약',field:second,won:30,contractPage:1,settlementPage:2},
];
const args = async () => ({requestId:'test-request',year:2024,claimedField:first,corpCode:'00123456',projects:rows,file:await file()});
const decision={operatorId:'op',revision:1,status:'approved',totalWon:100,source:'documents',reference:'감사보고서 매출 검증',rowIndices:[0,1],note:'제출 자료 대조',hiringNote:'내부 대조 사항'};
const checked = '2026-01-01T00:00:00Z';
const summary=(projects,totalWon=100, selected=projects.map((_,i)=>i))=>publicSummary({year:2024,totalWon,projects,rowIndices:selected,checkedAt:checked});
const failed=(promise,n)=>assert.rejects(promise,e=>e.status===n);

test('exact arithmetic, unknown revenue, ties, dominance and public whitelist',()=>{
  const valid=summary(rows);
  assert.deepEqual(valid,{year:2024,status:'verified',leader:first,checkedAt:checked,rows:[{name:first,share:58},{name:second,share:30}],unclassifiedShare:12});
  assert.equal(summary([{field:first,won:50},{field:second,won:35}]).status,'unresolved');
  assert.equal(summary([{field:first,won:50},{field:second,won:50}]).leader,null);
  assert.deepEqual(summary([],100,[]).rows,[]);
  assert.equal(summary([],100,[]).unclassifiedShare,100);
  assert.throws(()=>summary(rows,87),e=>e.status===400);
  const max=Number.MAX_SAFE_INTEGER;
  assert.equal(summary([{field:first,won:max-1},{field:second,won:1}],max).leader,first);
  assert.throws(()=>summary([{field:first,won:max},{field:second,won:max}],max),e=>e.status===400);
  const thirds=summary([{field:first,won:1},{field:second,won:1}],3);
  assert.equal(Math.round((thirds.rows[0].share+thirds.rows[1].share+thirds.unclassifiedShare)*10),1000);
});

test('PDF submission validation, org roles, idempotency, private versioned documents',async()=>{
  const {party,staff,docs,blobs}=fixture(), exec=createExecutor();
  const input=await args();
  await failed(exec({...party,admin:false},'specialty.submit',input),403);
  await failed(exec({...party,role:'buyer'},'specialty.submit',input),403);
  await failed(exec(party,'specialty.submit',{...input,projects:[{...rows[0],settlementPage:3}]}),400);
  await failed(exec(party,'specialty.submit',{...input,file:{name:'invalid.pdf',base64:'YmFk'}}),400);
  assert.equal(await exec(party,'specialty.mine'),null);
  const record=await exec(party,'specialty.submit',input);
  assert.equal(record.status,'submitted');
  assert.equal(record.revision,1);
  assert.equal(record.path,undefined);
  assert.deepEqual(record,await exec(party,'specialty.submit',input));
  await failed(exec(party,'specialty.submit',{...input,year:2025}),409);
  await failed(exec(party,'specialty.submit',{...input,requestId:'another'}),409);
  assert.equal(blobs.size,1);
  assert.equal(docs.get('specialtyVerifications/op').publicSummary,null);
  await failed(exec(party,'specialty.download',{operatorId:'op',revision:1}),403);
  await failed(exec(party,'specialty.detail',{operatorId:'op'}),403);
  await failed(exec({...staff,orgId:'op'},'specialty.review',decision),403);
  assert.deepEqual(await exec(staff,'specialty.download',{operatorId:'op',revision:1}),input.file);
});

test('correction, retry, stale review and preservation of the last confirmed projection',async()=>{
  const {party,staff,docs}=fixture(),exec=createExecutor(),input=await args();
  await exec(party,'specialty.submit',input);
  const ready=await exec(staff,'specialty.review',decision);
  const published=structuredClone(docs.get('operatorDirectory/op').specialtyVerification);
  assert.equal(ready.decision.hiringNote,'내부 대조 사항');
  assert.equal((await exec(party,'specialty.mine')).decision.hiringNote,undefined);
  assert.deepEqual((await exec(staff,'specialty.review',decision)).decision,ready.decision);
  assert.equal(JSON.stringify(published).includes('won'),false);
  await exec(party,'specialty.submit',{...input,year:2025,requestId:'second'});
  await failed(exec(staff,'specialty.review',decision),409);
  await exec(staff,'specialty.review',{operatorId:'op',status:'correction',revision:2,note:'정산 자료의 연도를 확인해 주세요.'});
  assert.deepEqual(docs.get('operatorDirectory/op').specialtyVerification,published);
  assert.deepEqual(docs.get('specialtyVerifications/op').publicSummary,published);
  assert.equal((await exec(party,'specialty.submit',{...input,year:2025,requestId:'third'})).revision,3);
});

test('DART decision uses only a server-resolved amount and reference for the exact revision',async()=>{
  const {party,staff}=fixture(),input=await args();
  let calls=0;
  const official={totalWon:105,sourceLabel:'연간 사업보고서',reference:'https://dart.fss.or.kr/dsaf001/main.do?rcpNo=20250000000000'};
  const exec=createExecutor(async x=>{assert.deepEqual(x,{corpCode:'00123456',year:2024});calls++;return official;});
  await exec(party,'specialty.submit',input);
  const target={operatorId:'op',revision:1};
  await failed(exec(staff,'specialty.review',{...decision,source:'dart'}),409);
  await failed(exec(party,'specialty.dartRevenue',target),403);
  assert.deepEqual(await exec(staff,'specialty.dartRevenue',target),official);
  await exec(staff,'specialty.dartRevenue',target);
  assert.equal(calls,1);
  await failed(exec(staff,'specialty.review',{...decision,source:'dart',reference:official.reference}),409);
  const approved=await exec(staff,'specialty.review',{...decision,source:'dart',...official});
  assert.equal(approved.decision.totalWon,105);
  await exec(party,'specialty.submit',{...input,requestId:'next',year:2025});
  await failed(exec(staff,'specialty.review',{...decision,revision:2,source:'dart',...official}),409);
});

test('a committed submission survives a duplicate-key or lost commit acknowledgement on replay', async () => {
  const {party,staff,blobs}=fixture(), exec=createExecutor(), input=await args();
  const commit=party.db.runTransaction;
  party.db.runTransaction=async perform=>{
    await commit(perform);
    throw Object.assign(new Error('ambiguous commit'),{code:6});
  };
  const saved=await exec(party,'specialty.submit',input);
  assert.equal(saved.revision,1);
  assert.equal(blobs.size,1);
  assert.deepEqual(await exec(staff,'specialty.download',{operatorId:'op',revision:1}),input.file);
});
