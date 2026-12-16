import { randomUUID } from 'node:crypto';

import { FieldValue } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';

import { monthInSeoul } from './contract.mjs';
import { canUseSupplierSubscriptionFeatures, subscriptionLimitsApplied, validBidSubscription } from './subscription_policy.mjs';

export const deckFields = {
  companyName: ['회사명', 65],
  services: ['제공 업무', 230],
  region: ['운영 지역', 90],
  experience: ['대표·팀의 이전 경력', 280],
  operations: ['현장 관리 방식', 280],
  contact: ['문의처', 140],
  performance: ['회사 수행 실적', 280],
};
export const deckFileMax = 4 * 1024 * 1024;
const pageSize = 20;
const primaryFocus = ['services', 'operations', 'experience'];
const cleanText = (input) => typeof input === 'string'
  ? input.replace(/\r\n?/g, '\n').trim() : '';
const failure = (error, fallback) => ({
  'permission-denied': 'permission', unauthenticated: 'permission',
  aborted: 'retry', 'resource-exhausted': 'quota',
})[error?.code] ?? fallback;

function requireText(input, limit, label, maxLines = 9) {
  const value = cleanText(input);
  if (!value || value.length > limit || value.split('\n').length > maxLines ||
      /[\u0000-\u0008\u000B-\u001F\u007F]/u.test(value)) {
    throw new HttpsError('invalid-argument', `${label}의 길이와 줄 수를 확인하세요.`);
  }
  return value;
}

function answersFrom(input) {
  const result = {};
  for (const [key, [label, limit]] of Object.entries(deckFields)) {
    const value = cleanText(input?.[key]);
    result[key] = value ? requireText(value, limit, label) : '';
  }
  requireText(result.companyName, 65, '회사명');
  requireText(result.services, 230, '제공 업무');
  return result;
}

function readSlides(input) {
  if (!Array.isArray(input) || input.length < 5 || input.length > 6) {
    throw new HttpsError('invalid-argument', '소개서는 다섯 장 또는 여섯 장으로 작성하세요.');
  }
  return input.map((slide) => ({
    title: requireText(slide?.title, 65, '제목'),
    body: requireText(slide?.body, 420, '본문', 10),
  }));
}

function serviceFacts(answers) {
  return answers.services.split(/\n+/).map((line) => line.trim()).filter(Boolean);
}

export function draftSlides(answers, direction = {}) {
  const facts = serviceFacts(answers);
  const order = Array.isArray(direction.order)
    ? direction.order.filter((index) => Number.isInteger(index) && index >= 0 && index < facts.length)
    : [];
  const services = [...new Set([...order, ...facts.keys()])].map((index) => facts[index]).join('\n');
  const cover = {
    services: '제공 가능한 업무와 운영 계획',
    operations: '현장 운영과 관리 계획',
    experience: '팀 경험과 제공 가능한 업무',
  };
  const focus = direction.focus === 'experience' && !answers.experience
    ? 'services'
    : direction.focus;
  return [
    { title: answers.companyName, body: cover[focus] ?? cover.services },
    { title: '제공 가능 업무', body: services },
    { title: '운영 지역과 현장 관리', body: [
      answers.region ? `운영 지역 · ${answers.region.replace(/\s+/g, ' ')}` : '',
      answers.operations || '업무 범위와 현장 관리 절차는 착수 전 협의합니다.',
    ].filter(Boolean).join('\n') },
    { title: '대표·팀의 이전 경력', body: answers.experience ||
      '공개할 대표·팀 경력은 확인 후 추가할 수 있습니다.' },
    ...(answers.performance
      ? [{ title: '회사 수행 실적', body: answers.performance }]
      : []),
    { title: '문의 및 업무 협의', body: answers.contact ||
      '공개 가능한 문의처를 확인한 뒤 이 장에 추가하세요.' },
  ];
}

// Independent of feature access. A plan can supply a successful-generation cap later.
export function companyDeckMonthlyLimit(_plan) {
  return null;
}

