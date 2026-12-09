'use strict';

const { createHash } = require('node:crypto');
const { isDeepStrictEqual } = require('node:util');

const DAY = 86400000;
const catalog = [
  { id: 'work', role: 'both', type: 'subscription', title: '업무 구독' },
  { id: 'promotion', role: 'operator', type: 'subscription', title: '홍보 구독' },
  { id: 'adoption', role: 'buyer', type: 'case', title: 'BPO 도입 컨설팅' },
  { id: 'agency', role: 'buyer', type: 'case', title: '입찰 운영 대행' },
  { id: 'presentation', role: 'buyer', type: 'case', title: '발표 심사 지원' },
  { id: 'onsite', role: 'buyer', type: 'case', title: '현장 평가 지원' },
  { id: 'feedback', role: 'operator', type: 'case', title: '제안서 피드백' },
  { id: 'rehearsal', role: 'operator', type: 'case', title: '발표 리허설' },
  { id: 'preparation', role: 'operator', type: 'case', title: '현장심사 준비' },
];
const workFeatures = {
  buyer: ['AI 제안서 요약·근거 페이지', '평가기준별 AI 예비 점수', '심사 보고서 내보내기'],
  operator: ['민간 공개입찰 알림', '초청입찰 매칭', '공개 평가기준 입찰 준비 분석'],
};
const freeFeatures = {
  buyer: ['홍보관 열람·찜·제안 요청', '제안 접수·비교', '기업 분석 리포트 월 3곳', '유효 발주 중 해당 입찰의 기업 리포트·AI 매칭'],
  operator: ['기본 회사 프로필·대표 사례', '공공입찰 검색·알림', '회사 공용 입찰 폴더·제안서 제출'],
};
const promoFeatures = ['홍보관 상단 광고', '추가 홍보 콘텐츠', '노출·클릭·찜 성과'];

function fail(status, message) {
  throw Object.assign(new Error(message), { status });
}

function text(value, label, max = 700) {
  if (typeof value !== 'string' || !value.trim() || value.trim().length > max) {
    fail(400, label + ' 항목을 확인해 주세요.');
  }
  return value.trim();
}

function money(value) {
  if (!Number.isSafeInteger(value) || value <= 0 || value > 100_000_000_000) {
    fail(400, '부가세를 포함한 결제 총액을 원 단위로 입력해 주세요.');
  }
  return value;
}

function date(value) {
  if (!value) return null;
  const parsed = value.toDate ? value.toDate() : new Date(value);
  return Number.isFinite(parsed.getTime()) ? parsed : null;
}

function allowed(service, role) {
  return service && (service.role === 'both' || service.role === role);
}

function terms(sku) {
  return sku === 'promotion' ? ['promoUntil', 'promoOrder'] : ['workUntil', 'workOrder'];
}

function digest(...values) {
  return createHash('sha256').update(JSON.stringify(values)).digest('hex');
}

async function snapshot(ctx) {
  const iso = (v) => date(v)?.toISOString() ?? null;
  return { commerce: {
    services: catalog.filter(s => allowed(s, ctx.role)),
    freeFeatures: freeFeatures[ctx.role], workFeatures: workFeatures[ctx.role],
    promoFeatures: ctx.role === 'operator' ? promoFeatures : [],
    canManage: ctx.platformAdmin === true, canPurchase: ctx.admin === true,
    terms: {work: iso(ctx.org.workUntil), promotion: iso(ctx.org.promoUntil)},
  }};
}

function display(doc) {
  const item = doc.data();
  const dates = {};
  for (const key of ['createdAt','quotedAt','acceptedAt','settledAt','termStart','termEnd','endedAt','completedAt','cancelledAt']) {
    if (item[key]) dates[key] = date(item[key])?.toISOString();
  }
  return {
    id: doc.id, orgName: item.orgName, sku: item.sku, title: item.title,
    type: item.type, status: item.status, purpose: item.purpose,
    desiredDate: item.desiredDate, quote: item.quote ?? null,
    delivery: item.delivery ?? null, resolution: item.resolution ?? null, ...dates,
  };
}

async function list(ctx, input) {
  const all = input.management === true;
  if (all && !ctx.platformAdmin) fail(403, 'RIFIT 운영자만 전체 신청 내역을 볼 수 있습니다.');
  const collection = ctx.db.collection('commerceOrders');
  const base = all ? collection : collection.where('orgId', '==', ctx.orgId);
  let query = base.orderBy('createdAt', 'desc');
  if (input.after) {
    const cursor = await collection.doc(orderKey(input.after)).get();
    if (!cursor.exists || (!all && cursor.data().orgId !== ctx.orgId)) fail(400, '목록을 새로고침해 주세요.');
    query = query.startAfter(cursor);
  }
  const {docs} = await query.limit(21).get();
  return {orders: docs.slice(0, 20).map(display), next: docs.length > 20 ? docs[19].id : null};
}

