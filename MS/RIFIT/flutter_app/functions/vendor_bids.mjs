import { bidFields, contractTypes, safeNaraUrl } from './public_bids.mjs';
import { normalizeBidText } from './bid_classification.mjs';
import { bidAttachmentLimit, readBidSourceFile } from './bid_source_documents.mjs';
import { isListedResearchReview, researchedBidSource, researchBidStatus, researchReviewVisibility, researchSourceUrl } from './private_bid_participation.mjs';

const pageSize = 20;
const scanSize = 64;
const maxScan = 4;
const staleAfter = 26 * 3600000;
const idPattern = /^[A-Za-z0-9_-]{1,110}$/;
const safeText = (value, length) => typeof value === 'string' ? value.slice(0, length) : '';
const dateValue = (value) => typeof value?.toMillis === 'function' ? value.toMillis() :
  typeof value === 'string' ? Date.parse(value) : NaN;
const iso = (value) => Number.isFinite(dateValue(value)) ? new Date(dateValue(value)).toISOString() : null;

export function validBidSubscription(data, now) {
  return data?.role === 'vendor' && data.plan === 'paid' &&
    (data.subscriptionStatus == null || data.subscriptionStatus === 'active') &&
    dateValue(data.subscriptionExpiresAt) > now &&
    (data.subscriptionStartedAt == null || dateValue(data.subscriptionStartedAt) <= now);
}

export function approvedBid(row, now) {
  return row?.visibility === 'refit-public' && row.approvalStatus === 'approved' &&
    row.audience === 'subscribers' && !row.invitationId &&
    (row.invitedVendorIds == null || Array.isArray(row.invitedVendorIds) && row.invitedVendorIds.length === 0) &&
    dateValue(row.publishedAt) <= now;
}

function publicBid(row) {
  return row?.kind === 'public' && row.included !== false;
}

function privateBid(row, now) {
  if (!approvedBid(row, now)) return false;
  if (row.source === 'nuri') return row.included === true;
  if (row.source !== researchedBidSource) return true;
  const status = researchBidStatus(row, now);
  return row.research?.verification === '발주처 원문 대조' && Boolean(researchSourceUrl(row.sourceUrl)) &&
    status !== 'unknown' && !(row.research.preApplicationDateOnly && status === 'open');
}

export function feedState(data, now) {
  const lastSuccessAt = iso(data?.lastSuccessAt);
  const status = !data || data.status === 'unconfigured' ? 'unconfigured' :
    data.status === 'failed' ? 'failed' :
      data.status !== 'ready' || !lastSuccessAt || now - Date.parse(lastSuccessAt) > staleAfter ? 'stale' : 'ready';
  const newCount = Number.isSafeInteger(data?.newCount) && data.newCount >= 0 ? data.newCount : null;
  return { status, lastSuccessAt, ...(newCount != null ? { newCount } : {}) };
}

function bidStatus(row, now) {
  if (row.withdrawn) return 'cancelled';
  if (row.source === researchedBidSource && !row.supersededBy) return researchBidStatus(row, now);
  if (row.supersededBy || dateValue(row.deadline) <= now) return 'closed';
  if (dateValue(row.startAt) > now) return 'upcoming';
  return 'open';
}

function attachments(row) {
  return (Array.isArray(row.attachments) ? row.attachments : []).filter((file) =>
    typeof file?.id === 'string' && idPattern.test(file.id) && file.name &&
    /\.(pdf|docx|xlsx|hwp|hwpx|zip)$/i.test(file.name) && !/[/\\\u0000-\u001f\u007f]/.test(file.name)).slice(0, 12);
}

