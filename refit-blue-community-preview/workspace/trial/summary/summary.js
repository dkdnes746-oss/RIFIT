const role = new URLSearchParams(location.search).get('role');
const roleTitle = role === 'buyer' ? '사용기업' : role === 'vendor' ? '공급기업' : '';

if (!roleTitle) {
  location.replace('../');
} else {
  const main = document.getElementById('main');
  const tabs = [...main.querySelectorAll('.trial-menu a')]
    .filter(tab => tab.dataset.profile === role);
  const panels = [...main.querySelectorAll('[data-summary]')];
  const availablePanels = panels.filter(panel => panel.dataset.profile === role);
  document.getElementById('summary-page-title').textContent = `${roleTitle} 체험판`;
  document.getElementById('summary-page-description').hidden = false;
  document.querySelector('.trial-layout').hidden = false;
  for (const tab of tabs) tab.hidden = false;

  function showSummary({ focus = false } = {}) {
    const requested = availablePanels.find(panel => `#${panel.id}` === location.hash);
    const selected = requested ?? availablePanels[0];
    if (!requested && location.hash) history.replaceState(null, '', `#${selected.id}`);
    for (const panel of panels) panel.hidden = panel !== selected;
    for (const tab of tabs) {
      if (tab.hash === `#${selected.id}`) tab.setAttribute('aria-current', 'location');
      else tab.removeAttribute('aria-current');
    }
    if (focus) {
      const heading = selected.querySelector('.summary-title');
      heading.focus({ preventScroll: true });
      heading.scrollIntoView({ block: 'nearest' });
    }
  }

  function showProgress() {
    try {
      const value = JSON.parse(sessionStorage.getItem('refit:trial:vendor-checklist'));
      if (Array.isArray(value) && value.length === 5 && value.every(item => typeof item === 'boolean')) {
        const complete = value.filter(Boolean).length;
        document.getElementById('trial-progress-text').textContent = `${complete}/${value.length}개 준비`;
      }
    } catch {
      // The initial sample remains available when browser storage is disabled.
    }
  }

  document.querySelector('.skip').addEventListener('click', event => {
    event.preventDefault();
    main.focus();
  });
  window.addEventListener('hashchange', () => showSummary({ focus: true }));
  if (role === 'vendor') window.addEventListener('pageshow', showProgress);
  showSummary();
}
