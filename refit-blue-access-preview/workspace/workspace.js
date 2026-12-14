const routes = new Map(
  Array.from(document.querySelectorAll('[data-route]'), section => [section.dataset.route, section]),
);
const unavailable = document.getElementById('unknown');
const main = document.getElementById('main');
const sampleAliases = new Map([
  ['/login', './trial/?entry=login'],
  ['/sample', './trial/'],
  ['/work/buyer/companies', './trial/buyer/'],
  ['/work/vendor/inbox', './trial/vendor/'],
]);

function showRoute({ focus = false } = {}) {
  const [path, query] = (location.hash.slice(1) || '/login').split('?');
  const legacySample = sampleAliases.get(path);
  if (legacySample) {
    const destination = new URL(legacySample, location.href);
    const entry = new URLSearchParams(query).get('entry');
    if (path === '/sample' && (entry === 'login' || entry === 'signup')) {
      destination.searchParams.set('entry', entry);
    }
    location.replace(destination);
    return;
  }
  const section = routes.get(path) ?? unavailable;
  for (const page of [...routes.values(), unavailable]) page.hidden = page !== section;
  const title = section.querySelector('h1');
  document.title = `${title.textContent} | REFIT`;
  if (focus) {
    title.focus({ preventScroll: true });
    window.scrollTo(0, 0);
  }
}

document.querySelector('.skip').addEventListener('click', event => {
  event.preventDefault();
  main.focus();
});
window.addEventListener('hashchange', () => showRoute({ focus: true }));
showRoute();