function bidView(doc, row, kind, now, detail = false) {
  const sourceChange = row.vendorConfirmedChange ?? row.changeNotice;
  const changeNotice = ['공고 정정', '마감일 변경'].includes(sourceChange) ? sourceChange : null;
  const research = kind === 'private' && row.source === researchedBidSource ? row.research : null;
  const source = research ? researchedBidSource : kind === 'private' && row.source === 'nuri' ? 'nuri' :
    kind === 'public' && (row.source === 'nara' || doc.id.startsWith('nara-') || safeNaraUrl(row.sourceUrl)) ? 'nara' : null;
  const fields = Array.isArray(row.fields) ? [...new Set(row.fields.filter((field) => bidFields.includes(field)))] :
    bidFields.includes(row.field) ? [row.field] : [];
  const review = isListedResearchReview(row);
  const status = review ? 'review' : bidStatus(row, now);
  const sourceUrl = research ? researchSourceUrl(row.sourceUrl) :
    kind === 'public' || source === 'nuri' ? safeNaraUrl(row.sourceUrl) : null;
  return {
    id: doc.id, kind,
    title: safeText(row.title, 240), agency: safeText(row.agency, 140) || '확인 필요',
    source, fields, field: fields[0] ?? '확인 필요',
    engagement: contractTypes.includes(row.engagement) ? row.engagement : '확인 필요',
    deadline: Object.hasOwn(row, 'submissionDeadline') ? iso(row.submissionDeadline) : iso(row.deadline),
    status,
    correction: !row.withdrawn && (changeNotice != null || kind === 'private' && row.correction === true),
    reissued: row.reissued === true, number: safeText(row.number, 50) || null,
    revision: safeText(row.revision, 4) || null,
    ...(research ? {
      sourceUrl,
      research: {
        buyerType: safeText(research.buyerType, 40),
        nextDeadlineAt: status === 'open' ? iso(row.deadline) : status === 'registrationClosed' ? iso(row.submissionDeadline) : null,
        ...(detail ? {
          sourceType: safeText(research.sourceType, 60),
          sourceCheckedOn: safeText(research.sourceCheckedOn, 10),
          verification: safeText(research.verification, 40),
          ...(review ? { reviewReasons: (Array.isArray(row.reviewReasons) ? row.reviewReasons : [])
            .filter((reason) => typeof reason === 'string').slice(0, 8).map((reason) => reason.slice(0, 160)) } : {}),
          postedOn: safeText(research.postedOn, 10),
          preApplicationLabel: safeText(research.preApplicationLabel, 100) || null,
          preApplicationOn: safeText(research.preApplicationOn, 10) || null,
          preApplicationAt: iso(research.preApplicationAt),
          proposalMeetingAt: iso(research.proposalMeetingAt),
          finalLabel: safeText(research.finalLabel, 40) || null,
        } : {}),
      },
    } : {}),
    ...(detail ? {
      updatedAt: iso(row.updatedAt) ?? iso(row.publishedAt),
      changeNotice,
      previousDeadline: iso(row.previousSubmissionDeadline),
      originalId: source ? row.originalId ?? null : null,
      supersededBy: source ? row.supersededBy ?? null : null,
      originalNumber: source ? row.originalNumber ?? null : null,
      eligibility: (Array.isArray(row.eligibility) ? row.eligibility : [])
        .filter((item) => typeof item === 'string').slice(0, 10).map((item) => item.slice(0, 300)),
      sourceUrl,
      attachments: kind === 'private' && !review ? attachments(row).map(({ id, name, original }) =>
        ({ id, name: safeText(name, 150), original: original === true })) : [],
    } : {}),
  };
}

function storedPreferences(data) {
  const starts = data?.interestStartedAt ?? {};
  return Object.fromEntries(bidFields.filter((field) => Number.isFinite(dateValue(starts[field])))
    .map((field) => [field, iso(starts[field])]));
}

export function isNewBidForInterest(row, starts, subscriptionStart, now) {
  if (row?.source === 'nuri' || row?.source === researchedBidSource) return false;
  const since = dateValue(starts[row.field]);
  const posted = dateValue(row.publishedAt);
  return approvedBid(row, now) && ['open', 'upcoming'].includes(bidStatus(row, now)) &&
    Number.isFinite(since) && posted >= Math.max(since, subscriptionStart);
}

