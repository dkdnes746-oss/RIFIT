const main = document.getElementById('main');
const tabs = [...document.querySelectorAll('.trial-menu a')];
const panels = [...main.querySelectorAll('[data-summary]')];

function showSummary({ focus = false } = {}) {
  const selected = panels.find(panel => `#${panel.id}` === location.hash) ?? panels[0];
  for (const panel of panels) panel.hidden = panel !== selected;
  for (const tab of tabs) {
    if (tab.hash === `#${selected.id}`) tab.setAttribute('aria-current', 'location');
    else tab.removeAttribute('aria-current');
  }
  if (focus) {
    selected.querySelector('.summary-title').focus({ preventScroll: true });
    selected.querySelector('.summary-title').scrollIntoView({ block: 'nearest' });
  }
}

function showProgress() {
  try {
    const checklist = JSON.parse(sessionStorage.getItem('refit:trial:vendor-checklist'));
    if (Array.isArray(checklist) && checklist.length === 5 && checklist.every(value => typeof value === 'boolean')) {
      const complete = checklist.filter(Boolean).length;
      document.getElementById('trial-progress-text').textContent = `${complete}/${checklist.length}개 준비`;
    }
  } catch {
    // The preview still shows its initial sample when browser storage is disabled.
  }
}

document.querySelector('.skip').addEventListener('click', event => {
  event.preventDefault();
  main.focus();
});
window.addEventListener('hashchange', () => showSummary({ focus: true }));
window.addEventListener('pageshow', showProgress);
showSummary();
