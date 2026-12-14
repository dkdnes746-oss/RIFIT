const routes = new Map(
  Array.from(document.querySelectorAll('[data-route]'), section => [section.dataset.route, section]),
);
const unavailable = document.getElementById('unknown');
const main = document.getElementById('main');
const sampleAliases = new Map([
  ['/sample', './trial/'],
  ['/work/buyer/companies', '../blue-workspace/?role=buyer&v=14#/work/buyer/companies'],
  ['/work/vendor/bids', '../blue-workspace/?role=vendor&v=14#/work/vendor/bids'],
  ['/work/vendor/inbox', '../blue-workspace/?role=vendor&v=9#/work/vendor/inbox'],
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