export function vendorBidHandlers({ db, bucket, company, need, documentId, clock = Date.now, fetcher = fetch,
  collections = { private: 'rifitPrivateBidNotices', public: 'rifitBids', feed: 'rifitSystem/publicBidFeed',
    nuriFeed: 'rifitSystem/nuriBidFeed' },
}) {
  const market = db.collection(collections.private);
  const publicNotices = db.collection(collections.public);
  const meta = db.doc(collections.feed);
  const nuriMeta = collections.nuriFeed ? db.doc(collections.nuriFeed) : null;
  const settingsFor = (org) => org.collection('settings').doc('alerts');
  const requireId = (value) => {
    need(typeof value === 'string' && idPattern.test(value), 'invalid-argument', '공고 주소를 확인하세요.');
    return value;
  };
  const requirePremium = (data) => need(validBidSubscription(data, clock()),
    'permission-denied', '유효한 구독이 있어야 민간 공고를 열 수 있습니다.');
  const kindFor = (req) => {
    const kind = req.data?.kind ?? 'public';
    need(kind === 'public' || kind === 'private', 'invalid-argument', '공고 구분을 확인하세요.');
    return kind;
  };

  async function list(req) {
    const { org, data } = await company(req, 'vendor');
    const now = clock();
    const kind = kindFor(req);
    if (kind === 'private' && !validBidSubscription(data, now)) return { access: 'subscription', notices: [] };
    if (req.data?.accessOnly === true) return { access: 'allowed', notices: [] };
    const search = req.data?.search ?? '';
    const field = req.data?.field ?? '';
    const engagement = req.data?.engagement ?? '';
    const status = req.data?.status ?? 'active';
    const review = kind === 'private' && status === 'review';
    const sort = req.data?.sort;
    const cursor = req.data?.cursor;
    need(typeof search === 'string' && search.length <= 100 &&
      ['', '확인 필요', ...bidFields].includes(field) && ['', ...contractTypes].includes(engagement) &&
      (['active', 'closed'].includes(status) || review) && (sort == null || ['earliest', 'latest'].includes(sort)),
      'invalid-argument', '검색 조건을 확인하세요.');
    if (cursor != null) {
      need(review && cursor.deadline === null || typeof cursor.deadline === 'string' && iso(cursor.deadline) === cursor.deadline,
        'invalid-argument', '목록 위치를 확인하세요.');
      requireId(cursor.id);
    }
    const feed = kind === 'public' ? feedState((await meta.get()).data(), now) :
      nuriMeta ? feedState((await nuriMeta.get()).data(), now) : null;
    if (kind === 'public' && feed?.status === 'unconfigured' && !feed.lastSuccessAt) {
      return { access: 'allowed', notices: [], feed };
    }
    const searchKey = normalizeBidText(search);
    const active = status === 'active';
    const direction = sort == null ? (active ? 'asc' : 'desc') : sort === 'earliest' ? 'asc' : 'desc';
    const deadline = new Date(now).toISOString();
    let ordered = kind === 'private'
      ? market.where('visibility', '==', review ? researchReviewVisibility : 'refit-public')
        .where('approvalStatus', '==', review ? 'pending' : 'approved').where('audience', '==', 'subscribers')
      : publicNotices.where('kind', '==', 'public');
    if (!review) ordered = ordered.where('deadline', active ? '>' : '<=', deadline);
    ordered = ordered.orderBy('deadline', direction).orderBy(documentId, direction);
    if (cursor) ordered = ordered.startAfter(cursor.deadline, cursor.id);
    const results = [];
    let next = null;
    for (let scan = 0; scan < maxScan; scan++) {
      const page = await ordered.limit(scanSize).get();
      let inspected = 0;
      let scanned = null;
      for (const doc of page.docs) {
        inspected++;
        scanned = { id: doc.id, deadline: doc.get('deadline') };
        const row = doc.data();
        if (kind === 'private' ? !(review ? isListedResearchReview(row) : privateBid(row, now)) : !publicBid(row)) continue;
        next = scanned;
        const view = bidView(doc, row, kind, now);
        if (!review && active !== ['open', 'upcoming'].includes(view.status) ||
            field && !(field === '확인 필요' ? !view.fields.length : view.fields.includes(field)) ||
            engagement && view.engagement !== engagement ||
            !normalizeBidText([view.title, view.agency, view.number, ...view.fields].join(' ')).includes(searchKey)) continue;
        results.push(view);
        if (results.length === pageSize) break;
      }
      if (inspected === page.size && page.size < scanSize) {
        next = null;
        break;
      }
      if (results.length === pageSize) break;
      ordered = ordered.startAfter(scanned.deadline, scanned.id);
    }
    if (kind === 'private') requirePremium((await org.get()).data());
    return { access: 'allowed', notices: results, next, feed };
  }

  async function authorizedDetail(req) {
    const { data } = await company(req, 'vendor');
    const kind = kindFor(req);
    if (kind === 'private') requirePremium(data);
    const id = requireId(req.data?.id);
    const doc = await (kind === 'private' ? market : publicNotices).doc(id).get();
    const row = doc.data();
    const now = clock();
    need(kind === 'private' ? privateBid(row, now) || isListedResearchReview(row) : publicBid(row), 'not-found', '열람할 수 없는 공고입니다.');
    return { data, kind, doc, row, now };
  }

  async function detail(req) {
    const { kind, doc, row, now } = await authorizedDetail(req);
    if (kind === 'private') requirePremium((await company(req, 'vendor')).data);
    return { notice: bidView(doc, row, kind, now, true) };
  }

  async function download(req) {
    need(req.data?.kind === 'private', 'invalid-argument', '첨부파일 유형을 확인하세요.');
    const { doc, row } = await authorizedDetail(req);
    need(!isListedResearchReview(row), 'not-found', '열람할 수 없는 첨부파일입니다.');
    const fileId = requireId(req.data?.fileId);
    const file = attachments(row).find((entry) => entry.id === fileId);
    need(file, 'not-found', '열람할 수 없는 첨부파일입니다.');
    let bytes;
    if (row.source === 'nuri') {
      try {
        bytes = await readBidSourceFile(file.url, { fetcher });
      } catch {
        need(false, 'unavailable', '누리장터 원본 파일을 열 수 없습니다.');
      }
    } else {
      const path = market.id + '/' + doc.id + '/' + fileId;
      const store = bucket();
      const [metadata] = await store.file(path).getMetadata();
      const size = Number(metadata.size);
      need(size > 0 && size <= bidAttachmentLimit && /^\d+$/.test(metadata.generation ?? ''),
        'failed-precondition', '다운로드 가능한 파일 크기 또는 형식이 아닙니다.');
      [bytes] = await store.file(path, { generation: metadata.generation }).download();
      need(bytes.length === size, 'aborted', '파일이 갱신되었습니다. 다시 시도하세요.');
    }
    const current = await authorizedDetail(req);
    const saved = attachments(current.row).find((entry) => entry.id === fileId);
    need(saved && saved.name === file.name && saved.url === file.url && current.row.source === row.source,
      'not-found', '열람할 수 없는 첨부파일입니다.');
    return { name: saved.name, base64: bytes.toString('base64') };
  }

  async function interests(req) {
    const { org, data } = await company(req, 'vendor');
    requirePremium(data);
    const choices = req.data?.fields;
    if (choices == null) return { fields: Object.keys(storedPreferences((await settingsFor(org).get()).data())) };
    need(Array.isArray(choices) && choices.length <= bidFields.length && choices.every((field) => bidFields.includes(field)),
      'invalid-argument', '관심 분야를 확인하세요.');
    const fields = [...new Set(choices)];
    await db.runTransaction(async (tx) => {
      const [current, settings] = await tx.getAll(org, settingsFor(org));
      requirePremium(current.data());
      const since = new Date(clock()).toISOString();
      const starts = storedPreferences(settings.data());
      tx.set(settingsFor(org), {
        ...(settings.data() ?? {}),
        interestStartedAt: Object.fromEntries(fields.map((field) => [field, starts[field] ?? since])),
      });
    });
    return { fields };
  }

  async function alerts(req) {
    const { org, data } = await company(req, 'vendor');
    const now = clock();
    if (!validBidSubscription(data, now)) return { access: 'subscription', notices: [], fields: [] };
    const settings = settingsFor(org);
    const starts = storedPreferences((await settings.get()).data());
    const fields = Object.keys(starts);
    const receipts = org.collection('privateBidAlerts');
    if (fields.length) {
      const start = dateValue(data.subscriptionStartedAt);
      const earliest = Math.max(Number.isFinite(start) ? start : 0, Math.min(...Object.values(starts).map(dateValue)));
      const earliestIso = new Date(earliest).toISOString();
      const checkpoint = org.collection('settings').doc('privateBidAlertCursor');
      const position = (await checkpoint.get()).data();
      const scope = JSON.stringify({ starts, start: Number.isFinite(start) ? start : null });
      let query = market.where('visibility', '==', 'refit-public').where('approvalStatus', '==', 'approved')
        .where('audience', '==', 'subscribers').where('field', 'in', fields).where('publishedAt', '>=', earliestIso)
        .where('publishedAt', '<=', new Date(now).toISOString())
        .orderBy('publishedAt').orderBy(documentId);
      if (position?.scope === scope) query = query.startAfter(position.publishedAt, position.id);
      const candidates = await query.limit(40).get();
      const eligible = candidates.docs.filter((doc) => isNewBidForInterest(doc.data(), starts, earliest, now));
      if (!candidates.empty) {
        const last = candidates.docs.at(-1);
        await db.runTransaction(async (tx) => {
          const [current, prefs, stored, ...documents] = await tx.getAll(org, settings, checkpoint,
            ...eligible.map((doc) => doc.ref));
          const fresh = current.data();
          requirePremium(fresh);
          const time = clock();
          const currentStarts = storedPreferences(prefs.data());
          const subscriptionStart = dateValue(fresh.subscriptionStartedAt);
          const freshScope = JSON.stringify({
            starts: currentStarts, start: Number.isFinite(subscriptionStart) ? subscriptionStart : null,
          });
          if (freshScope !== scope) return;
          const cursor = stored.data();
          const publishedAt = last.get('publishedAt');
          if (cursor?.scope === scope && (cursor.publishedAt > publishedAt ||
              cursor.publishedAt === publishedAt && cursor.id >= last.id)) return;
          const qualifying = documents.filter((doc) => doc.exists && isNewBidForInterest(doc.data(), currentStarts,
            Number.isFinite(subscriptionStart) ? subscriptionStart : 0, time));
          const existing = qualifying.length ? await tx.getAll(...qualifying.map((doc) => receipts.doc(doc.id))) : [];
          tx.set(checkpoint, { scope, publishedAt, id: last.id });
          qualifying.forEach((doc, index) => {
            if (!existing[index].exists) tx.create(receipts.doc(doc.id), {
              createdAt: new Date(time).toISOString(), publishedAt: iso(doc.get('publishedAt')),
            });
          });
        });
      }
    }
    const recent = await receipts.orderBy('publishedAt', 'desc').limit(25).get();
    const documents = recent.empty ? [] : await db.getAll(...recent.docs.map((doc) => market.doc(doc.id)));
    const latest = clock();
    if (!validBidSubscription((await org.get()).data(), latest)) return { access: 'subscription', notices: [], fields: [] };
    return { access: 'allowed', fields, notices: documents.filter((doc) =>
      doc.get('source') !== 'nuri' && doc.get('source') !== researchedBidSource && approvedBid(doc.data(), latest))
      .map((doc) => bidView(doc, doc.data(), 'private', latest)) };
  }

  return { list, detail, download, interests, alerts };
}

