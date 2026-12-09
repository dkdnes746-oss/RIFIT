'use strict';

const {createHash, randomUUID} = require('node:crypto');
const {PDFDocument} = require('pdf-lib');

const fields = new Set(['고객센터 운영', '채용대행', '급여·인사관리', '현장·물류 운영', 'IT·백오피스', '기타 서비스']);
const maxBytes = 4 * 1024 * 1024;
const hash = data => createHash('sha256').update(data).digest('hex');
const fail = (status, message) => { throw Object.assign(new Error(message), {status}); };

function text(value, max, label, required = true) {
  if (value == null && !required) return '';
  if (typeof value !== 'string' || value.length > max || (required && !value.trim())) fail(400, label + ' 값을 확인해 주세요.');
  return value.trim();
}
function id(value) {
  if (typeof value !== 'string' || !/^[\p{L}\p{N}_-]{1,128}$/u.test(value)) fail(400, '요청 식별자를 확인해 주세요.');
  return value;
}
function field(value) {
  if (!fields.has(value)) fail(400, '목록에서 업무 분야를 선택해 주세요.');
  return value;
}
function positive(value, label) {
  if (!Number.isSafeInteger(value) || value <= 0) fail(400, label + ' 값은 1 이상의 정수여야 합니다.');
  return value;
}
function indices(value, projects) {
  if (!Array.isArray(value) || value.length > projects.length ||
    new Set(value).size !== value.length || value.some(i => !Number.isInteger(i) || i < 0 || i >= projects.length)) {
    fail(400, '인정할 프로젝트 행을 중복 없이 선택해 주세요.');
  }
  return [...value].sort((a,b) => a-b);
}
function publicSummary({year, totalWon, projects, rowIndices, checkedAt}) {
  positive(totalWon, '전체 매출');
  const denominator = BigInt(totalWon);
  const totals = new Map();
  for (const index of indices(rowIndices, projects)) {
    const row = projects[index];
    const key = field(row.field);
    totals.set(key, (totals.get(key) || 0n) + BigInt(positive(row.won, '프로젝트 금액')));
  }
  const amounts = [...totals.entries()].sort((a,b) => a[1] === b[1] ? a[0].localeCompare(b[0]) : a[1] > b[1] ? -1 : 1);
  const unknown = denominator - amounts.reduce((sum,row) => sum + row[1], 0n);
  if (unknown < 0n) fail(400, '인정한 프로젝트 매출 합계가 전체 매출을 초과합니다.');
  const leader = amounts.length && amounts[0][1] > (amounts[1]?.[1] ?? 0n) + unknown ? amounts[0][0] : null;
  // Allocate tenth-percent rounding remainders so the displayed shares add to exactly 100.
  const parts = [...amounts, [null, unknown]].map(([name, won]) => ({
    name, tenths: Number(won * 1000n / denominator), remainder: won * 1000n % denominator,
  }));
  const remaining = 1000 - parts.reduce((sum,row) => sum + row.tenths, 0);
  [...parts].sort((a,b) => a.remainder === b.remainder ? 0 : a.remainder > b.remainder ? -1 : 1)
    .slice(0,remaining).forEach(p => { p.tenths += 1; });
  return {year, status:leader ? 'verified' : 'unresolved', leader, checkedAt,
    rows:parts.filter(p => p.name !== null).map(p => ({name:p.name, share:p.tenths / 10})),
    unclassifiedShare:parts.at(-1).tenths / 10};
}

