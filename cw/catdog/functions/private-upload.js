'use strict';

const {randomUUID} = require('node:crypto');
const {fail, ownerRoot, deletionRef, assertActive} = require('./care-data');

const mediaTypes = Object.freeze({
  mp4: 'video/mp4',
  mov: 'video/quicktime',
  m4v: 'video/x-m4v',
  webm: 'video/webm',
});
const lifetimeMs = 10 * 60 * 1000;
const maxBytes = 25 * 1024 * 1024;

async function prepareUpload(ctx, data) {
  const size = data.size,
    extension = data.extension;
  if (typeof extension !== 'string' || !Object.hasOwn(mediaTypes, extension)) {
    fail('invalid-argument', '지원하는 동영상 형식을 선택해 주세요.');
  }
  if (!Number.isSafeInteger(size) || size < 1 || size > maxBytes) {
    fail('invalid-argument', '동영상 크기는 1바이트 이상, 25MB 이하여야 합니다.');
  }
  const user = ownerRoot(ctx);
  const start = Date.now(),
    day = new Date(start).toISOString().slice(0, 10);
  const path = 'users/' + ctx.uid + '/videos/' + randomUUID() + '.' + extension;
  // Reserve before signing. A valid account cannot mint unlimited large writes.
  await ctx.db.runTransaction(async (tx) => {
    const [prior, deletion] = await tx.getAll(user, deletionRef(ctx));
    assertActive(prior, deletion);
    const count = prior.get('uploadDay') === day ? prior.get('uploadCount') || 0 : 0;
    if (count >= 24)
      fail(
        'resource-exhausted',
        '오늘 영상 업로드 준비 횟수를 모두 사용했습니다. 내일 다시 시도해 주세요.',
      );
    tx.set(user, {uploadDay: day, uploadCount: count + 1}, {merge: true});
  });
  const type = mediaTypes[extension],
    expires = start + lifetimeMs;
  const headers = {'content-length': String(size), 'x-goog-if-generation-match': '0'};
  try {
    // GCS XML uploads do not issue Firebase download tokens. A caller can PUT
    // exactly this declared size and MIME type to one previously unused object.
    const [url] = await ctx.bucket.file(path).getSignedUrl({
      version: 'v4',
      host: 'https://storage.googleapis.com',
      action: 'write',
      expires,
      contentType: type,
      extensionHeaders: headers,
    });
    return {
      url,
      path,
      headers: {'Content-Type': type, 'Content-Length': String(size), 'x-goog-if-generation-match': '0'},
      expiresAt: new Date(expires).toISOString(),
    };
  } catch {
    // Release a failed signing attempt without recreating an account in deletion.
    await ctx.db.runTransaction(async (tx) => {
      const [account, deletion] = await tx.getAll(user, deletionRef(ctx));
      if (!deletion.exists && account.get('uploadDay') === day && account.get('uploadCount') > 0) {
        tx.update(user, {uploadCount: account.get('uploadCount') - 1});
      }
    });
    fail('unavailable', '영상 업로드를 준비하지 못했습니다. 잠시 후 다시 시도해 주세요.');
  }
}
module.exports = {prepareUpload};
