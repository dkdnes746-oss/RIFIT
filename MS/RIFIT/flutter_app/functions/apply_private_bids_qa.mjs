import { readFile, writeFile } from 'node:fs/promises';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { planPrivateBidImport, summarizePrivateBidImport } from './private_bid_import.mjs';

const projectId = 'demo-rifit-live-data-qa';
const [mode, noticesPath, sourcesPath, reviewsPath, reportPath] = process.argv.slice(2);
if (!['--dry-run', '--apply'].includes(mode) || !noticesPath || !sourcesPath || !reviewsPath || !reportPath) {
  throw new Error('사용법: node apply_private_bids_qa.mjs --dry-run|--apply 공고.csv 출처.csv 검토.json 결과.json');
}
if (process.env.GCLOUD_PROJECT !== projectId || process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:58080') {
  throw new Error('이 가져오기는 격리된 로컬 QA Firestore에서만 실행할 수 있습니다.');
}

const [bidCsv, sourceCsv, reviewText] = await Promise.all([
  readFile(noticesPath), readFile(sourcesPath), readFile(reviewsPath, 'utf8'),
]);
const reviews = JSON.parse(reviewText);
const app = initializeApp({ projectId });
try {
  const db = getFirestore(app);
  const market = db.collection('rifitPrivateBidNotices');
  const directory = db.collection('rifitPrivateBidSourceDirectory');
  const now = Date.now();
  const report = await db.runTransaction(async transaction => {
    const [notices, currentSources] = await Promise.all([transaction.get(market), transaction.get(directory)]);
    const existing = notices.docs.map(doc => ({ id: doc.id, data: doc.data() }));
    const plan = planPrivateBidImport({ bidCsv, sourceCsv, reviews, existing, now, showReview: true });
    const knownSources = new Map(currentSources.docs.map(doc => [doc.id, doc.data()]));
    const newSources = plan.sources.filter(source => !knownSources.has(source.id));
    if (mode === '--apply') {
      for (const entry of plan.entries) if (entry.write) transaction.set(market.doc(entry.id), entry.write);
      for (const source of newSources) transaction.create(directory.doc(source.id), source.data);
    }
    return { mode, target: projectId, checkedAt: new Date(now).toISOString(), existingNotices: notices.size,
      sourceWrites: newSources.length, ...summarizePrivateBidImport(plan) };
  });
  await writeFile(reportPath, JSON.stringify(report, null, 2) + '\n', 'utf8');
  const { entries, ...summary } = report;
  console.log(JSON.stringify(summary, null, 2));
} finally {
  await deleteApp(app);
}
