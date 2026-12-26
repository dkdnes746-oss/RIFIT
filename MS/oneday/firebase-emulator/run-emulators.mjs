import { spawnSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { projectId } from './local-config.mjs';

const mode = process.argv[2];
if (mode !== 'start' && mode !== 'test') {
  throw new Error('Run npm start or npm test.');
}

const directory = fileURLToPath(new URL('.', import.meta.url));
const require = createRequire(import.meta.url);
const cli = require.resolve('firebase-tools/lib/bin/firebase.js');
const cache = join(directory, '.cache');
const env = {
  ...process.env,
  CI: 'true',
  XDG_CONFIG_HOME: join(cache, 'config'),
  FIREBASE_EMULATORS_PATH: join(cache, 'emulators'),
};

delete env.FIREBASE_TOKEN;
delete env.GOOGLE_APPLICATION_CREDENTIALS;
delete env.FIREBASE_CONFIG;
delete env.GCLOUD_PROJECT;
delete env.GOOGLE_CLOUD_PROJECT;
mkdirSync(env.XDG_CONFIG_HOME, { recursive: true });

const args = [
  mode === 'start' ? 'emulators:start' : 'emulators:exec',
  '--config', 'firebase.json',
  '--project', projectId,
  '--only', 'auth,firestore',
];

if (mode === 'test') args.push('node --test test/emulator.test.mjs');

const result = spawnSync(process.execPath, [cli, ...args], {
  cwd: directory,
  env,
  stdio: 'inherit',
});

if (result.error) throw result.error;
process.exitCode = result.status ?? (result.signal === 'SIGINT' ? 130 : 1);
