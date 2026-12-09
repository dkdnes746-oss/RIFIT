'use strict';

const {createHash} = require('node:crypto');
const {HttpsError} = require('firebase-functions/v2/https');
function fail(code, message) {
  throw new HttpsError(code, message);
}
function id(value, label = '식별자') {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(value))
    fail('invalid-argument', label + '를 확인해 주세요.');
  return value;
}
function text(value, limit, label, required = true) {
  if (value == null && !required) return '';
  if (typeof value !== 'string' || value.length > limit || (required && !value.trim())) {
    fail('invalid-argument', label + ' 입력값을 확인해 주세요.');
  }
  return value.trim();
}
function iso(value, label) {
  if (
    typeof value !== 'string' ||
    !/^\d{4}-\d{2}-\d{2}(?:T|$)/.test(value) ||
    !Number.isFinite(Date.parse(value))
  ) {
    fail('invalid-argument', label + ' 날짜를 확인해 주세요.');
  }
  const datePart = value.slice(0, 10);
  if (new Date(datePart + 'T00:00:00Z').toISOString().slice(0, 10) !== datePart) {
    fail('invalid-argument', label + ' 날짜를 확인해 주세요.');
  }
  return new Date(value).toISOString();
}
function hash(...parts) {
  return createHash('sha256').update(JSON.stringify(parts)).digest('hex');
}
function ownerRoot(ctx) {
  return ctx.db.collection('users').doc(ctx.uid);
}
function deletionRef(ctx) {
  return ctx.db.collection('psigDeletions').doc(ctx.uid);
}
function assertActive(snap, deletion) {
  if (deletion?.exists || snap.get('deleting') === true)
    fail('failed-precondition', '계정 삭제를 처리하고 있습니다.');
}
function sliceData(data, fields) {
  return Object.fromEntries(
    fields.filter((key) => data[key] !== undefined).map((key) => [key, data[key]]),
  );
}
function petView(snap) {
  return {id: snap.id, ...sliceData(snap.data(), ['name', 'species', 'breed', 'birthday'])};
}
function recordView(snap) {
  return {id: snap.id, ...sliceData(snap.data(), ['petId', 'type', 'note', 'value', 'at', 'dueAt', 'repeat', 'reminderKind', 'notifyEnabled', 'taskStatus', 'taskResolvedAt', 'lastOccurrence', 'repeatAnchorAt'])};
}
function reportView(snap) {
  return {
    id: snap.id,
    ...sliceData(snap.data(), [
      'petId',
      'kind',
      'observations',
      'followUp',
      'nextAction',
      'status',
      'at',
    ]),
  };
}
function vetView(snap) {
  const data = snap.data();
  const hours =
    Number.isInteger(data.expectedHours) && data.expectedHours > 0 && data.expectedHours <= 168
      ? data.expectedHours
      : 24;
  return {
    id: snap.id,
    name: data.name || '',
    clinic: data.clinic || '',
    expectedHours: hours,
    available: data.available === true,
  };
}

module.exports = {
  fail,
  id,
  text,
  iso,
  hash,
  ownerRoot,
  deletionRef,
  assertActive,
  sliceData,
  petView,
  recordView,
  reportView,
  vetView,
};
