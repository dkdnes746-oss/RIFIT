'use strict';

const {onRequest} = require('firebase-functions/v2/https');
const {getApps, initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore} = require('firebase-admin/firestore');
const {getStorage} = require('firebase-admin/storage');
const {corporateIdentity, fail, membership, context, status, apply, queue, decide} = require('./identity');
const directory = require('./directory');
const bids = require('./bids');
const commerce = require('./commerce');
const analysis = require('./analysis');
const resources = require('./resources');
const specialty = require('./specialty');
const account = require('./account');
exports.finalizeAccountWithdrawal = account.finalizeAccountWithdrawal;

if (!getApps().some(app => app.name === '[DEFAULT]')) initializeApp();
const modules = {directory, bids, commerce, resources, specialty, account, ai:analysis};

exports.api = onRequest({region:'asia-northeast3', maxInstances:10, timeoutSeconds:120, memory:'512MiB'}, async (req, res) => {
  res.set('Cache-Control', 'private, no-store');
  try {
    const bearer = /^Bearer (\S+)$/.exec(req.get('Authorization') || '');
    if (!bearer) fail(401, '회사 이메일로 로그인해 주세요.');
    let token;
    try {
      token = await getAuth().verifyIdToken(bearer[1], true);
    } catch {
      fail(401, '로그인이 만료되었습니다. 다시 로그인해 주세요.');
    }
    const actor = corporateIdentity(token);
    const db = getFirestore();
    const path = req.path.replace(/^\/api(?=\/)/, '');
    if (req.method === 'POST' && !req.is('application/json')) fail(415, 'JSON 형식으로 전송해 주세요.');
    const input = req.body ?? {};
    if (req.method === 'POST' && (typeof input !== 'object' || Array.isArray(input))) fail(400, '요청 형식을 확인해 주세요.');
    let result;
    if (path === '/membership' && req.method === 'GET') result = await status(db, actor);
    else if (path === '/membership/apply' && req.method === 'POST') result = await apply(db, actor, input);
    else if (path === '/membership/queue' && req.method === 'GET') result = await queue(db, actor, req.query.scope, req.query.cursor);
    else if (path === '/membership/decide' && req.method === 'POST') result = await decide(db, actor, input);
    else {
      const ctx = context(db, getStorage().bucket(), actor, await membership(db, actor));
      if (path === '/workspace' && req.method === 'GET') {
        const fragments = await Promise.all([directory.snapshot(ctx), bids.snapshot(ctx), commerce.snapshot(ctx)]);
        result = Object.assign({}, ...fragments, {role:ctx.role, orgId:ctx.orgId, orgName:ctx.org.name,
          admin:ctx.admin, platformAdmin:ctx.platformAdmin, workPro:ctx.workPro, promoPro:ctx.promoPro});
      } else if (path === '/action' && req.method === 'POST') {
        if (typeof input.action !== 'string' || input.action.length > 80 || !input.data ||
            typeof input.data !== 'object' || Array.isArray(input.data)) fail(400, '요청 내용을 확인해 주세요.');
        const namespace = input.action.split('.')[0];
        if (!Object.hasOwn(modules, namespace)) fail(404, '요청한 기능을 찾을 수 없습니다.');
        result = await modules[namespace].execute(ctx, input.action, input.data);
      } else {
        fail(404, '요청한 경로를 찾을 수 없습니다.');
      }
    }
    res.json({result: result ?? null});
  } catch (error) {
    // Only messages deliberately marked by RIFIT handlers are safe for the client.
    const known = Number.isInteger(error.status) && error.status >= 400 && error.status <= 599;
    if (!known) console.error('RIFIT API failed', {type:error.name, code:String(error.code || '').slice(0,40)});
    res.status(known ? error.status : 500).json({error: known ? error.message : '요청을 처리하지 못했습니다. 잠시 후 다시 시도해 주세요.',
      ...(error.code === 'approval_required' ? {code:error.code} : {})});
  }
});
