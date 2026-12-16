import { createHash, randomUUID } from 'node:crypto';

const fields = ['logistics', 'manufacturing', 'retail', 'contactCenter', 'facilities', 'healthcare'];
const maxVideo = 6 * 1024 * 1024;
const maxCaptions = 32 * 1024;

export function companyShowroomHandlers({ db, bucket, company, need, id, text, documentId }) {
  const published = db.collection('rifitShowroomPublished');

  function validateVideo(value) {
    need(typeof value === 'string' && value.length <= Math.ceil(maxVideo / 3) * 4 &&
      /^[A-Za-z0-9+/]+={0,2}$/.test(value), 'invalid-argument', '6MB 이하의 MP4 파일을 선택하세요.');
    const bytes = Buffer.from(value, 'base64');
    need(bytes.length >= 24 && bytes.length <= maxVideo && bytes.toString('ascii', 4, 8) === 'ftyp' &&
      bytes.includes(Buffer.from('moov')), 'invalid-argument', '재생 가능한 MP4 형식인지 확인하세요.');
    return bytes;
  }

  function validateCaptions(value) {
    const captions = typeof value === 'string' ? value.trim().replaceAll('\r\n', '\n') : '';
    const [header, ...cues] = captions.split(/\n[ \t]*\n/);
    const timing = /^(?:\d{2,}:)?[0-5]\d:[0-5]\d\.\d{3} +--> +(?:\d{2,}:)?[0-5]\d:[0-5]\d\.\d{3}$/;
    need(Buffer.byteLength(captions) <= maxCaptions && header === 'WEBVTT' &&
      /[가-힣]/.test(captions) && cues.length > 0 && cues.every((cue) => {
        const lines = cue.split('\n');
        const timingIndex = timing.test(lines[0]) ? 0 : 1;
        return timing.test(lines[timingIndex] ?? '') && lines.length > timingIndex + 1 &&
          !/[<>\u0000]/.test(lines.slice(timingIndex + 1).join('\n'));
      }),
    'invalid-argument', '한글 자막이 포함된 일반 텍스트 WebVTT 파일을 첨부하세요.');
    return captions + '\n';
  }

  function publicCard(companyId, row) {
    return {
      companyId, company: row.company, field: row.field, summary: row.summary,
      revision: row.revision, kind: row.kind, slides: row.slides ?? [],
    };
  }

  async function supplier(req) {
    const { org, data, uid, admin } = await company(req, 'vendor');
    const draftRef = org.collection('showroom').doc('draft');
    const publishedRef = published.doc(org.id);
    const input = req.data ?? {};
    const action = input.action;
    if (action === 'read') {
      const [draft, current] = await db.getAll(draftRef, publishedRef);
      return {
        draft: draft.exists ? publicCard(org.id, draft.data()) : null,
        publishedRevision: current.get('revision') ?? null,
      };
    }
    if (action === 'video') {
      const draft = (await draftRef.get()).data();
      return videoFor(draft, input.revision);
    }

    need(admin, 'permission-denied', '회사 관리자가 홍보 초안을 편집하고 게시할 수 있습니다.');
    need(['save', 'publish', 'withdraw'].includes(action), 'invalid-argument', '요청 작업을 확인하세요.');
    const before = (await draftRef.get()).data();
    let changes;
    if (action === 'save') {
      need((before?.revision ?? null) === (input.revision ?? null), 'failed-precondition', '초안이 바뀌었습니다. 다시 불러오세요.');
      need(fields.includes(input.field), 'invalid-argument', '업무 분야를 선택하세요.');
      changes = {
        company: data.name, field: input.field, summary: text(input.summary, 240, '공개 기업 소개'),
        revision: randomUUID(), kind: input.kind,
      };
      if (input.kind === 'slides') {
        need(Array.isArray(input.slides) && input.slides.length >= 1 && input.slides.length <= 5,
          'invalid-argument', '소개 슬라이드는 1~5장까지 작성할 수 있습니다.');
        changes.slides = input.slides.map((slide) => ({
          title: text(slide?.title, 70, '슬라이드 제목'), body: text(slide?.body, 300, '슬라이드 내용'),
        }));
      } else {
        need(input.kind === 'video', 'invalid-argument', '영상 또는 소개 슬라이드를 선택하세요.');
        if (input.video != null) {
          const bytes = validateVideo(input.video);
          changes.captions = validateCaptions(input.captions);
          const hash = createHash('sha256').update(bytes).digest('hex');
          changes.videoPath = `showroom/${org.id}/${hash}.mp4`;
          await bucket().file(changes.videoPath).save(bytes, {
            resumable: false, contentType: 'video/mp4', metadata: { cacheControl: 'private, no-store' },
            preconditionOpts: { ifGenerationMatch: 0 },
          }).catch((failure) => { if (Number(failure.code) !== 412) throw failure; });
        } else {
          need(before?.kind === 'video' && before.videoPath && before.captions, 'invalid-argument', 'MP4 영상과 한글 자막을 첨부하세요.');
          changes.videoPath = before.videoPath;
          changes.captions = before.captions;
        }
      }
    }

    return db.runTransaction(async (tx) => {
      const [header, membership, draft, current] = await tx.getAll(org, org.collection('members').doc(uid), draftRef, publishedRef);
      need(header.get('role') === 'vendor' && membership.exists &&
        (membership.get('status') ?? 'active') === 'active' && membership.get('access') === 'admin',
      'permission-denied', '회사 관리자가 홍보물을 변경할 수 있습니다.');
      if (action === 'withdraw') {
        need(current.get('revision') === input.revision && current.exists,
          'failed-precondition', '게시본이 바뀌었습니다. 다시 불러오세요.');
        tx.delete(publishedRef);
        return { draft: draft.exists ? publicCard(org.id, draft.data()) : null, publishedRevision: null };
      }
      need((draft.get('revision') ?? null) === (input.revision ?? null),
        'failed-precondition', '초안이 바뀌었습니다. 다시 불러오세요.');
      if (action === 'publish') {
        need(draft.exists && input.confirmed === true, 'failed-precondition', '공개 미리보기를 확인한 뒤 게시하세요.');
        const snapshot = { ...draft.data(), company: header.get('name') };
        tx.set(publishedRef, snapshot);
        return { draft: publicCard(org.id, snapshot), publishedRevision: snapshot.revision };
      }
      changes.company = header.get('name');
      tx.set(draftRef, changes);
      return { draft: publicCard(org.id, changes), publishedRevision: current.get('revision') ?? null };
    });
  }

  async function videoFor(row, revision) {
    need(row?.kind === 'video' && row.revision === revision && row.videoPath,
      'not-found', '열 수 있는 영상이 없습니다. 홍보관을 다시 불러오세요.');
    const [bytes] = await bucket().file(row.videoPath).download();
    return { video: bytes.toString('base64'), captions: row.captions };
  }

  async function buyer(req) {
    await company(req, 'buyer');
    const data = req.data ?? {};
    if (data.action === 'video') {
      const snapshot = await published.doc(id(data.companyId)).get();
      return videoFor(snapshot.data(), data.revision);
    }
    need(data.action === 'list', 'invalid-argument', '요청 작업을 확인하세요.');
    let query = published.orderBy(documentId).limit(30);
    if (data.cursor != null) query = query.startAfter(id(data.cursor));
    const { docs } = await query.get();
    return {
      cards: docs.map((doc) => publicCard(doc.id, doc.data())),
      next: docs.length === 30 ? docs.at(-1).id : null,
    };
  }

  return { supplier, buyer };
}
