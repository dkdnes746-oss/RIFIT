import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

import { getDocument } from 'pdfjs-dist/legacy/build/pdf.mjs';
import PDFDocument from 'pdfkit';
import { unzipSync } from 'fflate';

import { draftSlides } from './company_deck.mjs';
import { exportCompanyDeck, extractDeckSource } from './company_deck_documents.mjs';

const answers = {
  companyName: '리핏 신규 물류',
  services: '입고 검수\n피킹과 포장',
  region: '경기 남부',
  operations: '근무 전 점검표를 공유하고 주간 회의를 운영합니다.',
  experience: '팀 책임자의 이전 물류 현장 관리 경험',
  contact: '',
  performance: '',
};

test('draft separates company achievements from previous team work', () => {
  const first = draftSlides(answers, { focus: 'operations', order: [1, 1, 400] });
  assert.equal(first.length, 5);
  assert.equal(first[1].body, '피킹과 포장\n입고 검수');
  assert.equal(first[3].title, '대표·팀의 이전 경력');
  assert.equal(first.some((slide) => slide.title === '회사 수행 실적'), false);
  const withPerformance = draftSlides({ ...answers, performance: '자사 수행 사실' });
  assert.equal(withPerformance.length, 6);
  assert.deepEqual(withPerformance[4], { title: '회사 수행 실적', body: '자사 수행 사실' });
});

test('edited slides export as real editable PPTX and readable Korean PDF in matching order', async () => {
  const slides = draftSlides(answers);
  slides[1] = { title: '편집한 제공 업무', body: '수정 포장 절차\n인수인계 점검' };
  const [pdf, pptx] = await Promise.all([
    exportCompanyDeck('pdf', slides),
    exportCompanyDeck('pptx', slides),
  ]);
  assert.equal(pdf.subarray(0, 5).toString(), '%PDF-');
  const pdfTask = getDocument({ data: new Uint8Array(pdf), verbosity: 0 });
  try {
    const document = await pdfTask.promise;
    assert.equal(document.numPages, slides.length);
    for (const [index, expected] of slides.entries()) {
      const page = await document.getPage(index + 1);
      const { items } = await page.getTextContent();
      const text = items.map((item) => item.str).join(' ').replace(/\s+/g, ' ');
      assert.ok(text.includes(expected.title));
      for (const line of expected.body.split('\n')) assert.ok(text.includes(line));
    }
  } finally {
    await pdfTask.destroy();
  }
  const pptxZip = unzipSync(new Uint8Array(pptx));
  for (const [index, expected] of slides.entries()) {
    const xml = Buffer.from(pptxZip[`ppt/slides/slide${index + 1}.xml`]).toString();
    assert.ok(xml.includes('<p:txBody>'));
    assert.ok(xml.includes(expected.title));
    for (const line of expected.body.split('\n')) assert.ok(xml.includes(line));
  }
  for (const [extension, bytes] of [['pdf', pdf], ['pptx', pptx]]) {
    const source = await extractDeckSource('test.' + extension, bytes);
    assert.ok(source.text?.includes('편집한 제공 업무'), source.issue);
    assert.ok(source.text.indexOf('편집한 제공 업무') < source.text.indexOf('대표·팀의 이전 경력'));
  }
});

test('DOCX text reads and files with no text or invalid format explain the problem', async () => {
  const docx = await readFile(new URL('../assets/rfp/review-example.docx', import.meta.url));
  const source = await extractDeckSource('example.docx', docx);
  assert.ok(source.text?.includes('사업 개요'));
  assert.match((await extractDeckSource('example.pptx', Buffer.from('invalid'))).issue, /직접 입력/);
  assert.match((await extractDeckSource('example.txt', Buffer.from('text'))).issue, /지원하는 형식/);
  const blank = new PDFDocument();
  const chunks = [];
  blank.on('data', (chunk) => chunks.push(chunk));
  const bytes = new Promise((resolve) => blank.on('end', () => resolve(Buffer.concat(chunks))));
  blank.end();
  assert.match((await extractDeckSource('example.pdf', await bytes)).issue, /읽을 수 있는 텍스트/);
});
