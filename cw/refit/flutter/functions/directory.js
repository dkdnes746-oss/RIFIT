'use strict';

const {FieldPath, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {statusOf} = require('./bids');

const PAGE_SIZE = 24;
const FAVORITE_PAGE_SIZE = 80;
const VIEW_LIMIT = 3;
const PROFILE_CATEGORIES = ['물류센터', '제조공장', '시설관리', '인력파견', '공공 운영', '고객센터', '급여·인사관리', '채용대행', '교육·급식', 'IT', '기타'];
const PROFILE_REGIONS = ['전국', '서울', '경기', '인천', '부산', '대구', '광주', '대전', '울산', '세종', '강원', '충북', '충남', '전북', '전남', '경북', '경남', '제주'];

function fail(message, status = 400) {
  throw Object.assign(new Error(message), {status});
}

function text(value, limit, label, required = false) {
  if (value == null) value = '';
  if (typeof value !== 'string' || value.length > limit) fail(`${label}은(는) ${limit}자 이내로 입력해 주세요.`);
  const trimmed = value.trim();
  if (required && !trimmed) fail(`${label}을(를) 입력해 주세요.`);
  return trimmed;
}

function id(value) {
  if (typeof value !== 'string' || !value.length || value.length > 150 || value.includes('/') || value === '.' || value === '..') {
    fail('업체 또는 페이지 식별자가 올바르지 않습니다.');
  }
  return value;
}

function role(ctx, allowed) {
  if (ctx.role !== allowed) fail('이 기능을 사용할 권한이 없습니다.', 403);
}

function fields(category, region) {
  return ['all', `category:${category}`, `region:${region}`, `category:${category}|region:${region}`];
}

function filterBucket(category, region) {
  if (category && region) return `category:${category}|region:${region}`;
  if (category) return `category:${category}`;
  if (region) return `region:${region}`;
  return 'all';
}

function approvedChoice(value, allowed, label, required = false) {
  const choice = text(value, 24, label, required);
  if (choice && !allowed.includes(choice)) fail(`${label}을(를) 목록에서 선택해 주세요.`);
  return choice;
}

function monthKey(now = Date.now()) {
  return new Date(now + 9 * 60 * 60 * 1000).toISOString().slice(0, 7);
}

function deadlineMillis(value) {
  if (value && typeof value.toMillis === 'function') return value.toMillis();
  if (typeof value === 'string') return Date.parse(value);
  return Number.NaN;
}

function promotionActive(snap, now = Date.now()) {
  return (deadlineMillis(snap.get('promoUntil')) > now);
}

function profileReference(ctx, operatorId) {
  return ctx.db.collection('operatorDirectory').doc(operatorId);
}

function organizationReference(ctx) {
  return ctx.db.collection('organizations').doc(ctx.orgId);
}

function statsReference(ctx, operatorId, month) {
  return ctx.db.collection('directoryStats').doc(operatorId).collection('months').doc(month);
}

function quotaReference(ctx, month) {
  return organizationReference(ctx).collection('directoryQuota').doc(month);
}

function quotaData(snap, month) {
  const used = Math.min(VIEW_LIMIT, Math.max(0, Number(snap.get('used')) || 0));
  return {month, used, limit: VIEW_LIMIT, remaining: VIEW_LIMIT - used};
}

function publicProfile(snap, {ad = false, detailed = false} = {}) {
  const profile = snap.data();
  const data = {
    id: snap.id,
    name: profile.name,
    category: profile.category,
    region: profile.region,
    summary: profile.summary,
    specialties: profile.specialtyVerification?.rows || [],
    specialtyVerification: profile.specialtyVerification || null,
    isSponsored: ad,
    hasFinance: profile.hasFinance === true,
  };
  if (detailed) {
    data.headline = profile.headline || '';
    const cases = Array.isArray(profile.cases) ? profile.cases : [];
    const paid = Array.isArray(profile.caseExtras) ? profile.caseExtras : cases.slice(1);
    data.cases = promotionActive(snap) ? [...cases.slice(0, 1), ...paid] : cases.slice(0, 1);
  }
  if ((ad || detailed) && promotionActive(snap) && profile.campaign?.title) {
    data.campaign = {title: profile.campaign.title, body: profile.campaign.body || ''};
  }
  return data;
}

function approvedProfile(snap) {
  return snap.exists && snap.get('status') === 'published';
}

function cleanProfile(data, org) {
  const category = approvedChoice(data.category, PROFILE_CATEGORIES, '업종', true);
  const region = approvedChoice(data.region, PROFILE_REGIONS, '운영 지역', true);
  if (!Array.isArray(data.specialties) || data.specialties.length > 8) {
    fail('주력 분야는 최대 8개까지 입력할 수 있습니다.');
  }
  const specialties = data.specialties.map((entry) => {
    if (!entry || !Number.isInteger(entry.share) || entry.share < 1 || entry.share > 100) {
      fail('주력 분야 비중은 1~100 사이의 정수로 입력해 주세요.');
    }
    return {name: text(entry.name, 48, '주력 분야', true), share: entry.share};
  });
  if (specialties.length && specialties.reduce((total, entry) => total + entry.share, 0) !== 100) {
    fail('주력 분야 비중 합계는 100%여야 합니다.');
  }
  if (new Set(specialties.map((entry) => entry.name)).size !== specialties.length) {
    fail('같은 주력 분야는 한 번만 입력해 주세요.');
  }
  if (!Array.isArray(data.cases) || data.cases.length > 6) {
    fail('운영 사례는 최대 6개까지 입력할 수 있습니다.');
  }
  const cases = data.cases.map((entry) => {
    if (!entry) fail('운영 사례를 확인해 주세요.');
    return {
      title: text(entry.title, 80, '사례 제목', true),
      description: text(entry.description, 400, '사례 설명', true),
    };
  });
  return {
    name: text(org.name, 120, '회사명', true),
    category,
    region,
    headline: text(data.headline, 100, '한 줄 소개'),
    summary: text(data.summary, 600, '회사 소개', true),
    specialties,
    cases,
    filters: fields(category, region),
  };
}

function applicableRfp(snap, buyerId) {
  if (!snap.exists) return false;
  const rfp = snap.data();
  if (rfp.buyerId !== buyerId) return false;
  if (rfp.status === 'review') return true;
  if (rfp.status !== 'open' || !Number.isFinite(deadlineMillis(rfp.due))) return false;
  return ['open', 'review'].includes(statusOf(rfp));
}

async function hasRelevantRfp(ctx, tx, operatorId, rfpId) {
  const collection = ctx.db.collection('rfps');
  async function related(possible) {
    const eligible = possible.filter((rfp) => applicableRfp(rfp, ctx.orgId));
    if (eligible.some((rfp) => Array.isArray(rfp.get('invited')) && rfp.get('invited').includes(operatorId))) return true;
    if (!eligible.length) return false;
    const proposals = await tx.getAll(...eligible.map((rfp) => rfp.ref.collection('proposals').doc(operatorId)));
    return proposals.some((proposal) => proposal.exists && proposal.get('status') === 'submitted');
  }
  if (rfpId) return related([await tx.get(collection.doc(id(rfpId)))]);

  const query = collection.where('buyerId', '==', ctx.orgId).where('status', 'in', ['open', 'review'])
    .orderBy(FieldPath.documentId()).limit(PAGE_SIZE);
  let after = null;
  do {
    const page = await tx.get(after ? query.startAfter(after) : query);
    if (await related(page.docs)) return true;
    after = page.size === PAGE_SIZE ? page.docs.at(-1).id : null;
  } while (after);
  return false;
}

async function listing(ctx, input = {}) {
  const category = approvedChoice(input.category, PROFILE_CATEGORIES, '업종');
  const region = approvedChoice(input.region, PROFILE_REGIONS, '운영 지역');
  const after = input.after ? id(input.after) : '';
  const bucket = filterBucket(category, region);
  const collection = ctx.db.collection('operatorDirectory');
  let query = collection.where('filters', 'array-contains', bucket)
    .orderBy(FieldPath.documentId()).limit(PAGE_SIZE + 1);
  if (after) query = query.startAfter(after);
  const [results, ads] = await Promise.all([
    query.get(),
    after ? null : collection.where('filters', 'array-contains', bucket)
      .where('promoUntil', '>', Timestamp.now()).orderBy('promoUntil').limit(40).get(),
  ]);
  const rows = results.docs.slice(0, PAGE_SIZE);
  const now = Date.now();
  const eligible = (ads?.docs || []).filter((item) => approvedProfile(item) &&
    deadlineMillis(item.get('promoUntil')) > now && (item.get('filters') || []).includes(bucket));
  const day = Math.floor((now + 9 * 60 * 60 * 1000) / 86400000);
  const offset = eligible.length ? day % eligible.length : 0;
  const sponsored = [...eligible.slice(offset), ...eligible.slice(0, offset)].slice(0, 3);
  return {
    operators: rows.filter(approvedProfile).map((item) => publicProfile(item)),
    sponsors: sponsored.map((item) => publicProfile(item, {ad: true})),
    nextCursor: results.docs.length > PAGE_SIZE ? rows[rows.length - 1].id : null,
  };
}

async function favoritePage(ctx, input = {}) {
  role(ctx, 'buyer');
  let query = organizationReference(ctx).collection('favorites')
    .orderBy(FieldPath.documentId()).limit(FAVORITE_PAGE_SIZE + 1);
  if (input.after) query = query.startAfter(id(input.after));
  const results = await query.get();
  const rows = results.docs.slice(0, FAVORITE_PAGE_SIZE);
  return {
    favorites: rows.map((item) => ({id: item.id, name: item.get('name') || ''})),
    favoriteIds: rows.map((item) => item.id),
    favoriteNextCursor: results.docs.length > FAVORITE_PAGE_SIZE ? rows[rows.length - 1].id : null,
  };
}

async function snapshot(ctx) {
  const month = monthKey();
  if (ctx.role === 'operator') {
    const [profile, campaign, stats, finance, verification] = await Promise.all([
      organizationReference(ctx).collection('private').doc('directoryProfile').get(),
      organizationReference(ctx).collection('private').doc('directoryPromotion').get(),
      ctx.promoPro ? statsReference(ctx, ctx.orgId, month).get() : null,
      ctx.db.collection('directoryFinance').doc(ctx.orgId).get(),
      ctx.db.collection('specialtyVerifications').doc(ctx.orgId).get(),
    ]);
    const data = profile.data();
    return {
      directory: {
        promotion: data ? {
          category: data.category,
          region: data.region,
          headline: data.headline,
          summary: data.summary,
          specialties: verification.get('publicSummary')?.rows || [],
          specialtyVerification: verification.get('publicSummary') || null,
          cases: ctx.promoPro
            ? [...(data.cases || []).slice(0, 1), ...(data.caseExtras || (data.cases || []).slice(1))]
            : (data.cases || []).slice(0, 1),
          status: data.status,
        } : null,
        campaign: campaign.exists ? {title: campaign.get('title'), body: campaign.get('body')} : null,
        metrics: stats ? {
          month,
          views: stats.get('views') || 0,
          clicks: stats.get('clicks') || 0,
          favorites: stats.get('favorites') || 0,
          impressions: stats.get('impressions') || 0,
        } : null,
        hasFinance: finance.exists && finance.get('verified') === true,
        categories: PROFILE_CATEGORIES,
        regions: PROFILE_REGIONS,
      },
    };
  }
  role(ctx, 'buyer');
  const [search, quota, favorites] = await Promise.all([
    listing(ctx),
    quotaReference(ctx, month).get(),
    favoritePage(ctx),
  ]);
  return {
    directory: {
      ...search,
      quota: quotaData(quota, month),
      ...favorites,
      categories: PROFILE_CATEGORIES,
      regions: PROFILE_REGIONS,
    },
  };
}

async function detail(ctx, input) {
  role(ctx, 'buyer');
  const operatorId = id(input.operatorId);
  const now = Date.now();
  const day = new Date(now + 9 * 60 * 60 * 1000).toISOString().slice(0, 10);
  const month = day.slice(0, 7);
  const profile = profileReference(ctx, operatorId);
  const quota = quotaReference(ctx, month);
  const view = quota.collection('profileViews').doc(operatorId);
  const click = quota.collection('adClicks').doc(`${day}_${operatorId}`);
  const impression = quota.collection('adImpressions').doc(`${day}_${operatorId}`);
  const [existing, prior, saved] = await Promise.all([
    profile.get(), view.get(), organizationReference(ctx).collection('favorites').doc(operatorId).get(),
  ]);
  if (!approvedProfile(existing)) fail('공개된 운영업체를 찾을 수 없습니다.', 404);
  const ad = input.ad === true && promotionActive(existing, now);
  if (!prior.exists || ad) {
    await ctx.db.runTransaction(async (tx) => {
      const [seen, opened, exposed, latest] = await Promise.all([
        tx.get(view), ad ? tx.get(click) : null, ad ? tx.get(impression) : null, ad ? tx.get(profile) : null,
      ]);
      const increments = {};
      if (!seen.exists) {
        tx.set(view, {at: Timestamp.fromMillis(now)});
        increments.views = FieldValue.increment(1);
      }
      if (opened && !opened.exists && approvedProfile(latest) && promotionActive(latest, now)) {
        tx.set(click, {at: Timestamp.fromMillis(now)});
        increments.clicks = FieldValue.increment(1);
        if (!exposed.exists) {
          tx.set(impression, {at: Timestamp.fromMillis(now)});
          increments.impressions = FieldValue.increment(1);
        }
      }
      if (Object.keys(increments).length) {
        tx.set(statsReference(ctx, operatorId, month), increments, {merge: true});
      }
    });
  }
  return {profile: publicProfile(existing, {detailed: true}), saved: saved.exists};
}

async function favorite(ctx, input) {
  role(ctx, 'buyer');
  const operatorId = id(input.operatorId);
  if (typeof input.saved !== 'boolean') fail('저장 상태를 확인해 주세요.');
  const favorites = organizationReference(ctx).collection('favorites');
  const ref = favorites.doc(operatorId);
  const month = monthKey();
  const stats = statsReference(ctx, operatorId, month);
  const recorded = quotaReference(ctx, month).collection('favoriteEvents').doc(operatorId);
  await ctx.db.runTransaction(async (tx) => {
    const chosen = await tx.get(ref);
    if (input.saved === chosen.exists) return;
    if (!input.saved) {
      tx.delete(ref);
      return;
    }
    const [profile, counted] = await Promise.all([
      tx.get(profileReference(ctx, operatorId)), tx.get(recorded),
    ]);
    if (!approvedProfile(profile)) fail('공개된 운영업체를 찾을 수 없습니다.', 404);
    tx.set(ref, {operatorId, name: profile.get('name'), savedAt: Timestamp.now()});
    if (!counted.exists) {
      tx.set(recorded, {at: Timestamp.now()});
      tx.set(stats, {favorites: FieldValue.increment(1)}, {merge: true});
    }
  });
  return {saved: input.saved};
}

async function finance(ctx, input) {
  role(ctx, 'buyer');
  const operatorId = id(input.operatorId);
  const month = monthKey();
  const profile = profileReference(ctx, operatorId);
  const report = ctx.db.collection('directoryFinance').doc(operatorId);
  const quota = quotaReference(ctx, month);
  const seen = quota.collection('reports').doc(operatorId);

  return ctx.db.runTransaction(async (tx) => {
    const [operator, analysis, usage, opened] = await Promise.all([
      tx.get(profile), tx.get(report), tx.get(quota), tx.get(seen),
    ]);
    if (!approvedProfile(operator)) fail('공개된 운영업체를 찾을 수 없습니다.', 404);
    const record = analysis.data();
    if (!record || record.verified !== true) fail('아직 확인된 기업 분석 리포트가 없습니다.', 404);
    const counters = quotaData(usage, month);
    if (opened.get('counted') !== true) {
      const now = Date.now();
      const unlimited = await hasRelevantRfp(ctx, tx, operatorId, input.rfpId);
      if (!unlimited) {
        if (counters.remaining === 0) {
          fail('이번 달 기업 분석 리포트 3건을 모두 열람했습니다. 같은 리포트와 진행 중인 관련 입찰의 리포트는 다시 열 수 있습니다.', 429);
        }
        counters.used += 1;
        counters.remaining -= 1;
        tx.set(quota, {used: counters.used}, {merge: true});
        tx.set(seen, {at: Timestamp.fromMillis(now), counted: true});
      } else if (!opened.exists) {
        tx.set(seen, {at: Timestamp.fromMillis(now), counted: false});
      }
    }
    const reviewed = deadlineMillis(record.reviewedAt);
    return {
      year: record.year ?? null,
      source: record.source ?? '',
      grade: record.grade ?? '',
      summary: record.summary ?? '',
      reviewedAt: Number.isFinite(reviewed) ? new Date(reviewed).toISOString() : null,
      asOf: record.asOf ?? null,
      periods: financialPeriods(record.periods, record.year),
      indicators: (Array.isArray(record.indicators) ? record.indicators : []).slice(0, 12)
        .map(({label, value, unit}) => ({label, value, unit: unit ?? ''})),
      quota: counters,
    };
  });
}

function financialPeriods(periods, year) {
  if (!Number.isInteger(year)) return [];
  const records = Array.isArray(periods) ? periods : [];
  return [year - 2, year - 1, year].map((periodYear) => {
    const period = records.find((row) => row && row.year === periodYear);
    return {
      year: periodYear,
      revenueMillionKrw: Number.isFinite(period?.revenueMillionKrw) ? period.revenueMillionKrw : null,
      operatingProfitMillionKrw: Number.isFinite(period?.operatingProfitMillionKrw) ? period.operatingProfitMillionKrw : null,
      cashLiquidityRatio: Number.isFinite(period?.cashLiquidityRatio) ? period.cashLiquidityRatio : null,
    };
  });
}

function reportingDate(value) {
  const date = text(value, 10, '자료 기준일', true);
  const millis = Date.parse(`${date}T00:00:00+09:00`);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || !Number.isFinite(millis) ||
      new Date(millis + 9 * 60 * 60 * 1000).toISOString().slice(0, 10) !== date || millis > Date.now()) {
    fail('자료 기준일을 YYYY-MM-DD 형식의 실제 날짜로 입력해 주세요.');
  }
  return date;
}

