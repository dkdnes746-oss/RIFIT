import { digest } from './contract.mjs';

export const bidAttachmentLimit = 8 * 1024 * 1024;
const documentLimit = 2 * 1024 * 1024;
const documentHosts = new Set(['g2b.go.kr', 'www.g2b.go.kr', 'nuri.g2b.go.kr']);
const documentExtensions = /\.(pdf|docx|xlsx|hwp|hwpx|zip)$/i;

export function officialBidFileUrl(value) {
  if (typeof value !== 'string' || value.length > 1500) return null;
  try {
    const url = new URL(value.replaceAll('&amp;', '&'));
    if (!documentHosts.has(url.hostname) || url.username || url.password || url.port ||
        !(url.pathname.endsWith('/downloadFile.do') || url.pathname.endsWith('/FileDownload.do'))) return null;
    if (url.protocol === 'http:') url.protocol = 'https:';
    return url.protocol === 'https:' ? url.href : null;
  } catch {
    return null;
  }
}

export function bidSourceFiles(row) {
  const files = new Map();
  for (let i = 1; i <= 10; i++) {
    const name = String(row['ntceSpecDocNm' + i] ?? row['ntceSpecFileNm' + i] ?? '').trim().slice(0, 150);
    const url = officialBidFileUrl(row['ntceSpecDocUrl' + i]);
    if (!documentExtensions.test(name) || /[/\\\u0000-\u001f\u007f]/u.test(name) || !url) continue;
    files.set(url, {
      id: 'doc-' + digest(url).slice(0, 32), name, url,
      original: /공고문|입찰공고|입찰안내|입찰공지/.test(name),
    });
  }
  return [...files.values()];
}

export async function readBidSourceFile(value, { limit = bidAttachmentLimit, fetcher = fetch } = {}) {
  const url = officialBidFileUrl(value);
  if (!url) throw new Error('Unrecognized procurement document address.');
  let response;
  try {
    response = await fetcher(url, { signal: AbortSignal.timeout(7000), redirect: 'error' });
  } catch {
    throw new Error('Procurement document request failed.');
  }
  const contentType = response.headers.get('content-type') ?? '';
  const announced = Number(response.headers.get('content-length'));
  if (!response.ok || !response.body || announced > limit ||
      /text\/html|application\/(?:json|xml)/i.test(contentType)) {
    await response.body?.cancel().catch(() => {});
    throw new Error('Procurement document unavailable.');
  }
  const reader = response.body.getReader();
  const chunks = [];
  let size = 0;
  try {
    while (true) {
      const { done, value: buffer } = await reader.read();
      if (done) break;
      size += buffer.length;
      if (size > limit) {
        await reader.cancel();
        throw new Error('Procurement document exceeds the size limit.');
      }
      chunks.push(buffer);
    }
  } finally {
    reader.releaseLock();
  }
  if (!size) throw new Error('Empty procurement document.');
  const bytes = Buffer.concat(chunks, size);
  if (/^\s*(?:<!doctype|<html|<\?xml)/i.test(bytes.subarray(0, 512).toString('utf8'))) {
    throw new Error('Procurement document returned an error page.');
  }
  return bytes;
}

export async function confirmedBidBody(files, fetcher) {
  const file = files.find((entry) => entry.original && /\.(pdf|docx)$/i.test(entry.name));
  if (!file) return null;
  try {
    const bytes = await readBidSourceFile(file.url, { limit: documentLimit, fetcher });
    const { extractDeckSource } = await import('./company_deck_documents.mjs');
    return (await extractDeckSource(file.name, bytes)).text ?? null;
  } catch {
    return null;
  }
}
