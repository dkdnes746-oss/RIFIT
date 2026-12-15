import { FieldPath } from 'firebase-admin/firestore';
import { randomUUID } from 'node:crypto';
import { digest } from './contract.mjs';
import {
  canonicalNewsUrl, cleanNewsText, dayMs, kstDay, legalStatus, ministryTerms,
  newsDate, newsSources, newsUrl, topicNames,
} from './hr_news_sources.mjs';

const tabs = ['law', 'policy', 'industry'];
const identifiers = /^[a-f0-9]{32}$/;
const text = cleanNewsText;
const reviewStates = ['pending', 'approved', 'held', 'hidden'];
const notes = ['when', 'who', 'practice'];
const timestamp = (now) => new Date(now).toISOString();
const safeHost = (url) => url && ['moel.go.kr', 'www.moel.go.kr'].includes(url.hostname);
const aggregator = (host) => /(^|\.)google\.[a-z.]+$/.test(host);
const copy = (row) => ({
  title: row.title, kind: row.kind, tab: row.tab, topics: row.topics, postedOn: row.postedOn,
  sourceName: row.sourceName, url: row.url, termsUrl: row.termsUrl, law: row.law,
  important: row.important,
});

function editable(input, existing, now, need) {
  const value = input ?? {};
  const topics = value.topics;
  need(Array.isArray(topics) && topics.length > 0 && topics.length <= 5 &&
    topics.every(topic => Object.hasOwn(topicNames, topic)), 'invalid-argument', '업무 주제를 선택하세요.');
  const title = text(value.title);
  need(title, 'invalid-argument', '제목을 입력하세요.');
  const important = value.important == null ? null : Object.fromEntries(notes.map(key => [key, text(value.important[key], 320)]));
  if (existing && existing.source !== 'manual') return { ...existing, title, topics: [...new Set(topics)], important };
  const kind = value.kind;
  const url = newsUrl(value.url);
  const postedOn = newsDate(value.postedOn);
  need(['proposal', 'policy', 'article'].includes(kind) && url && postedOn && postedOn <= kstDay(now),
    'invalid-argument', '분류, HTTPS 원문 링크와 게시일을 확인하세요.');
  if (kind === 'proposal') {
    need(safeHost(url) && /\/lawinfo\//i.test(url.pathname) && /입법\s*예고/.test(title),
      'invalid-argument', '고용노동부 입법예고 게시물 원문을 확인하세요.');
  }
  if (kind === 'policy') need(safeHost(url), 'invalid-argument', '고용노동부 공식 정책 자료 링크를 입력하세요.');
  if (kind === 'article') need(!aggregator(url.hostname) && !safeHost(url), 'invalid-argument', '언론사 원문을 입력하세요.');
  const sourceName = kind === 'article' ? text(value.sourceName, 75) : '고용노동부';
  need(sourceName, 'invalid-argument', '매체명을 입력하세요.');
  return {
    kind, tab: kind === 'proposal' ? 'law' : kind === 'policy' ? 'policy' : 'industry',
    url: url.href, title, topics: [...new Set(topics)], postedOn, source: 'manual', sourceId: null,
    sourceName, termsUrl: kind === 'article' ? null : ministryTerms, law: null, important,
  };
}

function uniqueKeys(row) {
  const keys = ['url:' + canonicalNewsUrl(row.url)];
  if (row.law?.version) keys.push('law:' + row.law.version);
  if (row.sourceId) keys.push('source:' + row.source + ':' + row.sourceId);
  return [...new Set(keys)].map(key => digest(key).slice(0, 32));
}

function wrapCursor(row) {
  return Buffer.from(row.get('postedOn') + '/' + row.id).toString('base64url');
}
function unwrapCursor(cursor) {
  if (typeof cursor !== 'string' || !/^[A-Za-z0-9_-]{10,80}$/.test(cursor)) return null;
  const [date, id, excess] = Buffer.from(cursor, 'base64url').toString('utf8').split('/');
  return newsDate(date) && identifiers.test(id ?? '') && !excess ? [date, id] : null;
}