function validationOfPeriods(periods, year) {
  if (!Array.isArray(periods) || periods.length > 3) fail('최근 3개년 자료만 입력해 주세요.');
  const seen = new Set();
  for (const row of periods) {
    if (!row || !Number.isInteger(row.year) || row.year < year - 2 || row.year > year || seen.has(row.year)) {
      fail('기준 연도와 이전 2개년의 지표를 연도별로 한 번씩 입력해 주세요.');
    }
    seen.add(row.year);
    for (const field of ['revenueMillionKrw', 'operatingProfitMillionKrw', 'cashLiquidityRatio']) {
      const value = row[field];
      if (value != null && (!Number.isFinite(value) || (field !== 'operatingProfitMillionKrw' && value < 0))) {
        fail('매출과 현금유동비율은 0 이상이며, 입력한 지표는 유효한 숫자여야 합니다.');
      }
    }
  }
  return financialPeriods(periods, year);
}

async function setFinance(ctx, input) {
  if (ctx.platformAdmin !== true) fail('플랫폼 검증 담당자만 리포트를 등록할 수 있습니다.', 403);
  const operatorId = id(input.operatorId);
  if (typeof input.verified !== 'boolean') fail('자료 검증 상태를 선택해 주세요.');
  const company = ctx.db.collection('organizations').doc(operatorId);
  const report = ctx.db.collection('directoryFinance').doc(operatorId);
  const profile = profileReference(ctx, operatorId);
  let record = {verified: false};
  if (input.verified) {
    if (!Number.isInteger(input.year) || input.year < 2000 || input.year > new Date().getUTCFullYear()) {
      fail('재무 자료의 기준 연도를 확인해 주세요.');
    }
    if (input.indicators != null && (!Array.isArray(input.indicators) || input.indicators.length > 12)) {
      fail('추가로 등록할 지표는 12개 이하여야 합니다.');
    }
    const indicators = (input.indicators || []).map((entry) => {
      if (!entry || (typeof entry.value === 'number' && !Number.isFinite(entry.value))) {
        fail('재무 지표의 값이 올바르지 않습니다.');
      }
      return {
        label: text(entry.label, 80, '재무 지표명', true),
        value: typeof entry.value === 'number' ? entry.value : text(entry.value, 100, '재무 지표 값', true),
        unit: text(entry.unit, 24, '단위'),
      };
    });
    record = {
      verified: true,
      year: input.year,
      asOf: reportingDate(input.asOf),
      periods: validationOfPeriods(input.periods || [], input.year),
      source: text(input.source, 160, '검증 자료 출처', true),
      grade: text(input.grade, 18, '검증 등급'),
      summary: text(input.summary, 600, '검증 요약'),
      indicators,
      reviewedAt: Timestamp.now(),
    };
  }
  await ctx.db.runTransaction(async (tx) => {
    const [org, listing] = await Promise.all([tx.get(company), tx.get(profile)]);
    if (!org.exists || org.get('role') !== 'operator' || org.get('status') !== 'approved') {
      fail('승인된 운영기업을 찾을 수 없습니다.', 404);
    }
    tx.set(report, record);
    if (listing.exists) tx.set(profile, {hasFinance: input.verified}, {merge: true});
  });
  return {verified: input.verified};
}

