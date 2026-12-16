import assert from 'node:assert/strict';
import { test } from 'node:test';
import { canonicalNewsUrl, hrNewsCollectors, kstDay, legalStatus, newsUrl, parseLawPage, parseMinistryRss } from './hr_news_sources.mjs';
import { hrNewsPublicRow } from './hr_news.mjs';
import { fixtureLawFetch, lawFixtureRecord, lawFixtureDetail } from './hr_news_law_preview.test.mjs';

test('official notices stay proposals and collect metadata only', () => {
  const xml = `<rss version="2.0" xmlns:dc="http://purl.org/dc/elements/1.1/"><channel><title>고용노동부 RSS</title>
  <item><title><![CDATA[근로기준법 일부개정법률안 입법예고]]></title>
  <link>https://www.moel.go.kr/info/lawinfo/lawmaking/view.do?bbs_seq=20261001</link>
  <dc:date>2026-12-11 20:56:03</dc:date><description>원문 문단</description></item>
  <item><title>불법 파견 감독 지침 행정예고</title><link>https://www.moel.go.kr/info/lawinfo/lawmaking/view.do?bbs_seq=20261002</link>
  <pubDate>Fri, 11 Dec 2026 23:30:00 GMT</pubDate></item>
  <item><title>최저 임금 안내</title><link>https://www.moel.go.kr/info/lawinfo/lawmaking/view.do?bbs_seq=20261003</link>
  <pubDate>Fri, 11 Dec 2026 23:30:00 GMT</pubDate></item></channel></rss>`;
  const [proposal, administrative, wageNotice] = parseMinistryRss(xml, 'notices');
  assert.equal(proposal.postedOn, '2026-12-11');
  assert.equal(administrative.postedOn, '2026-12-12');
  assert.equal(administrative.tab, 'policy');
  assert.equal(proposal.tab, 'law');
  assert.deepEqual(proposal.topics, ['wage']);
  assert.deepEqual(administrative.topics, ['dispatch', 'illegal-dispatch']);
  assert.deepEqual(wageNotice.topics, ['wage', 'minimum-wage']);
  assert.equal(legalStatus({ ...proposal, effectiveOn: '2026-01-01' }, '2026-12-15'), '입법예고');
  assert.equal(JSON.stringify(proposal).includes('원문 문단'), false);
  assert.ok(proposal.termsUrl.includes('copyrightList'));
  assert.throws(() => parseMinistryRss('<html>오류</html>', 'policy'), /rss-format/);
  assert.throws(() => parseMinistryRss('<!DOCTYPE rss><rss/>', 'policy'), /rss-format/);
});

test('confirmed amendments retain one identity, distinct effective dates, and safe source links', async () => {
  let searches = 0;
  let details = 0;
  const api = hrNewsCollectors({ key: 'server-key-for-test', disabled: new Set(['policy', 'notices']), fetcher: async url => {
    assert.equal(url.hostname, 'www.law.go.kr');
    assert.equal(url.searchParams.get('OC'), 'server-key-for-test');
    if (url.searchParams.get('target') === 'lsJoHstInf') {
      searches++;
      assert.equal(url.searchParams.get('fromRegDt'), '20260609');
      assert.equal(url.searchParams.get('toRegDt'), '20260609');
      return Response.json({ LawSearch: { totalCnt: 4, law: searches === 1 ? [
        lawFixtureRecord, { ...lawFixtureRecord, 법령명한글: '근로기준법 시행령' },
      ] : [
        lawFixtureRecord, { ...lawFixtureRecord, 공포일자: '20270101' },
      ] } });
    }
    details++;
    return fixtureLawFetch(url);
  } });
  const rows = await api.law({
    now: Date.parse('2026-12-15T07:00:00+09:00'), range: { from: '2026-06-09', to: '2026-06-09' },
  });
  assert.equal(searches, 2);
  assert.equal(details, 1);
  assert.equal(rows.length, 1);
  const row = rows[0];
  assert.equal(row.sourceId, '1872:21784:2026-06-09');
  assert.equal(row.postedOn, '2026-06-09');
  assert.equal(row.law.clauseReview, false);
  assert.deepEqual(row.law.clauses.map(item => item.effectiveOn), ['2026-12-10', '2027-06-10']);
  assert.ok(decodeURIComponent(row.law.clauses[0].url).includes('(20261210,21784,20260609)/제54조'));
  assert.ok(decodeURIComponent(row.law.clauses[1].url).includes('(20270610,21784,20260609)/제60조'));
  const before = hrNewsPublicRow(row, 'same', kstDay(Date.parse('2027-06-09T14:59:59Z')));
  const after = hrNewsPublicRow(row, 'same', kstDay(Date.parse('2027-06-09T15:00:00Z')));
  assert.deepEqual(before.law.clauses.map(item => item.status), ['시행 중', '공포·시행 예정']);
  assert.deepEqual(after.law.clauses.map(item => item.status), ['시행 중', '시행 중']);
  assert.equal(before.postedOn, after.postedOn);
  assert.equal(before.id, after.id);
  assert.equal(JSON.stringify(rows).includes('server-key-for-test'), false);
  assert.throws(() => parseLawPage({ result: '인증 오류' }), /law-response/);
  assert.equal(canonicalNewsUrl(newsUrl('https://www.example.com/hr?utm_source=a&post=1#section')), 'https://example.com/hr?post=1');
});

test('conditions, identity mismatches, and missing credentials fail closed', async () => {
  const call = fetcher => hrNewsCollectors({ key: 'fixture', disabled: new Set(['policy', 'notices']), fetcher })
    .law({ now: Date.parse('2026-12-15T07:00:00+09:00') });
  const [row] = await call(url => {
    if (url.searchParams.get('target') !== 'law') return fixtureLawFetch(url);
    const detail = structuredClone(lawFixtureDetail);
    detail.법령.부칙.부칙단위[0].부칙내용[0] += ' 다만, 제60조의 개정규정은 대통령령으로 정하는 날부터 시행한다.';
    return Response.json(detail);
  });
  assert.equal(row.law.clauses[0].effectiveOn, '2026-12-10');
  assert.equal(row.law.clauses[1].effectiveOn, null);
  assert.equal(hrNewsPublicRow(row, 'review', '2026-12-15').law.clauses[1].status, '조문별 확인 필요');
  await assert.rejects(call(url => {
    if (url.searchParams.get('target') !== 'law') return fixtureLawFetch(url);
    const detail = structuredClone(lawFixtureDetail);
    detail.법령.기본정보.공포번호 = '21785';
    return Response.json(detail);
  }), /law-detail-mismatch/);
  assert.equal(hrNewsCollectors({ disabled: new Set(['policy', 'notices']) }).law, undefined);
});
