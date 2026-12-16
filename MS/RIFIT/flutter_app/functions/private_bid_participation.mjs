export const researchedBidSource = 'private-bpo-csv';
export const researchReviewVisibility = 'subscriber-research';

export function isListedResearchReview(row) {
  return row?.source === researchedBidSource && row.kind === 'private' &&
    row.visibility === researchReviewVisibility && row.approvalStatus === 'pending' &&
    row.audience === 'subscribers' && !row.invitationId &&
    (row.invitedVendorIds == null || Array.isArray(row.invitedVendorIds) && row.invitedVendorIds.length === 0);
}

const kstOffset = 9 * 60 * 60 * 1000;
const dayMs = 24 * 60 * 60 * 1000;

export function researchSourceUrl(value) {
  try {
    const url = new URL(value);
    if (url.protocol !== 'https:' || url.username || url.password || url.port ||
        !/^[a-z\d.-]+\.[a-z]{2,}$/i.test(url.hostname) ||
        [...url.searchParams.keys()].some(key => /^(token|password|secret|api.?key|access.?token)$/i.test(key))) return null;
    url.hash = '';
    return url.href;
  } catch {
    return null;
  }
}

export function researchKstDate(day, time) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day ?? '') || !/^\d{2}:\d{2}$/.test(time ?? '')) return null;
  const millis = Date.parse(day + 'T' + time + ':00+09:00');
  if (!Number.isFinite(millis)) return null;
  return new Date(millis + kstOffset).toISOString().slice(0, 16) === day + 'T' + time
    ? new Date(millis).toISOString() : null;
}

export function firstParticipationBoundary(row) {
  if (row.research?.preApplicationAt) return row.research.preApplicationAt;
  const day = researchKstDate(row.research?.preApplicationOn, '00:00');
  // Date-only evidence changes state after that Korean calendar day. This
  // boundary is for querying, never a displayed or recorded deadline time.
  return day ? new Date(Date.parse(day) + dayMs).toISOString() : null;
}

export function researchBidStatus(row, now) {
  if (!row.submissionDeadline) return 'unknown';
  if (Date.parse(row.submissionDeadline) <= now) return 'closed';
  if (Date.parse(firstParticipationBoundary(row)) <= now) return 'registrationClosed';
  return 'open';
}
