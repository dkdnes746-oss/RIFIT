const frame = document.querySelector('#comparison-frame');
const preview = document.querySelector('.comparison-preview');
const error = document.querySelector('.comparison-error');
const designButtons = [...document.querySelectorAll('[data-design]')];
const background = document.querySelector('#comparison-background');
const replay = document.querySelector('#comparison-replay');
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const previewPage = './onboarding-workflow-r-preview.html?layout=journey&visual=motion&view=recap&v=r-overview-cards';
const stylesheet = './onboarding-workflow-card-styles.css?v=4';
let activeDesign = designButtons[0].dataset.design;
let overview;

function applyBackground(white) {
  const mode = white ? 'white' : 'navy';
  background.setAttribute('aria-pressed', String(white));
  document.documentElement.dataset.overviewBackground = mode;
  document.querySelector('meta[name="theme-color"]').content = white ? '#ffffff' : '#0a1524';
  if (overview) overview.page.documentElement.dataset.overviewBackground = mode;
}

function syncControls() {
  const { hero, workflow } = overview;
  replay.disabled = reducedMotion.matches || hero.hasAttribute('data-map-focus') ||
    hero.hasAttribute('data-map-tracking') || !workflow.hasAttribute('data-journey-recap');
}

function revealIcons() {
  if (replay.disabled) return;
  for (const icon of overview.workflow.querySelectorAll('.workflow-recap-icon')) {
    for (const animation of icon.getAnimations({ subtree: true })) {
      animation.currentTime = 0;
      animation.play();
    }
  }
}

function selectDesign(selected) {
  activeDesign = selected.dataset.design;
  for (const button of designButtons) {
    button.setAttribute('aria-pressed', String(button === selected));
  }
  if (!overview) return;
  overview.page.documentElement.dataset.overviewDesign = activeDesign;
  if (overview.hero.dataset.mapFocus === 'reading') {
    overview.hero.querySelector('.workflow-focus-back').click();
  } else {
    revealIcons();
  }
}

function failLoading() {
  overview = undefined;
  replay.disabled = true;
  preview.setAttribute('aria-busy', 'false');
  error.hidden = false;
}

frame.addEventListener('load', () => {
  if (!frame.hasAttribute('src')) return;
  const page = frame.contentDocument;
  const hero = page?.querySelector('.workflow-hero');
  const workflow = hero?.querySelector('[data-workflow]');
  if (!workflow?.hasAttribute('data-journey-recap')) {
    failLoading();
    return;
  }

  for (const link of page.querySelectorAll('a[href]:not([href^="#"]), .workflow-focus-link')) {
    link.target = '_blank';
    link.rel = 'noopener';
  }
  const css = page.createElement('link');
  css.rel = 'stylesheet';
  css.href = stylesheet;
  page.documentElement.dataset.overviewDesign = activeDesign;
  page.documentElement.dataset.overviewBackground = document.documentElement.dataset.overviewBackground;
  css.addEventListener('error', failLoading, { once: true });
  css.addEventListener('load', async () => {
    await page.fonts.ready;
    overview = { page, hero, workflow };
    applyBackground(background.getAttribute('aria-pressed') === 'true');
    const observer = new MutationObserver(syncControls);
    observer.observe(hero, { attributeFilter: ['data-map-focus', 'data-map-tracking'] });
    observer.observe(workflow, { attributeFilter: ['data-journey-recap'] });
    if (frame.clientWidth < 960) {
      const region = hero.querySelector('.workflow-journey-viewport');
      const header = page.querySelector('.site-header');
      frame.contentWindow.scrollBy({ top: region.getBoundingClientRect().top - header.offsetHeight - 8, behavior: 'instant' });
    }
    syncControls();
    preview.setAttribute('aria-busy', 'false');
  }, { once: true });
  page.head.append(css);
});

for (const button of designButtons) {
  button.addEventListener('click', () => selectDesign(button));
}
background.addEventListener('click', () => applyBackground(background.getAttribute('aria-pressed') !== 'true'));
replay.addEventListener('click', revealIcons);
reducedMotion.addEventListener('change', () => { if (overview) syncControls(); });
document.querySelector('#comparison-retry').addEventListener('click', () => {
  error.hidden = true;
  preview.setAttribute('aria-busy', 'true');
  frame.src = previewPage;
});

frame.src = previewPage;
