(() => {
  'use strict';
  const fileLimit = 8 * 1024 * 1024;
  const rowLimit = 100;
  const columnLimit = 24;
  const decoder = new TextDecoder();
  const isId = (value) => typeof value === 'string' && /^[a-f0-9]{32}$/.test(value);
  let database;

  function openDatabase() {
    if (!database) {
      database = new Promise((resolve, reject) => {
        const request = indexedDB.open('refit-private-rfp-review', 1);
        request.onupgradeneeded = () => {
          request.result.createObjectStore('records', { keyPath: 'id' });
          request.result.createObjectStore('files');
        };
        request.onerror = () => reject(request.error);
        request.onblocked = () => reject(new Error('Storage is blocked'));
        request.onsuccess = () => {
          const db = request.result;
          db.onversionchange = () => { db.close(); database = undefined; };
          resolve(db);
        };
      }).catch((error) => {
        database = undefined;
        throw error;
      });
    }
    return database;
  }

  async function get(store, key) {
    const db = await openDatabase();
    return new Promise((resolve, reject) => {
      const transaction = db.transaction(store, 'readonly');
      const objectStore = transaction.objectStore(store);
      const request = key === undefined ? objectStore.getAll() : objectStore.get(key);
      transaction.oncomplete = () => resolve(request.result);
      transaction.onabort = () => reject(transaction.error);
    });
  }

  async function save(json, byteArrays) {
    const record = JSON.parse(json);
    if (!isId(record.id) || record.visibility !== 'private' || typeof record.title !== 'string' ||
        record.title.length > 120 || record.files.length !== byteArrays.length ||
        record.files.length > 40 ||
        new Set(record.files.map((file) => file.id)).size !== record.files.length ||
        (record.registeredAt && (!record.title.trim() || !record.files.length))) {
      throw new Error('Invalid record');
    }
    for (const [index, file] of record.files.entries()) {
      const bytes = byteArrays[index];
      if (!isId(file.id) || file.size < 1 || file.size > fileLimit ||
          (bytes != null && bytes.length !== file.size)) {
        throw new Error('Invalid attachment');
      }
    }
    const db = await openDatabase();
    return new Promise((resolve, reject) => {
      const transaction = db.transaction(['records', 'files'], 'readwrite');
      const records = transaction.objectStore('records');
      const files = transaction.objectStore('files');
      const request = records.get(record.id);
      transaction.onabort = () => reject(transaction.error ?? new Error('Storage interrupted'));
      let saved;
      transaction.oncomplete = () => resolve(JSON.stringify(saved));
      request.onsuccess = () => {
        const previous = request.result;
        if ((previous?.version ?? null) !== (record.version ?? null) ||
            (previous?.registeredAt && Date.parse(previous.registeredAt) !== Date.parse(record.registeredAt))) {
          transaction.abort();
          return;
        }
        const previousIds = new Set(previous?.files.map((file) => file.id) ?? []);
        if (record.files.some((file, index) => !previousIds.has(file.id) && !byteArrays[index])) {
          transaction.abort();
          return;
        }
        const retained = new Set(record.files.map((file) => file.id));
        for (const fileId of previousIds) {
          if (!retained.has(fileId)) files.delete(record.id + '/' + fileId);
        }
        for (const [index, file] of record.files.entries()) {
          if (!previousIds.has(file.id)) files.put(byteArrays[index], record.id + '/' + file.id);
        }
        saved = { ...record, version: crypto.randomUUID() };
        records.put(saved);
      };
    });
  }

  class OfficePackage {
    constructor(bytes) {
      this.bytes = bytes;
      this.view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
      this.entries = new Map();
      let end = bytes.length - 22;
      const minimum = Math.max(0, end - 65535);
      while (end >= minimum) {
        if (this.view.getUint32(end, true) === 0x06054b50 &&
            end + 22 + this.view.getUint16(end + 20, true) === bytes.length) break;
        end--;
      }
      if (end < minimum || this.view.getUint16(end + 4, true) !== 0 ||
          this.view.getUint16(end + 6, true) !== 0) throw new Error('Invalid ZIP');
      const count = this.view.getUint16(end + 10, true);
      const size = this.view.getUint32(end + 12, true);
      let position = this.view.getUint32(end + 16, true);
      if (count > 8000 || position + size > end) throw new Error('Invalid ZIP directory');
      for (let i = 0; i < count; i++) {
        if (position + 46 > end || this.view.getUint32(position, true) !== 0x02014b50) {
          throw new Error('Invalid ZIP entry');
        }
        const nameEnd = position + 46 + this.view.getUint16(position + 28, true);
        if (nameEnd > end) throw new Error('Invalid ZIP name');
        const name = decoder.decode(bytes.subarray(position + 46, nameEnd));
        this.entries.set(name, {
          encrypted: Boolean(this.view.getUint16(position + 8, true) & 1),
          method: this.view.getUint16(position + 10, true),
          zippedSize: this.view.getUint32(position + 20, true),
          size: this.view.getUint32(position + 24, true),
          offset: this.view.getUint32(position + 42, true),
        });
        position = nameEnd + this.view.getUint16(position + 30, true) +
          this.view.getUint16(position + 32, true);
      }
    }

    async xml(name) {
      const entry = this.entries.get(name);
      if (!entry || entry.encrypted || entry.size > fileLimit || entry.offset + 30 > this.bytes.length ||
          this.view.getUint32(entry.offset, true) !== 0x04034b50) {
        throw new Error('Missing or unsupported document part');
      }
      const start = entry.offset + 30 + this.view.getUint16(entry.offset + 26, true) +
        this.view.getUint16(entry.offset + 28, true);
      if (start + entry.zippedSize > this.bytes.length) throw new Error('Truncated document part');
      let content = this.bytes.subarray(start, start + entry.zippedSize);
      if (entry.method === 8) {
        const reader = new Blob([content]).stream()
          .pipeThrough(new DecompressionStream('deflate-raw')).getReader();
        content = new Uint8Array(entry.size);
        let offset = 0;
        try {
          for (;;) {
            const { value, done } = await reader.read();
            if (done) break;
            if (offset + value.length > content.length) throw new Error('Invalid expanded size');
            content.set(value, offset);
            offset += value.length;
          }
          if (offset !== content.length) throw new Error('Truncated expanded content');
        } finally {
          await reader.cancel().catch(() => {});
        }
      } else if (entry.method !== 0 || content.length !== entry.size) {
        throw new Error('Unsupported ZIP compression');
      }
      const source = decoder.decode(content);
      if (/<!DOCTYPE/i.test(source)) throw new Error('Unsupported XML');
      const xml = new DOMParser().parseFromString(source, 'application/xml');
      if (xml.getElementsByTagName('parsererror').length) throw new Error('Invalid XML');
      return xml;
    }
  }

  const descendants = (root, tag) => [...root.getElementsByTagNameNS('*', tag)];
  const children = (root, tag) => [...root.children].filter((item) => item.localName === tag);
  const plainText = (root) => descendants(root, 't').map((node) => node.textContent).join('');

  function wordText(root) {
    return [...root.querySelectorAll('*')].map((node) => {
      if (node.localName === 't') return node.textContent;
      if (node.localName === 'br' || node.localName === 'cr') return '\n';
      if (node.localName === 'tab') return '  ';
      return '';
    }).join('');
  }

  async function renderWord(office) {
    const body = descendants(await office.xml('word/document.xml'), 'body')[0];
    if (!body) throw new Error('No document body');
    const items = [...body.children].filter((node) => ['p', 'tbl'].includes(node.localName));
    let limited = items.length > 300;
    const blocks = items.slice(0, 300).flatMap((node) => {
      if (node.localName === 'p') {
        const text = wordText(node).trim();
        if (!text) return [];
        const style = descendants(node, 'pStyle')[0];
        const styleName = style && [...style.attributes].find((attr) => attr.localName === 'val')?.value;
        return [{ text, heading: /^(heading|title|제목)/i.test(styleName ?? '') }];
      }
      const rows = children(node, 'tr');
      if (rows.length > rowLimit || rows.some((row) => children(row, 'tc').length > columnLimit)) limited = true;
      return [{ rows: rows.slice(0, rowLimit).map((row) =>
        children(row, 'tc').slice(0, columnLimit).map((cell) =>
          children(cell, 'p').map(wordText).join('\n'))) }];
    });
    if (!blocks.length) throw new Error('No previewable paragraphs or tables');
    return { blocks, limited };
  }

  function cellColumn(ref) {
    const letters = /^([A-Z]+)/i.exec(ref ?? '')?.[1];
    if (!letters || letters.length > 3) return -1;
    let index = 0;
    for (const letter of letters.toUpperCase()) index = 26 * index + letter.charCodeAt(0) - 64;
    return index - 1;
  }

  async function renderExcel(office, index) {
    const workbook = await office.xml('xl/workbook.xml');
    const sheets = descendants(workbook, 'sheet');
    const sheet = sheets[index];
    if (!sheet) throw new Error('Sheet is missing');
    const relId = [...sheet.attributes].find((item) => item.localName === 'id')?.value;
    const relationships = await office.xml('xl/_rels/workbook.xml.rels');
    const relationship = descendants(relationships, 'Relationship')
      .find((item) => item.getAttribute('Id') === relId);
    const target = relationship?.getAttribute('Target');
    if (!target || relationship.getAttribute('TargetMode') === 'External') throw new Error('Unsupported sheet');
    const sheetPath = target.startsWith('/') ? target.slice(1) : 'xl/' + target;
    if (!sheetPath.startsWith('xl/') || sheetPath.split('/').some((part) => part === '..')) {
      throw new Error('Unsupported workbook path');
    }
    const sheetXml = await office.xml(sheetPath);
    const strings = office.entries.has('xl/sharedStrings.xml')
      ? descendants(await office.xml('xl/sharedStrings.xml'), 'si').map(plainText) : [];
    const entries = descendants(sheetXml, 'row');
    let limited = entries.length > rowLimit;
    const rows = entries.slice(0, rowLimit).map((row, rowIndex) => {
      const cells = [];
      for (const [index, cell] of children(row, 'c').entries()) {
        const parsed = cellColumn(cell.getAttribute('r'));
        const column = parsed >= 0 ? parsed : index;
        if (column >= columnLimit) { limited = true; continue; }
        const value = children(cell, 'v')[0]?.textContent;
        const formula = children(cell, 'f')[0]?.textContent;
        const type = cell.getAttribute('t');
        cells[column] = type === 's' ? (strings[Number(value)] ?? '') :
          type === 'inlineStr' ? plainText(cell) :
          type === 'b' ? (value === '1' ? 'TRUE' : 'FALSE') :
          value ?? (formula ? '=' + formula : '');
      }
      return [row.getAttribute('r') ?? String(rowIndex + 1), ...Array.from(cells, (value) => value ?? '')];
    });
    return { sheets: sheets.map((item) => item.getAttribute('name') ?? ''), rows, limited };
  }

  async function openReviewPdf(bytes) {
    const assets = new URL('./rfp-pdf/', document.baseURI);
    const pdfjs = await import(new URL('pdf.mjs', assets).href);
    pdfjs.GlobalWorkerOptions.workerSrc = new URL('pdf.worker.mjs', assets).href;
    return pdfjs.getDocument({
      data: bytes.slice(),
      cMapUrl: new URL('cmaps/', assets).href,
      cMapPacked: true,
      standardFontDataUrl: new URL('standard_fonts/', assets).href,
      wasmUrl: new URL('wasm/', assets).href,
      iccUrl: new URL('iccs/', assets).href,
      isEvalSupported: false,
      maxImageSize: 16777216,
      enableXfa: false,
    });
  }

  async function renderPdf(bytes, number) {
    const task = await openReviewPdf(bytes);
    try {
      const pdf = await task.promise;
      const page = await pdf.getPage(number);
      const size = page.getViewport({ scale: 1 });
      const viewport = page.getViewport({ scale: Math.min(2, 1500 / Math.max(size.width, size.height)) });
      const canvas = document.createElement('canvas');
      canvas.width = Math.ceil(viewport.width);
      canvas.height = Math.ceil(viewport.height);
      await page.render({ canvas, viewport }).promise;
      return { pages: pdf.numPages, png: canvas.toDataURL('image/png').split(',')[1] };
    } finally {
      await task.destroy();
    }
  }

  async function checkFormat(bytes, format) {
    if (!bytes.length || bytes.length > fileLimit) throw new Error('Invalid file size');
    if (format === 'pdf') {
      if (!decoder.decode(bytes.subarray(0, 1024)).includes('%PDF-')) throw new Error('Invalid PDF header');
      return;
    }
    const office = new OfficePackage(bytes);
    const documentPart = format === 'docx' ? 'word/document.xml' : 'xl/workbook.xml';
    if (!office.entries.has('[Content_Types].xml') || !office.entries.has(documentPart)) {
      throw new Error('The file does not match the chosen format');
    }
  }

  window.refitRfpReview = Object.freeze({
    checkFormat,
    async pdfHasText(bytes) {
      const task = await openReviewPdf(bytes);
      try {
        const pdf = await task.promise;
        const maxPages = Math.min(pdf.numPages, 80);
        for (let number = 1; number <= maxPages; number++) {
          const page = await pdf.getPage(number);
          const content = await page.getTextContent();
          if (content.items.some((item) => /[\p{L}\p{N}]/u.test(item.str ?? ''))) return true;
        }
        return false;
      } finally {
        await task.destroy();
      }
    },
    async renderFile(bytes, format, page, sheet) {
      const output = format === 'pdf' ? await renderPdf(bytes, page) :
        format === 'docx' ? await renderWord(new OfficePackage(bytes)) :
        await renderExcel(new OfficePackage(bytes), sheet);
      return JSON.stringify(output);
    },
    async list() {
      return JSON.stringify((await get('records')).sort((a, b) => b.updatedAt.localeCompare(a.updatedAt)));
    },
    async read(id) {
      const record = await get('records', id);
      return record ? JSON.stringify(record) : null;
    },
    async readFile(id, fileId) {
      const bytes = await get('files', id + '/' + fileId);
      if (bytes instanceof Uint8Array) return bytes;
      if (bytes instanceof ArrayBuffer) return new Uint8Array(bytes);
      if (bytes instanceof Blob) return new Uint8Array(await bytes.arrayBuffer());
      throw new Error('Saved file was not found');
    },
    save,
  });
})();
