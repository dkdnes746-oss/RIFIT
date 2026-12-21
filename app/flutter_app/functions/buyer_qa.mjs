import { randomBytes } from 'node:crypto';

const fields = ['logistics', 'manufacturing', 'retail', 'contactCenter', 'facilities', 'healthcare'];
const topics = ['selection', 'operations', 'labor', 'transition'];
const states = ['all', 'waiting', 'answered'];
const fold = (value) => value.normalize('NFKC').toLowerCase().replace(/\s+/g, ' ').trim();

export function buyerQaHandler({ db, company, verifiedAccount, need, id, documentId, clock = Date.now }) {
  const questions = db.collection('rifitBuyerQaQuestions');

  function inputText(value, label, max, required = true) {
    const text = typeof value === 'string' ? value.trim().replaceAll('\r\n', '\n') : '';
    need((text.length > 0 || !required) && text.length <= max &&
      !/[\u0000-\u0008\u000B-\u001F\u007F]/.test(text),
      'invalid-argument', `${label}을(를) 확인해 주세요.`);
    return text;
  }

  function owns(row, { uid, org }) {
    return row?.ownerUid === uid && row.ownerOrgId === org.id;
  }

  function item(doc, scope) {
    const row = doc.data();
    return {
      id: doc.id, nickname: row.nickname, createdAt: row.createdAt,
      canEdit: owns(row, scope), version: row.version,
    };
  }

  function questionRow(doc, scope) {
    const { title, field, topic, replyCount } = doc.data();
    return { ...item(doc, scope), title, field, topic, replyCount };
  }

  async function page(ref, cursor, size, direction) {
    let query = ref.orderBy('createdAt', direction).orderBy(documentId, direction).limit(size + 1);
    if (cursor != null) {
      need(Number.isSafeInteger(cursor.createdAt) && cursor.createdAt >= 0,
        'invalid-argument', '목록 위치를 확인해 주세요.');
      query = query.startAfter(cursor.createdAt, id(cursor.id));
    }
    const { docs } = await query.get();
    const rows = docs.slice(0, size);
    const last = rows.at(-1);
    return { rows, next: docs.length > size ? { id: last.id, createdAt: last.get('createdAt') } : null };
  }

  function questionInput(body) {
    const { field, topic } = body;
    need(fields.includes(field) && topics.includes(topic),
      'invalid-argument', '업무 분야와 주제를 선택해 주세요.');
    return {
      field, topic,
      title: inputText(body.title, '제목', 90),
      situation: inputText(body.situation, '현장 상황', 1800),
      question: inputText(body.question, '궁금한 점', 1800),
    };
  }

  return async function handle(req) {
    verifiedAccount(req);
    need(req.data?.inspectionOrgId == null, 'permission-denied', 'This feature requires an active buyer workspace.');
    const scope = await company(req, 'buyer');
    const { uid, org } = scope;
    const body = req.data ?? {};
    const { action } = body;

    if (action === 'list') {
      const { field, topic, status = 'all' } = body;
      const q = fold(inputText(body.title, '검색어', 90, false));
      need((field == null || fields.includes(field)) && (topic == null || topics.includes(topic)) && states.includes(status),
        'invalid-argument', '검색 조건을 확인해 주세요.');
      const filtered = q || field != null || topic != null || status !== 'all';
      const { rows, next } = await page(questions, body.cursor, filtered ? 60 : 24, 'desc');
      return {
        rows: rows.map(doc => questionRow(doc, scope)).filter(row =>
          (!q || fold(row.title).includes(q)) && (field == null || row.field === field) &&
          (topic == null || row.topic === topic) &&
          (status === 'all' || (row.replyCount > 0) === (status === 'answered'))),
        next,
      };
    }

    const post = questions.doc(id(body.questionId));
    if (action === 'thread') {
      const snapshot = await post.get();
      const row = snapshot.data();
      need(row != null && !row.deleted, 'not-found', '질문을 찾을 수 없습니다.');
      const { rows, next } = await page(post.collection('replies'), body.cursor, 30, 'asc');
      return {
        question: { ...questionRow(snapshot, scope), situation: row.situation, question: row.question },
        replies: rows.map(doc => ({ ...item(doc, scope), text: doc.get('text') })),
        next,
      };
    }

    const replyAction = ['addReply', 'editReply', 'deleteReply'].includes(action);
    const adding = action === 'addQuestion' || action === 'addReply';
    const removing = action === 'deleteQuestion' || action === 'deleteReply';
    need(replyAction || ['addQuestion', 'editQuestion', 'deleteQuestion'].includes(action),
      'invalid-argument', '요청한 게시글 작업을 확인해 주세요.');
    const target = replyAction ? post.collection('replies').doc(id(body.replyId)) : post;
    const identity = org.collection('buyerQaIdentity').doc(uid);
    const member = org.collection('members').doc(uid);
    const now = clock();

    await db.runTransaction(async tx => {
      const [header, membership, parent, extra] = await tx.getAll(
        org, member, post, ...(replyAction ? [target] : []),
      );
      need(header.get('role') === 'buyer' && membership.exists &&
        (membership.get('status') ?? 'active') === 'active' &&
        ['admin', 'member'].includes(membership.get('access') ?? 'member'),
        'permission-denied', '사용기업 커뮤니티 작성 권한을 확인해 주세요.');
      if (replyAction) need(parent.exists && !parent.get('deleted'), 'not-found', '질문을 찾을 수 없습니다.');
      const current = (extra ?? parent).data();
      if (adding && current) {
        need(owns(current, scope) && !current.deleted, 'already-exists', '이미 사용된 글의 식별자입니다.');
        return;
      }
      if (!adding) {
        need(current != null, 'not-found', '수정할 글을 찾을 수 없습니다.');
        need(owns(current, scope), 'permission-denied', '작성자만 수정하거나 삭제할 수 있습니다.');
        if (removing && current.deleted) return;
        need(!current.deleted, 'not-found', '수정할 글을 찾을 수 없습니다.');
        need(Number.isSafeInteger(body.version) && body.version === current.version,
          'aborted', '다른 곳에서 변경된 글입니다. 다시 불러와 주세요.');
      }
      if (removing) {
        tx.set(target, { ownerUid: uid, ownerOrgId: org.id, deleted: true });
        if (replyAction) tx.update(post, { replyCount: Math.max(0, parent.get('replyCount') - 1) });
        return;
      }
      const changes = replyAction ? { text: inputText(body.text, '답변 내용', 1800) } : questionInput(body);
      if (adding) {
        const alias = await tx.get(identity);
        const nickname = alias.get('nickname') ?? `실무자-${randomBytes(5).toString('hex')}`;
        if (!alias.exists) tx.create(identity, { nickname });
        tx.create(target, {
          ...changes, ownerUid: uid, ownerOrgId: org.id, nickname, createdAt: now, version: 1,
          ...(replyAction ? {} : { replyCount: 0 }),
        });
        if (replyAction) tx.update(post, { replyCount: parent.get('replyCount') + 1 });
      } else {
        tx.update(target, { ...changes, version: current.version + 1 });
      }
    });

    return { id: target.id };
  };
}