function orderKey(value) {
  if (typeof value !== 'string' || !/^[a-f0-9]{64}$/.test(value)) fail(400, '신청 번호를 확인해 주세요.');
  return value;
}

function requestDate(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    fail(400, '희망 일정을 선택해 주세요.');
  }
  const parsed = date(value + 'T00:00:00Z');
  if (!parsed || parsed.toISOString().slice(0, 10) !== value ||
      value < new Date(Date.now() + 9 * 3600000).toISOString().slice(0,10)) {
    fail(400, '희망 일정은 한국 시간 기준 오늘 이후로 선택해 주세요.');
  }
  return value;
}

async function request(ctx, input) {
  const service = catalog.find(s => s.id === input.sku);
  if (!allowed(service, ctx.role)) fail(403, '이 기업 유형에서 신청할 수 없는 상품입니다.');
  const key = text(input.requestId, '신청 번호', 100);
  if (!/^[A-Za-z0-9_-]{16,100}$/.test(key)) fail(400, '신청 번호를 다시 생성해 주세요.');
  const purpose = text(input.purpose, '희망 업무 범위');
  const desiredDate = input.desiredDate;
  const org = ctx.db.collection('organizations').doc(ctx.orgId);
  const orders = ctx.db.collection('commerceOrders');
  const ref = orders.doc(digest(ctx.orgId, key));
  const term = service.type === 'subscription';
  const slot = org.collection('commerceRequests').doc(service.id);
  return ctx.db.runTransaction(async tx => {
    const existing = await tx.get(ref);
    if (existing.exists) {
      const old = existing.data();
      if (old.sku !== service.id || old.purpose !== purpose || old.desiredDate !== desiredDate) fail(409, '이미 다른 신청에 사용된 번호입니다.');
      return {id: ref.id};
    }
    requestDate(desiredDate);
    if (term) {
      const [company, open] = await Promise.all([tx.get(org), tx.get(slot)]);
      if (!company.exists) fail(404, '기업 정보를 찾을 수 없습니다.');
      if (date(company.data()[terms(service.id)[0]])?.getTime() > Date.now()) fail(409, '이미 이용 중입니다. 만료일을 확인해 주세요.');
      if (open.exists) fail(409, '처리 중인 구독 신청이 있습니다. 신청 내역을 확인해 주세요.');
      tx.set(slot, {orderId: ref.id});
    }
    tx.set(ref, {
      orgId: ctx.orgId, orgName: ctx.org.name, sku: service.id, title: service.title,
      type: service.type, purpose, desiredDate, status: 'requested',
      requestedBy: ctx.uid, createdAt: new Date(),
    });
    return {id: ref.id};
  });
}

function quoteFor(order, input) {
  const termDays = input.termDays;
  if (order.type === 'subscription' && (!Number.isInteger(termDays) || termDays < 1 || termDays > 366)) {
    fail(400, '구독 기간은 1일부터 366일 사이로 입력해 주세요.');
  }
  return {
    totalKrw: money(input.totalKrw), scope: text(input.scope, '제공 범위'),
    schedule: text(input.schedule, '제공 일정', 200), deliverables: text(input.deliverables, '결과물'),
    paymentInstructions: text(input.paymentInstructions, '정산 안내', 500),
    termDays: order.type === 'subscription' ? termDays : null,
  };
}

