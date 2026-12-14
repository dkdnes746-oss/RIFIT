const checklist = document.getElementById('vendor-checklist');
const checks = [...checklist.querySelectorAll('input[type="checkbox"]')];
const progress = document.getElementById('progress');
const progressCount = document.getElementById('progress-count');

function updateProgress() {
  const complete = checks.filter(check => check.checked).length;
  progress.max = checks.length;
  progress.value = complete;
  progressCount.textContent = `${complete}/${checks.length}개 준비`;
  for (const check of checks) {
    check.parentElement.querySelector('.check-status').textContent = check.checked ? '준비 완료' : '준비 필요';
  }
}
checklist.addEventListener('change', updateProgress);
updateProgress();
