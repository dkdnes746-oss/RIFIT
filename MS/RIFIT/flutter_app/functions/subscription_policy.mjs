const dateValue = (value) => typeof value?.toMillis === 'function' ? value.toMillis() :
  typeof value === 'string' ? Date.parse(value) : NaN;

export function isLocalWorkspaceQa(env = process.env) {
  return env.FUNCTIONS_EMULATOR === 'true' && env.GCLOUD_PROJECT === 'demo-rifit-live-data-qa' &&
    env.FIRESTORE_EMULATOR_HOST === '127.0.0.1:58080';
}

const isApprovedHostingProject = (env) => env.FUNCTIONS_EMULATOR !== 'true' &&
  (env.GCLOUD_PROJECT || env.GOOGLE_CLOUD_PROJECT) === 'rifit-fb9a1';
export function subscriptionLimitsApplied(env = process.env) {
  if (isLocalWorkspaceQa(env)) return env.RIFIT_WORKSPACE_SUBSCRIPTION_LIMITS === 'on';
  return !(isApprovedHostingProject(env) && env.RIFIT_WORKSPACE_SUBSCRIPTION_LIMITS === 'off');
}

export function workspaceAdminEnabled(env = process.env) {
  return !isLocalWorkspaceQa(env) && env.RIFIT_WORKSPACE_ADMIN_ENABLED !== 'off';
}

export function vendorAlertGenerationEnabled(env = process.env) {
  return !isLocalWorkspaceQa(env) && env.RIFIT_AUTOMATIC_BID_ALERTS !== 'off';
}

export function validBidSubscription(data, now) {
  return data?.role === 'vendor' && data.plan === 'paid' &&
    (data.subscriptionStatus == null || data.subscriptionStatus === 'active') &&
    dateValue(data.subscriptionExpiresAt) > now &&
    (data.subscriptionStartedAt == null || dateValue(data.subscriptionStartedAt) <= now);
}

export function canUseSupplierSubscriptionFeatures(data, now) {
  return data?.role === 'vendor' && (!subscriptionLimitsApplied() || validBidSubscription(data, now));
}
