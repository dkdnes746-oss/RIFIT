const routes = new Map(
  Array.from(document.querySelectorAll('[data-route]'), section => [section.dataset.route, section]),
);
const unavailable = document.getElementById('unknown');
const sampleTitle = document.getElementById('sample-title');
const sampleDescription = document.getElementById('sample-description');
const sampleBack = document.getElementById('sample-back');
const main = document.getElementById('main');

function showRoute({ focus = false } = {}) {
  const anchor = location.hash.slice(1);
  const [path, query] = (anchor || '/login').split('?');
  const section = routes.get(path) ?? unavailable;
  if (path === '/sample') {
    const entry = new URLSearchParams(query).get('entry');
    const signup = entry === 'signup';
    const fromAccount = entry === 'login' || signup;
    sampleTitle.textContent = fromAccount ? '업무 공간 선택' : '샘플 체험할 역할을 선택하세요';
    sampleDescription.textContent = fromAccount
      ? '로그인 이후 화면입니다. 체험할 기업 역할을 선택하세요.'
      : '가상 데이터를 사용해 기업 유형별 업무 화면을 둘러볼 수 있습니다.';
    sampleBack.href = signup ? '#/signup' : '#/login';
    sampleBack.lastElementChild.textContent = signup ? '회원가입으로 돌아가기' : '로그인으로 돌아가기';
  }
  for (const page of [...routes.values(), unavailable]) page.hidden = page !== section;
  const title = section.querySelector('h1');
  document.title = `${title.textContent} | REFIT`;
  if (focus) {
    title.focus({ preventScroll: true });
    window.scrollTo(0, 0);
  }
}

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
document.querySelector('.skip').addEventListener('click', event => {
  event.preventDefault();
  main.focus();
});
window.addEventListener('hashchange', () => showRoute({ focus: true }));
updateProgress();
showRoute();
