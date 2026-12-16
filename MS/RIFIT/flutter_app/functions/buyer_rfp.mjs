import { randomUUID } from 'node:crypto';

import { digest, pdfLimit } from './contract.mjs';

const mime = {
  pdf: 'application/pdf',
  docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
};
const maxFiles = 40;
const fileId = (value) => typeof value === 'string' && /^[0-9a-f]{32}$/.test(value);

function officeParts(bytes) {
  const names = new Set();
  const minimum = Math.max(0, bytes.length - 22 - 65535);
  for (let end = bytes.length - 22; end >= minimum; end--) {
    if (bytes.readUInt32LE(end) !== 0x06054b50 ||
        end + 22 + bytes.readUInt16LE(end + 20) !== bytes.length) continue;
    if (bytes.readUInt16LE(end + 4) || bytes.readUInt16LE(end + 6)) return names;
    const count = bytes.readUInt16LE(end + 10);
    const size = bytes.readUInt32LE(end + 12);
    let next = bytes.readUInt32LE(end + 16);
    if (count > 8000 || next + size > end) return names;
    for (let i = 0; i < count; i++) {
      if (next + 46 > end || bytes.readUInt32LE(next) !== 0x02014b50) return new Set();
      const finish = next + 46 + bytes.readUInt16LE(next + 28);
      if (finish > end) return new Set();
      names.add(bytes.toString('utf8', next + 46, finish));
      next = finish + bytes.readUInt16LE(next + 30) + bytes.readUInt16LE(next + 32);
    }
    break;
  }
  return names;
}

export function decodeBuyerRfpFile(format, payload) {
  if (!Object.hasOwn(mime, format) || typeof payload !== 'string' ||
      payload.length > Math.ceil(pdfLimit / 3) * 4 || payload.length % 4 !== 0 ||
      !/^[A-Za-z0-9+/]+={0,2}$/.test(payload)) return null;
  const bytes = Buffer.from(payload, 'base64');
  if (!bytes.length || bytes.length > pdfLimit) return null;
  if (format === 'pdf') return bytes.subarray(0, 1024).includes('%PDF-') ? bytes : null;
  const parts = officeParts(bytes);
  return parts.has('[Content_Types].xml') &&
    parts.has(format === 'docx' ? 'word/document.xml' : 'xl/workbook.xml') ? bytes : null;
}

function bucketFile(bucket, org, recordId, id) {
  return bucket.file(org.path + '/buyerRfps/' + recordId + '/' + id);
}

function sameFiles(left, right) {
  return left.length === right.length && left.every((file, index) => file.id === right[index]);
}

