'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');

test(
  'Firebase rules deny direct access to records and raw video for all client accounts',
  {
    skip:
      process.env.PSIG_TEST_RULES !== 'true' &&
      'Run with the official Auth, Firestore and Storage emulators.',
  },
  async (t) => {
    const projectId = process.env.GCLOUD_PROJECT;
    assert.match(projectId, /^demo-[a-z0-9-]+$/);
    for (const key of [
      'FIREBASE_AUTH_EMULATOR_HOST',
      'FIRESTORE_EMULATOR_HOST',
      'FIREBASE_STORAGE_EMULATOR_HOST',
    ]) {
      assert.match(process.env[key], /^(localhost|127\.0\.0\.1):\d+$/);
    }
    const authUrl =
      'http://' +
      process.env.FIREBASE_AUTH_EMULATOR_HOST +
      '/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo';
    const makeUser = async () => {
      const response = await fetch(authUrl, {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({returnSecureToken: true}),
      });
      assert.equal(response.status, 200);
      return response.json();
    };
    const owner = await makeUser(),
      other = await makeUser();
    const app = initializeApp({projectId}, 'rules-' + randomUUID()),
      db = getFirestore(app);
    t.after(() => deleteApp(app));
    const doc = 'users/' + owner.localId + '/pets/p';
    await db.doc(doc).set({name: '봄'});
    const fsUrl =
      'http://' +
      process.env.FIRESTORE_EMULATOR_HOST +
      '/v1/projects/' +
      projectId +
      '/databases/(default)/documents/';
    for (const auth of [owner, other]) {
      const get = await fetch(fsUrl + doc, {headers: {Authorization: 'Bearer ' + auth.idToken}});
      assert.equal(get.status, 403);
      const put = await fetch(fsUrl + 'vets/' + auth.localId, {
        method: 'PATCH',
        headers: {Authorization: 'Bearer ' + auth.idToken, 'Content-Type': 'application/json'},
        body: JSON.stringify({fields: {verified: {booleanValue: true}}}),
      });
      assert.equal(put.status, 403);
    }
    const prefix =
      'http://' + process.env.FIREBASE_STORAGE_EMULATOR_HOST + '/v0/b/' + projectId + '.appspot.com/o';
    const path = 'users/' + owner.localId + '/videos/' + randomUUID() + '.mp4';
    async function upload(user, name, mime = 'video/mp4', metadata = {}) {
      const boundary = randomUUID();
      const header =
        '--' +
        boundary +
        '\r\nContent-Type: application/json; charset=utf-8\r\n\r\n' +
        JSON.stringify({name, contentType: mime, metadata}) +
        '\r\n--' +
        boundary +
        '\r\nContent-Type: ' +
        mime +
        '\r\n\r\n';
      return fetch(prefix + '?name=' + encodeURIComponent(name), {
        method: 'POST',
        headers: {
          Authorization: 'Firebase ' + user.idToken,
          'X-Goog-Upload-Protocol': 'multipart',
          'Content-Type': 'multipart/related; boundary=' + boundary,
        },
        body: Buffer.concat([
          Buffer.from(header),
          Buffer.from([0, 1, 2, 3]),
          Buffer.from('\r\n--' + boundary + '--'),
        ]),
      });
    }
    const unauthorized = (status) =>
      assert.ok([401, 403].includes(status), 'expected denied request, received ' + status);
    unauthorized((await upload(other, path)).status);
    unauthorized((await upload(owner, path)).status);
    unauthorized((await upload(owner, path, 'text/html')).status);
    unauthorized((await upload(owner, path + '.txt')).status);
    const created = await upload({idToken: 'owner'}, path);
    assert.equal(created.status, 200);
    const object = prefix + '/' + encodeURIComponent(path);
    for (const auth of [owner, other]) {
      unauthorized((await fetch(object, {headers: {Authorization: 'Firebase ' + auth.idToken}})).status);
      unauthorized(
        (await fetch(object, {method: 'DELETE', headers: {Authorization: 'Firebase ' + auth.idToken}}))
          .status,
      );
    }
  },
);
