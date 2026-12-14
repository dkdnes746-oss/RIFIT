const routes = new Map(
  Array.from(document.querySelectorAll('[data-route]'), section => [section.dataset.route, section]),
);
const unavailable = document.getElementById('unknown');
const main = document.getElementById('main');
const sampleAliases = new Map([
  ['/sample', './trial/'],
  ['/work/buyer/companies', 'https://rifit-fb9a1-blue.web.app/workspace/#/work/buyer/companies'],
  ['/work/vendor/inbox', 'https://rifit-fb9a1-blue.web.app/workspace/#/work/vendor/inbox'],
]);

function showRoute({ focus = false } = {}) {
  const [path] = (location.hash.slice(1) || '/login').split('?');
  const legacySample = sampleAliases.get(path);
  if (legacySample) {
    location.replace(legacySample);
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
