'use strict';
const {
  fail,
  id,
  text,
  iso,
  ownerRoot,
  deletionRef,
  assertActive,
  petView,
  recordView,
  reportView,
  vetView,
} = require('./care-data');
const {consultationPage} = require('./advice');
const {normalizeDailyRecord} = require('./daily-care');

function ownerPetView(doc) {
  const pet = petView(doc);
  return {
    ...pet,
    birthdayReminderEnabled: !!pet.birthday && doc.get('birthdayReminderEnabled') === true,
  };
}

async function scopedPage(ctx, key, cursor) {
  const limits = {pets: 50, records: 100, medications: 100, reports: 40};
  const view = {pets: ownerPetView, records: recordView, medications: recordView, reports: reportView}[
    key
  ];
  const coll = ownerRoot(ctx).collection(key === 'medications' ? 'records' : key);
  let query = key === 'pets' ? coll.orderBy('name') : coll.orderBy('at', 'desc');
  // The subtype's single-field index keeps ongoing medications discoverable
  // regardless of how many new food, water or activity records have arrived.
  if (key === 'medications') query = coll.where('reminderKind', '==', 'medication');
  if (cursor) {
    const after = await coll.doc(id(cursor)).get();
    if (!after.exists || (key === 'medications' && after.get('reminderKind') !== 'medication'))
      fail('invalid-argument', '다음 페이지 위치를 다시 확인해 주세요.');
    query = query.startAfter(after);
  }
  const snaps = await query.limit(limits[key] + 1).get();
  const docs = snaps.docs.slice(0, limits[key]);
  return {items: docs.map(view), nextCursor: snaps.size > limits[key] ? docs.at(-1).id : null};
}

async function snapshot(ctx) {
  const [pets, records, medications, reports, consultations, vets, ent] = await Promise.all([
    scopedPage(ctx, 'pets'),
    scopedPage(ctx, 'records'),
    scopedPage(ctx, 'medications'),
    scopedPage(ctx, 'reports'),
    consultationPage(ctx),
    ctx.db.collection('vets').where('verified', '==', true).limit(50).get(),
    ctx.db.collection('entitlements').doc(ctx.uid).get(),
  ]);
  const {publicEntitlements} = require('./commerce');
  return {
    pets: pets.items,
    records: [
      ...new Map([...records.items, ...medications.items].map((row) => [row.id, row])).values(),
    ].sort((a, b) => String(b.at ?? '').localeCompare(String(a.at ?? ''))),
    medications: medications.items,
    reports: reports.items,
    consultations,
    adviceEnabled: process.env.PSIG_ADVICE_ENABLED === 'true',
    cursors: {
      pets: pets.nextCursor,
      records: records.nextCursor,
      medications: medications.nextCursor,
      reports: reports.nextCursor,
    },
    vets: vets.docs.map(vetView),
    entitlements: publicEntitlements(ent.data() || {}),
    isVet: ctx.isVet,
  };
}

async function savePet(ctx, data) {
  const pet = {
    name: text(data.name, 50, '반려동물 이름'),
    species: data.species,
    breed: text(data.breed, 80, '품종', false),
  };
  if (!['dog', 'cat'].includes(pet.species))
    fail('invalid-argument', '강아지 또는 고양이를 선택해 주세요.');
  if (data.birthday) {
    const birth = iso(data.birthday, '생일').slice(0, 10);
    if (
      birth !== data.birthday.slice(0, 10) ||
      birth > new Date(Date.now() + 9 * 3600000).toISOString().slice(0, 10)
    ) {
      fail('invalid-argument', '생일을 확인해 주세요.');
    }
    pet.birthday = birth;
  }
  if (data.birthdayReminderEnabled !== undefined && typeof data.birthdayReminderEnabled !== 'boolean') {
    fail('invalid-argument', '생일 알림 설정을 확인해 주세요.');
  }
  const root = ownerRoot(ctx),
    pets = root.collection('pets');
  const ref = data.id
    ? pets.doc(id(data.id))
    : data.requestId
      ? pets.doc(id(data.requestId))
      : pets.doc();
  return ctx.db.runTransaction(async (tx) => {
    const [account, deletion, previous] = await tx.getAll(root, deletionRef(ctx), ref);
    assertActive(account, deletion);
    const next = {...pet};
    if (data.birthday === undefined && previous.get('birthday'))
      next.birthday = previous.get('birthday');
    next.birthdayReminderEnabled =
      !!next.birthday &&
      (data.birthdayReminderEnabled ?? previous.get('birthdayReminderEnabled') === true);
    tx.set(ref, next);
    return {id: ref.id, ...next};
  });
}

