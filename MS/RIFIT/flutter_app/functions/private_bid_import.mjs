import { createHash } from 'node:crypto';
import {
  isListedResearchReview, researchReviewVisibility, firstParticipationBoundary, researchedBidSource, researchBidStatus, researchKstDate, researchSourceUrl,
} from './private_bid_participation.mjs';

const period = { from: '2025-12-16', to: '2026-12-16' };
const privateTypes = new Set([
  '민간기업', '협동조합', '협동조합 계열', '협동조합 계열 금융', '사립병원', '사립대학', '협회·비영리',
]);
const fields = {
  '물류 운영': ['물류 운영'], '물류 운영·안전': ['물류 운영'], '제조 운영': ['제조 운영'],
  '유통 운영': ['유통 운영'], '제조·유통 운영': ['제조 운영', '유통 운영'], '물류·유통 운영': ['물류 운영', '유통 운영'],
  '컨택센터': ['컨택센터'], '컨택센터·근로자파견': ['컨택센터'], '시설관리': ['시설관리'],
  '시설관리·미화': ['시설관리'], '시설관리·미화·경비': ['시설관리'], '시설관리·경비': ['시설관리'],
  '의료 지원': ['의료 지원'], '의료 지원·근로자파견': ['의료 지원'],
};
const outOfScopeFields = new Set(['물류·배송', '유통·배송', '운영 지원·운송']);
const bidHeaders = ['조사구분', '발주처유형', '발주처', '리핏 분류', '공고명(요약)', '확인된 게시일',
  '사전 신청·조건(KST)', '서류·투찰 마감(KST)', '출처 유형', '출처 URL', '검토 메모'];
const sourceHeaders = ['발주처', '출처', '확인 범위', 'URL'];
const textKey = value => String(value ?? '').normalize('NFKC').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
const hash = value => createHash('sha256').update(JSON.stringify(value)).digest('hex');

export function readResearchCsv(input, requiredHeaders) {
  const text = new TextDecoder('utf-8', { fatal: true }).decode(input);
  const token = /(?:"((?:""|[^"])*)"|([^,"\r\n]*))(,|\r\n|\n|\r|$)/y;
  const rows = [];
  let row = [];
  while (token.lastIndex < text.length) {
    const field = token.exec(text);
    if (!field) throw new Error('CSV 구분자 또는 따옴표를 확인하세요.');
    row.push((field[1] == null ? field[2] : field[1].replaceAll('""', '"')).trim());
    if (field[3] === ',' && token.lastIndex === text.length) row.push('');
    else if (field[3] === ',') continue;
    if (row.some(Boolean)) rows.push(row);
    row = [];
  }
  const headers = rows.shift() ?? [];
  if (!requiredHeaders.every(header => headers.includes(header)) || new Set(headers).size !== headers.length) {
    throw new Error('CSV 머리글이 예상한 열과 일치하지 않습니다.');
  }
  return rows.map(values => ({
    ...Object.fromEntries(headers.map((header, index) => [header, values[index] ?? ''])),
    malformed: values.length !== headers.length,
  }));
}

function noticeNumber(memo, url) {
  const source = url ? new URL(url) : null;
  const found = (source?.searchParams.get('bidPbancNo') ?? memo).match(/\b(R\d{2}[A-Z]{2}\d{8}|HJNC-\d{6})(?:-(\d{3}))?\b/i);
  const revision = source?.searchParams.get('bidPbancOrd') ?? found?.[2] ?? null;
  return { number: found?.[1]?.toUpperCase() ?? null, revision: /^\d{3}$/.test(revision ?? '') ? revision : null };
}

function submissionAt(value) {
  const [day, time] = value.split(/\s+/);
  return researchKstDate(day, time);
}