async function saveProfile(ctx, input) {
  role(ctx, 'operator');
  const profile = cleanProfile(input, ctx.org);
  const privateRef = organizationReference(ctx).collection('private').doc('directoryProfile');
  const ref = profileReference(ctx, ctx.orgId);
  const finance = ctx.db.collection('directoryFinance').doc(ctx.orgId);
  const promo = organizationReference(ctx).collection('private').doc('directoryPromotion');
  await ctx.db.runTransaction(async (tx) => {
    const verification = ctx.db.collection('specialtyVerifications').doc(ctx.orgId);
    const [org, verified, campaign, previous, specialty] = await Promise.all([
      tx.get(organizationReference(ctx)), tx.get(finance), tx.get(promo), tx.get(privateRef), tx.get(verification),
    ]);
    if (!org.exists || org.get('role') !== 'operator' || org.get('status') !== 'approved') {
      fail('승인된 운영기업만 프로필을 공개할 수 있습니다.', 403);
    }
    const paid = promotionActive(org);
    if (!paid && profile.cases.length > 1) fail('추가 운영 사례는 홍보 구독으로 등록할 수 있습니다.', 403);
    const savedCases = previous.get('cases');
    const savedExtras = previous.get('caseExtras');
    const publicData = {
      ...profile,
      cases: profile.cases.slice(0, 1),
      caseExtras: paid ? profile.cases.slice(1) :
        Array.isArray(savedExtras) ? savedExtras : Array.isArray(savedCases) ? savedCases.slice(1) : [],
      status: 'published',
      updatedAt: new Date().toISOString(),
      hasFinance: verified.exists && verified.get('verified') === true,
    };
    tx.set(privateRef, publicData);
    tx.set(ref, {...publicData, specialties: [], specialtyVerification: specialty.get('publicSummary') || null, promoUntil: org.get('promoUntil') || null, campaign: campaign.data() || null});
  });
  return {published: true};
}

