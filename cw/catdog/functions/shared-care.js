'use strict';

const {FieldValue} = require('firebase-admin/firestore');
const {fail, id, text, iso, hash} = require('./care-data');
const {normalizePhoto} = require('./shared-photo');

const DAY = 86400000,
  FOREVER = 253402300799999;
const TYPES = ['food', 'water', 'stool', 'walk', 'activity', 'weight', 'note', 'reminder'];
const denied = () => fail('permission-denied', '이 돌봄에 접근할 권한이 없습니다.');
const stamp = (time) => new Date(time).toISOString();
const sessionRef = (db, key) => db.collection('careSessions').doc(id(key, '돌봄'));
const familyRef = (db, row, uid) =>
  db.doc('sharedFamilies/' + row.ownerId + '/pets/' + row.petId + '/members/' + uid);
const liveRef = (db, key) => db.collection('sharedLive').doc(key);
function notifyLive(tx, db, key) {
  tx.set(
    liveRef(db, key),
    {revision: FieldValue.increment(1), updatedAt: stamp(Date.now())},
    {merge: true},
  );
}
function lookup(db, tx) {
  const cache = new Map();
  return (ref) => {
    if (!cache.has(ref.path)) cache.set(ref.path, tx ? tx.get(ref) : ref.get());
    return cache.get(ref.path);
  };
}
function cleanPhone(value) {
  const stripped = typeof value === 'string' ? value.replace(/[\s()-]/g, '') : '';
  const phone = /^01[016789]\d{7,8}$/.test(stripped) ? '+82' + stripped.slice(1) : stripped;
  if (!/^\+[1-9]\d{7,14}$/.test(phone))
    fail('invalid-argument', '국가번호를 포함한 휴대전화 번호를 확인해 주세요.');
  return phone;
}
function ownPhone(ctx) {
  if (!ctx.auth?.token?.phone_number)
    fail('failed-precondition', '인증한 전화번호 계정으로 이용해 주세요.');
  return cleanPhone(ctx.auth.token.phone_number);
}
function chosenTypes(raw) {
  if (raw == null) return TYPES.filter((type) => !['note', 'reminder'].includes(type));
  if (
    !Array.isArray(raw) ||
    !raw.length ||
    raw.length > TYPES.length ||
    raw.some((type) => !TYPES.includes(type))
  )
    fail('invalid-argument', '공유할 기록 유형을 선택해 주세요.');
  return [...new Set(raw)].sort();
}
async function enabledHotel(ctx, key, read) {
  if (!key) return null;
  const doc = await read(ctx.db.collection('sharedHotels').doc(key));
  const hotel = doc.data();
  return hotel?.verified === true && hotel.active === true
    ? {id: key, name: hotel.name, region: hotel.region || '', address: hotel.address || ''}
    : null;
}
async function membership(ctx, read, uid = ctx.uid) {
  const doc = await read(ctx.db.collection('hotelStaff').doc(uid));
  const data = doc.data();
  if (
    !data ||
    data.verified !== true ||
    data.active !== true ||
    !['manager', 'staff'].includes(data.role)
  )
    return null;
  if (
    !(await enabledHotel(ctx, data.hotelId, read)) ||
    (await read(ctx.db.collection('psigDeletions').doc(uid))).exists
  )
    return null;
  return {id: uid, hotelId: data.hotelId, role: data.role, name: data.name || '호텔 직원'};
}
async function access(ctx, doc, read) {
  if (!doc.exists) denied();
  const row = doc.data(),
    key = doc.id,
    db = ctx.db,
    now = Date.now();
  if (
    (await read(db.collection('psigDeletions').doc(ctx.uid))).exists ||
    (await read(db.collection('psigDeletions').doc(row.ownerId))).exists
  )
    denied();
  const pendingExpired = row.status === 'pending' && now >= row.acceptBy;
  const terminal = ['closed', 'revoked'].includes(row.status);
  const status = terminal ? row.status : pendingExpired || now >= row.endsMs ? 'expired' : row.status;
  const within = status === 'active' && now >= row.startsMs && now < row.endsMs;
  let role = null,
    grant = null;
  if (row.ownerId === ctx.uid) role = 'owner';
  else if (row.kind === 'family') {
    if (row.memberId === ctx.uid) role = row.grantRole;
    else if (
      status === 'pending' &&
      ctx.auth?.token?.phone_number &&
      row.phoneHash === hash(cleanPhone(ctx.auth.token.phone_number))
    )
      role = row.grantRole;
  } else {
    const staff = await membership(ctx, read);
    if (staff?.hotelId === row.hotelId) {
      if (staff.role === 'manager') role = 'manager';
      else if (staff.id === row.staffId) role = 'staff';
    }
    if (!role && row.familyView === true) {
      const member = await read(familyRef(db, row, ctx.uid));
      if (member.exists && member.get('endsMs') > now) {
        const family = await read(sessionRef(db, member.get('sessionId')));
        if (family.exists && family.get('status') === 'active' && family.get('endsMs') > now) {
          role = 'family';
          grant = family.data();
        }
      }
    }
  }
  if (!role) denied();
  const canRead = role === 'owner' || (within && (row.kind !== 'family' || row.memberId === ctx.uid));
  const canWrite = within && ['owner', 'caregiver', 'manager', 'staff'].includes(role);
  return {
    row,
    role,
    status,
    canRead,
    canWrite,
    summary: {
      id: key,
      kind: row.kind,
      petId: row.petId,
      petName: row.petName,
      species: row.species,
      breed: row.breed,
      role,
      status,
      canRead,
      canWrite,
      types: grant ? row.types.filter((x) => grant.types.includes(x)) : row.types,
      sharePhotos: row.sharePhotos === true && (!grant || grant.sharePhotos === true),
      familyView: row.familyView === true,
      notifyUpdates: row.notifyUpdates === true,
      grantRole: row.grantRole || null,
      startsAt: stamp(row.startsMs),
      endsAt: row.endsMs === FOREVER ? null : stamp(row.endsMs),
      accessEndsAt:
        Math.min(row.endsMs, grant?.endsMs ?? FOREVER) === FOREVER
          ? null
          : stamp(Math.min(row.endsMs, grant?.endsMs ?? FOREVER)),
      expiresAt: stamp(row.acceptBy),
      createdAt: row.createdAt,
      hotelId: row.hotelId || null,
      hotelName: row.hotelName || null,
      staffId: ['owner', 'manager', 'staff'].includes(role) ? row.staffId || null : null,
      staffName: row.staffName || null,
      recipientHint: role === 'owner' ? row.recipientHint || null : null,
      instructions: canRead || role === 'manager' ? row.instructions || '' : '',
    },
  };
}
async function openSession(ctx, action, data) {
  const db = ctx.db,
    phone = ownPhone(ctx),
    petId = id(data.petId, '반려동물'),
    requestId = id(data.requestId, '요청 번호');
  if (data.consent !== true) fail('failed-precondition', '선택한 기록과 기간의 공유에 동의해 주세요.');
  const kind = action === 'shared.invite' ? 'family' : 'hotel';
  const now = Date.now(),
    types = chosenTypes(data.types),
    sharePhotos = data.sharePhotos === true;
  let extra = {},
    startsMs = now,
    endsMs = FOREVER;
  if (kind === 'family') {
    const recipient = cleanPhone(data.phone);
    if (recipient === phone || !['viewer', 'caregiver'].includes(data.role))
      fail('invalid-argument', '가족의 번호와 돌봄 역할을 확인해 주세요.');
    if (data.endsAt) endsMs = Date.parse(iso(data.endsAt, '종료'));
    if (endsMs <= now) fail('invalid-argument', '초대 종료일이 지났습니다.');
    extra = {
      grantRole: data.role,
      phoneHash: hash(recipient),
      recipientHint: '•••• ' + recipient.slice(-4),
    };
  } else {
    startsMs = Date.parse(iso(data.startsAt, '입실'));
    endsMs = Date.parse(iso(data.endsAt, '퇴실'));
    if (
      startsMs < now - DAY ||
      startsMs > now + 365 * DAY ||
      endsMs <= now ||
      endsMs <= startsMs ||
      endsMs - startsMs > 90 * DAY
    )
      fail('invalid-argument', '숙박 기간을 확인해 주세요. 최대 90일까지 신청할 수 있습니다.');
    extra = {
      hotelId: id(data.hotelId, '호텔'),
      instructions: text(data.instructions, 1200, '돌봄 전달 사항', false),
      familyView: data.familyView === true,
      notifyUpdates: data.notifyUpdates === true,
    };
  }
  const ref = sessionRef(db, hash(ctx.uid, kind, requestId));
  const signature = hash(
    kind,
    petId,
    types,
    sharePhotos,
    extra,
    kind === 'hotel' ? startsMs : 0,
    endsMs,
  );
  await db.runTransaction(async (tx) => {
    const read = lookup(db, tx);
    const [deleted, pet, prior] = await Promise.all([
      read(db.doc('psigDeletions/' + ctx.uid)),
      read(db.doc('users/' + ctx.uid + '/pets/' + petId)),
      read(ref),
    ]);
    if (deleted.exists || !pet.exists) denied();
    if (prior.exists) {
      if (prior.get('signature') !== signature)
        fail('already-exists', '같은 요청 번호가 이미 사용되었습니다.');
      return;
    }
    const hotel = kind === 'hotel' ? await enabledHotel(ctx, extra.hotelId, read) : null;
    if (kind === 'hotel' && !hotel) fail('failed-precondition', '확인된 호텔을 선택해 주세요.');
    const acceptBy = kind === 'hotel' ? endsMs : Math.min(now + 7 * DAY, endsMs);
    tx.create(ref, {
      kind,
      ownerId: ctx.uid,
      petId,
      petKey: hash(ctx.uid, petId),
      petName: pet.get('name'),
      species: pet.get('species'),
      breed: pet.get('breed') || '',
      createdAt: stamp(now),
      status: 'pending',
      startsMs,
      endsMs,
      acceptBy,
      types,
      sharePhotos,
      consentAt: stamp(now),
      signature,
      ...extra,
      ...(hotel ? {hotelName: hotel.name} : {}),
    });
    notifyLive(tx, db, ref.id);
  });
  return {session: (await access(ctx, await ref.get(), lookup(db))).summary};
}
async function changeSession(ctx, action, data) {
  const db = ctx.db,
    ref = sessionRef(db, data.id);
  let patch;
  await db.runTransaction(async (tx) => {
    const read = lookup(db, tx),
      doc = await read(ref);
    const {row, role, status} = await access(ctx, doc, read);
    const family = row.kind === 'family';
    if (action === 'shared.accept') {
      if ((family && !['viewer', 'caregiver'].includes(role)) || (!family && role !== 'manager'))
        denied();
      if (status === 'active') return;
      if (status !== 'pending') fail('failed-precondition', '수락할 수 있는 초대 또는 요청이 아닙니다.');
      if (family) {
        if (hash(ownPhone(ctx)) !== row.phoneHash) denied();
        const link = familyRef(db, row, ctx.uid),
          existing = await read(link);
        if (existing.exists && existing.get('endsMs') > Date.now())
          fail('already-exists', '이미 이 반려동물의 가족 구성원입니다.');
        tx.set(link, {sessionId: ref.id, endsMs: row.endsMs});
        patch = {memberId: ctx.uid, status: 'active', phoneHash: FieldValue.delete()};
      } else patch = {status: 'active'};
    } else if (action === 'shared.assign') {
      if (family || role !== 'manager' || !['pending', 'active'].includes(status)) denied();
      const staff = await membership(ctx, read, id(data.staffId, '담당 직원'));
      if (!staff || staff.hotelId !== row.hotelId)
        fail('failed-precondition', '이 호텔의 승인된 직원을 선택해 주세요.');
      patch = {staffId: staff.id, staffName: staff.name, status: 'active'};
    } else {
      const target = action === 'shared.close' ? 'closed' : 'revoked';
      if (
        (action === 'shared.close' && (family || !['owner', 'manager'].includes(role))) ||
        (action === 'shared.revoke' && (!family || !['owner', 'viewer', 'caregiver'].includes(role)))
      )
        denied();
      if (row.status === target) return;
      if (['revoked', 'closed'].includes(row.status))
        fail('failed-precondition', '이미 종료한 돌봄입니다.');
      if (family && row.memberId) {
        const link = familyRef(db, row, row.memberId),
          other = await read(link);
        if (other.get('sessionId') === ref.id) tx.delete(link);
      }
      patch = {status: target, closedAt: stamp(Date.now())};
      // Until acceptance the hash identifies the recipient for a pending invite.
      if (row.phoneHash) patch.phoneHash = FieldValue.delete();
    }
    tx.update(ref, patch);
    notifyLive(tx, db, ref.id);
  });
  const updated = await ref.get();
  if (action === 'shared.revoke' && updated.get('kind') === 'family') {
    await notifySharedCare({...ctx, uid: updated.get('ownerId')}, updated.get('petId'), ref.id);
  }
  try {
    return {session: (await access(ctx, updated, lookup(db))).summary};
  } catch (e) {
    if (e.code === 'permission-denied')
      return {session: {id: ref.id, status: updated.get('status'), canRead: false, canWrite: false}};
    throw e;
  }
}

