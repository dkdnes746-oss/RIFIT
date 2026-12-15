import assert from 'node:assert/strict';
import { test } from 'node:test';
import { canonicalNewsUrl, hrNewsCollectors, legalStatus, newsUrl, parseLawPage, parseMinistryRss } from './hr_news_sources.mjs';

test('official notices stay proposals and collect metadata only', () => {
  const xml = `<rss version="2.0" xmlns:dc="http://purl.org/dc/elements/1.1/"><channel><title>고용노동부 RSS</title>
  <item><title><![CDATA[근로기준법 일부개정법률안 입법예고]]></title>
  <link>https://www.moel.go.kr/info/lawinfo/lawmaking/view.do?bbs_seq=20261001</link>
  <dc:date>2026-12-11 20:56:03</dc:date><description>원문 문단</description></item>
  <item><title>안전보건 지침 행정예고</title><link>https://www.moel.go.kr/info/lawinfo/lawmaking/view.do?bbs_seq=20261002</link>
  <pubDate>Fri, 11 Dec 2026 23:30:00 GMT</pubDate></item></channel></rss>`;
  const [proposal, administrative] = parseMinistryRss(xml, 'notices');
  assert.equal(proposal.postedOn, '2026-12-11');
  assert.equal(administrative.postedOn, '2026-12-12');
  assert.equal(administrative.tab, 'policy');
  assert.equal(proposal.tab, 'law');
  assert.equal(legalStatus({ ...proposal, effectiveOn: '2026-01-01' }, '2026-12-15'), '입법예고');
  assert.equal(JSON.stringify(proposal).includes('원문 문단'), false);
  assert.ok(proposal.termsUrl.includes('copyrightList'));
  assert.throws(() => parseMinistryRss('<html>오류</html>', 'policy'), /rss-format/);
  assert.throws(() => parseMinistryRss('<!DOCTYPE rss><rss/>', 'policy'), /rss-format/);
});

test('law amendments preserve master version, promulgation and separate clause dates', async () => {
  const record = {
    법령명한글: '근로기준법', 법령일련번호: '1000', 법령ID: '001872',
    공포일자: '20261001', 공포번호: '12345', 시행일자: '20270101', 제개정구분명: '일부개정',
    법령상세링크: '/DRF/lawService.do?OC=server-key-for-test',
    jo: [{ 조문번호: '제5조', 조문시행일: '20270101', 변경사유: '일부개정' },
      { 조문번호: '제6조', 조문시행일: '20270401' }],
  };
  let requests = 0;
  const api = hrNewsCollectors({ key: 'server-key-for-test', disabled: new Set(['policy', 'notices']), fetcher: async (url) => {
    assert.equal(url.hostname, 'www.law.go.kr');
    assert.equal(url.searchParams.get('target'), 'lsJoHstInf');
    assert.equal(url.searchParams.get('OC'), 'server-key-for-test');
    requests += 1;
    return Response.json({ LawSearch: { totalCnt: 3, law: requests === 1 ? [record] : [
      record, { ...record, 법령일련번호: '1001', 공포번호: '12346', 시행일자: '20270401',
        jo: { 조문번호: '제7조', 조문시행일: '20270401' } },
    ] } });
  } });
  const rows = await api.law({ now: Date.parse('2026-12-15T07:00:00+09:00') });
  assert.equal(requests, 2);
  assert.equal(rows.length, 2);
  assert.equal(rows[0].law.clauses.length, 2);
  assert.equal(rows[0].law.promulgatedOn, '2026-10-01');
  assert.equal(rows[0].law.effectiveOn, '2027-01-01');
  assert.deepEqual(rows[0].law.clauses.map(item => item.effectiveOn), ['2027-01-01', '2027-04-01']);
  assert.equal(legalStatus({ ...rows[0], ...rows[0].law }, '2026-12-15'), '공포 · 조문별 확인 필요');
  assert.equal(legalStatus({ ...rows[1], ...rows[1].law }, '2026-12-15'), '공포·시행 예정');
  assert.equal(legalStatus({ ...rows[1], ...rows[1].law }, '2027-04-01'), '시행 중');
  assert.equal(JSON.stringify(rows).includes('server-key-for-test'), false);
  assert.throws(() => parseLawPage({ result: '인증 오류' }), /law-response/);
  assert.equal(canonicalNewsUrl(newsUrl('https://www.example.com/hr?utm_source=a&post=1#section')), 'https://example.com/hr?post=1');
});
