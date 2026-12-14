import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { strFromU8, unzipSync } from 'fflate';
import { XMLParser } from 'fast-xml-parser';
import PDFDocument from 'pdfkit';
import PptxGenJS from 'pptxgenjs';

const require = createRequire(import.meta.url);
const font = fileURLToPath(new URL('./deck_fonts/NotoSansKR-Variable.ttf', import.meta.url));
const pdfAssets = path.dirname(require.resolve('pdfjs-dist/package.json'));
const pdfAssetUrl = pdfAssets.split(path.sep).join('/');
const sourceLimit = 8000;
const xmlLimit = 3 * 1024 * 1024;
const pdfPageLimit = 30;
const navy = '17365D';
const light = 'F4F7FB';
const ink = '23364B';
const xml = new XMLParser({
  preserveOrder: true,
  ignoreAttributes: false,
  parseTagValue: false,
  processEntities: false,
  trimValues: false,
});

function nodes(elements, name) {
  return elements.flatMap((element) => {
    const [tag] = Object.keys(element);
    if (tag === name) return [element];
    const children = element[tag];
    return Array.isArray(children) ? nodes(children, name) : [];
  });
}

function wordText(value) {
  return value.replace(/&(amp|lt|gt|quot|apos|#\d{1,7}|#x[0-9a-f]{1,6});/gi, (part, entity) => {
    const named = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" };
    if (Object.hasOwn(named, entity)) return named[entity];
    if (!entity.startsWith('#')) return part;
    const number = entity[1] === 'x' ? parseInt(entity.slice(2), 16) : Number(entity.slice(1));
    return number > 0 && number <= 0x10ffff && (number < 0xd800 || number > 0xdfff)
      ? String.fromCodePoint(number) : part;
  });
}

function paragraphs(source, paragraph, textTag) {
  const document = parseXml(source);
  return nodes(document, paragraph).map((row) => nodes(row[paragraph], textTag)
    .map((run) => run[textTag].map((item) => wordText(String(item['#text'] ?? ''))).join(''))
    .join('')).filter((line) => line.trim());
}

function parseXml(bytes) {
  const text = strFromU8(bytes);
  if (/<!DOCTYPE|<!ENTITY/i.test(text)) throw new Error('Unsupported XML document');
  return xml.parse(text);
}

function unpackOffice(bytes, format) {
  if (bytes[0] !== 0x50 || bytes[1] !== 0x4b || bytes[2] !== 0x03 || bytes[3] !== 0x04) {
    throw new Error('Office file signature');
  }
  let size = 0;
  return unzipSync(new Uint8Array(bytes), {
    filter({ name, originalSize }) {
      const needed = format === 'docx' ? name === 'word/document.xml'
        : name === 'ppt/presentation.xml' || name === 'ppt/_rels/presentation.xml.rels' ||
          /^ppt\/slides\/slide\d+\.xml$/.test(name);
      if (!needed) return false;
      size += originalSize;
      if (!Number.isFinite(size) || size > xmlLimit) throw new Error('Office document too large');
      return true;
    },
  });
}

function officeText(bytes, format) {
  const entries = unpackOffice(bytes, format);
  if (format === 'docx') {
    const document = entries['word/document.xml'];
    if (!document) throw new Error('Word document structure');
    return { text: paragraphs(document, 'w:p', 'w:t').join('\n'), limited: false };
  }
  const index = entries['ppt/presentation.xml'];
  const relationships = entries['ppt/_rels/presentation.xml.rels'];
  if (!index || !relationships) throw new Error('PowerPoint document structure');
  const byId = new Map(nodes(parseXml(relationships), 'Relationship').map((entry) => {
    const attributes = entry[':@'] ?? {};
    return [attributes['@_Id'], attributes['@_Target']];
  }));
  const order = nodes(parseXml(index), 'p:sldId')
    .map((entry) => byId.get(entry[':@']?.['@_r:id']))
    .filter((target) => typeof target === 'string' && /^slides\/slide\d+\.xml$/.test(target));
  if (!order.length || order.some((target) => !entries['ppt/' + target])) {
    throw new Error('PowerPoint slide order');
  }
  return {
    text: order.slice(0, pdfPageLimit).map((file) =>
      paragraphs(entries['ppt/' + file], 'a:p', 'a:t').join('\n')).join('\n\n'),
    limited: order.length > pdfPageLimit,
  };
}