function parseApplication(value, postedOn, closing) {
  const match = value.match(/^(.*?)\s+(\d{1,2})\/(\d{1,2})(?:\s+(\d{2}:\d{2}))?/);
  if (!match || !postedOn || !closing) return {};
  const [, label, month, date, time] = match;
  const suffix = '-' + month.padStart(2, '0') + '-' + date.padStart(2, '0');
  const fromYear = Number(postedOn.slice(0, 4));
  const lastDay = new Date(Date.parse(closing) + 9 * 3600000).toISOString().slice(0, 10);
  const day = [fromYear + suffix, (fromYear + 1) + suffix].find(candidate =>
    candidate >= postedOn && candidate <= lastDay && researchKstDate(candidate, '00:00'));
  if (!day) return {};
  return {
    preApplicationLabel: label,
    preApplicationOn: day,
    preApplicationAt: time ? researchKstDate(day, time) : null,
    preApplicationDateOnly: !time,
  };
}

function canonicalUrl(value) {
  const clean = researchSourceUrl(value);
  if (!clean) return null;
  const url = new URL(clean);
  url.hostname = url.hostname.replace(/^www\./, '');
  for (const name of [...url.searchParams.keys()]) {
    if (/^(utm_.+|page|pageIndex|var_page|gclid|fbclid)$/i.test(name)) url.searchParams.delete(name);
  }
  url.searchParams.sort();
  return url.href;
}

function matchingKeys(row) {
  const issuer = textKey(row.agency);
  if (!issuer) return [];
  const url = canonicalUrl(row.sourceUrl);
  const posted = row.research?.postedOn ?? row.postedOn ?? String(row.publishedAt ?? '').slice(0, 10);
  const title = textKey(row.title);
  return [
    ...(row.number ? [JSON.stringify([issuer, textKey(row.number)])] : []),
    ...(url && title && posted ? [JSON.stringify([issuer, url, title, posted])] : []),
  ];
}

function compareRevisions(left, right) {
  if (left.number !== right.number || !left.number) return 0;
  if (left.revision && right.revision) return Number(left.revision) - Number(right.revision);
  if (!(left.reissued || right.reissued)) return 0;
  const a = left.research?.postedOn;
  const b = right.research?.postedOn;
  return a && b ? a.localeCompare(b) : 0;
}

function historyRow(row) {
  return {
    sourceUrl: row.sourceUrl, revision: row.revision ?? null,
    submissionDeadline: row.submissionDeadline ?? null,
    preApplicationAt: row.research?.preApplicationAt ?? null,
  };
}