export function companyDeckHandlers({
  db, company, need, aiAvailable, chooseDirection, extract, exportFile,
  clock = Date.now, monthlyLimit = companyDeckMonthlyLimit,
}) {
  const savedAt = () => FieldValue.serverTimestamp();
  const docs = (org) => org.collection('companyDecks');
  const shape = (snapshot) => ({
    id: snapshot.id,
    title: snapshot.get('title'),
    slides: snapshot.get('slides'),
    revision: snapshot.get('revision'),
    updatedAt: snapshot.get('updatedAt')?.toMillis() ?? 0,
    source: snapshot.get('source'),
  });
  const entitled = (data) => {
    need(canUseSupplierSubscriptionFeatures(data, clock()), 'permission-denied',
      '활성 유료 구독에서 회사소개서를 이용할 수 있습니다.');
  };
  const key = (value) => {
    need(typeof value === 'string' && /^[A-Za-z0-9_-]{16,80}$/.test(value),
      'invalid-argument', '올바른 회사소개서 주소를 확인하세요.');
    return value;
  };
  async function access(req) {
    const scope = await company(req, 'vendor');
    entitled(scope.data);
    return scope;
  }
  async function recheck(req, org) {
    const current = await access(req);
    need(current.org.id === org.id, 'permission-denied', '현재 소속 기업에서 문서를 열 수 없습니다.');
  }
  async function currentlyAllowed(tx, { org, uid, inspection }) {
    const [header, member, grant] = await tx.getAll(org, org.collection('members').doc(uid),
      ...(inspection ? [db.collection('rifitPlatformAdmins').doc(uid)] : []));
    need(!inspection || grant.get('active') === true && header.get('ownerUid') === uid,
      'permission-denied', '활성 플랫폼 관리자 권한이 필요합니다.');
    need(header.exists && header.get('role') === 'vendor' && member.exists &&
      (member.get('status') ?? 'active') === 'active',
    'permission-denied', '현재 소속 기업에서 문서를 열 수 없습니다.');
    entitled(header.data());
    return header.data();
  }
  const cap = (data, snapshot) => {
    const limit = subscriptionLimitsApplied() ? monthlyLimit(data.plan) : null;
    need(limit == null || (snapshot.get('successes') ?? 0) < limit,
      'resource-exhausted', '이번 달 AI 초안 생성 한도에 도달했습니다.');
  };

  return {
    async status(req) {
      const { data } = await company(req, 'vendor');
      const now = clock();
      const allowed = canUseSupplierSubscriptionFeatures(data, now);
      return { allowed, paid: validBidSubscription(data, now), ai: allowed && aiAvailable(), companyName: data.name };
    },
    async list(req) {
      const { org } = await access(req);
      let query = docs(org).orderBy('updatedAt', 'desc');
      const cursor = req.data?.cursor;
      if (cursor != null) {
        const previous = await docs(org).doc(key(cursor)).get();
        need(previous.exists, 'not-found', '목록을 처음부터 다시 열어 주세요.');
        query = query.startAfter(previous);
      }
      const page = (await query.limit(pageSize + 1).get()).docs;
      await recheck(req, org);
      return {
        documents: page.slice(0, pageSize).map((row) => ({
          id: row.id, title: row.get('title'), updatedAt: row.get('updatedAt')?.toMillis() ?? 0,
        })),
        next: page.length > pageSize ? page[pageSize - 1].id : null,
      };
    },
    async open(req) {
      const { org } = await access(req);
      const doc = await docs(org).doc(key(req.data?.id)).get();
      need(doc.exists, 'not-found', '이 기업에 저장된 회사소개서를 찾을 수 없습니다.');
      await recheck(req, org);
      return shape(doc);
    },
    async readSource(req) {
      const { org } = await access(req);
      const name = requireText(req.data?.name, 160, '파일명');
      const data = req.data?.base64;
      need(typeof data === 'string' && data.length <= Math.ceil(deckFileMax / 3) * 4 &&
        /^[A-Za-z0-9+/]+={0,2}$/.test(data) && data.length % 4 === 0,
      'invalid-argument', '4MB 이하의 PDF·DOCX·PPTX 파일을 선택하세요.');
      const bytes = Buffer.from(data, 'base64');
      need(bytes.length > 0 && bytes.length <= deckFileMax,
        'invalid-argument', '4MB 이하의 PDF·DOCX·PPTX 파일을 선택하세요.');
      const result = await extract(name, bytes);
      await recheck(req, org);
      return result;
    },
    async generate(req) {
      const scope = await access(req);
      const { org } = scope;
      need(aiAvailable(), 'failed-precondition',
        'Vertex AI가 연결되지 않았습니다. 직접 초안을 이용해 주세요.');
      const requestId = key(req.data?.requestId);
      const answers = answersFrom(req.data?.answers);
      const job = org.collection('companyDeckGenerationJobs').doc(requestId);
      const document = docs(org).doc(requestId);
      const usage = org.collection('companyDeckUsage').doc(monthInSeoul(new Date(clock())));
      const token = randomUUID();
      const jobDone = await db.runTransaction(async (tx) => {
        const data = await currentlyAllowed(tx, scope);
        const [claimed, meter] = await tx.getAll(job, usage);
        if (claimed.get('status') === 'done') return true;
        need(claimed.get('status') !== 'pending' || claimed.get('until') <= clock(),
          'aborted', '같은 초안을 생성 중입니다. 잠시 후 다시 확인하세요.');
        cap(data, meter);
        tx.set(job, { status: 'pending', token, until: clock() + 180000, startedAt: savedAt() });
        return false;
      });
      if (!jobDone) {
        try {
          const direction = await chooseDirection({
            services: serviceFacts(answers),
            operations: answers.operations,
            hasExperience: Boolean(answers.experience),
          });
          need(primaryFocus.includes(direction?.focus) && Array.isArray(direction.order),
            'internal', 'AI가 소개서 구성을 반환하지 못했습니다. 다시 시도하세요.');
          const slides = readSlides(draftSlides(answers, direction));
          await db.runTransaction(async (tx) => {
            const data = await currentlyAllowed(tx, scope);
            const [claimed, meter] = await tx.getAll(job, usage);
            need(claimed.get('token') === token && claimed.get('status') === 'pending',
              'aborted', '생성 요청이 갱신되었습니다. 다시 확인하세요.');
            cap(data, meter);
            tx.create(document, { title: slides[0].title, slides,
              revision: 1, source: 'ai', updatedAt: savedAt() });
            tx.set(usage, { successes: FieldValue.increment(1) }, { merge: true });
            tx.set(job, { status: 'done', completedAt: savedAt() });
          });
        } catch (error) {
          await db.runTransaction(async (tx) => {
            const claimed = await tx.get(job);
            if (claimed.get('token') === token && claimed.get('status') === 'pending') {
              tx.set(job, { status: 'failed', failedAt: savedAt(), failure: failure(error, 'provider') });
            }
          }).catch(() => {});
          if (error instanceof HttpsError) throw error;
          throw new HttpsError('internal', 'AI 생성에 실패했습니다. 입력을 유지한 채 다시 시도할 수 있습니다.');
        }
      }
      await recheck(req, org);
      return shape(await document.get());
    },
    async manual(req) {
      const scope = await access(req);
      const document = docs(scope.org).doc(key(req.data?.requestId));
      const slides = readSlides(draftSlides(answersFrom(req.data?.answers)));
      await db.runTransaction(async (tx) => {
        await currentlyAllowed(tx, scope);
        const previous = await tx.get(document);
        if (!previous.exists) tx.create(document, {
          title: slides[0].title, slides, source: 'manual', revision: 1, updatedAt: savedAt(),
        });
      });
      await recheck(req, scope.org);
      return shape(await document.get());
    },
    async save(req) {
      const scope = await access(req);
      const document = docs(scope.org).doc(key(req.data?.id));
      const slides = readSlides(req.data?.slides);
      const revision = req.data?.revision;
      need(Number.isInteger(revision) && revision > 0, 'invalid-argument', '수정할 저장본을 다시 열어 주세요.');
      await db.runTransaction(async (tx) => {
        await currentlyAllowed(tx, scope);
        const previous = await tx.get(document);
        need(previous.exists, 'not-found', '이 기업에 저장된 회사소개서를 찾을 수 없습니다.');
        const oldSlides = previous.get('slides');
        const sameSlides = oldSlides.length === slides.length && slides.every((slide, index) =>
          slide.title === oldSlides[index].title && slide.body === oldSlides[index].body);
        need(previous.get('revision') === revision ||
          (previous.get('revision') === revision + 1 && sameSlides),
        'aborted', '다른 곳에서 문서가 수정되었습니다. 저장본을 다시 열어 주세요.');
        if (previous.get('revision') === revision) {
          tx.update(document, { title: slides[0].title, slides,
            revision: revision + 1, updatedAt: savedAt() });
        }
      });
      await recheck(req, scope.org);
      return shape(await document.get());
    },
    async download(req) {
      const { org } = await access(req);
      const format = req.data?.format;
      need(format === 'pptx' || format === 'pdf', 'invalid-argument', 'PPTX 또는 PDF를 선택하세요.');
      const document = await docs(org).doc(key(req.data?.id)).get();
      need(document.exists, 'not-found', '이 기업에 저장된 회사소개서를 찾을 수 없습니다.');
      need(req.data?.revision === document.get('revision'),
        'aborted', '저장본이 달라졌습니다. 변경 내용을 확인한 뒤 다시 다운로드하세요.');
      const job = org.collection('companyDeckExportJobs').doc();
      await job.create({ format, status: 'pending', updatedAt: savedAt(), until: clock() + 120000 });
      try {
        const bytes = await exportFile(format, readSlides(document.get('slides')));
        await recheck(req, org);
        await job.set({ format, status: 'done', updatedAt: savedAt() });
        const title = document.get('title').replace(/[\\/:*?"<>|\u0000-\u001F]/g, '_');
        return { name: `${title} 회사소개서.${format}`, base64: bytes.toString('base64') };
      } catch (error) {
        await job.set({ format, status: 'failed', updatedAt: savedAt(),
          failure: failure(error, 'conversion') }).catch(() => {});
        if (error instanceof HttpsError) throw error;
        throw new HttpsError('internal', '회사소개서 파일을 변환하지 못했습니다.');
      }
    },
  };
}
