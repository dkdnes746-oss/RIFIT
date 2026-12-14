const checklist = document.getElementById('vendor-checklist');
const checks = [...checklist.querySelectorAll('input[type="checkbox"]')];
const progress = document.getElementById('progress');
const progressCount = document.getElementById('progress-count');
const storageKey = 'refit:trial:vendor-checklist';

try {
  const saved = JSON.parse(sessionStorage.getItem(storageKey));
  if (Array.isArray(saved) && saved.length === checks.length && saved.every(value => typeof value === 'boolean')) {
    checks.forEach((check, index) => { check.checked = saved[index]; });
  }
} catch {
  // The checklist still works on this page when browser storage is unavailable.
}

function updateProgress() {
  const complete = checks.filter(check => check.checked).length;
  progress.max = checks.length;
  progress.value = complete;
  progressCount.textContent = `${complete}/${checks.length}개 준비`;
  for (const check of checks) {
    check.parentElement.querySelector('.check-status').textContent = check.checked ? '준비 완료' : '준비 필요';
  }
}
checklist.addEventListener('change', () => {
  updateProgress();
  try {
    sessionStorage.setItem(storageKey, JSON.stringify(checks.map(check => check.checked)));
  } catch {
    // Keep the new selections in the current document.
  }
});
updateProgress();