async function pdfText(bytes) {
  const { getDocument } = await import('pdfjs-dist/legacy/build/pdf.mjs');
  const task = getDocument({
    data: new Uint8Array(bytes),
    useSystemFonts: false,
    disableFontFace: true,
    isEvalSupported: false,
    useWorkerFetch: false,
    cMapUrl: pdfAssetUrl + '/cmaps/',
    cMapPacked: true,
    standardFontDataUrl: pdfAssetUrl + '/standard_fonts/',
    verbosity: 0,
  });
  try {
    const pdf = await task.promise;
    const pages = [];
    for (let number = 1; number <= Math.min(pdf.numPages, pdfPageLimit); number++) {
      const page = await pdf.getPage(number);
      const { items } = await page.getTextContent();
      pages.push(items.filter((item) => typeof item.str === 'string')
        .map((item) => item.str + (item.hasEOL ? '\n' : ' ')).join(''));
      page.cleanup();
    }
    return { text: pages.join('\n\n'), limited: pdf.numPages > pdfPageLimit };
  } finally {
    await task.destroy();
  }
}

export async function extractDeckSource(name, bytes) {
  const format = name.split('.').at(-1)?.toLowerCase();
  if (!['pdf', 'docx', 'pptx'].includes(format)) {
    return { issue: '지원하는 형식은 PDF·DOCX·PPTX입니다.' };
  }
  if (format === 'pdf' && !bytes.subarray(0, 1024).includes(Buffer.from('%PDF-'))) {
    return { issue: 'PDF 파일 형식이 확인되지 않습니다.' };
  }
  try {
    const result = format === 'pdf' ? await pdfText(bytes) : officeText(bytes, format);
    const text = result.text.replace(/\n[ \t]+/g, '\n')
      .replace(/[\u0000-\u0008\u000B-\u001F\u007F]/gu, '').trim();
    if (!text) return { issue: '읽을 수 있는 텍스트가 없습니다. 스캔·이미지 문서의 내용은 직접 입력해 주세요.' };
    return { text: text.slice(0, sourceLimit), limited: result.limited || text.length > sourceLimit };
  } catch (error) {
    return {
      issue: error.name === 'PasswordException'
        ? '암호로 보호된 파일입니다. 잠금 해제본을 올리거나 직접 입력해 주세요.'
        : '문서 구조를 읽을 수 없거나 처리 가능한 범위를 초과했습니다. 필요한 내용을 직접 입력해 주세요.',
    };
  }
}

async function powerPoint(slides) {
  const pptx = new PptxGenJS();
  pptx.layout = 'LAYOUT_WIDE';
  pptx.author = 'REFIT';
  pptx.lang = 'ko-KR';
  for (const [index, input] of slides.entries()) {
    const slide = pptx.addSlide();
    slide.background = { color: light };
    slide.addText('회사소개서', { x: 0.84, y: 0.64, w: 9, h: 0.35,
      fontFace: '맑은 고딕', color: navy, fontSize: 12, bold: true, margin: 0 });
    slide.addText(input.title, { x: 0.84, y: 1.13, w: 11.65, h: 1.13,
      fontFace: '맑은 고딕', color: navy, fontSize: 28, bold: true, fit: 'shrink', margin: 0 });
    slide.addText(input.body, { x: 0.84, y: 2.32, w: 11.65, h: 4.17,
      fontFace: '맑은 고딕', color: ink, fontSize: 19, valign: 'top', fit: 'shrink', margin: 0 });
    slide.addText(`${index + 1} / ${slides.length}`, { x: 10.6, y: 6.87, w: 1.9, h: 0.3,
      fontFace: '맑은 고딕', color: navy, fontSize: 10, align: 'right', margin: 0 });
  }
  return Buffer.from(await pptx.write({ outputType: 'nodebuffer', compression: true }));
}

function pdfFile(slides) {
  return new Promise((resolve, reject) => {
    const pdf = new PDFDocument({ size: [960, 540], margin: 0, autoFirstPage: false, info: {
      Title: slides[0].title + ' 회사소개서', Author: 'REFIT',
    } });
    const chunks = [];
    pdf.on('data', (chunk) => chunks.push(chunk));
    pdf.on('end', () => resolve(Buffer.concat(chunks)));
    pdf.on('error', reject);
    pdf.font(font);
    const fit = (text, size, width, height) => {
      const options = { width, lineGap: 5 };
      pdf.fontSize(size);
      while (pdf.heightOfString(text, options) > height && size > 11) {
        pdf.fontSize(--size);
      }
      return options;
    };
    for (const [index, input] of slides.entries()) {
      pdf.addPage();
      pdf.rect(0, 0, 960, 540).fill('#' + light);
      pdf.fillColor('#' + navy).fontSize(13).text('회사소개서', 60, 45);
      const heading = fit(input.title, 32, 840, 84);
      pdf.text(input.title, 60, 80, heading);
      const body = fit(input.body, 23, 840, 301);
      pdf.fillColor('#' + ink).text(input.body, 60, 173, body);
      pdf.fillColor('#' + navy).fontSize(11)
        .text(`${index + 1} / ${slides.length}`, 60, 497, { width: 840, align: 'right' });
    }
    pdf.end();
  });
}

export function exportCompanyDeck(format, slides) {
  return format === 'pptx' ? powerPoint(slides) : pdfFile(slides);
}