async function savePromotion(ctx, input) {
  role(ctx, 'operator');
  const campaign = {
    title: text(input.title, 80, '광고 제목', true),
    body: text(input.body, 480, '광고 소개', true),
  };
  const org = organizationReference(ctx);
  const privateRef = org.collection('private').doc('directoryPromotion');
  const publicRef = profileReference(ctx, ctx.orgId);
  await ctx.db.runTransaction(async (tx) => {
    const [company, profile] = await Promise.all([tx.get(org), tx.get(publicRef)]);
    if (!company.exists || company.get('role') !== 'operator' || company.get('status') !== 'approved') {
      fail('승인된 운영기업만 광고를 설정할 수 있습니다.', 403);
    }
    if (!promotionActive(company)) fail('홍보 구독 이용 기간에만 광고 내용을 수정할 수 있습니다.', 403);
    tx.set(privateRef, campaign);
    if (approvedProfile(profile)) {
      tx.set(publicRef, {campaign, promoUntil: company.get('promoUntil')}, {merge: true});
    }
  });
  return {campaign};
}

async function unpublish(ctx) {
  role(ctx, 'operator');
  const privateRef = organizationReference(ctx).collection('private').doc('directoryProfile');
  await ctx.db.runTransaction(async (tx) => {
    const draft = await tx.get(privateRef);
    if (draft.exists) tx.set(privateRef, {status: 'private'}, {merge: true});
    tx.delete(profileReference(ctx, ctx.orgId));
  });
  return {published: false};
}

