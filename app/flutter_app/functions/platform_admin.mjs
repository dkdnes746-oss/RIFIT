import { createHash } from 'node:crypto';

import { AggregateField, FieldPath, FieldValue } from 'firebase-admin/firestore';

import { validBidSubscription } from './subscription_policy.mjs';
import { adminAlias, usesAdminAlias } from './admin_auth.mjs';

export const inspectionCollections = {
  public: 'rifitInspectionBids',
  private: 'rifitInspectionPrivateBids',
  feed: 'rifitInspectionSystem/publicBidFeed',
  reports: 'rifitInspectionSupplierReports',
};

const failureNames = {
  permission: '권한 또는 구독 변경',
  provider: 'AI 응답 처리 실패',
  retry: '요청이 갱신됨',
  quota: '이용 한도 초과',
  conversion: '파일 변환 실패',
};
const number = async (query) => (await query.count().get()).data().count;
const date = (value) => value?.toDate?.()?.toISOString() ??
  (typeof value === 'string' ? value : null);
const customerPageSize = 25;

export function platformAdminHandlers({ db, account, need, enabled = true }) {
  const grants = db.collection('rifitPlatformAdmins');
  const inspections = db.collection('rifitInspectionOrgs');
  const customers = db.collection('rifitOrgs');
  const allowedRoles = ['buyer', 'vendor'];
  const roles = (value) => need(allowedRoles.includes(value), 'invalid-argument', '기업 유형을 확인하세요.');
  const validId = (value) => need(typeof value === 'string' &&
    /^[A-Za-z0-9_-]{1,110}$/.test(value), 'invalid-argument', '기업 주소를 확인하세요.');
  const hasGrant = async (uid, viaAlias = false) => {
    if (!enabled) return false;
    const grant = await grants.doc(uid).get();
    return grant.get('active') === true && (!viaAlias || grant.get('loginAlias') === adminAlias);
  };

  async function requireAdmin(req) {
    const uid = account(req);
    need(await hasGrant(uid, usesAdminAlias(req)), 'permission-denied', '활성 플랫폼 관리자 권한이 필요합니다.');
    return uid;
  }

  function summary(doc) {
    const data = doc.data();
    return {
      id: doc.id, name: data.name ?? null, role: data.role ?? null,
      registeredAt: date(data.createdAt), plan: data.plan ?? null,
      subscriptionStatus: data.subscriptionStatus ?? null,
      subscriptionExpiresAt: date(data.subscriptionExpiresAt),
      subscriptionActive: data.role === 'vendor' && data.plan != null
        ? validBidSubscription(data, Date.now()) : null,
    };
  }

  async function catalog(batch, now) {
    const start = new Date(now - 1000).toISOString();
    const deadline = new Date(now + 14 * 86400000).toISOString();
    const notice = {
      agency: '점검용 가상 발주처', field: '물류 운영', engagement: '도급',
      deadline, publishedAt: start, sourceUrl: null, status: 'open',
      scope: '점검용 가상 물류 업무',
    };
    batch.set(db.collection(inspectionCollections.public).doc('inspection-logistics'), {
      ...notice, kind: 'public', title: '점검용 공공 물류 운영',
    });
    batch.set(db.collection(inspectionCollections.private).doc('inspection-private-logistics'), {
      ...notice, kind: 'private', title: '점검용 민간 물류 운영',
      visibility: 'refit-public', approvalStatus: 'approved', audience: 'subscribers',
    });
    batch.set(db.doc(inspectionCollections.feed), {
      status: 'ready', lastSuccessAt: new Date(now).toISOString(),
    });
    for (const entry of ['a', 'b']) {
      batch.set(db.collection(inspectionCollections.reports).doc('inspection-logistics-' + entry), {
        name: '점검용 가상 물류 업체 ' + entry.toUpperCase(), category: '물류 인력 운영',
        expertise: '점검용 물류 운영 예시', years: [2025], published: true,
        source: '관리자 기능 점검 데이터', metrics: {},
      });
    }
  }

  return {
    hasGrant,
    requireAdmin,
    async resolveInspection(req, role) {
      const uid = await requireAdmin(req);
      const key = req.data?.inspectionOrgId;
      validId(key);
      need(req.data?.workspaceOrgId == null, 'invalid-argument', '점검 기업을 다시 선택하세요.');
      const org = inspections.doc(key);
      const [header, member] = await db.getAll(org, org.collection('members').doc(uid));
      need(header.exists && header.get('ownerUid') === uid && member.get('status') === 'active',
        'permission-denied', '본인의 점검 기업에서만 이용할 수 있습니다.');
      const data = header.data();
      need(!role || data.role === role, 'permission-denied', '이 점검 기업의 유형에 해당하지 않습니다.');
      return { org, data, uid, admin: false, inspection: true };
    },
    async start(req) {
      const uid = await requireAdmin(req);
      const { role, plan } = req.data ?? {};
      roles(role);
      need(['free', 'paid'].includes(plan), 'invalid-argument', '점검할 플랜을 선택하세요.');
      const id = createHash('sha256').update(JSON.stringify([uid, role, plan])).digest('hex');
      const org = inspections.doc(id);
      const now = Date.now();
      const name = `관리자 점검 ${role === 'vendor' ? '공급기업' : '사용기업'} · ${plan === 'paid' ? '유료' : '일반'}`;
      const data = {
        ownerUid: uid, role, plan, name, hasPublishedRfp: role === 'buyer' && plan === 'paid',
        ...(plan === 'paid' ? {
          subscriptionStatus: 'active',
          subscriptionExpiresAt: new Date(now + 30 * 86400000).toISOString(),
          subscriptionStartedAt: new Date(now - 86400000).toISOString(),
        } : {}),
      };
      const batch = db.batch();
      batch.set(org, { ...data, lastOpenedAt: FieldValue.serverTimestamp() }, { merge: true });
      batch.set(org.collection('members').doc(uid), { access: 'member', status: 'active' }, { merge: true });
      batch.create(grants.doc(uid).collection('inspectionAudit').doc(), {
        action: 'open', inspectionId: id, role, plan, at: FieldValue.serverTimestamp(),
      });
      await catalog(batch, now);
      await requireAdmin(req);
      await batch.commit();
      return { id, name, role, plan };
    },
    async overview(req) {
      await requireAdmin(req);
      const role = req.data?.role ?? 'buyer';
      roles(role);
      let query = customers.where('role', '==', role).orderBy(FieldPath.documentId());
      const cursor = req.data?.cursor;
      if (cursor != null) {
        validId(cursor);
        query = query.startAfter(cursor);
      }
      const [page, buyerCount, vendorCount, publicBids, privateApproved, feed] = await Promise.all([
        query.limit(customerPageSize + 1).get(),
        number(customers.where('role', '==', 'buyer')),
        number(customers.where('role', '==', 'vendor')),
        number(db.collection('rifitBids').where('kind', '==', 'public')),
        number(db.collection('rifitPrivateBidNotices').where('visibility', '==', 'refit-public')
          .where('approvalStatus', '==', 'approved').where('audience', '==', 'subscribers')),
        db.doc('rifitSystem/publicBidFeed').get(),
      ]);
      await requireAdmin(req);
      return {
        companies: page.docs.slice(0, customerPageSize).map(summary),
        next: page.size > customerPageSize ? page.docs[customerPageSize - 1].id : null,
        buyerCount, vendorCount, publicBids, privateApproved,
        publicFeedLastSuccessAt: date(feed.get('lastSuccessAt')),
      };
    },
    async detail(req) {
      await requireAdmin(req);
      const key = req.data?.companyId;
      validId(key);
      const org = customers.doc(key);
      const doc = await org.get();
      need(doc.exists, 'not-found', '등록된 고객 기업을 찾을 수 없습니다.');
      const team = org.collection('members');
      const vendor = doc.get('role') === 'vendor';
      const [members, pending, records, savedDecks, usage] = await Promise.all([
        number(team),
        number(team.where('status', '==', 'pending')),
        number(org.collection(vendor ? 'archives' : 'buyerRfps')),
        vendor ? number(org.collection('companyDecks')) : null,
        vendor ? org.collection('companyDeckUsage')
          .aggregate({ successes: AggregateField.sum('successes') }).get() : null,
      ]);
      let deckEvents = [];
      if (vendor) {
        const jobs = org.collection('companyDeckGenerationJobs');
        const [done, failed, pendingJobs, exports] = await Promise.all([
          jobs.orderBy('completedAt', 'desc').limit(10).get(),
          jobs.orderBy('failedAt', 'desc').limit(10).get(),
          jobs.orderBy('until', 'desc').limit(10).get(),
          org.collection('companyDeckExportJobs').orderBy('updatedAt', 'desc').limit(10).get(),
        ]);
        deckEvents = [...done.docs, ...failed.docs, ...pendingJobs.docs, ...exports.docs]
          .map((event) => {
            const row = event.data();
            const at = date(row.completedAt ?? row.failedAt ?? row.updatedAt ?? row.startedAt);
            const status = row.status === 'pending' && row.until < Date.now()
              ? 'stale' : row.status;
            return {
              kind: row.format ? 'export' : 'generation',
              format: row.format ?? null, status, at,
              reason: status === 'stale' ? '처리 대기 만료' : failureNames[row.failure] ?? null,
            };
          })
          .sort((a, b) => (b.at ?? '').localeCompare(a.at ?? ''))
          .slice(0, 25);
      }
      await requireAdmin(req);
      return {
        company: summary(doc), members, pending, records, savedDecks,
        successfulGenerations: usage?.data().successes ?? null, deckEvents,
      };
    },
    async inspection(req) {
      const scope = await this.resolveInspection(req);
      return { id: scope.org.id, name: scope.data.name, role: scope.data.role, plan: scope.data.plan };
    },
  };
}
