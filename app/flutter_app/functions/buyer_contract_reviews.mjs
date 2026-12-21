const fields = ['logistics', 'manufacturing', 'retail', 'contactCenter', 'facilities', 'healthcare'];
const reviewFields = [
  'supplierId', 'supplierName', 'externalSupplier', 'field', 'dispatch', 'work', 'startMonth', 'endMonth',
  'strengths', 'cautions', 'otherOpinion', 'intent', 'writtenAt',
];

function displayRow(id, row) {
  const anonymousLabel = row.authorIndustry ? row.authorIndustry + ' 사용기업' : '사용기업';
  return { id, ...Object.fromEntries(reviewFields.map((key) => [key, row[key] ?? null])),
    authorLabel: row.consent === true ? row.authorLabel : anonymousLabel };
}

export function buyerContractReviewHandler({ db, company, verifiedAccount, need, id, documentId, clock = Date.now }) {
  const published = db.collection('rifitContractReviewsPublished');
  const profiles = db.collection('rifitDartProfiles');
  const showroom = db.collection('rifitShowroomPublished');

  function entryText(value, label, max, required) {
    const text = typeof value === 'string' ? value.trim().replaceAll('\r\n', '\n') : '';
    need((text.length > 0 || !required) && text.length <= max && !/[\u0000-\u0008\u000B-\u001F\u007F]/.test(text),
      'invalid-argument', label + '을(를) 확인해 주세요.');
    return text;
  }

  function month(value, required) {
    const result = entryText(value, '계약기간', 7, required);
    need(!result || /^[1-9][0-9]{3}-(0[1-9]|1[0-2])$/.test(result),
      'invalid-argument', '계약기간은 YYYY-MM 형식으로 적어 주세요.');
    return result;
  }

  async function catalogPage(ref, cursor) {
    let query = ref.orderBy(documentId).limit(40);
    if (cursor != null) query = query.startAfter(id(cursor));
    const page = await query.get();
    return { docs: page.docs, next: page.size === 40 ? page.docs.at(-1).id : null };
  }

  return async function handle(req) {
    const { org, uid } = await company(req, 'buyer');
    const body = req.data ?? {};
    const own = org.collection('contractReviews');

    if (body.action === 'catalog') {
      const source = body.source === 'showroom' ? showroom : profiles.where('published', '==', true);
      const { docs, next } = await catalogPage(source, body.cursor);
      return { rows: docs.flatMap((doc) => {
        const name = doc.get(body.source === 'showroom' ? 'company' : 'name');
        return typeof name === 'string' && name.trim() ? [{ id: doc.id, name }] : [];
      }), next };
    }

    if (body.action === 'list' || body.action === 'mine') {
      const isMine = body.action === 'mine';
      let query = (isMine ? own : published).orderBy('writtenAt', 'desc').orderBy(documentId, 'desc').limit(40);
      if (body.cursor != null) {
        need(Number.isSafeInteger(body.cursor.writtenAt), 'invalid-argument', '목록 기준이 올바르지 않습니다.');
        query = query.startAfter(body.cursor.writtenAt, id(body.cursor.id));
      }
      const page = await query.get();
      return {
        rows: page.docs.flatMap((doc) => {
          const row = doc.data();
          if (!isMine && row.status !== 'published') return [];
          const view = displayRow(doc.id, row);
          return [isMine ? { ...view, status: row.status, consent: row.consent === true, version: row.version } : view];
        }),
        next: page.size < 40 ? null : { id: page.docs.at(-1).id, writtenAt: page.docs.at(-1).get('writtenAt') },
      };
    }

    const reviewId = id(body.reviewId);
    const ref = own.doc(reviewId);
    const version = body.version;
    need(Number.isSafeInteger(version) && version >= 0, 'invalid-argument', '후기 버전을 확인해 주세요.');
    need(['draft', 'submit', 'withdraw'].includes(body.action), 'invalid-argument', '후기 작업을 확인해 주세요.');
    verifiedAccount(req);

    const row = await db.runTransaction(async (tx) => {
      const [snapshot, header, member] = await tx.getAll(ref, org, org.collection('members').doc(uid));
      const data = header.data();
      need(data?.role === 'buyer' && member.exists && (member.get('status') ?? 'active') === 'active' &&
        ['admin', 'member'].includes(member.get('access') ?? 'member'),
      'permission-denied', '사용기업의 후기 작성 권한을 확인해 주세요.');
      const current = snapshot.data();
      need((current?.version ?? 0) === version, 'aborted', '후기가 변경되었습니다. 다시 불러와 주세요.');
      const publicRef = current?.publicId ? published.doc(current.publicId) : published.doc();
      if (body.action === 'withdraw') {
        need(current != null, 'not-found', '변경할 후기를 찾을 수 없습니다.');
        const next = { ...current, status: 'private', version: version + 1 };
        tx.set(ref, next);
        tx.delete(publicRef);
        return next;
      }

      const isSubmit = body.action === 'submit';
      const input = body.review ?? {};
      const supplierId = input.supplierId ? id(input.supplierId) : '';
      const externalSupplier = input.externalSupplier === true;
      need(!(supplierId && externalSupplier) && (supplierId || externalSupplier || !isSubmit),
        'invalid-argument', '이용한 공급기업을 선택하거나 직접 입력해 주세요.');
      need(!isSubmit || input.directUseConfirmed === true, 'invalid-argument', '우리 회사가 직접 이용한 업체인지 확인해 주세요.');
      if (supplierId) need(supplierId !== org.id, 'invalid-argument', '자기 회사의 후기는 작성할 수 없습니다.');
      const [profile, promotion] = supplierId
        ? await tx.getAll(profiles.doc(supplierId), showroom.doc(supplierId)) : [];
      let supplierName = profile?.get('published') === true ? profile.get('name') : promotion?.get('company');
      if (supplierId) {
        need(typeof supplierName === 'string' && supplierName.trim(), 'not-found', '선택할 수 있는 공급기업을 찾을 수 없습니다.');
      }
      if (externalSupplier) {
        supplierName = entryText(input.supplierName, '공급기업명', 120, true);
        const fold = (name) => name.normalize('NFKC').toLowerCase().replace(/\s+/g, '');
        need(supplierName.length >= 2 && !/\n/.test(supplierName) && fold(supplierName) !== fold(data.name ?? ''),
          'invalid-argument', '이용한 공급기업명을 확인해 주세요.');
      }
      const field = input.field ?? '';
      need(field === '' || fields.includes(field), 'invalid-argument', '업무 분야를 선택해 주세요.');
      const startMonth = month(input.startMonth, isSubmit);
      const endMonth = month(input.endMonth, isSubmit);
      need(!startMonth || !endMonth || startMonth <= endMonth, 'invalid-argument', '계약 종료월은 시작월 이후여야 합니다.');
      const consent = input.consent === true;
      const industry = typeof data.industry === 'string' ? data.industry.trim().slice(0, 40) : '';
      const authorLabel = consent ? data.name : industry ? industry + ' 사용기업' : '사용기업';
      const next = {
        supplierId, supplierName: supplierName ?? '', externalSupplier, field, startMonth, endMonth,
        intent: current?.intent ?? '',
        dispatch: input.dispatch === true,
        work: entryText(input.work, '맡긴 업무', 500, isSubmit),
        strengths: entryText(input.strengths, '장점', 1200, isSubmit),
        cautions: entryText(input.cautions, '단점', 1200, isSubmit),
        otherOpinion: entryText(input.otherOpinion, '기타 의견', 1200, false),
        directUseConfirmed: input.directUseConfirmed === true,
        authorLabel, authorIndustry: industry, consent, verified: false,
        version: version + 1, publicId: publicRef.id,
        writtenAt: clock(), status: isSubmit ? 'pending' : 'draft',
      };
      tx.set(ref, next);
      if (current?.publicId) tx.delete(publicRef);
      return next;
    });

    return { row: { ...displayRow(reviewId, row), status: row.status, consent: row.consent, version: row.version } };
  };
}