async function change(ctx, action, input) {
  if (['quote','settle','complete','void'].includes(action) && !ctx.platformAdmin) {
    fail(403, 'RIFIT 운영자 권한이 필요합니다.');
  }
  const ref = ctx.db.collection('commerceOrders').doc(orderKey(input.orderId));
  return ctx.db.runTransaction(async tx => {
    const snapshot = await tx.get(ref);
    if (!snapshot.exists) fail(404, '신청 내역을 찾을 수 없습니다.');
    const order = snapshot.data();
    const companyAction = ['accept','cancel','end'].includes(action);
    if (companyAction && (order.orgId !== ctx.orgId || !ctx.admin)) fail(403, '해당 기업의 관리자만 처리할 수 있습니다.');
    const now = new Date();
    const org = ctx.db.collection('organizations').doc(order.orgId);
    const slot = org.collection('commerceRequests').doc(order.sku);
    const term = order.type === 'subscription';
    const is = (...states) => states.includes(order.status);
    const invalid = () => fail(409, '신청 상태가 바뀌었습니다. 내역을 새로고침해 주세요.');
    const [untilKey, activeOrderKey] = terms(order.sku);
    let patch;
    switch (action) {
      case 'quote': {
        const quote = quoteFor(order, input);
        if (is('quoted') && isDeepStrictEqual(order.quote, quote)) return {id: ref.id};
        if (!is('requested')) invalid();
        patch = {status:'quoted', quote, quotedBy:ctx.uid, quotedAt:now};
        break;
      }
      case 'accept':
        if (is('accepted','settled','completed')) return {id: ref.id};
        if (!is('quoted')) invalid();
        patch = {status:'accepted', acceptedBy:ctx.uid, acceptedAt:now};
        break;
      case 'cancel':
        if (is('cancelled', 'cancellationPending')) return {id: ref.id};
        if (is('accepted')) {
          patch = {status:'cancellationPending', cancellationRequestedBy:ctx.uid, cancellationRequestedAt:now};
          break;
        }
        if (!is('requested','quoted')) invalid();
        patch = {status:'cancelled', cancelledBy:ctx.uid, cancelledAt:now};
        if (term) tx.delete(slot);
        break;
      case 'void':
        if (is('cancelled')) return {id:ref.id};
        if (!is('cancellationPending')) invalid();
        patch = {status:'cancelled', cancelledAt:now, cancelledBy:ctx.uid,
          resolution:text(input.resolution, '입금·환불 대조 기록')};
        if (term) tx.delete(slot);
        break;
      case 'settle': {
        const reference = text(input.reference, '정산 확인 번호', 100);
        const amount = money(input.totalKrw);
        const receiptId = digest(reference.normalize('NFKC').toUpperCase());
        if (is('settled','completed','ended') && order.receiptId === receiptId && order.quote.totalKrw === amount) return {id:ref.id};
        if (!is('accepted','cancellationPending')) invalid();
        if (amount !== order.quote.totalKrw) fail(409, '입금 확인 금액과 확정 견적 금액이 다릅니다.');
        const receipt = ctx.db.collection('commerceReceipts').doc(receiptId);
        if ((await tx.get(receipt)).exists) fail(409, '이미 다른 정산에 쓰인 확인 번호입니다.');
        patch = {status:'settled', settledAt:now, settledBy:ctx.uid, receiptId};
        if (term) {
          const company = await tx.get(org);
          if (!company.exists) fail(404, '기업 정보를 찾을 수 없습니다.');
          if (date(company.data()[untilKey])?.getTime() > now.getTime()) fail(409, '이 상품의 구독 기간이 겹칩니다.');
          const periodEnd = new Date(now.getTime() + order.quote.termDays * DAY);
          const profile = order.sku === 'promotion' ? await tx.get(ctx.db.collection('operatorDirectory').doc(order.orgId)) : null;
          if (profile?.exists) tx.update(profile.ref, {promoUntil:periodEnd});
          tx.update(org, {[untilKey]:periodEnd, [activeOrderKey]:ref.id});
          tx.delete(slot);
          Object.assign(patch,{termStart:now,termEnd:periodEnd});
        }
        tx.set(receipt, {orderId:ref.id, recordedBy:ctx.uid, totalKrw:amount, recordedAt:now});
        break;
      }
      case 'end': {
        if (is('ended')) return {id:ref.id};
        if (!is('settled') || !term || date(order.termEnd) <= now) invalid();
        const company = await tx.get(org);
        if (!company.exists || company.data()[activeOrderKey] !== ref.id) invalid();
        const profile = order.sku === 'promotion' ? await tx.get(ctx.db.collection('operatorDirectory').doc(order.orgId)) : null;
        if (profile?.exists) tx.update(profile.ref, {promoUntil:now});
        tx.update(org, {[untilKey]:now, [activeOrderKey]:null});
        patch = {status:'ended', endedBy:ctx.uid, endedAt:now};
        break;
      }
      case 'complete':
        if (is('completed')) return {id:ref.id};
        if (!is('settled') || term) invalid();
        patch = {status:'completed', delivery:text(input.delivery, '제공 결과'), completedAt:now, completedBy:ctx.uid};
        break;
      default: fail(404, '처리할 수 없는 구독 요청입니다.');
    }
    tx.update(ref, patch);
    return {id:ref.id};
  });
}

async function execute(ctx, action, input = {}) {
  if (action === 'commerce.list') return list(ctx, input);
  if (action === 'commerce.request') return request(ctx, input);
  return change(ctx, action.replace(/^commerce\./,''), input);
}

module.exports = { snapshot, execute };