export function buyerRfpHandlers({ db, bucket, company, need, text }) {
  async function upload(req) {
    const { org, uid } = await company(req, 'buyer');
    const { recordId, id, format, base64 } = req.data ?? {};
    need(fileId(recordId) && fileId(id), 'invalid-argument', '첨부 항목을 확인하세요.');
    const name = text(req.data?.name, 255, '파일명', 1);
    const bytes = decodeBuyerRfpFile(format, base64);
    need(bytes && name.toLowerCase().endsWith('.' + format), 'invalid-argument',
      '8MB 이하의 PDF, Word(.docx), Excel(.xlsx) 파일을 선택하세요.');
    const record = org.collection('buyerRfps').doc(recordId);
    const retired = record.collection('removedFiles').doc(id);
    const [header, removed] = await db.getAll(record, retired);
    need(!removed.exists, 'failed-precondition', '삭제된 첨부는 새로 선택하세요.');
    const object = bucketFile(bucket(), org, recordId, id);
    const hash = digest(bytes);
    const encodedName = Buffer.from(name, 'utf8').toString('base64');
    const matches = async () => {
      try {
        const [current] = await object.getMetadata();
        return current.metadata?.hash === hash && current.metadata?.name === encodedName &&
          current.metadata?.format === format;
      } catch (error) {
        if (Number(error.code) === 404) return false;
        throw error;
      }
    };
    if (header.data()?.registeredAt) {
      need(header.data().files.some((file) => file.id === id) && await matches(),
        'failed-precondition', '등록된 첨부는 변경할 수 없습니다.');
      return {};
    }
    try {
      await object.save(bytes, {
        resumable: false,
        preconditionOpts: { ifGenerationMatch: 0 },
        metadata: {
          contentType: mime[format],
          contentDisposition: 'attachment',
          metadata: { hash, name: encodedName, format, uploadedBy: uid },
        },
      });
    } catch (error) {
      if (Number(error.code) !== 412) throw error;
      need(await matches(), 'already-exists', '파일이 달라졌습니다. 다시 선택하세요.');
    }
    return {};
  }

  async function save(req) {
    const { org, uid } = await company(req, 'buyer');
    const { recordId, ids, version, register } = req.data ?? {};
    need(fileId(recordId) && Array.isArray(ids) && ids.length <= maxFiles &&
      ids.every(fileId) && new Set(ids).size === ids.length && typeof register === 'boolean',
    'invalid-argument', '첨부 목록을 확인하세요. 최대 40개까지 보관할 수 있습니다.');
    const title = typeof req.data?.title === 'string' ? req.data.title.trim() : '';
    if (title) text(title, 120, 'RFP 제목', 1);
    need(register ? title && ids.length : title || ids.length, 'invalid-argument',
      '등록하려면 제목과 정상 첨부가 필요합니다.');
    const record = org.collection('buyerRfps').doc(recordId);
    const prior = (await record.get()).data();
    const priorFiles = new Map((prior?.files ?? []).map((file) => [file.id, file]));
    const target = bucket();
    const files = await Promise.all(ids.map(async (id) => {
      if (priorFiles.has(id)) return priorFiles.get(id);
      try {
        const [metadata] = await bucketFile(target, org, recordId, id).getMetadata();
        const size = Number(metadata.size);
        const format = metadata.metadata?.format;
        const name = Buffer.from(metadata.metadata?.name ?? '', 'base64').toString('utf8');
        need(Object.hasOwn(mime, format) && metadata.contentType === mime[format] &&
          name && size > 0 && size <= pdfLimit, 'failed-precondition', '첨부 파일을 다시 선택하세요.');
        return { id, name, format, size };
      } catch (error) {
        if (Number(error.code) !== 404) throw error;
        need(false, 'failed-precondition', '저장된 첨부를 찾을 수 없습니다. 첨부를 다시 저장하세요.');
      }
    }));
    const removedRefs = ids.filter((id) => !priorFiles.has(id))
      .map((id) => record.collection('removedFiles').doc(id));
    const member = org.collection('members').doc(uid);
    const stamp = new Date().toISOString();
    const result = await db.runTransaction(async (tx) => {
      const [membership, header, ...retired] = await tx.getAll(member, record, ...removedRefs);
      const status = membership.get('status');
      need(membership.exists && (status === undefined || status === 'active'),
        'permission-denied', '이 회사 공간에 접근할 수 없습니다.');
      const current = header.data();
      if (current && current.title === title &&
          Boolean(current.registeredAt) === register && sameFiles(current.files, ids)) {
        return { record: current, removed: [] };
      }
      need(!current?.registeredAt, 'failed-precondition', '등록된 RFP는 변경할 수 없습니다.');
      need((current?.version ?? null) === (version ?? null) &&
          (current?.version ?? null) === (prior?.version ?? null),
        'aborted', '다른 화면에서 초안이 바뀌었습니다. 최신 저장본을 다시 여세요.');
      need(retired.every((file) => !file.exists), 'failed-precondition', '삭제된 첨부는 새로 선택하세요.');
      const nextIds = new Set(ids);
      const removed = (current?.files ?? []).filter((file) => !nextIds.has(file.id));
      for (const file of removed) {
        tx.create(record.collection('removedFiles').doc(file.id), { removedAt: stamp });
      }
      const payload = {
        id: recordId, title, files, fileIds: ids, visibility: 'private',
        updatedAt: stamp, registeredAt: register ? stamp : null, version: randomUUID(),
      };
      tx.set(record, payload);
      return { record: payload, removed };
    });
    await Promise.allSettled(result.removed.map((file) =>
      bucketFile(target, org, recordId, file.id).delete({ ignoreNotFound: true })));
    return { record: result.record };
  }

  return { upload, save };
}