export function hrNewsHandlers({ db, platform, need, sourceCollectors, clock = Date.now }) {
  const drafts = db.collection('rifitHrNewsDrafts');
  const released = db.collection('rifitHrNewsPublic');
  const claimed = db.collection('rifitHrNewsKeys');
  const syncStatus = db.collection('rifitHrNewsSources');
  const lock = syncStatus.doc('daily');
  const patchActor = (uid, now) => ({ updatedBy: uid, updatedAt: timestamp(now) });
  const checkId = (id) => {
    need(typeof id === 'string' && identifiers.test(id), 'invalid-argument', '뉴스 항목을 선택하세요.');
    return id;
  };

  async function add(row, actor, now) {
    const keys = uniqueKeys(row);
    const ref = drafts.doc(keys[0]);
    return db.runTransaction(async (tx) => {
      const keyRefs = keys.map(key => claimed.doc(key));
      const seen = await tx.getAll(ref, ...keyRefs);
      const matches = [...new Set(seen.slice(1).map(doc => doc.get('id')).filter(Boolean))];
      if (seen[0].exists) matches.push(ref.id);
      const match = [...new Set(matches)];
      if (match.length > 1) throw new Error('duplicate-source-conflict');
      if (match.length) {
        // Keep historical identifiers even when a reviewed item is hidden or its URL was corrected.
        seen.slice(1).forEach((doc, i) => {
          if (!doc.exists) tx.create(keyRefs[i], { id: match[0] });
        });
        return { state: 'existing', id: match[0] };
      }
      tx.create(ref, { item: row, revision: 1, state: 'pending', published: false,
        ...patchActor(actor, now) });
      for (const key of keyRefs) tx.create(key, { id: ref.id });
      return { state: 'pending', id: ref.id };
    });
  }

  async function statuses() {
    const docs = await db.getAll(...newsSources.map(id => syncStatus.doc(id)));
    return docs.map((doc) => ({
      id: doc.id, state: doc.get('state') ?? 'not-configured',
      checkedAt: doc.get('checkedAt') ?? null, lastSuccessAt: doc.get('lastSuccessAt') ?? null,
      added: doc.get('added') ?? null,
    }));
  }

  function publicRow(doc) {
    const row = copy(doc.data());
    const law = row.law;
    const status = legalStatus({ ...row, ...law }, kstDay(clock()));
    return { ...row, id: doc.id, status };
  }

  async function publicList(input) {
    const tab = input.tab ?? '';
    const topic = input.topic ?? '';
    const source = input.source ?? '';
    const days = input.days == null ? 0 : Number(input.days);
    const latest = input.latest === '1';
    const cursor = input.cursor == null ? null : unwrapCursor(input.cursor);
    need((!tab || tabs.includes(tab)) && (!topic || Object.hasOwn(topicNames, topic)) &&
      typeof source === 'string' && source.length <= 75 && [0, 7, 30, 90, 365].includes(days) &&
      (input.cursor == null || cursor), 'invalid-argument', '검색 조건을 다시 확인하세요.');
    const take = latest ? 3 : 30;
    let query = released.orderBy('postedOn', 'desc').orderBy(FieldPath.documentId(), 'desc')
      .where('postedOn', '<=', kstDay(clock()));
    if (tab) {
      query = query.where('tab', '==', tab);
      if (topic) query = query.where('topics', 'array-contains', topic);
    }
    if (days) query = query.where('postedOn', '>=', kstDay(clock() - (days - 1) * dayMs));
    if (cursor) query = query.startAfter(...cursor);
    const page = await query.limit(take + 1).get();
    const selected = page.docs.slice(0, take);
    const normalized = text(source, 75).toLowerCase();
    const rows = selected.map(publicRow).filter(row => (!tab || row.tab === tab) && (!topic || row.topics.includes(topic)) &&
      (!normalized || row.sourceName.toLowerCase().includes(normalized)));
    return { rows, next: page.size > take ? wrapCursor(selected.at(-1)) : null, sources: latest ? [] : await statuses() };
  }

  return {
    async admin(req) {
      const uid = await platform.requireAdmin(req);
      const body = req.data ?? {};
      const now = clock();
      if (body.action === 'list') {
        const state = body.state ?? 'pending';
        need(state === 'all' || reviewStates.includes(state), 'invalid-argument', '검토 상태를 확인하세요.');
        let query = drafts.orderBy(FieldPath.documentId()).limit(26);
        if (state !== 'all') query = query.where('state', '==', state);
        if (body.cursor != null) query = query.startAfter(checkId(body.cursor));
        const page = await query.get();
        const docs = page.docs.slice(0, 25);
        return { rows: docs.map(doc => ({ ...doc.data(), id: doc.id })), next: page.size > 25 ? docs.at(-1).id : null,
          sources: await statuses() };
      }
      if (body.action === 'create') return add(editable(body.item, null, now, need), uid, now);
      const id = checkId(body.id);
      const ref = drafts.doc(id);
      const publicRef = released.doc(id);
      return db.runTransaction(async tx => {
        const doc = await tx.get(ref);
        const row = doc.data();
        need(row, 'not-found', '검토 자료가 없습니다.');
        need(row.revision === body.revision, 'failed-precondition', '검토 자료가 변경되었습니다. 목록을 새로고침하세요.');
        const metadata = { ...patchActor(uid, now), revision: row.revision + 1 };
        if (body.action === 'edit') {
          const item = editable(body.item, row.item, now, need);
          const keys = uniqueKeys(item).map(key => claimed.doc(key));
          const refs = await tx.getAll(...keys);
          need(refs.every(doc => !doc.exists || doc.get('id') === id), 'already-exists', '같은 원문이 이미 등록되어 있습니다.');
          refs.forEach((doc, i) => {
            if (!doc.exists) tx.create(keys[i], { id });
          });
          tx.update(ref, { ...metadata, item, state: 'pending' });
          return { state: 'pending', id };
        }
        if (body.action === 'publish') {
          need(row.state === 'pending' && body.confirmed === true && row.item.topics.length,
            'failed-precondition', '출처와 주제를 검토한 대기 항목을 선택하세요.');
          tx.set(publicRef, { ...copy(row.item), publishedAt: timestamp(now) });
          tx.update(ref, { ...metadata, published: true, state: 'approved' });
          return { state: 'approved', id };
        }
        need(['hold', 'hide'].includes(body.action), 'invalid-argument', '지원하는 검토 작업을 선택하세요.');
        const state = body.action === 'hold' ? 'held' : 'hidden';
        tx.delete(publicRef);
        tx.update(ref, { ...metadata, state, published: false });
        return { state, id };
      });
    },

    async publicHttp(req, res) {
      res.set('Cache-Control', 'no-store');
      res.set('X-Content-Type-Options', 'nosniff');
      if (req.method !== 'GET') return res.set('Allow', 'GET').status(405).json({ error: 'method-not-allowed' });
      try {
        if (req.query.id != null) {
          if (typeof req.query.id !== 'string' || !identifiers.test(req.query.id)) return res.status(404).json({ error: 'not-found' });
          const doc = await released.doc(req.query.id).get();
          if (!doc.exists || doc.get('postedOn') > kstDay(clock())) return res.status(404).json({ error: 'not-found' });
          return res.json({ item: publicRow(doc) });
        }
        return res.json(await publicList(req.query));
      } catch (error) {
        const invalid = error?.code === 'invalid-argument';
        return res.status(invalid ? 400 : 503).json({ error: invalid ? 'invalid-filter' : 'unavailable' });
      }
    },

    async sync() {
      const now = clock();
      const day = kstDay(now);
      const owner = randomUUID();
      const allowed = await db.runTransaction(async (tx) => {
        const active = (await tx.get(lock)).data();
        if (active?.completedOn === day || active?.until > now) return false;
        tx.set(lock, { owner, until: now + 600_000, completedOn: active?.completedOn ?? null });
        return true;
      });
      if (!allowed) return { state: 'already-run' };
      const sources = sourceCollectors();
      const results = await Promise.allSettled(newsSources.map(async id => {
        const ref = syncStatus.doc(id);
        const last = (await ref.get()).get('lastSuccessAt');
        const checkedAt = timestamp(now);
        const collect = sources[id];
        if (!collect) {
          await ref.set({ state: 'disabled', checkedAt, added: null }, { merge: true });
          return;
        }
        try {
          const items = await collect({ now, lastSuccessAt: Date.parse(last ?? '') });
          let added = 0;
          for (const item of items) if ((await add(item, 'system', now)).state === 'pending') added++;
          await ref.set({ state: added ? 'new' : 'no-new', checkedAt, lastSuccessAt: checkedAt, added }, { merge: true });
        } catch {
          await ref.set({ state: 'failed', checkedAt, added: null }, { merge: true });
        }
      }));
      await db.runTransaction(async tx => {
        const current = (await tx.get(lock)).data();
        if (current?.owner === owner) tx.update(lock, { until: 0, completedOn: results.every(row => row.status === 'fulfilled') ? day : null });
      });
      return { state: 'checked' };
    },
  };
}
