import { unzipSync } from 'fflate';

const base = 'https://opendart.fss.or.kr/api/';
const MiB = 1024 * 1024;
const zipMagic = (bytes) => bytes[0] === 0x50 && bytes[1] === 0x4b && bytes[2] === 3 && bytes[3] === 4;

export class DartSourceError extends Error {
  constructor(code = 'upstream') {
    super('OpenDART 자료 조회에 실패했습니다.');
    this.dartCode = code;
  }
}

export function dartXmlEntries(bytes, limit) {
  let size = 0;
  let count = 0;
  try {
    const archive = unzipSync(bytes, { filter: (entry) => {
      if (!/\.xml$/i.test(entry.name)) return false;
      size += entry.originalSize;
      if (++count > 40 || size > limit) throw new DartSourceError('archive-limit');
      return true;
    } });
    return Object.values(archive).map((value) => {
      const first = new TextDecoder().decode(value.subarray(0, 180));
      const encoding = /encoding\s*=\s*["'](?:euc-kr|ks_c_5601-1987|cp949)/i.test(first) ? 'euc-kr' : 'utf-8';
      return new TextDecoder(encoding, { fatal: true }).decode(value);
    });
  } catch (error) {
    if (error instanceof DartSourceError) throw error;
    throw new DartSourceError('archive-format');
  }
}

async function readResponse(response, maximum) {
  if (!response.ok || !response.body) throw new DartSourceError('http');
  if (Number(response.headers.get('content-length')) > maximum) {
    await response.body.cancel();
    throw new DartSourceError('download-limit');
  }
  const chunks = [];
  let size = 0;
  for await (const chunk of response.body) {
    size += chunk.length;
    if (size > maximum) throw new DartSourceError('download-limit');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks, size);
}

const safeCode = (status) => /^\d{3}$/.test(String(status)) ? String(status) : 'response-format';
const absent = new Set(['013', '014']);

export function openDartClient(key, { fetcher = fetch, now = Date.now } = {}) {
  if (!/^[a-zA-Z0-9]{40}$/.test(key ?? '')) throw new DartSourceError('unconfigured');
  let directory;

  async function get(path, query, maximum) {
    const url = new URL(path, base);
    url.search = new URLSearchParams({ crtfc_key: key, ...query });
    try {
      const response = await fetcher(url, { redirect: 'error', signal: AbortSignal.timeout(18000) });
      return await readResponse(response, maximum);
    } catch (error) {
      if (error instanceof DartSourceError) throw error;
      // Fetch failures can include the full query URL. Use only fixed error codes.
      throw new DartSourceError(error?.name === 'TimeoutError' ? 'timeout' : 'network');
    }
  }

  async function json(path, query) {
    const bytes = await get(path, query, 5 * MiB);
    let data;
    try { data = JSON.parse(bytes.toString('utf8')); } catch { throw new DartSourceError('response-format'); }
    const code = safeCode(data?.status);
    if (absent.has(code)) return null;
    if (code !== '000') throw new DartSourceError(code);
    return data;
  }

  async function zip(path, query, maximum) {
    const bytes = await get(path, query, maximum);
    if (zipMagic(bytes)) return bytes;
    const code = safeCode(/<status>\s*(\d{3})\s*<\/status>/.exec(bytes.toString('utf8', 0, 2048))?.[1]);
    if (absent.has(code)) return null;
    throw new DartSourceError(code);
  }

  return {
    async hasCorpCode(code) {
      if (!directory || directory.expires <= now()) {
        const pending = (async () => {
          const bytes = await zip('corpCode.xml', {}, 12 * MiB);
          if (!bytes) throw new DartSourceError('directory-empty');
          return new Set(dartXmlEntries(bytes, 48 * MiB).flatMap((xml) =>
            [...xml.matchAll(/<corp_code>\s*(\d{8})\s*<\/corp_code>/g)].map((match) => match[1])));
        })();
        directory = { expires: now() + 86400000, pending };
        pending.catch(() => { if (directory?.pending === pending) directory = undefined; });
      }
      return (await directory.pending).has(code);
    },
    company: (code) => json('company.json', { corp_code: code }),
    async filings(code, detail, begin, end) {
      const list = [];
      for (let page = 1; page <= 10; page++) {
        const data = await json('list.json', {
          corp_code: code, pblntf_detail_ty: detail, bgn_de: begin, end_de: end,
          last_reprt_at: 'Y', sort: 'date', sort_mth: 'desc', page_no: String(page), page_count: '100',
        });
        if (!data) return list;
        const pages = Number(data.total_page);
        if (!Number.isSafeInteger(pages) || !Array.isArray(data.list) || pages < page) {
          throw new DartSourceError('response-format');
        }
        list.push(...data.list.filter((entry) => entry?.corp_code === code));
        if (pages === page) return list;
      }
      throw new DartSourceError('pagination-limit');
    },
    async document(receipt) {
      const bytes = await zip('document.xml', { rcept_no: receipt }, 20 * MiB);
      return bytes ? dartXmlEntries(bytes, 40 * MiB) : [];
    },
    async financials(code, year, scope) {
      const payload = await json('fnlttSinglAcntAll.json', {
        corp_code: code, bsns_year: String(year), reprt_code: '11011', fs_div: scope,
      });
      if (payload && !Array.isArray(payload.list)) throw new DartSourceError('response-format');
      return payload?.list ?? [];
    },
  };
}
