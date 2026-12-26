import { readFileSync } from 'node:fs';

export const projectId = 'demo-oneday';

const config = JSON.parse(readFileSync(new URL('./firebase.json', import.meta.url), 'utf8'));
const project = JSON.parse(readFileSync(new URL('./.firebaserc', import.meta.url), 'utf8'));

if (project.projects?.default !== projectId) {
  throw new Error('The emulator configuration must target demo-oneday.');
}

function loopbackEndpoint(name) {
  const endpoint = config.emulators?.[name];
  if (endpoint?.host !== '127.0.0.1' || !Number.isInteger(endpoint.port)) {
    throw new Error(name + ' must use an explicit loopback endpoint.');
  }
  return endpoint;
}

export const authEndpoint = loopbackEndpoint('auth');
export const firestoreEndpoint = loopbackEndpoint('firestore');
export const hubEndpoint = loopbackEndpoint('hub');
loopbackEndpoint('logging');

export async function requireEmulators() {
  const address = 'http://' + hubEndpoint.host + ':' + hubEndpoint.port;
  const response = await fetch(address + '/emulators', { signal: AbortSignal.timeout(3000) })
    .catch((error) => {
      throw new Error('Start the Oneday emulators with npm start.', { cause: error });
    });

  if (!response.ok) {
    throw new Error('Could not read the local emulator hub.');
  }

  const running = await response.json();
  for (const [name, expected] of Object.entries({ auth: authEndpoint, firestore: firestoreEndpoint })) {
    const actual = running[name];
    if (actual?.host !== expected.host || actual.port !== expected.port) {
      throw new Error(name + ' is not running at the configured Oneday address.');
    }
  }
}
