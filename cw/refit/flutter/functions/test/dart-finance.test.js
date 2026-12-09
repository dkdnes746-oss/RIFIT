'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {lookupAnnualRevenue} = require('../dart-finance');
const request = {corpCode:'00123456', year:2024};
const base = {
  corp_code:request.corpCode, bsns_year:'2024', reprt_code:'11011', sj_div:'IS',
  account_id:'ifrs-full_Revenue', account_nm:'수익(매출액)', account_detail:'-',
  rcept_no:'20250331001234', currency:'KRW', thstrm_amount:'120,500,042',
  frmtrm_amount:'1', thstrm_add_amount:'',
};

function withFixtureKey(t) {
  const old = process.env.OPENDART_API_KEY;
  process.env.OPENDART_API_KEY = 'fixture-only-key';
  t.after(() => {
    if (old === undefined) delete process.env.OPENDART_API_KEY;
    else process.env.OPENDART_API_KEY = old;
  });
}

function listing(...list) {
  return async () => Response.json({status:'000',list});
}

test('select the annual standalone total and return a filing URL without the key', async t => {
  withFixtureKey(t);
  const read = async (url, opts) => {
    assert.equal(url.origin+url.pathname,'https://opendart.fss.or.kr/api/fnlttSinglAcntAll.json');
    assert.deepEqual(Object.fromEntries(url.searchParams), {
      crtfc_key:'fixture-only-key',corp_code:'00123456',bsns_year:'2024',reprt_code:'11011',fs_div:'OFS',
    });
    assert.equal(opts.redirect,'error');
    return listing(base,{...base,sj_div:'CIS'}, {...base, sj_div:'BS', thstrm_amount:'10'},
      {...base, account_detail:'특정 사업부', thstrm_amount:'20'},
      {...base, account_id:'ifrs-full_CostOfSales', account_nm:'매출원가', thstrm_amount:'30'} )();
  };
  const report = await lookupAnnualRevenue(request, read);
  assert.equal(report.totalWon,120500042);
  assert.equal(report.reference,'https://dart.fss.or.kr/dsaf001/main.do?rcpNo=20250331001234');
  assert.match(report.sourceLabel,/2024년.*별도/);
  assert.doesNotMatch(JSON.stringify(report),/fixture-only-key/);
  const nonStandard = {...base,account_id:'-표준계정코드 미사용-',account_nm:'영업 수익',thstrm_amount:'0'};
  assert.equal((await lookupAnnualRevenue(request, listing(nonStandard))).totalWon,0);
});

test('ambiguous figures, alternate statements, units and missing totals fail closed', async t => {
  withFixtureKey(t);
  for (const change of [{thstrm_amount:'120,500,043'},{rcept_no:'20250401000004'},{currency:'USD'},
    {currency:undefined},{corp_code:'00999999'},{bsns_year:'2025'},{reprt_code:'11012'},{fs_div:'CFS'},
    {thstrm_add_amount:'5'},{thstrm_amount:''},{thstrm_amount:'-', rcept_no:'bad'},{thstrm_amount:'1,2'},
    {thstrm_amount:'987654321987654321'},{account_id:'ifrs-full_RevenueFromSaleOfGoods'}]) {
    await assert.rejects(lookupAnnualRevenue(request,listing(base,{...base,...change})),{status:422});
  }
  await assert.rejects(lookupAnnualRevenue(request,listing({...base,account_detail:'사업부'})),{status:404});
  await assert.rejects(lookupAnnualRevenue(request,listing({...base,account_id:'custom',account_nm:'제품 매출'})),{status:404});
});

test('validate input before network calls and never propagate upstream credentials', async t => {
  withFixtureKey(t);
  for (const bad of [{corpCode:'x&fs_div=CFS',year:2024},{corpCode:12345678,year:2024},
    {...request,year:2014},{...request,year:'2024.0'}]) {
    await assert.rejects(lookupAnnualRevenue(bad,()=>assert.fail('unexpected fetch')),{status:400});
  }
  for (const [code,status] of [['013',404],['014',404],['020',429],['010',503],['800',503]]) {
    await assert.rejects(lookupAnnualRevenue(request,async()=>Response.json({status:code,message:'fixture-only-key'})),
      e => e.status===status && !e.message.includes('fixture-only-key'));
  }
  await assert.rejects(lookupAnnualRevenue(request,async url=>{throw new Error(String(url));}),
    e => e.status===503 && !e.message.includes('fixture-only-key'));
  delete process.env.OPENDART_API_KEY;
  await assert.rejects(lookupAnnualRevenue(request,()=>assert.fail('unexpected fetch')),{status:503});
});