function candidate(raw, checked, now) {
  const agency = raw['발주처'];
  const title = raw['공고명(요약)'];
  const buyerType = raw['발주처유형'];
  const sourceType = raw['출처 유형'];
  const sourceUrl = researchSourceUrl(raw['출처 URL']);
  const classification = raw['리핏 분류'];
  const memo = raw['검토 메모'];
  const posted = raw['확인된 게시일'];
  const submission = raw['서류·투찰 마감(KST)'];
  const verified = checked?.agency === agency && checked?.title === title && Boolean(researchKstDate(checked.checkedOn, '00:00'));
  const postedOn = verified && checked.postedOn || (researchKstDate(posted, '00:00') ? posted : null);
  const closing = submissionAt(submission);
  const first = parseApplication(raw['사전 신청·조건(KST)'], postedOn, closing);
  const known = Object.hasOwn(fields, classification) ? fields[classification] : [];
  const verifiedUntil = verified && checked.proposalMeeting ? submissionAt(checked.proposalMeeting) : null;
  const numberData = noticeNumber(memo, sourceUrl);
  const row = {
    kind: 'private', title, agency, source: researchedBidSource, sourceUrl,
    number: verified && checked.number || numberData.number,
    revision: numberData.revision,
    fields: known, field: known[0] ?? '확인 필요',
    engagement: verified && checked.engagement ||
      (/근로자\s*파견|인력\s*파견/.test(title) ? '근로자파견' : /도급/.test(title) ? '도급' : '확인 필요'),
    submissionDeadline: closing,
    research: {
      buyerType, sourceType, sourceCheckedOn: verified ? checked.checkedOn : null,
      verification: verified ? '발주처 원문 대조' : '추가 확인 필요',
      postedOn, ...first, proposalMeetingAt: verifiedUntil,
      ...(verified && checked.finalLabel ? { finalLabel: checked.finalLabel } : {}),
    },
    importEvidence: {
      researchGroup: raw['조사구분'], originalClassification: classification, originalPostedOn: posted,
      originalPreApplication: raw['사전 신청·조건(KST)'], originalSubmission: submission, memo,
    },
    reissued: verified && checked.reissued === true,
  };
  const gate = firstParticipationBoundary(row);
  row.deadline = gate && closing && gate < closing ? gate : closing;
  const reasons = [];
  const status = researchBidStatus(row, now);
  if (raw.malformed || !title || !agency || !sourceUrl) return { row, status, outcome: 'error', reasons: ['필수 열 또는 원문 URL 오류'] };
  if (buyerType === '정책금융기관') return { row, status, outcome: 'review', reasons: ['정책금융기관 별도 검토'] };
  if (outOfScopeFields.has(classification) || verified && checked.outOfScope ||
      /전시회 등록 대행|회의실 집기 세팅/.test(title)) {
    return { row, status, outcome: 'outOfScope', reasons: ['6개 업무 분야 밖의 운송 또는 행사 지원 용역'] };
  }
  if (!privateTypes.has(buyerType)) reasons.push('발주처 유형 확인 필요');
  if (!known.length) reasons.push('업무 범위 확인 필요');
  if (!postedOn || postedOn < period.from || postedOn > period.to) reasons.push('조사기간 안의 게시일 확인 필요');
  if (!closing) reasons.push('시각이 명시된 제출 마감 확인 필요');
  if (/재게시/.test(sourceType)) reasons.push('발주처 원문 필요');
  else if (/본문 비공개/.test(sourceType)) reasons.push('공고 본문 비공개');
  else if (!verified) reasons.push('발주처 원문 일정과 최초 참여 조건 대조 필요');
  if (verified && checked.hold) reasons.push(checked.hold);
  if (raw['사전 신청·조건(KST)'] && (!gate ||
      first.preApplicationDateOnly && (!checked?.dateOnlyEnded || status === 'open'))) reasons.push('필수 사전 참여 시각 확인 필요');
  if (gate && closing && gate > closing && !first.preApplicationDateOnly) reasons.push('사전 참여와 제출 일정 불일치');
  return { row, status, reasons, outcome: reasons.length ? 'review' : 'new' };
}

function sourcesFrom(raw) {
  return raw.map(source => {
    const url = researchSourceUrl(source.URL);
    if (source.malformed || !url || !source['발주처'] || !source['출처']) throw new Error('출처 목록의 필수 열을 확인하세요.');
    const data = { agency: source['발주처'], title: source['출처'], coverage: source['확인 범위'], url };
    return { id: hash([data.agency, canonicalUrl(url)]).slice(0, 32), data };
  });
}