async function snapshot(ctx) {
  const db = ctx.db,
    read = lookup(db),
    coll = db.collection('careSessions');
  if ((await read(db.doc('psigDeletions/' + ctx.uid))).exists) denied();
  const staff = await membership(ctx, read);
  const queries = [coll.where('ownerId', '==', ctx.uid), coll.where('memberId', '==', ctx.uid)];
  if (ctx.auth?.token?.phone_number) queries.push(coll.where('phoneHash', '==', hash(ownPhone(ctx))));
  if (staff)
    queries.push(
      staff.role === 'manager'
        ? coll.where('hotelId', '==', staff.hotelId)
        : coll.where('staffId', '==', ctx.uid),
    );
  const [pages, hotels, employees] = await Promise.all([
    Promise.all(queries.map((q) => q.orderBy('createdAt', 'desc').limit(60).get())),
    db
      .collection('sharedHotels')
      .where('verified', '==', true)
      .where('active', '==', true)
      .limit(60)
      .get(),
    staff?.role === 'manager'
      ? db.collection('hotelStaff').where('hotelId', '==', staff.hotelId).limit(150).get()
      : null,
  ]);
  const related = pages[1].docs.filter(
    (d) => d.get('status') === 'active' && d.get('endsMs') > Date.now(),
  );
  const keys = [...new Set(related.map((d) => d.get('petKey')))];
  for (let i = 0; i < keys.length; i += 30)
    pages.push(
      await coll
        .where('petKey', 'in', keys.slice(i, i + 30))
        .where('familyView', '==', true)
        .orderBy('createdAt', 'desc')
        .limit(60)
        .get(),
    );
  const unique = new Map(pages.flatMap((page) => page.docs.map((d) => [d.id, d])));
  const sessions = await Promise.all(
    [...unique.values()].map(async (doc) => {
      try {
        const scope = await access(ctx, doc, read);
        if (scope.role !== 'owner' && ['revoked', 'closed', 'expired'].includes(scope.status))
          return null;
        if (scope.role === 'family' && !scope.canRead) return null;
        return scope.summary;
      } catch (e) {
        if (e.code === 'permission-denied') return null;
        throw e;
      }
    }),
  );
  return {
    sessions: sessions.filter(Boolean).sort((a, b) => b.createdAt.localeCompare(a.createdAt)),
    hotels: hotels.docs.map((d) => ({
      id: d.id,
      name: d.get('name'),
      region: d.get('region') || '',
      address: d.get('address') || '',
    })),
    staff: (employees?.docs || [])
      .filter(
        (d) =>
          d.get('verified') === true &&
          d.get('active') === true &&
          ['manager', 'staff'].includes(d.get('role')),
      )
      .map((d) => ({id: d.id, name: d.get('name') || '호텔 직원'})),
    hotelId: staff?.hotelId || null,
    hotelRole: staff?.role || null,
  };
}
function entryView(doc, scope) {
  const row = doc.data();
  return {
    id: doc.id,
    type: row.type,
    note: row.note || '',
    value: row.value ?? null,
    at: row.at,
    ...(row.type === 'reminder' && scope.row.kind === 'family'
      ? {
          dueAt: row.dueAt || null,
          taskStatus: row.taskStatus || null,
          lastOccurrence: row.lastOccurrence
            ? {
                dueAt: row.lastOccurrence.dueAt,
                status: row.lastOccurrence.status,
                resolvedAt: row.lastOccurrence.resolvedAt,
                actorName: row.lastOccurrence.actorName || '보호자',
              }
            : null,
        }
      : {}),
    authorRole: row.authorRole || 'owner',
    authorName: row.authorName || '보호자',
    photoId:
      scope.summary.sharePhotos && row.hasPhoto === true && row.careSessionId === scope.summary.id
        ? doc.id
        : null,
  };
}
async function listEntries(ctx, data) {
  const db = ctx.db,
    ref = sessionRef(db, data.id);
  return db.runTransaction(
    async (tx) => {
      const read = lookup(db, tx);
      const scope = await access(ctx, await read(ref), read);
      if (!scope.canRead) denied();
      const {row, summary} = scope,
        types = summary.types;
      if (!types.length) return {entries: [], session: summary};
      const query =
        row.kind === 'hotel'
          ? ref.collection('entries').where('type', 'in', types)
          : db
              .collection('users')
              .doc(row.ownerId)
              .collection('records')
              .where('petId', '==', row.petId)
              .where('type', 'in', types);
      const page = await tx.get(query.orderBy('at', 'desc').limit(100));
      const visible=page.docs.filter(doc=>doc.get('reminderKind')!=='medication');
      return {session:summary,entries:visible.map(doc=>entryView(doc,scope))};
    },
    {readOnly: true},
  );
}
async function addEntry(ctx, data) {
  const db = ctx.db,
    ref = sessionRef(db, data.id),
    requestId = id(data.requestId, '요청 번호');
  const type = data.type,
    note = text(data.note, 1200, '돌봄 기록', false);
  let value = null;
  if (data.value != null && data.value !== '') {
    if (
      typeof data.value !== 'number' ||
      !Number.isFinite(data.value) ||
      data.value < 0 ||
      data.value > (type === 'walk' ? 1440 : 1000000)
    )
      fail('invalid-argument', '입력한 수치를 확인해 주세요.');
    value = data.value;
  }
  if (!note && value == null && !data.photoBase64)
    fail('invalid-argument', '돌봄 내용 또는 수치를 입력해 주세요.');
  if (!TYPES.includes(type)) fail('invalid-argument', '기록 유형을 선택해 주세요.');
  const key = hash(ref.id, ctx.uid, requestId),
    item = ref.collection('entries').doc(key);
  const check = (scope) => {
    if (
      !scope.canWrite ||
      !scope.summary.types.includes(type) ||
      (data.photoBase64 && !scope.summary.sharePhotos)
    )
      denied();
  };
  const initial = await access(ctx, await ref.get(), lookup(db));
  check(initial);
  if (
    data.photoBase64 != null &&
    (typeof data.photoBase64 !== 'string' || data.photoBase64.length > 410000)
  )
    fail('invalid-argument', '첨부 사진이 너무 큽니다.');
  const signature = hash(type, note, value, data.photoBase64 || null);
  const prior = await item.get();
  if (prior.exists) {
    if (prior.get('signature') !== signature)
      fail('already-exists', '같은 요청 번호가 이미 사용되었습니다.');
    return {entry: entryView(prior, initial)};
  }
  const image = data.photoBase64 ? await normalizePhoto(data.photoBase64) : null;
  const committed = await db.runTransaction(async (tx) => {
    const read = lookup(db, tx),
      doc = await read(ref);
    const scope = await access(ctx, doc, read);
    check(scope);
    const previous = await read(item);
    if (previous.exists) {
      if (previous.get('signature') !== signature)
        fail('already-exists', '같은 요청 번호가 이미 사용되었습니다.');
      return false;
    }
    const author =
      scope.role === 'owner'
        ? '보호자'
        : scope.role === 'caregiver'
          ? '가족 돌봄자'
          : (await membership(ctx, read))?.name || '호텔 직원';
    const entry = {
      type,
      note,
      value,
      at: stamp(Date.now()),
      authorRole: scope.role,
      authorName: author,
      hasPhoto: !!image,
      careSessionId: ref.id,
      signature,
    };
    tx.create(item, entry);
    if (image) tx.create(ref.collection('photos').doc(key), {bytes: image});
    if (scope.row.kind === 'family') {
      // Daily measurements belong to the pet's owner. Private attachments stay
      // in the grant that received them and are never copied to the record.
      tx.set(db.doc('users/' + scope.row.ownerId + '/records/' + key), {
        petId: scope.row.petId,
        type,
        note,
        at: entry.at,
        ...(value == null ? {} : {value}),
        authorRole: entry.authorRole,
        authorName: author,
        careSessionId: ref.id,
        hasPhoto: !!image,
      });
    }
    if (scope.row.kind === 'hotel') notifyLive(tx, db, ref.id);
    return true;
  });
  if (
    committed &&
    initial.row.kind === 'hotel' &&
    initial.role !== 'owner' &&
    initial.row.notifyUpdates === true &&
    (image || type === 'note')
  ) {
    try {
      await require('./psig-account').notify(ctx, initial.row.ownerId);
    } catch {
      /* Already in the shared timeline. */
    }
  }
  const last = await access(ctx, await ref.get(), lookup(db));
  if (!last.canRead) denied();
  return {entry: entryView(await item.get(), last)};
}
async function completeTask(ctx, data) {
  const db = ctx.db,
    session = sessionRef(db, data.id),
    recordId = id(data.recordId, '일정'),
    dueAt = iso(data.dueAt, '예정');
  const requestId = id(data.requestId, '요청 번호');
  return db.runTransaction(async (tx) => {
    const read = lookup(db, tx);
    const scope = await access(ctx, await read(session), read),
      row = scope.row;
    if (row.kind !== 'family' || !scope.canWrite || !scope.summary.types.includes('reminder')) denied();
    const ref = db.doc('users/' + row.ownerId + '/records/' + recordId);
    const doc = await read(ref),
      current = doc.data();
    if (!current || current.petId !== row.petId || current.type !== 'reminder' || current.reminderKind === 'medication') denied();
    const receipt = session.collection('taskActions').doc(hash(ctx.uid, requestId));
    const prior = await read(receipt),
      signature = hash(recordId, dueAt);
    if (prior.exists) {
      if (prior.get('signature') !== signature)
        fail('already-exists', '요청 번호를 다시 확인해 주세요.');
      return {entry: entryView(doc, scope), replayed: true};
    }
    if (current.lastOccurrence?.dueAt === dueAt && current.lastOccurrence.status === 'done')
      return {entry: entryView(doc, scope), replayed: true};
    if (current.taskStatus || Date.parse(current.dueAt) !== Date.parse(dueAt))
      fail('failed-precondition', '일정이 변경되었습니다. 새로고침해 주세요.');
    const next = require('./daily-care').advanceOccurrence(current, dueAt, 'done', new Date());
    next.lastOccurrence.actorName = scope.role === 'owner' ? '보호자' : '가족 돌봄자';
    next.careRevision = receipt.id;
    tx.set(ref, next);
    tx.set(receipt, {signature});
    return {entry: entryView({id: recordId, data: () => next}, scope), replayed: false};
  });
}
async function readPhoto(ctx, data) {
  const db = ctx.db,
    ref = sessionRef(db, data.id),
    key = id(data.photoId, '사진');
  return db.runTransaction(async (tx) => {
    const read = lookup(db, tx),
      scope = await access(ctx, await read(ref), read);
    if (!scope.canRead || !scope.summary.sharePhotos) denied();
    const item = await read(ref.collection('entries').doc(key));
    if (!item.exists || item.get('hasPhoto') !== true || !scope.summary.types.includes(item.get('type')))
      denied();
    if (scope.row.kind === 'family') {
      const live = await read(db.doc('users/' + scope.row.ownerId + '/records/' + key));
      if (
        !live.exists ||
        live.get('reminderKind')==='medication' ||
        live.get('careSessionId') !== ref.id ||
        live.get('hasPhoto') !== true ||
        !scope.summary.types.includes(live.get('type'))
      )
        denied();
    }
    const photo = await read(ref.collection('photos').doc(key));
    if (!photo.exists) fail('not-found', '사진을 찾을 수 없습니다.');
    return {base64: photo.get('bytes').toString('base64'), contentType: 'image/jpeg'};
  });
}
async function notifySharedCare(ctx, petId, except = null) {
  if (!petId) return;
  const query = ctx.db
    .collection('careSessions')
    .where('petKey', '==', hash(ctx.uid, petId))
    .where('status', '==', 'active');
  let after = null;
  for (;;) {
    const page = await ctx.db.runTransaction(async (tx) => {
      const deletion = await tx.get(ctx.db.doc('psigDeletions/' + ctx.uid));
      if (deletion.exists) return null;
      const result = await tx.get((after ? query.startAfter(after) : query).limit(200));
      const now = Date.now();
      for (const doc of result.docs) {
        if (doc.id !== except && doc.get('endsMs') > now && doc.get('startsMs') <= now) {
          tx.update(liveRef(ctx.db, doc.id), {revision: FieldValue.increment(1), updatedAt: stamp(now)});
        }
      }
      return result;
    });
    if (!page || page.size < 200) return;
    after = page.docs.at(-1);
  }
}
async function deletePages(query, remove) {
  for (;;) {
    const page = await query.limit(100).get();
    if (page.empty) return;
    for (const doc of page.docs) await remove(doc);
  }
}
async function removeSharedCare(ctx) {
  const {db, uid} = ctx,
    coll = db.collection('careSessions');
  await deletePages(coll.where('ownerId', '==', uid), async (doc) => {
    const row = doc.data();
    if (row.memberId) await familyRef(db, row, row.memberId).delete();
    for (const child of ['entries', 'photos', 'taskActions'])
      await deletePages(doc.ref.collection(child).select(), (d) => d.ref.delete());
    const batch = db.batch();
    batch.delete(liveRef(db, doc.id));
    batch.delete(doc.ref);
    await batch.commit();
  });
  await deletePages(coll.where('memberId', '==', uid), async (doc) => {
    const b = db.batch();
    b.delete(familyRef(db, doc.data(), uid));
    b.update(doc.ref, {
      memberId: FieldValue.delete(),
      recipientHint: FieldValue.delete(),
      status: 'revoked',
      closedAt: stamp(Date.now()),
    });
    notifyLive(b, db, doc.id);
    await b.commit();
  });
  await deletePages(coll.where('staffId', '==', uid), async (doc) => {
    const b = db.batch();
    b.update(doc.ref, {staffId: FieldValue.delete(), staffName: FieldValue.delete()});
    notifyLive(b, db, doc.id);
    await b.commit();
  });
  await db.doc('hotelStaff/' + uid).delete();
}
async function sharedCareAction(ctx, action, data = {}) {
  if (action === 'shared.snapshot') return snapshot(ctx);
  if (['shared.invite', 'shared.requestStay'].includes(action)) return openSession(ctx, action, data);
  if (['shared.assign', 'shared.accept', 'shared.close', 'shared.revoke'].includes(action))
    return changeSession(ctx, action, data);
  if (action === 'shared.entries') return listEntries(ctx, data);
  if (action === 'shared.completeTask') return completeTask(ctx, data);
  if (action === 'shared.photo') return readPhoto(ctx, data);
  if (action === 'shared.addEntry') return addEntry(ctx, data);
  fail('invalid-argument', '지원하지 않는 돌봄 요청입니다.');
}
module.exports = {sharedCareAction, removeSharedCare, notifySharedCare};
