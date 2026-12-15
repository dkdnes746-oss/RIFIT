import { createHash } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';

export const adminAlias = '0930';
export const adminAuthError = '로그인 정보 또는 관리자 권한을 확인해 주세요.';

export function usesAdminAlias(req) {
  const token = req.auth?.token;
  return Boolean(req.auth?.uid && token?.firebase?.sign_in_provider === 'custom' &&
    token.rifitAdminAlias === true && token.email_verified === true);
}

export function firebasePasswordApi(apiKey, fetcher = fetch) {
  const project = process.env.GCLOUD_PROJECT ?? process.env.GOOGLE_CLOUD_PROJECT;
  const host = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  const local = project?.startsWith('demo-') && /^(127\.0\.0\.1|localhost):\d+$/.test(host ?? '');
  if (!local && (!apiKey || host || project?.startsWith('demo-'))) return null;
  const base = local ? `http://${host}/identitytoolkit.googleapis.com` : 'https://identitytoolkit.googleapis.com';
  const key = encodeURIComponent(local ? 'emulator-key' : apiKey);
  return async (operation, data) => {
    const response = await fetcher(`${base}/v1/accounts:${operation}?key=${key}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(data), redirect: 'error', signal: AbortSignal.timeout(4000),
    });
    if (!response.ok) return null;
    return response.json();
  };
}

export function adminAuthHandlers({ db, auth, need, api, clock = Date.now, resetDelay = 4500 }) {
  const grants = db.collection('rifitPlatformAdmins');
  const limits = db.collection('rifitAdminAuthLimits');

  async function allowAttempt(req, reset) {
    const now = clock();
    const windowMs = reset ? 30 * 60_000 : 10 * 60_000;
    const kind = reset ? 'reset' : 'sign-in';
    // Express resolves the client address. No address, password or email is stored.
    const address = req.rawRequest?.ip ?? 'unknown';
    const source = createHash('sha256').update(kind + ':' + address).digest('hex');
    const refs = [limits.doc(source)];
    if (reset) refs.push(limits.doc('reset-alias'));
    return db.runTransaction(async tx => {
      const rows = await tx.getAll(...refs);
      const counts = rows.map(row => row.get('until') > now ? (row.get('attempts') ?? 0) : 0);
      if (counts.some((count, index) => count >= (reset ? (index === 0 ? 3 : 5) : 10))) return false;
      rows.forEach((row, index) => {
        const until = counts[index] ? row.get('until') : now + windowMs;
        tx.set(refs[index], { until, attempts: counts[index] + 1, expiresAt: new Date(until) });
      });
      return true;
    });
  }

  async function resolveAlias(alias) {
    if (alias !== adminAlias) return null;
    const matches = await grants.where('loginAlias', '==', adminAlias).limit(2).get();
    if (matches.size !== 1 || matches.docs[0].get('active') !== true) return null;
    const user = await auth.getUser(matches.docs[0].id);
    return user.disabled || !user.emailVerified || !user.email ? null : user;
  }

  return {
    async signIn(req) {
      const { alias, password } = req.data ?? {};
      let token;
      try {
        const request = api();
        if (request && alias === adminAlias && typeof password === 'string' &&
            password.length > 0 && password.length <= 4096 && await allowAttempt(req, false)) {
          const user = await resolveAlias(alias);
          if (user) {
            const result = await request('signInWithPassword', { email: user.email, password, returnSecureToken: true });
            // A pending second factor is never exchanged for a Firebase session.
            if (!result?.mfaPendingCredential && result?.localId === user.uid && typeof result.idToken === 'string') {
              const verified = await auth.verifyIdToken(result.idToken, true);
              const grant = await grants.doc(user.uid).get();
              if (verified.uid === user.uid && verified.email_verified === true &&
                  verified.firebase?.sign_in_provider === 'password' &&
                  grant.get('active') === true && grant.get('loginAlias') === adminAlias) {
                token = await auth.createCustomToken(user.uid, { rifitAdminAlias: true });
              }
            }
          }
        }
      } catch {
        // Suppress provider responses. They can include identifiers or session data.
      }
      need(token, 'unauthenticated', adminAuthError);
      return { token };
    },

    async reset(req) {
      await Promise.allSettled([delay(resetDelay), (async () => {
        const request = api();
        if (!request || req.data?.alias !== adminAlias || !await allowAttempt(req, true)) return;
        const user = await resolveAlias(req.data?.alias);
        if (user) await request('sendOobCode', { requestType: 'PASSWORD_RESET', email: user.email });
      })()]);
      return { accepted: true };
    },
  };
}