export function planPrivateBidImport({ bidCsv, sourceCsv, reviews, existing, now }) {
  const intake = readResearchCsv(bidCsv, bidHeaders);
  const sources = sourcesFrom(readResearchCsv(sourceCsv, sourceHeaders));
  const index = new Map();
  for (const old of existing.toSorted((a, b) => Number(b.data.source === researchedBidSource) - Number(a.data.source === researchedBidSource))) {
    for (const key of matchingKeys(old.data)) index.set(key, old);
  }
  const candidates = intake.map((raw, position) => {
    const { row, status, reasons, outcome } = candidate(raw, reviews[raw['출처 URL']], now);
    const keys = matchingKeys(row);
    const key = keys[0] ?? JSON.stringify([row.agency, row.sourceUrl, row.title, row.importEvidence.originalPostedOn]);
    const id = 'research-' + hash(key).slice(0, 32);
    return { plan: { line: position + 2, id, row, status, reasons, outcome, write: null }, keys, key };
  });
  const groups = Map.groupBy(candidates.filter(({ plan }) => !['error', 'outOfScope'].includes(plan.outcome)),
    ({ key }) => key);
  const entries = candidates.map(({ plan, keys, key }) => {
    const { row, reasons, outcome, id } = plan;
    if (outcome === 'error' || outcome === 'outOfScope') return plan;
    const group = groups.get(key);
    const latest = group.reduce((a, b) => compareRevisions(b.plan.row, a.plan.row) > 0 ? b : a);
    if (latest.plan !== plan) {
      return { ...plan, outcome: 'existing', reasons: ['같은 파일 안의 동일 발주 건'] };
    }
    const matches = keys.map(item => index.get(item)).find(old => old &&
      (!row.number || !old.data.number || textKey(row.number) === textKey(old.data.number)));
    const refId = matches?.id ?? id;
    const current = matches?.data ?? existing.find(item => item.id === id)?.data;
    if (current && current.source !== researchedBidSource) {
      return { ...plan, outcome: 'existing', reasons: ['기존 등록 공고 유지'] };
    }
    const approval = outcome === 'new';
    const priorVersions = group.filter(({ plan: previous }) => compareRevisions(row, previous.row) > 0)
      .map(({ plan: previous }) => historyRow(previous.row));
    const visibility = approval ? 'refit-public' : isListedResearchReview(current) ? researchReviewVisibility : 'private';
    const fingerprint = hash([row, approval, reasons, priorVersions, visibility]);
    if (current?.importFingerprint === fingerprint ||
        current && compareRevisions(current, row) > 0) {
      return { ...plan, id: refId, outcome: 'existing', outcomeAfter: outcome,
        reasons: ['동일하거나 최신 검토본이 이미 저장됨', ...reasons] };
    }
    const candidateHistory = [
      ...(current?.importHistory ?? []), ...priorVersions,
      ...(current && hash(historyRow(current)) !== hash(historyRow(row)) ? [historyRow(current)] : []),
    ];
    const history = [...new Map(candidateHistory.map(version => [hash(version), version])).values()];
    return {
      ...plan, id: refId, outcome: current ? 'existing' : outcome, outcomeAfter: outcome,
      write: {
        ...row, importFingerprint: fingerprint, importHistory: history, reviewReasons: reasons,
        approvalStatus: approval ? 'approved' : 'pending', visibility,
        audience: 'subscribers', publishedAt: approval ? current?.publishedAt ?? new Date(now).toISOString() : null,
        updatedAt: new Date(now).toISOString(),
        ...(current?.submissionDeadline && current.submissionDeadline !== row.submissionDeadline
          ? { vendorConfirmedChange: '마감일 변경', previousSubmissionDeadline: current.submissionDeadline } : {}),
      },
    };
  });
  return { entries, sources };
}

export function summarizePrivateBidImport({ entries, sources }) {
  const counts = { new: 0, existing: 0, outOfScope: 0, review: 0, error: 0 };
  const visibility = { active: 0, registrationClosed: 0, closed: 0, held: 0 };
  for (const entry of entries) {
    counts[entry.outcome]++;
    const state = entry.outcomeAfter ?? entry.outcome;
    if (state === 'review') visibility.held++;
    if (state === 'new') {
      if (entry.status === 'open') visibility.active++;
      else if (entry.status === 'registrationClosed') visibility.registrationClosed++;
      else if (entry.status === 'closed') visibility.closed++;
    }
  }
  return {
    counts, visibility, entries: entries.map(({ line, id, row, outcome, reasons, status }) => ({
      line, id, agency: row.agency, title: row.title, number: row.number,
      outcome, reasons, calculatedStatus: status, submissionDeadline: row.submissionDeadline,
      preApplicationAt: row.research.preApplicationAt ?? null,
      preApplicationOn: row.research.preApplicationOn ?? null,
      proposalMeetingAt: row.research.proposalMeetingAt,
    })),
    sources: sources.length, writes: entries.filter(entry => entry.write).length,
  };
}
