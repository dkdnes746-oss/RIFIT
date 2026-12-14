import { maxRequirements } from './contract.mjs';

const phases = ['initial', 'qualification', 'contract'];
const obligations = ['required', 'optional', 'conditional'];
const applications = ['pending', 'applies', 'skip'];
const methods = ['upload', 'electronic', 'onsite', 'post'];
const dispositions = ['active', 'notSubmitted', 'withdrawn'];
const channels = ['나라장터', '민간 전자조달', '이메일', '방문', '우편', '기타'];
const submissionTypes = ['proposal', 'price', 'other'];
const clean = (value, max = 160) => typeof value === 'string' ? value.trim().slice(0, max) : '';
const choice = (value, allowed, fallback) => allowed.includes(value) ? value : fallback;
const date = (value) => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}T/.test(value) &&
  Number.isFinite(Date.parse(value)) ? new Date(value).toISOString() : null;

function updateItem(requirements, itemId, next, need) {
  const index = requirements.findIndex((item) => item.id === itemId);
  need(index >= 0, 'not-found', '서류 항목을 찾을 수 없습니다.');
  const items = [...requirements];
  items[index] = next(items[index]);
  return items;
}

function tagged(existing, values) {
  const rfp = { ...(existing.rfp ?? {}), ...values };
  const status = rfp.state === 'complete' ? 'complete' : rfp.state === 'missing' ? 'missing' : 'review';
  return { ...existing, rfp, status };
}

function isExpected(item) {
  const rfp = item.rfp ?? {};
  return !rfp.draft && (rfp.obligation == null || rfp.obligation === 'required' ||
    rfp.obligation === 'conditional' && rfp.application === 'applies');
}

export function validateRfpScope(requirements, files, plan) {
  const current = requirements.filter((item) => (item.rfp?.phase ?? 'initial') === (plan.phase ?? 'initial'));
  return !requirements.some((item) => item.rfp?.draft) &&
    !current.some((item) => item.rfp?.obligation === 'conditional' && (item.rfp.application ?? 'pending') === 'pending') &&
    !files.some((file) => file.kind === 'rfp' && file.readingIssue && !(plan.reviewedSources ?? []).includes(file.path)) &&
    !(plan.sourceExceptions ?? []).some((item) => !item.reviewed) &&
    current.some(isExpected) &&
    current.filter(isExpected).every((item) => item.page || clean(item.rfp?.sourceRef));
}

export function revisionPatch(data, bid) {
  if (!bid) return null;
  const plan = data.workflow ?? {};
  const stamp = JSON.stringify([bid.revision ?? null, bid.updatedAt ?? null, bid.submissionDeadline ?? bid.deadline ?? null,
    bid.title ?? null, bid.withdrawn === true, bid.supersededBy ?? null]);
  if (plan.sourceRevision === stamp) return null;
  const deadline = date(bid.submissionDeadline ?? bid.deadline);
  const changes = [
    bid.title && bid.title !== (plan.sourceTitle ?? data.title) ? '공고명 변경 · ' + bid.title : null,
    deadline && deadline !== plan.deadline ? '제출 마감 변경 · ' + seoulTime(deadline) : null,
    bid.withdrawn ? '공고 취소' : null,
    bid.supersededBy ? '새 재공고가 게시되었습니다. 원문에서 접수 가능 여부를 확인하세요.' : null,
    bid.changeNotice ?? (bid.correction ? '정정 공고 · 원문에서 변경 조건을 확인하세요.' : null),
  ].filter(Boolean);
  const noted = Boolean(changes.length && (plan.sourceRevision || bid.changeNotice || bid.correction || bid.withdrawn || bid.supersededBy));
  return {
    workflow: { ...plan, sourceRevision: stamp, sourceTitle: bid.title ?? data.title,
      agency: plan.agency || bid.agency || '', deadline: deadline ?? plan.deadline ?? null,
      ...(noted ? { confirmed: false, correction: changes.join('\n') } : {}) },
    ...(noted ? { requirements: invalidate(data.requirements ?? [], plan.phase) } : {}),
  };
}

function seoulTime(value) {
  return new Date(Date.parse(value) + 9 * 3600000).toISOString().slice(0, 16).replace('T', ' ') + ' KST';
}