async function impressions(ctx, input) {
  role(ctx, 'buyer');
  if (!Array.isArray(input.operatorIds) || input.operatorIds.length > 3) fail('광고 업체를 확인해 주세요.');
  const operatorIds = [...new Set(input.operatorIds.map(id))];
  if (!operatorIds.length) return {counted: 0};
  const now = Date.now();
  const day = new Date(now + 9 * 60 * 60 * 1000).toISOString().slice(0, 10);
  const monthly = day.slice(0, 7);
  const sightings = quotaReference(ctx, monthly).collection('adImpressions');
  return ctx.db.runTransaction(async (tx) => {
    const profiles = operatorIds.map((operatorId) => profileReference(ctx, operatorId));
    const seenRefs = operatorIds.map((operatorId) => sightings.doc(`${day}_${operatorId}`));
    const [companies, seen] = await Promise.all([
      Promise.all(profiles.map((profile) => tx.get(profile))),
      Promise.all(seenRefs.map((ref) => tx.get(ref))),
    ]);
    let counted = 0;
    companies.forEach((profile, index) => {
      if (!approvedProfile(profile) || !(deadlineMillis(profile.get('promoUntil')) > now) || seen[index].exists) return;
      tx.set(seenRefs[index], {at: Timestamp.fromMillis(now)});
      tx.set(statsReference(ctx, operatorIds[index], monthly), {impressions: FieldValue.increment(1)}, {merge: true});
      counted += 1;
    });
    return {counted};
  });
}

async function execute(ctx, action, input = {}) {
  switch (action) {
    case 'directory.search':
      role(ctx, 'buyer');
      return listing(ctx, input);
    case 'directory.detail': return detail(ctx, input);
    case 'directory.favoritesList': return favoritePage(ctx, input);
    case 'directory.favorite': return favorite(ctx, input);
    case 'directory.finance': return finance(ctx, input);
    case 'directory.setFinance': return setFinance(ctx, input);
    case 'directory.saveProfile': return saveProfile(ctx, input);
    case 'directory.savePromotion': return savePromotion(ctx, input);
    case 'directory.unpublish': return unpublish(ctx);
    case 'directory.impressions': return impressions(ctx, input);
    default: fail('지원하는 업체 기능을 찾을 수 없습니다.', 404);
  }
}

module.exports = {snapshot, execute};