const collection = db => db.collection('specialtyVerifications');
const revisionOf = (ref, number) => ref.collection('revisions').doc(String(number));
function reviewer(ctx, target) {
  if (!ctx.platformAdmin) fail(403, 'RIFIT 심사 담당자만 이용할 수 있습니다.');
  if (target && target === ctx.orgId) fail(403, '소속 기업의 자료는 다른 심사 담당자가 검토해야 합니다.');
}
function display(record, staff = false) {
  if (!record) return null;
  const {id, operatorId, orgName, year, revision, status, claimedField, corpCode, projects, fileName, note, decision} = record;
  return {id, operatorId, orgName, year, revision, status, claimedField, corpCode, projects, fileName, note:note || '',
    decision: decision ? {
      totalWon:decision.totalWon, source:decision.source, reference:decision.reference, rowIndices:decision.rowIndices,
      ...(staff ? {hiringNote:decision.hiringNote || ''} : {}), publicSummary:decision.publicSummary,
    } : null};
}
async function parseFile(file) {
  const name = text(file?.name, 180, 'PDF 이름');
  if (!/\.pdf$/i.test(name) || /[\x00-\x1f/\\]/.test(name)) fail(400, 'PDF 파일 이름을 확인해 주세요.');
  const b64 = file?.base64;
  if (typeof b64 !== 'string' || !b64.length || b64.length > 4 * Math.ceil(maxBytes/3) ||
      b64.length % 4 || !/^[A-Za-z0-9+/]+={0,2}$/.test(b64)) fail(400, '4MB 이하의 PDF 한 개를 선택해 주세요.');
  const bytes = Buffer.from(b64, 'base64');
  if (bytes.length > maxBytes || bytes.subarray(0,5).toString() !== '%PDF-') fail(400, 'PDF 형식과 크기를 확인해 주세요.');
  try {
    const doc = await PDFDocument.load(bytes, {updateMetadata:false});
    const pages = doc.getPageCount();
    if (pages < 1) throw Error();
    return {name,bytes,pages};
  } catch { fail(400, '암호가 없고 페이지를 열 수 있는 PDF를 제출해 주세요.'); }
}
function projectRows(value, pdf) {
  if (!Array.isArray(value) || !value.length || value.length > 60) fail(400, '프로젝트는 1~60건을 등록할 수 있습니다.');
  const page = value => {
    if (!Number.isInteger(value) || value < 1 || value > pdf.pages) fail(400, '계약·정산 근거 페이지가 PDF 범위를 벗어났습니다.');
    return value;
  };
  return value.map(row => ({name:text(row?.name,120,'프로젝트명'), field:field(row?.field),
    won:positive(row?.won,'프로젝트 매출'), contractPage:page(row?.contractPage), settlementPage:page(row?.settlementPage)}));
}
function allowNew(prior, year) {
  if (prior?.status === 'submitted') fail(409, '심사 중인 제출본이 있습니다.');
  if (prior?.year > year) fail(409, '최근에 제출한 연도 이후의 자료를 선택해 주세요.');
}
async function submit(ctx, input) {
  if (ctx.role !== 'operator' || !ctx.admin) fail(403, '승인된 운영기업 관리자만 증빙을 제출할 수 있습니다.');
  const requestId = id(input.requestId);
  const year = input.year;
  if (!Number.isInteger(year) || year < 2000 || year > new Date(Date.now()+9*3600000).getUTCFullYear()) fail(400, '사업연도를 확인해 주세요.');
  const claimedField = field(input.claimedField);
  const corpCode = text(input.corpCode, 8, 'DART 고유번호', false);
  if (corpCode && !/^\d{8}$/.test(corpCode)) fail(400, 'DART 고유번호는 숫자 8자리입니다.');
  const pdf = await parseFile(input.file);
  const projects = projectRows(input.projects, pdf);
  const digest = hash(pdf.bytes);
  const payloadHash = hash(JSON.stringify([year, claimedField, corpCode, projects, pdf.name, digest]));
  const ref = collection(ctx.db).doc(ctx.orgId);
  const request = ref.collection('requests').doc(requestId);
  const replay = async (record, read) => {
    if (record.payloadHash !== payloadHash) fail(409, '같은 요청 번호로 다른 증빙을 제출할 수 없습니다.');
    return display((await read(revisionOf(ref,record.revision))).data());
  };
  const [reqSnap, snap] = await Promise.all([request.get(), ref.get()]);
  if (reqSnap.exists) return replay(reqSnap.data(), r => r.get());
  allowNew(snap.data(), year);
  const path = 'specialty/' + ctx.orgId + '/' + randomUUID() + '.pdf';
  const object = ctx.bucket.file(path);
  await object.save(pdf.bytes, {resumable:false, validation:'crc32c', metadata:{contentType:'application/pdf', cacheControl:'private,no-store'}});
  try {
    const result = await ctx.db.runTransaction(async tx => {
      const [prior, claimed] = await Promise.all([tx.get(ref), tx.get(request)]);
      if (claimed.exists) return {duplicate:true, view:await replay(claimed.data(), r => tx.get(r))};
      const state = prior.data();
      allowNew(state, year);
      const revision = (state?.revision || 0) + 1;
      const record = {id:ctx.orgId,operatorId:ctx.orgId,orgName:ctx.org.name,year,revision,status:'submitted',
        claimedField,corpCode,projects,fileName:pdf.name,path,sha256:digest,submitter:ctx.uid,submittedAt:new Date().toISOString(),note:'',decision:null};
      tx.set(ref, {...record, publicSummary:state?.publicSummary ?? null});
      tx.create(revisionOf(ref,revision), record);
      tx.create(request,{revision,payloadHash});
      return {view:display(record)};
    });
    if (result.duplicate) await object.delete({ignoreNotFound:true}).catch(()=>{});
    return result.view;
  } catch (error) {
    // A transport failure can arrive after a successful commit. Only clean up a
    // private object after establishing it is not referenced by the request.
    let winningRequest, latest;
    try {
      winningRequest = (await request.get()).data();
      if (winningRequest) latest = (await revisionOf(ref,winningRequest.revision).get()).data();
      if (latest?.path !== path) await object.delete({ignoreNotFound:true});
    } catch { /* Keep evidence readable if the database is temporarily unreachable. */ }
    if (latest && winningRequest.payloadHash === payloadHash) return display(latest);
    if (error.code === 6 || error.code === 'already-exists') {
      fail(409,'다른 제출본이 저장되었습니다. 최신 상태를 확인해 주세요.');
    }
    throw error;
  }
}
async function queue(ctx,input) {
  reviewer(ctx);
  const cursor = input.cursor ?? input.after;
  let q = collection(ctx.db).where('status','==','submitted').orderBy('__name__');
  if (cursor) q = q.startAfter(id(cursor));
  const {docs} = await q.limit(26).get();
  return {items:docs.slice(0,25).map(doc => {
    const {id,operatorId,orgName,year,status,claimedField,revision} = doc.data();
    return {id,operatorId,orgName,year,status,claimedField,revision};
  }), nextCursor:docs.length > 25 ? docs[24].id : null};
}
function pending(record, revision) {
  if (!record) fail(404, '제출 자료를 찾을 수 없습니다.');
  if (record.revision !== revision || record.status !== 'submitted') fail(409, '이미 처리되었거나 최신 제출본이 변경되었습니다.');
}
function revenueData(record) {
  const r=record.dartRevenue;
  if (!r || r.revision !== record.revision || r.corpCode !== record.corpCode || r.year !== record.year) {
    fail(409, '현재 제출본의 DART 매출을 먼저 조회해 주세요.');
  }
  return {totalWon:r.totalWon,reference:r.reference,sourceLabel:r.sourceLabel};
}
async function dartRevenue(ctx,ref,revision,resolve) {
  const state = (await ref.get()).data();
  pending(state, revision);
  if (!state.corpCode) fail(400, 'DART 고유번호가 등록되지 않았습니다.');
  if (state.dartRevenue) return revenueData(state);
  const found = await resolve({corpCode:state.corpCode,year:state.year});
  positive(found?.totalWon,'공시 매출');
  const data = {totalWon:found.totalWon,reference:text(found.reference,600,'공시 근거'),sourceLabel:text(found.sourceLabel,300,'공시 자료')};
  await ctx.db.runTransaction(async tx => {
    const current = (await tx.get(ref)).data();
    pending(current,revision);
    const dartRevenue = {...data, revision, year:state.year, corpCode:state.corpCode};
    tx.update(ref,{dartRevenue});
    tx.update(revisionOf(ref,revision),{dartRevenue});
  });
  return data;
}
async function review(ctx,ref,input) {
  const revision = positive(input.revision,'제출 버전');
  if (!['approved','correction'].includes(input.status)) fail(400,'심사 결과를 선택해 주세요.');
  const note = text(input.note,1000,'검토 의견',input.status === 'correction');
  const hiringNote = text(input.hiringNote,600,'채용 대조 메모',false);
  return ctx.db.runTransaction(async tx => {
    const record = (await tx.get(ref)).data();
    if (!record) fail(404,'제출 자료를 찾을 수 없습니다.');
    const args = {revision,status:input.status,note,hiringNote};
    let decision = null;
    let summary = record.publicSummary ?? null;
    if (input.status === 'approved') {
      if (!['dart','documents'].includes(input.source)) fail(400,'연간 총매출의 확인 근거를 선택해 주세요.');
      const totalWon = positive(input.totalWon,'연간 총매출');
      const source = input.source;
      let reference = text(input.reference,600,'전체 매출 근거');
      if (source === 'dart') {
        const official = revenueData(record);
        if (official.totalWon !== totalWon || reference !== official.reference) fail(409,'조회된 DART 매출액과 근거를 사용해 주세요.');
        reference = official.reference;
      }
      const rowIndices = indices(input.rowIndices,record.projects);
      Object.assign(args,{totalWon,source,reference,rowIndices});
      summary = publicSummary({year:record.year,totalWon,projects:record.projects,rowIndices,checkedAt:new Date().toISOString()});
      decision = {totalWon,source,reference,rowIndices,hiringNote,publicSummary:summary};
    }
    const fingerprint = hash(JSON.stringify(args));
    if (record.revision === revision && record.decisionHash === fingerprint && record.status === input.status) return display(record,true);
    pending(record,revision);
    const listing = ctx.db.collection('operatorDirectory').doc(record.operatorId);
    const published = input.status === 'approved' ? await tx.get(listing) : null;
    const patch = {status:input.status,note,decision,decisionHash:fingerprint,reviewer:ctx.uid,reviewedAt:new Date().toISOString(),hiringNote};
    tx.update(ref,{...patch,publicSummary:summary});
    tx.update(revisionOf(ref,revision),patch);
    if (published?.exists) tx.update(listing,{specialtyVerification:summary});
    return display({...record,...patch},true);
  });
}
function createExecutor(resolve = input => require('./dart-finance').lookupAnnualRevenue(input)) {
  return async function execute(ctx,action,input={}) {
    if (action === 'specialty.submit') return submit(ctx,input);
    if (action === 'specialty.mine') {
      if (ctx.role !== 'operator') fail(403,'운영기업만 자사의 제출본을 열람할 수 있습니다.');
      return display((await collection(ctx.db).doc(ctx.orgId).get()).data());
    }
    if (action === 'specialty.queue') return queue(ctx,input);
    reviewer(ctx);
    const target = id(input.operatorId);
    if (action === 'specialty.review') reviewer(ctx,target);
    const ref = collection(ctx.db).doc(target);
    if (action === 'specialty.detail') {
      const data = (await ref.get()).data();
      if (!data) fail(404,'제출 자료를 찾을 수 없습니다.');
      return display(data,true);
    }
    if (action === 'specialty.review') return review(ctx,ref,input);
    const revision = positive(input.revision,'제출 버전');
    if (action === 'specialty.dartRevenue') return dartRevenue(ctx,ref,revision,resolve);
    if (action === 'specialty.download') {
      const record = (await revisionOf(ref,revision).get()).data();
      if (!record) fail(404,'해당 버전의 증빙을 찾을 수 없습니다.');
      const [bytes] = await ctx.bucket.file(record.path).download();
      if (hash(bytes) !== record.sha256) fail(409,'보관한 증빙 파일을 확인해 주세요.');
      return {name:record.fileName,base64:bytes.toString('base64')};
    }
    fail(404,'지원하지 않는 검증 작업입니다.');
  };
}
module.exports = {execute:createExecutor(),publicSummary,createExecutor};