function invalidate(items, phase) {
  return items.map((item) => (item.rfp?.phase ?? 'initial') === (phase ?? 'initial') &&
    !item.rfp?.draft && item.status === 'complete' ? tagged(item, { state: 'recheck' }) : item);
}

export function vendorWorkflowPatch(data, action, input, { need, now, uid, source }) {
  const plan = data.workflow ?? {};
  const requirements = data.requirements ?? [];
  const files = data.files ?? [];
  const versions = data.submissionVersions ?? [];
  const fromFile = (path, isSource = false) =>
    files.find((file) => file.path === path && (isSource ? file.kind === 'rfp' : file.kind !== 'rfp'));
  switch (action) {
    case 'settings': {
      const phase = choice(input.phase, phases, 'initial');
      return { workflow: { ...plan, agency: clean(input.agency, 130), deadline: date(input.deadline), phase,
        confirmed: plan.phase === phase && plan.confirmed === true } };
    }
    case 'finalize':
      need(validateRfpScope(requirements, files, plan), 'failed-precondition', '초안·조건부 항목·읽지 못한 원문을 먼저 확인하세요.');
      return { workflow: { ...plan, confirmed: true } };
    case 'ackSource': {
      need(fromFile(input.path, true)?.readingIssue, 'not-found', '확인할 원문이 없습니다.');
      return { workflow: { ...plan, reviewedSources: [...new Set([...(plan.reviewedSources ?? []), input.path])] } };
    }
    case 'flagSource': {
      const key = clean(input.id, 100);
      const name = clean(input.name, 160);
      const reason = clean(input.reason, 300);
      const list = plan.sourceExceptions ?? [];
      need(/^[a-f0-9]{32}$/.test(key) && name && reason, 'invalid-argument', '원문 확인 기록을 확인하세요.');
      need(list.length < 40 || list.some((item) => item.id === key), 'resource-exhausted', '원문 확인 기록이 최대 개수에 도달했습니다.');
      return { workflow: { ...plan, confirmed: false, sourceExceptions: [
        ...list.filter((item) => item.id !== key), { id: key, name, reason, reviewed: false },
      ] } };
    }
    case 'reviewException': {
      const list = plan.sourceExceptions ?? [];
      need(list.some((item) => item.id === input.id), 'not-found', '원문 확인 건을 찾을 수 없습니다.');
      return { workflow: { ...plan,
        sourceExceptions: list.map((item) => item.id === input.id ? { ...item, reviewed: true } : item),
      } };
    }
    case 'correction': {
      const note = clean(input.note, 600);
      need(note, 'invalid-argument', '원문에서 확인한 변경 내용을 입력하세요.');
      return { workflow: { ...plan, confirmed: false, correction: note },
        requirements: invalidate(requirements, plan.phase) };
    }
    case 'sync':
      return revisionPatch(data, source);
    case 'disposition': {
      need(dispositions.includes(input.disposition), 'invalid-argument', '입찰 상태를 확인하세요.');
      return { workflow: { ...plan, disposition: input.disposition } };
    }
    case 'item': {
      const title = clean(input.title, 120);
      const itemId = clean(input.id, 100);
      const sourcePath = clean(input.sourcePath, 255);
      const sourceRef = clean(input.sourceRef, 180);
      const sourceFile = sourcePath ? fromFile(sourcePath, true) : null;
      need(title && /^[A-Za-z0-9_-]+$/.test(itemId), 'invalid-argument', '서류 이름을 확인하세요.');
      need(!sourcePath || sourceFile, 'invalid-argument', '원문 파일을 확인하세요.');
      const prev = requirements.find((item) => item.id === itemId);
      need(prev || requirements.length < maxRequirements, 'resource-exhausted', '서류 항목 한도에 도달했습니다.');
      const fields = {
        phase: choice(input.phase, phases, 'initial'),
        obligation: choice(input.obligation, obligations, 'required'),
        application: choice(input.application, applications, 'pending'),
        method: choice(input.method, methods, 'upload'), deadline: date(input.deadline),
        sourcePath: sourcePath || null, sourceRef, assignee: clean(input.assignee, 60), draft: false,
      };
      const before = prev?.rfp ?? {};
      const revised = prev && (prev.title !== title || Object.entries(fields).some(([key, value]) => (before[key] ?? null) !== value));
      const next = tagged({ ...prev, id: itemId, title,
        page: prev?.page ?? null, quote: prev?.quote ?? null }, {
        ...fields, state: revised && prev.status === 'complete' ? 'recheck' : before.state ?? 'missing',
        attachment: fields.method === 'upload' ? before.attachment ?? null : null,
        evidence: fields.method === before.method ? before.evidence ?? null : null,
      });
      return { workflow: { ...plan, confirmed: false },
        requirements: prev ? updateItem(requirements, itemId, () => next, need) : [...requirements, next] };
    }
    case 'dismissDraft': {
      const draft = requirements.find((item) => item.id === input.id && item.rfp?.draft);
      need(draft, 'not-found', '제외할 초안을 찾을 수 없습니다.');
      return { workflow: { ...plan, confirmed: false },
        requirements: requirements.filter((item) => item.id !== draft.id) };
    }
    case 'attach': {
      const attached = fromFile(input.path);
      need(attached, 'not-found', '첨부할 업무함 파일이 없습니다.');
      return { requirements: updateItem(requirements, input.id, (item) => {
        need(item.rfp?.method === 'upload' && !item.rfp?.draft, 'failed-precondition', '파일 첨부 방식의 확인된 서류만 첨부할 수 있습니다.');
        if (item.rfp.attachment === attached.path) return item;
        return tagged(item, { state: 'registered', attachment: attached.path, note: null, evidence: null });
      }, need) };
    }
    case 'review': {
      const note = clean(input.note, 400);
      const evidence = clean(input.evidence, 400);
      const complete = input.complete === true;
      return { requirements: updateItem(requirements, input.id, (item) => {
        need(item.rfp?.method && !item.rfp.draft, 'failed-precondition', '초안을 검토한 뒤 서류를 확인하세요.');
        if (complete) {
          need(input.checked === true && (item.rfp.method === 'upload' ? fromFile(item.rfp.attachment) : evidence),
            'failed-precondition', '파일 또는 제출 확인 근거와 검토 항목이 필요합니다.');
        } else {
          need(note, 'invalid-argument', '보완할 사항을 입력하세요.');
        }
        return tagged(item, { state: complete ? 'complete' : 'supplement', note: note || null,
          evidence: complete && evidence ? evidence : null });
      }, need) };
    }
    case 'submit': {
      const token = clean(input.id, 100);
      const at = date(input.at);
      const evidence = clean(input.evidence, 400);
      if (versions.some((entry) => entry.id === token)) return null;
      need(/^[A-Za-z0-9_-]{1,100}$/.test(token) && at && Date.parse(at) <= Date.parse(now) + 120000 &&
        channels.includes(input.channel) && input.checked === true,
      'invalid-argument', '실제 제출 시각·경로와 최종 파일 확인이 필요합니다.');
      need(input.submissionType == null || submissionTypes.includes(input.submissionType),
        'invalid-argument', '제출 유형을 확인하세요.');
      need(versions.length < 30, 'resource-exhausted', '입찰 제출 기록 한도에 도달했습니다.');
      const resolve = (paths) => Array.isArray(paths) && paths.length <= 20
        ? [...new Set(paths)].map((path) => fromFile(path)) : [undefined];
      const finalFiles = resolve(input.files);
      const receipts = resolve(input.receipts);
      need(finalFiles.length && finalFiles.every(Boolean) && receipts.every(Boolean) && (receipts.length || evidence),
        'invalid-argument', '최종 제출 파일과 접수증 또는 제출 확인 자료를 확인하세요.');
      need(!receipts.some((file) => finalFiles.some((entry) => entry.path === file.path)),
        'invalid-argument', '최종 제출 파일과 접수증은 별도로 선택하세요.');
      return {
        submittedAt: data.submittedAt ?? at, submittedBy: data.submittedBy ?? uid,
        workflow: { ...plan, disposition: 'active' },
        submissionVersions: [...versions, { id: token, version: versions.length + 1, at,
          ...(input.submissionType == null ? {} : { submissionType: input.submissionType }),
          channel: input.channel, evidence: evidence || null, files: finalFiles, receipts, by: uid, recordedAt: now }],
      };
    }
    default:
      need(false, 'invalid-argument', '수행할 작업을 확인하세요.');
      return null;
  }
}

