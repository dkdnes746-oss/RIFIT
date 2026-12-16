import assert from 'node:assert/strict';
import { createReadStream } from 'node:fs';
import { stat } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { hrNewsHandlers, hrNewsPublicRow, relationLaws } from './hr_news.mjs';
import { hrNewsCollectors, kstDay } from './hr_news_sources.mjs';

// API-shaped fixture transcribed from the public promulgation and its supplementary provision.
// This is kept out of the hosted files and is never treated as an authenticated API response.
export const lawFixtureRecord = {
  법령명한글: '근로기준법', 법령ID: '001872', 법령일련번호: '286771',
  공포번호: '21784', 공포일자: '20260609', 제개정구분명: '일부개정', 시행일자: '20270610',
  법령구분명: '법률',
  jo: [
    { 조문번호: '제54조', 조문시행일: '20261210', 조문개정일: '20260609' },
    { 조문번호: '제60조', 조문시행일: '20270610', 조문개정일: '20260609' },
  ],
};
export const lawFixtureDetail = {
  법령: {
    기본정보: { 법령ID: '001872', 공포번호: '21784', 공포일자: '20260609', 공포법령여부: 'Y' },
    조문: { 조문단위: [
      { 조문번호: '54', 조문시행일자: '20261210' },
      { 조문번호: '60', 조문시행일자: '20270610' },
    ] },
    부칙: { 부칙단위: [{
      부칙공포번호: '21784', 부칙공포일자: '20260609',
      부칙내용: ['제1조(시행일) 이 법은 공포 후 1년이 경과한 날부터 시행한다. 다만, 제54조의 개정규정은 공포 후 6개월이 경과한 날부터 시행한다.'],
    }] },
  },
};

export function fixtureLawFetch(url) {
  if (url.searchParams.get('target') === 'lsJoHstInf') {
    return Response.json({ LawSearch: { totalCnt: 1, law: lawFixtureRecord } });
  }
  assert.equal(url.searchParams.get('MST'), lawFixtureRecord.법령일련번호);
  return Response.json(lawFixtureDetail);
}

const reviewLinks = [
  {
    id: 'qa-yna-logistics-night-work', kind: 'article', topics: ['wage', 'safety', 'bpo'], postedOn: '2026-11-30',
    sourceName: '연합뉴스', title: '초심야 근무 권고안을 살피는 물류업계',
    url: 'https://www.yna.co.kr/view/AKR20261130108700030',
  },
  {
    id: 'qa-ansan-dispatch-correction', kind: 'policy', topics: ['dispatch', 'illegal-dispatch'], postedOn: '2026-10-07',
    sourceName: '고용노동부', title: '안산 산업단지 불법파견 감독 결과와 직접고용 시정지시',
    url: 'https://moel.go.kr/news/enews/report/enewsView.do?news_seq=20049',
    important: { verifiedReason: '고용노동부는 파견 인력을 사용한 제조업체 8곳에 근로자 136명을 직접 고용하라고 시정지시했습니다.' },
  },
  {
    id: 'qa-moel-outsourcing', kind: 'policy', topics: ['dispatch', 'bpo'], postedOn: '2026-09-08',
    sourceName: '고용노동부', title: '공공부문 도급 노동자 보호지침 시행 안내',
    url: 'https://moel.go.kr/news/enews/report/enewsView.do?news_seq=19901',
    important: { verifiedReason: '공공부문 도급·용역에 적용되는 지침입니다. 입찰·계약 단계의 노무비 공개와 계약 관리 기준을 확인할 수 있습니다.' },
  },
  {
    id: 'qa-moel-legislative', kind: 'proposal', topics: ['wage'], postedOn: '2026-08-20',
    sourceName: '고용노동부', title: '근로기준법 시행규칙 개정안 입법예고', status: '입법예고',
    url: 'https://moel.go.kr/info/lawinfo/lawmaking/view.do?bbs_seq=20260800620',
  },
  {
    id: 'qa-minimum-wage-2027', kind: 'policy', topics: ['wage', 'minimum-wage'], postedOn: '2026-08-05',
    sourceName: '최저임금위원회', title: '2027년 적용 최저임금 고시',
    url: 'https://www.minimumwage.go.kr/customer/notice/view.do?bultnId=4774',
    important: { verifiedReason: '2027년 1월 1일부터 적용되는 시간급은 10,700원입니다.' },
  },
  {
    id: 'qa-yna-annual-leave', kind: 'article', topics: ['wage'], postedOn: '2026-06-02',
    sourceName: '연합뉴스', title: '시간 단위 연차 사용 등 근로기준법 개정안 국무회의 통과',
    url: 'https://www.yna.co.kr/view/AKR20260602069700001',
  },
  {
    id: 'qa-moel-dispatch-criteria', kind: 'policy', topics: ['dispatch', 'illegal-dispatch'], postedOn: '2019-12-30',
    sourceName: '고용노동부', title: '도급·파견 여부를 판단하는 고용노동부 지침',
    url: 'https://www.moel.go.kr/news/enews/report/enewsView.do?news_seq=10630',
    important: { verifiedReason: '발주사와 수급사 중 누가 업무를 지시하고 인력 배치를 결정하는지 등 실제 운영 방식을 점검할 때 참고할 수 있습니다.' },
  },
];

async function publicResponse(handler, query) {
  const result = { code: 200 };
  await handler({ method: 'GET', query }, {
    set() { return this; },
    status(code) { result.code = code; return this; },
    json(body) { result.body = body; return this; },
  });
  return result;
}

