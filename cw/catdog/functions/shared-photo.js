'use strict';
const {execFile} = require('node:child_process');
const {mkdtemp, readFile, writeFile, rm} = require('node:fs/promises');
const {tmpdir} = require('node:os');
const {join} = require('node:path');
const {promisify} = require('node:util');
const {fail} = require('./care-data');

const limit = 300 * 1024;
function dimensions(input) {
  if (input[0] !== 255 || input[1] !== 216) return null;
  let i = 2;
  while (i + 9 < input.length && input[i++] === 255) {
    while (input[i] === 255) i++;
    const marker = input[i++],
      length = input.readUInt16BE(i);
    if (length < 2 || i + length > input.length || marker === 0xda) break;
    if ([0xc0, 0xc1, 0xc2].includes(marker) && length >= 8)
      return [input.readUInt16BE(i + 3), input.readUInt16BE(i + 5)];
    i += length;
  }
  return null;
}
async function normalizePhoto(encoded) {
  const invalid = () => fail('invalid-argument', '300KB 이하의 JPEG 사진 한 장을 선택해 주세요.');
  if (
    typeof encoded !== 'string' ||
    !encoded.length ||
    encoded.length > 4 * Math.ceil(limit / 3) ||
    !/^[a-zA-Z0-9+/]+={0,2}$/.test(encoded)
  )
    invalid();
  const input = Buffer.from(encoded, 'base64'),
    size = dimensions(input);
  if (
    input.length > limit ||
    !size ||
    size.some((n) => n <= 0 || n > 4096) ||
    size[0] * size[1] > 4_000_000
  )
    invalid();
  const folder = await mkdtemp(join(tmpdir(), 'psig-care-'));
  try {
    const src = join(folder, 'source.jpg'),
      dst = join(folder, 'photo.jpg');
    await writeFile(src, input);
    const binary = require('@ffmpeg-installer/ffmpeg').path;
    await promisify(execFile)(
      binary,
      [
        '-nostdin',
        '-hide_banner',
        '-loglevel',
        'error',
        '-threads',
        '1',
        '-max_alloc',
        '67108864',
        '-protocol_whitelist',
        'file,pipe',
        '-f',
        'image2',
        '-c:v',
        'mjpeg',
        '-i',
        src,
        '-map_metadata',
        '-1',
        '-frames:v',
        '1',
        '-an',
        '-sn',
        '-dn',
        '-vf',
        "scale='min(960,iw)':'min(960,ih)':force_original_aspect_ratio=decrease",
        '-q:v',
        '6',
        '-threads',
        '1',
        dst,
      ],
      {timeout: 7000, maxBuffer: 32768},
    );
    const photo = await readFile(dst);
    if (!photo.length || photo.length > limit) invalid();
    return photo;
  } catch {
    invalid();
  } finally {
    await rm(folder, {force: true, recursive: true});
  }
}
module.exports = {normalizePhoto};