async function saveRecord(ctx, data) {
  const root = ownerRoot(ctx),
    coll = root.collection('records');
  const ref = data.id
    ? coll.doc(id(data.id))
    : data.requestId
      ? coll.doc(id(data.requestId))
      : coll.doc();
  const input = normalizeDailyRecord(data);
  const expectedDueAt = data.expectedDueAt == null ? null : iso(data.expectedDueAt, '기존 복약 일정');
  return ctx.db.runTransaction(async (tx) => {
    const [active, del, pet, prior] = await tx.getAll(
      root,
      deletionRef(ctx),
      root.collection('pets').doc(input.petId),
      ref,
    );
    assertActive(active, del);
    if (!pet.exists) fail('not-found', '내 반려동물을 선택해 주세요.');
    if (prior.exists && prior.get('petId') !== input.petId)
      fail('failed-precondition', '기록의 반려동물을 변경할 수 없습니다.');
    const previous = prior.data();
    if (
      expectedDueAt &&
      (previous?.reminderKind !== 'medication' ||
        input.reminderKind !== 'medication' ||
        Date.parse(previous.dueAt) !== Date.parse(expectedDueAt))
    ) {
      fail('failed-precondition', '복약 일정이 변경되었습니다. 새로고침한 뒤 다시 확인해 주세요.');
    }
    let row = {...input};
    // Older editors omit the subtype. Preserve a private medication instead
    // of converting its user-entered name into an ordinary shared reminder.
    if (previous?.reminderKind === 'medication' && !input.reminderKind) {
      if (input.type !== 'reminder')
        fail('failed-precondition', '복약 일정의 기록 종류를 변경할 수 없습니다.');
      row = normalizeDailyRecord({
        ...data,
        reminderKind: 'medication',
        notifyEnabled: previous.notifyEnabled ?? true,
      });
    }
    if (previous?.reminderKind === 'medication' && row.reminderKind === 'medication') {
      if (data.notifyEnabled === undefined) row.notifyEnabled = previous.notifyEnabled ?? true;
      if (previous.lastOccurrence != null) row.lastOccurrence = previous.lastOccurrence;
      const sameSchedule =
        Date.parse(previous.dueAt) === Date.parse(row.dueAt) &&
        previous.repeat?.unit === row.repeat?.unit &&
        (previous.repeat?.interval ?? 1) === (row.repeat?.interval ?? 1);
      if (!sameSchedule && !expectedDueAt) {
        fail('failed-precondition', '복약 일정이 변경되었습니다. 새로고침한 뒤 다시 확인해 주세요.');
      }
      if (sameSchedule) {
        for (const field of ['taskStatus', 'taskResolvedAt', 'repeatAnchorAt', 'careRevision']) {
          if (previous[field] != null) row[field] = previous[field];
        }
      }
    }
    tx.set(ref, row);
    return recordView({id: ref.id, data: () => row});
  });
}
async function workspaceAction(ctx, action, data) {
  switch (action) {
    case 'snapshot':
      return snapshot(ctx);
    case 'pet.save':
      return savePet(ctx, data);
    case 'record.save':
      return saveRecord(ctx, data);
    case 'pet.page':
      return scopedPage(ctx, 'pets', data.cursor);
    case 'record.page':
      return scopedPage(ctx, 'records', data.cursor);
    case 'medication.page':
      return scopedPage(ctx, 'medications', data.cursor);
    case 'report.page':
      return scopedPage(ctx, 'reports', data.cursor);
    case 'record.delete': {
      const root = ownerRoot(ctx);
      const ref = root.collection('records').doc(id(data.id));
      return ctx.db.runTransaction(async (tx) => {
        const [profile, deletion, previous] = await tx.getAll(root, deletionRef(ctx), ref);
        assertActive(profile, deletion);
        if (previous.exists) tx.delete(ref);
        return {deleted: true, petId: previous.exists ? (previous.get('petId') ?? null) : null};
      });
    }
    default:
      fail('not-found', '지원하지 않는 업무입니다.');
  }
}
module.exports = {workspaceAction};
