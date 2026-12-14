import { createHash } from 'node:crypto';

export const fields = ['물류 인력 운영', '고객 상담', '현장 인력 운영', '급여·인사 운영'];
export const pdfLimit = 8 * 1024 * 1024;
export const maxRequirements = 120;
export const fileKinds = ['rfp', 'proposal', 'quote', 'other'];
export const statuses = ['missing', 'review', 'complete'];

export function digest(value) {
  return createHash('sha256').update(value).digest('hex');
}

export function monthInSeoul(now = new Date()) {
  return new Date(now.getTime() + 9 * 60 * 60 * 1000).toISOString().slice(0, 7);
}

export function decodePdf(encoded) {
  if (typeof encoded !== 'string' || encoded.length > Math.ceil(pdfLimit / 3) * 4 ||
      encoded.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(encoded)) return null;
  const bytes = Buffer.from(encoded, 'base64');
  return bytes.length <= pdfLimit && bytes.subarray(0, 5).toString() === '%PDF-' ? bytes : null;
}

export function extractRequirements(raw) {
  const body = JSON.parse(raw);
  if (!Array.isArray(body)) throw new Error('Unexpected Gemini response');
  return body.slice(0, 50).flatMap((item) => {
    const title = typeof item?.title === 'string' ? item.title.trim().slice(0, 120) : '';
    const quote = typeof item?.quote === 'string' ? item.quote.trim().slice(0, 450) : '';
    const page = item?.page;
    if (!title || !quote || !Number.isInteger(page) || page < 1 || page > 2000) return [];
    return [{ id: digest(title.normalize('NFKC').replaceAll(/\s/g, '').toLowerCase()).slice(0, 24),
      title, quote, page, status: 'review' }];
  });
}

export function mergeRequirements(existing, proposed) {
  const result = [...existing];
  const normalize = (value) => value.normalize('NFKC').replaceAll(/\s/g, '').toLowerCase();
  const seen = new Set(existing.map((item) => normalize(item.title)));
  for (const item of proposed) {
    if (result.length >= maxRequirements) break;
    const key = normalize(item.title);
    if (!seen.has(key)) {
      result.push(item);
      seen.add(key);
    }
  }
  return result;
}

export function projectComparison(categories, category, unlimited) {
  const next = new Set(categories);
  if (!unlimited && !next.has(category) && next.size >= 3) return null;
  next.add(category);
  return { categories: [...next], remaining: unlimited ? null : Math.max(0, 3 - next.size) };
}