async function servePreview() {
  const projectId = 'demo-rifit-law-qa';
  if (!/^127\.0\.0\.1:\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST ?? '')) {
    throw new Error('local-firestore-emulator-required');
  }
  const live = process.argv.includes('--live-api');
  const key = live ? process.env.RIFIT_LAW_OC?.trim() : 'fixture';
  if (!key) throw new Error('law-secret-missing');
  const marker = live ? 'QA · 실제 API 응답 · 검토 대기' : 'QA · 공식 원문 대조 테스트 자료 · 검토 대기';
  const port = Number(process.env.RIFIT_NEWS_QA_PORT || 58882);
  const cutoff = Date.parse('2026-12-15T12:00:00+09:00');
  const db = getFirestore(initializeApp({ projectId }));
  const collectors = hrNewsCollectors({
    key, disabled: new Set(['policy', 'notices']), ...(live ? {} : { fetcher: fixtureLawFetch }),
  });
  const rows = await collectors.law({ now: cutoff, range: { from: '2026-06-09', to: '2026-06-09' } });
  const api = hrNewsHandlers({
    db, platform: null, sourceCollectors: () => collectors, clock: () => cutoff,
    need: (ok, code) => { if (!ok) throw Object.assign(new Error(code), { code }); },
  });
  const added = await api.stageLawAmendments(rows);
  assert.equal(await api.stageLawAmendments(rows), 0);
  const stored = await db.collection('rifitHrNewsDrafts').where('state', '==', 'pending').get();
  const ids = new Set(rows.map(row => row.sourceId));
  const drafts = stored.docs.filter(draft => ids.has(draft.get('item').sourceId));
  assert.equal((await publicResponse(api.publicHttp, { tab: 'law' })).body.rows.length, 0);
  for (const draft of drafts) {
    assert.equal((await publicResponse(api.publicHttp, { id: draft.id })).code, 404);
  }
  const target = drafts.find(draft => draft.get('item').law.number === '21784');
  if (!live) {
    const statuses = instant => hrNewsPublicRow(target.get('item'), target.id, kstDay(Date.parse(instant)))
      .law.clauses.map(clause => [clause.label, clause.status]);
    assert.deepEqual(statuses('2026-12-14T15:00:00Z'), [['제54조', '시행 중'], ['제60조', '공포·시행 예정']]);
    assert.deepEqual(statuses('2027-06-09T14:59:59Z'), [['제54조', '시행 중'], ['제60조', '공포·시행 예정']]);
    assert.deepEqual(statuses('2027-06-09T15:00:00Z'), [['제54조', '시행 중'], ['제60조', '시행 중']]);
  }
  const publicRoot = fileURLToPath(new URL('../../../blue/public/', import.meta.url)).replace(/[\\/]$/, '');
  const types = { '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript',
    '.json': 'application/json', '.woff2': 'font/woff2', '.webp': 'image/webp', '.png': 'image/png', '.mp4': 'video/mp4' };
  createServer(async (request, response) => {
    try {
      const url = new URL(request.url, 'http://127.0.0.1');
      if (request.method !== 'GET') return response.writeHead(405).end();
      if (url.pathname === '/api/hr-news') {
        const query = Object.fromEntries(url.searchParams);
        const today = kstDay(cutoff);
        const laws = drafts.map(doc => hrNewsPublicRow(doc.get('item'), doc.id, today));
        const lawMode = query.tab === 'law';
        const found = query.id && [...laws, ...reviewLinks].find(row => row.id === query.id);
        const preview = (found ? found.kind === 'law' : lawMode) ? marker : 'QA · 원문 링크 검토용';
        const candidates = lawMode ? laws.filter(row => !query.law || relationLaws[query.law] === row.law.name) : reviewLinks;
        const foundRows = candidates.filter(row => (!query.topic || row.topics.includes(query.topic)) &&
          (!query.source || row.sourceName.includes(query.source)) &&
          (!query.days || Date.parse(row.postedOn) >= Date.parse(today) - (Number(query.days) - 1) * 86400000));
        const result = query.id ? found ? { item: found, preview } : null : {
          rows: foundRows.slice(0, query.latest ? 3 : 30), next: null, sources: [], preview,
        };
        return response.writeHead(result ? 200 : 404, {
          'Content-Type': 'application/json', 'Cache-Control': 'no-store',
        }).end(JSON.stringify(result ?? {}));
      }
      const pathname = decodeURIComponent(url.pathname);
      const file = resolve(publicRoot, '.' + (pathname.endsWith('/') ? pathname + 'index.html' : pathname));
      if (!file.startsWith(publicRoot + sep) || pathname.split('/').some(segment => segment.startsWith('.'))) {
        return response.writeHead(404).end();
      }
      const info = await stat(file);
      if (!info.isFile()) return response.writeHead(404).end();
      response.writeHead(200, {
        'Content-Type': types[extname(file)] ?? 'application/octet-stream', 'Content-Length': info.size, 'Cache-Control': 'no-store',
      });
      createReadStream(file).pipe(response);
    } catch {
      if (!response.headersSent) response.writeHead(404);
      response.end();
    }
  }).listen(port, '127.0.0.1');
  console.log(JSON.stringify({ mode: live ? 'authenticated-api' : 'fixture', collected: rows.length, added,
    pending: drafts.length, public: 0, testedClock: kstDay(cutoff), preview: `http://localhost:${port}/#news` }));
}

if (process.argv.includes('--serve')) {
  try { await servePreview(); } catch (error) {
    // Never print a transport exception or an upstream response that may contain OC.
    const reason = ['local-firestore-emulator-required', 'law-secret-missing'].includes(error?.message)
      ? error.message : 'law-qa-failed';
    console.error(reason);
    process.exitCode = 1;
  }
}
